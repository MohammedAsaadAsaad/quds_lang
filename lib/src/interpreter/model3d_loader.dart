/// Pure-Dart 3D model loaders for Wavefront `.obj` and binary glTF 2.0 `.glb`
/// assets consumed by `quds:engine3d` (`scene.model(...)`).
///
/// Zero `dart:io` dependencies — works identically on Dart VM, Flutter
/// (Android/iOS/Desktop), and Web.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Parsed triangle-mesh geometry ready to attach to a `QudsMesh3D(kind: 'mesh')`.
class QudsModel3DData {
  const QudsModel3DData({
    required this.vertices,
    required this.indices,
  });

  /// Flat XYZ vertex coordinates `[x0, y0, z0, x1, y1, z1, ...]`.
  final List<double> vertices;

  /// Flat triangle vertex indices `[a0, b0, c0, ...]`.
  final List<int> indices;

  int get vertexCount => vertices.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
}

/// Parses a Wavefront `.obj` text model into triangulated [QudsModel3DData].
///
/// Supports `v x y z`, positive & negative 1-based face indices (`f a b c`,
/// `f a/t b/t c/t`, `f a//n b//n c//n`, `f a/t/n ...`), and automatic fan
/// triangulation for quads and n-gons.
QudsModel3DData parseObjModel3D(
  String source, {
  bool normalize = true,
  int maxTriangles = 8000,
}) {
  final verts = <double>[];
  final indices = <int>[];

  for (final rawLine in const LineSplitter().convert(source)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line.split(RegExp(r'\s+'));
    if (parts.isEmpty) continue;

    if (parts[0] == 'v' && parts.length >= 4) {
      final x = double.tryParse(parts[1]);
      final y = double.tryParse(parts[2]);
      final z = double.tryParse(parts[3]);
      if (x != null && y != null && z != null) {
        verts.add(x);
        verts.add(y);
        verts.add(z);
      }
    } else if (parts[0] == 'f' && parts.length >= 4) {
      final vCount = verts.length ~/ 3;
      if (vCount == 0) continue;
      final faceIdx = <int>[];
      for (var i = 1; i < parts.length; i++) {
        final token = parts[i].split('/').first;
        final rawIdx = int.tryParse(token);
        if (rawIdx == null || rawIdx == 0) continue;
        final idx = rawIdx > 0 ? rawIdx - 1 : vCount + rawIdx;
        if (idx >= 0 && idx < vCount) {
          faceIdx.add(idx);
        }
      }
      if (faceIdx.length >= 3) {
        for (var i = 1; i < faceIdx.length - 1; i++) {
          if (indices.length ~/ 3 >= maxTriangles) break;
          indices.add(faceIdx[0]);
          indices.add(faceIdx[i]);
          indices.add(faceIdx[i + 1]);
        }
      }
    }
  }

  return _finalizeModel(verts, indices, normalize: normalize);
}

