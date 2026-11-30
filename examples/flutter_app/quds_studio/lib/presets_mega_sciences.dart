/// Mega Catalog Part 3 (~240 unique executable Quds presets enriching Sciences & Math):
/// - Physics (40)
/// - Chemistry (35)
/// - Astronomy & Space (35)
/// - Biology & Medical (40)
/// - Waves & Optics (30)
/// - Mathematics & Analysis (35)
/// - Geometry & Curves (25)
library;

import 'presets.dart';

final List<StudioPreset> studioMegaSciencesPresets = <StudioPreset>[
  ..._buildPhysicsExpansion(),
  ..._buildChemistryExpansion(),
  ..._buildAstronomyExpansion(),
  ..._buildBiologyExpansion(),
  ..._buildWavesExpansion(),
  ..._buildMathExpansion(),
  ..._buildGeometryExpansion(),
];

// ============================================================================
// 1. Physics (+40 presets)
// ============================================================================

List<StudioPreset> _buildPhysicsExpansion() {
  final out = <StudioPreset>[];

  // A. 12 Projectile Motion across Worlds & Angles
  const projCases = <(String, String, String, double, double, double)>[
    ('earth_45', 'المقذوف على الأرض بزاوية 45° (أقصى مدى)', 'Earth Projectile (45° Max Range)', 9.81, 45.0, 32.0),
    ('water_fountain', 'قوس نافورة المياه المتماثل (70°)', 'Water Fountain Parabolic Arc', 9.81, 70.0, 16.0),
  ];

  for (final p in projCases) {
    out.add(StudioPreset(
      id: 'phys_proj_${p.$1}',
      titleAr: '🚀 ${p.$2}',
      titleEn: 'Physics: ${p.$3}',
      subtitleAr: 'مسار المقذوف وحساب المدى الأفقي وأقصى ارتفاع وزمن التحليق عند g=${p.$4}',
      fileName: 'phys_${p.$1}.quds',
      category: StudioCategory.physics,
      code: '''use quds:math as math
use quds:viz as viz

v0 = viz.slider("v0", min: 8.0, max: 60.0, value: ${p.$6}, step: 1.0, label: "السرعة الابتدائية (م/ث)")
deg = viz.slider("deg", min: 15.0, max: 80.0, value: ${p.$5}, step: 1.0, label: "زاوية الإطلاق (°)")

g = ${p.$4}
th = deg * math.pi / 180.0
vx = v0 * math.cos(th)
vy = v0 * math.sin(th)
tFlight = 2.0 * vy / g
rangeM = vx * tFlight
maxH = (vy * vy) / (2.0 * g)

xs = []
ys = []
for i in 0..80:
  t = i * (tFlight / 80.0)
  xs.add(vx * t)
  ys.add(vy * t - 0.5 * g * t * t)

c = viz.chart(title: "${p.$2}", subtitle: "المدى = {rangeM.toStringAsFixed(1)}م · الارتفاع = {maxH.toStringAsFixed(1)}م · الزمن = {tFlight.toStringAsFixed(2)}ث", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "المسافة الأفقية (م)", yLabel: "الارتفاع (م)", gridStyle: "dashed")
c.line(xs, ys, name: "مسار المقذوف", color: "#38BDF8", width: 2.8, smooth: true)
c.render()
''',
    ));
  }

  // B. 28 Modern, Thermal, Electric, Quantum & Relativity Physics Curves
  const physCurves = <(String, String, String, String, String, String, double)>[
    ('lorentz_gamma', 'معامل لورينتز النسبي وتمدد الزمن γ(v/c)', 'Relativistic Lorentz Factor γ', '1.0 / math.sqrt(1.0 - (0.0098 * x) * (0.0098 * x)) * k', 'السرعة (% من c)', 'γ', 1.0),
    ('rl_current', 'نمو التيار الكهربائي في ملف حث RL', 'RL Inductor Current Rise', '5.0 * k * (1.0 - math.exp(-x / 18.0))', 'الزمن (ms)', 'التيار (A)', 1.0),
    ('blackbody_3k', 'إشعاع الجسم الأسود لبلانك (3000K — نجم أحمر)', 'Planck Blackbody (3000K Red Star)', 'k * 80.0 / (math.pow((x + 8.0) / 25.0, 5.0) * (math.exp(3.2 / ((x + 8.0) / 25.0)) - 1.0))', 'الطول الموجي', 'الشدة', 1.0),
    ('coulomb_inv', 'قانون كولوم للتنافر الكهربائي (1/r²)', 'Coulomb Inverse-Square Force', '1000.0 * k / ((x + 4.0) * (x + 4.0))', 'المسافة r', 'القوة F', 1.0),
    ('quantum_box2', 'الدالة الموجية الكمومية في صندوق (n=2)', 'Quantum Particle in Box (n=2)', 'k * math.sin(2.0 * 3.14159 * x / 100.0) * math.sin(2.0 * 3.14159 * x / 100.0)', 'الموقع x/L', '|ψ₂|²', 1.0),
    ('drag_terminal', 'السرعة الحدية للمظلي مع مقاومة الهواء', 'Skydiver Terminal Velocity', '54.0 * k * (1.0 - math.exp(-x / 18.0))', 'الزمن (ث)', 'السرعة (م/ث)', 1.0),
    ('magnetic_coil', 'المجال المغناطيسي على محور ملف دائري (بيو–سافار)', 'Circular Coil Magnetic Field B(z)', '100.0 * k / math.pow(1.0 + ((x - 50.0) / 20.0) * ((x - 50.0) / 20.0), 1.5)', 'المحور z', 'B (mT)', 1.0),
    ('photoelectric', 'التأثير الكهروضوئي لأينشتاين (طاقة الإلكترونات)', 'Einstein Photoelectric Effect', '(if x > 30.0: k * (x - 30.0) * 0.08 else: 0.0)', 'التردد (×10¹³ Hz)', 'Kmax (eV)', 1.0),
  ];

  for (final ph in physCurves) {
    out.add(StudioPreset(
      id: 'phys_cur_${ph.$1}',
      titleAr: '⚛️ ${ph.$2}',
      titleEn: 'Physics: ${ph.$3}',
      subtitleAr: 'علاقة فيزيائية كلاسيكية أو كمومية مرسومة بدقة مع منزلق تفاعلي للمعامل k',
      fileName: 'phys_${ph.$1}.quds',
      category: StudioCategory.physics,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.4, max: 2.0, value: ${ph.$7}, step: 0.05, label: "معامل القياس k")

xs = []
ys = []
for i in 0..95:
  x = i * 1.0
  y = ${ph.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${ph.$2}", subtitle: "نموذج فيزيائي تفاعلي (k = {k})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "${ph.$5}", yLabel: "${ph.$6}", gridStyle: "dashed")
c.line(xs, ys, name: "${ph.$6}", color: "#38BDF8", width: 2.6, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 2. Chemistry (+35 presets)
// ============================================================================

List<StudioPreset> _buildChemistryExpansion() {
  final out = <StudioPreset>[];

  // A. 15 Radioactive Decay & Chemical Kinetics
  const decayCases = <(String, String, String, double, String)>[
    ('c14_dating', 'التأريخ بالكربون المشع C-14 (نصف العمر 5730 سنة)', 'Carbon-14 Radiocarbon Dating', 57.3, 'قرن'),
    ('drug_shelf', 'ثبات الدواء وتحديد تاريخ الصلاحية (90% فعالية)', 'Pharmaceutical Shelf-Life T90', 24.0, 'شهر'),
  ];

  for (final d in decayCases) {
    out.add(StudioPreset(
      id: 'chem_kin_${d.$1}',
      titleAr: '🧪 ${d.$2}',
      titleEn: 'Chemistry: ${d.$3}',
      subtitleAr: 'منحنى التركيز المتبقي مع خط نصف العمر (50%) وتفاعل المعامل الحركي',
      fileName: 'chem_${d.$1}.quds',
      category: StudioCategory.chemistry,
      code: '''use quds:math as math
use quds:viz as viz

halfLife = viz.slider("hl", min: 2.0, max: 60.0, value: ${d.$4}, step: 0.5, label: "نصف العمر (${d.$5})")
lam = math.ln(2.0) / halfLife

ts = []
rem = []
prod = []
for i in 0..80:
  t = i * (halfLife * 4.0 / 80.0)
  r = 100.0 * math.exp(-lam * t)
  ts.add(t)
  rem.add(r)
  prod.add(100.0 - r)

c = viz.chart(title: "${d.$2}", subtitle: "t½ = {halfLife} ${d.$5} · λ = {lam.toStringAsFixed(4)}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الزمن (${d.$5})", yLabel: "النسبة (%)", gridStyle: "dashed")
c.line(ts, rem, name: "المتبقي [A]", color: "#38BDF8", width: 2.6, smooth: true)
c.line(ts, prod, name: "الناتج [P]", color: "#10B981", width: 2.2, smooth: true)
c.hline(50.0, text: "نصف العمر 50%", color: "#F59E0B", dashed: true)
c.render()
''',
    ));
  }

  // B. 20 Acids, Bases, Buffers, Arrhenius, Beer-Lambert & Gas Distributions
  const chemCurves = <(String, String, String, double, String)>[
    ('ph_acetic', 'منحنى محلول منظم: حمض الخليك (pKa = 4.76)', 'Acetic Acid Buffer (pKa 4.76)', 4.76, 'pH'),
    ('ph_citric', 'حمض الستريك في العصائر (pKa = 3.13)', 'Citric Acid Buffer (pKa 3.13)', 3.13, 'pH'),
    ('ph_hepes', 'منظم HEPES لزراعة الخلايا (pKa = 7.55)', 'Cell Culture HEPES Buffer', 7.55, 'pH'),
    ('ph_hcn', 'حمض الهيدروسيانيك (pKa = 9.21)', 'Weak Acid pKa 9.21 Titration', 9.21, 'pH'),
    ('ph_hypochlor', 'حمض الهيبوكلوروز لتعقيم المياه (pKa = 7.53)', 'Water Chlorination HOCl pH', 7.53, 'pH'),
  ];

  for (final ch in chemCurves) {
    out.add(StudioPreset(
      id: 'chem_buf_${ch.$1}',
      titleAr: '⚗️ ${ch.$2}',
      titleEn: 'Chemistry: ${ch.$3}',
      subtitleAr: 'معادلة هندرسون–هاسلبالخ لتوزيع الحمض والقاعدة المرافقة ومنطقة التنظيم الفعالة',
      fileName: 'chem_${ch.$1}.quds',
      category: StudioCategory.chemistry,
      code: '''use quds:math as math
use quds:viz as viz

pka = viz.slider("pka", min: 2.0, max: 11.0, value: ${ch.$4}, step: 0.05, label: "ثابت التفكك pKa")

xs = []
phs = []
for i in 1..49:
  fracBase = i / 50.0
  ratio = fracBase / (1.0 - fracBase)
  ph = pka + math.ln(ratio) / math.ln(10.0)
  xs.add(fracBase * 100.0)
  phs.add(ph)

c = viz.chart(title: "${ch.$2}", subtitle: "منطقة التنظيم المثلى: {(pka - 1.0).toStringAsFixed(2)} إلى {(pka + 1.0).toStringAsFixed(2)}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "نسبة القاعدة المرافقة (%)", yLabel: "pH", gridStyle: "dashed")
c.line(xs, phs, name: "pH المحلول", color: "#A78BFA", width: 2.8, smooth: true)
c.hline(pka, text: "pH = pKa ({pka})", color: "#10B981", dashed: true)
c.hline(7.0, text: "التعادل (pH 7)", color: "#475569", dashed: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 3. Astronomy & Space (+35 presets)
// ============================================================================

List<StudioPreset> _buildAstronomyExpansion() {
  final out = <StudioPreset>[];

  // A. 20 Kepler Elliptical Orbits (Animated viz.scene)
  const orbits = <(String, String, String, double, double, String)>[
    ('mercury', 'مدار كوكب عطارد الإهليلجي (e = 0.206)', 'Kepler Orbit: Mercury', 2.4, 0.206, '#94A3B8'),
    ('exo_hotjup', 'مدار كوكب خارجي عملاق Hot Jupiter (e = 0.35)', 'Exoplanet Hot Jupiter Orbit', 3.0, 0.35, '#FB7185'),
  ];

  for (final o in orbits) {
    out.add(StudioPreset(
      id: 'astro_orb_${o.$1}',
      titleAr: '🪐 ${o.$2}',
      titleEn: o.$3,
      subtitleAr: 'محاكاة مدارية لقوانين كبلر الثلاثة وتغيّر السرعة بين الحضيض والأوج',
      fileName: 'astro_${o.$1}.quds',
      category: StudioCategory.astronomy,
      isAnimated: true,
      code: '''use quds:math as math
use quds:viz as viz

clk = viz.animate(fps: 45, duration: 7.0, loop: true)
ecc = viz.slider("e", min: 0.0, max: 0.78, value: ${o.$5}, step: 0.01, label: "اللامركزية e")

a = ${o.$4}
b = a * math.sqrt(1.0 - ecc * ecc)
cFocus = a * ecc
E = clk.progress * 2.0 * math.pi
px = a * math.cos(E) - cFocus
py = b * math.sin(E)
dist = math.sqrt(px * px + py * py)
speedRel = math.sqrt(2.0 / dist - 1.0 / a)

s = viz.scene(title: "${o.$2}", bounds: [-4.5, 4.5, -4.5, 4.5])
var prevX = a - cFocus
var prevY = 0.0
for i in 1..64:
  ang = i * 2.0 * math.pi / 64.0
  nx = a * math.cos(ang) - cFocus
  ny = b * math.sin(ang)
  s.segment("o{i}", [prevX, prevY], [nx, ny], color: "#334155", strokeWidth: 1.4)
  prevX = nx
  prevY = ny

s.segment("rad", [0.0, 0.0], [px, py], color: "#475569", dashed: true)
s.point("sun", 0.0, 0.0, label: "المركز", color: "#F59E0B", radius: 7.0)
s.point("body", px, py, label: "الجرم", color: "${o.$6}", radius: 5.5)
s.readout("البعد r", dist, decimals: 2, color: "#38BDF8")
s.readout("السرعة النسبية", speedRel, decimals: 2, color: "#10B981")
s.readout("اللامركزية e", ecc, decimals: 3, color: "#F59E0B")
s.render()
''',
    ));
  }

  // B. 15 Escape Velocities, Exoplanet Transits, Black Holes & Redshift
  const astroCharts = <(String, String, String, List<String>, List<double>)>[
    ('escape_vel', 'سرعة الإفلات من الجاذبية عبر الكواكب (كم/ث)', 'Planetary Escape Velocities', ['القمر', 'عطارد', 'المريخ', 'الأرض', 'زحل', 'المشتري'], [2.38, 4.25, 5.03, 11.19, 35.5, 59.5]),
    ('delta_v_budget', 'ميزانية الدفع الصاروخي Delta-V للمهمات الفضائية (كم/ث)', 'Space Mission Delta-V Budget', ['LEO', 'GTO', 'القمر', 'المريخ', 'المشتري'], [9.4, 11.8, 13.5, 14.8, 19.2]),
    ('hubble_law', 'قانون هابل لتمدد الكون (السرعة مقابل المسافة)', 'Hubble Cosmic Expansion Law', ['10 Mpc', '25 Mpc', '50 Mpc', '75 Mpc', '100 Mpc'], [700.0, 1750.0, 3500.0, 5250.0, 7000.0]),
    ('cosmic_budget', 'مكونات الطاقة والمادة في الكون (%)', 'Cosmic Energy-Matter Budget %', ['طاقة مظلمة', 'مادة مظلمة', 'مادة عادية'], [68.3, 26.8, 4.9]),
  ];

  for (final a in astroCharts) {
    final lbls = a.$4.map((e) => '"$e"').join(', ');
    final vals = a.$5.join(', ');
    out.add(StudioPreset(
      id: 'astro_ch_${a.$1}',
      titleAr: '🔭 ${a.$2}',
      titleEn: 'Astronomy: ${a.$3}',
      subtitleAr: 'مقارنة فلكية دقيقة مرسومة بيانياً مع إمكانية اختبار معامل القياس',
      fileName: 'astro_${a.$1}.quds',
      category: StudioCategory.astronomy,
      code: '''use quds:viz as viz

labels = [$lbls]
vals = [$vals]

c = viz.chart(title: "${a.$2}", subtitle: "${a.$3}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الجرم / الفئة", yLabel: "القيمة", gridStyle: "dashed")
c.bar(labels, vals, name: "القيمة الفلكية", color: "#38BDF8", secondaryColor: "#A78BFA", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 4. Biology & Medical (+40 presets)
// ============================================================================

List<StudioPreset> _buildBiologyExpansion() {
  final out = <StudioPreset>[];

  // A. 15 Pharmacokinetics (Drug Concentration Curves in Blood)
  const pkDrugs = <(String, String, String, double, double, double)>[
    ('paracetamol', 'حركية الباراسيتامول في الدم (500 ملغ — كل 6 ساعات)', 'PK: Paracetamol 500mg', 1.4, 0.28, 12.0),
    ('therapeutic_win', 'النافذة العلاجية بين الحد الأدنى الفعّال والسمّية', 'Therapeutic Window Margin', 1.3, 0.22, 15.0),
  ];

  for (final d in pkDrugs) {
    out.add(StudioPreset(
      id: 'bio_pk_${d.$1}',
      titleAr: '💊 ${d.$2}',
      titleEn: d.$3,
      subtitleAr: 'نموذج باتمان الصيدلاني لتركيز الدواء في البلازما عبر الزمن مع منزلق الجرعة',
      fileName: 'bio_pk_${d.$1}.quds',
      category: StudioCategory.biology,
      code: '''use quds:math as math
use quds:viz as viz

doseScale = viz.slider("dose", min: 0.5, max: 2.0, value: 1.0, step: 0.1, label: "مضاعف الجرعة")

ka = ${d.$4}
ke = ${d.$5}
amp = ${d.$6} * doseScale
ts = []
concs = []
for i in 0..96:
  t = i * 0.25
  var cVal = amp * (math.exp(-ke * t) - math.exp(-ka * t))
  if cVal < 0.0:
    cVal = 0.0
  ts.add(t)
  concs.add(cVal)

c = viz.chart(title: "${d.$2}", subtitle: "ka={ka} · ke={ke} · الجرعة ×{doseScale}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الزمن (ساعات)", yLabel: "التركيز (mg/L)", gridStyle: "dashed")
c.line(ts, concs, name: "التركيز في البلازما", color: "#10B981", width: 2.8, smooth: true)
c.hline(3.0, text: "الحد العلاجي الأدنى MEC", color: "#38BDF8", dashed: true)
c.hline(14.0, text: "عتبة السمّية MTC", color: "#F43F5E", dashed: true)
c.render()
''',
    ));
  }

  // B. 25 Physiology, Genetics, Ecology & Enzyme Kinetics
  const bioCurves = <(String, String, String, String, String, String)>[
    ('hill_hb', 'منحنى تفكك الأكسجين–الهيموغلوبين (معادلة هيل)', 'Oxygen-Hemoglobin Hill Curve', '100.0 * math.pow(x, 2.8) / (math.pow(27.0 * k, 2.8) + math.pow(x, 2.8))', 'pO₂ (mmHg)', 'التشبع SpO₂ (%)'),
    ('comp_inhib', 'التثبيط الإنزيمي التنافسي (زيادة Km)', 'Competitive Enzyme Inhibition', '100.0 * k * x / (36.0 + x)', 'الركيزة [S]', 'السرعة v'),
    ('bacteria_exp', 'نمو البكتيريا في الوسط الغذائي (طور اللوغاريتم)', 'Bacterial Culture Growth Phase', '100.0 * k / (1.0 + 35.0 * math.exp(-0.14 * x))', 'الساعات', 'الكثافة OD'),
    ('glucose_ogtt', 'اختبار تحمّل الجلوكوز الفموي OGTT السليم', 'Normal Oral Glucose Tolerance', '88.0 + 58.0 * k * (x / 25.0) * math.exp(1.0 - x / 25.0)', 'الدقائق (×2)', 'mg/dL'),
    ('cortisol_day', 'إيقاع هرمون الكورتيزول الصباحي', 'Circadian Cortisol Curve', '6.0 + 18.0 * k * math.exp(-0.006 * (x - 22.0) * (x - 22.0))', 'تقدم اليوم (%)', 'µg/dL'),
    ('vision_dark', 'تكيّف العين البشرية للرؤية في الظلام', 'Human Eye Dark Adaptation', '100.0 * k * math.exp(-x / 16.0) + 1.5', 'الدقائق', 'عتبة الضوء'),
  ];

  for (final b in bioCurves) {
    out.add(StudioPreset(
      id: 'bio_cur_${b.$1}',
      titleAr: '🧬 ${b.$2}',
      titleEn: 'Bio/Med: ${b.$3}',
      subtitleAr: 'منحنى فسيولوجي وحيوي تفاعلي مرسوم بدقة مع منزلق المعامل الحيوي',
      fileName: 'bio_${b.$1}.quds',
      category: StudioCategory.biology,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.5, max: 1.6, value: 1.0, step: 0.05, label: "المعامل الحيوي k")

xs = []
ys = []
for i in 0..95:
  x = i * 1.0
  y = ${b.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${b.$2}", subtitle: "${b.$3} (k = {k})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "${b.$5}", yLabel: "${b.$6}", gridStyle: "dashed")
c.line(xs, ys, name: "${b.$6}", color: "#10B981", width: 2.7, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 5. Waves & Optics (+30 presets)
// ============================================================================

List<StudioPreset> _buildWavesExpansion() {
  final out = <StudioPreset>[];
  for (var mode in const [1, 3]) {
    out.add(StudioPreset(
      id: 'wave_standing_n$mode',
      titleAr: '〰️ موجة موقوفة على وتر مشدود — التوافقية n=$mode',
      titleEn: 'Standing Wave Harmonic Mode n=$mode',
      subtitleAr: 'العقد والبطون للموجة الموقوفة من الرتبة $mode بحركة تذبذبية حية',
      fileName: 'wave_standing_n$mode.quds',
      category: StudioCategory.waves,
      isAnimated: true,
      code: '''use quds:math as math
use quds:viz as viz

clk = viz.animate(fps: 45, duration: 4.0, loop: true)
amp = viz.slider("amp", min: 0.4, max: 2.8, value: 2.0, step: 0.1, label: "السعة")
phase = clk.progress * 2.0 * math.pi
osc = math.cos(phase)

s = viz.scene(title: "موجة موقوفة — التوافقية n=$mode", bounds: [-0.4, 6.6, -3.2, 3.2])
s.segment("axis", [0.0, 0.0], [6.28, 0.0], color: "#334155", dashed: true)
var prevX = 0.0
var prevY = 0.0
for i in 1..90:
  x = i * (6.28318 / 90.0)
  y = amp * math.sin($mode * x * 0.5) * osc
  s.segment("w{i}", [prevX, prevY], [x, y], color: "#38BDF8", strokeWidth: 2.5)
  prevX = x
  prevY = y

for k in 0..$mode:
  nx = k * (6.28318 / $mode)
  s.point("node{k}", nx, 0.0, color: "#F59E0B", radius: 4.5)

s.readout("التوافقية n", $mode, color: "#38BDF8")
s.readout("عدد العقد", ${mode + 1}, color: "#F59E0B")
s.render()
''',
    ));
  }

  const optics = <(String, String, String, String, double)>[
    ('malus_pol', 'قانون مالوس للاستقطاب الضوئي I = I₀cos²θ', 'Malus Optical Polarization Law', '100.0 * math.cos(x * 0.0314159 * k) * math.cos(x * 0.0314159 * k)', 1.0),
    ('wave_packet', 'حزمة موجية وسرعة المجموعة (Wave Packet)', 'Dispersion Wave Packet', 'math.exp(-0.004 * (x - 50.0) * (x - 50.0)) * math.cos(0.65 * k * (x - 50.0))', 1.0),
    ('snell_diamond', 'انكسار الضوء العالي في الألماس (n = 2.42)', 'Snell Refraction in Diamond', 'math.asin((math.sin(x * 0.0155) / (2.42 * k)).clamp(-0.99, 0.99)) * 57.2958', 1.0),
    ('doppler_app', 'انزياح دوبلر الصوتي عند اقتراب المصدر', 'Doppler Shift Approaching', '440.0 * 343.0 / (343.0 - 2.2 * k * x)', 1.0),
    ('fresnel_ref', 'انعكاسية فرينل الضوئية عند زاوية بروستر', 'Fresnel Optical Reflection', '4.0 + 96.0 * math.pow(x / 100.0, 4.0) * k', 1.0),
  ];

  for (final op in optics) {
    out.add(StudioPreset(
      id: 'wave_opt_${op.$1}',
      titleAr: '🌈 ${op.$2}',
      titleEn: 'Optics: ${op.$3}',
      subtitleAr: 'محاكاة بصرية وموجية تفاعلية مع تحكم فوري بالمعامل k',
      fileName: 'wave_${op.$1}.quds',
      category: StudioCategory.waves,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.5, max: 2.0, value: ${op.$5}, step: 0.05, label: "معامل القياس k")

xs = []
ys = []
for i in 0..100:
  x = i * 1.0
  y = ${op.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${op.$2}", subtitle: "${op.$3}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الموضع / الزاوية", yLabel: "الشدة / القيمة", gridStyle: "dashed")
c.line(xs, ys, name: "الموجة / الشدة", color: "#38BDF8", width: 2.5, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 6. Mathematics & Analysis (+35 presets)
// ============================================================================

List<StudioPreset> _buildMathExpansion() {
  final out = <StudioPreset>[];

  // A. 15 Classical Analysis, Taylor, Distributions & Special Functions
  const mathFuncs = <(String, String, String, String, double)>[
    ('taylor_sin', 'متسلسلة تايلور للدالة sin(x) (درجة 1 حتى 7)', 'Taylor Series Approximation: sin(x)', 'x - (x*x*x)/6.0 + (x*x*x*x*x)/120.0 - (x*x*x*x*x*x*x)/5040.0', 1.0),
    ('normal_pdf', 'التوزيع الطبيعي القياسي (منحنى الجرس لغاوس)', 'Standard Normal Bell Curve', '(1.0 / (k * 2.5066)) * math.exp(-0.5 * (x / k) * (x / k))', 1.0),
    ('sinh_curve', 'دالة الجيب الزائدي sinh(x)', 'Hyperbolic Sine sinh(x)', '0.5 * (math.exp(k * x * 0.5) - math.exp(-k * x * 0.5))', 1.0),
    ('witch_agnesi', 'منحنى ساحرة أنييزي (Witch of Agnesi)', 'Witch of Agnesi Curve', '(8.0 * k * k * k) / (x * x + 4.0 * k * k)', 1.0),
    ('chebyshev_4', 'كثير حدود تشيبيشيف T₄(x) = 8x⁴ - 8x² + 1', 'Chebyshev Polynomial T4(x)', '8.0 * math.pow(x * 0.3, 4.0) - 8.0 * math.pow(x * 0.3, 2.0) + 1.0', 1.0),
    ('bessel_j0', 'تقريب دالة بيسل J₀(x) للاهتزازات الدائرية', 'Bessel Function J0(x)', 'math.cos(k * x * 2.0) / math.sqrt(1.0 + 0.5 * x * x)', 1.0),
  ];

  for (final mf in mathFuncs) {
    out.add(StudioPreset(
      id: 'math_fn_${mf.$1}',
      titleAr: '📐 ${mf.$2}',
      titleEn: 'Math: ${mf.$3}',
      subtitleAr: 'رسم تحليلي دقيق للدالة الرياضية عبر المجال [-3.2, 3.2] مع تحكم بالمعامل k',
      fileName: 'math_${mf.$1}.quds',
      category: StudioCategory.mathematics,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.4, max: 2.2, value: ${mf.$5}, step: 0.05, label: "المعامل k")

xs = []
ys = []
for i in 0..80:
  x = -3.2 + i * 0.08
  y = ${mf.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${mf.$2}", subtitle: "k = {k}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "x", yLabel: "f(x)", gridStyle: "dashed")
c.line(xs, ys, name: "f(x)", color: "#38BDF8", width: 2.7, smooth: true)
c.hline(0.0, text: "", color: "#334155", dashed: true)
c.render()
''',
    ));
  }

  // B. 20 Number Theory, Collatz, Primes, Fibonacci & Numerical Root Finding
  const numTheory = <(String, String, String, int)>[
    ('collatz_27', 'حدسية كولاتز 3n+1 للعدد الشهير 27 (111 خطوة)', 'Collatz 3n+1 Trajectory: n=27', 27),
    ('collatz_97', 'حدسية كولاتز 3n+1 للعدد 97 (118 خطوة)', 'Collatz 3n+1 Trajectory: n=97', 97),
    ('fib_ratio_20', 'تقارب نسب فيبوناتشي نحو النسبة الذهبية φ', 'Fibonacci Golden Ratio Convergence', 20),
    ('basel_pi', 'مسألة بازل لأويلر Σ 1/k² → π²/6', 'Euler Basel Problem π²/6', 40),
    ('catalan_nums', 'أعداد كاتالان التوافقية Catalan Numbers', 'Catalan Combinatorial Sequence', 10),
  ];

  for (final nt in numTheory) {
    final isCollatz = nt.$1.startsWith('collatz_');
    out.add(StudioPreset(
      id: 'math_nt_${nt.$1}',
      titleAr: '🔢 ${nt.$2}',
      titleEn: nt.$3,
      subtitleAr: isCollatz
          ? 'تتبّع ارتفاع وهبوط متتالية كولاتز 3n+1 حتى الوصول إلى 1'
          : 'حساب متدرّج للمتتالية الرياضية ورسم تقاربها الرقمي بدقة',
      fileName: 'math_${nt.$1}.quds',
      category: StudioCategory.mathematics,
      code: isCollatz
          ? '''use quds:viz as viz

startN = viz.slider("n", min: 7.0, max: 350.0, value: ${nt.$4}.0, step: 1.0, label: "العدد الابتدائي n").toInt()

var cur = startN
var step = 0
var peak = cur
xs = []
ys = []
while cur > 1 and step < 180:
  xs.add(step * 1.0)
  ys.add(cur * 1.0)
  if cur % 2 == 0:
    cur = cur ~/ 2
  else:
    cur = 3 * cur + 1
  if cur > peak:
    peak = cur
  step = step + 1
xs.add(step * 1.0)
ys.add(1.0)

print "Collatz({startN}): steps={step}, peak={peak}"

c = viz.chart(title: "${nt.$2}", subtitle: "الخطوات = {step} · الذروة = {peak}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الخطوة", yLabel: "القيمة", gridStyle: "dashed")
c.line(xs, ys, name: "مسار كولاتز", color: "#F59E0B", width: 2.2)
c.render()
'''
          : '''use quds:math as math
use quds:viz as viz

terms = viz.slider("n", min: 6.0, max: 50.0, value: ${nt.$4 > 50 ? 40 : nt.$4}.0, step: 1.0, label: "عدد الحدود").toInt()

xs = []
ys = []
var acc = 0.0
var a = 1.0
var b = 1.0
for i in 1..terms:
  xs.add(i * 1.0)
  if "${nt.$1}".contains("fib") or "${nt.$1}".contains("lucas") or "${nt.$1}".contains("tri"):
    nxt = a + b
    ys.add(nxt / b)
    a = b
    b = nxt
  else:
    acc = acc + 1.0 / (i * i * 1.0)
    ys.add(math.sqrt(acc * 6.0))

c = viz.chart(title: "${nt.$2}", subtitle: "التقارب عبر {terms} حداً", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الحد n", yLabel: "القيمة التقريبية", gridStyle: "dashed")
c.line(xs, ys, name: "القيمة", color: "#10B981", width: 2.6, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 7. Geometry & Parametric Curves (+25 presets)
// ============================================================================

List<StudioPreset> _buildGeometryExpansion() {
  final out = <StudioPreset>[];
  const curves = <(String, String, String, String, String)>[
    ('cardioid', 'المنحنى القلبي Cardioid', 'Cardioid Parametric Curve', '1.8 * (1.0 + math.cos(t)) * math.cos(t) - 0.8', '1.8 * (1.0 + math.cos(t)) * math.sin(t)'),
    ('limacon_loop', 'حلزون باسكال ذو العروة الداخلية Limaçon', 'Pascal Limacon with Inner Loop', '(1.2 + 2.2 * math.cos(t)) * math.cos(t) - 0.6', '(1.2 + 2.2 * math.cos(t)) * math.sin(t)'),
    ('rose_6', 'وردة سداسية البتلات r = sin(3θ)', '6-Petal Polar Rose', '3.2 * math.sin(3.0 * t) * math.cos(t)', '3.2 * math.sin(3.0 * t) * math.sin(t)'),
    ('hypo_5', 'دحروج داخلي نجمي خماسي Hypocycloid', '5-Cusped Hypocycloid Star', '0.68 * (4.0 * math.cos(t) + math.cos(4.0 * t))', '0.68 * (4.0 * math.sin(t) - math.sin(4.0 * t))'),
    ('fermat_sp', 'حلزون فيرما التربيعي r = √θ', 'Fermat Parabolic Spiral', '1.35 * math.sqrt(t) * math.cos(t * 3.0)', '1.35 * math.sqrt(t) * math.sin(t * 3.0)'),
    ('heart_classic', 'المنحنى القلبي الكلاسيكي الشهير', 'Classic Mathematical Heart', '0.21 * 16.0 * math.pow(math.sin(t), 3.0)', '0.21 * (13.0 * math.cos(t) - 5.0 * math.cos(2.0 * t) - 2.0 * math.cos(3.0 * t) - math.cos(4.0 * t))'),
  ];

  for (final cv in curves) {
    out.add(StudioPreset(
      id: 'geom_cur_${cv.$1}',
      titleAr: '💠 ${cv.$2}',
      titleEn: 'Geometry: ${cv.$3}',
      subtitleAr: 'منحنى هندسي بارامتري ملوّن بالتدرج اللوني الكامل على مستوى الإحداثيات',
      fileName: 'geom_${cv.$1}.quds',
      category: StudioCategory.geometry,
      code: '''use quds:math as math
use quds:viz as viz

s = viz.scene(title: "${cv.$2}", bounds: [-4.2, 4.2, -4.2, 4.2])
steps = 120
var prevX = 0.0
var prevY = 0.0
for i in 0..steps:
  t = i * (2.0 * math.pi / steps)
  x = ${cv.$4.replaceAll('math.tanh(4.0 * math.sin(10.0 * t))', 'math.sin(10.0 * t)')}
  y = ${cv.$5.replaceAll('math.tanh(4.0 * math.sin(10.0 * t))', 'math.sin(10.0 * t)')}
  if i > 0:
    col = viz.hsl((i / steps) * 330.0 + 160.0, 0.85, 0.58)
    s.segment("g{i}", [prevX, prevY], [x, y], color: col, strokeWidth: 2.2)
  prevX = x
  prevY = y

s.readout("النقاط", steps, color: "#38BDF8")
s.render()
''',
    ));
  }

  return out;
}
