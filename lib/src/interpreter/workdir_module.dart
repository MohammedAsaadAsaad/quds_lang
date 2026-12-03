/// **Quds Sandboxed Work-Directory Filesystem Module (`quds:workdir`)** — 100% Pure Dart.
///
/// Complements `quds:storage` by letting `.qapp` and `.quds` applications
/// browse, read, create, edit, append, rename, copy, and delete files and
/// subdirectories strictly jailed inside their own per-app working directory
/// (`<workDir>`).
///
/// Path traversal attempts (`..`, absolute `/...`, Windows drive prefixes `C:\`)
/// are always rejected with a clear runtime error.
///
/// ```quds
/// use quds:workdir as wd
///
/// wd.mkdir("notes")
/// wd.writeText("notes/todo.txt", "Buy milk\n")
/// wd.appendText("notes/todo.txt", "Ship Quds\n")
/// files = wd.list("notes")
/// content = wd.readText("notes/todo.txt")
/// ```
library;

import 'dart:convert';

import 'host_bridge.dart';

/// Metadata entry returned by [QudsWorkDirBackend.list] and [QudsWorkDirBackend.stat].
class QudsWorkDirEntry {
  const QudsWorkDirEntry({
    required this.name,
    required this.path,
    required this.isDir,
    required this.size,
    required this.modifiedAtIso,
  });

  final String name;
  final String path;
  final bool isDir;
  final int size;
  final String modifiedAtIso;

  Map<Object?, Object?> toQudsMap() => <Object?, Object?>{
        'name': name,
        'path': path,
        'isDir': isDir,
        'size': size,
        'modifiedAt': modifiedAtIso,
      };
}

/// Abstract filesystem backend jailed inside a single application's workDir.
///
/// Defaults to [QudsMemoryWorkDirBackend] on Web or ephemeral sessions, and is
/// backed by real per-app `<workDir>` disk I/O inside `QappIsolatedRunner`.
abstract class QudsWorkDirBackend {
  String get rootLabel;

  List<QudsWorkDirEntry> list(String relativeDir);
  QudsWorkDirEntry? stat(String relativePath);
  bool exists(String relativePath);
  String? readText(String relativePath);
  bool writeText(String relativePath, String content);
  bool appendText(String relativePath, String content);
  List<int>? readBytes(String relativePath);
  bool writeBytes(String relativePath, List<int> bytes);
  bool mkdir(String relativePath);
  bool delete(String relativePath);
  bool rename(String oldPath, String newPath);
  bool copy(String srcPath, String dstPath);
}

/// Normalizes and strictly validates a relative path inside `<workDir>`.
///
/// Throws [ArgumentError] on path traversal (`..`), absolute paths (`/`, `\`,
/// `~`), or Windows drive prefixes (`C:`).
String normalizeWorkDirPath(String raw, {bool allowRoot = false}) {
  final trimmed = raw.trim().replaceAll('\\', '/');
  if (trimmed.isEmpty || trimmed == '.' || trimmed == './') {
    if (allowRoot) return '';
    throw ArgumentError('Path cannot be empty or root.');
  }
  if (trimmed.startsWith('/') ||
      trimmed.startsWith('~') ||
      RegExp(r'^[a-zA-Z]:').hasMatch(trimmed)) {
    throw ArgumentError(
      'Path "$raw" escapes the application work directory sandbox.',
    );
  }
  final parts = <String>[];
  for (final seg in trimmed.split('/')) {
    if (seg.isEmpty || seg == '.') continue;
    if (seg == '..') {
      throw ArgumentError(
        'Path traversal ("..") in "$raw" is forbidden outside the work directory.',
      );
    }
    parts.add(seg);
  }
  if (parts.isEmpty) {
    if (allowRoot) return '';
    throw ArgumentError('Path cannot resolve to root.');
  }
  return parts.join('/');
}

/// Pure-Dart in-memory sandboxed work-directory backend (Web-safe default).
class QudsMemoryWorkDirBackend implements QudsWorkDirBackend {
  QudsMemoryWorkDirBackend({this.rootLabel = '<memory_workdir>'});

  @override
  final String rootLabel;

  final Map<String, List<int>> _files = {};
  final Set<String> _dirs = {''};
  final Map<String, String> _modified = {};

  String _nowIso() => DateTime.now().toIso8601String();

  void _ensureParentDirs(String relPath) {
    final parts = relPath.split('/');
    var acc = '';
    for (var i = 0; i < parts.length - 1; i++) {
      acc = acc.isEmpty ? parts[i] : '$acc/${parts[i]}';
      _dirs.add(acc);
      _modified.putIfAbsent(acc, _nowIso);
    }
  }

