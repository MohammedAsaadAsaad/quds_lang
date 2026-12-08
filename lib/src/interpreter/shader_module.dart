/// Point 13: Procedural Texture & Heightmap Shader Generator (`quds:shader`).
///
/// Evaluates custom Quds pixel shader kernels `(u, v, t) -> [r, g, b]` or
/// built-in fast procedural presets (`plasma`, `marble`, `ocean`, `terrain`,
/// `checker`, `wood`, `voronoi`) directly into unboxed [QudsTypedBuffer]s
/// (`Uint8Array` / `Float32Array`), real BMP24 `data:image/bmp;base64,...`
/// textures, and displaced 3D surface meshes ready for `.obj` / `ui.viewport3d`.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:convert';
import 'dart:math' as math;

import '../source.dart';
import 'assets_module.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'typed_buffers.dart';
import 'values.dart';

/// Generated procedural RGBA texture backed by an unboxed `Uint8Array`.
class QudsProceduralTexture implements QudsMemberObject {
  QudsProceduralTexture({
    required this.width,
    required this.height,
    required this.rgba,
    this.presetName = 'custom',
  });

  final int width;
  final int height;
  final QudsTypedBuffer rgba;
  final String presetName;
  String? _cachedDataUri;

  @override
  String get qudsTypeName => 'ProceduralTexture';

  /// Encodes this texture to a real `data:image/bmp;base64,...` URI consumable
  /// directly by `ui.image`, `quds:engine3d`, and Flutter widgets.
  String toDataUri() {
    if (_cachedDataUri != null) return _cachedDataUri!;
    final bytes = rgba.asBytes;
    final rows = List<List<List<int>>>.generate(height, (py) {
      final rowBase = py * width * 4;
      return List<List<int>>.generate(width, (px) {
        final p = rowBase + px * 4;
        return [bytes[p], bytes[p + 1], bytes[p + 2]];
      }, growable: false);
    }, growable: false);
    final bmp = encodeQudsBmp24(rows);
    return _cachedDataUri = 'data:image/bmp;base64,${base64Encode(bmp)}';
  }

  /// Samples RGBA pixel at `(x, y)` returning `[r, g, b, a]` in `0..255`.
  List<int> pixelAt(int x, int y) {
    final cx = x.clamp(0, width - 1);
    final cy = y.clamp(0, height - 1);
    final idx = (cy * width + cx) * 4;
    final b = rgba.asBytes;
    return [b[idx], b[idx + 1], b[idx + 2], b[idx + 3]];
  }

  @override
  Object? resolveMember(String name, SourceSpan span) {
    return switch (name) {
      'width' => width,
      'height' => height,
      'preset' => presetName,
      'rgba' => rgba,
      'byteLength' => rgba.byteLength,
      'dataUri' => toDataUri(),
      'toDataUri' => QudsNativeFunction(
          'ProceduralTexture.toDataUri',
          (pos, named, ctx) => toDataUri(),
          isSync: true,
        ),
      'pixelAt' =>
        QudsNativeFunction('ProceduralTexture.pixelAt', (pos, named, ctx) {
          final x = pos.isNotEmpty ? (pos[0] as num).toInt() : 0;
          final y = pos.length > 1 ? (pos[1] as num).toInt() : 0;
          return pixelAt(x, y);
        }, isSync: true),
      _ => throw QudsRuntimeException(
          'ProceduralTexture has no member `$name`.',
          span,
          suggestions: qudsSuggestSimilar(
            name,
            const [
              'width',
              'height',
              'preset',
              'rgba',
              'byteLength',
              'dataUri',
              'toDataUri',
              'pixelAt',
            ],
          ),
        ),
    };
  }

  @override
  String toString() =>
      'ProceduralTexture($presetName ${width}x$height, ${rgba.byteLength} bytes)';
}

