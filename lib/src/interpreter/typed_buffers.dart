/// High-performance unboxed Typed Buffers (`Float32Array`, `Float64Array`,
/// `Int32Array`, `Uint8Array`) backed directly by `dart:typed_data` for zero
/// per-element heap boxing inside Quds interpreter workloads (3D meshes,
/// shaders, audio PCM, matrix/vector math, and worker transfers).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../lexer.dart';
import 'exceptions.dart';
import 'values.dart';

/// Element kind of a [QudsTypedBuffer].
enum QudsTypedBufferKind {
  float32('Float32Array', 4),
  float64('Float64Array', 8),
  int32('Int32Array', 4),
  uint8('Uint8Array', 1);

  const QudsTypedBufferKind(this.typeName, this.bytesPerElement);
  final String typeName;
  final int bytesPerElement;
}

/// Pure-Dart typed numeric buffer exposed to Quds code.
class QudsTypedBuffer implements QudsNamedType {
  QudsTypedBuffer._(this.kind, this._data);

  factory QudsTypedBuffer.float32(int length) =>
      QudsTypedBuffer._(QudsTypedBufferKind.float32, Float32List(length));

  factory QudsTypedBuffer.float64(int length) =>
      QudsTypedBuffer._(QudsTypedBufferKind.float64, Float64List(length));

  factory QudsTypedBuffer.int32(int length) =>
      QudsTypedBuffer._(QudsTypedBufferKind.int32, Int32List(length));

  factory QudsTypedBuffer.uint8(int length) =>
      QudsTypedBuffer._(QudsTypedBufferKind.uint8, Uint8List(length));

  factory QudsTypedBuffer.fromTypedData(TypedData data) {
    if (data is Float32List) {
      return QudsTypedBuffer._(QudsTypedBufferKind.float32, data);
    }
    if (data is Float64List) {
      return QudsTypedBuffer._(QudsTypedBufferKind.float64, data);
    }
    if (data is Int32List) {
      return QudsTypedBuffer._(QudsTypedBufferKind.int32, data);
    }
    if (data is Uint8List) {
      return QudsTypedBuffer._(QudsTypedBufferKind.uint8, data);
    }
    throw ArgumentError('Unsupported TypedData: ${data.runtimeType}');
  }

  factory QudsTypedBuffer.fromIterable(
    QudsTypedBufferKind kind,
    Iterable<Object?> values,
  ) {
    final nums = <num>[];
    for (final v in values) {
      if (v is num) {
        nums.add(v);
      } else {
        throw ArgumentError('Typed buffer element must be numeric, got $v.');
      }
    }
    final n = nums.length;
    switch (kind) {
      case QudsTypedBufferKind.float32:
        final out = Float32List(n);
        for (var i = 0; i < n; i++) {
          out[i] = nums[i].toDouble();
        }
        return QudsTypedBuffer._(kind, out);
      case QudsTypedBufferKind.float64:
        final out = Float64List(n);
        for (var i = 0; i < n; i++) {
          out[i] = nums[i].toDouble();
        }
        return QudsTypedBuffer._(kind, out);
      case QudsTypedBufferKind.int32:
        final out = Int32List(n);
        for (var i = 0; i < n; i++) {
          out[i] = nums[i].toInt();
        }
        return QudsTypedBuffer._(kind, out);
      case QudsTypedBufferKind.uint8:
        final out = Uint8List(n);
        for (var i = 0; i < n; i++) {
          out[i] = nums[i].toInt().clamp(0, 255);
        }
        return QudsTypedBuffer._(kind, out);
    }
  }

  final QudsTypedBufferKind kind;
  final List<num> _data;

  /// Underlying `dart:typed_data` view (`Float32List`, `Float64List`, `Int32List`, or `Uint8List`).
  TypedData get typedData => _data as TypedData;

  /// Raw bytes view for zero-copy transfer / serialization.
  Uint8List get asBytes => Uint8List.view(
        typedData.buffer,
        typedData.offsetInBytes,
        typedData.lengthInBytes,
      );

  int get length => _data.length;
  int get byteLength => typedData.lengthInBytes;
  String get typeName => kind.typeName;
  @override
  String get qudsTypeName => kind.typeName;
  List<num> get elements => _data;

  num getAt(int index, SourceSpan span) {
    final real = index < 0 ? _data.length + index : index;
    if (real < 0 || real >= _data.length) {
      throw QudsRuntimeException(
        'Index $index out of range for ${kind.typeName} of length ${_data.length}.',
        span,
      );
    }
    return _data[real];
  }

  void setAt(int index, Object? value, SourceSpan span) {
    if (value is! num) {
      throw QudsRuntimeException(
        '${kind.typeName} expects a numeric value, got ${value.runtimeType}.',
        span,
      );
    }
    final real = index < 0 ? _data.length + index : index;
    if (real < 0 || real >= _data.length) {
      throw QudsRuntimeException(
        'Index $index out of range for ${kind.typeName} of length ${_data.length}.',
        span,
      );
    }
    switch (kind) {
      case QudsTypedBufferKind.float32:
        (_data as Float32List)[real] = value.toDouble();
      case QudsTypedBufferKind.float64:
        (_data as Float64List)[real] = value.toDouble();
      case QudsTypedBufferKind.int32:
        (_data as Int32List)[real] = value.toInt();
      case QudsTypedBufferKind.uint8:
        (_data as Uint8List)[real] = value.toInt().clamp(0, 255);
    }
  }

