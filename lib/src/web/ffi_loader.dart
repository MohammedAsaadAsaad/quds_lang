/// Zero-Dart declarative native shared library loader powered by `dart:ffi`.
///
/// Reads `native:` entries from [QudsWebConfig] (`quds_web.yaml`) or
/// [QudsFrameworkManifest] (`framework.yaml`), opens the platform-appropriate
/// `.so` / `.dylib` / `.dll` via [ffi.DynamicLibrary.open], and exposes each
/// declared function as a [QudsHostModule] imported in Quds via
/// `use native:<name>`.
library;

import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import 'web_config.dart';

// C allocator typedefs for zero-extra-dependency UTF-8 string marshalling.
typedef _MallocNative = ffi.Pointer<ffi.Uint8> Function(ffi.IntPtr);
typedef _MallocDart = ffi.Pointer<ffi.Uint8> Function(int);
typedef _FreeNative = ffi.Void Function(ffi.Pointer<ffi.Uint8>);
typedef _FreeDart = void Function(ffi.Pointer<ffi.Uint8>);

// Standard C ABI native/Dart typedefs for zero-codegen runtime FFI dispatch.
typedef _V0 = ffi.Void Function();
typedef _DV0 = void Function();
typedef _I32Zero = ffi.Int32 Function();
typedef _DI32Zero = int Function();
typedef _I64Zero = ffi.Int64 Function();
typedef _DI64Zero = int Function();
typedef _F64Zero = ffi.Double Function();
typedef _DF64Zero = double Function();
typedef _S0 = ffi.Pointer<ffi.Uint8> Function();
typedef _DS0 = ffi.Pointer<ffi.Uint8> Function();

typedef _I32I32 = ffi.Int32 Function(ffi.Int32);
typedef _DI32I32 = int Function(int);
typedef _I64I64 = ffi.Int64 Function(ffi.Int64);
typedef _DI64I64 = int Function(int);
typedef _F64F64 = ffi.Double Function(ffi.Double);
typedef _DF64F64 = double Function(double);
typedef _F64I32 = ffi.Double Function(ffi.Int32);
typedef _DF64I32 = double Function(int);
typedef _I32F64 = ffi.Int32 Function(ffi.Double);
typedef _DI32F64 = int Function(double);
typedef _SI32 = ffi.Pointer<ffi.Uint8> Function(ffi.Int32);
typedef _DSI32 = ffi.Pointer<ffi.Uint8> Function(int);

