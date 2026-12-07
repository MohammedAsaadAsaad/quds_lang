/// LCS line diff hunk computation and single-hunk revert (Pure Dart).
library;

enum QudsDiffHunkKind { added, modified, deleted }

/// A single contiguous diff hunk between [baseline] and [current] source text.
class QudsDiffHunk {
  const QudsDiffHunk({
    required this.kind,
    required this.startLine,
    required this.endLine,
    required this.baselineStart,
    required this.baselineEnd,
    required this.oldLines,
    required this.newLines,
  });

  final QudsDiffHunkKind kind;

  /// 1-based inclusive line range in `current` (for `deleted`, anchor line).
  final int startLine;
  final int endLine;

  /// 0-based `[baselineStart, baselineEnd)` slice in `baseline.split('\n')`.
  final int baselineStart;
  final int baselineEnd;
  final List<String> oldLines;
  final List<String> newLines;
}

/// Computes LCS-based line diff hunks between [baseline] and [current].
List<QudsDiffHunk> computeLineDiffHunks(String baseline, String current) {
  if (baseline == current) return const [];
  final a = baseline.split('\n');
  final b = current.split('\n');
  final n = a.length;
  final m = b.length;

  // Guard LCS table size for very large files
  if (n * m > 250000) {
    return [
      QudsDiffHunk(
        kind: QudsDiffHunkKind.modified,
        startLine: 1,
        endLine: m,
        baselineStart: 0,
        baselineEnd: n,
        oldLines: a,
        newLines: b,
      ),
    ];
  }

  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (a[i] == b[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        dp[i][j] = dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1];
      }
    }
  }

  // Extract edit ops: '=' equal, '-' deleted from a, '+' added in b
  final ops = <(String, int, int)>[]; // (op, aIdx, bIdx)
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      ops.add(('=', i, j));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      ops.add(('-', i, j));
      i++;
    } else {
      ops.add(('+', i, j));
      j++;
    }
  }
  while (i < n) {
    ops.add(('-', i, j));
    i++;
  }
  while (j < m) {
    ops.add(('+', i, j));
    j++;
  }

  // Group contiguous non-equal ops into QudsDiffHunk entries
  final hunks = <QudsDiffHunk>[];
  var k = 0;
  while (k < ops.length) {
    if (ops[k].$1 == '=') {
      k++;
      continue;
    }
    final oldLines = <String>[];
    final newLines = <String>[];
    final bStartA = ops[k].$2;
    final startBIdx = ops[k].$3;
    var endA = bStartA;
    var endB = startBIdx;

    while (k < ops.length && ops[k].$1 != '=') {
      final (op, ai, bi) = ops[k];
      if (op == '-') {
        oldLines.add(a[ai]);
        endA = ai + 1;
      } else {
        newLines.add(b[bi]);
        endB = bi + 1;
      }
      k++;
    }

    final QudsDiffHunkKind kind;
    final int startLine;
    final int endLine;
    if (oldLines.isEmpty) {
      kind = QudsDiffHunkKind.added;
      startLine = startBIdx + 1;
      endLine = endB;
    } else if (newLines.isEmpty) {
      kind = QudsDiffHunkKind.deleted;
      startLine = (startBIdx + 1).clamp(1, m == 0 ? 1 : m);
      endLine = startLine;
    } else {
      kind = QudsDiffHunkKind.modified;
      startLine = startBIdx + 1;
      endLine = endB;
    }

    hunks.add(QudsDiffHunk(
      kind: kind,
      startLine: startLine,
      endLine: endLine,
      baselineStart: bStartA,
      baselineEnd: endA,
      oldLines: oldLines,
      newLines: newLines,
    ));
  }
  return hunks;
}

/// Reverts ONLY the specified [hunk] in [current] back to [hunk.oldLines],
/// leaving every other change in [current] untouched.
String revertSingleHunk(String baseline, String current, QudsDiffHunk hunk) {
  final curLines = current.split('\n');
  if (hunk.kind == QudsDiffHunkKind.added) {
    final s = (hunk.startLine - 1).clamp(0, curLines.length);
    final e = hunk.endLine.clamp(s, curLines.length);
    curLines.removeRange(s, e);
  } else if (hunk.kind == QudsDiffHunkKind.deleted) {
    final insertAt = (hunk.startLine - 1).clamp(0, curLines.length);
    curLines.insertAll(insertAt, hunk.oldLines);
  } else {
    final s = (hunk.startLine - 1).clamp(0, curLines.length);
    final e = hunk.endLine.clamp(s, curLines.length);
    curLines.replaceRange(s, e, hunk.oldLines);
  }
  return curLines.join('\n');
}
