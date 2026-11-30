/// Hardened, Root-Jailed Project File Manager for `quds web panel`.
///
/// Enforces defense-in-depth on every remote file operation:
/// - Strict canonical root jail inside the target site's allowed `rootDir`
/// - Blocks `..`, null bytes, drive/UNC prefixes, and ALL symbolic link escapes
/// - Protects secrets (`.env`, `.env.*`, private keys `*.pem`/`*.key`, `.git/`)
///   from raw read/write/rename/delete (directing `.env` changes to the
///   existing write-only masked `/env` endpoint)
/// - Bounded text (2 MB) & upload (5 MB) limits + max 500 entries per directory
/// - Optimistic SHA-256 concurrency (`expectedSha256` -> HTTP 409 on conflict)
/// - Atomic temp-file + rename writes so partial uploads never corrupt code
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'panel_crypto.dart';

/// Structured exception thrown by [QudsPanelFileService] with an HTTP status
/// code and machine-readable [auditEvent] classification.
class QudsPanelFileException implements Exception {
  const QudsPanelFileException(
    this.statusCode,
    this.message, {
    this.auditEvent,
  });

  final int statusCode;
  final String message;

  /// Optional audit event name (e.g. `file_path_blocked`, `file_secret_blocked`,
  /// `file_symlink_blocked`) recorded when a security guard triggers.
  final String? auditEvent;

  @override
  String toString() => 'QudsPanelFileException($statusCode): $message';
}

/// Hardened file operations scoped strictly to a single canonical [siteRootDir].
class QudsPanelFileService {
  const QudsPanelFileService._();

  static const int maxTextBytes = 2 * 1024 * 1024; // 2 MB
  static const int maxUploadBytes = 5 * 1024 * 1024; // 5 MB
  static const int maxEntriesPerDir = 500;

  static final Random _rng = Random.secure();

  static final Set<String> _safeEnvExamples = const {
    '.env.example',
    '.env.sample',
    '.env.template',
  };

  static final Set<String> _textExtensions = const {
    'quds',
    'qhtml',
    'html',
    'htm',
    'css',
    'scss',
    'js',
    'mjs',
    'cjs',
    'ts',
    'jsx',
    'tsx',
    'json',
    'yaml',
    'yml',
    'toml',
    'xml',
    'svg',
    'md',
    'markdown',
    'txt',
    'csv',
    'sql',
    'sh',
    'bash',
    'zsh',
    'ps1',
    'bat',
    'cmd',
    'dart',
    'py',
    'c',
    'h',
    'cpp',
    'rs',
    'go',
    'ini',
    'conf',
    'cfg',
    'properties',
    'gitignore',
    'dockerignore',
    'example',
    'sample',
    'template',
    'log',
  };

  static final RegExp _validSiteFolderName =
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$');

