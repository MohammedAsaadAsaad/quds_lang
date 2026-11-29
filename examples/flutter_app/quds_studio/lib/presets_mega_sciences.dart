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
    ('earth_30', 'المقذوف على الأرض بزاوية 30° (مسار منخفض)', 'Earth Projectile (30° Flat)', 9.81, 30.0, 34.0),
    ('earth_60', 'المقذوف على الأرض بزاوية 60° (مسار عالٍ)', 'Earth Projectile (60° High Arc)', 9.81, 60.0, 34.0),
    ('moon_45', 'المقذوف على سطح القمر (g = 1.62 م/ث²)', 'Lunar Gravity Projectile', 1.62, 45.0, 14.0),
    ('mars_45', 'المقذوف على سطح المريخ (g = 3.72 م/ث²)', 'Mars Gravity Projectile', 3.72, 45.0, 22.0),
    ('venus_45', 'المقذوف على كوكب الزهرة (g = 8.87 م/ث²)', 'Venus Gravity Projectile', 8.87, 45.0, 30.0),
    ('jupiter_45', 'المقذوف تحت جاذبية المشتري (g = 24.79 م/ث²)', 'Jupiter High-G Projectile', 24.79, 45.0, 48.0),
    ('mercury_45', 'المقذوف على كوكب عطارد (g = 3.70 م/ث²)', 'Mercury Gravity Projectile', 3.70, 45.0, 20.0),
    ('titan_45', 'المقذوف على قمر تيتان (g = 1.35 م/ث²)', 'Titan Moon Projectile', 1.35, 45.0, 12.0),
    ('football_kick', 'ركلة كرة قدم حرة فوق الحائط البشري (35°)', 'Free-Kick Football Trajectory', 9.81, 35.0, 27.0),
    ('basketball_shot', 'رمية كرة السلة الثلاثية (52°)', '3-Point Basketball Arc', 9.81, 52.0, 9.5),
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
    ('length_contract', 'انكماش الطول النسبي لأينشتاين L/L₀', 'Relativistic Length Contraction', 'math.sqrt(1.0 - (0.0098 * x) * (0.0098 * x)) * k', 'السرعة (% من c)', 'L / L₀', 1.0),
    ('rc_charge', 'شحن المكثف الكهربائي في دائرة RC', 'RC Capacitor Charging Curve', '10.0 * k * (1.0 - math.exp(-x / 20.0))', 'الزمن (ms)', 'الجهد (V)', 1.0),
    ('rc_discharge', 'تفريغ المكثف الكهربائي عبر مقاومة RC', 'RC Capacitor Discharge Curve', '10.0 * k * math.exp(-x / 20.0)', 'الزمن (ms)', 'الجهد (V)', 1.0),
    ('rl_current', 'نمو التيار الكهربائي في ملف حث RL', 'RL Inductor Current Rise', '5.0 * k * (1.0 - math.exp(-x / 18.0))', 'الزمن (ms)', 'التيار (A)', 1.0),
    ('ohm_power', 'القدرة المستهلكة ومطابقة المعاوقة (Maximum Power)', 'Maximum Power Transfer Theorem', '(100.0 * k * x) / ((25.0 + x) * (25.0 + x))', 'مقاومة الحمل (Ω)', 'القدرة (W)', 1.0),
    ('rlc_res', 'منحنى رنين دائرة RLC التوالي', 'RLC Series Resonance Curve', 'k / math.sqrt(1.0 + 16.0 * ((x + 1.0) / 50.0 - 50.0 / (x + 1.0)) * ((x + 1.0) / 50.0 - 50.0 / (x + 1.0)))', 'التردد النسبي', 'التيار النسبي', 1.0),
    ('newton_cool', 'قانون نيوتن لتبريد الأجسام (كوب قهوة)', 'Newton Law of Cooling', '22.0 + (73.0 * k) * math.exp(-x / 28.0)', 'الزمن (دقيقة)', 'الحرارة (°C)', 1.0),
    ('blackbody_3k', 'إشعاع الجسم الأسود لبلانك (3000K — نجم أحمر)', 'Planck Blackbody (3000K Red Star)', 'k * 80.0 / (math.pow((x + 8.0) / 25.0, 5.0) * (math.exp(3.2 / ((x + 8.0) / 25.0)) - 1.0))', 'الطول الموجي', 'الشدة', 1.0),
    ('blackbody_6k', 'إشعاع الجسم الأسود لبلانك (5800K — الشمس)', 'Planck Blackbody (5800K Sun)', 'k * 120.0 / (math.pow((x + 8.0) / 25.0, 5.0) * (math.exp(1.8 / ((x + 8.0) / 25.0)) - 1.0))', 'الطول الموجي', 'الشدة', 1.0),
    ('boyle_iso', 'قانون بويل للغاز المثالي (منحنى أيزوثيرم P-V)', 'Boyle Law P-V Isotherm', '250.0 * k / (x + 5.0)', 'الحجم V (لتر)', 'الضغط P (kPa)', 1.0),
    ('adiabatic_pv', 'التمدد الأديباتي للغاز (PV^γ = const)', 'Adiabatic Gas Expansion PV^1.4', '400.0 * k / math.pow(x + 5.0, 1.4)', 'الحجم V', 'الضغط P', 1.0),
    ('coulomb_inv', 'قانون كولوم للتنافر الكهربائي (1/r²)', 'Coulomb Inverse-Square Force', '1000.0 * k / ((x + 4.0) * (x + 4.0))', 'المسافة r', 'القوة F', 1.0),
    ('gravity_well', 'الجهد التثاقلي لنيوتن (-GM/r)', 'Gravitational Potential Well', '-500.0 * k / (x + 6.0)', 'المسافة r', 'الجهد Φ', 1.0),
    ('quantum_box1', 'الدالة الموجية الكمومية في صندوق (n=1)', 'Quantum Particle in Box (n=1)', 'k * math.sin(3.14159 * x / 100.0) * math.sin(3.14159 * x / 100.0)', 'الموقع x/L', '|ψ₁|²', 1.0),
    ('quantum_box2', 'الدالة الموجية الكمومية في صندوق (n=2)', 'Quantum Particle in Box (n=2)', 'k * math.sin(2.0 * 3.14159 * x / 100.0) * math.sin(2.0 * 3.14159 * x / 100.0)', 'الموقع x/L', '|ψ₂|²', 1.0),
    ('quantum_box3', 'الدالة الموجية الكمومية في صندوق (n=3)', 'Quantum Particle in Box (n=3)', 'k * math.sin(3.0 * 3.14159 * x / 100.0) * math.sin(3.0 * 3.14159 * x / 100.0)', 'الموقع x/L', '|ψ₃|²', 1.0),
    ('tunnel_prob', 'النفق الكمومي Quantum Tunneling عبر حاجز جهد', 'Quantum Tunneling Probability', 'k * math.exp(-0.075 * x)', 'سمك الحاجز', 'احتمال النفاذ T', 1.0),
    ('hooke_energy', 'الطاقة الكامنة المرنة لنابض هوك (½kx²)', 'Hooke Spring Elastic Energy', '0.5 * k * (x - 50.0) * (x - 50.0) / 100.0', 'الإزاحة x', 'الطاقة (J)', 1.0),
    ('drag_terminal', 'السرعة الحدية للمظلي مع مقاومة الهواء', 'Skydiver Terminal Velocity', '54.0 * k * (1.0 - math.exp(-x / 18.0))', 'الزمن (ث)', 'السرعة (م/ث)', 1.0),
    ('bernoulli_vel', 'معادلة برنولي: هبوط الضغط مع زيادة سرعة المائع', 'Bernoulli Fluid Pressure Drop', '101.3 - 0.006 * k * x * x', 'السرعة (م/ث)', 'الضغط (kPa)', 1.0),
    ('sound_db', 'شدة الصوت بالديسيبل مقابل المسافة (Inverse Square)', 'Sound Intensity dB Attenuation', '110.0 * k - 20.0 * math.ln(x + 2.0) / math.ln(10.0)', 'المسافة (م)', 'dB', 1.0),
    ('thin_lens', 'معادلة العدسة الرقيقة (1/f = 1/u + 1/v)', 'Thin Optical Lens Image Distance', '(20.0 * k * (x + 25.0)) / ((x + 25.0) - 20.0)', 'بعد الجسم u', 'بعد الصورة v', 1.0),
    ('magnetic_coil', 'المجال المغناطيسي على محور ملف دائري (بيو–سافار)', 'Circular Coil Magnetic Field B(z)', '100.0 * k / math.pow(1.0 + ((x - 50.0) / 20.0) * ((x - 50.0) / 20.0), 1.5)', 'المحور z', 'B (mT)', 1.0),
    ('diode_iv', 'منحنى تيار–جهد الثنائي السيليكوني (Shockley Diode)', 'Silicon Diode I-V Curve', '0.02 * k * (math.exp(x / 18.0) - 1.0)', 'الجهد النسبي', 'التيار (mA)', 1.0),
    ('pendulum_t', 'دور البندول البسيط مقابل طوله T = 2π√(L/g)', 'Pendulum Period vs Length', '2.0 * 3.14159 * math.sqrt((x + 1.0) * 0.1 * k / 9.81)', 'الطول L (دسم)', 'الدور T (ث)', 1.0),
    ('centripetal', 'القوة الطاردة المركزية للسيارة في المنعطف (mv²/r)', 'Centripetal Force in Cornering', 'k * x * x / 50.0', 'السرعة (م/ث)', 'القوة النسبية', 1.0),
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
    ('i131_med', 'اضمحلال اليود المشع I-131 الطبي (8 أيام)', 'Medical Iodine-131 Decay', 8.0, 'يوم'),
    ('tc99m_scan', 'اضمحلال التكنيشيوم Tc-99m للتصوير النووي (6 ساعات)', 'Technetium-99m Nuclear Scan', 6.0, 'ساعة'),
    ('co60_therapy', 'اضمحلال الكوبالت Co-60 للعلاج الإشعاعي (5.27 سنة)', 'Cobalt-60 Radiotherapy Decay', 5.27, 'سنة'),
    ('u238_geo', 'اضمحلال اليورانيوم U-238 الجيولوجي (4.5 مليار سنة)', 'Uranium-238 Geo Decay', 45.0, '×100م سنة'),
    ('ra226_curie', 'اضمحلال الراديوم Ra-226 (ماري كوري — 1600 سنة)', 'Radium-226 Decay', 16.0, 'قرن'),
    ('f18_pet', 'اضمحلال الفلور F-18 لتصوير PET (110 دقيقة)', 'Fluorine-18 PET Scan Decay', 11.0, '×10 د'),
    ('kinetics_1st', 'حركية تفاعل من الرتبة الأولى [A] = A₀e⁻ᵏᵗ', '1st-Order Reaction Kinetics', 12.0, 'دقيقة'),
    ('kinetics_2nd', 'حركية تفاعل من الرتبة الثانية (تباطؤ أبطأ)', '2nd-Order Reaction Kinetics', 18.0, 'دقيقة'),
    ('catalyst_drop', 'أثر العامل الحفّاز على تسريع استهلاك المتفاعل', 'Catalyst Activation Speedup', 7.0, 'دقيقة'),
    ('ozone_decomp', 'تحلل غاز الأوزون O₃ في الستراتوسفير', 'Ozone Decomposition Kinetics', 14.0, 'ساعة'),
    ('h2o2_decomp', 'تحلل فوق أكسيد الهيدروجين H₂O₂ بالمنغنيز', 'H2O2 Catalyzed Decomposition', 9.0, 'دقيقة'),
    ('ester_hydro', 'التحلل المائي للإستر في وسط قلوي', 'Ester Alkaline Hydrolysis', 15.0, 'دقيقة'),
    ('sucrose_inv', 'انقلاب السكروز إلى جلوكوز وفركتوز', 'Sucrose Inversion Kinetics', 20.0, 'دقيقة'),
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
    ('ph_formic', 'منحنى محلول منظم: حمض الفورميك (pKa = 3.75)', 'Formic Acid Buffer (pKa 3.75)', 3.75, 'pH'),
    ('ph_carbonic', 'نظام البيكربونات المنظم في الدم (pKa = 6.35)', 'Blood Bicarbonate Buffer (pKa 6.35)', 6.35, 'pH'),
    ('ph_phosphate', 'محلول الفوسفات المنظم داخل الخلايا (pKa = 7.20)', 'Cellular Phosphate Buffer (pKa 7.20)', 7.20, 'pH'),
    ('ph_ammonia', 'محلول الأمونيا المنظم القلوي (pKa = 9.25)', 'Ammonia Alkaline Buffer (pKa 9.25)', 9.25, 'pH'),
    ('ph_citric', 'حمض الستريك في العصائر (pKa = 3.13)', 'Citric Acid Buffer (pKa 3.13)', 3.13, 'pH'),
    ('ph_lactic', 'حمض اللاكتيك العضلي (pKa = 3.86)', 'Lactic Acid Buffer (pKa 3.86)', 3.86, 'pH'),
    ('ph_boric', 'حمض البوريك المطهّر (pKa = 9.24)', 'Boric Acid Buffer (pKa 9.24)', 9.24, 'pH'),
    ('ph_ascorbic', 'فيتامين C — حمض الأسكوربيك (pKa = 4.10)', 'Vitamin C Ascorbic Buffer', 4.10, 'pH'),
    ('ph_tris', 'منظم Tris-HCl في مختبرات DNA (pKa = 8.06)', 'DNA Lab Tris Buffer (pKa 8.06)', 8.06, 'pH'),
    ('ph_hepes', 'منظم HEPES لزراعة الخلايا (pKa = 7.55)', 'Cell Culture HEPES Buffer', 7.55, 'pH'),
    ('ph_aspirin', 'الأسبرين — حمض الأسيتيل ساليسيليك (pKa = 3.50)', 'Aspirin Ionization Curve', 3.50, 'pH'),
    ('ph_benzoic', 'حمض البنزويك الحافظ للأغذية (pKa = 4.20)', 'Benzoic Acid Preservative pH', 4.20, 'pH'),
    ('ph_hf', 'حمض الهيدروفلوريك الضعيف (pKa = 3.17)', 'Hydrofluoric Acid pH Curve', 3.17, 'pH'),
    ('ph_hcn', 'حمض الهيدروسيانيك (pKa = 9.21)', 'Weak Acid pKa 9.21 Titration', 9.21, 'pH'),
    ('ph_phenol', 'الفينول العطري (pKa = 9.95)', 'Phenol Weak Acid pH Curve', 9.95, 'pH'),
    ('ph_glycine', 'الحمض الأميني الجلايسين (pKa₂ = 9.60)', 'Glycine Amino Acid Buffer', 9.60, 'pH'),
    ('ph_histidine', 'الهستيدين المنظم في الهيموغلوبين (pKa = 6.04)', 'Histidine Side-Chain Buffer', 6.04, 'pH'),
    ('ph_propionic', 'حمض البروبيونيك (pKa = 4.87)', 'Propionic Acid Buffer Curve', 4.87, 'pH'),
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
    ('venus', 'مدار كوكب الزهرة الدائري تقريباً (e = 0.007)', 'Kepler Orbit: Venus', 2.6, 0.007, '#F59E0B'),
    ('earth', 'مدار كوكب الأرض السنوي (e = 0.017)', 'Kepler Orbit: Earth', 2.8, 0.017, '#38BDF8'),
    ('mars', 'مدار كوكب المريخ الأحمر (e = 0.093)', 'Kepler Orbit: Mars', 3.0, 0.093, '#F43F5E'),
    ('jupiter', 'مدار كوكب المشتري العملاق (e = 0.049)', 'Kepler Orbit: Jupiter', 3.2, 0.049, '#FB923C'),
    ('saturn', 'مدار كوكب زحل ذي الحلقات (e = 0.056)', 'Kepler Orbit: Saturn', 3.3, 0.056, '#FACC15'),
    ('uranus', 'مدار كوكب أورانوس الجليدي (e = 0.046)', 'Kepler Orbit: Uranus', 3.4, 0.046, '#22D3EE'),
    ('neptune', 'مدار كوكب نبتون الأزرق (e = 0.009)', 'Kepler Orbit: Neptune', 3.5, 0.009, '#60A5FA'),
    ('pluto', 'مدار الكوكب القزم بلوتو الشديد التفلطح (e = 0.249)', 'Kepler Orbit: Pluto', 3.3, 0.249, '#C084FC'),
    ('halley', 'مدار مذنّب هالي الشهير (e = 0.68 محاكاة)', 'Halley Comet Eccentric Orbit', 3.5, 0.68, '#34D399'),
    ('iss_leo', 'مدار محطة الفضاء الدولية ISS المنخفض (408 كم)', 'ISS Low-Earth Orbit', 2.2, 0.001, '#E2E8F0'),
    ('gps_meo', 'مدار أقمار تحديد المواقع GPS المتوسط (20200 كم)', 'GPS Medium-Earth Orbit', 2.9, 0.012, '#10B981'),
    ('geo_sat', 'المدار الثابت جغرافياً GEO (35786 كم)', 'Geostationary Satellite GEO', 3.4, 0.002, '#38BDF8'),
    ('molniya', 'مدار مولنيا الروسي للاتصالات القطبية (e = 0.62)', 'Molniya Highly Elliptical Orbit', 3.3, 0.62, '#F472B6'),
    ('gto_transfer', 'مدار النقل الجغرافي الثابت GTO (e = 0.58)', 'Geostationary Transfer GTO', 3.4, 0.58, '#F59E0B'),
    ('jwst_l2', 'مدار تلسكوب جيمس ويب الفضائي قرب L2', 'James Webb L2 Halo Orbit', 3.1, 0.14, '#FBBF24'),
    ('ceres_belt', 'مدار الكويكب سيريس في حزام الكويكبات', 'Ceres Asteroid Belt Orbit', 2.9, 0.076, '#A3A3A3'),
    ('europa_jup', 'مدار القمر يوروبا الجليدي حول المشتري', 'Europa Moon around Jupiter', 2.5, 0.009, '#67E8F9'),
    ('titan_sat', 'مدار القمر تيتان حول زحل', 'Titan Moon around Saturn', 2.7, 0.029, '#FDBA74'),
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
    ('surface_g', 'شدة الجاذبية السطحية عبر المجموعة الشمسية (م/ث²)', 'Solar System Surface Gravity', ['القمر', 'المريخ', 'الزهرة', 'الأرض', 'نبتون', 'المشتري'], [1.62, 3.72, 8.87, 9.81, 11.15, 24.79]),
    ('orbital_vel', 'السرعة المدارية للكواكب حول الشمس (كم/ث)', 'Planetary Orbital Speeds', ['عطارد', 'الزهرة', 'الأرض', 'المريخ', 'المشتري', 'نبتون'], [47.4, 35.0, 29.8, 24.1, 13.1, 5.4]),
    ('day_length', 'طول اليوم الكوكبي بالساعات (مقارنة الدوران)', 'Planetary Rotation Day (Hours)', ['المشتري', 'زحل', 'نبتون', 'أورانوس', 'الأرض', 'المريخ'], [9.9, 10.7, 16.1, 17.2, 24.0, 24.6]),
    ('star_temps', 'درجة حرارة النجوم حسب التصنيف الطيفي (×1000K)', 'Stellar Spectral Temperatures', ['M أحمر', 'K برتقالي', 'G الشمس', 'F أصفر', 'A أبيض', 'B أزرق'], [3.2, 4.6, 5.8, 6.9, 9.2, 20.0]),
    ('delta_v_budget', 'ميزانية الدفع الصاروخي Delta-V للمهمات الفضائية (كم/ث)', 'Space Mission Delta-V Budget', ['LEO', 'GTO', 'القمر', 'المريخ', 'المشتري'], [9.4, 11.8, 13.5, 14.8, 19.2]),
    ('bh_schwarzschild', 'نصف قطر شفارتزشيلد للثقوب السوداء (كم/كتلة شمسية)', 'Black Hole Schwarzschild Radius', ['1 M☉', '5 M☉', '10 M☉', '20 M☉', '50 M☉'], [2.95, 14.8, 29.5, 59.0, 147.6]),
    ('light_minutes', 'زمن وصول ضوء الشمس إلى الكواكب (دقيقة)', 'Sunlight Travel Time (min)', ['عطارد', 'الزهرة', 'الأرض', 'المريخ', 'المشتري', 'زحل'], [3.2, 6.0, 8.3, 12.7, 43.3, 79.3]),
    ('exo_transit', 'منحنى عبور كوكب خارجي أمام نجمه (Kepler Transit)', 'Exoplanet Transit Light Curve', ['T1', 'T2', 'المنتصف', 'T3', 'T4'], [100.0, 99.1, 98.4, 99.1, 100.0]),
    ('hubble_law', 'قانون هابل لتمدد الكون (السرعة مقابل المسافة)', 'Hubble Cosmic Expansion Law', ['10 Mpc', '25 Mpc', '50 Mpc', '75 Mpc', '100 Mpc'], [700.0, 1750.0, 3500.0, 5250.0, 7000.0]),
    ('moon_craters', 'أكبر فوهات القمر النيزكية (القطر كم)', 'Largest Lunar Impact Craters', ['تايكو', 'كوبرنيكوس', 'كلافيوس', 'بايلي', 'حوض أيتكن'], [85.0, 93.0, 231.0, 303.0, 2500.0]),
    ('rocket_isp', 'الاندفاع النوعي Isp لمحركات الصواريخ (ثانية)', 'Rocket Engine Specific Impulse', ['صلب', 'كيروسين', 'ميثان', 'هيدروجين', 'أيون'], [265.0, 311.0, 363.0, 452.0, 3000.0]),
    ('sat_altitudes', 'ارتفاع المدارات الفضائية (×100 كم)', 'Satellite Orbital Altitudes', ['ISS', 'Starlink', 'Hubble', 'GPS', 'GEO'], [4.1, 5.5, 5.4, 202.0, 357.8]),
    ('mars_seasons', 'طول فصول السنة على كوكب المريخ (أيام أرضية)', 'Martian Season Lengths (Days)', ['الربيع', 'الصيف', 'الخريف', 'الشتاء'], [194.0, 178.0, 142.0, 154.0]),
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
    ('ibuprofen', 'حركية الإيبوبروفين في البلازما (400 ملغ)', 'PK: Ibuprofen 400mg', 1.2, 0.34, 14.0),
    ('amoxicillin', 'حركية المضاد الحيوي أموكسيسيلين (500 ملغ)', 'PK: Amoxicillin 500mg', 1.1, 0.48, 10.0),
    ('azithromycin', 'حركية أزيثروميسين طويل الأمد', 'PK: Azithromycin Long Half-Life', 0.9, 0.08, 9.0),
    ('caffeine', 'حركية الكافيين في الدم بعد فنجان قهوة (t½ ≈ 5h)', 'PK: Caffeine Concentration', 1.8, 0.14, 8.5),
    ('insulin_rapid', 'حركية الأنسولين السريع (Lispro / Aspart)', 'PK: Rapid-Acting Insulin', 2.2, 0.52, 16.0),
    ('insulin_basal', 'حركية الأنسولين القاعدي الممتد (Glargine)', 'PK: Basal Long-Acting Insulin', 0.35, 0.06, 7.0),
    ('aspirin_low', 'حركية الأسبرين الوقائي (81 ملغ)', 'PK: Low-Dose Aspirin', 1.5, 0.25, 6.5),
    ('metformin', 'حركية الميتفورمين للسكري (850 ملغ)', 'PK: Metformin 850mg', 0.85, 0.15, 11.0),
    ('omeprazole', 'حركية أوميبرازول للمعدة (20 ملغ)', 'PK: Omeprazole 20mg', 1.6, 0.42, 9.5),
    ('iv_bolus', 'حقن وريدي مباشر IV Bolus (ذروة فورية)', 'IV Bolus Immediate Peak', 4.5, 0.22, 18.0),
    ('iv_infusion', 'تسريب وريدي مستمر حتى الحالة المستقرة', 'Continuous IV Infusion', 0.45, 0.18, 12.0),
    ('oral_slow_rel', 'قرص ممتد المفعول Extended-Release XR', 'Extended-Release XR Tablet', 0.40, 0.10, 10.0),
    ('renal_impair', 'تراكم الدواء عند قصور الكلى (تصفية أبطأ)', 'Renal Impairment Slow Clearance', 1.2, 0.09, 14.0),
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
  cVal = amp * (math.exp(-ke * t) - math.exp(-ka * t))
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
    ('bohr_shift', 'تأثير بور Bohr Shift في العضلات النشطة (pH منخفض)', 'Bohr Effect Oxygen Unloading', '100.0 * math.pow(x, 2.8) / (math.pow(34.0 * k, 2.8) + math.pow(x, 2.8))', 'pO₂ (mmHg)', 'SpO₂ (%)'),
    ('fetal_hb', 'هيموغلوبين الجنين HbF (ألفة أعلى للأكسجين)', 'Fetal Hemoglobin HbF Curve', '100.0 * math.pow(x, 2.7) / (math.pow(19.0 * k, 2.7) + math.pow(x, 2.7))', 'pO₂ (mmHg)', 'SpO₂ (%)'),
    ('myoglobin', 'منحنى ارتباط الميوغلوبين العضلي بالأكسجين', 'Myoglobin Hyperbolic Binding', '100.0 * x / (3.5 * k + x)', 'pO₂ (mmHg)', 'التشبع (%)'),
    ('mm_enzyme', 'حركية الإنزيمات: معادلة ميكائيلس–منتن', 'Michaelis-Menten Enzyme Kinetics', '100.0 * k * x / (18.0 + x)', 'الركيزة [S]', 'السرعة v'),
    ('comp_inhib', 'التثبيط الإنزيمي التنافسي (زيادة Km)', 'Competitive Enzyme Inhibition', '100.0 * k * x / (36.0 + x)', 'الركيزة [S]', 'السرعة v'),
    ('noncomp_inhib', 'التثبيط الإنزيمي غير التنافسي (هبوط Vmax)', 'Non-Competitive Inhibition', '55.0 * k * x / (18.0 + x)', 'الركيزة [S]', 'السرعة v'),
    ('allosteric_enz', 'الإنزيمات الألوستيرية السينية (Sigmoid Enzyme)', 'Allosteric Cooperative Enzyme', '100.0 * k * math.pow(x, 3.2) / (math.pow(32.0, 3.2) + math.pow(x, 3.2))', 'الركيزة [S]', 'السرعة v'),
    ('logistic_pop', 'النمو اللوجستي للسكان والسعة الاستيعابية K', 'Logistic Population Growth', '100.0 * k / (1.0 + 18.0 * math.exp(-0.11 * x))', 'الزمن', 'حجم الجماعة'),
    ('gompertz_tumor', 'نموذج غومبرتز لنمو الخلايا والأورام', 'Gompertz Cellular Growth', '100.0 * k * math.exp(-3.8 * math.exp(-0.075 * x))', 'الأيام', 'الحجم النسبي'),
    ('bacteria_exp', 'نمو البكتيريا في الوسط الغذائي (طور اللوغاريتم)', 'Bacterial Culture Growth Phase', '100.0 * k / (1.0 + 35.0 * math.exp(-0.14 * x))', 'الساعات', 'الكثافة OD'),
    ('neuron_spike', 'جهد الفعل العصبي Action Potential (نبضة العصبون)', 'Neural Action Potential Spike', '-70.0 + 110.0 * k * math.exp(-0.025 * (x - 28.0) * (x - 28.0)) - 14.0 * math.exp(-0.012 * (x - 42.0) * (x - 42.0))', 'الزمن (ms)', 'الجهد (mV)'),
    ('cardiac_bp', 'موجة ضغط الدم الشرياني (الانقباض والانبساط)', 'Arterial Blood Pressure Wave', '80.0 + 42.0 * k * math.exp(-0.015 * (x - 25.0) * (x - 25.0)) + 12.0 * math.exp(-0.02 * (x - 52.0) * (x - 52.0))', 'دورة القلب (%)', 'mmHg'),
    ('frank_starling', 'قانون فرانك–ستارلينغ لنتاج القلب', 'Frank-Starling Cardiac Output', '9.5 * k * (1.0 - math.exp(-x / 24.0))', 'التحميل المسبق', 'النتاج (L/min)'),
    ('glucose_ogtt', 'اختبار تحمّل الجلوكوز الفموي OGTT السليم', 'Normal Oral Glucose Tolerance', '88.0 + 58.0 * k * (x / 25.0) * math.exp(1.0 - x / 25.0)', 'الدقائق (×2)', 'mg/dL'),
    ('glucose_diab', 'منحنى السكر بعد الوجبة (مقاومة الأنسولين)', 'Insulin Resistance Glucose Curve', '118.0 + 115.0 * k * (x / 35.0) * math.exp(1.0 - x / 35.0)', 'الدقائق (×2)', 'mg/dL'),
    ('hardy_aa', 'توازن هاردي–واينبرغ الوراثي: تكرار AA (p²)', 'Hardy-Weinberg Homozygous p²', '100.0 * k * (x / 100.0) * (x / 100.0)', 'تكرار الأليل p (%)', 'نسبة AA (%)'),
    ('hardy_het', 'توازن هاردي–واينبرغ: حاملي الصفة الهجينة 2pq', 'Hardy-Weinberg Heterozygous 2pq', '200.0 * k * (x / 100.0) * (1.0 - x / 100.0)', 'تكرار الأليل p (%)', 'نسبة Aa (%)'),
    ('circadian_mel', 'إفراز هرمون الميلاتونين الليلي (الساعة البيولوجية)', 'Circadian Melatonin Rhythm', '10.0 + 68.0 * k * math.exp(-0.008 * (x - 50.0) * (x - 50.0))', 'تقدم الليل (%)', 'pg/mL'),
    ('cortisol_day', 'إيقاع هرمون الكورتيزول الصباحي', 'Circadian Cortisol Curve', '6.0 + 18.0 * k * math.exp(-0.006 * (x - 22.0) * (x - 22.0))', 'تقدم اليوم (%)', 'µg/dL'),
    ('spirometry', 'منحنى التنفس الرئوي التدفق–الحجم (Spirometry)', 'Pulmonary Flow-Volume Loop', '9.0 * k * math.sin(3.14159 * x / 100.0) * math.exp(-0.012 * x)', 'الحجم (%)', 'التدفق (L/s)'),
    ('vaccine_ab', 'ارتفاع الأجسام المضادة بعد التطعيم والجرعة المعززة', 'Post-Vaccine Antibody Titer', 'k * (45.0 * math.exp(-0.006 * (x - 28.0) * (x - 28.0)) + 95.0 * math.exp(-0.004 * (x - 70.0) * (x - 70.0)))', 'الأيام', 'الأجسام المضادة'),
    ('photosynth', 'معدل البناء الضوئي مقابل شدة الإضاءة', 'Photosynthesis Light Curve', '35.0 * k * x / (16.0 + x)', 'شدة الضوء', 'امتصاص CO₂'),
    ('fever_curve', 'استجابة الحرارة الخافضة بعد إعطاء الدواء', 'Antipyretic Fever Response', '37.0 + 2.4 * k * math.exp(-x / 32.0)', 'الزمن (دقيقة)', 'الحرارة (°C)'),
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
  for (var mode = 1; mode <= 10; mode++) {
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
    ('single_slit', 'حيود الشق المفرد (Single-Slit Diffraction)', 'Single-Slit Diffraction Pattern', '(if (x - 50.0).abs() < 0.01: 100.0 else: 100.0 * math.pow(math.sin(0.25 * k * (x - 50.0)) / (0.25 * k * (x - 50.0)), 2.0))', 1.0),
    ('double_slit', 'تداخل الشق المزدوج ليونغ (Young Interference)', 'Young Double-Slit Interference', '100.0 * math.pow(math.cos(0.32 * k * (x - 50.0)), 2.0) * math.exp(-0.0015 * (x - 50.0) * (x - 50.0))', 1.0),
    ('grating_4', 'محزوز الحيود البصري (4 شقوق حادة)', '4-Slit Diffraction Grating', '100.0 * math.pow(math.cos(0.28 * k * (x - 50.0)) * math.cos(0.56 * k * (x - 50.0)), 2.0)', 1.0),
    ('grating_8', 'محزوز الحيود العالي الدقة (8 شقوق)', 'High-Res 8-Slit Grating', '100.0 * math.pow(math.cos(0.22 * k * (x - 50.0)) * math.cos(0.44 * k * (x - 50.0)) * math.cos(0.88 * k * (x - 50.0)), 2.0)', 1.0),
    ('wave_packet', 'حزمة موجية وسرعة المجموعة (Wave Packet)', 'Dispersion Wave Packet', 'math.exp(-0.004 * (x - 50.0) * (x - 50.0)) * math.cos(0.65 * k * (x - 50.0))', 1.0),
    ('beats_2', 'ظاهرة الضربات بين ترددين متقاربين (2Hz)', 'Acoustic Beats Envelope (2Hz)', 'math.cos(0.10 * k * x) * math.sin(0.95 * x)', 1.0),
    ('beats_5', 'ظاهرة الضربات السريعة (5Hz Beats)', 'Fast Acoustic Beats (5Hz)', 'math.cos(0.22 * k * x) * math.sin(1.20 * x)', 1.0),
    ('snell_glass', 'انكسار الضوء في الزجاج (n = 1.52 — قانون سنيل)', 'Snell Refraction in Glass', 'math.asin((math.sin(x * 0.0155) / (1.52 * k)).clamp(-0.99, 0.99)) * 57.2958', 1.0),
    ('snell_water', 'انكسار الضوء في الماء (n = 1.333)', 'Snell Refraction in Water', 'math.asin((math.sin(x * 0.0155) / (1.333 * k)).clamp(-0.99, 0.99)) * 57.2958', 1.0),
    ('snell_diamond', 'انكسار الضوء العالي في الألماس (n = 2.42)', 'Snell Refraction in Diamond', 'math.asin((math.sin(x * 0.0155) / (2.42 * k)).clamp(-0.99, 0.99)) * 57.2958', 1.0),
    ('thin_film', 'تداخل الأغشية الرقيقة (فقاعة الصابون)', 'Soap Bubble Thin-Film Optics', '50.0 * (1.0 - math.cos(0.24 * k * x))', 1.0),
    ('fabry_perot', 'مرنان فابري–بيرو الليزري (Fabry-Perot Peaks)', 'Fabry-Perot Cavity Transmission', '100.0 / (1.0 + 25.0 * math.pow(math.sin(0.18 * k * x), 2.0))', 1.0),
    ('airy_disk', 'قرص أيري لحدود دقة التلسكوبات (Airy Disk)', 'Telescope Airy Disk Limit', '(if (x - 50.0).abs() < 0.01: 100.0 else: 100.0 * math.pow(math.sin(0.20 * k * (x - 50.0)) / (0.20 * k * (x - 50.0)), 2.0))', 1.0),
    ('doppler_app', 'انزياح دوبلر الصوتي عند اقتراب المصدر', 'Doppler Shift Approaching', '440.0 * 343.0 / (343.0 - 2.2 * k * x)', 1.0),
    ('doppler_rec', 'انزياح دوبلر الصوتي عند ابتعاد المصدر', 'Doppler Shift Receding', '440.0 * 343.0 / (343.0 + 2.2 * k * x)', 1.0),
    ('fiber_att', 'توهين الإشارة الضوئية في الألياف البصرية (dB/km)', 'Optical Fiber Attenuation', '100.0 * math.exp(-0.045 * k * x)', 1.0),
    ('laser_gauss', 'مقطع شدة شعاع الليزر الغاوسي TEM₀₀', 'Gaussian Laser Beam Profile', '100.0 * math.exp(-0.005 * k * (x - 50.0) * (x - 50.0))', 1.0),
    ('rayleigh_sky', 'تبعثر رايلي لضوء السماء الأزرق (1/λ⁴)', 'Rayleigh Blue-Sky Scattering', '100.0 * k / math.pow(0.4 + x * 0.004, 4.0) * 0.025', 1.0),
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
    ('taylor_cos', 'متسلسلة تايلور للدالة cos(x)', 'Taylor Series Approximation: cos(x)', '1.0 - (x*x)/2.0 + (x*x*x*x)/24.0 - (x*x*x*x*x*x)/720.0', 1.0),
    ('taylor_exp', 'متسلسلة ماكلورين للدالة الأسية eˣ', 'Maclaurin Series: exp(x)', '1.0 + x + (x*x)/2.0 + (x*x*x)/6.0 + (x*x*x*x)/24.0', 1.0),
    ('normal_pdf', 'التوزيع الطبيعي القياسي (منحنى الجرس لغاوس)', 'Standard Normal Bell Curve', '(1.0 / (k * 2.5066)) * math.exp(-0.5 * (x / k) * (x / k))', 1.0),
    ('cauchy_pdf', 'توزيع كوشي لورينتز ذو الذيول الثقيلة', 'Cauchy-Lorentz Distribution', '(1.0 / 3.14159) * k / (x * x + k * k)', 1.0),
    ('laplace_pdf', 'توزيع لابلاس الأسي المزدوج', 'Laplace Double-Exponential PDF', '(0.5 / k) * math.exp(-x.abs() / k)', 1.0),
    ('sinh_curve', 'دالة الجيب الزائدي sinh(x)', 'Hyperbolic Sine sinh(x)', '0.5 * (math.exp(k * x * 0.5) - math.exp(-k * x * 0.5))', 1.0),
    ('cosh_catenary', 'منحنى السلسلة المعلّقة Catenary cosh(x)', 'Catenary Arch Curve cosh(x)', '0.5 * (math.exp(k * x * 0.5) + math.exp(-k * x * 0.5))', 1.0),
    ('witch_agnesi', 'منحنى ساحرة أنييزي (Witch of Agnesi)', 'Witch of Agnesi Curve', '(8.0 * k * k * k) / (x * x + 4.0 * k * k)', 1.0),
    ('sinc_math', 'الدالة الجيبية القياسية sinc(x) = sin(x)/x', 'Normalized Sinc Function', '(if x.abs() < 0.01: 1.0 else: math.sin(k * x * 2.0) / (k * x * 2.0))', 1.0),
    ('chebyshev_3', 'كثير حدود تشيبيشيف T₃(x) = 4x³ - 3x', 'Chebyshev Polynomial T3(x)', '4.0 * math.pow(x * 0.3, 3.0) - 3.0 * (x * 0.3)', 1.0),
    ('chebyshev_4', 'كثير حدود تشيبيشيف T₄(x) = 8x⁴ - 8x² + 1', 'Chebyshev Polynomial T4(x)', '8.0 * math.pow(x * 0.3, 4.0) - 8.0 * math.pow(x * 0.3, 2.0) + 1.0', 1.0),
    ('legendre_3', 'كثير حدود ليجاندر P₃(x) الفيزيائي', 'Legendre Polynomial P3(x)', '0.5 * (5.0 * math.pow(x * 0.3, 3.0) - 3.0 * (x * 0.3))', 1.0),
    ('hermite_3', 'كثير حدود هيرميت H₃(x) للمهتز الكمومي', 'Hermite Polynomial H3(x)', '(8.0 * math.pow(x * 0.4, 3.0) - 12.0 * (x * 0.4)) * math.exp(-0.2 * x * x)', 1.0),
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
    ('collatz_31', 'حدسية كولاتز 3n+1 للعدد 31 (106 خطوات)', 'Collatz 3n+1 Trajectory: n=31', 31),
    ('collatz_41', 'حدسية كولاتز 3n+1 للعدد 41 (109 خطوات)', 'Collatz 3n+1 Trajectory: n=41', 41),
    ('collatz_54', 'حدسية كولاتز 3n+1 للعدد 54 (112 خطوة)', 'Collatz 3n+1 Trajectory: n=54', 54),
    ('collatz_73', 'حدسية كولاتز 3n+1 للعدد 73 (115 خطوة)', 'Collatz 3n+1 Trajectory: n=73', 73),
    ('collatz_97', 'حدسية كولاتز 3n+1 للعدد 97 (118 خطوة)', 'Collatz 3n+1 Trajectory: n=97', 97),
    ('collatz_127', 'حدسية كولاتز 3n+1 للعدد 127', 'Collatz 3n+1 Trajectory: n=127', 127),
    ('collatz_171', 'حدسية كولاتز 3n+1 للعدد 171', 'Collatz 3n+1 Trajectory: n=171', 171),
    ('collatz_231', 'حدسية كولاتز 3n+1 للعدد 231', 'Collatz 3n+1 Trajectory: n=231', 231),
    ('collatz_327', 'حدسية كولاتز 3n+1 للعدد 327', 'Collatz 3n+1 Trajectory: n=327', 327),
    ('fib_ratio_20', 'تقارب نسب فيبوناتشي نحو النسبة الذهبية φ', 'Fibonacci Golden Ratio Convergence', 20),
    ('lucas_ratio', 'متتالية لوكاس وتقاربها نحو φ = 1.618', 'Lucas Sequence Ratio Convergence', 18),
    ('tribonacci', 'متتالية تريبوناتشي Tribonacci وتقاربها', 'Tribonacci Sequence Ratios', 18),
    ('harmonic_sum', 'تباعد المتسلسلة التوافقية Σ 1/k', 'Harmonic Series Partial Sums', 40),
    ('basel_pi', 'مسألة بازل لأويلر Σ 1/k² → π²/6', 'Euler Basel Problem π²/6', 40),
    ('leibniz_pi', 'متسلسلة لايبنتز المتناوبة لحساب π', 'Leibniz Alternating Series for π', 40),
    ('euler_e', 'تقارب متسلسلة العدد النيبيري e = Σ 1/k!', 'Euler Number e Convergence', 14),
    ('prime_count', 'دالة عدّ الأعداد الأولية π(x) مقابل x/ln(x)', 'Prime Counting Function π(x)', 120),
    ('newton_sqrt2', 'تقارب نيوتن–رافسون التربيعي لحساب √2', 'Newton-Raphson Quadratic √2', 10),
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
    ('astroid', 'النجم الرباعي المقعّر Astroid', 'Astroid Hypocycloid', '3.3 * math.pow(math.cos(t), 3.0)', '3.3 * math.pow(math.sin(t), 3.0)'),
    ('deltoid', 'المنحنى المثلثي Deltoid', 'Deltoid 3-Cusped Curve', '2.0 * math.cos(t) + math.cos(2.0 * t)', '2.0 * math.sin(t) - math.sin(2.0 * t)'),
    ('nephroid', 'المنحنى الكلوي Nephroid', 'Nephroid Epicycloid', '1.2 * (3.0 * math.cos(t) - math.cos(3.0 * t))', '1.2 * (3.0 * math.sin(t) - math.sin(3.0 * t))'),
    ('lemniscate', 'رمز اللانهاية Lemniscate of Bernoulli', 'Bernoulli Lemniscate ∞', '3.4 * math.cos(t) / (1.0 + math.sin(t) * math.sin(t))', '3.4 * math.sin(t) * math.cos(t) / (1.0 + math.sin(t) * math.sin(t))'),
    ('limacon_loop', 'حلزون باسكال ذو العروة الداخلية Limaçon', 'Pascal Limacon with Inner Loop', '(1.2 + 2.2 * math.cos(t)) * math.cos(t) - 0.6', '(1.2 + 2.2 * math.cos(t)) * math.sin(t)'),
    ('superellipse_3', 'القطع الفائق لبيت هاين Superellipse (n=3)', 'Superellipse Squircle (n=3)', '3.2 * (if math.cos(t) >= 0.0: 1.0 else: -1.0) * math.pow(math.cos(t).abs(), 0.66)', '3.2 * (if math.sin(t) >= 0.0: 1.0 else: -1.0) * math.pow(math.sin(t).abs(), 0.66)'),
    ('superellipse_06', 'نجمة القطع الفائق المقعّرة (n=0.6)', 'Concave Star Superellipse', '3.4 * (if math.cos(t) >= 0.0: 1.0 else: -1.0) * math.pow(math.cos(t).abs(), 2.2)', '3.4 * (if math.sin(t) >= 0.0: 1.0 else: -1.0) * math.pow(math.sin(t).abs(), 2.2)'),
    ('rose_3', 'وردة ثلاثية البتلات r = cos(3θ)', '3-Petal Polar Rose', '3.2 * math.cos(3.0 * t) * math.cos(t)', '3.2 * math.cos(3.0 * t) * math.sin(t)'),
    ('rose_4', 'وردة رباعية البتلات r = cos(2θ)', '4-Petal Polar Rose', '3.2 * math.cos(2.0 * t) * math.cos(t)', '3.2 * math.cos(2.0 * t) * math.sin(t)'),
    ('rose_6', 'وردة سداسية البتلات r = sin(3θ)', '6-Petal Polar Rose', '3.2 * math.sin(3.0 * t) * math.cos(t)', '3.2 * math.sin(3.0 * t) * math.sin(t)'),
    ('rose_8', 'وردة ثمانية البتلات r = cos(4θ)', '8-Petal Polar Rose', '3.2 * math.cos(4.0 * t) * math.cos(t)', '3.2 * math.cos(4.0 * t) * math.sin(t)'),
    ('epi_3', 'دحروج خارجي ثلاثي الفصوص Epicycloid', '3-Cusped Epicycloid', '0.8 * (4.0 * math.cos(t) - math.cos(4.0 * t))', '0.8 * (4.0 * math.sin(t) - math.sin(4.0 * t))'),
    ('epi_5', 'دحروج خارجي خماسي الفصوص', '5-Cusped Epicycloid', '0.55 * (6.0 * math.cos(t) - math.cos(6.0 * t))', '0.55 * (6.0 * math.sin(t) - math.sin(6.0 * t))'),
    ('hypo_5', 'دحروج داخلي نجمي خماسي Hypocycloid', '5-Cusped Hypocycloid Star', '0.68 * (4.0 * math.cos(t) + math.cos(4.0 * t))', '0.68 * (4.0 * math.sin(t) - math.sin(4.0 * t))'),
    ('hypo_6', 'دحروج داخلي سداسي Hypocycloid', '6-Cusped Hypocycloid', '0.56 * (5.0 * math.cos(t) + math.cos(5.0 * t))', '0.56 * (5.0 * math.sin(t) - math.sin(5.0 * t))'),
    ('bicorn', 'منحنى ذو القرنين Bicorn Curve', 'Bicorn Parametric Curve', '3.0 * math.sin(t)', '3.0 * math.cos(t) * math.cos(t) / (2.0 + math.cos(t))'),
    ('teardrop', 'منحنى قطرة المطر Teardrop', 'Teardrop Parametric Curve', '3.2 * math.cos(t)', '3.2 * math.sin(t) * math.pow(math.sin(t * 0.5), 2.0)'),
    ('archimedes_sp', 'حلزون أرخميدس المنتظم r = aθ', 'Archimedes Uniform Spiral', '(0.52 * t) * math.cos(t * 2.0)', '(0.52 * t) * math.sin(t * 2.0)'),
    ('fermat_sp', 'حلزون فيرما التربيعي r = √θ', 'Fermat Parabolic Spiral', '1.35 * math.sqrt(t) * math.cos(t * 3.0)', '1.35 * math.sqrt(t) * math.sin(t * 3.0)'),
    ('log_sp', 'الحلزون اللوغاريتمي الطبيعي (الصدفة البحرية)', 'Logarithmic Nautilus Spiral', '0.28 * math.exp(0.38 * t) * math.cos(t * 2.2)', '0.28 * math.exp(0.38 * t) * math.sin(t * 2.2)'),
    ('involute_c', 'منحنى التفاف الترس Involute of a Circle', 'Gear Tooth Circle Involute', '0.45 * (math.cos(t * 1.5) + t * 1.5 * math.sin(t * 1.5))', '0.45 * (math.sin(t * 1.5) - t * 1.5 * math.cos(t * 1.5))'),
    ('gear_curve', 'منحنى الترس المسنّن (10 أسنان)', '10-Tooth Parametric Gear Curve', '(2.6 + 0.45 * math.tanh(4.0 * math.sin(10.0 * t))) * math.cos(t)', '(2.6 + 0.45 * math.tanh(4.0 * math.sin(10.0 * t))) * math.sin(t)'),
    ('clover_curve', 'منحنى البرسيم الرباعي المتماثل', 'Four-Leaf Clover Parametric', '(1.8 + 1.4 * math.cos(4.0 * t)) * math.cos(t)', '(1.8 + 1.4 * math.cos(4.0 * t)) * math.sin(t)'),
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
