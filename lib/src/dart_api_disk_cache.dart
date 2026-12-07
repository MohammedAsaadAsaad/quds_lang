/// Persistent compressed disk cache for parsed [DartSurface] metadata.
///
/// Keyed by cache-key SHA-256 and validated against the exact transitive
/// `path:mtime:size` stamp of every source file read to construct the surface.
/// Any edit, rename, or split of an exported `.dart` file invalidates the entry
/// automatically on the next load.
library;

import 'dart:convert';
import 'dart:io';

import 'dart_api.dart';
import 'hash.dart';

const _cacheSchemaVersion = 'dart-surface-v2';

File? _diskCacheFile(String key, String? cacheDir) {
  if (cacheDir == null || cacheDir.isEmpty) return null;
  final digest = sha256Hex(utf8.encode('$_cacheSchemaVersion|$key'));
  return File('$cacheDir${Platform.pathSeparator}$digest.json.gz');
}

/// Attempts to load a cached [DartSurface] and its transitive file list from disk.
/// Returns `null` if missing, corrupt, schema-mismatched, or stale.
(DartSurface surface, List<String> files, String stamp)?
    readDartSurfaceDiskCache(
  String key,
  String? cacheDir,
  String Function(List<String> files) computeStamp,
) {
  final file = _diskCacheFile(key, cacheDir);
  if (file == null || !file.existsSync()) return null;
  try {
    final decodedBytes = gzip.decode(file.readAsBytesSync());
    final raw = jsonDecode(utf8.decode(decodedBytes));
    if (raw is! Map<String, Object?>) return null;
    if (raw['v'] != _cacheSchemaVersion) return null;
    final storedStamp = raw['stamp'] as String?;
    final rawFiles = raw['files'] as List<Object?>?;
    if (storedStamp == null || rawFiles == null) return null;
    final files = [for (final f in rawFiles) f as String];
    if (computeStamp(files) != storedStamp) return null;
    final surfaceMap = raw['surface'] as Map<String, Object?>?;
    if (surfaceMap == null) return null;
    return (_decodeSurface(surfaceMap), files, storedStamp);
  } catch (_) {
    return null;
  }
}

/// Persists [surface] alongside its transitive [files] and [stamp] to disk.
void writeDartSurfaceDiskCache(
  String key,
  String? cacheDir,
  DartSurface surface,
  List<String> files,
  String stamp,
) {
  final file = _diskCacheFile(key, cacheDir);
  if (file == null) return;
  try {
    file.parent.createSync(recursive: true);
    final payload = <String, Object?>{
      'v': _cacheSchemaVersion,
      'stamp': stamp,
      'files': files,
      'surface': _encodeSurface(surface),
    };
    final bytes = gzip.encode(utf8.encode(jsonEncode(payload)));
    final tmp = File('${file.path}.tmp.$pid');
    tmp.writeAsBytesSync(bytes, flush: false);
    tmp.renameSync(file.path);
  } catch (_) {
    // Best-effort cache write; read-only directories silently skip persistence.
  }
}

Map<String, Object?> _encodeSurface(DartSurface s) => {
      'n': {for (final e in s.names.entries) e.key: _encodeTop(e.value)},
      't': {for (final e in s.types.entries) e.key: _encodeShape(e.value)},
      'dl': s.declarationLibraries,
      'lu': s.libraryUris,
      'a': {
        for (final e in s.aliases.entries) e.key: [e.value.$1, e.value.$2],
      },
      'u': s.hasUnresolvedExports,
    };

DartSurface _decodeSurface(Map<String, Object?> m) {
  final namesRaw = (m['n'] as Map<String, Object?>?) ?? const {};
  final typesRaw = (m['t'] as Map<String, Object?>?) ?? const {};
  final dlRaw = (m['dl'] as Map<String, Object?>?) ?? const {};
  final luRaw = (m['lu'] as Map<String, Object?>?) ?? const {};
  final aliasesRaw = (m['a'] as Map<String, Object?>?) ?? const {};
  return DartSurface(
    {
      for (final e in namesRaw.entries)
        e.key: _decodeTop(e.value! as Map<String, Object?>),
    },
    {
      for (final e in typesRaw.entries)
        e.key: _decodeShape(e.value! as Map<String, Object?>),
    },
    declarationLibraries: {
      for (final e in dlRaw.entries) e.key: e.value! as String,
    },
    libraryUris: {
      for (final e in luRaw.entries) e.key: e.value! as String,
    },
    aliases: {
      for (final e in aliasesRaw.entries)
        e.key: _decodeAlias(e.value! as List<Object?>),
    },
    hasUnresolvedExports: (m['u'] as bool?) ?? false,
  );
}

(Map<String, String>, String) _decodeAlias(List<Object?> list) {
  final rawTp = list[0]! as Map<String, Object?>;
  return (
    {for (final e in rawTp.entries) e.key: e.value! as String},
    list[1]! as String,
  );
}

Map<String, Object?> _encodeTop(DartTop t) => {
      'n': t.name,
      't': t.type,
      if (t.parameters.isNotEmpty)
        'p': [
          for (final p in t.parameters) [p.$1, p.$2],
        ],
      if (t.optional != 0) 'o': t.optional,
      if (t.typeParameters.isNotEmpty) 'tp': t.typeParameters,
      if (t.namedParameters.isNotEmpty) 'np': t.namedParameters.toList(),
      if (t.optionalNames.isNotEmpty) 'on': t.optionalNames.toList(),
      if (t.constant) 'c': true,
      if (t.number != null) 'num': t.number,
      if (t.integer != null) 'int': t.integer,
      if (t.isType) 'it': true,
      if (t.callable) 'ca': true,
      if (t.documentation != null) 'd': t.documentation,
      if (t.file.isNotEmpty) 'f': t.file,
      if (t.line != 0) 'l': t.line,
      if (t.column != 0) 'col': t.column,
      if (t.offset != 0) 'off': t.offset,
    };

