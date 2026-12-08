/// Native `dart:ffi` backend for desktop/mobile VM platforms.
library;

import 'dart:ffi' as ffi;

typedef _NativeD1 = ffi.Double Function(ffi.Double);
typedef _DartD1 = double Function(double);
typedef _NativeD2 = ffi.Double Function(ffi.Double, ffi.Double);
typedef _DartD2 = double Function(double, double);
typedef _NativeI1 = ffi.Int32 Function(ffi.Int32);
typedef _DartI1 = int Function(int);
typedef _NativeI2 = ffi.Int32 Function(ffi.Int32, ffi.Int32);
typedef _DartI2 = int Function(int, int);

class QudsNativeLibraryHandle {
  QudsNativeLibraryHandle(this.path, this.library);

  final String path;
  final ffi.DynamicLibrary library;
  bool isClosed = false;

  final Map<String, _DartD1> _d1Cache = {};
  final Map<String, _DartD2> _d2Cache = {};
  final Map<String, _DartI1> _i1Cache = {};
  final Map<String, _DartI2> _i2Cache = {};
}

bool get isNativeFfiSupported => true;

QudsNativeLibraryHandle openNativeLibrary(String libraryPath) {
  final lib = libraryPath == 'process'
      ? ffi.DynamicLibrary.process()
      : ffi.DynamicLibrary.open(libraryPath);
  return QudsNativeLibraryHandle(libraryPath, lib);
}

double invokeDouble1(
  QudsNativeLibraryHandle handle,
  String symbol,
  double arg0,
) {
  if (handle.isClosed) {
    throw StateError('FFI library `${handle.path}` has been closed.');
  }
  final fn = handle._d1Cache.putIfAbsent(
    symbol,
    () => handle.library.lookupFunction<_NativeD1, _DartD1>(symbol),
  );
  return fn(arg0);
}

double invokeDouble2(
  QudsNativeLibraryHandle handle,
  String symbol,
  double arg0,
  double arg1,
) {
  if (handle.isClosed) {
    throw StateError('FFI library `${handle.path}` has been closed.');
  }
  final fn = handle._d2Cache.putIfAbsent(
    symbol,
    () => handle.library.lookupFunction<_NativeD2, _DartD2>(symbol),
  );
  return fn(arg0, arg1);
}

int invokeInt1(
  QudsNativeLibraryHandle handle,
  String symbol,
  int arg0,
) {
  if (handle.isClosed) {
    throw StateError('FFI library `${handle.path}` has been closed.');
  }
  final fn = handle._i1Cache.putIfAbsent(
    symbol,
    () => handle.library.lookupFunction<_NativeI1, _DartI1>(symbol),
  );
  return fn(arg0);
}

int invokeInt2(
  QudsNativeLibraryHandle handle,
  String symbol,
  int arg0,
  int arg1,
) {
  if (handle.isClosed) {
    throw StateError('FFI library `${handle.path}` has been closed.');
  }
  final fn = handle._i2Cache.putIfAbsent(
    symbol,
    () => handle.library.lookupFunction<_NativeI2, _DartI2>(symbol),
  );
  return fn(arg0, arg1);
}

void closeNativeLibrary(QudsNativeLibraryHandle handle) {
  handle.isClosed = true;
  handle._d1Cache.clear();
  handle._d2Cache.clear();
  handle._i1Cache.clear();
  handle._i2Cache.clear();
}
