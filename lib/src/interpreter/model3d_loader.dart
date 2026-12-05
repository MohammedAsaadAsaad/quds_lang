/// Pure-Dart 3D model loaders for Wavefront `.obj` (including `vn` normals,
/// `vt` UVs, and `.mtl` material colors) and binary glTF 2.0 `.glb` assets
/// consumed by `quds:engine3d` (`scene.model(...)`) and `ui.viewport3d`.
///
/// Zero `dart:io` dependencies — works identically on Dart VM, Flutter
/// (Android/iOS/Desktop), and Web.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Parsed triangle-mesh geometry ready to attach to a `QudsMesh3D(kind: 'mesh')`
/// or `ui.viewport3d` model node.
class QudsModel3DData {
  const QudsModel3DData({
    required this.vertices,
    required this.indices,
    this.normals,
    this.uvs,
    this.faceColors,
    this.mtlFiles = const [],
  });

  /// Flat XYZ vertex coordinates `[x0, y0, z0, x1, y1, z1, ...]`.
  final List<double> vertices;

  /// Flat triangle vertex indices `[a0, b0, c0, ...]`.
  final List<int> indices;

  /// Optional flat XYZ per-vertex smooth normals `[nx0, ny0, nz0, ...]`,
  /// aligned 1:1 with [vertices].
  final List<double>? normals;

  /// Optional flat UV texture coordinates `[u0, v0, u1, v1, ...]`,
  /// aligned 1:1 with vertices.
  final List<double>? uvs;

  /// Optional per-triangle `#RRGGBB` hex colors (from `.mtl` `usemtl`/`Kd`),
  /// length `triangleCount`.
  final List<String>? faceColors;

  /// Referenced `.mtl` filenames declared via `mtllib` in a `.obj` source.
  final List<String> mtlFiles;

  int get vertexCount => vertices.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;
}

