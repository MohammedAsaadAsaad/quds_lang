/// Policy-gated native FFI bridge module (`quds:ffi`).
///
/// Denied by default under [QudsExecutionPolicy] (`allowFfi: false`). When
/// explicitly enabled, allows Quds scripts to open native C shared libraries
/// (optionally restricted by `allowedFfiLibraries`) and invoke typed C symbols
/// through `dart:ffi` without affecting web/editor builds.
library;

import 'exceptions.dart';
import 'ffi_backend_stub.dart' if (dart.library.ffi) 'ffi_backend_vm.dart'
    as backend;
import 'host_bridge.dart';
import 'policy.dart';
import 'values.dart';

/// Builds the virtual `quds:ffi` host module bound to [getPolicy].
QudsHostModule buildQudsFfiModule(QudsExecutionPolicy Function() getPolicy) {
  final handles = <int, backend.QudsNativeLibraryHandle>{};
  var nextId = 1;

  void requireFfiAllowed(QudsCallContext ctx, {String? libraryPath}) {
    final policy = getPolicy();
    if (!policy.allowFfi) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.permissionDenied,
        'Native FFI (`quds:ffi`) is disabled by execution policy `${policy.name}`.',
        ctx.span,
      );
    }
    if (libraryPath != null && policy.allowedFfiLibraries != null) {
      final allowed = policy.allowedFfiLibraries!;
      if (!allowed.contains('*') && !allowed.contains(libraryPath)) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.permissionDenied,
          'Native FFI library `$libraryPath` is not in allowedFfiLibraries.',
          ctx.span,
        );
      }
    }
  }

  backend.QudsNativeLibraryHandle resolveHandle(
      Object? rawId, QudsCallContext ctx) {
    if (rawId is! int) {
      throw QudsRuntimeException(
          'Expected integer FFI library handle.', ctx.span);
    }
    final handle = handles[rawId];
    if (handle == null) {
      throw QudsRuntimeException(
          'Invalid or closed FFI library handle `$rawId`.', ctx.span);
    }
    return handle;
  }

  return QudsHostModule(
    uri: 'quds:ffi',
    description: 'Policy-gated native C dynamic library FFI bridge.',
    exports: {
      'isSupported': QudsNativeFunction(
        'isSupported',
        (pos, named, ctx) => backend.isNativeFfiSupported,
        isSync: true,
      ),
      'open': QudsNativeFunction(
        'open',
        (pos, named, ctx) {
          if (pos.isEmpty || pos[0] is! String) {
            throw QudsRuntimeException(
                'ffi.open(path) expects a String library path.', ctx.span);
          }
          final path = pos[0] as String;
          requireFfiAllowed(ctx, libraryPath: path);
          try {
            final handle = backend.openNativeLibrary(path);
            final id = nextId++;
            handles[id] = handle;
            return id;
          } catch (err) {
            throw QudsRuntimeException(
                'Failed to open native library `$path`: $err', ctx.span);
          }
        },
        isSync: true,
      ),
      'callDouble1': QudsNativeFunction(
        'callDouble1',
        (pos, named, ctx) {
          requireFfiAllowed(ctx);
          if (pos.length < 3 || pos[1] is! String || pos[2] is! num) {
            throw QudsRuntimeException(
              'ffi.callDouble1(handle, symbol, x) expects (int, String, num).',
              ctx.span,
            );
          }
          final handle = resolveHandle(pos[0], ctx);
          return backend.invokeDouble1(
            handle,
            pos[1] as String,
            (pos[2] as num).toDouble(),
          );
        },
        isSync: true,
      ),
      'callDouble2': QudsNativeFunction(
        'callDouble2',
        (pos, named, ctx) {
          requireFfiAllowed(ctx);
          if (pos.length < 4 ||
              pos[1] is! String ||
              pos[2] is! num ||
              pos[3] is! num) {
            throw QudsRuntimeException(
              'ffi.callDouble2(handle, symbol, x, y) expects (int, String, num, num).',
              ctx.span,
            );
          }
          final handle = resolveHandle(pos[0], ctx);
          return backend.invokeDouble2(
            handle,
            pos[1] as String,
            (pos[2] as num).toDouble(),
            (pos[3] as num).toDouble(),
          );
        },
        isSync: true,
      ),
      'callInt1': QudsNativeFunction(
        'callInt1',
        (pos, named, ctx) {
          requireFfiAllowed(ctx);
          if (pos.length < 3 || pos[1] is! String || pos[2] is! int) {
            throw QudsRuntimeException(
              'ffi.callInt1(handle, symbol, x) expects (int, String, int).',
              ctx.span,
            );
          }
          final handle = resolveHandle(pos[0], ctx);
          return backend.invokeInt1(handle, pos[1] as String, pos[2] as int);
        },
        isSync: true,
      ),
      'callInt2': QudsNativeFunction(
        'callInt2',
        (pos, named, ctx) {
          requireFfiAllowed(ctx);
          if (pos.length < 4 ||
              pos[1] is! String ||
              pos[2] is! int ||
              pos[3] is! int) {
            throw QudsRuntimeException(
              'ffi.callInt2(handle, symbol, x, y) expects (int, String, int, int).',
              ctx.span,
            );
          }
          final handle = resolveHandle(pos[0], ctx);
          return backend.invokeInt2(
            handle,
            pos[1] as String,
            pos[2] as int,
            pos[3] as int,
          );
        },
        isSync: true,
      ),
      'close': QudsNativeFunction(
        'close',
        (pos, named, ctx) {
          requireFfiAllowed(ctx);
          if (pos.isEmpty) return null;
          final handle = resolveHandle(pos[0], ctx);
          backend.closeNativeLibrary(handle);
          handles.remove(pos[0]);
          return null;
        },
        isSync: true,
      ),
    },
  );
}