  void fill(num value) {
    switch (kind) {
      case QudsTypedBufferKind.float32:
        (_data as Float32List).fillRange(0, _data.length, value.toDouble());
      case QudsTypedBufferKind.float64:
        (_data as Float64List).fillRange(0, _data.length, value.toDouble());
      case QudsTypedBufferKind.int32:
        (_data as Int32List).fillRange(0, _data.length, value.toInt());
      case QudsTypedBufferKind.uint8:
        (_data as Uint8List)
            .fillRange(0, _data.length, value.toInt().clamp(0, 255));
    }
  }

  double sum() {
    var acc = 0.0;
    for (var i = 0; i < _data.length; i++) {
      acc += _data[i];
    }
    return acc;
  }

  double dot(QudsTypedBuffer other, SourceSpan span) {
    if (other.length != length) {
      throw QudsRuntimeException(
        'dot() length mismatch: $length vs ${other.length}.',
        span,
      );
    }
    var acc = 0.0;
    for (var i = 0; i < _data.length; i++) {
      acc += _data[i] * other._data[i];
    }
    return acc;
  }

  QudsTypedBuffer scaleInPlace(num factor) {
    final f = factor.toDouble();
    switch (kind) {
      case QudsTypedBufferKind.float32:
        final d = _data as Float32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] * f;
        }
      case QudsTypedBufferKind.float64:
        final d = _data as Float64List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] * f;
        }
      case QudsTypedBufferKind.int32:
        final d = _data as Int32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = (d[i] * f).round();
        }
      case QudsTypedBufferKind.uint8:
        final d = _data as Uint8List;
        for (var i = 0; i < d.length; i++) {
          d[i] = (d[i] * f).round().clamp(0, 255);
        }
    }
    return this;
  }

  QudsTypedBuffer addInPlace(QudsTypedBuffer other, SourceSpan span) {
    if (other.length != length) {
      throw QudsRuntimeException(
        'addInPlace() length mismatch: $length vs ${other.length}.',
        span,
      );
    }
    switch (kind) {
      case QudsTypedBufferKind.float32:
        final d = _data as Float32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] + other._data[i].toDouble();
        }
      case QudsTypedBufferKind.float64:
        final d = _data as Float64List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] + other._data[i].toDouble();
        }
      case QudsTypedBufferKind.int32:
        final d = _data as Int32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] + other._data[i].toInt();
        }
      case QudsTypedBufferKind.uint8:
        final d = _data as Uint8List;
        for (var i = 0; i < d.length; i++) {
          d[i] = (d[i] + other._data[i].toInt()).clamp(0, 255);
        }
    }
    return this;
  }

  QudsTypedBuffer slice(int start, [int? end]) {
    final s = start.clamp(0, _data.length);
    final e = (end ?? _data.length).clamp(s, _data.length);
    switch (kind) {
      case QudsTypedBufferKind.float32:
        return QudsTypedBuffer._(
            kind, Float32List.fromList((_data as Float32List).sublist(s, e)));
      case QudsTypedBufferKind.float64:
        return QudsTypedBuffer._(
            kind, Float64List.fromList((_data as Float64List).sublist(s, e)));
      case QudsTypedBufferKind.int32:
        return QudsTypedBuffer._(
            kind, Int32List.fromList((_data as Int32List).sublist(s, e)));
      case QudsTypedBufferKind.uint8:
        return QudsTypedBuffer._(
            kind, Uint8List.fromList((_data as Uint8List).sublist(s, e)));
    }
  }

  QudsTypedBuffer copy() => slice(0, _data.length);

  List<num> toList() => List<num>.from(_data);

  /// Creates a buffer filled with `value`.
  factory QudsTypedBuffer.full(
      QudsTypedBufferKind kind, int length, num value) {
    final buf = switch (kind) {
      QudsTypedBufferKind.float32 => QudsTypedBuffer.float32(length),
      QudsTypedBufferKind.float64 => QudsTypedBuffer.float64(length),
      QudsTypedBufferKind.int32 => QudsTypedBuffer.int32(length),
      QudsTypedBufferKind.uint8 => QudsTypedBuffer.uint8(length),
    };
    if (value != 0) buf.fill(value);
    return buf;
  }

  /// Creates a NumPy-style `arange(start, stop, step)` buffer.
  factory QudsTypedBuffer.arange(
    QudsTypedBufferKind kind,
    double start,
    double stop,
    double step,
    SourceSpan span,
  ) {
    if (step == 0.0) {
      throw QudsRuntimeException(
        '${kind.typeName}.arange step cannot be 0.',
        span,
      );
    }
    final count = ((stop - start) / step).ceil();
    final len = count <= 0 ? 0 : count;
    switch (kind) {
      case QudsTypedBufferKind.float32:
        final out = Float32List(len);
        for (var i = 0; i < len; i++) {
          out[i] = start + i * step;
        }
        return QudsTypedBuffer._(kind, out);
      case QudsTypedBufferKind.float64:
        final out = Float64List(len);
        for (var i = 0; i < len; i++) {
          out[i] = start + i * step;
        }
        return QudsTypedBuffer._(kind, out);
      case QudsTypedBufferKind.int32:
        final out = Int32List(len);
        for (var i = 0; i < len; i++) {
          out[i] = (start + i * step).round();
        }
        return QudsTypedBuffer._(kind, out);
      case QudsTypedBufferKind.uint8:
        final out = Uint8List(len);
        for (var i = 0; i < len; i++) {
          out[i] = (start + i * step).round().clamp(0, 255);
        }
        return QudsTypedBuffer._(kind, out);
    }
  }

  /// Creates a NumPy-style `linspace(start, end, count)` buffer.
  factory QudsTypedBuffer.linspace(
    QudsTypedBufferKind kind,
    double start,
    double end,
    int count,
    SourceSpan span,
  ) {
    if (count < 0) {
      throw QudsRuntimeException(
        '${kind.typeName}.linspace count must be >= 0 (got $count).',
        span,
      );
    }
    final out = kind == QudsTypedBufferKind.float32
        ? Float32List(count)
        : Float64List(count);
    final outKind = kind == QudsTypedBufferKind.float32
        ? QudsTypedBufferKind.float32
        : QudsTypedBufferKind.float64;
    if (count == 1) {
      out[0] = start;
    } else if (count > 1) {
      final step = (end - start) / (count - 1);
      for (var i = 0; i < count; i++) {
        out[i] = i == count - 1 ? end : start + i * step;
      }
    }
    return QudsTypedBuffer._(outKind, out);
  }

  QudsTypedBufferKind get _floatResultKind =>
      kind == QudsTypedBufferKind.float32
          ? QudsTypedBufferKind.float32
          : QudsTypedBufferKind.float64;

  /// Applies a double -> double function element-wise into a new unboxed buffer.
  QudsTypedBuffer mapDouble(double Function(double) fn) {
    final len = _data.length;
    if (_floatResultKind == QudsTypedBufferKind.float32) {
      final out = Float32List(len);
      for (var i = 0; i < len; i++) {
        out[i] = fn(_data[i].toDouble());
      }
      return QudsTypedBuffer._(QudsTypedBufferKind.float32, out);
    }
    final out = Float64List(len);
    for (var i = 0; i < len; i++) {
      out[i] = fn(_data[i].toDouble());
    }
    return QudsTypedBuffer._(QudsTypedBufferKind.float64, out);
  }

  /// Applies a scalar-broadcast or element-wise math binary function `(double, double) -> double`.
  QudsTypedBuffer zipDouble(
    Object? other,
    double Function(double, double) fn,
    SourceSpan span,
  ) {
    final len = _data.length;
    if (other is num) {
      final r = other.toDouble();
      if (_floatResultKind == QudsTypedBufferKind.float32) {
        final out = Float32List(len);
        for (var i = 0; i < len; i++) {
          out[i] = fn(_data[i].toDouble(), r);
        }
        return QudsTypedBuffer._(QudsTypedBufferKind.float32, out);
      }
      final out = Float64List(len);
      for (var i = 0; i < len; i++) {
        out[i] = fn(_data[i].toDouble(), r);
      }
      return QudsTypedBuffer._(QudsTypedBufferKind.float64, out);
    }
    if (other is QudsTypedBuffer) {
      if (other.length != len) {
        throw QudsRuntimeException(
          'Typed buffer length mismatch: $len vs ${other.length}.',
          span,
        );
      }
      final outKind = (kind == QudsTypedBufferKind.float32 &&
              other.kind == QudsTypedBufferKind.float32)
          ? QudsTypedBufferKind.float32
          : QudsTypedBufferKind.float64;
      if (outKind == QudsTypedBufferKind.float32) {
        final out = Float32List(len);
        for (var i = 0; i < len; i++) {
          out[i] = fn(_data[i].toDouble(), other._data[i].toDouble());
        }
        return QudsTypedBuffer._(outKind, out);
      }
      final out = Float64List(len);
      for (var i = 0; i < len; i++) {
        out[i] = fn(_data[i].toDouble(), other._data[i].toDouble());
      }
      return QudsTypedBuffer._(outKind, out);
    }
    throw QudsRuntimeException(
      'Expected numeric scalar or typed buffer, got `${other.runtimeType}`.',
      span,
    );
  }

  QudsTypedBuffer clampValues(double lo, double hi) =>
      mapDouble((v) => v < lo ? lo : (v > hi ? hi : v));

  double mean() => _data.isEmpty ? 0.0 : sum() / _data.length;

  double minValue(SourceSpan span) {
    if (_data.isEmpty) {
      throw QudsRuntimeException(
          '${kind.typeName}.min() on empty buffer.', span);
    }
    var best = _data[0].toDouble();
    for (var i = 1; i < _data.length; i++) {
      final v = _data[i].toDouble();
      if (v < best) best = v;
    }
    return best;
  }

  double maxValue(SourceSpan span) {
    if (_data.isEmpty) {
      throw QudsRuntimeException(
          '${kind.typeName}.max() on empty buffer.', span);
    }
    var best = _data[0].toDouble();
    for (var i = 1; i < _data.length; i++) {
      final v = _data[i].toDouble();
      if (v > best) best = v;
    }
    return best;
  }

  double norm() {
    var acc = 0.0;
    for (var i = 0; i < _data.length; i++) {
      final v = _data[i].toDouble();
      acc += v * v;
    }
    return math.sqrt(acc);
  }

  QudsTypedBuffer subInPlace(QudsTypedBuffer other, SourceSpan span) {
    if (other.length != length) {
      throw QudsRuntimeException(
        'subInPlace() length mismatch: $length vs ${other.length}.',
        span,
      );
    }
    switch (kind) {
      case QudsTypedBufferKind.float32:
        final d = _data as Float32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] - other._data[i].toDouble();
        }
      case QudsTypedBufferKind.float64:
        final d = _data as Float64List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] - other._data[i].toDouble();
        }
      case QudsTypedBufferKind.int32:
        final d = _data as Int32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] - other._data[i].toInt();
        }
      case QudsTypedBufferKind.uint8:
        final d = _data as Uint8List;
        for (var i = 0; i < d.length; i++) {
          d[i] = (d[i] - other._data[i].toInt()).clamp(0, 255);
        }
    }
    return this;
  }

  QudsTypedBuffer mulInPlace(QudsTypedBuffer other, SourceSpan span) {
    if (other.length != length) {
      throw QudsRuntimeException(
        'mulInPlace() length mismatch: $length vs ${other.length}.',
        span,
      );
    }
    switch (kind) {
      case QudsTypedBufferKind.float32:
        final d = _data as Float32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] * other._data[i].toDouble();
        }
      case QudsTypedBufferKind.float64:
        final d = _data as Float64List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] * other._data[i].toDouble();
        }
      case QudsTypedBufferKind.int32:
        final d = _data as Int32List;
        for (var i = 0; i < d.length; i++) {
          d[i] = d[i] * other._data[i].toInt();
        }
      case QudsTypedBufferKind.uint8:
        final d = _data as Uint8List;
        for (var i = 0; i < d.length; i++) {
          d[i] = (d[i] * other._data[i].toInt()).clamp(0, 255);
        }
    }
    return this;
  }

  /// Element-wise unary operator (`-buf`, `+buf`) with zero heap boxing.
  static QudsTypedBuffer applyUnaryOp(
    String op,
    QudsTypedBuffer buf,
    SourceSpan span,
  ) {
    if (op == '+') return buf.copy();
    if (op == '-') {
      final len = buf.length;
      final src = buf._data;
      switch (buf.kind) {
        case QudsTypedBufferKind.float32:
          final out = Float32List(len);
          for (var i = 0; i < len; i++) {
            out[i] = -src[i].toDouble();
          }
          return QudsTypedBuffer._(QudsTypedBufferKind.float32, out);
        case QudsTypedBufferKind.float64:
          final out = Float64List(len);
          for (var i = 0; i < len; i++) {
            out[i] = -src[i].toDouble();
          }
          return QudsTypedBuffer._(QudsTypedBufferKind.float64, out);
        case QudsTypedBufferKind.int32:
          final out = Int32List(len);
          for (var i = 0; i < len; i++) {
            out[i] = -src[i].toInt();
          }
          return QudsTypedBuffer._(QudsTypedBufferKind.int32, out);
        case QudsTypedBufferKind.uint8:
          final out = Int32List(len);
          for (var i = 0; i < len; i++) {
            out[i] = -src[i].toInt();
          }
          return QudsTypedBuffer._(QudsTypedBufferKind.int32, out);
      }
    }
    throw QudsRuntimeException(
      'Unary operator `$op` is not supported on `${buf.typeName}`.',
      span,
    );
  }

  /// Element-wise NumPy-style binary operator with scalar broadcasting (`+`, `-`, `*`, `/`, `%`, `**`, `==`, `!=`).
  static Object? applyBinaryOp(
    Object? left,
    String op,
    Object? right,
    SourceSpan span,
  ) {
    if (op == '==' || op == '!=') {
      if (left is QudsTypedBuffer && right is QudsTypedBuffer) {
        var eq = left.length == right.length;
        if (eq) {
          for (var i = 0; i < left.length; i++) {
            if (left._data[i] != right._data[i]) {
              eq = false;
              break;
            }
          }
        }
        return op == '==' ? eq : !eq;
      }
      return op == '!=';
    }

    if (left is QudsTypedBuffer && right is QudsTypedBuffer) {
      final len = left.length;
      if (right.length != len) {
        throw QudsRuntimeException(
          'Typed buffer length mismatch for `$op`: $len vs ${right.length}.',
          span,
        );
      }
      final bothF32 = left.kind == QudsTypedBufferKind.float32 &&
          right.kind == QudsTypedBufferKind.float32;
      final bothI32 = left.kind == QudsTypedBufferKind.int32 &&
          right.kind == QudsTypedBufferKind.int32 &&
          op != '/' &&
          op != '**';
      final lData = left._data;
      final rData = right._data;
      if (bothI32) {
        final out = Int32List(len);
        switch (op) {
          case '+':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toInt() + rData[i].toInt();
            }
          case '-':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toInt() - rData[i].toInt();
            }
          case '*':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toInt() * rData[i].toInt();
            }
          case '%':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toInt() % rData[i].toInt();
            }
          case '~/':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toInt() ~/ rData[i].toInt();
            }
          default:
            throw QudsRuntimeException(
              'Operator `$op` is not supported on `${left.typeName}`.',
              span,
            );
        }
        return QudsTypedBuffer._(QudsTypedBufferKind.int32, out);
      }
      if (bothF32) {
        final out = Float32List(len);
        switch (op) {
          case '+':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toDouble() + rData[i].toDouble();
            }
          case '-':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toDouble() - rData[i].toDouble();
            }
          case '*':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toDouble() * rData[i].toDouble();
            }
          case '/':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toDouble() / rData[i].toDouble();
            }
          case '%':
            for (var i = 0; i < len; i++) {
              out[i] = lData[i].toDouble() % rData[i].toDouble();
            }
          case '**':
            for (var i = 0; i < len; i++) {
              out[i] =
                  math.pow(lData[i].toDouble(), rData[i].toDouble()).toDouble();
            }
          default:
            throw QudsRuntimeException(
              'Operator `$op` is not supported on `${left.typeName}`.',
              span,
            );
        }
        return QudsTypedBuffer._(QudsTypedBufferKind.float32, out);
      }
      final out = Float64List(len);
      switch (op) {
        case '+':
          for (var i = 0; i < len; i++) {
            out[i] = lData[i].toDouble() + rData[i].toDouble();
          }
        case '-':
          for (var i = 0; i < len; i++) {
            out[i] = lData[i].toDouble() - rData[i].toDouble();
          }
        case '*':
          for (var i = 0; i < len; i++) {
            out[i] = lData[i].toDouble() * rData[i].toDouble();
          }
        case '/':
          for (var i = 0; i < len; i++) {
            out[i] = lData[i].toDouble() / rData[i].toDouble();
          }
        case '%':
          for (var i = 0; i < len; i++) {
            out[i] = lData[i].toDouble() % rData[i].toDouble();
          }
        case '**':
          for (var i = 0; i < len; i++) {
            out[i] =
                math.pow(lData[i].toDouble(), rData[i].toDouble()).toDouble();
          }
        default:
          throw QudsRuntimeException(
            'Operator `$op` is not supported on `${left.typeName}`.',
            span,
          );
      }
      return QudsTypedBuffer._(QudsTypedBufferKind.float64, out);
    }

    if (left is QudsTypedBuffer && right is num) {
      final len = left.length;
      final src = left._data;
      final r = right.toDouble();
      if (left.kind == QudsTypedBufferKind.int32 &&
          right is int &&
          op != '/' &&
          op != '**') {
        final out = Int32List(len);
        switch (op) {
          case '+':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toInt() + right;
            }
          case '-':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toInt() - right;
            }
          case '*':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toInt() * right;
            }
          case '%':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toInt() % right;
            }
          case '~/':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toInt() ~/ right;
            }
          default:
            throw QudsRuntimeException(
              'Operator `$op` is not supported on `${left.typeName}` and `int`.',
              span,
            );
        }
        return QudsTypedBuffer._(QudsTypedBufferKind.int32, out);
      }
      if (left.kind == QudsTypedBufferKind.float32) {
        final out = Float32List(len);
        switch (op) {
          case '+':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toDouble() + r;
            }
          case '-':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toDouble() - r;
            }
          case '*':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toDouble() * r;
            }
          case '/':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toDouble() / r;
            }
          case '%':
            for (var i = 0; i < len; i++) {
              out[i] = src[i].toDouble() % r;
            }
          case '**':
            for (var i = 0; i < len; i++) {
              out[i] = math.pow(src[i].toDouble(), r).toDouble();
            }
          default:
            throw QudsRuntimeException(
              'Operator `$op` is not supported on `${left.typeName}` and scalar.',
              span,
            );
        }
        return QudsTypedBuffer._(QudsTypedBufferKind.float32, out);
      }
      final out = Float64List(len);
      switch (op) {
        case '+':
          for (var i = 0; i < len; i++) {
            out[i] = src[i].toDouble() + r;
          }
        case '-':
          for (var i = 0; i < len; i++) {
            out[i] = src[i].toDouble() - r;
          }
        case '*':
          for (var i = 0; i < len; i++) {
            out[i] = src[i].toDouble() * r;
          }
        case '/':
          for (var i = 0; i < len; i++) {
            out[i] = src[i].toDouble() / r;
          }
        case '%':
          for (var i = 0; i < len; i++) {
            out[i] = src[i].toDouble() % r;
          }
        case '**':
          for (var i = 0; i < len; i++) {
            out[i] = math.pow(src[i].toDouble(), r).toDouble();
          }
        default:
          throw QudsRuntimeException(
            'Operator `$op` is not supported on `${left.typeName}` and scalar.',
            span,
          );
      }
      return QudsTypedBuffer._(QudsTypedBufferKind.float64, out);
    }

    if (left is num && right is QudsTypedBuffer) {
      final len = right.length;
      final src = right._data;
      final l = left.toDouble();
      if (right.kind == QudsTypedBufferKind.float32) {
        final out = Float32List(len);
        switch (op) {
          case '+':
            for (var i = 0; i < len; i++) {
              out[i] = l + src[i].toDouble();
            }
          case '-':
            for (var i = 0; i < len; i++) {
              out[i] = l - src[i].toDouble();
            }
          case '*':
            for (var i = 0; i < len; i++) {
              out[i] = l * src[i].toDouble();
            }
          case '/':
            for (var i = 0; i < len; i++) {
              out[i] = l / src[i].toDouble();
            }
          case '%':
            for (var i = 0; i < len; i++) {
              out[i] = l % src[i].toDouble();
            }
          case '**':
            for (var i = 0; i < len; i++) {
              out[i] = math.pow(l, src[i].toDouble()).toDouble();
            }
          default:
            throw QudsRuntimeException(
              'Operator `$op` is not supported on scalar and `${right.typeName}`.',
              span,
            );
        }
        return QudsTypedBuffer._(QudsTypedBufferKind.float32, out);
      }
      final out = Float64List(len);
      switch (op) {
        case '+':
          for (var i = 0; i < len; i++) {
            out[i] = l + src[i].toDouble();
          }
        case '-':
          for (var i = 0; i < len; i++) {
            out[i] = l - src[i].toDouble();
          }
        case '*':
          for (var i = 0; i < len; i++) {
            out[i] = l * src[i].toDouble();
          }
        case '/':
          for (var i = 0; i < len; i++) {
            out[i] = l / src[i].toDouble();
          }
        case '%':
          for (var i = 0; i < len; i++) {
            out[i] = l % src[i].toDouble();
          }
        case '**':
          for (var i = 0; i < len; i++) {
            out[i] = math.pow(l, src[i].toDouble()).toDouble();
          }
        default:
          throw QudsRuntimeException(
            'Operator `$op` is not supported on scalar and `${right.typeName}`.',
            span,
          );
      }
      return QudsTypedBuffer._(QudsTypedBufferKind.float64, out);
    }

    throw QudsRuntimeException(
      'Operator `$op` is not defined for `${left.runtimeType}` and `${right.runtimeType}`.',
      span,
    );
  }

  /// Resolves a property or bound method on this typed buffer.
  Object? resolveMember(String name, SourceSpan span) {
    switch (name) {
      case 'length':
        return length;
      case 'byteLength':
        return byteLength;
      case 'typeName':
        return typeName;
      case 'isEmpty':
        return length == 0;
      case 'isNotEmpty':
        return length > 0;
      case 'fill':
        return QudsNativeFunction('${kind.typeName}.fill', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! num) {
            throw QudsRuntimeException(
                '${kind.typeName}.fill(value) expects a number.', ctx.span);
          }
          fill(pos[0] as num);
          return this;
        }, isSync: true);
      case 'sum':
        return QudsNativeFunction('${kind.typeName}.sum', (pos, named, ctx) {
          return sum();
        }, isSync: true);
      case 'mean':
        return QudsNativeFunction('${kind.typeName}.mean', (pos, named, ctx) {
          return mean();
        }, isSync: true);
      case 'min':
        return QudsNativeFunction('${kind.typeName}.min', (pos, named, ctx) {
          return minValue(ctx.span);
        }, isSync: true);
      case 'max':
        return QudsNativeFunction('${kind.typeName}.max', (pos, named, ctx) {
          return maxValue(ctx.span);
        }, isSync: true);
      case 'norm':
        return QudsNativeFunction('${kind.typeName}.norm', (pos, named, ctx) {
          return norm();
        }, isSync: true);
      case 'dot':
        return QudsNativeFunction('${kind.typeName}.dot', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! QudsTypedBuffer) {
            throw QudsRuntimeException(
                '${kind.typeName}.dot(other) expects another typed buffer.',
                ctx.span);
          }
          return dot(pos[0] as QudsTypedBuffer, ctx.span);
        }, isSync: true);
      case 'scale':
        return QudsNativeFunction('${kind.typeName}.scale', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! num) {
            throw QudsRuntimeException(
                '${kind.typeName}.scale(factor) expects a number.', ctx.span);
          }
          return scaleInPlace(pos[0] as num);
        }, isSync: true);
      case 'addInPlace':
        return QudsNativeFunction('${kind.typeName}.addInPlace',
            (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! QudsTypedBuffer) {
            throw QudsRuntimeException(
                '${kind.typeName}.addInPlace(other) expects a typed buffer.',
                ctx.span);
          }
          return addInPlace(pos[0] as QudsTypedBuffer, ctx.span);
        }, isSync: true);
      case 'subInPlace':
        return QudsNativeFunction('${kind.typeName}.subInPlace',
            (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! QudsTypedBuffer) {
            throw QudsRuntimeException(
                '${kind.typeName}.subInPlace(other) expects a typed buffer.',
                ctx.span);
          }
          return subInPlace(pos[0] as QudsTypedBuffer, ctx.span);
        }, isSync: true);
      case 'mulInPlace':
        return QudsNativeFunction('${kind.typeName}.mulInPlace',
            (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! QudsTypedBuffer) {
            throw QudsRuntimeException(
                '${kind.typeName}.mulInPlace(other) expects a typed buffer.',
                ctx.span);
          }
          return mulInPlace(pos[0] as QudsTypedBuffer, ctx.span);
        }, isSync: true);
      case 'sin':
        return QudsNativeFunction(
            '${kind.typeName}.sin', (_, __, ___) => mapDouble(math.sin),
            isSync: true);
      case 'cos':
        return QudsNativeFunction(
            '${kind.typeName}.cos', (_, __, ___) => mapDouble(math.cos),
            isSync: true);
      case 'tan':
        return QudsNativeFunction(
            '${kind.typeName}.tan', (_, __, ___) => mapDouble(math.tan),
            isSync: true);
      case 'asin':
        return QudsNativeFunction(
            '${kind.typeName}.asin', (_, __, ___) => mapDouble(math.asin),
            isSync: true);
      case 'acos':
        return QudsNativeFunction(
            '${kind.typeName}.acos', (_, __, ___) => mapDouble(math.acos),
            isSync: true);
      case 'atan':
        return QudsNativeFunction(
            '${kind.typeName}.atan', (_, __, ___) => mapDouble(math.atan),
            isSync: true);
      case 'sqrt':
        return QudsNativeFunction(
            '${kind.typeName}.sqrt', (_, __, ___) => mapDouble(math.sqrt),
            isSync: true);
      case 'abs':
        return QudsNativeFunction(
            '${kind.typeName}.abs', (_, __, ___) => mapDouble((v) => v.abs()),
            isSync: true);
      case 'exp':
        return QudsNativeFunction(
            '${kind.typeName}.exp', (_, __, ___) => mapDouble(math.exp),
            isSync: true);
      case 'log':
        return QudsNativeFunction(
            '${kind.typeName}.log', (_, __, ___) => mapDouble(math.log),
            isSync: true);
      case 'floor':
        return QudsNativeFunction('${kind.typeName}.floor',
            (_, __, ___) => mapDouble((v) => v.floorToDouble()),
            isSync: true);
      case 'ceil':
        return QudsNativeFunction('${kind.typeName}.ceil',
            (_, __, ___) => mapDouble((v) => v.ceilToDouble()),
            isSync: true);
      case 'round':
        return QudsNativeFunction('${kind.typeName}.round',
            (_, __, ___) => mapDouble((v) => v.roundToDouble()),
            isSync: true);
      case 'pow':
        return QudsNativeFunction('${kind.typeName}.pow', (pos, named, ctx) {
          if (pos.isEmpty) {
            throw QudsRuntimeException(
                '${kind.typeName}.pow(exp) expects a number or buffer.',
                ctx.span);
          }
          return zipDouble(
              pos[0], (a, b) => math.pow(a, b).toDouble(), ctx.span);
        }, isSync: true);
      case 'clamp':
        return QudsNativeFunction('${kind.typeName}.clamp', (pos, named, ctx) {
          if (pos.length < 2 || pos[0] is! num || pos[1] is! num) {
            throw QudsRuntimeException(
                '${kind.typeName}.clamp(min, max) expects two numbers.',
                ctx.span);
          }
          return clampValues(
              (pos[0] as num).toDouble(), (pos[1] as num).toDouble());
        }, isSync: true);
      case 'slice':
        return QudsNativeFunction('${kind.typeName}.slice', (pos, named, ctx) {
          final st = pos.isNotEmpty && pos[0] is int ? pos[0] as int : 0;
          final en = pos.length > 1 && pos[1] is int ? pos[1] as int : null;
          return slice(st, en);
        }, isSync: true);
      case 'copy':
        return QudsNativeFunction('${kind.typeName}.copy', (_, __, ___) {
          return copy();
        }, isSync: true);
      case 'toList':
        return QudsNativeFunction('${kind.typeName}.toList', (_, __, ___) {
          return toList();
        }, isSync: true);
      default:
        throw QudsRuntimeException(
          '${kind.typeName} has no member `$name`.',
          span,
        );
    }
  }

  @override
  String toString() => '${kind.typeName}(length: $length, bytes: $byteLength)';
}

