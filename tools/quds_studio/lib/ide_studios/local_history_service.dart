/// Local History & Time-Travel Snapshot store for Quds IDE (JetBrains-style).
///
/// Automatically records lightweight timestamped versions of `.quds` and
/// workspace files on save, quick-fix, organize-imports, refactoring, and
/// code-generation events — even without Git — and computes clean line-level
/// diffs with 1-click restoration.
library;

/// A single timestamped snapshot of a workspace file.
class QudsHistorySnapshot {
  const QudsHistorySnapshot({
    required this.id,
    required this.filePath,
    required this.label,
    required this.timestamp,
    required this.content,
    required this.lineCount,
  });

  final String id;
  final String filePath;
  final String label;
  final DateTime timestamp;
  final String content;
  final int lineCount;
}

/// Kind of line change in [QudsHistoryDiffLine].
enum QudsDiffLineKind { unchanged, added, removed }

/// Single line entry in a snapshot-to-current diff.
class QudsHistoryDiffLine {
  const QudsHistoryDiffLine({
    required this.kind,
    required this.text,
    this.oldLine,
    this.newLine,
  });

  final QudsDiffLineKind kind;
  final String text;
  final int? oldLine;
  final int? newLine;
}

/// In-memory per-file Local History ring buffer with diff & restore helpers.
class QudsLocalHistoryStore {
  QudsLocalHistoryStore({this.maxSnapshotsPerFile = 40});

  final int maxSnapshotsPerFile;
  final Map<String, List<QudsHistorySnapshot>> _byFile = {};
  int _seq = 0;

  /// Records a snapshot for [filePath] if content differs from the latest entry.
  QudsHistorySnapshot? record(
    String filePath,
    String content, {
    required String label,
    DateTime? timestamp,
    bool force = false,
  }) {
    final list = _byFile.putIfAbsent(filePath, () => []);
    if (!force && list.isNotEmpty && list.first.content == content) {
      return null;
    }
    _seq++;
    final snap = QudsHistorySnapshot(
      id: 'snap_$_seq',
      filePath: filePath,
      label: label,
      timestamp: timestamp ?? DateTime.now(),
      content: content,
      lineCount: content.isEmpty ? 0 : content.split('\n').length,
    );
    list.insert(0, snap);
    if (list.length > maxSnapshotsPerFile) {
      list.removeRange(maxSnapshotsPerFile, list.length);
    }
    return snap;
  }

  /// Returns newest-first snapshots recorded for [filePath].
  List<QudsHistorySnapshot> snapshotsFor(String filePath) =>
      List.unmodifiable(_byFile[filePath] ?? const []);

  /// Total snapshots stored across all workspace files.
  int get totalSnapshots =>
      _byFile.values.fold(0, (acc, list) => acc + list.length);

  /// Computes a clean LCS-based line diff from [before] to [after].
  static List<QudsHistoryDiffLine> computeDiff(String before, String after) {
    final a = before.isEmpty ? const <String>[] : before.split('\n');
    final b = after.isEmpty ? const <String>[] : after.split('\n');
    final m = a.length;
    final n = b.length;

    // Guard for very large files: fall back to prefix/suffix diff.
    if (m * n > 250000) {
      return _simpleDiff(a, b);
    }

    final dp = List<List<int>>.generate(
      m + 1,
      (_) => List<int>.filled(n + 1, 0),
    );
    for (var i = m - 1; i >= 0; i--) {
      for (var j = n - 1; j >= 0; j--) {
        if (a[i] == b[j]) {
          dp[i][j] = dp[i + 1][j + 1] + 1;
        } else {
          dp[i][j] = dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1];
        }
      }
    }

    final out = <QudsHistoryDiffLine>[];
    var i = 0;
    var j = 0;
    while (i < m && j < n) {
      if (a[i] == b[j]) {
        out.add(QudsHistoryDiffLine(
          kind: QudsDiffLineKind.unchanged,
          text: a[i],
          oldLine: i + 1,
          newLine: j + 1,
        ));
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        out.add(QudsHistoryDiffLine(
          kind: QudsDiffLineKind.removed,
          text: a[i],
          oldLine: i + 1,
        ));
        i++;
      } else {
        out.add(QudsHistoryDiffLine(
          kind: QudsDiffLineKind.added,
          text: b[j],
          newLine: j + 1,
        ));
        j++;
      }
    }
    while (i < m) {
      out.add(QudsHistoryDiffLine(
        kind: QudsDiffLineKind.removed,
        text: a[i],
        oldLine: i + 1,
      ));
      i++;
    }
    while (j < n) {
      out.add(QudsHistoryDiffLine(
        kind: QudsDiffLineKind.added,
        text: b[j],
        newLine: j + 1,
      ));
      j++;
    }
    return out;
  }

  static List<QudsHistoryDiffLine> _simpleDiff(List<String> a, List<String> b) {
    final out = <QudsHistoryDiffLine>[];
    var i = 0;
    while (i < a.length && i < b.length && a[i] == b[i]) {
      out.add(QudsHistoryDiffLine(
        kind: QudsDiffLineKind.unchanged,
        text: a[i],
        oldLine: i + 1,
        newLine: i + 1,
      ));
      i++;
    }
    for (var k = i; k < a.length; k++) {
      out.add(QudsHistoryDiffLine(
        kind: QudsDiffLineKind.removed,
        text: a[k],
        oldLine: k + 1,
      ));
    }
    for (var k = i; k < b.length; k++) {
      out.add(QudsHistoryDiffLine(
        kind: QudsDiffLineKind.added,
        text: b[k],
        newLine: k + 1,
      ));
    }
    return out;
  }
}
