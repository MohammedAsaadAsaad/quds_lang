/// Flagship multi-folder 2D & 3D Data Visualization & Charting Studio Projects
/// showcasing fully customizable static/interactive and one-shot/animated charts.
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

QudsWorkspace buildCharts2DStudioProject() {
  return QudsWorkspace(
    name: 'quds_charts_2d_studio',
    entryPoint: 'main.quds',
    files: {
      'assets/quarterly_metrics.json': '''
{
  "months": ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو"],
  "revenue": [52, 68, 79, 88, 102, 118],
  "expenses": [36, 42, 47, 52, 57, 63],
  "forecast": [50, 64, 78, 91, 104, 120],
  "sectors": ["الذكاء الاصطناعي", "السحابة", "الرقائق", "الطاقة", "الأمن"],
  "weights": [34, 25, 18, 13, 10]
}
''',
      'charts/financial_combo.quds': r'''
use quds:viz as viz

renderCombo(data: Map, themeName: String, gridKind: String, isInteractive: bool, isAnimated: bool) -> bool:
    months = data["months"]
    rev = data["revenue"]
    exp = data["expenses"]
    fc = data["forecast"]

    c = viz.chart(
        title: "الإيرادات والتكاليف والاتجاه المتوقع 2D",
        subtitle: "مخطط هجين: أعمدة متدرجة + خط ناعم + هدف ربعي + تعليق ذروة",
        theme: themeName,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 1300
    )
    c.axes(xLabel: "الشهر", yLabel: "القيمة (ألف $)", gridStyle: gridKind)
    c.bar(months, rev, name: "الإيرادات", color: "#38BDF8", secondaryColor: "#4F46E5", showValues: true, radius: 8.0)
    c.bar(months, exp, name: "التكاليف", color: "#10B981", secondaryColor: "#065F46", radius: 8.0)
    c.line([0, 1, 2, 3, 4, 5], fc, name: "المسار المتوقع", color: "#F59E0B", width: 3.0, smooth: true, marker: "diamond", markerSize: 5.0)
    c.hline(85.0, text: "الهدف المستقر", color: "#F43F5E", dashed: true)
    c.callout(5.0, 118.0, "أعلى نمو", color: "#38BDF8")
    c.render()
    return true

renderDonut(data: Map, themeName: String, isInteractive: bool, isAnimated: bool) -> bool:
    c = viz.chart(
        title: "توزيع الاستثمارات حسب القطاع",
        subtitle: "مخطط دونات مخصص بحركة مسح سلسة ونسب مئوية",
        theme: themeName,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 1350
    )
    c.pie(
        data["sectors"],
        data["weights"],
        colors: ["#38BDF8", "#8B5CF6", "#10B981", "#F59E0B", "#F43F5E"],
        donutRatio: 0.56,
        centerText: "$507K",
        showValues: true
    )
    c.render()
    return true
''',
      'charts/scientific_views.quds': r'''
use quds:math as math
use quds:viz as viz

renderRadar(themeName: String, isInteractive: bool, isAnimated: bool) -> bool:
    axes = ["السرعة", "الاستدلال", "الدقة", "الأمان", "الذاكرة", "الكفاءة"]
    c = viz.chart(
        title: "مقارنة معمارية نماذج الذكاء الاصطناعي",
        subtitle: "مخطط راداري متعدد السلاسل (0 - 100)",
        theme: themeName,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 1200
    )
    c.axes(yMax: 100.0)
    c.radar(axes, [95.0, 92.0, 96.0, 94.0, 88.0, 91.0], name: "Quds-Pro", color: "#38BDF8", opacity: 0.30)
    c.radar(axes, [80.0, 89.0, 87.0, 84.0, 91.0, 82.0], name: "Baseline-X", color: "#A855F7", opacity: 0.24)
    c.radar(axes, [97.0, 74.0, 79.0, 85.0, 72.0, 96.0], name: "Nano-Edge", color: "#10B981", opacity: 0.22)
    c.render()
    return true

renderStaticPaper() -> bool:
    xs = []
    ys = []
    env = []
    for i in 0..140:
        t = i * 0.065
        e = math.exp(-0.32 * t)
        xs.add(t)
        ys.add(e * math.cos(5.2 * t))
        env.add(e)

    c = viz.chart(
        title: "تقرير علمي صامت جاهز للطباعة (Static Paper)",
        subtitle: "رسم غير متحرك وغير تفاعلي (interactive: false, animate: false)",
        theme: "paper",
        interactive: false,
        animate: false
    )
    c.axes(xLabel: "الزمن t (ثانية)", yLabel: "السعة المقاسة", gridStyle: "dotted", yMin: -1.1, yMax: 1.1)
    c.area(xs, ys, name: "الاستجابة", color: "#1D4ED8", secondaryColor: "#BFDBFE", width: 2.5, opacity: 0.24)
    c.line(xs, env, name: "غلاف التخميد", color: "#DC2626", width: 1.8, dash: "dashed")
    c.hline(0.0, text: "خط الصفر", color: "#57534E", dashed: false)
    c.render()
    return true
''',
      'main.quds': r'''
use quds:assets as assets
use quds:viz as viz
use charts.financial_combo as fin
use charts.scientific_views as sci

view = viz.select("view", ["لوحة متكاملة", "أعمدة + خط", "دونات", "رادار AI", "تقرير علمي صامت"], value: "لوحة متكاملة", label: "النوع")
theme = viz.select("theme", ["midnight", "ocean", "paper", "neon", "scientific", "light"], value: "midnight", label: "الثيم")
gridStyle = viz.select("grid", ["dashed", "solid", "dotted", "none"], value: "dashed", label: "الشبكة")
interactive = viz.toggle("interactive", value: true, label: "تفاعلي (لمس وتكبير)")
animated = viz.toggle("animated", value: true, label: "رسم بحركة")

data = assets.readJson("assets/quarterly_metrics.json")

if view == "أعمدة + خط":
    fin.renderCombo(data, theme, gridStyle, interactive, animated)
else if view == "دونات":
    fin.renderDonut(data, theme, interactive, animated)
else if view == "رادار AI":
    sci.renderRadar(theme, interactive, animated)
else if view == "تقرير علمي صامت":
    sci.renderStaticPaper()
else:
    fin.renderCombo(data, theme, gridStyle, interactive, animated)
    fin.renderDonut(data, theme, interactive, animated)
    sci.renderRadar(theme, interactive, animated)
''',
    },
  );
}

