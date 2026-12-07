/// Safe Rename / Move File with automatic cross-workspace `use file:` rewriting.
library;

import '../interpreter/workspace.dart';

/// One cross-file `use file:...` statement updated during a Safe Rename / Move.
class QudsFileImportUpdate {
  const QudsFileImportUpdate({
    required this.file,
    required this.line,
    required this.oldImportUri,
    required this.newImportUri,
  });

  final String file;
  final int line;
  final String oldImportUri;
  final String newImportUri;
}

/// Planned atomic Safe Rename / Move operation for a workspace file.
class QudsSafeRenamePlan {
  const QudsSafeRenamePlan({
    required this.oldPath,
    required this.newPath,
    required this.updates,
    required this.rewrittenFiles,
  });

  final String oldPath;
  final String newPath;
  final List<QudsFileImportUpdate> updates;
  final Map<String, String> rewrittenFiles;
}

String _normalizeRelPath(String raw) {
  final parts = raw.replaceAll('\\', '/').split('/');
  final stack = <String>[];
  for (final p in parts) {
    if (p.isEmpty || p == '.') continue;
    if (p == '..') {
      if (stack.isNotEmpty) stack.removeLast();
    } else {
      stack.add(p);
    }
  }
  return stack.join('/');
}

String _dirOf(String path) {
  final idx = path.lastIndexOf('/');
  return idx < 0 ? '' : path.substring(0, idx);
}

String _relativePathFrom(String fromDir, String toPath) {
  final fromParts = fromDir.isEmpty
      ? const <String>[]
      : fromDir.split('/').where((s) => s.isNotEmpty).toList();
  final toParts = toPath.split('/').where((s) => s.isNotEmpty).toList();
  var common = 0;
  while (common < fromParts.length &&
      common < toParts.length &&
      fromParts[common] == toParts[common]) {
    common++;
  }
  final ups = List<String>.filled(fromParts.length - common, '..');
  final rest = toParts.sublist(common);
  final rel = [...ups, ...rest].join('/');
  if (ups.isEmpty && !rel.startsWith('./')) {
    return './$rel';
  }
  return rel;
}

/// Plans a Safe Rename / Move of [oldPath] to [newPath] in [workspace],
/// finding and rewriting every matching `use file:...` import across all `.quds`
/// files (including imports inside the moved file itself when moving folders).
QudsSafeRenamePlan planSafeRenameFile(
  QudsWorkspace workspace,
  String oldPath,
  String newPath,
) {
  final normOld = _normalizeRelPath(oldPath);
  final normNew = _normalizeRelPath(newPath);
  final updates = <QudsFileImportUpdate>[];
  final rewritten = <String, String>{};
  final useFileRe = RegExp(r'^(\s*use\s+)file:([^\s#]+)(.*)$');

  for (final entry in workspace.files.entries) {
    if (!entry.key.endsWith('.quds')) continue;
    final filePath = _normalizeRelPath(entry.key);
    final isSelf = filePath == normOld;
    final fromDir = _dirOf(filePath);
    final newFromDir = isSelf ? _dirOf(normNew) : fromDir;
    final lines = entry.value.split('\n');
    var changed = false;

    for (var i = 0; i < lines.length; i++) {
      final m = useFileRe.firstMatch(lines[i]);
      if (m == null) continue;
      final rawTarget = m.group(2)!;
      final resolved = rawTarget.startsWith('./') || rawTarget.startsWith('../')
          ? _normalizeRelPath(
              fromDir.isEmpty ? rawTarget : '$fromDir/$rawTarget',
            )
          : _normalizeRelPath(rawTarget);

      if (resolved == normOld) {
        final nextUri =
            rawTarget.startsWith('./') || rawTarget.startsWith('../')
                ? 'file:${_relativePathFrom(newFromDir, normNew)}'
                : 'file:$normNew';
        final oldUri = 'file:$rawTarget';
        if (nextUri != oldUri) {
          lines[i] = '${m.group(1)}$nextUri${m.group(3)}';
          changed = true;
          updates.add(QudsFileImportUpdate(
            file: isSelf ? normNew : filePath,
            line: i + 1,
            oldImportUri: oldUri,
            newImportUri: nextUri,
          ));
        }
      } else if (isSelf &&
          (rawTarget.startsWith('./') || rawTarget.startsWith('../')) &&
          newFromDir != fromDir) {
        final nextUri = 'file:${_relativePathFrom(newFromDir, resolved)}';
        final oldUri = 'file:$rawTarget';
        if (nextUri != oldUri) {
          lines[i] = '${m.group(1)}$nextUri${m.group(3)}';
          changed = true;
          updates.add(QudsFileImportUpdate(
            file: normNew,
            line: i + 1,
            oldImportUri: oldUri,
            newImportUri: nextUri,
          ));
        }
      }
    }

    if (changed) {
      rewritten[isSelf ? normNew : entry.key] = lines.join('\n');
    }
  }

  return QudsSafeRenamePlan(
    oldPath: normOld,
    newPath: normNew,
    updates: updates,
    rewrittenFiles: rewritten,
  );
}

/// Applies [plan] atomically to [workspace], moving the file and updating all
/// affected imports in memory.
void applySafeRenamePlan(QudsWorkspace workspace, QudsSafeRenamePlan plan) {
  final oldContent = plan.rewrittenFiles[plan.newPath] ??
      workspace.readFile(plan.oldPath) ??
      '';
  workspace.deleteFile(plan.oldPath);
  workspace.writeFile(plan.newPath, oldContent);
  for (final e in plan.rewrittenFiles.entries) {
    if (e.key == plan.newPath) continue;
    workspace.writeFile(e.key, e.value);
  }
}
