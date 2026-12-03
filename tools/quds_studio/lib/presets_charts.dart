/// High-craft 2D & 3D customizable chart presets for Quds Studio
/// (static vs interactive, one-shot vs animated, multi-series, donut, radar, 3D surfaces, curves, bars & scatter).
library;

import 'presets.dart';

const List<StudioPreset> studioChartPresets = <StudioPreset>[
  StudioPreset(
    id: 'chart2d_executive_combo',
    titleAr: '📊 لوحة مبيعات 2D (أعمدة + خط متدرج + أهداف)',
    titleEn: '📊 Executive 2D Combo (Bars + Smooth Trend + Target)',
    subtitleAr:
        'رسم ثنائي الأبعاد عالي الجودة قابل للتخصيص بالكامل مع تنسيق الثيم، حركة الرسم، والتفاعل باللمس/التكبير.',
    fileName: 'chart2d_executive_combo.quds',
    category: StudioCategory.finance,
    code: r'''
use quds:viz as viz

theme = viz.select("theme", ["midnight", "ocean", "paper", "neon", "light"], value: "midnight", label: "الثيم")
interactive = viz.toggle("interactive", value: true, label: "تفاعلي (تكبير ولمس)")
animated = viz.toggle("animated", value: true, label: "رسم بحركة (بدل مرة واحدة)")
target = viz.slider("target", min: 55.0, max: 95.0, value: 75.0, label: "الهدف الربعي")

months = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو"]
rev = [48.0, 62.0, 74.0, 81.0, 92.0, 108.0]
cost = [34.0, 41.0, 46.0, 50.0, 54.0, 61.0]
trend = [45.0, 58.0, 71.0, 83.0, 95.0, 110.0]

c = viz.chart(
    title: "الأداء المالي النصف سنوي",
    subtitle: "الإيرادات مقابل التكلفة والاتجاه المتوقع (ألف دولار)",
    theme: theme,
    interactive: interactive,
    animate: animated,
    animateMs: 1300
)
c.axes(xLabel: "الشهر", yLabel: "القيمة (ألف $)", gridStyle: "dashed")
c.bar(months, rev, name: "الإيرادات", color: "#38BDF8", secondaryColor: "#6366F1", showValues: true, radius: 8.0)
c.bar(months, cost, name: "التكاليف", color: "#10B981", secondaryColor: "#065F46", radius: 8.0)
c.line([0, 1, 2, 3, 4, 5], trend, name: "الاتجاه", color: "#F59E0B", width: 3.0, smooth: true, marker: "diamond", markerSize: 5.0)
c.hline(target, text: "الهدف الربعي", color: "#F43F5E", dashed: true)
c.callout(5.0, 108.0, "ذروة قياسية", color: "#38BDF8")
c.render()
''',
  ),
  StudioPreset(
    id: 'chart2d_static_scientific_paper',
    titleAr: '📄 رسم علمي صامت للطباعة (Static Paper 2D)',
    titleEn: '📄 Static Publication Paper Chart (Non-Interactive 2D)',
    subtitleAr:
        'مثال لرسم بياني ثنائي الأبعاد صامت (غير قابل للتحريك) يُرسم مرة واحدة بجودة ورقية علمية مع غلاف تخميد وتعليقات.',
    fileName: 'chart2d_static_paper.quds',
    category: StudioCategory.mathematics,
    code: r'''
use quds:math as math
use quds:viz as viz

damping = viz.slider("damping", min: 0.12, max: 0.65, value: 0.28, label: "معامل التخميد ζ")
omega = viz.slider("omega", min: 2.0, max: 8.0, value: 5.0, label: "التردد الزاوي ω")

xs = []
ys = []
envPos = []
envNeg = []

for i in 0..160:
    t = i * 0.06
    env = math.exp(-damping * t)
    xs.add(t)
    ys.add(env * math.cos(omega * t))
    envPos.add(env)
    envNeg.add(-env)

c = viz.chart(
    title: "استجابة المهتز التوافقي المخمّد — نسخة طباعة صماء",
    subtitle: "x(t) = e^(-ζt) · cos(ωt)   |   interactive: false, animate: false",
    theme: "paper",
    interactive: false,
    animate: false
)
c.axes(xLabel: "الزمن t (ثانية)", yLabel: "الإزاحة x(t)", gridStyle: "dotted", yMin: -1.15, yMax: 1.15)
c.area(xs, ys, name: "الإزاحة x(t)", color: "#1D4ED8", secondaryColor: "#93C5FD", width: 2.6, opacity: 0.22)
c.line(xs, envPos, name: "الغلاف العلوي +e^(-ζt)", color: "#DC2626", width: 1.8, dash: "dashed")
c.line(xs, envNeg, name: "الغلاف السفلي -e^(-ζt)", color: "#DC2626", width: 1.8, dash: "dashed")
c.hline(0.0, text: "موضع الاتزان", color: "#57534E", dashed: false)
c.callout(0.0, 1.0, "السعة الابتدائية A₀", color: "#1D4ED8")
c.render()
''',
  ),
  StudioPreset(
    id: 'chart2d_donut_portfolio',
    titleAr: '🍩 توزيع الأصول والمحفظة (دونات متحركة 2D)',
    titleEn: '🍩 Animated Donut Portfolio Breakdown (2D)',
    subtitleAr:
        'مخطط دائري مجوّف (Donut) بحركة مسح سلسة ونسب مئوية وألوان مخصصة مع خيار الرسم مرة واحدة أو بحركة.',
    fileName: 'chart2d_donut_portfolio.quds',
    category: StudioCategory.finance,
    code: r'''
use quds:viz as viz

theme = viz.select("theme", ["midnight", "light", "paper", "ocean", "neon"], value: "midnight", label: "الثيم")
animated = viz.toggle("animated", value: true, label: "حركة مسح دائرية")
donutRatio = viz.slider("donut", min: 0.0, max: 0.72, value: 0.58, label: "نسبة التجويف (0=دائري)")

c = viz.chart(
    title: "توزيع محفظة الاستثمار التقني",
    subtitle: "تقسيم القطاعات حسب القيمة السوقية",
    theme: theme,
    interactive: true,
    animate: animated,
    animateMs: 1400
)
c.pie(
    ["الذكاء الاصطناعي", "الحوسبة السحابية", "أشباه الموصلات", "الطاقة النظيفة", "السيولة"],
    [36.0, 24.0, 19.0, 13.0, 8.0],
    colors: ["#38BDF8", "#8B5CF6", "#10B981", "#F59E0B", "#F43F5E"],
    donutRatio: donutRatio,
    centerText: "$128K",
    showValues: true
)
c.render()
''',
  ),
  StudioPreset(
    id: 'chart2d_radar_ai_models',
    titleAr: '🕸️ مقارنة نماذج الذكاء الاصطناعي (رادار 2D)',
    titleEn: '🕸️ AI Model Benchmark Radar Chart (2D)',
    subtitleAr:
        'مخطط راداري متعدد السلاسل لمقارنة 3 نماذج عبر 6 معايير بدقة عالية وحركة توسع شعاعية.',
    fileName: 'chart2d_radar_ai.quds',
    category: StudioCategory.algorithms,
    code: r'''
use quds:viz as viz

theme = viz.select("theme", ["neon", "midnight", "paper", "light"], value: "neon", label: "الثيم")
animated = viz.toggle("animated", value: true, label: "رسم بحركة توسّع")

axes = ["السرعة", "الاستدلال", "الدقة", "الأمان", "الذاكرة", "التعميم"]

c = viz.chart(
    title: "مقارنة شاملة لأداء نماذج الذكاء الاصطناعي",
    subtitle: "تقييم من 100 عبر 6 محاور قياسية",
    theme: theme,
    interactive: true,
    animate: animated,
    animateMs: 1200
)
c.axes(yMax: 100.0)
c.radar(axes, [94.0, 91.0, 95.0, 92.0, 86.0, 93.0], name: "Quds-Alpha", color: "#38BDF8", opacity: 0.30)
c.radar(axes, [78.0, 88.0, 86.0, 84.0, 92.0, 82.0], name: "Model-B", color: "#A855F7", opacity: 0.24)
c.radar(axes, [96.0, 72.0, 76.0, 80.0, 68.0, 74.0], name: "Edge-Lite", color: "#10B981", opacity: 0.22)
c.render()
''',
  ),
  StudioPreset(
    id: 'chart2d_live_animated_wave',
    titleAr: '🌊 طيف وموجات متحركة حية 2D (Live Area)',
    titleEn: '🌊 Live Animated 2D Harmonics & Area Spectrum',
    subtitleAr:
        'رسم بياني ثنائي الأبعاد متحرك حيّ بالإطارات مع تعبئة لونية متدرجة وموجتين متداخلتين.',
    fileName: 'chart2d_live_wave.quds',
    category: StudioCategory.waves,
    isAnimated: true,
    code: r'''
use quds:math as math
use quds:viz as viz

viz.animate(fps: 24, duration: 10.0)
t = viz.time()
freq = viz.slider("freq", min: 1.0, max: 4.0, value: 2.0, label: "التردد الأساسي")
mod = viz.slider("mod", min: 0.2, max: 1.5, value: 0.75, label: "عمق التعديل")

xs = []
y1 = []
y2 = []
ySum = []

for i in 0..90:
    x = i * 0.14
    w1 = math.sin(freq * x - t * 2.4)
    w2 = mod * math.sin((freq * 1.8) * x + t * 1.7)
    xs.add(x)
    y1.add(w1)
    y2.add(w2)
    ySum.add(w1 + w2)

c = viz.chart(
    title: "تداخل الموجات الحيّ (Live 2D Animated)",
    subtitle: "موجة حاملة + موجة معدّلة + المحصلة المتدرجة",
    theme: "ocean",
    interactive: true,
    animate: false
)
c.axes(xLabel: "المسافة x", yLabel: "السعة", yMin: -2.6, yMax: 2.6, gridStyle: "dashed")
c.area(xs, ySum, name: "المحصلة", color: "#38BDF8", secondaryColor: "#8B5CF6", width: 2.8, opacity: 0.36)
c.line(xs, y1, name: "الموجة 1", color: "#10B981", width: 1.7, dash: "dashed")
c.line(xs, y2, name: "الموجة 2", color: "#F59E0B", width: 1.7, dash: "dotted")
c.render()
''',
  ),
  StudioPreset(
    id: 'chart3d_lorenz_attractor',
    titleAr: '🦋 جاذب لورينز ثلاثي الأبعاد (3D Curve + Glow)',
    titleEn: '🦋 3D Lorenz Chaos Attractor (Glowing 3D Curve)',
    subtitleAr:
        'مسار ثلاثي الأبعاد متوهّج لفوضى لورينز مع تدرج لوني، رسم بحركة تدريجية، وتدوير/تكبير باللمس.',
    fileName: 'chart3d_lorenz.quds',
    category: StudioCategory.math3d,
    code: r'''
use quds:viz as viz

theme = viz.select("theme", ["midnight", "neon", "ocean", "paper"], value: "midnight", label: "الثيم")
interactive = viz.toggle("interactive", value: true, label: "قابل للتدوير 3D")
animated = viz.toggle("animated", value: true, label: "رسم بحركة مسارية")
rho = viz.slider("rho", min: 18.0, max: 35.0, value: 28.0, label: "معامل لورينز ρ")

var x = 0.1
var y = 0.0
var z = 0.0
dt = 0.012
sigma = 10.0
beta = 2.6667

xs = []
ys = []
zs = []
for i in 0..420:
    dx = sigma * (y - x)
    dy = x * (rho - z) - y
    dz = x * y - beta * z
    x = x + dx * dt
    y = y + dy * dt
    z = z + dz * dt
    xs.add(x)
    ys.add(y)
    zs.add(z)

c3 = viz.chart3d(
    title: "جاذب لورينز الفوضوي ثلاثي الأبعاد",
    subtitle: "اسحب لتدوير الفراغ · زر الدوران التلقائي وإعادة الحركة بالأعلى",
    theme: theme,
    interactive: interactive,
    animate: animated,
    animateMs: 2200,
    animateStyle: "sweep"
)
c3.axes(xLabel: "X", yLabel: "Y", zLabel: "Z", showColorBar: false)
c3.camera(yaw: 0.72, pitch: 0.44, zoom: 1.08)
c3.curve(xs, ys, zs, name: "Lorenz", color: "#38BDF8", gradientColor: "#F43F5E", width: 2.5, glow: true)
c3.render()
''',
  ),
  StudioPreset(
    id: 'chart3d_city_bars',
    titleAr: '🏙️ أعمدة مبيعات ثلاثية الأبعاد (3D Bar Prisms)',
    titleEn: '🏙️ 3D Revenue Bar Prisms Chart',
    subtitleAr:
        'مخطط أعمدة ثلاثي الأبعاد بإضاءة واقعية للأسطح، ترتيب عمق حقيقي، وحركة صعود تدريجية مع خيار التثبيت الصامت.',
    fileName: 'chart3d_city_bars.quds',
    category: StudioCategory.math3d,
    code: r'''
use quds:viz as viz

cmap = viz.select("cmap", ["turbo", "viridis", "plasma", "ocean", "sunset", "emerald"], value: "turbo", label: "لوحة الألوان")
interactive = viz.toggle("interactive", value: true, label: "قابل للتحريك 3D")
animated = viz.toggle("animated", value: true, label: "صعود تدريجي بحركة")

matrix = [
    [28.0, 44.0, 61.0, 79.0, 68.0],
    [35.0, 56.0, 82.0, 94.0, 88.0],
    [22.0, 48.0, 67.0, 85.0, 74.0],
    [40.0, 64.0, 91.0, 112.0, 105.0]
]

c3 = viz.chart3d(
    title: "تحليل الإيرادات الإقليمية ثلاثي الأبعاد",
    subtitle: "5 أرباع × 4 مناطق — أعمدة 3D مضاءة ومرتبة بالعمق",
    theme: "midnight",
    colorMap: cmap,
    interactive: interactive,
    animate: animated,
    animateMs: 1400
)
c3.axes(xLabel: "الربع", yLabel: "المنطقة", zLabel: "المبيعات")
c3.camera(yaw: 0.78, pitch: 0.56, zoom: 1.05)
c3.bars(matrix)
c3.render()
''',
  ),
  StudioPreset(
    id: 'chart3d_quantum_ripple_live',
    titleAr: '🌌 سطح موجي كمومي 3D (إضاءة + خرائط ألوان + حركة)',
    titleEn: '🌌 Lit 3D Quantum Ripple Surface (Customizable & Live)',
    subtitleAr:
        'سطح ثلاثي الأبعاد بإضاءة حقيقية ومقياس ألوان جانبي، قابل للتخصيص (التظليل، الخريطة اللونية، الإسقاط، ثابت أو متحرك).',
    fileName: 'chart3d_quantum_ripple.quds',
    category: StudioCategory.math3d,
    code: r'''
use quds:math as math
use quds:viz as viz

cmap = viz.select("cmap", ["plasma", "viridis", "inferno", "turbo", "ocean", "neon", "coolwarm"], value: "plasma", label: "خريطة الألوان")
shading = viz.select("shading", ["lit", "contour", "flat", "wireframe"], value: "lit", label: "نمط التظليل")
theme = viz.select("theme", ["midnight", "paper", "neon", "light"], value: "midnight", label: "الثيم")
interactive = viz.toggle("interactive", value: true, label: "قابل للتحريك 3D")
animated = viz.toggle("animated", value: true, label: "رسم بحركة صعود")
freq = viz.slider("freq", min: 1.5, max: 4.5, value: 2.8, label: "تردد الموجة")

waveSurface(x: double, y: double) -> double:
    r = math.sqrt(x * x + y * y) + 0.0001
    return math.sin(r * freq) / (1.0 + 0.25 * r)

c3 = viz.chart3d(
    title: "السطح الموجي الكمومي z = sin(k·r)/(1 + 0.25r)",
    subtitle: "إضاءة ثلاثية الأبعاد + مقياس لوني + تحكم كامل بالتنسيق",
    theme: theme,
    colorMap: cmap,
    shading: shading,
    wireframe: true,
    lighting: 0.85,
    interactive: interactive,
    animate: animated,
    animateMs: 1500,
    animateStyle: "build"
)
c3.axes(xLabel: "X", yLabel: "Y", zLabel: "Amplitude")
c3.camera(yaw: 0.68, pitch: 0.52, zoom: 1.06)
c3.surface(waveSurface, xMin: -4.2, xMax: 4.2, yMin: -4.2, yMax: 4.2, steps: 22)
c3.render()
''',
  ),
];