/// Constructs a built-in factory callable for `Float32Array` / `Float64Array` /
/// `Int32Array` / `Uint8Array` (accepts either integer length or `List<num>`).
QudsNativeFunction buildTypedBufferConstructor(
  QudsTypedBufferKind kind, {
  void Function(int bytes, SourceSpan span)? onAllocateBytes,
}) {
  return QudsNativeFunction(kind.typeName, (pos, named, ctx) {
    final span = ctx.span;
    if (pos.isEmpty) {
      return QudsTypedBuffer.fromIterable(kind, const []);
    }
    final arg = pos[0];
    if (arg is int) {
      if (arg < 0) {
        throw QudsRuntimeException(
          '${kind.typeName} length must be >= 0 (got $arg).',
          span,
        );
      }
      onAllocateBytes?.call(arg * kind.bytesPerElement, span);
      return switch (kind) {
        QudsTypedBufferKind.float32 => QudsTypedBuffer.float32(arg),
        QudsTypedBufferKind.float64 => QudsTypedBuffer.float64(arg),
        QudsTypedBufferKind.int32 => QudsTypedBuffer.int32(arg),
        QudsTypedBufferKind.uint8 => QudsTypedBuffer.uint8(arg),
      };
    }
    if (arg is List) {
      onAllocateBytes?.call(arg.length * kind.bytesPerElement, span);
      return QudsTypedBuffer.fromIterable(kind, arg);
    }
    if (arg is QudsTypedBuffer) {
      onAllocateBytes?.call(arg.length * kind.bytesPerElement, span);
      return QudsTypedBuffer.fromIterable(kind, arg.toList());
    }
    throw QudsRuntimeException(
      '${kind.typeName}(lengthOrList) expects an int length or List<num>.',
      span,
    );
  }, isSync: true);
}

