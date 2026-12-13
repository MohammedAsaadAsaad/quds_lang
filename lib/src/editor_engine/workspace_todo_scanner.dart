/// Workspace-wide TODO / FIXME / BUG / HACK / NOTE scanner (Pure Dart).
library;

import '../interpreter/workspace.dart';
import 'editor_source_utils.dart';

/// A tracked task comment extracted across the workspace.
class QudsWorkspaceTodoEntry {
  const QudsWorkspaceTodoEntry({
    required this.file,
    required this.line,
    required this.column,
    required this.tag,
    required this.text,
  });

  final String file;
  final int line;
  final int column;

  /// `'TODO'`, `'FIXME'`, `'BUG'`, `'HACK'`, or `'NOTE'`.
  final String tag;
  final String text;

  int get priority => switch (tag) {
        'BUG' => 0,
        'FIXME' => 1,
        'HACK' => 2,
        'TODO' => 3,
        _ => 4,
      };
}

final RegExp _todoTagRe = RegExp(
  r'(?:#|//|/\*|<!--)\s*(TODO|FIXME|BUG|HACK|NOTE)\b\s*:?\s*(.*)$',
  caseSensitive: false,
);

/// Scans every text source file in [workspace] for `TODO`, `FIXME`, `BUG`,
/// `HACK`, and `NOTE` comments, ordered by severity priority then file & line.
List<QudsWorkspaceTodoEntry> scanWorkspaceTodoItems(QudsWorkspace workspace) {
  final items = <QudsWorkspaceTodoEntry>[];
  final sortedFiles = workspace.files.keys.toList()..sort();
  for (final file in sortedFiles) {
    if (isExternalPackageWorkspacePath(file)) continue;
    final content = workspace.files[file] ?? '';
    if (content.isEmpty) continue;
    final lines = content.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final m = _todoTagRe.firstMatch(lines[i]);
      if (m == null) continue;
      final tag = m.group(1)!.toUpperCase();
      var body = (m.group(2) ?? '').trim();
      body = body.replaceAll(RegExp(r'(\*/|-->)\s*$'), '').trim();
      items.add(QudsWorkspaceTodoEntry(
        file: file,
        line: i + 1,
        column: m.start + 1,
        tag: tag,
        text: body.isEmpty ? tag : body,
      ));
    }
  }
  items.sort((a, b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    final f = a.file.compareTo(b.file);
    if (f != 0) return f;
    return a.line.compareTo(b.line);
  });
  return items;
}
