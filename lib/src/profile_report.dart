/// CPU & memory profiling report generator mapped to original `.quds` lines.
///
/// Produces:
/// - Human-readable terminal summary tables
/// - Machine-readable JSON (`--format=json`)
/// - Brendan Gregg / Speedscope folded stacks (`--format=folded`)
/// - Self-contained interactive HTML/SVG flamegraphs (`--flamegraph=...`)
library;

import 'dart:convert';
import 'dart:math' as math;

import 'interpreter/policy.dart';
import 'interpreter/profiler.dart';
import 'interpreter/session.dart';

/// Complete profiling snapshot for one `.quds` run.
class QudsProfileReport {
  const QudsProfileReport({
    required this.file,
    required this.sourceLines,
    required this.elapsedMicros,
    required this.totalSteps,
    required this.totalCalls,
    required this.estimatedHeapBytes,
    required this.rssBeforeBytes,
    required this.rssAfterBytes,
    required this.hotLines,
    required this.callTrees,
    required this.printedLines,
    required this.runs,
  });

  final String file;
  final List<String> sourceLines;
  final int elapsedMicros;
  final int totalSteps;
  final int totalCalls;
  final int estimatedHeapBytes;
  final int rssBeforeBytes;
  final int rssAfterBytes;
  final List<QudsLineProfile> hotLines;
  final List<QudsCallNode> callTrees;
  final List<String> printedLines;
  final int runs;

  int get rssDeltaBytes => rssAfterBytes - rssBeforeBytes;

  /// Builds a [QudsProfileReport] by executing [source] with [QudsProfiler].
  static Future<QudsProfileReport> profileSource(
    String source, {
    required String file,
    int runs = 1,
    int rssBeforeBytes = 0,
    int Function()? readRssBytes,
    QudsExecutionPolicy? policy,
  }) async {
    final effectiveRuns = runs < 1 ? 1 : runs;
    final effectivePolicy = policy ?? QudsExecutionPolicy.scientific();
    final profiler = QudsProfiler(enabled: true, maxCallNodes: 12000);

    final runnable = _wrapAutoMain(source);
    final beforeRss = rssBeforeBytes;
    var lastSteps = 0;
    var lastHeap = 0;
    var lastPrinted = const <String>[];
    final sw = Stopwatch()..start();

    for (var i = 0; i < effectiveRuns; i++) {
      final session = QudsSession(
        policy: effectivePolicy,
        profiler: profiler,
      );
      final res = await session.run(runnable, file: file);
      if (!res.succeeded) {
        throw StateError('Profiling run failed: ${res.error}');
      }
      lastSteps = res.stepsExecuted;
      lastHeap = session.allocatedBytes;
      lastPrinted = List<String>.from(res.printedLines);
    }
    sw.stop();
    final afterRss = readRssBytes != null ? readRssBytes() : beforeRss;

    return QudsProfileReport(
      file: file,
      sourceLines: source.split('\n'),
      elapsedMicros: sw.elapsedMicroseconds,
      totalSteps: lastSteps,
      totalCalls: profiler.totalCalls,
      estimatedHeapBytes: lastHeap,
      rssBeforeBytes: beforeRss,
      rssAfterBytes: afterRss,
      hotLines: profiler.hotspots(top: 50),
      callTrees: profiler.callTrees,
      printedLines: lastPrinted,
      runs: effectiveRuns,
    );
  }

  static String _wrapAutoMain(String source) {
    final hasAsyncMain =
        RegExp(r'^main\s*\(\s*\)\s+async\b', multiLine: true).hasMatch(source);
    final hasSyncMain = !hasAsyncMain &&
        RegExp(r'^main\s*\(\s*\)', multiLine: true).hasMatch(source);
    final callsMainTopLevel =
        RegExp(r'^(?:await\s+)?main\s*\(\s*\)\s*$', multiLine: true)
            .hasMatch(source);
    if (callsMainTopLevel) return source;
    if (hasAsyncMain) return '$source\nawait main()\n';
    if (hasSyncMain) return '$source\nmain()\n';
    return source;
  }

  String _snippetFor(int line) {
    if (line < 1 || line > sourceLines.length) return '';
    return sourceLines[line - 1].trim();
  }

  /// Generates standard folded stack lines (`frame1;frame2 <micros>`),
  /// compatible with Speedscope and Brendan Gregg's `flamegraph.pl`.
  List<String> toFoldedStackLines() {
    final counts = <String, int>{};

    void walk(QudsCallNode node, List<String> prefix) {
      final frame = '${node.name} ($file:${node.line})';
      final path = [...prefix, frame];
      var childMicros = 0;
      for (final c in node.children) {
        childMicros += c.durationMicros;
        walk(c, path);
      }
      final selfMicros = math.max(1, node.durationMicros - childMicros);
      final key = path.join(';');
      counts[key] = (counts[key] ?? 0) + selfMicros;
    }

    for (final root in callTrees) {
      walk(root, const []);
    }

    // If top-level script has no user function calls, emit per-line stacks.
    if (counts.isEmpty) {
      for (final h in hotLines) {
        final key = '<script>;${h.file}:${h.line}';
        counts[key] = math.max(1, h.totalMicros > 0 ? h.totalMicros : h.hits);
      }
    }

    final lines = <String>[
      for (final e in counts.entries) '${e.key} ${e.value}',
    ]..sort();
    return lines;
  }

