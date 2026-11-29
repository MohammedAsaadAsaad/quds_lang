/// Zero-Dart declarative native shared library loader powered by `dart:ffi`.
///
/// Reads `native:` entries from [QudsWebConfig] (`quds_web.yaml`), opens the
/// platform-appropriate `.so` / `.dylib` / `.dll` via [ffi.DynamicLibrary.open],
/// and exposes each declared function as a [QudsHostModule] imported in Quds via
/// `use native:<name>`.
library;

import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import '../interpreter/exceptions.dart';
import '../interpreter/host_bridge.dart';
import 'web_config.dart';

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

/// Loads declarative native libraries from [QudsWebConfig.nativeLibraries].
class QudsNativeFfiLoader {
  const QudsNativeFfiLoader._();

  static List<QudsHostModule> loadAll(
    QudsWebConfig config, {
    required String rootDir,
    bool enforceCapabilities = false,
  }) {
    final modules = <QudsHostModule>[];
    for (final spec in config.nativeLibraries.values) {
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
