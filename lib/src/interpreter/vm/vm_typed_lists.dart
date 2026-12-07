part of '../bytecode_vm.dart';

/// Fast unboxed growable 64-bit integer list backed by [Int64List] on native
/// platforms and fixed-length [List<int>] on JavaScript Web.
final class _QudsIntList {
  _QudsIntList() : data = _allocIntBuf(16);

  List<int> data;
  int length = 0;

  @pragma('vm:prefer-inline')
  List<int> grow() {
    final len = length;
    final grown = _allocIntBuf(len << 1);
    grown.setRange(0, len, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  List<int> ensureCapacity(int needed) {
    if (needed <= data.length) return data;
    var cap = data.length;
    while (cap < needed) {
      cap <<= 1;
    }
    final grown = _allocIntBuf(cap);
    grown.setRange(0, length, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  void add(int value) {
    final len = length;
    var buf = data;
    if (len == buf.length) buf = grow();
    buf[len] = value;
    length = len + 1;
  }

  List<Object?> toDartList() {
    final n = length;
    final src = data;
    final out = List<Object?>.filled(n, null, growable: true);
    for (var i = 0; i < n; i++) {
      out[i] = src[i];
    }
    return out;
  }
}

/// Fast unboxed growable 64-bit float list backed by [Float64List].
final class _QudsFloatList {
  _QudsFloatList() : data = Float64List(16);

  Float64List data;
  int length = 0;

  @pragma('vm:prefer-inline')
  Float64List grow() {
    final len = length;
    final grown = Float64List(len << 1);
    grown.setRange(0, len, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  Float64List ensureCapacity(int needed) {
    if (needed <= data.length) return data;
    var cap = data.length;
    while (cap < needed) {
      cap <<= 1;
    }
    final grown = Float64List(cap);
    grown.setRange(0, length, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  void add(double value) {
    final len = length;
    var buf = data;
    if (len == buf.length) buf = grow();
    buf[len] = value;
    length = len + 1;
  }

  List<Object?> toDartList() {
    final n = length;
    final copy = Float64List(n);
    if (n > 0) copy.setRange(0, n, data);
    return QudsTypedFloatList.fromBuffer(copy, n);
  }
}

/// Dynamic-safe, zero-boxing growable numeric list returned by Tier-1 VM loops.
///
/// Keeps elements unboxed in a contiguous [Float64List] so `quds:math` SDK
/// intrinsics (`mean`, `stddev`, `median`, `fft`, etc.) can read it with zero
/// per-element heap unboxing, while transparently promoting to a boxed
/// `List<Object?>` if user code ever stores an `int`, `String`, `null`, or
/// other non-`double` value (guaranteeing zero `TypeError` regressions).
final class QudsTypedFloatList extends ListBase<Object?> {
  QudsTypedFloatList.empty()
      : _data = Float64List(0),
        _length = 0;

  QudsTypedFloatList.fromBuffer(Float64List buffer, int length)
      : _data = buffer,
        _length = length;

  Float64List? _data;
  int _length;
  List<Object?>? _boxed;

  /// Raw backing [Float64List] when still unboxed (`null` if promoted).
  Float64List? get unboxedFloat64Raw => _boxed == null ? _data : null;

  /// Contiguous [Float64List] over `[0..length)` when still unboxed.
  /// Avoids `Float64List.sublistView` so Dart AOT preserves monomorphic
  /// `_Float64List` dispatch across `QudsBytecodeVm` register banks.
  Float64List? get unboxedFloat64View {
    if (_boxed != null) return null;
    final buf = _data!;
    if (_length == buf.length) return buf;
    final out = Float64List(_length);
    out.setRange(0, _length, buf);
    return out;
  }

  /// Adopts the unboxed [Float64List] buffer of a freshly-produced Tier-1
  /// [other] list into this empty list in O(1) without boxing or breaking
  /// existing object references/aliases to `this`.
  bool adoptUnboxedFrom(QudsTypedFloatList other) {
    if (_boxed != null || _length != 0 || other._boxed != null) return false;
    _data = other._data;
    _length = other._length;
    other._data = Float64List(0);
    other._length = 0;
    return true;
  }

  List<Object?> _promote() {
    final existing = _boxed;
    if (existing != null) return existing;
    final n = _length;
    final src = _data!;
    final out = List<Object?>.filled(n, null, growable: true);
    for (var i = 0; i < n; i++) {
      out[i] = src[i];
    }
    _boxed = out;
    _data = null;
    return out;
  }

  @override
  int get length => _boxed != null ? _boxed!.length : _length;

  @override
  set length(int newLength) {
    final boxed = _boxed;
    if (boxed != null) {
      boxed.length = newLength;
      return;
    }
    if (newLength <= _length) {
      _length = newLength;
      return;
    }
    _promote().length = newLength;
  }

  @override
  Object? operator [](int index) {
    final boxed = _boxed;
    if (boxed != null) return boxed[index];
    RangeError.checkValidIndex(index, this, 'index', _length);
    return _data![index];
  }

  @override
  void operator []=(int index, Object? value) {
    final boxed = _boxed;
    if (boxed != null) {
      boxed[index] = value;
      return;
    }
    RangeError.checkValidIndex(index, this, 'index', _length);
    if (value is double) {
      _data![index] = value;
      return;
    }
    _promote()[index] = value;
  }

  @override
  void add(Object? element) {
    final boxed = _boxed;
    if (boxed != null) {
      boxed.add(element);
      return;
    }
    if (element is double) {
      var buf = _data!;
      final len = _length;
      if (len == buf.length) {
        final nextCap = len == 0 ? 16 : len << 1;
        final grown = Float64List(nextCap);
        grown.setRange(0, len, buf);
        buf = grown;
        _data = buf;
      }
      buf[len] = element;
      _length = len + 1;
      return;
    }
    _promote().add(element);
  }
}
