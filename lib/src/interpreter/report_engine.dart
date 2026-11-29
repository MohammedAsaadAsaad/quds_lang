/// Pillar 5 — Headless Pure-Dart Server Report, BI & SVG/HTML/Markdown Export Engine.
///
/// 100% pure Dart (zero `dart:io` or Flutter dependencies) — runs on Dart
/// servers, CLI pipelines, Web, and Flutter to execute `.quds` analytics
/// templates and render print-ready HTML reports with inline vector 2D & 3D
/// SVG charts, KPIs, styled tables, Markdown, and structured JSON payloads.
library;

import 'host_bridge.dart';
import 'outputs.dart';
import 'policy.dart';
import 'session.dart';
import 'workspace.dart';

/// A single KPI metric card emitted into a [QudsCompiledReport].
class QudsReportKpi {
  const QudsReportKpi({
    required this.title,
    required this.value,
    this.delta = '',
    this.color = '#38BDF8',
  });

  final String title;
  final String value;
  final String delta;
  final String color;

  Map<String, Object?> toJson() => {
        'title': title,
        'value': value,
        if (delta.isNotEmpty) 'delta': delta,
        'color': color,
      };
}

/// Self-contained compiled Business Intelligence / Scientific Report produced
/// headlessly by [QudsReportEngine] without needing Flutter or a browser.
class QudsCompiledReport {
  const QudsCompiledReport({
    required this.succeeded,
    required this.title,
    required this.subtitle,
    required this.generatedAt,
    required this.elapsed,
    required this.kpis,
    required this.plots2d,
    required this.charts3d,
    required this.tables,
    required this.notes,
    required this.printedLines,
    this.error,
  });

  final bool succeeded;
  final String title;
  final String subtitle;
  final DateTime generatedAt;
  final Duration elapsed;
  final List<QudsReportKpi> kpis;
  final List<QudsPlot2DOutput> plots2d;
  final List<QudsSurface3DOutput> charts3d;
  final List<QudsTableOutput> tables;
  final List<String> notes;
  final List<String> printedLines;
  final String? error;

  /// Exports every 2D and 3D chart in this report as standalone vector SVG.
  List<String> toSvgList({int width = 680, int height = 400}) => [
        for (final p in plots2d) p.toSvg(width: width, height: height),
        for (final s in charts3d) s.toSvg(width: width, height: height),
      ];