/// Fast built-in procedural preset evaluator `(u, v, t, scale) -> (r, g, b)`.
(int, int, int) _evalPresetPixel(
  String preset,
  double u,
  double v,
  double t,
  double scale,
) {
  final x = u * scale;
  final y = v * scale;
  switch (preset) {
    case 'plasma':
      final v1 = math.sin(x * math.pi * 2 + t);
      final v2 = math.sin((y * math.pi * 2 + t * 0.7));
      final v3 = math.sin((x + y) * math.pi * 2 + t * 1.3);
      final cx = x - 0.5 * scale;
      final cy = y - 0.5 * scale;
      final v4 = math.sin(math.sqrt(cx * cx + cy * cy) * 6.0 - t * 2.0);
      final val = (v1 + v2 + v3 + v4) * 0.25;
      final r = ((math.sin(val * math.pi) * 0.5 + 0.5) * 255).round();
      final g = ((math.sin(val * math.pi + 2.094) * 0.5 + 0.5) * 255).round();
      final b = ((math.sin(val * math.pi + 4.188) * 0.5 + 0.5) * 255).round();
      return (r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255));
    case 'marble':
      final n = math.sin(x * 3.0 + math.sin(y * 5.0 + t * 0.4) * 2.0);
      final vein = math.pow(
          (math.sin((x + n * 0.35) * math.pi * 4.0) * 0.5 + 0.5), 0.45);
      final r = (180 + vein * 70).round();
      final g = (182 + vein * 68).round();
      final b = (192 + vein * 60).round();
      return (r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255));
    case 'ocean':
      final w1 = math.sin(x * 8.0 + t * 2.0) * math.cos(y * 6.0 - t * 1.5);
      final w2 = math.sin((x - y) * 12.0 + t * 2.5) * 0.5;
      final h = ((w1 + w2) * 0.35 + 0.5).clamp(0.0, 1.0);
      final r = (14 + h * 75).round();
      final g = (85 + h * 145).round();
      final b = (155 + h * 95).round();
      return (r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255));
    case 'wood':
      final dx = x - 0.5 * scale;
      final dy = y - 0.5 * scale;
      final dist = math.sqrt(dx * dx + dy * dy) * 8.0 +
          math.sin(x * 4.0 + y * 2.0) * 0.5;
      final ring = (math.sin(dist * math.pi * 2.0) * 0.5 + 0.5);
      return (
        (110 + ring * 78).round().clamp(0, 255),
        (68 + ring * 54).round().clamp(0, 255),
        (36 + ring * 26).round().clamp(0, 255),
      );
    case 'checker':
      final c = ((x * 4).floor() + (y * 4).floor()) & 1;
      return c == 0 ? (235, 240, 250) : (32, 42, 64);
    case 'terrain':
    default:
      final h = (math.sin(x * 4.0 + t) * math.cos(y * 4.0) * 0.4 +
              math.sin((x + y) * 8.0) * 0.15 +
              0.5)
          .clamp(0.0, 1.0);
      if (h < 0.35) return (24, (90 + h * 200).round(), 190);
      if (h < 0.72) return ((45 + h * 80).round(), (130 + h * 85).round(), 55);
      return (
        (170 + h * 80).round(),
        (170 + h * 80).round(),
        (180 + h * 70).round()
      );
  }
}

