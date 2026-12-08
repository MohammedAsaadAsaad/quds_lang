/// Stub FFI backend for Web / Wasm platforms without `dart:ffi`.
/// Keeps `lib/editor_engine.dart` and Web builds 100% free of `dart:ffi`/`dart:io`.
library;

class QudsNativeLibraryHandle {
  QudsNativeLibraryHandle._();
  bool get isClosed => true;
}

bool get isNativeFfiSupported => false;

QudsNativeLibraryHandle openNativeLibrary(String libraryPath) =>
    throw UnsupportedError('Native FFI is not available on this platform.');

double invokeDouble1(
        QudsNativeLibraryHandle handle, String symbol, double arg0) =>
    throw UnsupportedError('Native FFI is not available on this platform.');

double invokeDouble2(QudsNativeLibraryHandle handle, String symbol, double arg0,
        double arg1) =>
    throw UnsupportedError('Native FFI is not available on this platform.');

int invokeInt1(QudsNativeLibraryHandle handle, String symbol, int arg0) =>
    throw UnsupportedError('Native FFI is not available on this platform.');

int invokeInt2(
        QudsNativeLibraryHandle handle, String symbol, int arg0, int arg1) =>
    throw UnsupportedError('Native FFI is not available on this platform.');

void closeNativeLibrary(QudsNativeLibraryHandle handle) {}