  /// Validates a new site project folder name for `POST /api/sites/create`.
  static bool isValidSiteFolderName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') return false;
    return _validSiteFolderName.hasMatch(trimmed);
  }

  /// Returns `true` if [relativePath] refers to a protected secret or VCS path
  /// that must never be exposed or mutated through the raw file manager.
  static bool isProtectedPath(String relativePath) {
    final normalized = relativePath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty) return false;
    final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return false;

    for (final rawSeg in segments) {
      final seg = rawSeg.toLowerCase();
      if (seg == '.git' || seg == '.hg' || seg == '.svn') {
        return true;
      }
    }

    final base = segments.last.toLowerCase();
    if (_safeEnvExamples.contains(base)) return false;
    if (base == '.env' || base.startsWith('.env.') || base.endsWith('.env')) {
      return true;
    }
    if (base == '.htpasswd' ||
        base == 'secrets.json' ||
        base == 'secrets.yaml' ||
        base == 'secrets.yml' ||
        base == 'id_rsa' ||
        base.startsWith('id_rsa.') ||
        base == 'id_ed25519' ||
        base.startsWith('id_ed25519.') ||
        base == 'id_ecdsa' ||
        base.startsWith('id_ecdsa.')) {
      return true;
    }
    for (final ext in const [
      '.pem',
      '.key',
      '.p12',
      '.pfx',
      '.jks',
      '.keystore',
      '.secret',
    ]) {
      if (base.endsWith(ext)) return true;
    }
    return false;
  }

  static String _normalizeAbsolute(String path) {
    var p = path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    if (p.isEmpty) p = '/';
    if (Platform.isWindows) p = p.toLowerCase();
    return p;
  }

  static String _canonicalRoot(String siteRootDir) {
    final root = Directory(siteRootDir).absolute;
    if (!root.existsSync()) {
      throw const QudsPanelFileException(404, 'Site directory does not exist');
    }
    try {
      return root.resolveSymbolicLinksSync();
    } catch (_) {
      throw const QudsPanelFileException(
          403, 'Unable to resolve canonical site directory',
          auditEvent: 'file_path_blocked');
    }
  }

  /// Parses, validates, and resolves [rawRelativePath] strictly inside
  /// [siteRootDir], rejecting traversal, control characters, absolute/drive
  /// paths, and symbolic link escapes.
  static ({String rootReal, String relative, String fullPath}) _resolveInRoot(
    String siteRootDir,
    String rawRelativePath, {
    required bool allowRoot,
  }) {
    final rootReal = _canonicalRoot(siteRootDir);
    final normRoot = _normalizeAbsolute(rootReal);

    if (rawRelativePath.contains('\x00') ||
        rawRelativePath.contains('\r') ||
        rawRelativePath.contains('\n')) {
      throw const QudsPanelFileException(
        403,
        'Invalid control characters in path',
        auditEvent: 'file_path_blocked',
      );
    }

    var trimmed = rawRelativePath.trim();
    if (trimmed.startsWith('\\\\') || RegExp(r'^[A-Za-z]:').hasMatch(trimmed)) {
      throw const QudsPanelFileException(
        403,
        'Absolute or drive-qualified paths are not allowed',
        auditEvent: 'file_path_blocked',
      );
    }

    trimmed = trimmed.replaceAll('\\', '/');
    while (trimmed.startsWith('/')) {
      trimmed = trimmed.substring(1);
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }

    if (trimmed.isEmpty || trimmed == '.') {
      if (!allowRoot) {
        throw const QudsPanelFileException(
          400,
          'A non-empty relative path is required',
        );
      }
      return (rootReal: rootReal, relative: '', fullPath: rootReal);
    }

    final segments = trimmed.split('/');
    final cleanSegments = <String>[];
    for (final seg in segments) {
      if (seg.isEmpty) continue;
      if (seg == '.' || seg == '..') {
        throw const QudsPanelFileException(
          403,
          'Path traversal ("..") is strictly forbidden',
          auditEvent: 'file_path_blocked',
        );
      }
      cleanSegments.add(seg);
    }

    if (cleanSegments.isEmpty) {
      if (!allowRoot) {
        throw const QudsPanelFileException(
          400,
          'A non-empty relative path is required',
        );
      }
      return (rootReal: rootReal, relative: '', fullPath: rootReal);
    }

    final sep = Platform.pathSeparator;
    var current = rootReal;
    for (final seg in cleanSegments) {
      current = '$current$sep$seg';
      final type = FileSystemEntity.typeSync(current, followLinks: false);
      if (type == FileSystemEntityType.link) {
        throw const QudsPanelFileException(
          403,
          'Symbolic links are blocked inside the remote file manager',
          auditEvent: 'file_symlink_blocked',
        );
      }
      if (type != FileSystemEntityType.notFound) {
        String resolved;
        try {
          resolved = type == FileSystemEntityType.directory
              ? Directory(current).resolveSymbolicLinksSync()
              : File(current).resolveSymbolicLinksSync();
        } catch (_) {
          throw const QudsPanelFileException(
            403,
            'Unable to verify canonical path containment',
            auditEvent: 'file_path_blocked',
          );
        }
        final normCurrent = _normalizeAbsolute(resolved);
        final inside = normCurrent == normRoot ||
            normCurrent.startsWith(normRoot == '/' ? '/' : '$normRoot/');
        if (!inside) {
          throw const QudsPanelFileException(
            403,
            'Resolved path escapes site root directory',
            auditEvent: 'file_path_blocked',
          );
        }
      }
    }

    return (
      rootReal: rootReal,
      relative: cleanSegments.join('/'),
      fullPath: current,
    );
  }

  static void _assertNotProtected(String relativePath) {
    if (!isProtectedPath(relativePath)) return;
    final lower = relativePath.toLowerCase();
    final isEnv = lower == '.env' ||
        lower.endsWith('/.env') ||
        lower.contains('/.env.') ||
        lower.startsWith('.env.');
    throw QudsPanelFileException(
      403,
      isEnv
          ? 'Protected secret file ($relativePath) cannot be accessed via raw file manager. Use the write-only .env editor instead.'
          : 'Protected secret or repository file ($relativePath) cannot be accessed remotely.',
      auditEvent: 'file_secret_blocked',
    );
  }

  /// Lists entries inside [relativePath] (defaulting to site root).
  static Map<String, Object?> listDirectory(
    String siteRootDir, {
    String relativePath = '',
  }) {
    final resolved = _resolveInRoot(siteRootDir, relativePath, allowRoot: true);
    if (resolved.relative.isNotEmpty) {
      _assertNotProtected(resolved.relative);
    }
    final dir = Directory(resolved.fullPath);
    if (!dir.existsSync()) {
      throw QudsPanelFileException(
          404, 'Directory not found: ${resolved.relative}');
    }

    final entries = <Map<String, Object?>>[];
    final rawEntities = dir.listSync(followLinks: false);
    var truncated = false;

    for (final entity in rawEntities) {
      final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
      if (type == FileSystemEntityType.link) {
        // Never follow or expose symlinks that could point outside the jail.
        continue;
      }
      final name = entity.path
          .replaceAll('\\', '/')
          .split('/')
          .where((s) => s.isNotEmpty)
          .last;
      if (name.startsWith('.quds_upload_') && name.endsWith('.tmp')) {
        continue;
      }
      final rel =
          resolved.relative.isEmpty ? name : '${resolved.relative}/$name';
      final isDir = type == FileSystemEntityType.directory;
      final stat = entity.statSync();
      final protected = isProtectedPath(rel);
      final ext = isDir ? '' : _extensionOf(name);
      final isEditable = !isDir &&
          !protected &&
          stat.size <= maxTextBytes &&
          _isLikelyTextName(name, ext);

      entries.add({
        'name': name,
        'path': rel,
        'type': isDir ? 'dir' : 'file',
        'sizeBytes': isDir ? 0 : stat.size,
        'modifiedIso': stat.modified.toUtc().toIso8601String(),
        'permissions': _formatMode(stat.mode),
        'extension': ext,
        'mimeType': isDir ? 'inode/directory' : _mimeTypeFor(name, ext),
        'isEditable': isEditable,
        'isProtected': protected,
      });
    }

    entries.sort((a, b) {
      final aDir = a['type'] == 'dir';
      final bDir = b['type'] == 'dir';
      if (aDir != bDir) return aDir ? -1 : 1;
      return '${a['name']}'
          .toLowerCase()
          .compareTo('${b['name']}'.toLowerCase());
    });

    if (entries.length > maxEntriesPerDir) {
      entries.removeRange(maxEntriesPerDir, entries.length);
      truncated = true;
    }

    return {
      'path': resolved.relative,
      'parentPath': _parentOf(resolved.relative),
      'entries': entries,
      'totalEntries': entries.length,
      'truncated': truncated,
    };
  }

  /// Returns detailed properties/metadata for a file or directory.
  static Map<String, Object?> statPath(
    String siteRootDir,
    String relativePath,
  ) {
    final resolved = _resolveInRoot(siteRootDir, relativePath, allowRoot: true);
    final type =
        FileSystemEntity.typeSync(resolved.fullPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw QudsPanelFileException(404, 'Path not found: ${resolved.relative}');
    }

    final isDir = type == FileSystemEntityType.directory;
    final protected = isProtectedPath(resolved.relative);
    final name = resolved.relative.isEmpty
        ? resolved.rootReal
            .replaceAll('\\', '/')
            .split('/')
            .where((s) => s.isNotEmpty)
            .last
        : resolved.relative.split('/').last;
    final stat = isDir
        ? Directory(resolved.fullPath).statSync()
        : File(resolved.fullPath).statSync();
    final ext = isDir ? '' : _extensionOf(name);

    String? sha256;
    int? lineCount;
    bool isText = false;
    int? childCount;

    if (isDir) {
      if (!protected) {
        childCount = Directory(resolved.fullPath)
            .listSync(followLinks: false)
            .where((e) =>
                FileSystemEntity.typeSync(e.path, followLinks: false) !=
                FileSystemEntityType.link)
            .length;
      }
    } else if (!protected && stat.size <= maxUploadBytes) {
      final bytes = File(resolved.fullPath).readAsBytesSync();
      sha256 = panelSha256Hex(bytes);
      if (stat.size <= maxTextBytes) {
        final decoded = _tryDecodeUtf8Text(bytes);
        if (decoded != null) {
          isText = true;
          lineCount = decoded.isEmpty ? 0 : '\n'.allMatches(decoded).length + 1;
        }
      }
    }

    return {
      'name': name,
      'path': resolved.relative,
      'type': isDir ? 'dir' : 'file',
      'sizeBytes': isDir ? 0 : stat.size,
      'modifiedIso': stat.modified.toUtc().toIso8601String(),
      'changedIso': stat.changed.toUtc().toIso8601String(),
      'permissions': _formatMode(stat.mode),
      'modeOctal': '0${(stat.mode & 0x1ff).toRadixString(8).padLeft(3, '0')}',
      'extension': ext,
      'mimeType': isDir ? 'inode/directory' : _mimeTypeFor(name, ext),
      'isText': isText,
      'isEditable': !isDir && !protected && isText && stat.size <= maxTextBytes,
      'isProtected': protected,
      if (sha256 != null) 'sha256': sha256,
      if (lineCount != null) 'lineCount': lineCount,
      if (childCount != null) 'childCount': childCount,
    };
  }

  /// Reads a non-secret file inside [siteRootDir].
  ///
  /// Returns UTF-8 text (`encoding: 'utf8'`) when the file is valid UTF-8 text
  /// within [maxTextBytes], or `encoding: 'base64'` when [allowBinary] is true
  /// (within [maxUploadBytes]).
  static Map<String, Object?> readFile(
    String siteRootDir,
    String relativePath, {
    bool allowBinary = false,
  }) {
    final resolved =
        _resolveInRoot(siteRootDir, relativePath, allowRoot: false);
    _assertNotProtected(resolved.relative);

    final type =
        FileSystemEntity.typeSync(resolved.fullPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw QudsPanelFileException(404, 'File not found: ${resolved.relative}');
    }
    if (type != FileSystemEntityType.file) {
      throw QudsPanelFileException(
          400, 'Path is not a file: ${resolved.relative}');
    }

    final file = File(resolved.fullPath);
    final stat = file.statSync();
    final cap = allowBinary ? maxUploadBytes : maxTextBytes;
    if (stat.size > cap) {
      throw QudsPanelFileException(
        413,
        'File exceeds maximum allowed size (${cap ~/ (1024 * 1024)} MB)',
      );
    }

    final bytes = file.readAsBytesSync();
    final sha256 = panelSha256Hex(bytes);
    final name = resolved.relative.split('/').last;
    final ext = _extensionOf(name);
    final utf8Text =
        stat.size <= maxTextBytes ? _tryDecodeUtf8Text(bytes) : null;

    if (utf8Text != null && !allowBinary) {
      return {
        'name': name,
        'path': resolved.relative,
        'encoding': 'utf8',
        'content': utf8Text,
        'sizeBytes': bytes.length,
        'lineCount':
            utf8Text.isEmpty ? 0 : '\n'.allMatches(utf8Text).length + 1,
        'sha256': sha256,
        'modifiedIso': stat.modified.toUtc().toIso8601String(),
        'mimeType': _mimeTypeFor(name, ext),
      };
    }

    if (utf8Text != null) {
      return {
        'name': name,
        'path': resolved.relative,
        'encoding': 'utf8',
        'content': utf8Text,
        'sizeBytes': bytes.length,
        'lineCount':
            utf8Text.isEmpty ? 0 : '\n'.allMatches(utf8Text).length + 1,
        'sha256': sha256,
        'modifiedIso': stat.modified.toUtc().toIso8601String(),
        'mimeType': _mimeTypeFor(name, ext),
      };
    }

    if (!allowBinary) {
      throw const QudsPanelFileException(
        415,
        'Binary file cannot be opened in text editor (pass binary=true to download base64)',
      );
    }

    return {
      'name': name,
      'path': resolved.relative,
      'encoding': 'base64',
      'content': base64Encode(bytes),
      'sizeBytes': bytes.length,
      'sha256': sha256,
      'modifiedIso': stat.modified.toUtc().toIso8601String(),
      'mimeType': _mimeTypeFor(name, ext),
    };
  }

  /// Atomically writes or uploads a non-secret file inside [siteRootDir].
  ///
  /// Supports optimistic concurrency via [expectedSha256] (`409 Conflict` if
  /// the file changed on disk) and [createOnly] (`409 Conflict` if it already
  /// exists).
  static Map<String, Object?> writeFile(
    String siteRootDir,
    String relativePath, {
    required String content,
    String encoding = 'utf8',
    String? expectedSha256,
    bool createOnly = false,
  }) {
    final resolved =
        _resolveInRoot(siteRootDir, relativePath, allowRoot: false);
    _assertNotProtected(resolved.relative);

    final Uint8List bytes;
    final enc = encoding.trim().toLowerCase();
    if (enc == 'utf8' || enc == 'text') {
      bytes = Uint8List.fromList(utf8.encode(content));
      if (bytes.length > maxTextBytes) {
        throw QudsPanelFileException(
          413,
          'Text file exceeds ${maxTextBytes ~/ (1024 * 1024)} MB limit',
        );
      }
    } else if (enc == 'base64') {
      try {
        bytes = base64Decode(content.replaceAll(RegExp(r'\s+'), ''));
      } catch (_) {
        throw const QudsPanelFileException(400, 'Invalid base64 payload');
      }
      if (bytes.length > maxUploadBytes) {
        throw QudsPanelFileException(
          413,
          'Uploaded file exceeds ${maxUploadBytes ~/ (1024 * 1024)} MB limit',
        );
      }
    } else {
      throw QudsPanelFileException(
          400, 'Unsupported encoding "$encoding" (expected utf8 or base64)');
    }

    final existingType =
        FileSystemEntity.typeSync(resolved.fullPath, followLinks: false);
    if (existingType == FileSystemEntityType.directory) {
      throw const QudsPanelFileException(
          409, 'Cannot overwrite a directory with a file');
    }

    String? previousSha256;
    if (existingType == FileSystemEntityType.file) {
      if (createOnly) {
        throw QudsPanelFileException(
            409, 'File already exists: ${resolved.relative}');
      }
      final prevBytes = File(resolved.fullPath).readAsBytesSync();
      previousSha256 = panelSha256Hex(prevBytes);
      if (expectedSha256 != null && expectedSha256.trim().isNotEmpty) {
        if (!constantTimeStringEqual(
            previousSha256, expectedSha256.trim().toLowerCase())) {
          throw const QudsPanelFileException(
            409,
            'Conflict: file was modified on the server since you opened it. Reload before saving.',
          );
        }
      }
    } else if (expectedSha256 != null && expectedSha256.trim().isNotEmpty) {
      throw const QudsPanelFileException(
        409,
        'Conflict: expected existing file was deleted or moved on the server.',
      );
    }

    final targetFile = File(resolved.fullPath);
    targetFile.parent.createSync(recursive: true);

    // Re-verify parent containment after creating missing intermediate dirs.
    final parentReal = targetFile.parent.resolveSymbolicLinksSync();
    final normRoot = _normalizeAbsolute(resolved.rootReal);
    final normParent = _normalizeAbsolute(parentReal);
    if (normParent != normRoot &&
        !normParent.startsWith(normRoot == '/' ? '/' : '$normRoot/')) {
      throw const QudsPanelFileException(
        403,
        'Target parent directory escapes site root',
        auditEvent: 'file_path_blocked',
      );
    }

    final nonce = List.generate(
        6, (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    final tmpFile = File(
      '${targetFile.parent.path}${Platform.pathSeparator}.quds_upload_$nonce.tmp',
    );
    try {
      tmpFile.writeAsBytesSync(bytes, flush: true);
      tmpFile.renameSync(targetFile.path);
    } catch (e) {
      if (tmpFile.existsSync()) {
        try {
          tmpFile.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }

    final newSha256 = panelSha256Hex(bytes);
    final stat = targetFile.statSync();
    return {
      'path': resolved.relative,
      'sizeBytes': bytes.length,
      'sha256': newSha256,
      if (previousSha256 != null) 'previousSha256': previousSha256,
      'modifiedIso': stat.modified.toUtc().toIso8601String(),
      'created': previousSha256 == null,
    };
  }

  /// Creates a new directory strictly inside [siteRootDir].
  static Map<String, Object?> createDirectory(
    String siteRootDir,
    String relativePath,
  ) {
    final resolved =
        _resolveInRoot(siteRootDir, relativePath, allowRoot: false);
    _assertNotProtected(resolved.relative);

    final type =
        FileSystemEntity.typeSync(resolved.fullPath, followLinks: false);
    if (type == FileSystemEntityType.file) {
      throw const QudsPanelFileException(
          409, 'A file already exists at that path');
    }
    if (type == FileSystemEntityType.directory) {
      throw const QudsPanelFileException(409, 'Directory already exists');
    }

    Directory(resolved.fullPath).createSync(recursive: true);
    return {
      'path': resolved.relative,
      'created': true,
    };
  }

  /// Renames or moves a non-secret file or directory strictly inside the same
  /// [siteRootDir].
  static Map<String, Object?> renamePath(
    String siteRootDir, {
    required String fromRelativePath,
    required String toRelativePath,
  }) {
    final from =
        _resolveInRoot(siteRootDir, fromRelativePath, allowRoot: false);
    final to = _resolveInRoot(siteRootDir, toRelativePath, allowRoot: false);
    _assertNotProtected(from.relative);
    _assertNotProtected(to.relative);

    if (from.relative == to.relative) {
      throw const QudsPanelFileException(
          400, 'Source and destination paths are identical');
    }
    if (to.relative.startsWith('${from.relative}/')) {
      throw const QudsPanelFileException(
          400, 'Cannot move a directory inside itself');
    }

    final fromType =
        FileSystemEntity.typeSync(from.fullPath, followLinks: false);
    if (fromType == FileSystemEntityType.notFound) {
      throw QudsPanelFileException(404, 'Source not found: ${from.relative}');
    }
    final toType = FileSystemEntity.typeSync(to.fullPath, followLinks: false);
    if (toType != FileSystemEntityType.notFound) {
      throw QudsPanelFileException(
          409, 'Destination already exists: ${to.relative}');
    }

    if (fromType == FileSystemEntityType.directory) {
      Directory(to.fullPath).parent.createSync(recursive: true);
      Directory(from.fullPath).renameSync(to.fullPath);
    } else {
      File(to.fullPath).parent.createSync(recursive: true);
      File(from.fullPath).renameSync(to.fullPath);
    }

    return {
      'from': from.relative,
      'to': to.relative,
    };
  }

  /// Deletes a non-secret file or directory inside [siteRootDir].
  ///
  /// Refuses to delete the site root, protected secret files, or non-empty
  /// directories unless [recursive] is true. Callers should enforce `admin`
  /// RBAC when [recursive] is true or when deleting `quds_web.yaml`.
  static Map<String, Object?> deletePath(
    String siteRootDir,
    String relativePath, {
    bool recursive = false,
  }) {
    final resolved =
        _resolveInRoot(siteRootDir, relativePath, allowRoot: false);
    _assertNotProtected(resolved.relative);

    final type =
        FileSystemEntity.typeSync(resolved.fullPath, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw QudsPanelFileException(404, 'Path not found: ${resolved.relative}');
    }

    if (type == FileSystemEntityType.directory) {
      final dir = Directory(resolved.fullPath);
      final contents = dir.listSync(followLinks: false);
      if (contents.isNotEmpty && !recursive) {
        throw const QudsPanelFileException(
          409,
          'Directory is not empty (pass recursive=true as admin to delete recursively)',
        );
      }
      // Double-check no protected files are inside if recursive.
      if (recursive) {
        for (final entity
            in dir.listSync(recursive: true, followLinks: false)) {
          final eType =
              FileSystemEntity.typeSync(entity.path, followLinks: false);
          if (eType == FileSystemEntityType.link) {
            throw const QudsPanelFileException(
              403,
              'Directory contains symbolic links and cannot be deleted recursively',
              auditEvent: 'file_symlink_blocked',
            );
          }
          final relChild = entity.path
              .substring(resolved.rootReal.length)
              .replaceAll('\\', '/')
              .replaceFirst(RegExp(r'^/+'), '');
          if (isProtectedPath(relChild)) {
            throw QudsPanelFileException(
              403,
              'Directory contains protected file ($relChild) and cannot be deleted',
              auditEvent: 'file_secret_blocked',
            );
          }
        }
      }
      dir.deleteSync(recursive: recursive);
      return {'path': resolved.relative, 'type': 'dir', 'deleted': true};
    }

    File(resolved.fullPath).deleteSync();
    return {'path': resolved.relative, 'type': 'file', 'deleted': true};
  }

  // -------------------------------------------------------------------------
  // Project Sync (Manifest / Batch Pull / Conflict-Aware Batch Push)
  // -------------------------------------------------------------------------

  static const int maxSyncFiles = 2000;
  static const int maxSyncBatchBytes = 8 * 1024 * 1024; // 8 MB per batch

  static bool isSyncExcludedPath(
    String relativePath, {
    bool includeDataFiles = false,
  }) {
    final norm = relativePath.replaceAll('\\', '/').trim();
    if (norm.isEmpty) return true;
    if (isProtectedPath(norm)) return true;
    final segments = norm.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return true;
    for (final seg in segments) {
      final lower = seg.toLowerCase();
      if (lower == '.dart_tool' ||
          lower == '.quds_web' ||
          lower == '.quds_sync' ||
          lower == 'build' ||
          lower == 'node_modules' ||
          lower == '.idea' ||
          lower == '.vscode') {
        return true;
      }
    }
    final base = segments.last.toLowerCase();
    if (base == '.quds_sync.json' ||
        (base.startsWith('.quds_upload_') && base.endsWith('.tmp'))) {
      return true;
    }
    if (!includeDataFiles) {
      if (base.endsWith('.db') ||
          base.endsWith('.db-wal') ||
          base.endsWith('.db-shm') ||
          base.endsWith('.sqlite') ||
          base.endsWith('.sqlite3')) {
        return true;
      }
    }
    return false;
  }

  /// Walks the entire canonical root-jailed site directory and returns a
  /// deterministic SHA-256 manifest of all syncable files.
  static Map<String, Object?> buildSyncManifest(
    String siteRootDir, {
    bool includeDataFiles = false,
  }) {
    final rootReal = _canonicalRoot(siteRootDir);
    final rootDir = Directory(rootReal);
    final files = <Map<String, Object?>>[];
    var totalBytes = 0;
    var truncated = false;

    void walk(Directory dir, String relPrefix) {
      if (files.length >= maxSyncFiles) {
        truncated = true;
        return;
      }
      final entities = dir.listSync(followLinks: false);
      entities.sort((a, b) => a.path.compareTo(b.path));
      for (final entity in entities) {
        if (files.length >= maxSyncFiles) {
          truncated = true;
          return;
        }
        final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
        if (type == FileSystemEntityType.link) continue;
        final name = entity.path
            .replaceAll('\\', '/')
            .split('/')
            .where((s) => s.isNotEmpty)
            .last;
        final rel = relPrefix.isEmpty ? name : '$relPrefix/$name';
        if (isSyncExcludedPath(rel, includeDataFiles: includeDataFiles)) {
          continue;
        }
        if (type == FileSystemEntityType.directory) {
          walk(Directory(entity.path), rel);
        } else if (type == FileSystemEntityType.file) {
          final file = File(entity.path);
          final stat = file.statSync();
          if (stat.size > maxUploadBytes) continue;
          final bytes = file.readAsBytesSync();
          final sha = panelSha256Hex(bytes);
          final isText =
              stat.size <= maxTextBytes && _tryDecodeUtf8Text(bytes) != null;
          totalBytes += bytes.length;
          files.add({
            'path': rel,
            'sizeBytes': bytes.length,
            'sha256': sha,
            'modifiedIso': stat.modified.toUtc().toIso8601String(),
            'isBinary': !isText,
          });
        }
      }
    }

    walk(rootDir, '');
    return {
      'files': files,
      'totalFiles': files.length,
      'totalBytes': totalBytes,
      'truncated': truncated,
      'includeDataFiles': includeDataFiles,
      'generatedAtIso': DateTime.now().toUtc().toIso8601String(),
    };
  }

  /// Reads a batch of syncable files (UTF-8 or Base64) inside [siteRootDir].
  static Map<String, Object?> readFilesBatch(
    String siteRootDir,
    List<String> paths, {
    bool includeDataFiles = false,
  }) {
    final items = <Map<String, Object?>>[];
    final skipped = <Map<String, Object?>>[];
    var batchBytes = 0;

    for (final rawPath in paths) {
      if (items.length >= 200) {
        skipped.add({'path': rawPath, 'reason': 'batch_file_limit'});
        continue;
      }
      final resolved = _resolveInRoot(siteRootDir, rawPath, allowRoot: false);
      if (isSyncExcludedPath(resolved.relative,
          includeDataFiles: includeDataFiles)) {
        skipped.add({'path': resolved.relative, 'reason': 'excluded'});
        continue;
      }
      final file = File(resolved.fullPath);
      if (!file.existsSync()) {
        skipped.add({'path': resolved.relative, 'reason': 'not_found'});
        continue;
      }
      final bytes = file.readAsBytesSync();
      if (bytes.length > maxUploadBytes) {
        skipped.add({'path': resolved.relative, 'reason': 'too_large'});
        continue;
      }
      if (batchBytes + bytes.length > maxSyncBatchBytes && items.isNotEmpty) {
        skipped.add({'path': resolved.relative, 'reason': 'batch_size_cap'});
        continue;
      }
      batchBytes += bytes.length;
      final sha = panelSha256Hex(bytes);
      final text =
          bytes.length <= maxTextBytes ? _tryDecodeUtf8Text(bytes) : null;
      items.add({
        'path': resolved.relative,
        'encoding': text != null ? 'utf8' : 'base64',
        'content': text ?? base64Encode(bytes),
        'sizeBytes': bytes.length,
        'sha256': sha,
      });
    }

    return {
      'files': items,
      'skipped': skipped,
      'batchBytes': batchBytes,
    };
  }

  /// Applies a batch of local edits (upserts & deletes) to [siteRootDir] with
  /// pre-flight SHA-256 conflict checks across all files before mutating disk.
  static Map<String, Object?> applySyncBatch(
    String siteRootDir, {
    List<Map<String, Object?>> upserts = const [],
    List<String> deletes = const [],
    bool force = false,
    bool allowConfigDelete = false,
  }) {
    // Phase 1: Validate all paths, protections, and conflicts BEFORE writing.
    final conflicts = <Map<String, Object?>>[];
    for (final item in upserts) {
      final path = '${item['path'] ?? ''}'.trim();
      final resolved = _resolveInRoot(siteRootDir, path, allowRoot: false);
      _assertNotProtected(resolved.relative);
      if (isSyncExcludedPath(resolved.relative, includeDataFiles: false)) {
        throw QudsPanelFileException(
          403,
          'Path "${resolved.relative}" is excluded from remote sync pushes',
          auditEvent: 'sync_path_blocked',
        );
      }
      if (!force) {
        final expected = item['expectedSha256']?.toString().trim();
        final exists = File(resolved.fullPath).existsSync();
        if (expected != null && expected.isNotEmpty) {
          if (!exists) {
            conflicts.add({
              'path': resolved.relative,
              'reason': 'deleted_on_server',
            });
          } else {
            final curSha =
                panelSha256Hex(File(resolved.fullPath).readAsBytesSync());
            if (!constantTimeStringEqual(curSha, expected.toLowerCase())) {
              conflicts.add({
                'path': resolved.relative,
                'reason': 'modified_on_server',
                'serverSha256': curSha,
                'expectedSha256': expected,
              });
            }
          }
        } else if (exists && item['createOnly'] == true) {
          conflicts.add({
            'path': resolved.relative,
            'reason': 'already_exists_on_server',
          });
        }
      }
    }

    for (final rawDel in deletes) {
      final resolved = _resolveInRoot(siteRootDir, rawDel, allowRoot: false);
      _assertNotProtected(resolved.relative);
      if (isSyncExcludedPath(resolved.relative, includeDataFiles: false)) {
        throw QudsPanelFileException(
          403,
          'Path "${resolved.relative}" cannot be deleted via sync',
          auditEvent: 'sync_path_blocked',
        );
      }
      final lower = resolved.relative.toLowerCase();
      if (!allowConfigDelete &&
          (lower == 'quds_web.yaml' ||
              lower == 'quds_web.yml' ||
              lower == 'pubspec.yaml')) {
        throw QudsPanelFileException(
          403,
          'Deleting "${resolved.relative}" requires admin role',
        );
      }
    }

    if (conflicts.isNotEmpty) {
      return {
        'ok': false,
        'conflict': true,
        'conflicts': conflicts,
      };
    }

    // Phase 2: Apply writes atomically and deletes cleanly.
    final written = <Map<String, Object?>>[];
    for (final item in upserts) {
      final path = '${item['path'] ?? ''}'.trim();
      final content = '${item['content'] ?? ''}';
      final encoding = '${item['encoding'] ?? 'utf8'}';
      final res = writeFile(
        siteRootDir,
        path,
        content: content,
        encoding: encoding,
      );
      written.add(res);
    }

    final deleted = <String>[];
    for (final rawDel in deletes) {
      final resolved = _resolveInRoot(siteRootDir, rawDel, allowRoot: false);
      final type =
          FileSystemEntity.typeSync(resolved.fullPath, followLinks: false);
      if (type == FileSystemEntityType.file) {
        File(resolved.fullPath).deleteSync();
        deleted.add(resolved.relative);
      }
    }

    return {
      'ok': true,
      'conflict': false,
      'written': written,
      'deleted': deleted,
    };
  }

  // -------------------------------------------------------------------------
  // Project Packages (`pubspec.yaml` + `pubspec.lock` + `plugins/` + `native:`)
  // -------------------------------------------------------------------------

  static final RegExp _validPubPackageName = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
  static final RegExp _validVersionSpec =
      RegExp(r'^[A-Za-z0-9.^<>= ~\-+]{1,40}$');

  /// Lists all Dart/pub.dev packages, resolved lock versions, active framework,
  /// plugins, and native libraries configured in [siteRootDir].
  static Map<String, Object?> listProjectPackages(String siteRootDir) {
    final rootReal = _canonicalRoot(siteRootDir);
    final sep = Platform.pathSeparator;
    final pubspecFile = File('$rootReal${sep}pubspec.yaml');
    final lockFile = File('$rootReal${sep}pubspec.lock');
    final qudsYamlFile = File('$rootReal${sep}quds_web.yaml');

    final lockVersions = _parsePubspecLockVersions(lockFile);
    final deps = <Map<String, Object?>>[];

    if (pubspecFile.existsSync()) {
      final parsed = _parsePubspecDependencies(pubspecFile.readAsStringSync());
      for (final entry in parsed.entries) {
        deps.add({
          'name': entry.key,
          'constraint': entry.value,
          'resolvedVersion': lockVersions[entry.key],
          'isCore': entry.key == 'quds',
        });
      }
    }

    String? frameworkName;
    final nativeLibs = <String>[];
    if (qudsYamlFile.existsSync()) {
      final text = qudsYamlFile.readAsStringSync();
      final fwMatch =
          RegExp(r'^framework\s*:\s*(.+)$', multiLine: true).firstMatch(text);
      if (fwMatch != null) {
        frameworkName =
            fwMatch.group(1)!.trim().replaceAll('"', '').replaceAll("'", '');
      }
      var inNative = false;
      for (final line in text.split(RegExp(r'\r?\n'))) {
        if (line.trim().startsWith('native:')) {
          inNative = true;
          continue;
        }
        if (inNative) {
          if (line.isNotEmpty &&
              !line.startsWith(' ') &&
              !line.startsWith('\t')) {
            inNative = false;
            continue;
          }
          final libMatch = RegExp(r'^  ([A-Za-z0-9_]+)\s*:').firstMatch(line);
          if (libMatch != null) nativeLibs.add(libMatch.group(1)!);
        }
      }
    }

    final pluginFiles = <String>[];
    for (final dirRel in const ['plugins', 'framework/plugins']) {
      final d = Directory('$rootReal$sep${dirRel.replaceAll('/', sep)}');
      if (!d.existsSync()) continue;
      for (final f in d.listSync(followLinks: false).whereType<File>()) {
        if (f.path.endsWith('.dart')) {
          final rel = f.path
              .substring(rootReal.length + 1)
              .replaceAll(Platform.pathSeparator, '/');
          pluginFiles.add(rel);
        }
      }
    }
    pluginFiles.sort();

    return {
      'hasPubspec': pubspecFile.existsSync(),
      'dependencies': deps,
      'framework': frameworkName,
      'plugins': pluginFiles,
      'nativeLibraries': nativeLibs,
    };
  }

  /// Safely adds or updates a `pub.dev` dependency in `pubspec.yaml`.
  static Map<String, Object?> addOrUpdatePubPackage(
    String siteRootDir, {
    required String name,
    String? version,
  }) {
    final cleanName = name.trim();
    if (!_validPubPackageName.hasMatch(cleanName)) {
      throw QudsPanelFileException(
        400,
        'Invalid Dart package name "$name". Use lowercase letters, digits, and underscores.',
      );
    }
    if (cleanName == 'quds') {
      throw const QudsPanelFileException(
        400,
        'The core "quds" package cannot be overwritten here.',
      );
    }
    final cleanVer =
        (version == null || version.trim().isEmpty) ? 'any' : version.trim();
    if (!_validVersionSpec.hasMatch(cleanVer)) {
      throw QudsPanelFileException(
        400,
        'Invalid version constraint "$cleanVer".',
      );
    }

    final rootReal = _canonicalRoot(siteRootDir);
    final pubspecFile = File('$rootReal${Platform.pathSeparator}pubspec.yaml');
    final folderName = rootReal
        .replaceAll('\\', '/')
        .split('/')
        .where((s) => s.isNotEmpty)
        .last
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final safePkgName =
        folderName.isEmpty || !RegExp(r'^[a-z]').hasMatch(folderName)
            ? 'quds_site'
            : folderName;

    var content = pubspecFile.existsSync()
        ? pubspecFile.readAsStringSync()
        : 'name: $safePkgName\n'
            'environment:\n'
            '  sdk: ">=3.3.0 <4.0.0"\n'
            'dependencies:\n';

    final formattedVer = cleanVer == 'any' ? 'any' : '"$cleanVer"';
    final lines = content.split(RegExp(r'\r?\n'));
    final depsIdx =
        lines.indexWhere((l) => RegExp(r'^dependencies\s*:').hasMatch(l));

    var updatedExisting = false;
    if (depsIdx < 0) {
      if (!content.endsWith('\n')) content += '\n';
      content += '\ndependencies:\n  $cleanName: $formattedVer\n';
    } else {
      var sectionEnd = lines.length;
      for (var i = depsIdx + 1; i < lines.length; i++) {
        final l = lines[i];
        if (l.isNotEmpty &&
            !l.startsWith(' ') &&
            !l.startsWith('\t') &&
            !l.trim().startsWith('#')) {
          sectionEnd = i;
          break;
        }
        final m = RegExp(r'^  ([a-z][a-z0-9_]*)\s*:').firstMatch(l);
        if (m != null && m.group(1) == cleanName) {
          // Replace single-line dependency or multi-line block
          lines[i] = '  $cleanName: $formattedVer';
          var j = i + 1;
          while (j < lines.length && lines[j].startsWith('    ')) {
            lines.removeAt(j);
          }
          updatedExisting = true;
          break;
        }
      }
      if (!updatedExisting) {
        lines.insert(sectionEnd, '  $cleanName: $formattedVer');
      }
      content = '${lines.join('\n').trimRight()}\n';
    }

    writeFile(siteRootDir, 'pubspec.yaml', content: content, encoding: 'utf8');
    return {
      'name': cleanName,
      'constraint': cleanVer,
      'updated': updatedExisting,
    };
  }

  /// Safely removes a `pub.dev` dependency from `pubspec.yaml`.
  static Map<String, Object?> removePubPackage(
    String siteRootDir, {
    required String name,
  }) {
    final cleanName = name.trim();
    if (!_validPubPackageName.hasMatch(cleanName)) {
      throw QudsPanelFileException(400, 'Invalid package name "$name"');
    }
    if (cleanName == 'quds') {
      throw const QudsPanelFileException(
        400,
        'Cannot remove core "quds" dependency',
      );
    }
    final rootReal = _canonicalRoot(siteRootDir);
    final pubspecFile = File('$rootReal${Platform.pathSeparator}pubspec.yaml');
    if (!pubspecFile.existsSync()) {
      throw const QudsPanelFileException(404, 'pubspec.yaml not found');
    }

    final lines = pubspecFile.readAsStringSync().split(RegExp(r'\r?\n'));
    final depsIdx =
        lines.indexWhere((l) => RegExp(r'^dependencies\s*:').hasMatch(l));
    if (depsIdx < 0) {
      return {'name': cleanName, 'removed': false};
    }

    var removed = false;
    for (var i = depsIdx + 1; i < lines.length; i++) {
      final l = lines[i];
      if (l.isNotEmpty &&
          !l.startsWith(' ') &&
          !l.startsWith('\t') &&
          !l.trim().startsWith('#')) {
        break;
      }
      final m = RegExp(r'^  ([a-z][a-z0-9_]*)\s*:').firstMatch(l);
      if (m != null && m.group(1) == cleanName) {
        lines.removeAt(i);
        while (i < lines.length && lines[i].startsWith('    ')) {
          lines.removeAt(i);
        }
        removed = true;
        break;
      }
    }

    if (removed) {
      writeFile(
        siteRootDir,
        'pubspec.yaml',
        content: '${lines.join('\n').trimRight()}\n',
        encoding: 'utf8',
      );
    }
    return {'name': cleanName, 'removed': removed};
  }

  static Map<String, String> _parsePubspecDependencies(String yaml) {
    final out = <String, String>{};
    final lines = yaml.split(RegExp(r'\r?\n'));
    var inDeps = false;
    String? pendingPkg;
    for (final line in lines) {
      if (RegExp(r'^dependencies\s*:').hasMatch(line)) {
        inDeps = true;
        pendingPkg = null;
        continue;
      }
      if (!inDeps) continue;
      if (line.isNotEmpty &&
          !line.startsWith(' ') &&
          !line.startsWith('\t') &&
          !line.trim().startsWith('#')) {
        break;
      }
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final pkgMatch =
          RegExp(r'^  ([a-z][a-z0-9_]*)\s*:\s*(.*)$').firstMatch(line);
      if (pkgMatch != null) {
        final name = pkgMatch.group(1)!;
        final val =
            pkgMatch.group(2)!.trim().replaceAll('"', '').replaceAll("'", '');
        if (val.isNotEmpty) {
          out[name] = val;
          pendingPkg = null;
        } else {
          out[name] = 'path/git';
          pendingPkg = name;
        }
      } else if (pendingPkg != null && line.startsWith('    ')) {
        final pathMatch = RegExp(r'^\s+path\s*:\s*(.+)$').firstMatch(line);
        if (pathMatch != null) {
          out[pendingPkg] = 'path: ${pathMatch.group(1)!.trim()}';
        }
      }
    }
    return out;
  }

  static Map<String, String> _parsePubspecLockVersions(File lockFile) {
    final out = <String, String>{};
    if (!lockFile.existsSync()) return out;
    try {
      String? currentPkg;
      for (final line in lockFile.readAsLinesSync()) {
        final pkgMatch = RegExp(r'^  ([a-z][a-z0-9_]*)\s*:$').firstMatch(line);
        if (pkgMatch != null) {
          currentPkg = pkgMatch.group(1);
          continue;
        }
        if (currentPkg != null) {
          final verMatch =
              RegExp(r'^\s+version\s*:\s*"?([^"\s]+)"?').firstMatch(line);
          if (verMatch != null) {
            out[currentPkg] = verMatch.group(1)!;
            currentPkg = null;
          }
        }
      }
    } catch (_) {}
    return out;
  }

  static String? _tryDecodeUtf8Text(Uint8List bytes) {
    for (final b in bytes) {
      if (b == 0) return null; // Binary null byte
    }
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      return null;
    }
  }

  static bool _isLikelyTextName(String name, String ext) {
    if (ext.isNotEmpty && _textExtensions.contains(ext)) return true;
    final lower = name.toLowerCase();
    return lower == 'dockerfile' ||
        lower == 'makefile' ||
        lower == 'readme' ||
        lower == 'license' ||
        lower == '.gitignore' ||
        lower == '.env.example';
  }

  static String _extensionOf(String name) {
    final idx = name.lastIndexOf('.');
    if (idx <= 0 || idx == name.length - 1) return '';
    return name.substring(idx + 1).toLowerCase();
  }

  static String _parentOf(String relativePath) {
    if (relativePath.isEmpty) return '';
    final idx = relativePath.lastIndexOf('/');
    return idx < 0 ? '' : relativePath.substring(0, idx);
  }

  static String _formatMode(int mode) {
    final bits = mode & 0x1ff;
    final chars = <String>[];
    for (var shift = 6; shift >= 0; shift -= 3) {
      final triad = (bits >> shift) & 0x7;
      chars.add((triad & 4) != 0 ? 'r' : '-');
      chars.add((triad & 2) != 0 ? 'w' : '-');
      chars.add((triad & 1) != 0 ? 'x' : '-');
    }
    return chars.join();
  }

  static String _mimeTypeFor(String name, String ext) {
    switch (ext) {
      case 'quds':
        return 'text/x-quds';
      case 'qhtml':
      case 'html':
      case 'htm':
        return 'text/html';
      case 'css':
        return 'text/css';
      case 'js':
      case 'mjs':
        return 'application/javascript';
      case 'json':
        return 'application/json';
      case 'yaml':
      case 'yml':
        return 'application/yaml';
      case 'md':
        return 'text/markdown';
      case 'svg':
        return 'image/svg+xml';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'ico':
        return 'image/x-icon';
      case 'pdf':
        return 'application/pdf';
      case 'sql':
        return 'application/sql';
      case 'dart':
        return 'text/x-dart';
      default:
        return _isLikelyTextName(name, ext)
            ? 'text/plain'
            : 'application/octet-stream';
    }
  }
}