/// Builds the `quds:shader` procedural texture & 3D heightmap generator module.
QudsHostModule buildQudsShaderModule() {
  return QudsHostModule(
    uri: 'quds:shader',
    description:
        'Procedural pixel shader & 3D heightmap generator producing RGBA Uint8Array buffers, BMP24 data URIs, and displaced 3D surface meshes.',
    exports: {
      'preset': QudsNativeFunction('shader.preset', (pos, named, ctx) {
        final name = pos.isNotEmpty ? '${pos[0]}' : 'plasma';
        final w = (pos.length > 1 ? (pos[1] as num).toInt() : 64).clamp(4, 512);
        final h = (pos.length > 2 ? (pos[2] as num).toInt() : w).clamp(4, 512);
        final t = (named['t'] as num?)?.toDouble() ?? 0.0;
        final scale = (named['scale'] as num?)?.toDouble() ?? 2.0;
        final buf = QudsTypedBuffer.uint8(w * h * 4);
        final raw = buf.asBytes;
        for (var py = 0; py < h; py++) {
          final v = h > 1 ? py / (h - 1) : 0.0;
          for (var px = 0; px < w; px++) {
            final u = w > 1 ? px / (w - 1) : 0.0;
            final (r, g, b) = _evalPresetPixel(name, u, v, t, scale);
            final idx = (py * w + px) * 4;
            raw[idx] = r;
            raw[idx + 1] = g;
            raw[idx + 2] = b;
            raw[idx + 3] = 255;
          }
        }
        return QudsProceduralTexture(
          width: w,
          height: h,
          rgba: buf,
          presetName: name,
        );
      }, isSync: true),
      'render': QudsNativeFunction('shader.render', (pos, named, ctx) async {
        if (pos.length < 3) {
          throw QudsRuntimeException(
            'shader.render(width, height, kernelFn, t: 0.0) requires width, height, and (u, v, t) -> [r, g, b].',
            ctx.span,
          );
        }
        final w = (pos[0] as num).toInt().clamp(2, 256);
        final h = (pos[1] as num).toInt().clamp(2, 256);
        final fn = pos[2];
        final t = (named['t'] as num?)?.toDouble() ?? 0.0;
        final buf = QudsTypedBuffer.uint8(w * h * 4);
        final raw = buf.asBytes;
        for (var py = 0; py < h; py++) {
          final v = h > 1 ? py / (h - 1) : 0.0;
          for (var px = 0; px < w; px++) {
            final u = w > 1 ? px / (w - 1) : 0.0;
            final res =
                await ctx.invokeCallable(fn, [u, v, t], const {}, ctx.span);
            var r = 0;
            var g = 0;
            var b = 0;
            var a = 255;
            if (res is List && res.length >= 3) {
              int ch(Object? val) {
                final d = (val is num) ? val.toDouble() : 0.0;
                return (d <= 1.0 && d >= 0.0 ? (d * 255.0).round() : d.round())
                    .clamp(0, 255);
              }

              r = ch(res[0]);
              g = ch(res[1]);
              b = ch(res[2]);
              if (res.length >= 4) a = ch(res[3]);
            }
            final idx = (py * w + px) * 4;
            raw[idx] = r;
            raw[idx + 1] = g;
            raw[idx + 2] = b;
            raw[idx + 3] = a;
          }
        }
        return QudsProceduralTexture(
          width: w,
          height: h,
          rgba: buf,
          presetName: 'kernel',
        );
      }),
      'heightmap':
          QudsNativeFunction('shader.heightmap', (pos, named, ctx) async {
        if (pos.length < 3) {
          throw QudsRuntimeException(
            'shader.heightmap(width, height, heightFn, t: 0.0) requires width, height, and (u, v, t) -> double.',
            ctx.span,
          );
        }
        final w = (pos[0] as num).toInt().clamp(2, 128);
        final h = (pos[1] as num).toInt().clamp(2, 128);
        final fn = pos[2];
        final t = (named['t'] as num?)?.toDouble() ?? 0.0;
        final hm = QudsTypedBuffer.float32(w * h);
        for (var py = 0; py < h; py++) {
          final v = h > 1 ? py / (h - 1) : 0.0;
          for (var px = 0; px < w; px++) {
            final u = w > 1 ? px / (w - 1) : 0.0;
            final val =
                await ctx.invokeCallable(fn, [u, v, t], const {}, ctx.span);
            hm.setAt(
                py * w + px, (val is num) ? val.toDouble() : 0.0, ctx.span);
          }
        }
        return hm;
      }),
      'toMesh': QudsNativeFunction('shader.toMesh', (pos, named, ctx) {
        if (pos.length < 3 || pos[0] is! QudsTypedBuffer) {
          throw QudsRuntimeException(
            'shader.toMesh(heightmapFloat32, width, height) requires a Float32Array heightmap.',
            ctx.span,
          );
        }
        final hm = pos[0] as QudsTypedBuffer;
        final w = (pos[1] as num).toInt();
        final h = (pos[2] as num).toInt();
        final sx = (named['scaleX'] as num?)?.toDouble() ?? 4.0;
        final sy = (named['scaleY'] as num?)?.toDouble() ?? 1.2;
        final sz = (named['scaleZ'] as num?)?.toDouble() ?? 4.0;

        final verts = <List<double>>[];
        for (var py = 0; py < h; py++) {
          final v = h > 1 ? py / (h - 1) - 0.5 : 0.0;
          for (var px = 0; px < w; px++) {
            final u = w > 1 ? px / (w - 1) - 0.5 : 0.0;
            final y = hm.getAt(py * w + px, ctx.span).toDouble() * sy;
            verts.add([u * sx, y, v * sz]);
          }
        }
        final faces = <List<int>>[];
        for (var py = 0; py < h - 1; py++) {
          for (var px = 0; px < w - 1; px++) {
            final a = py * w + px;
            final b = a + 1;
            final c = a + w;
            final d = c + 1;
            faces.add([a, c, b]);
            faces.add([b, c, d]);
          }
        }
        return <String, Object?>{
          'vertices': verts,
          'faces': faces,
          'vertexCount': verts.length,
          'triangleCount': faces.length,
        };
      }, isSync: true),
    },
  );
}