DartTop _decodeTop(Map<String, Object?> m) => DartTop(
      name: m['n']! as String,
      type: m['t']! as String,
      parameters: _decodeParams(m['p'] as List<Object?>?),
      optional: (m['o'] as int?) ?? 0,
      typeParameters: _decodeStrMap(m['tp'] as Map<String, Object?>?),
      namedParameters: _decodeStrSet(m['np'] as List<Object?>?),
      optionalNames: _decodeStrSet(m['on'] as List<Object?>?),
      constant: (m['c'] as bool?) ?? false,
      number: (m['num'] as num?)?.toDouble(),
      integer: m['int'] as int?,
      isType: (m['it'] as bool?) ?? false,
      callable: (m['ca'] as bool?) ?? false,
      documentation: m['d'] as String?,
      file: (m['f'] as String?) ?? '',
      line: (m['l'] as int?) ?? 0,
      column: (m['col'] as int?) ?? 0,
      offset: (m['off'] as int?) ?? 0,
    );

Map<String, Object?> _encodeMember(DartMember m) => {
      'n': m.name,
      't': m.type,
      if (m.parameters.isNotEmpty)
        'p': [
          for (final p in m.parameters) [p.$1, p.$2],
        ],
      if (m.optional != 0) 'o': m.optional,
      if (m.typeParameters.isNotEmpty) 'tp': m.typeParameters,
      if (m.namedParameters.isNotEmpty) 'np': m.namedParameters.toList(),
      if (m.optionalNames.isNotEmpty) 'on': m.optionalNames.toList(),
      if (m.getter) 'g': true,
      if (m.writable) 'w': true,
      if (m.setterType != null) 'st': m.setterType,
      if (m.documentation != null) 'd': m.documentation,
      if (m.file.isNotEmpty) 'f': m.file,
      if (m.line != 0) 'l': m.line,
      if (m.column != 0) 'col': m.column,
      if (m.offset != 0) 'off': m.offset,
    };

DartMember _decodeMember(Map<String, Object?> m) => DartMember(
      name: m['n']! as String,
      type: m['t']! as String,
      parameters: _decodeParams(m['p'] as List<Object?>?),
      optional: (m['o'] as int?) ?? 0,
      typeParameters: _decodeStrMap(m['tp'] as Map<String, Object?>?),
      namedParameters: _decodeStrSet(m['np'] as List<Object?>?),
      optionalNames: _decodeStrSet(m['on'] as List<Object?>?),
      getter: (m['g'] as bool?) ?? false,
      writable: (m['w'] as bool?) ?? false,
      setterType: m['st'] as String?,
      documentation: m['d'] as String?,
      file: (m['f'] as String?) ?? '',
      line: (m['l'] as int?) ?? 0,
      column: (m['col'] as int?) ?? 0,
      offset: (m['off'] as int?) ?? 0,
    );

Map<String, Object?> _encodeShape(DartShape s) => {
      if (s.members.isNotEmpty)
        'm': {for (final e in s.members.entries) e.key: _encodeMember(e.value)},
      if (s.constructors.isNotEmpty)
        'c': {
          for (final e in s.constructors.entries) e.key: _encodeMember(e.value),
        },
      if (s.statics.isNotEmpty)
        's': {for (final e in s.statics.entries) e.key: _encodeMember(e.value)},
      if (s.listElement != null) 'le': s.listElement,
      if (s.supertypes.isNotEmpty) 'su': s.supertypes.toList(),
      if (s.name.isNotEmpty) 'n': s.name,
      if (s.typeParameters.isNotEmpty) 'tp': s.typeParameters,
      if (s.instantiatedSupertypes.isNotEmpty)
        'isu': s.instantiatedSupertypes.toList(),
    };

DartShape _decodeShape(Map<String, Object?> m) {
  Map<String, DartMember> decodeMembers(Map<String, Object?>? raw) {
    if (raw == null || raw.isEmpty) return const {};
    return {
      for (final e in raw.entries)
        e.key: _decodeMember(e.value! as Map<String, Object?>),
    };
  }

  return DartShape(
    decodeMembers(m['m'] as Map<String, Object?>?),
    decodeMembers(m['c'] as Map<String, Object?>?),
    decodeMembers(m['s'] as Map<String, Object?>?),
    listElement: m['le'] as String?,
    supertypes: _decodeStrSet(m['su'] as List<Object?>?),
    name: (m['n'] as String?) ?? '',
    typeParameters: _decodeStrMap(m['tp'] as Map<String, Object?>?),
    instantiatedSupertypes: _decodeStrSet(m['isu'] as List<Object?>?),
  );
}

List<(String, String)> _decodeParams(List<Object?>? raw) {
  if (raw == null || raw.isEmpty) return const [];
  return [
    for (final item in raw)
      (
        (item! as List<Object?>)[0]! as String,
        (item as List<Object?>)[1]! as String,
      ),
  ];
}

Map<String, String> _decodeStrMap(Map<String, Object?>? raw) {
  if (raw == null || raw.isEmpty) return const {};
  return {for (final e in raw.entries) e.key: e.value! as String};
}

Set<String> _decodeStrSet(List<Object?>? raw) {
  if (raw == null || raw.isEmpty) return const {};
  return {for (final item in raw) item! as String};
}
