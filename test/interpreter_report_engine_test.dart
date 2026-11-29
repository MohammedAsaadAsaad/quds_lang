import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

const _executiveReportQuds = '''
use quds:viz as viz
use quds:math as math
use host:report as report

branch = report.param("branch", "الرياض")
sales = report.dataset("sales")

var total = 0.0
for s in sales:
    total = total + s

report.meta(
    title: "التقرير التنفيذي — فرع " + branch,
    subtitle: "مُولّد آليًا بمحرك تقارير قُدس (Pure Dart بدون Flutter)"
)
report.kpi("إجمالي المبيعات", "\$" + total.toString(), delta: "+18.4%", color: "#10B981")
report.kpi("الفرع", branch, delta: "نشط", color: "#38BDF8")
report.note("حقق الفرع نموًا مستدامًا خلال الأرباع الأربعة مع استقرار الهامش.")

c = viz.chart(title: "مبيعات الأرباع", theme: "paper", interactive: false, animate: false)
c.axes(xLabel: "الربع", yLabel: "المبيعات")
c.bar(["Q1", "Q2", "Q3", "Q4"], sales, name: "الإيراد", color: "#2563EB", showValues: true)
c.render()

surfFn(x: double, y: double) -> double:
    return math.sin(x) * math.cos(y)

c3 = viz.chart3d(title: "سطح توزيع الطلب 3D", theme: "paper", colorMap: "viridis", interactive: false)
c3.surface(surfFn, xMin: -2.0, xMax: 2.0, yMin: -2.0, yMax: 2.0, steps: 6)
c3.render()

viz.table(
    ["الربع", "الإيراد"],
    [
        ["Q1", sales[0]],
        ["Q2", sales[1]],
        ["Q3", sales[2]],
        ["Q4", sales[3]]
    ],
    title: "ملخص الأرباع"
)
''';

void main() {
  group('Pillar 5 — Headless Pure-Dart Server Report & BI Engine', () {
    test(
        'renders KPIs, 2D+3D inline SVG charts, tables, print-ready RTL HTML, Markdown, and JSON headlessly',
        () async {
      final engine = QudsReportEngine();
      final report = await engine.renderSource(
        _executiveReportQuds,
        params: {'branch': 'القدس'},
        datasets: {
          'sales': [42.0, 58.0, 74.0, 96.0],
        },
      );

      expect(report.succeeded, isTrue, reason: '${report.error}');
      expect(report.title, contains('القدس'));
      expect(report.kpis, hasLength(2));
      expect(report.kpis.first.value, contains('270'));
      expect(report.plots2d, hasLength(1));
      expect(report.charts3d, hasLength(1));
      expect(report.tables, hasLength(1));
      expect(report.notes, hasLength(1));

      final svgs = report.toSvgList();
      expect(svgs, hasLength(2));
      expect(svgs[0], contains('<svg'));
      expect(svgs[1], contains('<polygon'));

      final html = report.toHtmlDocument(dir: 'rtl', theme: 'paper');
      expect(html, contains('<!DOCTYPE html>'));
      expect(html, contains('dir="rtl"'));
      expect(html, contains('<svg'));
      expect(html, contains('<table>'));
      expect(html, contains('@media print'));
      expect(html, contains('التقرير التنفيذي'));

      final md = report.toMarkdown();
      expect(md, contains('# التقرير التنفيذي'));
      expect(md, contains('| Metric | Value | Delta |'));
      expect(md, contains('## ملخص الأرباع'));

      final json = report.toJson();
      expect(json['succeeded'], isTrue);
      expect((json['plots2d'] as List).length, 1);
      expect((json['charts3d'] as List).length, 1);
    });

    test('renders parameterized batch reports across multiple branches cleanly',
        () async {
      final engine = QudsReportEngine();
      final batch = await engine.renderBatch(
        _executiveReportQuds,
        [
          {'branch': 'الرياض'},
          {'branch': 'عمّان'},
          {'branch': 'القاهرة'},
        ],
        sharedDatasets: {
          'sales': [30.0, 45.0, 60.0, 85.0],
        },
      );

      expect(batch, hasLength(3));
      expect(batch.every((r) => r.succeeded), isTrue);
      expect(batch[0].title, contains('الرياض'));
      expect(batch[1].title, contains('عمّان'));
      expect(batch[2].title, contains('القاهرة'));
    });
  });
}