QudsWorkspace buildCharts3DStudioProject() {
  return QudsWorkspace(
    name: 'quds_charts_3d_studio',
    entryPoint: 'main.quds',
    files: {
      'assets/revenue_3d.json': '''
{
  "grid": [
    [24, 42, 58, 76, 69],
    [32, 55, 79, 95, 86],
    [20, 46, 65, 84, 78],
    [45, 68, 92, 118, 110]
  ]
}
''',
      'scenes3d/surfaces.quds': r'''
use quds:math as math
use quds:viz as viz

_quantumFn(x: double, y: double) -> double:
    r = math.sqrt(x * x + y * y) + 0.0001
    return math.sin(r * 2.8) / (1.0 + 0.24 * r)

_saddleFn(x: double, y: double) -> double:
    return (x * x - y * y) * 0.25

renderQuantumWave(cmap: String, shading: String, themeName: String, proj: String, light: double, isInteractive: bool, isAnimated: bool) -> bool:
    c3 = viz.chart3d(
        title: "السطح الموجي الكمومي ثلاثي الأبعاد",
        subtitle: "إضاءة واقعية للأسطح + مقياس ألوان + تحكم كامل بالكاميرا",
        theme: themeName,
        colorMap: cmap,
        shading: shading,
        projection: proj,
        lighting: light,
        wireframe: true,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 1500,
        animateStyle: "build"
    )
    c3.axes(xLabel: "X", yLabel: "Y", zLabel: "Wave Z")
    c3.camera(yaw: 0.68, pitch: 0.52, zoom: 1.05)
    c3.surface(_quantumFn, xMin: -4.2, xMax: 4.2, yMin: -4.2, yMax: 4.2, steps: 22)
    c3.render()
    return true

renderStaticSaddle() -> bool:
    c3 = viz.chart3d(
        title: "سطح السرج الزائدي (نسخة 3D صماء للطباعة)",
        subtitle: "z = (x² - y²)/4   |   interactive: false, animate: false",
        theme: "paper",
        colorMap: "coolwarm",
        shading: "contour",
        projection: "orthographic",
        wireframe: true,
        interactive: false,
        animate: false
    )
    c3.axes(xLabel: "X", yLabel: "Y", zLabel: "Z")
    c3.camera(yaw: 0.74, pitch: 0.58, zoom: 1.04)
    c3.surface(_saddleFn, xMin: -3.0, xMax: 3.0, yMin: -3.0, yMax: 3.0, steps: 20)
    c3.render()
    return true
''',
      'scenes3d/models.quds': r'''
use quds:math as math
use quds:viz as viz

renderLorenz(themeName: String, proj: String, isInteractive: bool, isAnimated: bool) -> bool:
    var x = 0.1
    var y = 0.0
    var z = 0.0
    dt = 0.012
    xs = []
    ys = []
    zs = []
    for i in 0..420:
        dx = 10.0 * (y - x)
        dy = x * (28.0 - z) - y
        dz = x * y - 2.6667 * z
        x = x + dx * dt
        y = y + dy * dt
        z = z + dz * dt
        xs.add(x)
        ys.add(y)
        zs.add(z)

    c3 = viz.chart3d(
        title: "جاذب لورينز الفوضوي ثلاثي الأبعاد",
        subtitle: "مسار متوهج بتدرج سماوي-قرمزي وحركة رسم مسارية",
        theme: themeName,
        projection: proj,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 2200,
        animateStyle: "sweep"
    )
    c3.axes(xLabel: "X", yLabel: "Y", zLabel: "Z", showColorBar: false)
    c3.camera(yaw: 0.72, pitch: 0.44, zoom: 1.08)
    c3.curve(xs, ys, zs, name: "Lorenz", color: "#38BDF8", gradientColor: "#F43F5E", width: 2.5, glow: true)
    c3.render()
    return true

renderDnaScatter(cmap: String, themeName: String, proj: String, isInteractive: bool, isAnimated: bool) -> bool:
    xs1 = []
    ys1 = []
    zs1 = []
    xs2 = []
    ys2 = []
    zs2 = []
    sxs = []
    sys = []
    szs = []
    for i in 0..90:
        a = i * 0.18
        z = i * 0.08
        xs1.add(math.cos(a))
        ys1.add(math.sin(a))
        zs1.add(z)
        xs2.add(math.cos(a + 3.14159))
        ys2.add(math.sin(a + 3.14159))
        zs2.add(z)
        if i % 6 == 0:
            sxs.add(math.cos(a) * 0.55)
            sys.add(math.sin(a) * 0.55)
            szs.add(z)

    c3 = viz.chart3d(
        title: "حلزون DNA المزدوج + سحابة نقاط 3D",
        subtitle: "دمج منحنيات 3D متوهجة مع نقاط مضاءة وخطوط إسقاط",
        theme: themeName,
        colorMap: cmap,
        projection: proj,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 1800
    )
    c3.axes(xLabel: "X", yLabel: "Y", zLabel: "Height")
    c3.camera(yaw: 0.62, pitch: 0.36, zoom: 1.08)
    c3.curve(xs1, ys1, zs1, name: "Strand A", color: "#38BDF8", gradientColor: "#8B5CF6", width: 2.8, glow: true)
    c3.curve(xs2, ys2, zs2, name: "Strand B", color: "#10B981", gradientColor: "#F59E0B", width: 2.8, glow: true)
    c3.scatter(sxs, sys, szs, name: "Base Pairs", size: 5.8, dropLines: true, colorByZ: true)
    c3.render()
    return true

renderBars3D(grid: List, cmap: String, themeName: String, proj: String, isInteractive: bool, isAnimated: bool) -> bool:
    c3 = viz.chart3d(
        title: "أعمدة المبيعات ثلاثية الأبعاد (3D Prisms)",
        subtitle: "مصفوفة بيانات من assets/revenue_3d.json مع إضاءة الأسطح",
        theme: themeName,
        colorMap: cmap,
        projection: proj,
        interactive: isInteractive,
        animate: isAnimated,
        animateMs: 1400
    )
    c3.axes(xLabel: "الربع", yLabel: "الإقليم", zLabel: "الإيراد")
    c3.camera(yaw: 0.78, pitch: 0.56, zoom: 1.05)
    c3.bars(grid)
    c3.render()
    return true
''',
      'main.quds': r'''
use quds:assets as assets
use quds:viz as viz
use scenes3d.surfaces as surf
use scenes3d.models as mdl

model = viz.select("model", ["سطح موجي كمومي", "جاذب لورينز 3D", "أعمدة إيرادات 3D", "حلزون DNA + نقاط", "سرج صامت للطباعة"], value: "سطح موجي كمومي", label: "النموذج 3D")
cmap = viz.select("cmap", ["plasma", "turbo", "viridis", "inferno", "ocean", "neon", "coolwarm"], value: "plasma", label: "الألوان")
shading = viz.select("shading", ["lit", "contour", "flat", "wireframe"], value: "lit", label: "التظليل")
proj = viz.select("proj", ["perspective", "orthographic"], value: "perspective", label: "الإسقاط")
theme = viz.select("theme", ["midnight", "neon", "ocean", "paper", "light"], value: "midnight", label: "الثيم")
interactive = viz.toggle("interactive", value: true, label: "قابل للتدوير 3D")
animated = viz.toggle("animated", value: true, label: "رسم بحركة")
light = viz.slider("light", min: 0.0, max: 1.0, value: 0.85, label: "شدة الإضاءة")

if model == "جاذب لورينز 3D":
    mdl.renderLorenz(theme, proj, interactive, animated)
else if model == "أعمدة إيرادات 3D":
    data = assets.readJson("assets/revenue_3d.json")
    mdl.renderBars3D(data["grid"], cmap, theme, proj, interactive, animated)
else if model == "حلزون DNA + نقاط":
    mdl.renderDnaScatter(cmap, theme, proj, interactive, animated)
else if model == "سرج صامت للطباعة":
    surf.renderStaticSaddle()
else:
    surf.renderQuantumWave(cmap, shading, theme, proj, light, interactive, animated)
''',
    },
  );
}