/// Extracts material diffuse colors (`Kd r g b` -> `#RRGGBB`) from a Wavefront
/// `.mtl` material library file.
Map<String, String> parseMtlColors(String mtlSource) {
  final out = <String, String>{};
  String? currentMat;
  for (final rawLine in const LineSplitter().convert(mtlSource)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line.split(RegExp(r'\s+'));
    if (parts.isEmpty) continue;
    if (parts[0] == 'newmtl' && parts.length >= 2) {
      currentMat = parts.sublist(1).join(' ').trim();
    } else if (parts[0] == 'Kd' && parts.length >= 4 && currentMat != null) {
      final r = double.tryParse(parts[1]);
      final g = double.tryParse(parts[2]);
      final b = double.tryParse(parts[3]);
      if (r != null && g != null && b != null) {
        final ri =
            (r.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0');
        final gi =
            (g.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0');
        final bi =
            (b.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0');
        out[currentMat] =
            '#${ri.toUpperCase()}${gi.toUpperCase()}${bi.toUpperCase()}';
      }
    }
  }
  return out;
}

/// Extracts `mtllib` filenames referenced by a Wavefront `.obj` text source.
List<String> extractObjMtlFiles(String objSource) {
  final libs = <String>[];
  for (final rawLine in const LineSplitter().convert(objSource)) {
    final line = rawLine.trim();
    if (line.startsWith('mtllib ')) {
      final libName = line.substring(7).trim();
      if (libName.isNotEmpty && !libs.contains(libName)) {
        libs.add(libName);
      }
    }
  }
  return libs;
}

/// Parses a Wavefront `.obj` text model into triangulated [QudsModel3DData].
///
/// Supports:
/// - `v x y z` positions, `vt u v` texture UVs, `vn nx ny nz` vertex normals
/// - positive & negative 1-based face indices (`f a b c`, `f a/t b/t c/t`,
///   `f a//n b//n c//n`, `f a/t/n ...`)
/// - automatic fan triangulation for quads and n-gons
/// - `mtllib` & `usemtl` material diffuse colors via [mtlColors]
/// - automatic area-weighted smooth per-vertex normals when `vn` is omitted
QudsModel3DData parseObjModel3D(
  String source, {
  bool normalize = true,
  int maxTriangles = 8000,
  Map<String, String> mtlColors = const {},
}) {
  final verts = <double>[];
  final rawUvs = <double>[];
  final rawNormals = <double>[];
  final indices = <int>[];
  final mtlFiles = <String>[];
  final faceColors = <String>[];
  var hasAnyFaceColor = false;

  // Optional per-vertex UV / normal accumulators indexed by vertex index.
  final vertUvMap = <int, (double, double)>{};
  final vertNormAccum = <int, List<double>>{};
  String? activeColor;

  for (final rawLine in const LineSplitter().convert(source)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line.split(RegExp(r'\s+'));
    if (parts.isEmpty) continue;

    switch (parts[0]) {
      case 'mtllib':
        if (parts.length >= 2) {
          final lib = parts.sublist(1).join(' ').trim();
          if (lib.isNotEmpty && !mtlFiles.contains(lib)) mtlFiles.add(lib);
        }
      case 'usemtl':
        if (parts.length >= 2) {
          final matName = parts.sublist(1).join(' ').trim();
          activeColor = mtlColors[matName];
        }
      case 'v':
        if (parts.length >= 4) {
          final x = double.tryParse(parts[1]);
          final y = double.tryParse(parts[2]);
          final z = double.tryParse(parts[3]);
          if (x != null && y != null && z != null) {
            verts.add(x);
            verts.add(y);
            verts.add(z);
          }
        }
      case 'vt':
        if (parts.length >= 3) {
          final u = double.tryParse(parts[1]);
          final v = double.tryParse(parts[2]);
          if (u != null && v != null) {
            rawUvs.add(u);
            rawUvs.add(v);
          }
        }
      case 'vn':
        if (parts.length >= 4) {
          final nx = double.tryParse(parts[1]);
          final ny = double.tryParse(parts[2]);
          final nz = double.tryParse(parts[3]);
          if (nx != null && ny != null && nz != null) {
            rawNormals.add(nx);
            rawNormals.add(ny);
            rawNormals.add(nz);
          }
        }
      case 'f':
        if (parts.length < 4) break;
        final vCount = verts.length ~/ 3;
        final vtCount = rawUvs.length ~/ 2;
        final vnCount = rawNormals.length ~/ 3;
        if (vCount == 0) break;
        final faceIdx = <int>[];
        for (var i = 1; i < parts.length; i++) {
          final comps = parts[i].split('/');
          final rawV = int.tryParse(comps[0]);
          if (rawV == null || rawV == 0) continue;
          final vIdx = rawV > 0 ? rawV - 1 : vCount + rawV;
          if (vIdx < 0 || vIdx >= vCount) continue;
          faceIdx.add(vIdx);

          if (comps.length >= 2 && comps[1].isNotEmpty && vtCount > 0) {
            final rawT = int.tryParse(comps[1]);
            if (rawT != null && rawT != 0) {
              final tIdx = rawT > 0 ? rawT - 1 : vtCount + rawT;
              if (tIdx >= 0 && tIdx < vtCount) {
                vertUvMap.putIfAbsent(
                  vIdx,
                  () => (rawUvs[tIdx * 2], rawUvs[tIdx * 2 + 1]),
                );
              }
            }
          }
          if (comps.length >= 3 && comps[2].isNotEmpty && vnCount > 0) {
            final rawN = int.tryParse(comps[2]);
            if (rawN != null && rawN != 0) {
              final nIdx = rawN > 0 ? rawN - 1 : vnCount + rawN;
              if (nIdx >= 0 && nIdx < vnCount) {
                final acc =
                    vertNormAccum.putIfAbsent(vIdx, () => [0.0, 0.0, 0.0]);
                acc[0] += rawNormals[nIdx * 3];
                acc[1] += rawNormals[nIdx * 3 + 1];
                acc[2] += rawNormals[nIdx * 3 + 2];
              }
            }
          }
        }
        if (faceIdx.length >= 3) {
          for (var i = 1; i < faceIdx.length - 1; i++) {
            if (indices.length ~/ 3 >= maxTriangles) break;
            indices.add(faceIdx[0]);
            indices.add(faceIdx[i]);
            indices.add(faceIdx[i + 1]);
            if (activeColor != null) {
              hasAnyFaceColor = true;
              faceColors.add(activeColor);
            } else {
              faceColors.add('');
            }
          }
        }
    }
  }

  final vCount = verts.length ~/ 3;
  List<double>? uvs;
  if (vertUvMap.isNotEmpty && vCount > 0) {
    uvs = List<double>.filled(vCount * 2, 0.0);
    vertUvMap.forEach((vIdx, uv) {
      uvs![vIdx * 2] = uv.$1;
      uvs[vIdx * 2 + 1] = uv.$2;
    });
  }

  List<double>? parsedNormals;
  if (vertNormAccum.isNotEmpty && vCount > 0) {
    parsedNormals = List<double>.filled(vCount * 3, 0.0);
    for (var i = 0; i < vCount; i++) {
      final acc = vertNormAccum[i];
      if (acc != null) {
        final len =
            math.sqrt(acc[0] * acc[0] + acc[1] * acc[1] + acc[2] * acc[2]);
        if (len > 1e-6) {
          parsedNormals[i * 3] = acc[0] / len;
          parsedNormals[i * 3 + 1] = acc[1] / len;
          parsedNormals[i * 3 + 2] = acc[2] / len;
        }
      }
    }
  }

  return _finalizeModel(
    verts,
    indices,
    normalize: normalize,
    parsedNormals: parsedNormals,
    uvs: uvs,
    faceColors: hasAnyFaceColor ? faceColors : null,
    mtlFiles: mtlFiles,
  );
}

/// Parses a binary glTF 2.0 (`.glb`) buffer into triangulated [QudsModel3DData].
///
/// Extracts `POSITION` (`VEC3` float32) and optional `indices` (`uint8`,
/// `uint16`, or `uint32`) across all mesh primitives in the GLB container,
/// and computes smooth per-vertex normals automatically.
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
      final decoded = jsonDecode(
        utf8.decode(Uint8List.sublistView(bytes, dataStart, dataEnd)),
      );
      if (decoded is Map) {
        jsonRoot = decoded.cast<String, Object?>();
      }
    } else if (chunkType == 0x004E4942) {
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

/// Computes area-weighted smooth per-vertex normals for a triangle mesh.
List<double> computeSmoothVertexNormals(
  List<double> verts,
  List<int> indices,
) {
  final vCount = verts.length ~/ 3;
  final normals = List<double>.filled(vCount * 3, 0.0);
  if (vCount == 0 || indices.length < 3) return normals;

  for (var i = 0; i + 2 < indices.length; i += 3) {
    final a = indices[i];
    final b = indices[i + 1];
    final c = indices[i + 2];
    if (a < 0 || b < 0 || c < 0 || a >= vCount || b >= vCount || c >= vCount) {
      continue;
    }
    final ax = verts[a * 3], ay = verts[a * 3 + 1], az = verts[a * 3 + 2];
    final bx = verts[b * 3], by = verts[b * 3 + 1], bz = verts[b * 3 + 2];
    final cx = verts[c * 3], cy = verts[c * 3 + 1], cz = verts[c * 3 + 2];
    final ux = bx - ax, uy = by - ay, uz = bz - az;
    final vx = cx - ax, vy = cy - ay, vz = cz - az;
    // Cross product magnitude is proportional to triangle area (area-weighted!)
    final nx = uy * vz - uz * vy;
    final ny = uz * vx - ux * vz;
    final nz = ux * vy - uy * vx;

    normals[a * 3] += nx;
    normals[a * 3 + 1] += ny;
    normals[a * 3 + 2] += nz;
    normals[b * 3] += nx;
    normals[b * 3 + 1] += ny;
    normals[b * 3 + 2] += nz;
    normals[c * 3] += nx;
    normals[c * 3 + 1] += ny;
    normals[c * 3 + 2] += nz;
  }

  for (var i = 0; i < vCount; i++) {
    final nx = normals[i * 3];
    final ny = normals[i * 3 + 1];
    final nz = normals[i * 3 + 2];
    final len = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (len > 1e-6) {
      normals[i * 3] = nx / len;
      normals[i * 3 + 1] = ny / len;
      normals[i * 3 + 2] = nz / len;
    } else {
      normals[i * 3 + 1] = 1.0;
    }
  }
  return normals;
}

QudsModel3DData _finalizeModel(
  List<double> verts,
  List<int> indices, {
  required bool normalize,
  List<double>? parsedNormals,
  List<double>? uvs,
  List<String>? faceColors,
  List<String> mtlFiles = const [],
}) {
  List<double> finalVerts = verts;
  if (normalize && verts.length >= 3) {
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
    finalVerts = normalized;
  }

  final computedNormals =
      parsedNormals ?? computeSmoothVertexNormals(finalVerts, indices);

  return QudsModel3DData(
    vertices: List<double>.unmodifiable(finalVerts),
    indices: List<int>.unmodifiable(indices),
    normals: List<double>.unmodifiable(computedNormals),
    uvs: uvs != null ? List<double>.unmodifiable(uvs) : null,
    faceColors:
        faceColors != null ? List<String>.unmodifiable(faceColors) : null,
    mtlFiles: List<String>.unmodifiable(mtlFiles),
  );
}