  /// Renders a complete, self-contained, print-ready HTML5/CSS3 report document
  /// with embedded vector SVG 2D & 3D charts, KPI grid, tables, and notes.
  String toHtmlDocument({
    String dir = 'rtl',
    String theme = 'paper',
    int chartWidth = 680,
    int chartHeight = 380,
  }) {
    final isDark = theme == 'dark' || theme == 'midnight';
    final bg = isDark ? '#0B1120' : (theme == 'paper' ? '#FFFDF7' : '#F8FAFC');
    final card = isDark ? '#111C33' : '#FFFFFF';
    final fg = isDark ? '#F1F5F9' : '#0F172A';
    final muted = isDark ? '#94A3B8' : '#475569';
    final border = isDark ? '#1E293B' : '#E2E8F0';

    final buf = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="${dir == 'rtl' ? 'ar' : 'en'}" dir="$dir">')
      ..writeln('<head>')
      ..writeln('<meta charset="utf-8"/>')
      ..writeln(
          '<meta name="viewport" content="width=device-width, initial-scale=1"/>')
      ..writeln('<title>${_htmlEsc(title)}</title>')
      ..writeln('<style>')
      ..writeln(
          'body{margin:0;padding:24px;font-family:system-ui,-apple-system,Segoe UI,sans-serif;background:$bg;color:$fg;line-height:1.55;}')
      ..writeln('.wrap{max-width:980px;margin:0 auto;}')
      ..writeln(
          '.hdr{border-bottom:2px solid $border;padding-bottom:14px;margin-bottom:20px;display:flex;justify-content:space-between;align-items:flex-end;flex-wrap:wrap;gap:8px;}')
      ..writeln('.hdr h1{margin:0;font-size:24px;}')
      ..writeln('.hdr p{margin:4px 0 0;color:$muted;font-size:13px;}')
      ..writeln(
          '.kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px;margin-bottom:20px;}')
      ..writeln(
          '.kpi{background:$card;border:1px solid $border;border-radius:12px;padding:14px;border-top:3px solid var(--c,#38BDF8);}')
      ..writeln('.kpi-t{font-size:12px;color:$muted;font-weight:600;}')
      ..writeln('.kpi-v{font-size:22px;font-weight:800;margin-top:4px;}')
      ..writeln(
          '.kpi-d{font-size:11.5px;color:#10B981;font-weight:700;margin-top:2px;}')
      ..writeln(
          '.card{background:$card;border:1px solid $border;border-radius:14px;padding:16px;margin-bottom:18px;page-break-inside:avoid;}')
      ..writeln(
          '.card svg{width:100%;height:auto;border-radius:10px;display:block;}')
      ..writeln(
          'table{width:100%;border-collapse:collapse;font-size:13px;margin-top:8px;}')
      ..writeln(
          'th,td{padding:9px 11px;border-bottom:1px solid $border;text-align:${dir == 'rtl' ? 'right' : 'left'};}')
      ..writeln('th{color:$muted;font-weight:700;font-size:12px;}')
      ..writeln(
          '.note{padding:10px 14px;border-inline-start:3px solid #38BDF8;background:$card;border-radius:8px;margin-bottom:10px;font-size:13.5px;}')
      ..writeln(
          '@media print{body{background:#fff;padding:0;}.card{box-shadow:none;break-inside:avoid;}}')
      ..writeln('</style>')
      ..writeln('</head>')
      ..writeln('<body><div class="wrap">')
      ..writeln('<header class="hdr"><div><h1>${_htmlEsc(title)}</h1>')
      ..writeln(subtitle.isNotEmpty ? '<p>${_htmlEsc(subtitle)}</p>' : '')
      ..writeln(
          '</div><p>Generated ${generatedAt.toUtc().toIso8601String().split('.').first} UTC · ${(elapsed.inMicroseconds / 1000).toStringAsFixed(1)} ms</p></header>');

    if (kpis.isNotEmpty) {
      buf.writeln('<section class="kpis">');
      for (final k in kpis) {
        buf.writeln(
            '<div class="kpi" style="--c:${_htmlEsc(k.color)}"><div class="kpi-t">${_htmlEsc(k.title)}</div><div class="kpi-v">${_htmlEsc(k.value)}</div>${k.delta.isNotEmpty ? '<div class="kpi-d">${_htmlEsc(k.delta)}</div>' : ''}</div>');
      }
      buf.writeln('</section>');
    }

    for (final p in plots2d) {
      buf.writeln('<section class="card">');
      buf.writeln(p.toSvg(width: chartWidth, height: chartHeight));
      buf.writeln('</section>');
    }

    for (final s in charts3d) {
      buf.writeln('<section class="card">');
      buf.writeln(s.toSvg(width: chartWidth, height: chartHeight));
      buf.writeln('</section>');
    }

    for (final t in tables) {
      buf.writeln('<section class="card">');
      if (t.title != null && t.title!.isNotEmpty) {
        buf.writeln('<h3 style="margin:0 0 8px">${_htmlEsc(t.title!)}</h3>');
      }
      buf.writeln('<table><thead><tr>');
      for (final col in t.columns) {
        buf.writeln('<th>${_htmlEsc(col)}</th>');
      }
      buf.writeln('</tr></thead><tbody>');
      for (final row in t.rows) {
        buf.writeln('<tr>');
        for (final cell in row) {
          buf.writeln('<td>${_htmlEsc('$cell')}</td>');
        }
        buf.writeln('</tr>');
      }
      buf.writeln('</tbody></table></section>');
    }

    if (notes.isNotEmpty) {
      buf.writeln('<section>');
      for (final n in notes) {
        buf.writeln('<div class="note">${_htmlEsc(n)}</div>');
      }
      buf.writeln('</section>');
    }

    buf.writeln('</div></body></html>');
    return buf.toString();
  }