  @override
  List<QudsWorkDirEntry> list(String relativeDir) {
    final norm = normalizeWorkDirPath(relativeDir, allowRoot: true);
    if (!_dirs.contains(norm)) return const [];
    final prefix = norm.isEmpty ? '' : '$norm/';
    final seen = <String, QudsWorkDirEntry>{};

    for (final d in _dirs) {
      if (d.isEmpty || d == norm) continue;
      if (prefix.isNotEmpty && !d.startsWith(prefix)) continue;
      final rest = d.substring(prefix.length);
      if (rest.contains('/')) continue;
      seen[d] = QudsWorkDirEntry(
        name: rest,
        path: d,
        isDir: true,
        size: 0,
        modifiedAtIso: _modified[d] ?? _nowIso(),
      );
    }
    for (final e in _files.entries) {
      final p = e.key;
      if (prefix.isNotEmpty && !p.startsWith(prefix)) continue;
      final rest = p.substring(prefix.length);
      if (rest.contains('/')) continue;
      seen[p] = QudsWorkDirEntry(
        name: rest,
        path: p,
        isDir: false,
        size: e.value.length,
        modifiedAtIso: _modified[p] ?? _nowIso(),
      );
    }
    final out = seen.values.toList()
      ..sort((a, b) {
        if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
        return a.name.compareTo(b.name);
      });
    return out;
  }

  @override
  QudsWorkDirEntry? stat(String relativePath) {
    final norm = normalizeWorkDirPath(relativePath, allowRoot: true);
    if (_files.containsKey(norm)) {
      final name = norm.contains('/') ? norm.split('/').last : norm;
      return QudsWorkDirEntry(
        name: name,
        path: norm,
        isDir: false,
        size: _files[norm]!.length,
        modifiedAtIso: _modified[norm] ?? _nowIso(),
      );
    }
    if (_dirs.contains(norm)) {
      final name = norm.isEmpty
          ? '.'
          : (norm.contains('/') ? norm.split('/').last : norm);
      return QudsWorkDirEntry(
        name: name,
        path: norm,
        isDir: true,
        size: 0,
        modifiedAtIso: _modified[norm] ?? _nowIso(),
      );
    }
    return null;
  }

  @override
  bool exists(String relativePath) => stat(relativePath) != null;

  @override
  String? readText(String relativePath) {
    final bytes = readBytes(relativePath);
    if (bytes == null) return null;
    return utf8.decode(bytes, allowMalformed: true);
  }

  @override
  bool writeText(String relativePath, String content) =>
      writeBytes(relativePath, utf8.encode(content));

  @override
  bool appendText(String relativePath, String content) {
    final prev = readText(relativePath) ?? '';
    return writeText(relativePath, '$prev$content');
  }

  @override
  List<int>? readBytes(String relativePath) {
    final norm = normalizeWorkDirPath(relativePath);
    final raw = _files[norm];
    return raw == null ? null : List<int>.from(raw);
  }

  @override
  bool writeBytes(String relativePath, List<int> bytes) {
    final norm = normalizeWorkDirPath(relativePath);
    _ensureParentDirs(norm);
    _files[norm] = List<int>.from(bytes);
    _modified[norm] = _nowIso();
    return true;
  }

  @override
  bool mkdir(String relativePath) {
    final norm = normalizeWorkDirPath(relativePath);
    _ensureParentDirs(norm);
    _dirs.add(norm);
    _modified[norm] = _nowIso();
    return true;
  }

  @override
  bool delete(String relativePath) {
    final norm = normalizeWorkDirPath(relativePath);
    var removed = false;
    if (_files.remove(norm) != null) {
      _modified.remove(norm);
      removed = true;
    }
    if (_dirs.remove(norm)) {
      _modified.remove(norm);
      removed = true;
      final prefix = '$norm/';
      _files.removeWhere((k, _) => k.startsWith(prefix));
      _dirs.removeWhere((d) => d.startsWith(prefix));
    }
    return removed;
  }

  @override
  bool rename(String oldPath, String newPath) {
    final src = normalizeWorkDirPath(oldPath);
    final dst = normalizeWorkDirPath(newPath);
    if (_files.containsKey(src)) {
      _ensureParentDirs(dst);
      _files[dst] = _files.remove(src)!;
      _modified[dst] = _nowIso();
      _modified.remove(src);
      return true;
    }
    if (_dirs.contains(src)) {
      _ensureParentDirs(dst);
      _dirs.remove(src);
      _dirs.add(dst);
      final prefix = '$src/';
      final movedFiles = <String, List<int>>{};
      for (final e in _files.entries.toList()) {
        if (e.key.startsWith(prefix)) {
          movedFiles['$dst/${e.key.substring(prefix.length)}'] = e.value;
          _files.remove(e.key);
        }
      }
      _files.addAll(movedFiles);
      final movedDirs = <String>{};
      for (final d in _dirs.toList()) {
        if (d.startsWith(prefix)) {
          movedDirs.add('$dst/${d.substring(prefix.length)}');
          _dirs.remove(d);
        }
      }
      _dirs.addAll(movedDirs);
      return true;
    }
    return false;
  }