  String toFoldedStacks() => '${toFoldedStackLines().join('\n')}\n';

  /// Machine-readable JSON profile mapped to original `.quds` source lines.
  Map<String, Object?> toJson({int top = 20}) {
    return {
      'schema': 'quds.profile.v1',
      'file': file,
      'runs': runs,
      'elapsedMicros': elapsedMicros,
      'elapsedMs': double.parse((elapsedMicros / 1000.0).toStringAsFixed(3)),
      'totalSteps': totalSteps,
      'totalCalls': totalCalls,
      'memory': {
        'estimatedHeapBytes': estimatedHeapBytes,
        'rssBeforeBytes': rssBeforeBytes,
        'rssAfterBytes': rssAfterBytes,
        'rssDeltaBytes': rssDeltaBytes,
      },
      'hotLines': [
        for (final h in hotLines.take(top))
          {
            'file': h.file,
            'line': h.line,
            'hits': h.hits,
            'totalMicros': h.totalMicros,
            'source': _snippetFor(h.line),
          },
      ],
      'callTrees': [for (final r in callTrees) r.toJson()],
      'foldedStacks': toFoldedStackLines(),
    };
  }

  /// Human-readable terminal summary table.
  String formatTerminalReport({int top = 15}) {
    final buf = StringBuffer();
    buf.writeln('Quds Profile Report — $file');
    buf.writeln(
      '  Elapsed: ${(elapsedMicros / 1000.0).toStringAsFixed(2)} ms '
      '(${runs}x run${runs == 1 ? '' : 's'})  |  '
      'Steps: $totalSteps  |  Calls: $totalCalls',
    );
    buf.writeln(
      '  Memory : heap ~${_fmtBytes(estimatedHeapBytes)}  |  '
      'RSS ${_fmtBytes(rssAfterBytes)} (Δ ${_fmtSignedBytes(rssDeltaBytes)})',
    );
    buf.writeln();
    if (hotLines.isEmpty) {
      buf.writeln('  (no statement line samples recorded)');
    } else {
      buf.writeln('  Top Hot Lines (.quds):');
      buf.writeln('  Line   |     Hits |    Time (µs) | Source');
      buf.writeln(
          '  -------+----------+--------------+----------------------------------------');
      for (final h in hotLines.take(top)) {
        final ln = '${h.line}'.padLeft(6);
        final hits = '${h.hits}'.padLeft(8);
        final us = '${h.totalMicros}'.padLeft(12);
        var src = _snippetFor(h.line);
        if (src.length > 56) src = '${src.substring(0, 53)}...';
        buf.writeln('  $ln | $hits | $us | $src');
      }
    }
    return buf.toString();
  }