  /// Renders a clean GitHub-Flavored Markdown report.
  String toMarkdown() {
    final buf = StringBuffer()..writeln('# $title');
    if (subtitle.isNotEmpty) buf.writeln('\n_${subtitle}_');
    if (kpis.isNotEmpty) {
      buf.writeln('\n## Key Metrics\n');
      buf.writeln('| Metric | Value | Delta |');
      buf.writeln('| --- | --- | --- |');
      for (final k in kpis) {
        buf.writeln('| ${k.title} | **${k.value}** | ${k.delta} |');
      }
    }
    for (final t in tables) {
      buf.writeln('\n## ${t.title ?? 'Table'}\n');
      buf.writeln('| ${t.columns.join(' | ')} |');
      buf.writeln('| ${List.filled(t.columns.length, '---').join(' | ')} |');
      for (final row in t.rows) {
        buf.writeln('| ${row.map((c) => '$c').join(' | ')} |');
      }
    }
    if (plots2d.isNotEmpty || charts3d.isNotEmpty) {
      buf.writeln('\n## Embedded Charts\n');
      for (final p in plots2d) {
        buf.writeln(
            '- **2D Chart:** ${p.title ?? 'Untitled'} (${p.series.length} series)');
      }
      for (final s in charts3d) {
        buf.writeln('- **3D Chart:** ${s.title ?? 'Untitled'} (${s.colorMap})');
      }
    }
    if (notes.isNotEmpty) {
      buf.writeln('\n## Notes\n');
      for (final n in notes) {
        buf.writeln('- $n');
      }
    }
    return buf.toString().trim();
  }

  Map<String, Object?> toJson() => {
        'succeeded': succeeded,
        'title': title,
        'subtitle': subtitle,
        'generatedAt': generatedAt.toUtc().toIso8601String(),
        'elapsedMs': elapsed.inMicroseconds / 1000.0,
        if (error != null) 'error': error,
        'kpis': [for (final k in kpis) k.toJson()],
        'plots2d': [for (final p in plots2d) p.toJson()],
        'charts3d': [for (final s in charts3d) s.toJson()],
        'tables': [for (final t in tables) t.toJson()],
        'notes': notes,
        'printedLines': printedLines,
      };
}

/// Pure-Dart Headless Report & BI Generation Engine.
class QudsReportEngine {
  QudsReportEngine({
    this.maxSteps = 500000,
    this.timeout = const Duration(seconds: 5),
  });

  final int maxSteps;
  final Duration timeout;

  /// Renders a single `.quds` report script with injected [params] & [datasets].
  Future<QudsCompiledReport> renderSource(
    String source, {
    String fileName = 'report.quds',
    Map<String, Object?> params = const {},
    Map<String, Object?> datasets = const {},
    String defaultTitle = 'Quds Report',
  }) =>
      _execute(
        source: source,
        fileName: fileName,
        params: params,
        datasets: datasets,
        defaultTitle: defaultTitle,
      );

  /// Renders a multi-file `.quds` report workspace (with `assets/` and modules).
  Future<QudsCompiledReport> renderWorkspace(
    QudsWorkspace workspace, {
    Map<String, Object?> params = const {},
    Map<String, Object?> datasets = const {},
    String defaultTitle = 'Quds Report',
  }) =>
      _execute(
        workspace: workspace,
        params: params,
        datasets: datasets,
        defaultTitle: defaultTitle,
      );

  /// Renders a batch of parameterized reports (e.g. per client, branch, or month).
  Future<List<QudsCompiledReport>> renderBatch(
    String source,
    List<Map<String, Object?>> batchParams, {
    Map<String, Object?> sharedDatasets = const {},
    String defaultTitle = 'Quds Batch Report',
  }) async {
    final results = <QudsCompiledReport>[];
    for (final p in batchParams) {
      results.add(await renderSource(
        source,
        params: p,
        datasets: sharedDatasets,
        defaultTitle: defaultTitle,
      ));
    }
    return results;
  }

