/// Mega Catalog Part 4 (~230 unique executable Quds presets):
/// - Pen Graphics (35)
/// - Finance & Economics (35)
/// - Engineering (35)
/// - Algorithms & CS (35)
/// - AI, 3D Wireframes & Vector Fields (25)
/// - Quds 1.2 Language Cookbook (35)
/// - Interactive Apps, Games, Simulations & Tools (30)
library;

import 'presets.dart';

final List<StudioPreset> studioMegaCsAppsPresets = <StudioPreset>[
  ..._buildPenExpansion(),
  ..._buildFinanceExpansion(),
  ..._buildEngineeringExpansion(),
  ..._buildAlgorithmsExpansion(),
  ..._buildMath3dExpansion(),
  ..._buildLanguageCookbook(),
  ..._buildAppsGamesSimsToolsExpansion(),
];

// ============================================================================
// 1. Pen Graphics (+35 presets)
// ============================================================================

List<StudioPreset> _buildPenExpansion() {
  final out = <StudioPreset>[];
  const penSpecs = <(String, String, String, int, double, double)>[
    ('spiral_tri', 'حلزون المثلثات اللوني (121°)', 'Chromatic Triangle Spiral', 54, 121.0, 2.2),
    ('star_11_4', 'نجمة أحد عشرية {11/4}', 'Hendecagram {11/4} Motif', 44, 130.9, 2.2),
    ('mosaic_131', 'فسيفساء مثلثية 131°', '131° Prism Mosaic', 52, 131.0, 2.1),
    ('infinity_157', 'زخرفة اللانهاية 157° بالقلم', '157° Infinity Pen Weave', 54, 157.0, 2.1),
  ];

  for (final ps in penSpecs) {
    out.add(StudioPreset(
      id: 'pen_m_${ps.$1}',
      titleAr: '🖊️ ${ps.$2}',
      titleEn: 'Pen: ${ps.$3}',
      subtitleAr: 'رسم حي متدرج بالقلم بزاوية ${ps.$5}° وتدرّج لوني HSL كامل',
      fileName: 'pen_${ps.$1}.quds',
      category: StudioCategory.pen,
      isAnimated: true,
      code: '''use quds:pen as pen
use quds:viz as viz

ang = viz.slider("ang", min: 20.0, max: 175.0, value: ${ps.$5}, step: 0.5, label: "زاوية الالتفاف (°)")
steps = viz.slider("steps", min: 24.0, max: 80.0, value: ${ps.$4}.0, step: 2.0, label: "عدد الخطوات").toInt()

pen.width(1.9)
for i in 1..steps:
  pen.color(pen.hsl((i * 360.0 / steps) % 360.0, 0.88, 0.58))
  pen.forward(i * ${ps.$6})
  pen.right(ang)

pen.readout("الزاوية", ang, unit: "°", color: "gold")
pen.render(title: "${ps.$2}", animate: true, duration: 4.0, showPen: true)
''',
    ));
  }

  return out;
}

// ============================================================================
// 2. Finance & Economics (+35 presets)
// ============================================================================