/// Builds static NumPy-style factory members (`arange`, `linspace`, `zeros`,
/// `ones`, `full`, `from`) for a typed buffer namespace (e.g. `Float64Array.arange(150)`).
Map<String, Object?> buildTypedBufferStaticMembers(
  QudsTypedBufferKind kind, {
  void Function(int bytes, SourceSpan span)? onAllocateBytes,
}) {
  return {
    'zeros': QudsNativeFunction('${kind.typeName}.zeros', (pos, named, ctx) {
      final n = (pos.isNotEmpty && pos[0] is int) ? pos[0] as int : 0;
      if (n < 0) {
        throw QudsRuntimeException(
            '${kind.typeName}.zeros length must be >= 0.', ctx.span);
      }
      onAllocateBytes?.call(n * kind.bytesPerElement, ctx.span);
      return QudsTypedBuffer.full(kind, n, 0);
    }, isSync: true),
    'ones': QudsNativeFunction('${kind.typeName}.ones', (pos, named, ctx) {
      final n = (pos.isNotEmpty && pos[0] is int) ? pos[0] as int : 0;
      if (n < 0) {
        throw QudsRuntimeException(
            '${kind.typeName}.ones length must be >= 0.', ctx.span);
      }
      onAllocateBytes?.call(n * kind.bytesPerElement, ctx.span);
      return QudsTypedBuffer.full(kind, n, 1);
    }, isSync: true),
    'full': QudsNativeFunction('${kind.typeName}.full', (pos, named, ctx) {
      if (pos.length < 2 || pos[0] is! int || pos[1] is! num) {
        throw QudsRuntimeException(
          '${kind.typeName}.full(length, value) expects (int, num).',
          ctx.span,
        );
      }
      final n = pos[0] as int;
      if (n < 0) {
        throw QudsRuntimeException(
            '${kind.typeName}.full length must be >= 0.', ctx.span);
      }
      onAllocateBytes?.call(n * kind.bytesPerElement, ctx.span);
      return QudsTypedBuffer.full(kind, n, pos[1] as num);
    }, isSync: true),
    'arange': QudsNativeFunction('${kind.typeName}.arange', (pos, named, ctx) {
      if (pos.isEmpty) {
        throw QudsRuntimeException(
          '${kind.typeName}.arange(stop) or arange(start, stop, step?) expects 1 to 3 numbers.',
          ctx.span,
        );
      }
      final double start;
      final double stop;
      final double step;
      if (pos.length == 1) {
        start = 0.0;
        stop = (pos[0] as num).toDouble();
        step = 1.0;
      } else if (pos.length == 2) {
        start = (pos[0] as num).toDouble();
        stop = (pos[1] as num).toDouble();
        step = 1.0;
      } else {
        start = (pos[0] as num).toDouble();
        stop = (pos[1] as num).toDouble();
        step = (pos[2] as num).toDouble();
      }
      final buf = QudsTypedBuffer.arange(kind, start, stop, step, ctx.span);
      onAllocateBytes?.call(buf.byteLength, ctx.span);
      return buf;
    }, isSync: true),
    'linspace':
        QudsNativeFunction('${kind.typeName}.linspace', (pos, named, ctx) {
      if (pos.length < 3 ||
          pos[0] is! num ||
          pos[1] is! num ||
          pos[2] is! int) {
        throw QudsRuntimeException(
          '${kind.typeName}.linspace(start, end, count) expects (num, num, int).',
          ctx.span,
        );
      }
      final buf = QudsTypedBuffer.linspace(
        kind,
        (pos[0] as num).toDouble(),
        (pos[1] as num).toDouble(),
        pos[2] as int,
        ctx.span,
      );
      onAllocateBytes?.call(buf.byteLength, ctx.span);
      return buf;
    }, isSync: true),
    'from': QudsNativeFunction('${kind.typeName}.from', (pos, named, ctx) {
      if (pos.isEmpty || pos[0] is! Iterable) {
        throw QudsRuntimeException(
          '${kind.typeName}.from(iterable) expects an Iterable of numbers.',
          ctx.span,
        );
      }
      final buf =
          QudsTypedBuffer.fromIterable(kind, pos[0] as Iterable<Object?>);
      onAllocateBytes?.call(buf.byteLength, ctx.span);
      return buf;
    }, isSync: true),
  };
}
