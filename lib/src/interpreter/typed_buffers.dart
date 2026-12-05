/// High-performance unboxed Typed Buffers (`Float32Array`, `Float64Array`,
/// `Int32Array`, `Uint8Array`) backed directly by `dart:typed_data` for zero
/// per-element heap boxing inside Quds interpreter workloads (3D meshes,
/// shaders, audio PCM, matrix/vector math, and worker transfers).
library;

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
        });
      case 'sum':
        return QudsNativeFunction('${kind.typeName}.sum', (pos, named, ctx) {
          return sum();
        });
      case 'dot':
        return QudsNativeFunction('${kind.typeName}.dot', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! QudsTypedBuffer) {
            throw QudsRuntimeException(
                '${kind.typeName}.dot(other) expects another typed buffer.',
                ctx.span);
          }
          return dot(pos[0] as QudsTypedBuffer, ctx.span);
        });
      case 'scale':
        return QudsNativeFunction('${kind.typeName}.scale', (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! num) {
            throw QudsRuntimeException(
                '${kind.typeName}.scale(factor) expects a number.', ctx.span);
          }
          return scaleInPlace(pos[0] as num);
        });
      case 'addInPlace':
        return QudsNativeFunction('${kind.typeName}.addInPlace',
            (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! QudsTypedBuffer) {
            throw QudsRuntimeException(
                '${kind.typeName}.addInPlace(other) expects a typed buffer.',
                ctx.span);
          }
          return addInPlace(pos[0] as QudsTypedBuffer, ctx.span);
        });
      case 'slice':
        return QudsNativeFunction('${kind.typeName}.slice', (pos, named, ctx) {
          final st = pos.isNotEmpty && pos[0] is int ? pos[0] as int : 0;
          final en = pos.length > 1 && pos[1] is int ? pos[1] as int : null;
          return slice(st, en);
        });
      case 'copy':
        return QudsNativeFunction('${kind.typeName}.copy', (_, __, ___) {
          return copy();
        });
      case 'toList':
        return QudsNativeFunction('${kind.typeName}.toList', (_, __, ___) {
          return toList();
        });
      default:
        throw QudsRuntimeException(
          '${kind.typeName} has no member `$name`.',
          span,
        );
    }
  }

  @override
  String toString() =>
      '${kind.typeName}(length: $length, bytes: $byteLength)';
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
  });
}
