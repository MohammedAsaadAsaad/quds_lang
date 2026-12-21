/// 10 Showcase Presets for the built-in `quds:pen` vector pen-drawing library
/// (fractals, Islamic geometric stars, rainbow spirals, space-filling curves,
/// mandalas, and filled polygons with live 60fps progressive drawing).
library;

import 'presets.dart';

final List<StudioPreset> studioPenPresets = [
  // 0a. Rainbow Hexagonal Spiral (quds:pen bgColor + lime + glow)
  StudioPreset(
    id: 'pen_rainbow_hex_spiral',
    titleAr: '🌈 الحلزون السداسي الملون (quds:pen)',
    titleEn: 'Rainbow Hexagonal Spiral (quds:pen)',
    subtitleAr:
        'حلزون سداسي بألوان النيون المتوهجة على خلفية سوداء مع رسم تدريجي 60fps',
    fileName: 'rainbow_spiral.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# الحلزون السداسي الملون — مكتبة quds:pen
use quds:pen as pen
use quds:viz as viz

steps = viz.slider("steps", min: 60.0, max: 220.0, value: 180.0, step: 10.0, label: "عدد الخطوات")
angle = viz.slider("angle", min: 55.0, max: 65.0, value: 59.0, step: 0.5, label: "زاوية الالتفاف °")
glowOn = viz.toggle("glow", value: true, label: "توهّج نيون")

pen.bgColor("black")
colors = ["red", "orange", "yellow", "lime", "cyan", "violet"]
pen.width(2.0)

for i in 0..<steps.toInt():
  pen.color(colors[i % 6])
  pen.forward(i * 2.0)
  pen.right(angle)

pen.render(
  title: "Rainbow Hexagonal Spiral",
  animate: true,
  duration: 5.0,
  showPen: false,
  glow: glowOn,
  hud: false,
)
''',
  ),

  // 0b. Lotus Bloom Animation (QUDS-178 multi-var for + quds:pen)
  StudioPreset(
    id: 'pen_lotus_bloom',
    titleAr: '🪷 تفتّح زهرة اللوتس المتحركة (QUDS-178)',
    titleEn: 'Lotus Bloom Animation (QUDS-178 + quds:pen)',
    subtitleAr:
        'تفتّح سلس بـ 3 طبقات بتلات باستخدام تفكيك for متعدد المتغيرات وقلب ذهبي متوهّج',
    fileName: 'lotus_bloom.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# تفتّح زهرة اللوتس المتحركة — QUDS-178 + quds:pen
use dart:math
use quds:pen as pen
use quds:viz as viz

clk = viz.animate(fps: 60, duration: 5.0, loop: true)
speed = viz.slider("speed", min: 0.5, max: 2.0, value: 1.0, step: 0.1, label: "سرعة التفتّح")
manual = viz.toggle("manual", value: false, label: "تحكّم يدوي بالتفتّح")
bloomSlider = viz.slider("bloom", min: 0.0, max: 1.0, value: 0.85, step: 0.01, label: "نسبة التفتّح")

var t = ((clk.time * speed) % 5.0) / 5.0
if manual:
  t = bloomSlider
else:
  if t > 0.78:
    t = 1.0
  else:
    t = t / 0.78

layers = [
  (8, 92.0, 26.0, "#8f3274", 0.0),
  (8, 72.0, 22.0, "#c2509d", 0.2),
  (6, 48.0, 16.0, "#f080cb", 0.45),
]

pen.bgColor("#04060e")
pen.width(0.8)

drawPetal(ang: double, L: double, W: double, col: String):
  pen.up()
  pen.goto(0.0, 0.0)
  pen.color(col)
  pen.fillColor(col)
  pen.beginFill()
  for k in 0..32:
    u = pi * k / 32.0
    r = L * sin(u)
    w = W * sin(u) * cos(u) * (1.0 - 0.3 * sin(u))
    px = r * cos(ang) - w * sin(ang)
    py = r * sin(ang) + w * cos(ang)
    pen.goto(px, py)
  pen.endFill()

g = t ** 0.9
for n, L, W, col, startAt in layers:
  var p = (t - startAt) / (1.0 - startAt)
  if p < 0.0:
    p = 0.0
  if p > 1.0:
    p = 1.0
  if p > 0.0:
    for i in 0..<n:
      ang = 2.0 * pi * i / n + startAt * 1.4
      drawPetal(ang, L * (p ** 0.7), W * p, col)

pen.up()
pen.goto(0.0, 0.0)
if g > 0.04:
  pen.dot(14.0 * g, "#ffd746", glow: true)

pen.render(
  title: "Lotus Bloom Animation",
  bounds: [-120.0, 120.0, -120.0, 120.0],
  fps: 60,
  showPen: false,
  hud: false,
)
''',
  ),

  // 0c. Double Pendulum Chaos — 150 Pendulums (NumPy-style Float64Array)
  StudioPreset(
    id: 'pen_double_pendulum_chaos',
    titleAr: '🌀 فوضى 150 بندولاً مزدوجاً (Float64Array)',
    titleEn: 'Double Pendulum Chaos — 150 Pendulums',
    subtitleAr:
        'محاكاة فيزيائية متجهية بأسلوب NumPy لـ 150 بندولاً مزدوجاً (Δθ = 0.001 rad) بمسارات متوهّجة',
    fileName: 'double_pendulum_chaos.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# فوضى 150 بندولاً مزدوجاً — حسابات Float64Array المتجهية بأسلوب NumPy
use dart:math
use quds:viz as viz

clk = viz.animate(fps: 60)
count = viz.slider("count", min: 30.0, max: 150.0, value: 150.0, step: 10.0, label: "عدد البندولات")
trailLen = viz.slider("trail", min: 10.0, max: 40.0, value: 24.0, step: 2.0, label: "طول المسار")
viz.button("reset", label: "إعادة التشغيل")

N = count.toInt()
dt = 0.008
g = 9.81

st = viz.store(
  "double_pendulum_chaos",
  n: N,
  a: 2.0 + Float64Array.arange(N) * 0.001,
  b: Float64Array.full(N, 2.0),
  u: Float64Array.zeros(N),
  v: Float64Array.zeros(N),
  t: 0.0,
  trails: [for _ in 0..<N: []],
)

if viz.pressed("reset") or st.n != N:
  st.n = N
  st.a = 2.0 + Float64Array.arange(N) * 0.001
  st.b = Float64Array.full(N, 2.0)
  st.u = Float64Array.zeros(N)
  st.v = Float64Array.zeros(N)
  st.t = 0.0
  st.trails = [for _ in 0..<N: []]

var a = st.a
var b = st.b
var u = st.u
var v = st.v
var simT = st.t
trails = st.trails

for _ in 0..<3:
  D = a - b
  s = sin(D)
  c = cos(D)
  q = 3.0 - cos(2.0 * D)
  A = (-3.0 * g * sin(a) - g * sin(a - 2.0 * b) - 2.0 * s * (v * v + u * u * c)) / q
  B = (2.0 * s * (2.0 * u * u + 2.0 * g * cos(a) + v * v * c)) / q
  u += A * dt
  v += B * dt
  a += u * dt
  b += v * dt
  simT += dt

x = sin(a) + sin(b)
y = -cos(a) - cos(b)

st.a = a
st.b = b
st.u = u
st.v = v
st.t = simT

sc = viz.scene(
  title: "DOUBLE PENDULUM CHAOS",
  bg: "#000000",
  grid: false,
  axes: false,
  bounds: [-2.3, 2.3, -2.3, 2.3],
)

maxPts = trailLen.toInt()
for i in 0..<N:
  tr = trails[i]
  tr.add([x[i], y[i]])
  if tr.length > maxPts:
    tr.removeAt(0)
  hue = 92.0 + 42.0 * (i / N)
  col = viz.hsl(hue, 0.95, 0.56)
  if tr.length >= 2:
    sc.trail("tr_{i}", tr, color: col, strokeWidth: 1.4, glow: true)
  sc.point("tip_{i}", x[i], y[i], color: col, radius: 2.2)

sc.hud("DOUBLE PENDULUM CHAOS", x: 0.5, y: 0.05, color: "#F8FAFC", size: 15.0)
sc.hud("{N} pendulums · Δθ = 0.001 rad", x: 0.5, y: 0.10, color: "#94A3B8", size: 11.5)
sc.hud("t = {simT.toStringAsFixed(2)} s", x: 0.12, y: 0.94, color: "#94A3B8", size: 12.0)
sc.render()
''',
  ),

  // 1. Islamic Geometric Star Rosette (Animated)
  StudioPreset(
    id: 'pen_islamic_star',
    titleAr: '⭐ نجمة وزخرفة هندسية (quds:pen)',
    titleEn: 'Geometric Star Rosette (quds:pen)',
    subtitleAr:
        'رسم حي متدرج لزخرفة نجمية متداخلة بأوامر القلم forward و right',
    fileName: 'pen_islamic_star.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — زخرفة نجمية هندسية مرسومة حياً بالقلم
use quds:pen as pen
use quds:viz as viz

petals = viz.slider("petals", min: 6.0, max: 24.0, value: 12.0, step: 2.0, label: "عدد المحاور").toInt()
size = viz.slider("size", min: 40.0, max: 110.0, value: 78.0, step: 5.0, label: "حجم النجمة")

pen.width(2.0)
rotStep = 360.0 / petals

for k in 0..(petals - 1):
  pen.color(pen.hsl(k * rotStep, 0.88, 0.60))
  pen.up()
  pen.home()
  pen.setHeading(k * rotStep)
  pen.down()
  for side in 1..4:
    pen.forward(size)
    pen.right(90.0)
    pen.forward(size * 0.45)
    pen.right(45.0)

pen.readout("المحاور", petals, color: "gold")
pen.render(title: "⭐ زخرفة هندسية بـ quds:pen", animate: true, duration: 5.0, showPen: true)
''',
  ),

  // 2. Recursive Fractal Tree (Animated)
  StudioPreset(
    id: 'pen_fractal_tree',
    titleAr: '🌳 شجرة فراكتل متكررة (Fractal Tree)',
    titleEn: 'Recursive Fractal Tree (quds:pen)',
    subtitleAr:
        'شجرة تنمو تلقائياً بالتكرار الذاتي (Recursion) مع تحكم بالزاوية والعمق',
    fileName: 'pen_fractal_tree.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — شجرة فراكتل متكررة (Recursive Tree)
use quds:pen as pen
use quds:viz as viz

maxDepth = viz.slider("depth", min: 3.0, max: 8.0, value: 7.0, step: 1.0, label: "عمق التفرع").toInt()
spread = viz.slider("spread", min: 14.0, max: 42.0, value: 25.0, step: 1.0, label: "زاوية التفرع (°)")

drawBranch(length: double, level: int) -> void:
  if level <= 0:
    pen.dot(3.8, "emerald")
    return
  if level <= 2:
    pen.color("#34D399")
  else if level <= 4:
    pen.color("#10B981")
  else:
    pen.color("#D97706")
  pen.width(level * 0.85)
  pen.forward(length)
  pen.left(spread)
  drawBranch(length * 0.72, level - 1)
  pen.right(spread * 2.0)
  drawBranch(length * 0.72, level - 1)
  pen.left(spread)
  pen.up()
  pen.backward(length)
  pen.down()

pen.up()
pen.goto(0.0, -110.0)
pen.setHeading(90.0)
pen.down()
drawBranch(72.0, maxDepth)

pen.readout("العمق", maxDepth, color: "emerald")
pen.render(title: "🌳 شجرة فراكتل متكررة (quds:pen)", animate: true, duration: 6.0, showPen: true)
''',
  ),

  // 3. Koch Snowflake Fractal (Animated)
  StudioPreset(
    id: 'pen_koch_snowflake',
    titleAr: '❄️ ندفة ثلج كوخ (Koch Snowflake)',
    titleEn: 'Koch Snowflake Fractal (quds:pen)',
    subtitleAr: 'أشهر فراكتل كلاسيكي مرسوم بأوامر القلم المتكررة',
    fileName: 'pen_koch_snowflake.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — ندفة ثلج كوخ (Koch Snowflake)
use quds:pen as pen
use quds:viz as viz

order = viz.slider("order", min: 1.0, max: 4.0, value: 3.0, step: 1.0, label: "رتبة الفراكتل").toInt()

var segCounter = 0

koch(length: double, depth: int) -> void:
  if depth == 0:
    segCounter = segCounter + 1
    pen.color(pen.hsl(185.0 + (segCounter * 3.0) % 70.0, 0.90, 0.65))
    pen.forward(length)
    return
  third = length / 3.0
  koch(third, depth - 1)
  pen.left(60.0)
  koch(third, depth - 1)
  pen.right(120.0)
  koch(third, depth - 1)
  pen.left(60.0)
  koch(third, depth - 1)

pen.width(2.0)
pen.up()
pen.goto(-95.0, 55.0)
pen.setHeading(0.0)
pen.down()

for edge in 1..3:
  koch(190.0, order)
  pen.right(120.0)

pen.readout("الرتبة", order, color: "sky")
pen.render(title: "❄️ ندفة ثلج كوخ — quds:pen", animate: true, duration: 5.5, showPen: true)
''',
  ),

  // 4. Rainbow Spiral Web (Animated)
  StudioPreset(
    id: 'pen_rainbow_spiral',
    titleAr: '🌀 حلزون قوس قزح المضيء',
    titleEn: 'Neon Rainbow Spiral Web (quds:pen)',
    subtitleAr:
        'شبكة حلزونية ملوّنة تتشكّل من تكرار forward + right بزاوية مائلة',
    fileName: 'pen_rainbow_spiral.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — حلزون قوس قزح الهندسي
use quds:pen as pen
use quds:viz as viz

sides = viz.slider("sides", min: 3.0, max: 8.0, value: 6.0, step: 1.0, label: "أضلاع المضلع").toInt()
twist = viz.slider("twist", min: 0.5, max: 8.0, value: 2.0, step: 0.5, label: "زاوية الالتفاف (°)")
steps = viz.slider("steps", min: 40.0, max: 160.0, value: 110.0, step: 10.0, label: "عدد الخطوات").toInt()

turnAngle = (360.0 / sides) + twist
pen.width(1.9)

for i in 1..steps:
  pen.color(pen.hsl(i * 4.5, 0.92, 0.58))
  pen.forward(i * 1.45)
  pen.right(turnAngle)

pen.readout("الزاوية", turnAngle.toStringAsFixed(1), unit: "°", color: "pink")
pen.render(title: "🌀 حلزون قوس قزح بـ quds:pen", animate: true, duration: 5.0, showPen: true)
''',
  ),

  // 5. Sierpinski Fractal Triangle (Animated)
  StudioPreset(
    id: 'pen_sierpinski',
    titleAr: '🔺 مثلث سيربينسكي الهندسي',
    titleEn: 'Sierpinski Fractal Triangle (quds:pen)',
    subtitleAr: 'تقسيم ذاتي للمثلثات الملوّنة مع beginFill و endFill',
    fileName: 'pen_sierpinski.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — مثلث سيربينسكي الفراكتلي بالتعبئة
use quds:pen as pen
use quds:viz as viz

depth = viz.slider("depth", min: 1.0, max: 4.0, value: 3.0, step: 1.0, label: "عمق التقسيم").toInt()

var triIdx = 0

drawTri(size: double) -> void:
  triIdx = triIdx + 1
  col = pen.hsl((triIdx * 19.0) % 360.0, 0.86, 0.58)
  pen.color(col, col)
  pen.beginFill()
  for k in 1..3:
    pen.forward(size)
    pen.left(120.0)
  pen.endFill()

sierpinski(size: double, level: int) -> void:
  if level == 0:
    drawTri(size)
    return
  half = size / 2.0
  sierpinski(half, level - 1)
  pen.up()
  pen.forward(half)
  pen.down()
  sierpinski(half, level - 1)
  pen.up()
  pen.backward(half)
  pen.left(60.0)
  pen.forward(half)
  pen.right(60.0)
  pen.down()
  sierpinski(half, level - 1)
  pen.up()
  pen.left(60.0)
  pen.backward(half)
  pen.right(60.0)
  pen.down()

pen.width(1.6)
pen.up()
pen.goto(-100.0, -82.0)
pen.setHeading(0.0)
pen.down()
sierpinski(200.0, depth)

pen.readout("المثلثات", triIdx, color: "amber")
pen.render(title: "🔺 مثلث سيربينسكي — quds:pen", animate: true, duration: 5.5, showPen: true)
''',
  ),

  // 6. Circular Pen Mandala (Animated)
  StudioPreset(
    id: 'pen_mandala_petals',
    titleAr: '🌸 ماندالا هندسية بالدوائر والأقواس',
    titleEn: 'Circular Pen Mandala (quds:pen)',
    subtitleAr: 'رسم بتلات متناظرة باستخدام pen.circle و pen.arc',
    fileName: 'pen_mandala.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — ماندالا هندسية باستخدام الدوائر والأقواس
use quds:pen as pen
use quds:viz as viz

count = viz.slider("count", min: 6.0, max: 24.0, value: 16.0, step: 2.0, label: "عدد البتلات").toInt()
radius = viz.slider("radius", min: 25.0, max: 65.0, value: 46.0, step: 3.0, label: "نصف قطر الدائرة")

stepDeg = 360.0 / count
pen.width(1.8)

for i in 0..(count - 1):
  pen.color(pen.hsl(i * stepDeg, 0.90, 0.62))
  pen.circle(radius, steps: 28)
  pen.right(stepDeg)

pen.readout("البتلات", count, color: "pink")
pen.render(title: "🌸 ماندالا دائرية بـ quds:pen", animate: true, duration: 5.0, showPen: true)
''',
  ),

  // 7. Hilbert Space-Filling Curve (Animated)
  StudioPreset(
    id: 'pen_hilbert_curve',
    titleAr: '🧩 منحنى هيلبرت المالئ للفراغ',
    titleEn: 'Hilbert Space-Filling Curve (quds:pen)',
    subtitleAr:
        'خوارزمية كلاسيكية في علوم الحاسوب ترسم مساراً متصلاً يملأ المربع كاملاً',
    fileName: 'pen_hilbert.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — منحنى هيلبرت المالئ للفراغ (Hilbert Curve)
use quds:pen as pen
use quds:viz as viz

order = viz.slider("order", min: 2.0, max: 5.0, value: 4.0, step: 1.0, label: "رتبة المنحنى").toInt()

var stepNum = 0

hilbert(level: int, angle: double, stepLen: double) -> void:
  if level == 0:
    return
  pen.right(angle)
  hilbert(level - 1, -angle, stepLen)
  stepNum = stepNum + 1
  pen.color(pen.hsl((stepNum * 2.2) % 360.0, 0.90, 0.60))
  pen.forward(stepLen)
  pen.left(angle)
  hilbert(level - 1, angle, stepLen)
  stepNum = stepNum + 1
  pen.color(pen.hsl((stepNum * 2.2) % 360.0, 0.90, 0.60))
  pen.forward(stepLen)
  hilbert(level - 1, angle, stepLen)
  pen.left(angle)
  stepNum = stepNum + 1
  pen.color(pen.hsl((stepNum * 2.2) % 360.0, 0.90, 0.60))
  pen.forward(stepLen)
  hilbert(level - 1, -angle, stepLen)
  pen.right(angle)

pen.width(2.1)
hilbert(order, 90.0, 14.0)

pen.readout("الرتبة", order, color: "cyan")
pen.render(title: "🧩 منحنى هيلبرت — quds:pen", animate: true, duration: 6.0, showPen: true)
''',
  ),

  // 8. Heighway Dragon Curve (Animated)
  StudioPreset(
    id: 'pen_dragon_curve',
    titleAr: '🐉 منحنى التنين الفراكتلي (Dragon Curve)',
    titleEn: 'Heighway Dragon Curve (quds:pen)',
    subtitleAr: 'فراكتل طيّ الورقة الشهير مرسوم خطوة بخطوة بـ quds:pen',
    fileName: 'pen_dragon.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — منحنى التنين (Heighway Dragon Curve)
use quds:pen as pen
use quds:viz as viz

order = viz.slider("order", min: 4.0, max: 10.0, value: 8.0, step: 1.0, label: "عمق الطيّ").toInt()

var idx = 0

dragon(level: int, length: double, sign: double) -> void:
  if level == 0:
    idx = idx + 1
    pen.color(pen.hsl(200.0 + (idx * 0.9) % 160.0, 0.92, 0.62))
    pen.forward(length)
    return
  nextLen = length / 1.41421356
  pen.left(45.0 * sign)
  dragon(level - 1, nextLen, 1.0)
  pen.right(90.0 * sign)
  dragon(level - 1, nextLen, -1.0)
  pen.left(45.0 * sign)

pen.width(2.0)
dragon(order, 180.0, 1.0)

pen.readout("الطيّات", order, color: "purple")
pen.render(title: "🐉 منحنى التنين — quds:pen", animate: true, duration: 5.5, showPen: true)
''',
  ),

  // 9. Golden Angle Sunflower Spiral (Animated)
  StudioPreset(
    id: 'pen_sunflower_spiral',
    titleAr: '🌻 دوّار الشمس بالزاوية الذهبية',
    titleEn: 'Golden-Angle Pen Sunflower (quds:pen)',
    subtitleAr: 'نقاط وخطوط متناغمة بزاوية فيبوناتشي الذهبية 137.5°',
    fileName: 'pen_sunflower.quds',
    category: StudioCategory.pen,
    isAnimated: true,
    code: r'''# مكتبة quds:pen — حلزون دوّار الشمس بالزاوية الذهبية 137.508°
use quds:pen as pen
use quds:viz as viz
use dart:math as m

seeds = viz.slider("seeds", min: 30.0, max: 140.0, value: 90.0, step: 10.0, label: "عدد البذور").toInt()
angle = viz.slider("angle", min: 135.0, max: 140.0, value: 137.5, step: 0.1, label: "الزاوية الذهبية (°)")

pen.width(1.3)
for i in 1..seeds:
  r = 9.0 * m.sqrt(i.toDouble())
  col = pen.hsl(32.0 + (i * 1.4) % 90.0, 0.92, 0.58)
  pen.color(col)
  pen.up()
  pen.home()
  pen.setHeading(i * angle)
  pen.forward(r * 0.72)
  pen.down()
  pen.forward(r * 0.28)
  pen.dot(4.5, col)

pen.readout("الزاوية", angle.toStringAsFixed(1), unit: "°", color: "gold")
pen.render(title: "🌻 دوّار الشمس الذهبي — quds:pen", animate: true, duration: 5.0, showPen: true)
''',
  ),

  // 10. Filled Polygons, Stars & Stamps Beginner Showcase
  StudioPreset(
    id: 'pen_polygon_garden',
    titleAr: '🔷 حديقة المضلعات والنجوم المعبّأة',
    titleEn: 'Filled Polygons & Stars Showcase (quds:pen)',
    subtitleAr: 'دليل سريع لأوامر polygon و star و beginFill و stamp و text',
    fileName: 'pen_garden.quds',
    category: StudioCategory.pen,
    isAnimated: false,
    code: r'''# مكتبة quds:pen — استعراض شامل للمضلعات والنجوم والتعبئة والنصوص
use quds:pen as pen
use quds:viz as viz

starPts = viz.slider("starPts", min: 5.0, max: 11.0, value: 7.0, step: 2.0, label: "رؤوس النجمة").toInt()

# 1. سداسي منتظم معبّأ
pen.up()
pen.goto(-110.0, -30.0)
pen.setHeading(0.0)
pen.down()
pen.color("sky", "sky")
pen.width(2.4)
pen.beginFill()
pen.polygon(6, 42.0)
pen.endFill()
pen.up()
pen.goto(-88.0, 62.0)
pen.text("سداسي", "sky")

# 2. نجمة هندسية
pen.goto(10.0, 18.0)
pen.setHeading(0.0)
pen.down()
pen.color("gold")
pen.width(2.4)
pen.star(starPts, 88.0)
pen.up()
pen.goto(42.0, 62.0)
pen.text("نجمة {starPts}", "gold")

# 3. دائرة مضيئة مع أختام القلم
pen.goto(10.0, -95.0)
pen.setHeading(0.0)
pen.down()
pen.color("emerald")
pen.circle(34.0, steps: 36)
pen.stamp("emerald")
pen.up()
pen.goto(-15.0, -112.0)
pen.text("quds:pen", "emerald")

pen.readout("رؤوس النجمة", starPts, color: "gold")
pen.render(title: "🔷 حديقة الأشكال بـ quds:pen", showGrid: true, showPen: true)
''',
  ),
];
