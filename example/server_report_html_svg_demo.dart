/// Pure-Dart CLI Example — Pillar 5: Headless Server BI Report (HTML + Inline 2D/3D SVG + Markdown).
/// Run with: `dart run example/server_report_html_svg_demo.dart`
library;

import 'package:quds/interpreter.dart';

Future<void> main() async {
  final engine = QudsReportEngine();
  final report = await engine.renderSource(
    '''
use quds:viz as viz
use quds:math as math
use host:report as report

dept = report.param("dept", "الهندسة السحابية")
series = report.dataset("monthly")

var total = 0.0
for v in series:
    total = total + v

report.meta(title: "تقرير الأداء الشهري — " + dept, subtitle: "توليد Pure Dart مع رسوم SVG متجهة")
report.kpi("إجمالي الإيراد", "\$" + total.toString() + "K", delta: "+22.5%", color: "#10B981")
report.kpi("عدد الأشهر", series.length.toString(), delta: "مكتمل", color: "#38BDF8")
report.note("نمو متصاعد في جميع الأشهر مع كفاءة تشغيلية عالية.")

c = viz.chart(title: "الإيراد الشهري 2D", theme: "paper", interactive: false, animate: false)
c.bar(["يناير", "فبراير", "مارس", "أبريل"], series, name: "الإيراد", color: "#2563EB", showValues: true)
c.render()

surfFn(x: double, y: double) -> double:
    return math.sin(x) * math.cos(y)

c3 = viz.chart3d(title: "سطح التحليل الثلاثي 3D", theme: "paper", colorMap: "plasma", interactive: false)
c3.surface(surfFn, xMin: -2.5, xMax: 2.5, yMin: -2.5, yMax: 2.5, steps: 8)
c3.render()

viz.table(["الشهر", "الإيراد (ألف \$)"], [["يناير", series[0]], ["فبراير", series[1]], ["مارس", series[2]], ["أبريل", series[3]]], title: "بيانات الأشهر")
''',
    params: {'dept': 'الذكاء الاصطناعي'},
    datasets: {
      'monthly': [64.0, 82.0, 95.0, 118.0],
    },
  );

  final html = report.toHtmlDocument(dir: 'rtl', theme: 'paper');
  final svgs = report.toSvgList();
  print('[Report] title="${report.title}" succeeded=${report.succeeded}');
  print(
      '[Exports] SVGs=${svgs.length} | HTML=${html.length} chars | Markdown=${report.toMarkdown().length} chars');
  print('\n--- Markdown Preview ---\n${report.toMarkdown()}');
}