  @override
  bool copy(String srcPath, String dstPath) {
    final bytes = readBytes(srcPath);
    if (bytes == null) return false;
    return writeBytes(dstPath, bytes);
  }
}

/// Builds the built-in `quds:workdir` host module jailed to [backend].
QudsHostModule buildQudsWorkDirModule({QudsWorkDirBackend? backend}) {
  final fs = backend ?? QudsMemoryWorkDirBackend();
  final b = QudsHostModuleBuilder('quds:workdir');

  String argStr(List<Object?> pos, Map<String, Object?> named, String key,
      [int idx = 0, String fallback = '']) {
    if (named.containsKey(key) && named[key] != null) return '${named[key]}';
    if (pos.length > idx && pos[idx] != null) return '${pos[idx]}';
    return fallback;
  }

  Object? sanitizeJson(Object? v) {
    if (v == null || v is bool || v is num || v is String) return v;
    if (v is List) return [for (final x in v) sanitizeJson(x)];
    if (v is Map) {
      return {for (final e in v.entries) '${e.key}': sanitizeJson(e.value)};
    }
    return '$v';
  }

  b.function(
    'rootPath',
    (pos, named, _) => fs.rootLabel,
    documentation: 'Returns the logical path of the app work directory.',
  );

  b.function(
    'list',
    (pos, named, _) {
      final dir = argStr(pos, named, 'path', 0, '');
      return [for (final e in fs.list(dir)) e.toQudsMap()];
    },
    documentation:
        'Lists files and folders inside the app work directory (or optional relative subpath).',
  );

  b.function(
    'listNames',
    (pos, named, _) {
      final dir = argStr(pos, named, 'path', 0, '');
      return [for (final e in fs.list(dir)) e.name];
    },
    documentation: 'Lists entry names inside the work directory.',
  );

  b.function(
    'stat',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0, '');
      return fs.stat(p)?.toQudsMap();
    },
    documentation: 'Returns file/folder metadata map or null if absent.',
  );

  b.function(
    'exists',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0, '');
      return fs.exists(p);
    },
    documentation: 'Returns true if the relative path exists in workDir.',
  );

  b.function(
    'readText',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      return fs.readText(p);
    },
    documentation: 'Reads a UTF-8 text file inside workDir, or null if absent.',
  );

  b.function(
    'writeText',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      final content = argStr(pos, named, 'content', 1);
      return fs.writeText(p, content);
    },
    documentation: 'Writes or overwrites a UTF-8 text file inside workDir.',
  );

  b.function(
    'appendText',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      final content = argStr(pos, named, 'content', 1);
      return fs.appendText(p, content);
    },
    documentation:
        'Appends text to a file inside workDir (creating if absent).',
  );

  b.function(
    'readJson',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      final text = fs.readText(p);
      if (text == null || text.trim().isEmpty) return null;
      return jsonDecode(text);
    },
    documentation: 'Reads and parses a JSON file inside workDir.',
  );

  b.function(
    'writeJson',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      final val = named.containsKey('value')
          ? named['value']
          : (pos.length > 1 ? pos[1] : null);
      final encoded =
          const JsonEncoder.withIndent('  ').convert(sanitizeJson(val));
      return fs.writeText(p, encoded);
    },
    documentation:
        'Encodes a value as pretty JSON and writes it inside workDir.',
  );

  b.function(
    'readBytes',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      return fs.readBytes(p);
    },
    documentation: 'Reads raw byte list from a file inside workDir.',
  );

  b.function(
    'writeBytes',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      final raw = named.containsKey('bytes')
          ? named['bytes']
          : (pos.length > 1 ? pos[1] : const <int>[]);
      final bytes = raw is List
          ? [for (final x in raw) (x is num ? x.toInt().clamp(0, 255) : 0)]
          : const <int>[];
      return fs.writeBytes(p, bytes);
    },
    documentation: 'Writes raw bytes to a file inside workDir.',
  );

  b.function(
    'mkdir',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      return fs.mkdir(p);
    },
    documentation: 'Creates a subdirectory recursively inside workDir.',
  );

  b.function(
    'delete',
    (pos, named, _) {
      final p = argStr(pos, named, 'path', 0);
      return fs.delete(p);
    },
    documentation: 'Deletes a file or directory recursively inside workDir.',
  );

  b.function(
    'rename',
    (pos, named, _) {
      final oldP = argStr(pos, named, 'oldPath', 0);
      final newP = argStr(pos, named, 'newPath', 1);
      return fs.rename(oldP, newP);
    },
    documentation: 'Renames or moves a file or folder inside workDir.',
  );

  b.function(
    'copy',
    (pos, named, _) {
      final srcP = argStr(pos, named, 'srcPath', 0);
      final dstP = argStr(pos, named, 'dstPath', 1);
      return fs.copy(srcP, dstP);
    },
    documentation: 'Copies a file to another relative path inside workDir.',
  );

  return b.build();
}
