import 'package:flutter/services.dart';

/// Dynamically registers TrueType (`.ttf`) and OpenType (`.otf`) fonts bundled
/// inside a `.qapp` package (`assets/fonts/*.ttf`, `*.otf`, etc.) with Flutter's
/// runtime [FontLoader].
///
/// This keeps host runtimes like Quds Player completely app-agnostic while
/// allowing any `.qapp` package (e.g. a Mushaf shipping `AmiriQuran-Regular.ttf`,
/// a game shipping a pixel font, or a scientific app shipping math fonts) to
/// bring its own custom typography.
class QudsPackageFontLoader {
  QudsPackageFontLoader._();

  /// Cache of already-registered font family signatures (`family -> fingerprint`)
  /// so reopening the same `.qapp` does not redundantly reload font bytes.
  static final Map<String, String> _loadedSignatures = <String, String>{};

  /// Returns all font family names registered so far in this process.
  static Set<String> get loadedFamilies =>
      Set<String>.unmodifiable(_loadedSignatures.keys);

  /// Extracts candidate font family names from an asset path such as:
  /// - `assets/fonts/AmiriQuran-Regular.ttf` -> `['AmiriQuran', 'AmiriQuran-Regular']`
  /// - `assets/fonts/Cairo.ttf` -> `['Cairo']`
  /// - `fonts/Pixel_Bold.otf` -> `['Pixel_Bold']`
  static List<String> deriveFamilyNames(String assetPath) {
    final norm = assetPath.replaceAll('\\', '/').trim();
    if (norm.isEmpty) return const <String>[];
    final lower = norm.toLowerCase();
    if (!lower.endsWith('.ttf') && !lower.endsWith('.otf')) {
      return const <String>[];
    }
    final fileName = norm.split('/').last;
    final dot = fileName.lastIndexOf('.');
    final stem = (dot > 0 ? fileName.substring(0, dot) : fileName).trim();
    if (stem.isEmpty) return const <String>[];

    final out = <String>[];
    final dash = stem.indexOf('-');
    if (dash > 0) {
      final base = stem.substring(0, dash).trim();
      if (base.isNotEmpty) out.add(base);
    }
    if (!out.contains(stem)) {
      out.add(stem);
    }
    return out;
  }

  /// Scans [binaryAssets] for bundled `.ttf`/`.otf` fonts, groups multi-weight
  /// files by family name, and registers any new/updated families with Flutter's
  /// [FontLoader].
  ///
  /// Returns the list of family names that are available after loading.
  static Future<List<String>> loadFromBinaryAssets(
    Map<String, Uint8List> binaryAssets,
  ) async {
    if (binaryAssets.isEmpty) return const <String>[];

    final grouped = <String, List<Uint8List>>{};
    final keys = binaryAssets.keys.toList()..sort();
    for (final path in keys) {
      final bytes = binaryAssets[path];
      if (bytes == null || bytes.isEmpty) continue;
      final families = deriveFamilyNames(path);
      if (families.isEmpty) continue;
      for (final family in families) {
        grouped.putIfAbsent(family, () => <Uint8List>[]).add(bytes);
      }
    }

    if (grouped.isEmpty) return const <String>[];

    final available = <String>[];
    for (final entry in grouped.entries) {
      final family = entry.key;
      final blobs = entry.value;
      final sig = _fingerprint(blobs);
      if (_loadedSignatures[family] == sig) {
        available.add(family);
        continue;
      }
      final loader = FontLoader(family);
      for (final bytes in blobs) {
        loader.addFont(
          Future<ByteData>.value(ByteData.sublistView(bytes)),
        );
      }
      await loader.load();
      _loadedSignatures[family] = sig;
      available.add(family);
    }
    return available;
  }

  /// Clears the in-memory registration cache (intended for unit tests).
  static void resetCacheForTesting() {
    _loadedSignatures.clear();
  }

  static String _fingerprint(List<Uint8List> blobs) {
    final buf = StringBuffer();
    for (final b in blobs) {
      var hash = b.length;
      final step = b.length > 64 ? b.length ~/ 32 : 1;
      for (var i = 0; i < b.length; i += step) {
        hash = ((hash * 31) ^ b[i]) & 0x7FFFFFFF;
      }
      buf
        ..write(b.length)
        ..write(':')
        ..write(hash)
        ..write(';');
    }
    return buf.toString();
  }
}

/// Convenience top-level helper to dynamically load all `.ttf`/`.otf` fonts
/// bundled inside a `.qapp` workspace's [binaryAssets].
Future<List<String>> registerQappBundledFonts(
  Map<String, Uint8List> binaryAssets,
) =>
    QudsPackageFontLoader.loadFromBinaryAssets(binaryAssets);