  /// Generates a self-contained interactive HTML/SVG CPU & Memory flamegraph.
  String toFlamegraphHtml({int top = 20}) {
    final stacks = toFoldedStackLines();
    final jsonPayload = jsonEncode(toJson(top: top));
    final escapedFile = _escapeHtml(file);
    final escapedStacks = jsonEncode(stacks);

    return '''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Quds Flamegraph — $escapedFile</title>
<style>
  :root { color-scheme: dark; }
  body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #070d19; color: #e2e8f0; }
  header { padding: 16px 24px; background: #0f172a; border-bottom: 1px solid #1e293b; display: flex; flex-wrap: wrap; gap: 16px; align-items: center; justify-content: space-between; }
  h1 { margin: 0; font-size: 18px; color: #10b981; }
  .stats { display: flex; flex-wrap: wrap; gap: 12px; font-family: ui-monospace, monospace; font-size: 12px; }
  .pill { background: #1e293b; padding: 6px 10px; border-radius: 8px; }
  main { padding: 20px 24px; max-width: 1280px; margin: 0 auto; }
  .card { background: #0f172a; border: 1px solid #1e293b; border-radius: 12px; padding: 16px; margin-bottom: 18px; }
  #flame { width: 100%; min-height: 220px; overflow-x: auto; }
  .frame { cursor: pointer; transition: opacity 0.12s; }
  .frame:hover { opacity: 0.85; stroke: #fff; stroke-width: 1; }
  #tooltip { font-family: ui-monospace, monospace; font-size: 12px; color: #38bdf8; min-height: 20px; margin-bottom: 8px; }
  table { width: 100%; border-collapse: collapse; font-family: ui-monospace, monospace; font-size: 12px; }
  th, td { padding: 8px 10px; border-bottom: 1px solid #1e293b; text-align: left; }
  th { color: #94a3b8; }
  .bar { height: 8px; background: linear-gradient(90deg, #10b981, #f59e0b, #ef4444); border-radius: 4px; }
</style>
</head>
<body>
<header>
  <h1>Quds Flamegraph &amp; Profiler — $escapedFile</h1>
  <div class="stats">
    <span class="pill">Elapsed: ${(elapsedMicros / 1000.0).toStringAsFixed(2)} ms</span>
    <span class="pill">Steps: $totalSteps</span>
    <span class="pill">Calls: $totalCalls</span>
    <span class="pill">Heap: ~${_fmtBytes(estimatedHeapBytes)}</span>
    <span class="pill">RSS: ${_fmtBytes(rssAfterBytes)}</span>
  </div>
</header>
<main>
  <div class="card">
    <div id="tooltip">Hover any frame to inspect .quds call stack &amp; time.</div>
    <svg id="flame" xmlns="http://www.w3.org/2000/svg"></svg>
  </div>
  <div class="card">
    <h2 style="margin:0 0 10px 0;font-size:15px;">Hot .quds Source Lines</h2>
    <table>
      <thead><tr><th>Line</th><th>Hits</th><th>Time (µs)</th><th>Heat</th><th>Source</th></tr></thead>
      <tbody id="hot-body"></tbody>
    </table>
  </div>
</main>
<script>
const profile = $jsonPayload;
const folded = $escapedStacks;

// Render SVG Flamegraph
(function renderFlame() {
  const svg = document.getElementById('flame');
  const tip = document.getElementById('tooltip');
  const rows = [];
  let total = 0;
  for (const line of folded) {
    const idx = line.lastIndexOf(' ');
    if (idx <= 0) continue;
    const frames = line.slice(0, idx).split(';');
    const weight = Math.max(1, parseInt(line.slice(idx + 1), 10) || 1);
    total += weight;
    rows.push({ frames, weight });
  }
  const maxDepth = rows.reduce((m, r) => Math.max(m, r.frames.length), 1);
  const width = 1120;
  const rowH = 26;
  const height = Math.max(120, (maxDepth + 1) * rowH + 16);
  svg.setAttribute('viewBox', '0 0 ' + width + ' ' + height);
  svg.setAttribute('height', String(height));

  const palette = ['#10b981', '#0ea5e9', '#f59e0b', '#f97316', '#ef4444', '#8b5cf6'];
  let xCursor = 0;
  for (const r of rows) {
    const w = Math.max(4, (r.weight / Math.max(1, total)) * width);
    r.frames.forEach((label, depth) => {
      const y = height - (depth + 1) * rowH - 6;
      const g = document.createElementNS('http://www.w3.org/2000/svg', 'g');
      g.setAttribute('class', 'frame');
      const rect = document.createElementNS('http://www.w3.org/2000/svg', 'rect');
      rect.setAttribute('x', xCursor.toFixed(1));
      rect.setAttribute('y', String(y));
      rect.setAttribute('width', Math.max(2, w - 1).toFixed(1));
      rect.setAttribute('height', String(rowH - 3));
      rect.setAttribute('rx', '4');
      rect.setAttribute('fill', palette[(depth + label.length) % palette.length]);
      g.appendChild(rect);
      if (w > 44) {
        const text = document.createElementNS('http://www.w3.org/2000/svg', 'text');
        text.setAttribute('x', (xCursor + 6).toFixed(1));
        text.setAttribute('y', String(y + 16));
        text.setAttribute('fill', '#04111d');
        text.setAttribute('font-size', '11');
        text.setAttribute('font-family', 'ui-monospace, monospace');
        text.setAttribute('font-weight', '700');
        text.textContent = label.length > Math.floor(w / 7) ? label.slice(0, Math.max(4, Math.floor(w / 7) - 1)) + '…' : label;
        g.appendChild(text);
      }
      const pct = ((r.weight / Math.max(1, total)) * 100).toFixed(1);
      g.addEventListener('mouseenter', () => {
        tip.textContent = label + ' — ' + r.weight + ' µs (' + pct + '%)';
      });
      svg.appendChild(g);
    });
    xCursor += w;
  }
})();

// Render Hot Lines Table
(function renderHotLines() {
  const tbody = document.getElementById('hot-body');
  const maxHits = Math.max(1, ...profile.hotLines.map(h => h.hits));
  for (const h of profile.hotLines) {
    const tr = document.createElement('tr');
    const pct = Math.max(4, Math.round((h.hits / maxHits) * 100));
    tr.innerHTML =
      '<td>L' + h.line + '</td>' +
      '<td>' + h.hits + '</td>' +
      '<td>' + h.totalMicros + '</td>' +
      '<td style="width:160px"><div class="bar" style="width:' + pct + '%"></div></td>' +
      '<td>' + String(h.source || '').replace(/[&<>]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;'}[c])) + '</td>';
    tbody.appendChild(tr);
  }
})();
</script>
</body>
</html>
''';
  }

  static String _escapeHtml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _fmtBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024.0).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024.0 * 1024.0)).toStringAsFixed(2)} MB';
  }

  static String _fmtSignedBytes(int bytes) {
    final sign = bytes >= 0 ? '+' : '-';
    return '$sign${_fmtBytes(bytes.abs())}';
  }
}