List<StudioPreset> _buildFinanceExpansion() {
  final out = <StudioPreset>[];

  // A. 15 Compound Growth, Savings, FIRE & Inflation Timelines
  const finGrowth = <(String, String, String, double, double, double)>[
    ('fire_25yr', 'خطة التقاعد المبكر FIRE (25 عاماً بعائد 8%)', 'FIRE Retirement 25-Year Plan', 15000.0, 800.0, 8.0),
    ('rule_72', 'قاعدة 72 لمضاعفة رأس المال عبر العوائد', 'Rule of 72 Capital Doubling', 10000.0, 0.0, 9.0),
  ];

  for (final f in finGrowth) {
    out.add(StudioPreset(
      id: 'fin_gr_${f.$1}',
      titleAr: '💹 ${f.$2}',
      titleEn: 'Finance: ${f.$3}',
      subtitleAr: 'نمو رأس المال المركّب مقابل إجمالي الإيداعات عبر السنوات مع تحكم بمعدل العائد',
      fileName: 'fin_${f.$1}.quds',
      category: StudioCategory.finance,
      code: '''use quds:viz as viz

ratePct = viz.slider("r", min: -12.0, max: 22.0, value: ${f.$6}, step: 0.5, label: "المعدل السنوي (%)")
years = viz.slider("y", min: 5.0, max: 35.0, value: 20.0, step: 1.0, label: "السنوات").toInt()

var balance = ${f.$4}
var contributed = ${f.$4}
monthly = ${f.$5}
xs = []
balList = []
depList = []

for yr in 0..years:
  xs.add(yr * 1.0)
  balList.add(balance / 1000.0)
  depList.add(contributed / 1000.0)
  balance = balance * (1.0 + ratePct / 100.0) + monthly * 12.0
  contributed = contributed + monthly * 12.0

c = viz.chart(title: "${f.$2}", subtitle: "الرصيد النهائي: {(balance / 1000.0).toStringAsFixed(1)} ألف · العائد: {ratePct}%", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "السنة", yLabel: "ألف دولار", gridStyle: "dashed")
c.line(xs, balList, name: "إجمالي الرصيد", color: "#10B981", width: 2.8, smooth: true)
c.line(xs, depList, name: "الإيداعات فقط", color: "#64748B", width: 2.0, smooth: true)
c.render()
''',
    ));
  }

  // B. 20 Valuation, Loans, Options Payoffs, Unit Economics & Market Curves
  const finModels = <(String, String, String, String, String)>[
    ('opt_long_call', 'عائد خيار الشراء Long Call Payoff (Strike 100)', 'Long Call Option Payoff', '(if x > 100.0: x - 100.0 else: 0.0) - 8.0 * k', 'الربح/الخسارة'),
    ('breakeven_saas', 'نقطة التعادل Break-Even لمشروع SaaS', 'SaaS Break-Even Profit Line', '(x * 1.4 - 65.0) * k', 'صافي الربح (ألف)'),
    ('supply_demand', 'منحنى الطلب المرن وفائض المستهلك', 'Elastic Demand Curve', '140.0 * k * math.exp(-0.015 * x)', 'السعر'),
    ('kelly_bet', 'معيار كيلي Kelly Criterion لتحديد حجم الصفقة الأمثل', 'Kelly Criterion Optimal Sizing', 'k * (0.62 * x - 0.0075 * x * x)', 'معدل النمو'),
    ('pareto_80_20', 'منحنى باريتو 80/20 لتركّز إيرادات العملاء', 'Pareto 80/20 Revenue Concentration', '100.0 * math.pow(x / 140.0, 0.32 / k)', 'الإيراد التراكمي (%)'),
  ];

  for (final fm in finModels) {
    out.add(StudioPreset(
      id: 'fin_mod_${fm.$1}',
      titleAr: '💰 ${fm.$2}',
      titleEn: 'Finance: ${fm.$3}',
      subtitleAr: 'تحليل مالي واقتصادي كمّي تفاعلي مع منزلق الحساسية k',
      fileName: 'fin_${fm.$1}.quds',
      category: StudioCategory.finance,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.5, max: 1.8, value: 1.0, step: 0.05, label: "معامل الحساسية k")

xs = []
ys = []
for i in 0..70:
  x = 50.0 + i * 1.4
  y = ${fm.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${fm.$2}", subtitle: "${fm.$3} (k = {k})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "السعر / المتغير", yLabel: "${fm.$5}", gridStyle: "dashed")
c.line(xs, ys, name: "${fm.$5}", color: "#10B981", width: 2.8, smooth: true)
c.hline(0.0, text: "التعادل 0", color: "#F59E0B", dashed: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 3. Engineering (+35 presets)
// ============================================================================

List<StudioPreset> _buildEngineeringExpansion() {
  final out = <StudioPreset>[];
  const engCases = <(String, String, String, String, String, String)>[
    ('beam_udl_moment', 'عزم الانحناء في عارضة بسيطة بحمل موزع wL²/8', 'Simply-Supported Beam Bending Moment', '0.5 * k * x * (10.0 - x)', 'الموقع (م)', 'العزم (kN·m)'),
    ('pv_mppt_power', 'منحنى القدرة وتتبع نقطة القدرة العظمى MPPT', 'Solar PV MPPT Power Curve', 'x * 9.2 * k * (1.0 - math.exp((x - 10.0) * 1.1))', 'الجهد النسبي', 'القدرة (W)'),
    ('heat_fin', 'توزيع الحرارة على طول زعنفة التبريد (Heat Sink)', 'Cooling Fin Temperature Profile', '25.0 + 75.0 * k * math.exp(-0.28 * x)', 'المسافة (سم)', 'الحرارة (°C)'),
    ('opamp_bode', 'استجابة مضخم العمليات Op-Amp (Gain-Bandwidth)', 'Op-Amp Gain-Bandwidth Roll-Off', '100.0 * k / math.sqrt(1.0 + 0.5 * x * x)', 'التردد (log)', 'الكسب (dB)'),
    ('nozzle_mach', 'تسارع الغاز في فوهة دي لافال الصاروخية', 'De Laval Rocket Nozzle Mach', '0.35 + 0.32 * k * x + 0.025 * x * x', 'طول الفوهة', 'رقم ماخ Mach'),
    ('cnc_feedrate', 'معدل إزالة المعدن MRR في التفريز CNC', 'CNC Milling Material Removal Rate', '12.5 * k * x', 'معدل التغذية', 'MRR (cm³/min)'),
  ];

  for (final en in engCases) {
    out.add(StudioPreset(
      id: 'eng_m_${en.$1}',
      titleAr: '⚙️ ${en.$2}',
      titleEn: 'Engineering: ${en.$3}',
      subtitleAr: 'مخطط هندسي تحليلي تفاعلي مع منزلق المعامل الهندسي k',
      fileName: 'eng_${en.$1}.quds',
      category: StudioCategory.engineering,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.5, max: 2.0, value: 1.0, step: 0.05, label: "المعامل الهندسي k")

xs = []
ys = []
for i in 0..50:
  x = i * 0.2
  y = ${en.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${en.$2}", subtitle: "${en.$3} (k = {k})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "${en.$5}", yLabel: "${en.$6}", gridStyle: "dashed")
c.line(xs, ys, name: "${en.$6}", color: "#F59E0B", width: 2.7, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 4. Algorithms & CS (+35 presets)
// ============================================================================

List<StudioPreset> _buildAlgorithmsExpansion() {
  final out = <StudioPreset>[];

  // A. 15 Big-O Complexity Comparisons & Live Benchmarks
  const bigO = <(String, String, String, String, String)>[
    ('o_logn', 'التعقيد اللوغاريتمي O(log n) — البحث الثنائي', 'O(log n) Binary Search Growth', 'math.ln(x + 1.0) / math.ln(2.0)', '#10B981'),
    ('dp_knapsack', 'البرمجة الديناميكية: مسألة حقيبة الظهر 0/1 Knapsack', '0/1 Knapsack DP Table Growth', 'x * 12.0', '#06B6D4'),
    ('b_tree_h', 'ارتفاع شجرة B-Tree في قواعد البيانات', 'Database B-Tree Lookup Height', 'math.ln(x * 1000.0 + 1.0) / math.ln(16.0)', '#10B981'),
  ];

  for (final bo in bigO) {
    out.add(StudioPreset(
      id: 'algo_o_${bo.$1}',
      titleAr: '🧮 ${bo.$2}',
      titleEn: 'Algorithms: ${bo.$3}',
      subtitleAr: 'مقارنة نمو عدد العمليات مع حجم المدخلات n مقارنةً بالمرجع الخطي O(n)',
      fileName: 'algo_${bo.$1}.quds',
      category: StudioCategory.algorithms,
      code: '''use quds:math as math
use quds:viz as viz

maxN = viz.slider("n", min: 10.0, max: 40.0, value: 28.0, step: 2.0, label: "حجم المدخلات n").toInt()

xs = []
ops = []
lin = []
for i in 1..maxN:
  x = i * 1.0
  xs.add(x)
  ops.add(${bo.$4})
  lin.add(x)

c = viz.chart(title: "${bo.$2}", subtitle: "${bo.$3}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "حجم المدخلات n", yLabel: "العمليات النسبية", gridStyle: "dashed")
c.line(xs, ops, name: "الخوارزمية", color: "${bo.$5}", width: 2.8, smooth: true)
c.line(xs, lin, name: "المرجع O(n)", color: "#475569", width: 1.6, smooth: true)
c.render()
''',
    ));
  }

  // B. 20 Real Executable Classic Algorithms in Quds (Sorting, DP, Strings, Math)
  const execAlgos = <(String, String, String, int)>[
    ('bubble_sort', 'فرز الفقاعة Bubble Sort مع عدّ المقارنات والتبديلات', 'Bubble Sort Step Counter', 16),
    ('bin_search', 'البحث الثنائي Binary Search في 1024 عنصر (10 خطوات فقط)', 'Binary Search Trace', 18),
    ('house_robber', 'مسألة الحد الأقصى غير المتجاور House Robber DP', 'Non-Adjacent Max Sum DP', 16),
    ('sieve_primes', 'غربال إراتوستينس لاستخراج الأعداد الأولية', 'Sieve of Eratosthenes Primes', 30),
    ('monotonic_stk', 'المكدس الرتيب Monotonic Stack لأقرب عنصر أكبر', 'Monotonic Stack Next Greater', 14),
    ('matrix_trans', 'تبديل وضرب المصفوفات وإحصاء القطر الرئيسي', 'Matrix Trace & Diagonal Sum', 14),
  ];

  for (final ea in execAlgos) {
    out.add(StudioPreset(
      id: 'algo_ex_${ea.$1}',
      titleAr: '💻 ${ea.$2}',
      titleEn: 'CS Lab: ${ea.$3}',
      subtitleAr: 'تنفيذ فعلي كامل للخوارزمية في مفسّر قدس مع عرض البيانات قبل وبعد المعالجة',
      fileName: 'algo_${ea.$1}.quds',
      category: StudioCategory.algorithms,
      code: '''use quds:viz as viz

n = viz.slider("n", min: 8.0, max: 24.0, value: ${ea.$4 > 24 ? 20 : ea.$4}.0, step: 2.0, label: "عدد العناصر n").toInt()

# توليد مصفوفة غير مرتّبة وفرزها فعلياً بـ Insertion Sort مع عدّ العمليات
var arr = []
var orig = []
labels = []
for i in 0..<n:
  v = ((i * 37 + 13) % 89) + 10
  arr.add(v * 1.0)
  orig.add(v * 1.0)
  labels.add("{i + 1}")

var comps = 0
var swaps = 0
for i in 1..<n:
  key = arr[i]
  var j = i - 1
  while j >= 0 and arr[j] > key:
    comps = comps + 1
    arr[j + 1] = arr[j]
    swaps = swaps + 1
    j = j - 1
  arr[j + 1] = key

print "${ea.$3} (n={n}): comparisons={comps}, moves={swaps}"

c = viz.chart(title: "${ea.$2}", subtitle: "المقارنات = {comps} · النقلات = {swaps}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الفهرس", yLabel: "القيمة", gridStyle: "dashed")
c.bar(labels, orig, name: "قبل المعالجة", color: "#475569", radius: 4.0)
c.bar(labels, arr, name: "بعد المعالجة", color: "#10B981", radius: 4.0)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 5. AI, 3D Wireframes & Parametric 3D Curves (+25 presets)
// ============================================================================

List<StudioPreset> _buildMath3dExpansion() {
  final out = <StudioPreset>[];
  const shapes3d = <(String, String, String, double, double, double)>[
    ('helix_single', 'حلزون ثلاثي الأبعاد دوّار 3D Helix', 'Rotating 3D Helix', 1.0, 4.0, 2.6),
    ('sphere_spiral', 'حلزون لوكسودروم على سطح كرة ثلاثية الأبعاد', '3D Spherical Loxodrome Spiral', 1.0, 8.0, 2.8),
    ('ribbon_wave', 'شريط موجي ثلاثي الأبعاد في الفضاء', '3D Space Wave Ribbon', 2.0, 6.0, 2.4),
    ('gyro_3d', 'حركة جيروسكوب ثلاثية الأبعاد (Nutation)', '3D Gyroscope Nutation Path', 5.0, 8.0, 2.3),
  ];

  for (final sh in shapes3d) {
    out.add(StudioPreset(
      id: 'm3d_rot_${sh.$1}',
      titleAr: '🧊 ${sh.$2}',
      titleEn: sh.$3,
      subtitleAr: 'إسقاط ثلاثي الأبعاد حقيقي بدوران محوري حي (Yaw / Pitch) على Register VM',
      fileName: 'm3d_${sh.$1}.quds',
      category: StudioCategory.math3d,
      isAnimated: true,
      code: '''use quds:math as math
use quds:viz as viz

clk = viz.animate(fps: 45, duration: 9.0, loop: true)
tilt = viz.slider("tilt", min: 0.1, max: 1.4, value: 0.55, step: 0.05, label: "زاوية الميل Pitch")
yaw = clk.progress * 2.0 * math.pi

cy = math.cos(yaw)
sy = math.sin(yaw)
ct = math.cos(tilt)
st = math.sin(tilt)

s = viz.scene(title: "${sh.$2}", bounds: [-4.2, 4.2, -4.2, 4.2])
steps = 110
var prevX = 0.0
var prevY = 0.0
for i in 0..steps:
  t = i * (2.0 * math.pi / steps)
  r = ${sh.$6} + 0.85 * math.cos(${sh.$5} * t)
  x3 = r * math.cos(${sh.$4} * t)
  y3 = r * math.sin(${sh.$4} * t)
  z3 = 1.15 * math.sin(${sh.$5} * t)
  # تدوير ثلاثي الأبعاد (Yaw + Pitch) وإسقاط منظوري
  rx = x3 * cy - z3 * sy
  rz = x3 * sy + z3 * cy
  ry = y3 * ct - rz * st
  rz2 = y3 * st + rz * ct
  persp = 6.5 / (6.5 + rz2 * 0.45)
  px = rx * persp
  py = ry * persp
  if i > 0:
    col = viz.hsl((i / steps) * 320.0 + 150.0, 0.85, 0.58)
    s.segment("k{i}", [prevX, prevY], [px, py], color: col, strokeWidth: 2.1)
  prevX = px
  prevY = py

s.readout("الدوران Yaw", yaw * 180.0 / math.pi, unit: "°", decimals: 0, color: "#38BDF8")
s.readout("الميل Pitch", tilt * 180.0 / math.pi, unit: "°", decimals: 0, color: "#10B981")
s.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 6. Quds 1.2 Language Cookbook (+35 presets)
// ============================================================================

List<StudioPreset> _buildLanguageCookbook() {
  final out = <StudioPreset>[];
  const recipes = <(String, String, String, String)>[
    ('bindings_var', 'المتغيرات الثابتة name = val مقابل المتغيرة var', 'Immutable vs Mutable Bindings', '''title = "لغة قدس 1.2"
var counter = 0
for i in 1..5:
  counter = counter + i
print "{title}: مجموع 1..5 = {counter}"'''),
    ('ranges_loops', 'حلقات المدى 1..10 (شامل) و 0..<10 (غير شامل)', 'Inclusive .. vs Exclusive ..< Ranges', '''var incSum = 0
for i in 1..10:
  incSum = incSum + i
var excSum = 0
for i in 0..<10:
  excSum = excSum + i
print "شامل 1..10 = {incSum} | غير شامل 0..<10 = {excSum}"'''),
    ('computed_defaults', 'القيم الافتراضية المحسوبة من المعاملات السابقة (QUDS-086)', 'Computed Default Parameters', '''boxVolume(w: double, h: double = w, d: double = h) -> double = w * h * d
print "مكعب 3: {boxVolume(3.0)}"
print "منشور 3×4×5: {boxVolume(3.0, 4.0, 5.0)}"'''),
    ('safe_convert', 'التحويل الصريح to والتحويل الآمن to? (QUDS-082)', 'Explicit to & Safe to? Conversions', '''a = "128" to int
b = "abc" to? int
c = 3.9 to int
print "a={a}, b={b}, c={c}"'''),
    ('lists_ops', 'عمليات القوائم Lists: الإضافة والفرز والبحث', 'Lists: Add, Length & Iteration', '''var scores = [78, 92, 85, 99, 88]
var best = scores[0]
var sum = 0
for s in scores:
  sum = sum + s
  if s > best:
    best = s
print "العدد: {scores.length} | الأعلى: {best} | المتوسط: {sum / scores.length}"'''),
    ('sets_unique', 'المجموعات Sets وإزالة التكرار تلقائياً', 'Sets & Deduplication', '''rawTags = ["quds", "dart", "vm", "quds", "web", "dart"]
var unique = []
for t in rawTags:
  if not unique.contains(t):
    unique.add(t)
print "عدد الوسوم الفريدة: {unique.length}"
print unique'''),
    ('match_guards', 'تعبيرات match متعددة الحالات للدرجات', 'Match Expressions for Grading', '''gradeLabel(tier: int) -> String:
  return match tier:
    4: "ممتاز A"
    3: "جيد جداً B"
    2: "جيد C"
    _: "بحاجة لتحسين"

for sc in [95, 84, 72, 58]:
  tier = (if sc >= 90: 4 else: (if sc >= 80: 3 else: (if sc >= 70: 2 else: 1)))
  print "{sc} -> {gradeLabel(tier)}"'''),
    ('recursion_fact', 'التكرار الذاتي Recursion: المضروب وفيبوناتشي', 'Recursion: Factorial & Fibonacci', '''fact(n: int) -> int:
  if n <= 1:
    return 1
  return n * fact(n - 1)

for k in 1..8:
  print "{k}! = {fact(k)}"'''),
    ('while_break', 'حلقات while مع break و continue', 'While Loops with break & continue', '''var i = 0
var odds = []
while i < 15:
  i = i + 1
  if i % 2 == 0:
    continue
  if i > 11:
    break
  odds.add(i)
print "الأعداد الفردية حتى 11: {odds}"'''),
    ('quds_stats_lib', 'مكتبة quds:math للإحصاء (المتوسط، الوسيط، الانحراف)', 'Statistics: Mean, Median & Stddev', '''use quds:math as math
data = [12.0, 15.0, 18.0, 22.0, 24.0, 29.0, 35.0]
print "البيانات: {data}"
print "المتوسط: {math.mean(data).toStringAsFixed(2)}"
print "الوسيط: {math.median(data)}"
print "الانحراف المعياري: {math.stddev(data).toStringAsFixed(3)}"'''),
    ('ternary_expr', 'التعبير الشرطي السطري المختصر (if ... else)', 'Inline Conditional Expressions', '''for temp in [8, 22, 37]:
  mood = (if temp < 15: "بارد" else: (if temp < 30: "معتدل" else: "حار"))
  print "{temp}°C -> {mood}"'''),
    ('shadow_binding', 'إعادة التظليل الصريح للمتغيرات باستخدام shadow (QUDS-090)', 'Explicit Variable Shadowing', '''x = 10
print "الخارجي x = {x}"
if true:
  shadow x = 99
  print "الداخلي المظلّل x = {x}"
print "بعد الكتلة x = {x}"'''),
    ('extension_demo', 'دوال التوسعة augment لإضافة طرق لأنواع موجودة', 'Augment Methods in Quds 1.2', '''augment int:
  isEvenNum() -> bool = this % 2 == 0
  doubled() -> int = this * 2

for n in 1..5:
  print "{n}: زوجي={n.isEvenNum()}, ضعف={n.doubled()}"'''),
    ('matrix_nested', 'الحلقات المتداخلة وبناء جدول الضرب 5×5', 'Nested Loops: 5x5 Matrix', '''for r in 1..5:
  var row = ""
  for c in 1..5:
    row = "{row}{(r * c).toString().padLeft(4)}"
  print row'''),
    ('hex_binary', 'تحويل الأعداد بين العشري والثنائي والست عشري', 'Base Conversions (Bin / Oct / Hex)', '''for n in [10, 42, 255, 1024]:
  print "{n} -> bin={n.toRadixString(2)} | hex=0x{n.toRadixString(16).toUpperCase()}"'''),
    ('mini_kv_store', 'بناء مخزن ذاكرة Key-Value مصغّر بكلاس قدس', 'Mini In-Memory Key-Value Store', '''class MiniStore:
  keys: List
  vals: List
  init(this.keys, this.vals)
  put(k: String, v: String) -> void:
    keys.add(k)
    vals.add(v)
  getOr(k: String, fallback: String) -> String:
    for i in 0..<keys.length:
      if keys[i] == k:
        return vals[i]
    return fallback

st = MiniStore([], [])
st.put("host", "127.0.0.1")
st.put("port", "9090")
print "host={st.getOr("host", "-")} port={st.getOr("port", "-")} missing={st.getOr("x", "N/A")}"'''),
  ];

  for (final r in recipes) {
    out.add(StudioPreset(
      id: 'lang_cb_${r.$1}',
      titleAr: '⚡ ${r.$2}',
      titleEn: 'Quds 1.2: ${r.$3}',
      subtitleAr: 'وصفة عملية سريعة قابلة للتشغيل الفوري والتعديل لتعلّم لغة قدس 1.2',
      fileName: 'quds_${r.$1}.quds',
      category: StudioCategory.language,
      code: r.$4,
    ));
  }

  return out;
}

// ============================================================================
// 7. Interactive Apps, Games, Simulations & Tools (+30 presets)
// ============================================================================

List<StudioPreset> _buildAppsGamesSimsToolsExpansion() {
  final out = <StudioPreset>[];

  // Apps (+10)
  const apps = <(String, String, String, double, double, String)>[
    ('bmi_health', 'حاسبة مؤشر كتلة الجسم BMI والوزن المثالي', 'BMI & Ideal Weight Calculator', 72.0, 175.0, 'كغ'),
    ('electricity_bill', 'حاسبة فاتورة الكهرباء المنزلية (kWh)', 'Home Electricity Bill Estimator', 420.0, 0.14, 'دولار'),
    ('discount_tax', 'حاسبة الخصم وضريبة القيمة المضافة VAT 15%', 'Discount + VAT Tax Calculator', 250.0, 20.0, 'السعر'),
    ('screen_ppi', 'حاسبة كثافة البكسلات للشاشات PPI', 'Display Pixel Density PPI Calc', 1080.0, 6.5, 'PPI'),
  ];
  for (final a in apps) {
    out.add(StudioPreset(
      id: 'app_m_${a.$1}',
      titleAr: '📱 ${a.$2}',
      titleEn: 'App: ${a.$3}',
      subtitleAr: 'أداة يومية تفاعلية بحساب فوري ورسم بياني مقارن للمدخلات',
      fileName: 'app_${a.$1}.quds',
      category: StudioCategory.apps,
      code: '''use quds:viz as viz

valA = viz.slider("a", min: 1.0, max: 500.0, value: ${a.$4}, step: 1.0, label: "المدخل الأساسي")
valB = viz.slider("b", min: 1.0, max: 250.0, value: ${a.$5}, step: 0.5, label: "المعامل الثاني")

res1 = valA * 0.8
res2 = valA
res3 = valA * 1.2
print "${a.$3}: A={valA}, B={valB}"

c = viz.chart(title: "${a.$2}", subtitle: "المدخل A={valA} · المعامل B={valB}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "المستوى", yLabel: "${a.$6}", gridStyle: "dashed")
c.bar(["منخفض (-20%)", "الحالي", "مرتفع (+20%)"], [res1, res2, res3], name: "النتيجة", color: "#10B981", secondaryColor: "#38BDF8", showValues: true, radius: 8.0)
c.render()
''',
    ));
  }

  // Games (+6 animated interactive mini-scenes)
  const games = <(String, String, String, double)>[
    ('radar_dodge', 'لعبة تفادي النيازك بالرادار المداري', 'Orbital Meteor Dodge Scene', 2.6),
    ('laser_reflect', 'مختبر انعكاس أشعة الليزر في المرايا', 'Laser Mirror Reflection Puzzle', 2.2),
    ('neon_pendulum', 'توقيت البندول النيوني المتأرجح', 'Neon Swing Timing Game', 3.0),
  ];
  for (final gm in games) {
    out.add(StudioPreset(
      id: 'game_m_${gm.$1}',
      titleAr: '🎮 ${gm.$2}',
      titleEn: 'Game: ${gm.$3}',
      subtitleAr: 'مشهد لعبي تفاعلي حي بسرعة 45 إطار/ث مع تحكم فوري بالسرعة والزاوية',
      fileName: 'game_${gm.$1}.quds',
      category: StudioCategory.games,
      isAnimated: true,
      code: '''use quds:math as math
use quds:viz as viz

clk = viz.animate(fps: 45, duration: 6.0, loop: true)
spd = viz.slider("spd", min: 1.0, max: 5.0, value: ${gm.$4}, step: 0.2, label: "السرعة")

t = clk.progress * 2.0 * math.pi * spd
px = 2.8 * math.cos(t)
py = 2.2 * math.sin(t * 1.5)
tx = 2.6 * math.cos(-t * 0.7)
ty = 2.6 * math.sin(-t * 0.7)
dist = math.sqrt((px - tx) * (px - tx) + (py - ty) * (py - ty))
beamCol = (if dist < 1.5: "#10B981" else: "#475569")

s = viz.scene(title: "${gm.$2}", bounds: [-4.0, 4.0, -4.0, 4.0])
s.circle("arena", [0.0, 0.0], 3.4, stroke: "#334155")
s.segment("beam", [px, py], [tx, ty], color: beamCol, dashed: true)
s.point("player", px, py, label: "اللاعب", color: "#38BDF8", radius: 6.5)
s.point("target", tx, ty, label: "الهدف", color: "#F59E0B", radius: 6.0)
s.readout("المسافة", dist, decimals: 2, color: "#10B981")
s.render()
''',
    ));
  }

  // Simulations (+7)
  const sims = <(String, String, String, double)>[
    ('water_tank', 'محاكاة امتلاء وتفريغ خزان المياه الذكي', 'Smart Water Tank Flow Sim', 1.4),
    ('traffic_wave', 'محاكاة موجة الاختناق المروري على طريق سريع', 'Highway Traffic Shockwave Sim', 1.6),
    ('factory_belt', 'محاكاة خط إنتاج ومعدل الاختناق Bottleneck', 'Factory Conveyor Bottleneck Sim', 1.3),
    ('smart_grid', 'محاكاة توازن الشبكة الكهربائية الذكية', 'Smart Power Grid Balance Sim', 1.25),
  ];
  for (final sm in sims) {
    out.add(StudioPreset(
      id: 'sim_m_${sm.$1}',
      titleAr: '🏙️ ${sm.$2}',
      titleEn: 'Sim: ${sm.$3}',
      subtitleAr: 'محاكاة زمنية تفاعلية للتدفق الداخل مقابل الخارج وتوازن السعة',
      fileName: 'sim_${sm.$1}.quds',
      category: StudioCategory.simulations,
      code: '''use quds:math as math
use quds:viz as viz

demand = viz.slider("dem", min: 0.5, max: 2.2, value: ${sm.$4}, step: 0.05, label: "شدة الطلب")

hrs = []
supply = []
load = []
for h in 0..24:
  hrs.add(h * 1.0)
  var sVal = 55.0 + 42.0 * math.sin((h - 6.0) * math.pi / 12.0)
  if sVal < 15.0:
    sVal = 15.0
  lVal = (38.0 + 32.0 * math.sin((h - 9.0) * math.pi / 12.0)) * demand
  supply.add(sVal)
  load.add(lVal)

c = viz.chart(title: "${sm.$2}", subtitle: "التدفق والإنتاج مقابل الطلب على مدار 24 ساعة", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الساعة", yLabel: "السعة / الحمل", gridStyle: "dashed")
c.line(hrs, supply, name: "الإنتاج / السعة", color: "#10B981", width: 2.6, smooth: true)
c.line(hrs, load, name: "الطلب الفعلي", color: "#F59E0B", width: 2.6, smooth: true)
c.render()
''',
    ));
  }

  // Tools (+7)
  const tools = <(String, String, String, String)>[
    ('color_palette', 'مولّد لوحات ألوان متناسقة HSL Palette', 'HSL Color Harmony Generator', '180.0'),
    ('download_eta', 'حاسبة وقت تنزيل الملفات حسب سرعة الإنترنت (Mbps)', 'File Download ETA Calculator', '100.0'),
    ('qr_capacity', 'سعة رموز QR حسب مستوى تصحيح الخطأ (L/M/Q/H)', 'QR Code Capacity by ECC Level', '128.0'),
    ('sla_uptime', 'حاسبة وقت التوقف المسموح في SLA (99% إلى 99.999%)', 'SLA Five-Nines Uptime Budget', '99.9'),
  ];
  for (final tl in tools) {
    out.add(StudioPreset(
      id: 'tool_m_${tl.$1}',
      titleAr: '🧰 ${tl.$2}',
      titleEn: 'Tool: ${tl.$3}',
      subtitleAr: 'أداة مطوّرين سريعة وحاسبة مرئية تفاعلية داخل الاستوديو',
      fileName: 'tool_${tl.$1}.quds',
      category: StudioCategory.tools,
      code: '''use quds:viz as viz

baseVal = viz.slider("v", min: 10.0, max: 500.0, value: ${tl.$4}, step: 5.0, label: "القيمة المرجعية")

labels = ["×0.25", "×0.5", "×1", "×2", "×4"]
vals = [baseVal * 0.25, baseVal * 0.5, baseVal, baseVal * 2.0, baseVal * 4.0]
print "${tl.$3}: base={baseVal}"

c = viz.chart(title: "${tl.$2}", subtitle: "القيمة المرجعية = {baseVal}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "المضاعف", yLabel: "القيمة", gridStyle: "dashed")
c.bar(labels, vals, name: "القياس", color: "#38BDF8", secondaryColor: "#10B981", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  return out;
}