  Future<QudsCompiledReport> _execute({
    String? source,
    QudsWorkspace? workspace,
    String fileName = 'report.quds',
    required Map<String, Object?> params,
    required Map<String, Object?> datasets,
    required String defaultTitle,
  }) async {
    final sw = Stopwatch()..start();
    var title = defaultTitle;
    var subtitle = '';
    final kpis = <QudsReportKpi>[];
    final notes = <String>[];

    final policy = QudsExecutionPolicy.scientific(
      maxSteps: maxSteps,
      timeout: timeout,
      allowedLibraries: const {
        'quds:core',
        'quds:collection',
        'quds:text',
        'quds:json',
        'quds:math',
        'quds:data',
        'quds:viz',
        'quds:assets',
        'dart:math',
        'dart:core',
        'host:report',
      },
    );

    final session = QudsSession(policy: policy);
    final mod = QudsHostModuleBuilder('host:report')
      ..function(
        'meta',
        (pos, named, ctx) {
          if (named.containsKey('title')) {
            title = '${named['title']}';
          } else if (pos.isNotEmpty) {
            title = '${pos[0]}';
          }
          if (named.containsKey('subtitle')) {
            subtitle = '${named['subtitle']}';
          } else if (pos.length > 1) {
            subtitle = '${pos[1]}';
          }
          return true;
        },
        documentation: 'Sets the compiled report title and subtitle.',
      )
      ..function(
        'param',
        (pos, named, ctx) {
          final key = '${pos[0]}';
          if (params.containsKey(key)) return params[key];
          return named['defaultValue'] ?? (pos.length > 1 ? pos[1] : null);
        },
        documentation: 'Reads an injected report parameter by key.',
      )
      ..function(
        'dataset',
        (pos, named, ctx) {
          final key = '${pos[0]}';
          return datasets[key];
        },
        documentation: 'Reads an injected report dataset (List or Map).',
      )
      ..function(
        'kpi',
        (pos, named, ctx) {
          kpis.add(QudsReportKpi(
            title: pos.isNotEmpty ? '${pos[0]}' : '${named['title'] ?? ''}',
            value: pos.length > 1 ? '${pos[1]}' : '${named['value'] ?? ''}',
            delta:
                (named['delta'] ?? (pos.length > 2 ? pos[2] : '')).toString(),
            color: (named['color'] as String?) ?? '#38BDF8',
          ));
          return true;
        },
        documentation: 'Adds a styled KPI card to the compiled report.',
      )
      ..function(
        'note',
        (pos, named, ctx) {
          if (pos.isNotEmpty) notes.add('${pos[0]}');
          return true;
        },
        documentation: 'Appends an executive note paragraph to the report.',
      );
    session.registerHostModule(mod.build());

    if (workspace != null) {
      session.attachWorkspace(QudsWorkspace.fromJson(workspace.toJson()));
    }

    try {
      final res = workspace != null
          ? await session.runProject()
          : await session.run(source!, file: fileName);
      sw.stop();

      // Also auto-lift QudsFormOutput entries into KPIs if none were explicit
      for (final form in res.outputs.whereType<QudsFormOutput>()) {
        if (title == defaultTitle && form.title != null) title = form.title!;
        for (final entry in form.entries.entries) {
          kpis.add(QudsReportKpi(title: entry.key, value: '${entry.value}'));
        }
      }

      return QudsCompiledReport(
        succeeded: res.succeeded,
        title: title,
        subtitle: subtitle,
        generatedAt: DateTime.now(),
        elapsed: sw.elapsed,
        kpis: List.unmodifiable(kpis),
        plots2d: List.unmodifiable(res.outputs.whereType<QudsPlot2DOutput>()),
        charts3d:
            List.unmodifiable(res.outputs.whereType<QudsSurface3DOutput>()),
        tables: List.unmodifiable(res.outputs.whereType<QudsTableOutput>()),
        notes: List.unmodifiable(notes),
        printedLines: res.printedLines,
        error: res.error?.toString(),
      );
    } finally {
      await session.dispose();
    }
  }
}

String _htmlEsc(String raw) => raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