/// Parses a binary glTF 2.0 (`.glb`) buffer into triangulated [QudsModel3DData].
///
/// Extracts `POSITION` (`VEC3` float32) and optional `indices` (`uint8`,
/// `uint16`, or `uint32`) across all mesh primitives in the GLB container.
QudsModel3DData parseGlbModel3D(
  Uint8List bytes, {
  bool normalize = true,
  int maxTriangles = 8000,
}) {
  if (bytes.length < 20) {
    throw const FormatException('GLB data is too short to contain a header.');
  }
  final bd = ByteData.sublistView(bytes);
  final magic = bd.getUint32(0, Endian.little);
  if (magic != 0x46546C67) {
    throw const FormatException('Invalid GLB magic header (expected "glTF").');
  }
  final version = bd.getUint32(4, Endian.little);
  if (version != 2) {
    throw FormatException('Unsupported glTF version: $version (expected 2).');
  }

  Map<String, Object?>? jsonRoot;
  Uint8List? binChunk;

  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final chunkLen = bd.getUint32(offset, Endian.little);
    final chunkType = bd.getUint32(offset + 4, Endian.little);
    final dataStart = offset + 8;
    final dataEnd = math.min(bytes.length, dataStart + chunkLen);
    if (chunkType == 0x4E4F534A) {
      // JSON chunk
      final decoded = jsonDecode(
        utf8.decode(Uint8List.sublistView(bytes, dataStart, dataEnd)),
      );
      if (decoded is Map) {
        jsonRoot = decoded.cast<String, Object?>();
      }
    } else if (chunkType == 0x004E4942) {
      // BIN chunk
      binChunk = Uint8List.sublistView(bytes, dataStart, dataEnd);
    }
    offset = dataStart + chunkLen;
  }

  if (jsonRoot == null) {
    throw const FormatException('GLB file is missing its JSON chunk.');
  }

  final accessors = (jsonRoot['accessors'] as List? ?? const []);
  final bufferViews = (jsonRoot['bufferViews'] as List? ?? const []);
  final meshes = (jsonRoot['meshes'] as List? ?? const []);

  final outVerts = <double>[];
  final outIndices = <int>[];

  for (final rawMesh in meshes) {
    if (rawMesh is! Map) continue;
    final primitives = rawMesh['primitives'] as List? ?? const [];
    for (final rawPrim in primitives) {
      if (rawPrim is! Map) continue;
      final attrs = rawPrim['attributes'];
      if (attrs is! Map || attrs['POSITION'] is! num) continue;
      final posAccIdx = (attrs['POSITION'] as num).toInt();
      if (posAccIdx < 0 || posAccIdx >= accessors.length) continue;

      final posAcc = accessors[posAccIdx] as Map;
      final posBvIdx = (posAcc['bufferView'] as num?)?.toInt();
      final posCount = (posAcc['count'] as num?)?.toInt() ?? 0;
      if (posBvIdx == null ||
          posBvIdx < 0 ||
          posBvIdx >= bufferViews.length ||
          posCount <= 0 ||
          binChunk == null) {
        continue;
      }

      final posBv = bufferViews[posBvIdx] as Map;
      final bvOffset = (posBv['byteOffset'] as num?)?.toInt() ?? 0;
      final accOffset = (posAcc['byteOffset'] as num?)?.toInt() ?? 0;
      final stride = (posBv['byteStride'] as num?)?.toInt() ?? 12;
      final baseOffset = bvOffset + accOffset;
      final binBd = ByteData.sublistView(binChunk);
      final baseVertex = outVerts.length ~/ 3;

      for (var i = 0; i < posCount; i++) {
        final o = baseOffset + i * stride;
        if (o + 12 > binChunk.length) break;
        outVerts.add(binBd.getFloat32(o, Endian.little));
        outVerts.add(binBd.getFloat32(o + 4, Endian.little));
        outVerts.add(binBd.getFloat32(o + 8, Endian.little));
      }

      final addedCount = (outVerts.length ~/ 3) - baseVertex;
      if (rawPrim['indices'] is num) {
        final idxAccIdx = (rawPrim['indices'] as num).toInt();
        if (idxAccIdx >= 0 && idxAccIdx < accessors.length) {
          final idxAcc = accessors[idxAccIdx] as Map;
          final idxBvIdx = (idxAcc['bufferView'] as num?)?.toInt();
          final idxCount = (idxAcc['count'] as num?)?.toInt() ?? 0;
          final compType = (idxAcc['componentType'] as num?)?.toInt() ?? 5123;
          if (idxBvIdx != null &&
              idxBvIdx >= 0 &&
              idxBvIdx < bufferViews.length) {
            final idxBv = bufferViews[idxBvIdx] as Map;
            final idxBase = ((idxBv['byteOffset'] as num?)?.toInt() ?? 0) +
                ((idxAcc['byteOffset'] as num?)?.toInt() ?? 0);
            final elemSize = switch (compType) {
              5121 => 1, // UNSIGNED_BYTE
              5123 => 2, // UNSIGNED_SHORT
              5125 => 4, // UNSIGNED_INT
              _ => 2,
            };
            final triCount = idxCount ~/ 3;
            for (var t = 0; t < triCount; t++) {
              if (outIndices.length ~/ 3 >= maxTriangles) break;
              final o0 = idxBase + (t * 3) * elemSize;
              final o1 = o0 + elemSize;
              final o2 = o1 + elemSize;
              if (o2 + elemSize > binChunk.length) break;
              int readIdx(int o) => switch (compType) {
                    5121 => binBd.getUint8(o),
                    5123 => binBd.getUint16(o, Endian.little),
                    5125 => binBd.getUint32(o, Endian.little),
                    _ => binBd.getUint16(o, Endian.little),
                  };
              final a = readIdx(o0);
              final b = readIdx(o1);
              final c = readIdx(o2);
              if (a < addedCount && b < addedCount && c < addedCount) {
                outIndices.add(baseVertex + a);
                outIndices.add(baseVertex + b);
                outIndices.add(baseVertex + c);
              }
            }
          }
        }
      } else {
        for (var i = 0; i + 2 < addedCount; i += 3) {
          if (outIndices.length ~/ 3 >= maxTriangles) break;
          outIndices.add(baseVertex + i);
          outIndices.add(baseVertex + i + 1);
          outIndices.add(baseVertex + i + 2);
        }
      }
    }
  }

  return _finalizeModel(outVerts, outIndices, normalize: normalize);
}

/// Decodes a `data:model/gltf-binary;base64,...` URI or raw base64 `.glb` payload.
QudsModel3DData parseGlbBase64Model3D(
  String base64OrDataUri, {
  bool normalize = true,
  int maxTriangles = 8000,
}) {
  var raw = base64OrDataUri.trim();
  final commaIdx = raw.indexOf(',');
  if (raw.startsWith('data:') && commaIdx > 0) {
    raw = raw.substring(commaIdx + 1);
  }
  return parseGlbModel3D(
    base64Decode(raw),
    normalize: normalize,
    maxTriangles: maxTriangles,
  );
}

QudsModel3DData _finalizeModel(
  List<double> verts,
  List<int> indices, {
  required bool normalize,
}) {
  if (!normalize || verts.length < 3) {
    return QudsModel3DData(
      vertices: List<double>.unmodifiable(verts),
      indices: List<int>.unmodifiable(indices),
    );
  }
  var minX = double.infinity, maxX = double.negativeInfinity;
  var minY = double.infinity, maxY = double.negativeInfinity;
  var minZ = double.infinity, maxZ = double.negativeInfinity;
  for (var i = 0; i + 2 < verts.length; i += 3) {
    final x = verts[i], y = verts[i + 1], z = verts[i + 2];
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
    if (z < minZ) minZ = z;
    if (z > maxZ) maxZ = z;
  }
  final cx = (minX + maxX) * 0.5;
  final cy = (minY + maxY) * 0.5;
  final cz = (minZ + maxZ) * 0.5;
  final span = math.max(
    1e-6,
    math.max(maxX - minX, math.max(maxY - minY, maxZ - minZ)),
  );
  final inv = 1.0 / span;
  final normalized = List<double>.filled(verts.length, 0.0);
  for (var i = 0; i + 2 < verts.length; i += 3) {
    normalized[i] = (verts[i] - cx) * inv;
    normalized[i + 1] = (verts[i + 1] - cy) * inv;
    normalized[i + 2] = (verts[i + 2] - cz) * inv;
  }
  return QudsModel3DData(
    vertices: List<double>.unmodifiable(normalized),
    indices: List<int>.unmodifiable(indices),
  );
}