final List<StudioProjectTemplate> chartsStudioProjectTemplates = [
  StudioProjectTemplate(
    id: 'quds_charts_2d_studio',
    nameAr: '📊 استوديو الرسوم البيانية 2D',
    nameEn: '📊 2D Pro Charts Studio',
    subtitleAr:
        'أعمدة + خطوط + دونات + رادار + تقرير صامت — تخصيص كامل وحركة رسم',
    subtitleEn:
        'Combo bars, smooth lines, donut, radar & static paper — full styling & animation',
    icon: Icons.bar_chart_rounded,
    accentColor: const Color(0xFF38BDF8),
    builder: buildCharts2DStudioProject,
  ),
  StudioProjectTemplate(
    id: 'quds_charts_3d_studio',
    nameAr: '🧊 مختبر الرسوم ثلاثية الأبعاد 3D',
    nameEn: '🧊 3D Pro Charts Lab',
    subtitleAr: 'أسطح مضاءة + لورينز + أعمدة 3D + حلزون DNA — تفاعلي أو صامت',
    subtitleEn:
        'Lit 3D surfaces, Lorenz curve, 3D bar prisms, DNA scatter & static 3D print',
    icon: Icons.view_in_ar_rounded,
    accentColor: const Color(0xFFA855F7),
    builder: buildCharts3DStudioProject,
  ),
];
