import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Lightweight in-memory LRU cache that asynchronously decodes Base64 data-URI
/// image textures (`BMP`, `PNG`, `JPEG`, `WebP`) into GPU-ready [ui.Image]
/// handles for zero-jank 60fps 2D (`quds:viz`) and 3D (`quds:engine3d`)
/// canvas rendering.
class QudsTextureCache {
  QudsTextureCache._();
  static final QudsTextureCache instance = QudsTextureCache._();

  static const int _maxEntries = 64;

  final Map<String, ui.Image> _decoded = <String, ui.Image>{};
  final Map<String, List<VoidCallback>> _pending =
      <String, List<VoidCallback>>{};
  final Set<String> _failed = <String>{};

  int _version = 0;
  int get version => _version;

  /// Returns a cached [ui.Image] for [dataUri] if already decoded; otherwise
  /// triggers a one-time async decode and invokes [onDecoded] once ready.
  ui.Image? get(String? dataUri, {VoidCallback? onDecoded}) {
    if (dataUri == null || dataUri.isEmpty) return null;
    final key = _cacheKey(dataUri);
    final hit = _decoded[key];
    if (hit != null) {
      return hit;
    }
    if (_failed.contains(key)) return null;

    final waiters = _pending[key];
    if (waiters != null) {
      if (onDecoded != null && !waiters.contains(onDecoded)) {
        waiters.add(onDecoded);
      }
      return null;
    }

    _pending[key] = <VoidCallback>[if (onDecoded != null) onDecoded];
    _decodeAsync(key, dataUri);
    return null;
  }

  /// Resolves a texture key (`assets/crate.bmp`) against a scene's [textures]
  /// map and fetches the cached [ui.Image].
  ui.Image? resolve(
    String? textureKey,
    Map<String, String> textures, {
    VoidCallback? onDecoded,
  }) {
    if (textureKey == null || textureKey.isEmpty) return null;
    final dataUri = textures[textureKey] ??
        (textureKey.startsWith('data:image/') ? textureKey : null);
    return get(dataUri, onDecoded: onDecoded);
  }

  String _cacheKey(String dataUri) {
    final len = dataUri.length;
    if (len <= 96) return dataUri;
    return '$len:${dataUri.hashCode}:${dataUri.substring(0, 32)}:${dataUri.substring(len - 32)}';
  }

  Future<void> _decodeAsync(String key, String dataUri) async {
    try {
      final bytes = _decodeDataUriBytes(dataUri);
      if (bytes == null || bytes.isEmpty) {
        _failed.add(key);
        _pending.remove(key);
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();

      if (_decoded.length >= _maxEntries) {
        final oldest = _decoded.keys.first;
        _decoded.remove(oldest)?.dispose();
      }
      _decoded[key] = frame.image;
      _version++;

      final waiters = _pending.remove(key) ?? const <VoidCallback>[];
      for (final cb in waiters) {
        try {
          cb();
        } catch (_) {}
      }
    } catch (_) {
      _failed.add(key);
      _pending.remove(key);
    }
  }

  static Uint8List? _decodeDataUriBytes(String dataUri) {
    final comma = dataUri.indexOf(',');
    final payload = comma >= 0 ? dataUri.substring(comma + 1) : dataUri;
    if (payload.isEmpty) return null;
    return base64Decode(payload.trim());
  }
}