// UTF-8 C-string input signatures.
typedef _VS = ffi.Void Function(ffi.Pointer<ffi.Uint8>);
typedef _DVS = void Function(ffi.Pointer<ffi.Uint8>);
typedef _I32S = ffi.Int32 Function(ffi.Pointer<ffi.Uint8>);
typedef _DI32S = int Function(ffi.Pointer<ffi.Uint8>);
typedef _I64S = ffi.Int64 Function(ffi.Pointer<ffi.Uint8>);
typedef _DI64S = int Function(ffi.Pointer<ffi.Uint8>);
typedef _F64S = ffi.Double Function(ffi.Pointer<ffi.Uint8>);
typedef _DF64S = double Function(ffi.Pointer<ffi.Uint8>);
typedef _SS = ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<ffi.Uint8>);
typedef _DSS = ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<ffi.Uint8>);
typedef _I32SS = ffi.Int32 Function(
    ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _DI32SS = int Function(ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _I64SS = ffi.Int64 Function(
    ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _DI64SS = int Function(ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _SSS = ffi.Pointer<ffi.Uint8> Function(
    ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _DSSS = ffi.Pointer<ffi.Uint8> Function(
    ffi.Pointer<ffi.Uint8>, ffi.Pointer<ffi.Uint8>);
typedef _I32SI32 = ffi.Int32 Function(ffi.Pointer<ffi.Uint8>, ffi.Int32);
typedef _DI32SI32 = int Function(ffi.Pointer<ffi.Uint8>, int);
typedef _SSI32 = ffi.Pointer<ffi.Uint8> Function(
    ffi.Pointer<ffi.Uint8>, ffi.Int32);
typedef _DSSI32 = ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<ffi.Uint8>, int);

typedef _I32I32I32 = ffi.Int32 Function(ffi.Int32, ffi.Int32);
typedef _DI32I32I32 = int Function(int, int);
typedef _I64I64I64 = ffi.Int64 Function(ffi.Int64, ffi.Int64);
typedef _DI64I64I64 = int Function(int, int);
typedef _F64I32I32 = ffi.Double Function(ffi.Int32, ffi.Int32);
typedef _DF64I32I32 = double Function(int, int);
typedef _F64F64F64 = ffi.Double Function(ffi.Double, ffi.Double);
typedef _DF64F64F64 = double Function(double, double);
typedef _F64I32F64 = ffi.Double Function(ffi.Int32, ffi.Double);
typedef _DF64I32F64 = double Function(int, double);
typedef _F64F64I32 = ffi.Double Function(ffi.Double, ffi.Int32);
typedef _DF64F64I32 = double Function(double, int);

typedef _I32ThreeI = ffi.Int32 Function(ffi.Int32, ffi.Int32, ffi.Int32);
typedef _DI32ThreeI = int Function(int, int, int);
typedef _F64ThreeI = ffi.Double Function(ffi.Int32, ffi.Int32, ffi.Int32);
typedef _DF64ThreeI = double Function(int, int, int);
typedef _F64ThreeF = ffi.Double Function(ffi.Double, ffi.Double, ffi.Double);
typedef _DF64ThreeF = double Function(double, double, double);
typedef _F64TwoIF = ffi.Double Function(ffi.Int32, ffi.Int32, ffi.Double);
typedef _DF64TwoIF = double Function(int, int, double);

typedef _I32FourI = ffi.Int32 Function(
    ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32);
typedef _DI32FourI = int Function(int, int, int, int);
typedef _F64FourF = ffi.Double Function(
    ffi.Double, ffi.Double, ffi.Double, ffi.Double);
typedef _DF64FourF = double Function(double, double, double, double);
typedef _F64FourI = ffi.Double Function(
    ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32);
typedef _DF64FourI = double Function(int, int, int, int);

/// Loads declarative native libraries from [QudsWebConfig.nativeLibraries]
/// or a framework manifest's `native:` map.
class QudsNativeFfiLoader {
  const QudsNativeFfiLoader._();

  static _MallocDart? _mallocFn;
  static _FreeDart? _freeFn;

  static void _ensureAllocator() {
    if (_mallocFn != null && _freeFn != null) return;
    final lib = Platform.isWindows
        ? ffi.DynamicLibrary.open('msvcrt.dll')
        : ffi.DynamicLibrary.process();
    _mallocFn = lib.lookupFunction<_MallocNative, _MallocDart>('malloc');
    _freeFn = lib.lookupFunction<_FreeNative, _FreeDart>('free');
  }

  static ffi.Pointer<ffi.Uint8> _allocCString(String value) {
    _ensureAllocator();
    final encoded = utf8.encode(value);
    final ptr = _mallocFn!(encoded.length + 1);
    if (ptr == ffi.nullptr) {
      throw StateError('Native malloc failed while encoding UTF-8 string.');
    }
    final view = ptr.asTypedList(encoded.length + 1);
    view.setAll(0, encoded);
    view[encoded.length] = 0;
    return ptr;
  }

  static void _freePtr(ffi.Pointer<ffi.Uint8> ptr) {
    if (ptr != ffi.nullptr && _freeFn != null) {
      _freeFn!(ptr);
    }
  }

  static R _withCString<R>(
    String value,
    R Function(ffi.Pointer<ffi.Uint8> ptr) fn,
  ) {
    final ptr = _allocCString(value);
    try {
      return fn(ptr);
    } finally {
      _freePtr(ptr);
    }
  }

  static R _withTwoCStrings<R>(
    String a,
    String b,
    R Function(ffi.Pointer<ffi.Uint8> pa, ffi.Pointer<ffi.Uint8> pb) fn,
  ) {
    final pa = _allocCString(a);
    ffi.Pointer<ffi.Uint8> pb = ffi.nullptr;
    try {
      pb = _allocCString(b);
      return fn(pa, pb);
    } finally {
      _freePtr(pb);
      _freePtr(pa);
    }
  }

  static List<QudsHostModule> loadAll(
    QudsWebConfig config, {
    required String rootDir,
    bool enforceCapabilities = false,
  }) =>
      loadSpecs(
        config.nativeLibraries,
        rootDir: rootDir,
        enforceCapabilities: enforceCapabilities,
      );

  static List<QudsHostModule> loadSpecs(
    Map<String, QudsNativeLibrarySpec> specs, {
    required String rootDir,
    bool enforceCapabilities = false,
  }) {
    final modules = <QudsHostModule>[];
    for (final spec in specs.values) {
      modules.add(loadLibrary(
        spec,
        rootDir: rootDir,
        enforceCapabilities: enforceCapabilities,
      ));
    }
    return modules;
  }

  static QudsHostModule loadLibrary(
    QudsNativeLibrarySpec spec, {
    required String rootDir,
    bool enforceCapabilities = false,
  }) {
    final relOrAbs = spec.pathForPlatform(Platform.operatingSystem);
    if (relOrAbs == null || relOrAbs.trim().isEmpty) {
      throw StateError(
        'No native library path configured for "${spec.name}" on '
        '${Platform.operatingSystem}.',
      );
    }

    final resolvedPath = _resolvePath(rootDir, relOrAbs);
    final dylib = ffi.DynamicLibrary.open(resolvedPath);
    final cap = enforceCapabilities ? 'native.${spec.name}' : null;

    final builder = QudsHostModule.builder(
      'native:${spec.name}',
      description: 'Declarative native FFI library loaded from $resolvedPath',
    );

    for (final fnSpec in spec.functions.values) {
      final invoker = _bindFunction(dylib, fnSpec);
      builder.function(
        fnSpec.name,
        (pos, named, ctx) {
          if (pos.length < fnSpec.paramTypes.length) {
            throw QudsRuntimeException(
              'native:${spec.name}.${fnSpec.name} expects '
              '${fnSpec.paramTypes.length} argument(s), got ${pos.length}.',
              ctx.span,
            );
          }
          return invoker(pos);
        },
        capability: cap,
        signature:
            '${fnSpec.name}(${fnSpec.paramTypes.join(', ')}) -> ${fnSpec.returnType}',
      );
    }

    return builder.build();
  }

  static String _resolvePath(String rootDir, String rawPath) {
    final f = File(rawPath);
    if (f.isAbsolute) return f.path;
    final cleanRoot = rootDir.endsWith(Platform.pathSeparator)
        ? rootDir.substring(0, rootDir.length - 1)
        : rootDir;
    return '$cleanRoot${Platform.pathSeparator}$rawPath';
  }

  static String _readCString(ffi.Pointer<ffi.Uint8> ptr) {
    if (ptr == ffi.nullptr) return '';
    final bytes = <int>[];
    var i = 0;
    while (true) {
      final b = ptr[i];
      if (b == 0) break;
      bytes.add(b);
      i++;
      if (i > 1024 * 1024) break; // 1MB safety cap
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static int _asInt(Object? v) => (v as num).toInt();
  static double _asDouble(Object? v) => (v as num).toDouble();
  static String _asString(Object? v) => v == null ? '' : '$v';

  static Object? Function(List<Object?> args) _bindFunction(
    ffi.DynamicLibrary lib,
    QudsNativeFunctionSpec spec,
  ) {
    final key = '${spec.returnType}(${spec.paramTypes.join(',')})';
    final sym = spec.symbol;

    switch (key) {
      case 'void()':
        final f = lib.lookupFunction<_V0, _DV0>(sym);
        return (_) {
          f();
          return null;
        };
      case 'int32()':
        final f = lib.lookupFunction<_I32Zero, _DI32Zero>(sym);
        return (_) => f();
      case 'int64()':
        final f = lib.lookupFunction<_I64Zero, _DI64Zero>(sym);
        return (_) => f();
      case 'double()':
        final f = lib.lookupFunction<_F64Zero, _DF64Zero>(sym);
        return (_) => f();
      case 'utf8()':
        final f = lib.lookupFunction<_S0, _DS0>(sym);
        return (_) => _readCString(f());

      case 'int32(int32)':
        final f = lib.lookupFunction<_I32I32, _DI32I32>(sym);
        return (a) => f(_asInt(a[0]));
      case 'int64(int64)':
        final f = lib.lookupFunction<_I64I64, _DI64I64>(sym);
        return (a) => f(_asInt(a[0]));
      case 'double(double)':
        final f = lib.lookupFunction<_F64F64, _DF64F64>(sym);
        return (a) => f(_asDouble(a[0]));
      case 'double(int32)':
        final f = lib.lookupFunction<_F64I32, _DF64I32>(sym);
        return (a) => f(_asInt(a[0]));
      case 'int32(double)':
        final f = lib.lookupFunction<_I32F64, _DI32F64>(sym);
        return (a) => f(_asDouble(a[0]));
      case 'utf8(int32)':
        final f = lib.lookupFunction<_SI32, _DSI32>(sym);
        return (a) => _readCString(f(_asInt(a[0])));

      case 'void(utf8)':
        final f = lib.lookupFunction<_VS, _DVS>(sym);
        return (a) => _withCString(_asString(a[0]), (p) {
              f(p);
              return null;
            });
      case 'int32(utf8)':
        final f = lib.lookupFunction<_I32S, _DI32S>(sym);
        return (a) => _withCString(_asString(a[0]), f);
      case 'int64(utf8)':
        final f = lib.lookupFunction<_I64S, _DI64S>(sym);
        return (a) => _withCString(_asString(a[0]), f);
      case 'double(utf8)':
        final f = lib.lookupFunction<_F64S, _DF64S>(sym);
        return (a) => _withCString(_asString(a[0]), f);
      case 'utf8(utf8)':
        final f = lib.lookupFunction<_SS, _DSS>(sym);
        return (a) => _withCString(_asString(a[0]), (p) => _readCString(f(p)));
      case 'int32(utf8,utf8)':
        final f = lib.lookupFunction<_I32SS, _DI32SS>(sym);
        return (a) => _withTwoCStrings(_asString(a[0]), _asString(a[1]), f);
      case 'int64(utf8,utf8)':
        final f = lib.lookupFunction<_I64SS, _DI64SS>(sym);
        return (a) => _withTwoCStrings(_asString(a[0]), _asString(a[1]), f);
      case 'utf8(utf8,utf8)':
        final f = lib.lookupFunction<_SSS, _DSSS>(sym);
        return (a) => _withTwoCStrings(
              _asString(a[0]),
              _asString(a[1]),
              (pa, pb) => _readCString(f(pa, pb)),
            );
      case 'int32(utf8,int32)':
        final f = lib.lookupFunction<_I32SI32, _DI32SI32>(sym);
        return (a) => _withCString(_asString(a[0]), (p) => f(p, _asInt(a[1])));
      case 'utf8(utf8,int32)':
        final f = lib.lookupFunction<_SSI32, _DSSI32>(sym);
        return (a) => _withCString(
            _asString(a[0]), (p) => _readCString(f(p, _asInt(a[1]))));

      case 'int32(int32,int32)':
        final f = lib.lookupFunction<_I32I32I32, _DI32I32I32>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]));
      case 'int64(int64,int64)':
        final f = lib.lookupFunction<_I64I64I64, _DI64I64I64>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]));
      case 'double(int32,int32)':
        final f = lib.lookupFunction<_F64I32I32, _DF64I32I32>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]));
      case 'double(double,double)':
        final f = lib.lookupFunction<_F64F64F64, _DF64F64F64>(sym);
        return (a) => f(_asDouble(a[0]), _asDouble(a[1]));
      case 'double(int32,double)':
        final f = lib.lookupFunction<_F64I32F64, _DF64I32F64>(sym);
        return (a) => f(_asInt(a[0]), _asDouble(a[1]));
      case 'double(double,int32)':
        final f = lib.lookupFunction<_F64F64I32, _DF64F64I32>(sym);
        return (a) => f(_asDouble(a[0]), _asInt(a[1]));

      case 'int32(int32,int32,int32)':
        final f = lib.lookupFunction<_I32ThreeI, _DI32ThreeI>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]), _asInt(a[2]));
      case 'double(int32,int32,int32)':
        final f = lib.lookupFunction<_F64ThreeI, _DF64ThreeI>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]), _asInt(a[2]));
      case 'double(double,double,double)':
        final f = lib.lookupFunction<_F64ThreeF, _DF64ThreeF>(sym);
        return (a) => f(_asDouble(a[0]), _asDouble(a[1]), _asDouble(a[2]));
      case 'double(int32,int32,double)':
        final f = lib.lookupFunction<_F64TwoIF, _DF64TwoIF>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]), _asDouble(a[2]));

      case 'int32(int32,int32,int32,int32)':
        final f = lib.lookupFunction<_I32FourI, _DI32FourI>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]), _asInt(a[2]), _asInt(a[3]));
      case 'double(int32,int32,int32,int32)':
        final f = lib.lookupFunction<_F64FourI, _DF64FourI>(sym);
        return (a) => f(_asInt(a[0]), _asInt(a[1]), _asInt(a[2]), _asInt(a[3]));
      case 'double(double,double,double,double)':
        final f = lib.lookupFunction<_F64FourF, _DF64FourF>(sym);
        return (a) => f(
              _asDouble(a[0]),
              _asDouble(a[1]),
              _asDouble(a[2]),
              _asDouble(a[3]),
            );

      default:
        throw UnsupportedError(
          'Unsupported declarative FFI signature "$key" for "${spec.name}". '
          'For custom C structs, expose it via a QudsWebPlugin in plugins/.',
        );
    }
  }
}
