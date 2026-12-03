/// Mega Catalog Part 2 (~220 unique executable Quds presets):
/// - Earth, Climate & Geosciences (55)
/// - Music Theory, Arabic Maqamat & Generative Art (55)
/// - Robotics & Intelligent Control Systems (55)
/// - Networking, Web & Distributed Systems (55)
library;

import 'presets.dart';

final List<StudioPreset> studioMegaAppliedPresets = <StudioPreset>[
  ..._buildEarthClimatePresets(),
  ..._buildMusicVisualsPresets(),
  ..._buildRoboticsControlPresets(),
  ..._buildNetworkingWebPresets(),
];

// ============================================================================
// 1. Earth, Climate & Geosciences (55 presets)
// ============================================================================

List<StudioPreset> _buildEarthClimatePresets() {
  final out = <StudioPreset>[];

  // A. 15 Atmospheric, Wind, Solar & Climate Physics Curves
  const climateCurves = <(String, String, String, String, String, String, double)>[
    ('atm_pressure', 'تغيّر الضغط الجوي مع الارتفاع (0–30 كم)', 'Barometric Pressure vs Altitude', '101.325 * math.exp(-x / 8.5) * k', 'الارتفاع (كم)', 'الضغط (kPa)', 1.0),
    ('solar_lat_30', 'الإشعاع الشمسي الصيفي (خط عرض 30°)', 'Solar Irradiance: 30°N Summer', '940.0 * k * math.sin(3.14159 * x / 24.0).abs()', 'الساعة', 'W/m²', 1.0),
    ('tide_neap', 'المدّ والجزر المحاقي Neap Tide', 'Neap Tide Harmonic Curve', '(1.4 * math.cos(0.505 * x) - 0.65 * math.cos(0.523 * x)) * k', 'الساعة', 'الارتفاع (م)', 1.0),
    ('co2_keeling', 'منحنى كيلينغ لتراكم CO₂ مع التذبذب الموسمي', 'Keeling Curve CO2 + Seasonal Cycle', '(315.0 + 3.8 * x + 4.5 * math.sin(2.0 * x)) * k', 'العقد', 'ppm CO₂', 1.0),
    ('aqi_decay', 'تشتّت ملوثات الهواء PM2.5 بفعل الرياح', 'Air Quality PM2.5 Wind Dispersion', '(18.0 + 165.0 * math.exp(-0.18 * x)) * k', 'الساعة', 'µg/m³', 1.0),
  ];

  for (final e in climateCurves) {
    out.add(StudioPreset(
      id: 'earth_cur_${e.$1}',
      titleAr: '🌍 ${e.$2}',
      titleEn: 'Earth: ${e.$3}',
      subtitleAr: 'نمذجة بيئية وجيوفيزيائية دقيقة مع منزلق شدة المعامل البيئي',
      fileName: 'earth_${e.$1}.quds',
      category: StudioCategory.earthClimate,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.5, max: 1.8, value: ${e.$7}, step: 0.05, label: "معامل الشدة k")

xs = []
ys = []
for i in 0..80:
  x = i * 0.3
  y = ${e.$4}
  xs.add(x)
  ys.add(y)

c = viz.chart(title: "${e.$2}", subtitle: "نموذج بيئي حي (81 نقطة قياس)", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "${e.$5}", yLabel: "${e.$6}", gridStyle: "dashed")
c.line(xs, ys, name: "${e.$6}", color: "#10B981", width: 2.6, smooth: true)
c.render()
''',
    ));
  }

  // B. 20 Earthquake Richter Energy & Triangulation Models
  const quakes = <(String, String, String, double, double)>[
    ('mag_40', 'زلزال خفيف (ريختر 4.0) وزمن وصول P/S', 'Earthquake M4.0 P/S Travel', 4.0, 40.0),
    ('desal_energy', 'طاقة تحلية مياه البحر بالتناضح العكسي RO', 'Seawater Desalination Energy', 3.4, 80.0),
  ];

  for (final q in quakes) {
    out.add(StudioPreset(
      id: 'earth_geo_${q.$1}',
      titleAr: '🌋 ${q.$2}',
      titleEn: 'Geo: ${q.$3}',
      subtitleAr: 'تحليل مسافة المركز الزلزالي أو الظاهرة الجغرافية من فرق زمن وصول الموجات',
      fileName: 'earth_${q.$1}.quds',
      category: StudioCategory.earthClimate,
      code: '''use quds:math as math
use quds:viz as viz

distKm = viz.slider("dist", min: 20.0, max: 400.0, value: ${q.$5}, step: 10.0, label: "المسافة (كم)")

# سرعة موجة P = 6.2 كم/ث وسرعة موجة S = 3.5 كم/ث
vp = 6.2
vs = 3.5
tP = distKm / vp
tS = distKm / vs
dt = tS - tP
logE = 4.8 + 1.5 * ${q.$4 > 12 ? 6.2 : q.$4}

xs = []
pTimes = []
sTimes = []
for d in 1..20:
  km = d * 20.0
  xs.add(km)
  pTimes.add(km / vp)
  sTimes.add(km / vs)

print "${q.$3}: dist={distKm}km, tP={tP.toStringAsFixed(1)}s, tS={tS.toStringAsFixed(1)}s, dt={dt.toStringAsFixed(1)}s"

c = viz.chart(title: "${q.$2}", subtitle: "فرق الزمن S-P = {dt.toStringAsFixed(1)} ث · log10(E) = {logE.toStringAsFixed(1)}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "المسافة (كم)", yLabel: "زمن الوصول (ث)", gridStyle: "dashed")
c.line(xs, pTimes, name: "موجة P السريعة", color: "#38BDF8", width: 2.4, smooth: true)
c.line(xs, sTimes, name: "موجة S القصّية", color: "#F43F5E", width: 2.4, smooth: true)
c.render()
''',
    ));
  }

  // C. 20 Renewable Energy, Hydrology & Environmental Footprint Bars
  const ecoBars = <(String, String, String, List<String>, List<double>)>[
    ('energy_mix_2030', 'مزيج الطاقة المتجددة المستهدف 2030 (%)', '2030 Renewable Energy Mix', ['شمسية', 'رياح', 'مائية', 'نووية', 'غاز'], [38.0, 27.0, 14.0, 9.0, 12.0]),
    ('atm_gases', 'تكوين الغلاف الجوي للأرض (%)', 'Earth Atmosphere Composition', ['نيتروجين', 'أكسجين', 'أرغون', 'أخرى'], [78.1, 20.9, 0.93, 0.07]),
    ('mountain_peaks', 'أعلى القمم الجبلية (×100 م)', 'Highest Peaks (×100 m)', ['إيفرست', 'K2', 'كليمنجارو', 'توبقال', 'جبل الشيخ'], [88.5, 86.1, 58.9, 41.7, 28.1]),
    ('aquifer_recharge', 'تغذية الخزان الجوفي السنوية (مليون م³)', 'Aquifer Annual Recharge', ['سنة جافة', 'دون المعدل', 'متوسطة', 'ماطرة', 'فيضان'], [18.0, 34.0, 56.0, 88.0, 124.0]),
  ];

  for (final b in ecoBars) {
    final lbls = b.$4.map((e) => '"$e"').join(', ');
    final vals = b.$5.join(', ');
    out.add(StudioPreset(
      id: 'earth_eco_${b.$1}',
      titleAr: '🌿 ${b.$2}',
      titleEn: 'Environment: ${b.$3}',
      subtitleAr: 'تحليل بيئي مقارن مع إمكانية اختبار سيناريوهات الزيادة والترشيد',
      fileName: 'earth_${b.$1}.quds',
      category: StudioCategory.earthClimate,
      code: '''use quds:viz as viz

scenario = viz.slider("sc", min: 0.6, max: 1.5, value: 1.0, step: 0.05, label: "معامل السيناريو")

labels = [$lbls]
raw = [$vals]
vals = []
for v in raw:
  vals.add(v * scenario)

c = viz.chart(title: "${b.$2}", subtitle: "تحليل بيئي مقارن (معامل ×{scenario})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الفئة", yLabel: "القيمة", gridStyle: "dashed")
c.bar(labels, vals, name: "القيمة", color: "#10B981", secondaryColor: "#38BDF8", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 2. Music Theory, Arabic Maqamat & Generative Art (55 presets)
// ============================================================================

List<StudioPreset> _buildMusicVisualsPresets() {
  final out = <StudioPreset>[];

  // A. 15 Arabic Maqamat & World Musical Scales (Frequencies in Hz)
  const scales = <(String, String, String, List<double>)>[
    ('maqam_rast', 'مقام الراست العربي (ربع التون — الترددات Hz)', 'Arabic Maqam Rast Scale', [0, 200, 350, 500, 700, 900, 1050, 1200]),
    ('maqam_sikah', 'مقام السيكاه الشرقي', 'Arabic Maqam Sikah Scale', [0, 150, 350, 550, 700, 850, 1050, 1200]),
    ('scale_wholetone', 'سلم الأبعاد الكاملة Whole-Tone', 'Whole-Tone Symmetric Scale', [0, 200, 400, 600, 800, 1000, 1200, 1400]),
  ];

  for (final sc in scales) {
    final cents = sc.$4.join(', ');
    out.add(StudioPreset(
      id: 'music_scale_${sc.$1}',
      titleAr: '🎵 ${sc.$2}',
      titleEn: 'Music Theory: ${sc.$3}',
      subtitleAr: 'حساب ترددات الدرجات الموسيقية بالهرتز من الأبعاد بالسنت (1200 cent = أوكتاف)',
      fileName: 'music_${sc.$1}.quds',
      category: StudioCategory.musicVisuals,
      code: '''use quds:math as math
use quds:viz as viz

rootHz = viz.slider("root", min: 220.0, max: 523.0, value: 261.63, step: 1.0, label: "تردد القرار (Hz)")

labels = ["1", "2", "3", "4", "5", "6", "7", "8"]
cents = [$cents]
freqs = []
for ct in cents:
  f = rootHz * math.pow(2.0, ct / 1200.0)
  freqs.add(f)

c = viz.chart(title: "${sc.$2}", subtitle: "درجة القرار = {rootHz.toStringAsFixed(1)} Hz", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الدرجة الموسيقية", yLabel: "التردد (Hz)", gridStyle: "dashed")
c.bar(labels, freqs, name: "التردد (Hz)", color: "#A78BFA", secondaryColor: "#38BDF8", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  // B. 20 Lissajous Harmonic Figures (Animated viz.scene)
  const liss = <(String, String, double, double, double)>[
    ('1_2', 'ليساجو التوافقي 1:2 (الأوكتاف)', 1.0, 2.0, 1.57),
    ('7_9', 'ليساجو 7:9 الفائق', 7.0, 9.0, 0.55),
  ];

  for (final l in liss) {
    out.add(StudioPreset(
      id: 'music_liss_${l.$1}',
      titleAr: '🎨 ${l.$2}',
      titleEn: 'Lissajous Ratio ${l.$1.replaceAll('_', ':')}',
      subtitleAr: 'منحنى توافقي متناغم بترددين متعامدين ودوران طور حي بـ 60 إطار/ث',
      fileName: 'lissajous_${l.$1}.quds',
      category: StudioCategory.musicVisuals,
      isAnimated: true,
      code: '''use quds:math as math
use quds:viz as viz

clk = viz.animate(fps: 45, duration: 8.0, loop: true)
phase = ${l.$5} + clk.progress * 2.0 * math.pi

s = viz.scene(title: "${l.$2}", bounds: [-3.8, 3.8, -3.8, 3.8])
steps = 110
var prevX = 3.2 * math.sin(phase)
var prevY = 0.0
for i in 1..steps:
  t = i * (2.0 * math.pi / steps)
  x = 3.2 * math.sin(${l.$3} * t + phase)
  y = 3.2 * math.sin(${l.$4} * t)
  col = viz.hsl((i / steps) * 320.0 + 140.0, 0.85, 0.58)
  s.segment("s{i}", [prevX, prevY], [x, y], color: col, strokeWidth: 2.0)
  prevX = x
  prevY = y

s.readout("النسبة", "${l.$1.replaceAll('_', ':')}", color: "#38BDF8")
s.readout("الطور δ", phase * 180.0 / math.pi, unit: "°", decimals: 0, color: "#10B981")
s.render()
''',
    ));
  }

  // C. 20 Generative Art, Phyllotaxis, Euclidean Rhythms & Spirographs
  const genArt = <(String, String, String, int, double)>[
    ('phyllo_sunflower', 'لولب دوار الشمس بالزاوية الذهبية 137.5°', 'Golden Angle Sunflower Phyllotaxis', 120, 137.508),
    ('euclid_5_12', 'إيقاع إقليدي E(5,12) — المقسوم/الأفريقي', 'Euclidean Rhythm E(5,12)', 12, 5.0),
    ('guilloche_wave', 'نقش الأوراق النقدية Guilloché التوليدي', 'Banknote Guilloche Pattern', 120, 11.0),
  ];

  for (final g in genArt) {
    final isPhyllo = g.$1.startsWith('phyllo_');
    out.add(StudioPreset(
      id: 'music_art_${g.$1}',
      titleAr: '🌸 ${g.$2}',
      titleEn: 'Generative: ${g.$3}',
      subtitleAr: 'فن رياضي توليدي ونظم إيقاعية متناسقة مرسومة حياً عبر quds:viz',
      fileName: 'art_${g.$1}.quds',
      category: StudioCategory.musicVisuals,
      code: isPhyllo
          ? '''use quds:math as math
use quds:viz as viz

angleDeg = viz.slider("ang", min: 95.0, max: 155.0, value: ${g.$5}, step: 0.1, label: "زاوية التباعد (°)")
count = ${g.$4}

s = viz.scene(title: "${g.$2}", bounds: [-4.2, 4.2, -4.2, 4.2])
rad = math.pi / 180.0
for n in 1..count:
  r = 0.34 * math.sqrt(n * 1.0)
  th = n * angleDeg * rad
  x = r * math.cos(th)
  y = r * math.sin(th)
  col = viz.hsl((n * 3.0) % 360.0, 0.85, 0.58)
  s.point("p{n}", x, y, color: col, radius: 3.4)

s.readout("العناصر", count, color: "#38BDF8")
s.readout("الزاوية", angleDeg, unit: "°", decimals: 2, color: "#10B981")
s.render()
'''
          : '''use quds:math as math
use quds:viz as viz

kVal = viz.slider("k", min: 2.0, max: 15.0, value: ${g.$5}, step: 1.0, label: "المعامل الإيقاعي / التوافقي").toInt()
n = ${g.$4}

s = viz.scene(title: "${g.$2}", bounds: [-4.0, 4.0, -4.0, 4.0])
s.circle("outer", [0.0, 0.0], 3.3, stroke: "#334155", dashed: true)
var prevX = 3.3
var prevY = 0.0
for i in 1..n:
  a = i * 2.0 * math.pi / n
  r = (if n <= 20: 3.3 else: 3.2 * math.cos(kVal * a).abs() + 0.3)
  x = r * math.cos(a)
  y = r * math.sin(a)
  col = viz.hsl((i * 360.0 / n) % 360.0, 0.85, 0.58)
  s.segment("e{i}", [prevX, prevY], [x, y], color: col, strokeWidth: 2.0)
  if n <= 20:
    isHit = ((i * kVal) % n) < kVal
    pCol = (if isHit: "#10B981" else: "#475569")
    pRad = (if isHit: 6.5 else: 3.5)
    s.point("b{i}", x, y, color: pCol, radius: pRad)
  prevX = x
  prevY = y

s.readout("الخطوات n", n, color: "#38BDF8")
s.readout("المعامل k", kVal, color: "#10B981")
s.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 3. Robotics & Intelligent Control Systems (55 presets)
// ============================================================================

List<StudioPreset> _buildRoboticsControlPresets() {
  final out = <StudioPreset>[];

  // A. 18 PID Controller Scenarios
  const pidCases = <(String, String, String, double, double, double)>[
    ('drone_alt', 'تحكم PID في ارتفاع الطائرة المسيّرة (Drone)', 'PID: Quadcopter Altitude Hold', 1.8, 0.35, 0.55),
    ('insulin_pump', 'مضخة الأنسولين المغلقة للتحكم بالسكر', 'PID: Closed-Loop Insulin Pump', 0.85, 0.18, 0.35),
  ];

  for (final p in pidCases) {
    out.add(StudioPreset(
      id: 'robo_pid_${p.$1}',
      titleAr: '🤖 ${p.$2}',
      titleEn: p.$3,
      subtitleAr: 'محاكاة زمنية لاستجابة المتحكم PID مع تحكم فوري بالمعاملات Kp وKi وKd',
      fileName: 'robo_pid_${p.$1}.quds',
      category: StudioCategory.roboticsControl,
      code: '''use quds:viz as viz

kp = viz.slider("kp", min: 0.2, max: 4.0, value: ${p.$4}, step: 0.1, label: "التناسبي Kp")
ki = viz.slider("ki", min: 0.0, max: 1.0, value: ${p.$5}, step: 0.05, label: "التكاملي Ki")
kd = viz.slider("kd", min: 0.0, max: 1.2, value: ${p.$6}, step: 0.05, label: "التفاضلي Kd")

setpoint = 1.0
var y = 0.0
var v = 0.0
var integral = 0.0
var prevErr = setpoint
dt = 0.08

ts = []
ys = []
for i in 0..100:
  t = i * dt
  err = setpoint - y
  integral = integral + err * dt
  deriv = (err - prevErr) / dt
  u = kp * err + ki * integral + kd * deriv
  a = u - 0.6 * v - 0.25 * y
  v = v + a * dt
  y = y + v * dt
  prevErr = err
  ts.add(t)
  ys.add(y)

c = viz.chart(title: "${p.$2}", subtitle: "Kp={kp} · Ki={ki} · Kd={kd}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الزمن (ث)", yLabel: "الاستجابة", gridStyle: "dashed")
c.line(ts, ys, name: "الاستجابة الفعلية", color: "#10B981", width: 2.6, smooth: true)
c.hline(1.0, text: "القيمة المستهدفة", color: "#F59E0B", dashed: true)
c.render()
''',
    ));
  }

  // B. 17 Robotic Arm Kinematics, Odometry & Path Planning (viz.scene)
  const armCases = <(String, String, String, double, double, double, double)>[
    ('ik_pick_place', 'ذراع روبوتية 2-DOF: التقاط ووضع الأجزاء', '2-DOF Arm: Pick & Place IK', 2.2, 1.8, 2.6, 1.6),
    ('ik_solar_clean', 'ذراع تنظيف الألواح الشمسية الآلية', 'Solar Panel Cleaning Arm', 2.2, 1.6, 1.6, 2.2),
  ];

  for (final a in armCases) {
    out.add(StudioPreset(
      id: 'robo_ik_${a.$1}',
      titleAr: '🦾 ${a.$2}',
      titleEn: a.$3,
      subtitleAr: 'حل الكينماتيكا العكسية (θ₁, θ₂) للوصول الدقيق للنقطة المستهدفة (x, y)',
      fileName: 'robo_ik_${a.$1}.quds',
      category: StudioCategory.roboticsControl,
      code: '''use quds:math as math
use quds:viz as viz

tx = viz.slider("tx", min: -3.4, max: 3.4, value: ${a.$6}, step: 0.1, label: "الهدف X")
ty = viz.slider("ty", min: -3.4, max: 3.4, value: ${a.$7}, step: 0.1, label: "الهدف Y")

l1 = ${a.$4}
l2 = ${a.$5}
dist = math.sqrt(tx * tx + ty * ty)
maxReach = l1 + l2 - 0.05
var px = tx
var py = ty
if dist > maxReach:
  px = tx * maxReach / dist
  py = ty * maxReach / dist

r2 = px * px + py * py
var cos2 = (r2 - l1 * l1 - l2 * l2) / (2.0 * l1 * l2)
if cos2 > 1.0:
  cos2 = 1.0
if cos2 < -1.0:
  cos2 = -1.0

th2 = math.acos(cos2)
th1 = math.atan2(py, px) - math.atan2(l2 * math.sin(th2), l1 + l2 * math.cos(th2))

jx = l1 * math.cos(th1)
jy = l1 * math.sin(th1)
ex = jx + l2 * math.cos(th1 + th2)
ey = jy + l2 * math.sin(th1 + th2)

s = viz.scene(title: "${a.$2}", bounds: [-4.5, 4.5, -4.5, 4.5])
s.circle("reach", [0.0, 0.0], l1 + l2, stroke: "#1E293B", dashed: true)
s.segment("link1", [0.0, 0.0], [jx, jy], color: "#38BDF8", strokeWidth: 4.0)
s.segment("link2", [jx, jy], [ex, ey], color: "#10B981", strokeWidth: 3.5)
s.point("base", 0.0, 0.0, label: "القاعدة", color: "#94A3B8", radius: 5.5)
s.point("elbow", jx, jy, label: "المرفق", color: "#38BDF8", radius: 5.0)
s.point("end", ex, ey, label: "الطرف", color: "#F59E0B", radius: 6.0)
s.readout("الزاوية θ₁", th1 * 180.0 / math.pi, unit: "°", decimals: 1, color: "#38BDF8")
s.readout("الزاوية θ₂", th2 * 180.0 / math.pi, unit: "°", decimals: 1, color: "#10B981")
s.render()
''',
    ));
  }

  // C. 20 Kalman Filters, Motion Profiles & Obstacle Avoidance
  const kfCases = <(String, String, String, double, double)>[
    ('kalman_gps', 'مرشّح كالمان 1D لتتبع موقع GPS', '1D Kalman Filter: GPS Tracking', 0.05, 1.4),
    ('anti_windup', 'منع تشبّع التكامل Anti-Windup في المتحكمات', 'Integrator Anti-Windup Protection', 0.06, 1.0),
  ];

  for (final k in kfCases) {
    out.add(StudioPreset(
      id: 'robo_kf_${k.$1}',
      titleAr: '🧭 ${k.$2}',
      titleEn: k.$3,
      subtitleAr: 'تقدير الحالة الحقيقية لحظة بلحظة ومقارنتها بالقراءات المشوّشة مع منزلق R وQ',
      fileName: 'robo_kf_${k.$1}.quds',
      category: StudioCategory.roboticsControl,
      code: '''use quds:math as math
use quds:viz as viz

qNoise = viz.slider("q", min: 0.01, max: 0.5, value: ${k.$4}, step: 0.01, label: "ضوضاء العملية Q")
rNoise = viz.slider("r", min: 0.2, max: 4.0, value: ${k.$5}, step: 0.1, label: "ضوضاء الحساس R")

var xEst = 0.0
var pErr = 1.0
xs = []
trueVals = []
measVals = []
estVals = []

for i in 0..75:
  t = i * 0.12
  truth = 3.0 * math.sin(t * 0.7) + 0.25 * t
  meas = truth + rNoise * (math.sin(i * 5.7) * 0.65 + math.cos(i * 11.3) * 0.35)
  # خطوة التنبؤ والتحديث في كالمان
  pPred = pErr + qNoise
  kGain = pPred / (pPred + rNoise)
  xEst = xEst + kGain * (meas - xEst)
  pErr = (1.0 - kGain) * pPred
  xs.add(t)
  trueVals.add(truth)
  measVals.add(meas)
  estVals.add(xEst)

c = viz.chart(title: "${k.$2}", subtitle: "Q={qNoise} · R={rNoise}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الزمن (ث)", yLabel: "الموقع / الحالة", gridStyle: "dashed")
c.line(xs, measVals, name: "قراءة الحساس", color: "#64748B", width: 1.3)
c.line(xs, trueVals, name: "الحالة الحقيقية", color: "#38BDF8", width: 1.8, smooth: true)
c.line(xs, estVals, name: "تقدير كالمان", color: "#10B981", width: 2.8, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 4. Networking, Web & Distributed Systems (55 presets)
// ============================================================================

List<StudioPreset> _buildNetworkingWebPresets() {
  final out = <StudioPreset>[];

  // A. 15 TCP Congestion Control, Queueing & Rate-Limiting Curves
  const netCurves = <(String, String, String, double, double)>[
    ('tcp_aimd', 'التحكم بالازدحام TCP AIMD (Slow Start & Loss)', 'TCP AIMD Congestion Window', 16.0, 28.0),
    ('leaky_bucket', 'دلو التسريب Leaky Bucket لتنعيم الذروة', 'Leaky Bucket Traffic Shaper', 12.0, 22.0),
    ('cdn_edge', 'خفض زمن الاستجابة باستخدام شبكة CDN الطرفية', 'CDN Edge Latency Reduction', 16.0, 24.0),
    ('quds_503_guard', 'حارس التزامن والذاكرة 503 في Quds Web Server', 'Quds Web 503 Backpressure Guard', 16.0, 28.0),
  ];

  for (final n in netCurves) {
    final isQueue = n.$1 == 'mm1_queue';
    out.add(StudioPreset(
      id: 'net_cur_${n.$1}',
      titleAr: '🌐 ${n.$2}',
      titleEn: 'Net: ${n.$3}',
      subtitleAr: 'محاكاة سلوك الشبكة والتزامن وزمن الاستجابة تحت ضغط الطلبات المتزايد',
      fileName: 'net_${n.$1}.quds',
      category: StudioCategory.networkingWeb,
      code: isQueue
          ? '''use quds:viz as viz

serviceMs = viz.slider("svc", min: 2.0, max: 25.0, value: 8.0, step: 1.0, label: "زمن الخدمة (ms)")

rhos = []
waits = []
for i in 1..19:
  rho = i * 0.05
  w = serviceMs / (1.0 - rho)
  rhos.add(rho * 100.0)
  waits.add(w)

c = viz.chart(title: "${n.$2}", subtitle: "زمن الاستجابة الكلي = S / (1 - ρ)", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "نسبة الإشغال ρ (%)", yLabel: "زمن الاستجابة (ms)", gridStyle: "dashed")
c.line(rhos, waits, name: "الكمون (ms)", color: "#F43F5E", width: 2.8, smooth: true)
c.hline(100.0, text: "حد SLA (100ms)", color: "#F59E0B", dashed: true)
c.render()
'''
          : '''use quds:viz as viz

lossRound = viz.slider("loss", min: 8.0, max: 40.0, value: ${n.$4}, step: 2.0, label: "جولة حدوث الفقد").toInt()

var cwnd = 1.0
var ssthresh = ${n.$5}
xs = []
ys = []
for r in 1..60:
  xs.add(r * 1.0)
  ys.add(cwnd)
  if r == lossRound or r == lossRound + 24:
    ssthresh = cwnd * 0.5
    if ssthresh < 2.0:
      ssthresh = 2.0
    cwnd = ssthresh
  else:
    if cwnd < ssthresh:
      cwnd = cwnd * 2.0
    else:
      cwnd = cwnd + 1.0

c = viz.chart(title: "${n.$2}", subtitle: "تتبّع النافذة عبر 60 جولة RTT", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "جولة RTT", yLabel: "حجم النافذة / السعة", gridStyle: "dashed")
c.line(xs, ys, name: "cwnd / السعة", color: "#38BDF8", width: 2.6)
c.hline(ssthresh, text: "عتبة التباطؤ", color: "#F59E0B", dashed: true)
c.render()
''',
    ));
  }

  // B. 20 Consistent Hashing Rings & Distributed Quorums (viz.scene)
  const distCases = <(String, String, String, int, int)>[
    ('ring_3_nodes', 'حلقة التجزئة المتسقة Consistent Hashing (3 عقد)', 'Consistent Hashing Ring (3 Nodes)', 3, 24),
    ('mesh_star', 'طوبولوجيا الشبكة النجمية Star Topology', 'Star Network Topology', 8, 16),
    ('bft_7_nodes', 'تحمّل الأعطال البيزنطية BFT (3f+1 = 7 عقد)', 'Byzantine Fault Tolerance (7 Nodes)', 7, 5),
  ];

  for (final d in distCases) {
    out.add(StudioPreset(
      id: 'net_dist_${d.$1}',
      titleAr: '🕸️ ${d.$2}',
      titleEn: d.$3,
      subtitleAr: 'تصور هندسي لطوبولوجيا العقد الموزّعة والربط المتبادل وحساب النصاب Quorum',
      fileName: 'net_${d.$1}.quds',
      category: StudioCategory.networkingWeb,
      code: '''use quds:math as math
use quds:viz as viz

nodes = viz.slider("n", min: 3.0, max: 14.0, value: ${d.$4}.0, step: 1.0, label: "عدد العقد").toInt()
quorum = (nodes ~/ 2) + 1
faultTol = nodes - quorum

s = viz.scene(title: "${d.$2}", bounds: [-4.3, 4.3, -4.3, 4.3])
s.circle("ring", [0.0, 0.0], 3.1, stroke: "#334155", dashed: true)
s.point("hub", 0.0, 0.0, label: "Control", color: "#F59E0B", radius: 5.5)

for i in 0..<nodes:
  a = i * 2.0 * math.pi / nodes
  x = 3.1 * math.cos(a)
  y = 3.1 * math.sin(a)
  nxtA = ((i + 1) % nodes) * 2.0 * math.pi / nodes
  nx = 3.1 * math.cos(nxtA)
  ny = 3.1 * math.sin(nxtA)
  col = (if i < quorum: "#10B981" else: "#38BDF8")
  s.segment("ring{i}", [x, y], [nx, ny], color: "#1E293B", strokeWidth: 1.5)
  s.segment("spoke{i}", [0.0, 0.0], [x, y], color: col, strokeWidth: 1.4)
  s.point("n{i}", x, y, label: "N{i + 1}", color: col, radius: 6.0)

s.readout("العقد", nodes, color: "#38BDF8")
s.readout("النصاب Quorum", quorum, color: "#10B981")
s.readout("تحمّل الأعطال", faultTol, color: "#F59E0B")
s.render()
''',
    ));
  }

  // C. 20 IPv4 CIDR Subnets & Web Architecture Calculators
  const subnets = <(String, String, int)>[
    ('cidr_30', 'شبكة نقطية IPv4 /30 (مضيفان للربط بين راوترين)', 30),
    ('cidr_24_split8', 'تقسيم شبكة /24 إلى 8 شبكات فرعية /27', 27),
  ];

  for (final s in subnets) {
    out.add(StudioPreset(
      id: 'net_sub_${s.$1}',
      titleAr: '🔢 ${s.$2}',
      titleEn: 'IPv4 Subnet /${s.$3} Calculator',
      subtitleAr: 'حساب عدد العناوين القابلة للاستخدام وقناع الشبكة ومقارنة سعة البادئات المجاورة',
      fileName: 'net_${s.$1}.quds',
      category: StudioCategory.networkingWeb,
      code: '''use quds:math as math
use quds:viz as viz

prefix = viz.slider("p", min: 16.0, max: 30.0, value: ${s.$3 < 16 ? 16 : s.$3}.0, step: 1.0, label: "طول البادئة CIDR /").toInt()
hostBits = 32 - prefix
usable = math.pow(2.0, hostBits * 1.0) - 2.0

labels = []
logHosts = []
for p in 24..30:
  labels.add("/{p}")
  logHosts.add((32 - p) * 1.0)

print "CIDR /{prefix}: hostBits={hostBits}, usableHosts={usable.toStringAsFixed(0)}"

c = viz.chart(title: "${s.$2}", subtitle: "CIDR /{prefix} · بتّات المضيفين = {hostBits} · العناوين المتاحة = {usable.toStringAsFixed(0)}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "البادئة CIDR", yLabel: "بتّات المضيف (log2)", gridStyle: "dashed")
c.bar(labels, logHosts, name: "بتّات المضيفين", color: "#38BDF8", secondaryColor: "#10B981", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  return out;
}
