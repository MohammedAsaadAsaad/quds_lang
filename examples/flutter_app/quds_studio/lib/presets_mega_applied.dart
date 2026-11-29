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
    ('atm_density', 'كثافة الهواء في طبقات الغلاف الجوي', 'Atmospheric Air Density Profile', '1.225 * math.exp(-x / 8.4) * k', 'الارتفاع (كم)', 'الكثافة (kg/m³)', 1.0),
    ('wind_betz', 'طاقة توربين الرياح وحدّ بيتز (Betz Limit)', 'Wind Turbine Power Curve (v³)', '0.593 * 0.5 * 1.225 * k * x * x * x / 1000.0', 'سرعة الرياح (م/ث)', 'القدرة (kW)', 1.0),
    ('solar_lat_0', 'الإشعاع الشمسي اليومي عند خط الاستواء', 'Solar Irradiance: Equator (0°)', '1000.0 * k * math.sin(3.14159 * x / 24.0).abs()', 'الساعة', 'W/m²', 1.0),
    ('solar_lat_30', 'الإشعاع الشمسي الصيفي (خط عرض 30°)', 'Solar Irradiance: 30°N Summer', '940.0 * k * math.sin(3.14159 * x / 24.0).abs()', 'الساعة', 'W/m²', 1.0),
    ('solar_lat_60', 'الإشعاع الشمسي القطبي (خط عرض 60°)', 'Solar Irradiance: 60°N', '620.0 * k * math.sin(3.14159 * x / 24.0).abs()', 'الساعة', 'W/m²', 1.0),
    ('tide_spring', 'المدّ والجزر الربيعي Spring Tide (توافق الشمس والقمر)', 'Spring Tide Harmonic Curve', '(1.8 * math.cos(0.505 * x) + 0.85 * math.cos(0.523 * x)) * k', 'الساعة', 'الارتفاع (م)', 1.0),
    ('tide_neap', 'المدّ والجزر المحاقي Neap Tide', 'Neap Tide Harmonic Curve', '(1.4 * math.cos(0.505 * x) - 0.65 * math.cos(0.523 * x)) * k', 'الساعة', 'الارتفاع (م)', 1.0),
    ('seismic_pwave', 'تخميد موجة الزلزال الأولية P-Wave', 'Seismic P-Wave Attenuation', 'math.exp(-0.14 * x) * math.sin(3.2 * x) * k', 'الزمن (ث)', 'المطال', 1.0),
    ('seismic_swave', 'موجة الزلزال الثانوية القصّية S-Wave', 'Seismic S-Wave Shear Pulse', 'math.exp(-0.09 * x) * math.sin(1.9 * x + 0.6) * k', 'الزمن (ث)', 'المطال', 1.0),
    ('co2_keeling', 'منحنى كيلينغ لتراكم CO₂ مع التذبذب الموسمي', 'Keeling Curve CO2 + Seasonal Cycle', '(315.0 + 3.8 * x + 4.5 * math.sin(2.0 * x)) * k', 'العقد', 'ppm CO₂', 1.0),
    ('geothermal_depth', 'التدرج الحراري الأرضي مع العمق (Geothermal)', 'Geothermal Temperature Gradient', '(15.0 + 25.0 * x) * k', 'العمق (كم)', 'الحرارة (°C)', 1.0),
    ('ocean_thermo', 'الميل الحراري للمحيط Thermocline', 'Ocean Thermocline Depth Profile', '(4.0 + 22.0 * math.exp(-x / 5.5)) * k', 'العمق (×100م)', 'الحرارة (°C)', 1.0),
    ('river_hydro', 'هيدروغراف فيضان النهر بعد عاصفة مطرية', 'River Flood Storm Hydrograph', '(12.0 + 42.0 * x * math.exp(-x / 4.2)) * k', 'الساعة', 'التصريف (m³/s)', 1.0),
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
    ('mag_45', 'زلزال محسوس (ريختر 4.5) وحساب البؤرة', 'Earthquake M4.5 Epicenter', 4.5, 65.0),
    ('mag_50', 'زلزال متوسط (ريختر 5.0) وطاقة التحرر', 'Earthquake M5.0 Energy', 5.0, 90.0),
    ('mag_55', 'زلزال فوق المتوسط (ريختر 5.5)', 'Earthquake M5.5 Analysis', 5.5, 115.0),
    ('mag_60', 'زلزال قوي (ريختر 6.0) ومقارنة الطاقة', 'Earthquake M6.0 Strong', 6.0, 140.0),
    ('mag_65', 'زلزال شديد (ريختر 6.5) والمدى الزلزالي', 'Earthquake M6.5 Severe', 6.5, 165.0),
    ('mag_70', 'زلزال كبير (ريختر 7.0) وموجات السطح', 'Earthquake M7.0 Major', 7.0, 190.0),
    ('mag_75', 'زلزال مدمر (ريختر 7.5) وتحذير التسونامي', 'Earthquake M7.5 Tsunami Watch', 7.5, 220.0),
    ('mag_80', 'زلزال عظيم (ريختر 8.0) عبر القشرة الأرضية', 'Earthquake M8.0 Great', 8.0, 260.0),
    ('tsunami_1km', 'سرعة موجة التسونامي في عمق 1 كم', 'Tsunami Velocity (Depth 1km)', 1000.0, 100.0),
    ('tsunami_4km', 'سرعة موجة التسونامي في المحيط (عمق 4 كم)', 'Tsunami Velocity (Depth 4km)', 4000.0, 200.0),
    ('volcano_plume', 'انتشار عمود الرماد البركاني في الستراتوسفير', 'Volcanic Ash Plume Altitude', 18.0, 120.0),
    ('glacier_albedo', 'تأثير البياض Albedo على ذوبان الجليد القطبي', 'Polar Ice Albedo Feedback', 0.82, 85.0),
    ('heat_index', 'مؤشر الحرارة والرطوبة النسبية Heat Index', 'Heat Index & Humidity Curve', 36.0, 75.0),
    ('dew_point', 'حساب نقطة الندى والتكاثف الجوي', 'Dew Point Condensation Curve', 28.0, 60.0),
    ('uv_index', 'مؤشر الأشعة فوق البنفسجية UV خلال النهار', 'Solar UV Index Daily Curve', 10.5, 95.0),
    ('soil_moisture', 'استنزاف رطوبة التربة وجدولة الري الذكي', 'Smart Irrigation Soil Moisture', 65.0, 50.0),
    ('evap_penman', 'التبخر النتحي للمحاصيل الزراعية', 'Crop Evapotranspiration Rate', 6.4, 70.0),
    ('carbon_forest', 'امتصاص الكربون في الغابات عبر 30 عاماً', 'Forest Carbon Sequestration', 14.0, 130.0),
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
    ('water_sector', 'استهلاك المياه حسب القطاعات (%)', 'Global Water Usage by Sector', ['الزراعة', 'الصناعة', 'المنزلي', 'الفاقد'], [69.0, 19.0, 10.0, 2.0]),
    ('co2_transport', 'انبعاثات CO₂ حسب وسيلة النقل (غ/كم)', 'CO2 per km by Transport', ['طائرة', 'سيارة', 'حافلة', 'قطار', 'دراجة'], [255.0, 171.0, 89.0, 35.0, 0.0]),
    ('solar_cities', 'ساعات السطوع الشمسي السنوية بالمدن (×100)', 'Annual Sunshine Hours', ['أسوان', 'الرياض', 'القدس', 'القاهرة', 'لندن'], [38.6, 33.4, 33.1, 34.5, 16.3]),
    ('battery_chem', 'كثافة الطاقة في بطاريات التخزين (Wh/kg)', 'Energy Storage Density', ['رصاص', 'صوديوم', 'LFP', 'NMC', 'حالة صلبة'], [40.0, 150.0, 180.0, 260.0, 420.0]),
    ('ocean_layers', 'نسبة مساحة المحيطات العالمية (%)', 'World Oceans Share (%)', ['الهادئ', 'الأطلسي', 'الهندي', 'الجنوبي', 'الشمالي'], [46.0, 23.0, 20.0, 6.0, 5.0]),
    ('atm_gases', 'تكوين الغلاف الجوي للأرض (%)', 'Earth Atmosphere Composition', ['نيتروجين', 'أكسجين', 'أرغون', 'أخرى'], [78.1, 20.9, 0.93, 0.07]),
    ('recycle_energy', 'توفير الطاقة بإعادة التدوير (%)', 'Recycling Energy Savings %', ['ألمنيوم', 'بلاستيك', 'ورق', 'فولاذ', 'زجاج'], [95.0, 80.0, 65.0, 60.0, 30.0]),
    ('soil_ph_crops', 'الرقم الهيدروجيني المثالي للتربة حسب المحصول', 'Optimal Soil pH by Crop', ['الزيتون', 'القمح', 'البطاطا', 'الحمضيات', 'النخيل'], [7.2, 6.5, 5.6, 6.3, 7.6]),
    ('rainfall_med', 'الهطول المطري الموسمي في حوض المتوسط (مم)', 'Mediterranean Monthly Rain', ['ت2', 'ك1', 'ك2', 'شباط', 'آذار'], [68.0, 118.0, 142.0, 124.0, 82.0]),
    ('wind_beaufort', 'مقياس بوفورت لسرعة الرياح (كم/س)', 'Beaufort Wind Scale (km/h)', ['نسيم', 'معتدل', 'قوي', 'عاصفة', 'إعصار'], [15.0, 32.0, 55.0, 88.0, 125.0]),
    ('crust_elements', 'العناصر الأكثر وفرة في القشرة الأرضية (%)', 'Earth Crust Elements %', ['أكسجين', 'سيليكون', 'ألمنيوم', 'حديد', 'كالسيوم'], [46.6, 27.7, 8.1, 5.0, 3.6]),
    ('river_lengths', 'أطول أنهار العالم (×100 كم)', 'Longest Rivers (×100 km)', ['النيل', 'الأمازون', 'يانغتسي', 'المسيسيبي', 'الفرات'], [66.5, 64.0, 63.0, 62.7, 28.0]),
    ('mountain_peaks', 'أعلى القمم الجبلية (×100 م)', 'Highest Peaks (×100 m)', ['إيفرست', 'K2', 'كليمنجارو', 'توبقال', 'جبل الشيخ'], [88.5, 86.1, 58.9, 41.7, 28.1]),
    ('ev_charging', 'زمن شحن السيارة الكهربائية (دقيقة)', 'EV Charge Time by Power', ['3.7kW', '7.4kW', '22kW', '50kW', '150kW'], [720.0, 360.0, 120.0, 55.0, 22.0]),
    ('green_building', 'توفير استهلاك الطاقة في المباني الخضراء (%)', 'Green Building Savings %', ['العزل', 'LED', 'تكييف ذكي', 'شمسية', 'تظليل'], [32.0, 18.0, 24.0, 35.0, 14.0]),
    ('water_foot', 'البصمة المائية للغذاء (لتر/كغ ×100)', 'Food Water Footprint', ['خضار', 'حبوب', 'دواجن', 'أجبان', 'لحم بقر'], [3.2, 16.4, 43.2, 50.6, 154.0]),
    ('solar_eff', 'كفاءة تقنيات الخلايا الشمسية (%)', 'Solar Cell Efficiency %', ['رقيقة', 'متعددة', 'أحادية', 'PERC', 'بيروفسكايت'], [13.0, 17.5, 22.4, 24.5, 31.0]),
    ('urban_heat', 'ظاهرة الجزيرة الحرارية الحضرية (°C)', 'Urban Heat Island Effect', ['ريف', 'ضاحية', 'حديقة', 'وسط مدينة', 'صناعي'], [26.0, 28.5, 27.2, 31.8, 33.4]),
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
    ('maqam_bayati', 'مقام البياتي الأصيل (الترددات Hz)', 'Arabic Maqam Bayati Scale', [0, 150, 300, 500, 700, 800, 1000, 1200]),
    ('maqam_hijaz', 'مقام الحجاز الشرقي (قفزة 1.5 تون)', 'Arabic Maqam Hijaz Scale', [0, 100, 400, 500, 700, 800, 1000, 1200]),
    ('maqam_nahawand', 'مقام النهاوند العاطفي', 'Arabic Maqam Nahawand Scale', [0, 200, 300, 500, 700, 800, 1100, 1200]),
    ('maqam_kurd', 'مقام الكرد الحديث', 'Arabic Maqam Kurd Scale', [0, 100, 300, 500, 700, 800, 1000, 1200]),
    ('maqam_saba', 'مقام الصبا الحزين', 'Arabic Maqam Saba Scale', [0, 150, 300, 400, 700, 800, 1000, 1200]),
    ('maqam_ajam', 'مقام العجم (السلم الكبير)', 'Arabic Maqam Ajam (Major)', [0, 200, 400, 500, 700, 900, 1100, 1200]),
    ('maqam_sikah', 'مقام السيكاه الشرقي', 'Arabic Maqam Sikah Scale', [0, 150, 350, 550, 700, 850, 1050, 1200]),
    ('maqam_hijazkar', 'مقام الحجاز كار', 'Arabic Maqam Hijazkar Scale', [0, 100, 400, 500, 700, 800, 1100, 1200]),
    ('maqam_nawaathar', 'مقام النوى أثر', 'Arabic Maqam Nawa Athar', [0, 200, 300, 600, 700, 800, 1100, 1200]),
    ('scale_pentatonic', 'السلم الخماسي Pentatonic العالمي', 'Pentatonic Musical Scale', [0, 200, 400, 700, 900, 1200, 1400, 1600]),
    ('scale_blues', 'سلم البلوز Blues Scale', 'Blues Hexatonic Scale', [0, 300, 500, 600, 700, 1000, 1200, 1500]),
    ('scale_dorian', 'المقام الدوريان Dorian Mode', 'Dorian Modal Scale', [0, 200, 300, 500, 700, 900, 1000, 1200]),
    ('scale_lydian', 'المقام الليديان Lydian Mode', 'Lydian Modal Scale', [0, 200, 400, 600, 700, 900, 1100, 1200]),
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
    ('2_3', 'ليساجو التوافقي 2:3 (الخامسة التامة)', 2.0, 3.0, 0.78),
    ('3_4', 'ليساجو التوافقي 3:4 (الرابعة التامة)', 3.0, 4.0, 1.10),
    ('3_5', 'ليساجو التوافقي 3:5 (السادسة الكبرى)', 3.0, 5.0, 0.52),
    ('4_5', 'ليساجو التوافقي 4:5 (الثالثة الكبرى)', 4.0, 5.0, 0.90),
    ('5_6', 'ليساجو التوافقي 5:6 (الثالثة الصغرى)', 5.0, 6.0, 1.25),
    ('5_7', 'ليساجو التوافقي 5:7 (نسبة وتريّة)', 5.0, 7.0, 0.40),
    ('3_7', 'ليساجو التوافقي 3:7 المتشابك', 3.0, 7.0, 0.65),
    ('4_7', 'ليساجو التوافقي 4:7 المزدوج', 4.0, 7.0, 1.05),
    ('5_8', 'ليساجو التوافقي 5:8 الذهبي', 5.0, 8.0, 0.80),
    ('2_5', 'ليساجو 2:5 الفراشي', 2.0, 5.0, 1.20),
    ('3_8', 'ليساجو 3:8 النجمي', 3.0, 8.0, 0.45),
    ('5_9', 'ليساجو 5:9 المعقّد', 5.0, 9.0, 0.70),
    ('7_8', 'ليساجو 7:8 الموجي', 7.0, 8.0, 1.35),
    ('1_3', 'ليساجو 1:3 التوافقي الثالث', 1.0, 3.0, 0.95),
    ('1_4', 'ليساجو 1:4 المزدوج', 1.0, 4.0, 1.15),
    ('2_7', 'ليساجو 2:7 الحلزوني', 2.0, 7.0, 0.60),
    ('4_9', 'ليساجو 4:9 التماثلي', 4.0, 9.0, 0.85),
    ('6_7', 'ليساجو 6:7 المتقارب', 6.0, 7.0, 1.40),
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
    ('phyllo_pinecone', 'توزيع حراشف الصنوبر اللولبي', 'Pinecone Phyllotaxis Spiral', 100, 137.3),
    ('phyllo_cactus', 'ترتيب أشواك الصبار الحلزوني', 'Cactus Spiral Phyllotaxis', 90, 138.2),
    ('phyllo_daisy', 'قلب زهرة الأقحوان بالزاوية الذهبية', 'Daisy Floret Spiral', 140, 137.508),
    ('phyllo_136', 'تحوّل النمط عند زاوية 136.5°', 'Divergence Angle 136.5° Pattern', 110, 136.5),
    ('phyllo_139', 'تحوّل النمط عند زاوية 139.0°', 'Divergence Angle 139.0° Pattern', 110, 139.0),
    ('phyllo_99', 'الزاوية اللوكاسية 99.5° (Lucas Spiral)', 'Lucas Angle 99.5° Spiral', 110, 99.5),
    ('phyllo_151', 'النمط التوليدي عند 151.1°', 'Generative Spiral 151.1°', 110, 151.1),
    ('euclid_3_8', 'إيقاع إقليدي E(3,8) — الإيقاع الكوبي Tresillo', 'Euclidean Rhythm E(3,8) Tresillo', 8, 3.0),
    ('euclid_5_8', 'إيقاع إقليدي E(5,8) — الإيقاع الكوبي Cinquillo', 'Euclidean Rhythm E(5,8) Cinquillo', 8, 5.0),
    ('euclid_5_12', 'إيقاع إقليدي E(5,12) — المقسوم/الأفريقي', 'Euclidean Rhythm E(5,12)', 12, 5.0),
    ('euclid_7_12', 'إيقاع إقليدي E(7,12) — إيقاع السماعي المركّب', 'Euclidean Rhythm E(7,12)', 12, 7.0),
    ('euclid_5_16', 'إيقاع إقليدي E(5,16) — البوسا نوفا', 'Euclidean Rhythm E(5,16) Bossa', 16, 5.0),
    ('euclid_7_16', 'إيقاع إقليدي E(7,16) — السامبا', 'Euclidean Rhythm E(7,16) Samba', 16, 7.0),
    ('euclid_9_16', 'إيقاع إقليدي E(9,16) — إيقاع شرقي معقد', 'Euclidean Rhythm E(9,16)', 16, 9.0),
    ('circle_fifths', 'دائرة الخامسات الموسيقية Circle of Fifths', 'Circle of Fifths Geometry', 12, 7.0),
    ('rose_k5', 'وردة بولار التوليدية (5 بتلات)', 'Generative Polar Rose k=5', 100, 5.0),
    ('rose_k7', 'وردة بولار التوليدية (7 بتلات)', 'Generative Polar Rose k=7', 100, 7.0),
    ('rose_k9', 'وردة بولار التوليدية (9 بتلات)', 'Generative Polar Rose k=9', 120, 9.0),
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
    ('cruise_car', 'مثبت سرعة السيارة الذكي Cruise Control', 'PID: Automotive Cruise Control', 1.2, 0.40, 0.20),
    ('oven_temp', 'التحكم الحراري في فرن صناعي دقيق', 'PID: Industrial Thermal Oven', 0.9, 0.25, 0.30),
    ('robot_joint', 'توجيه مفصل الذراع الروبوتية بدقة 0.1°', 'PID: Robotic Arm Joint Servo', 2.4, 0.30, 0.70),
    ('segway_bal', 'توازن الروبوت ذي العجلتين Self-Balancing', 'PID: Two-Wheel Balancer', 2.8, 0.20, 0.85),
    ('line_follow', 'روبوت تتبّع الخط الأسود Line Follower', 'PID: Autonomous Line Follower', 1.6, 0.15, 0.45),
    ('tank_level', 'ضبط مستوى السائل في خزان كيميائي', 'PID: Chemical Tank Level', 1.1, 0.30, 0.25),
    ('gimbal_cam', 'تثبيت كاميرا الدرون (Gimbal Stabilization)', 'PID: Camera Gimbal Lock', 2.2, 0.25, 0.65),
    ('hvac_room', 'تحكم تكييف ذكي بمبنى موفّر للطاقة', 'PID: Smart HVAC Climate', 0.8, 0.20, 0.15),
    ('underdamped', 'استجابة PID ناقصة التخميد (تجاوز Overshoot)', 'PID: Underdamped Overshoot', 3.4, 0.60, 0.15),
    ('overdamped', 'استجابة PID زائدة التخميد (بطيئة ومستقرة)', 'PID: Overdamped Smooth', 0.55, 0.08, 0.60),
    ('critical_damp', 'استجابة PID حرجة التخميد (أسرع استقرار بلا تجاوز)', 'PID: Critically Damped Ideal', 1.7, 0.28, 0.62),
    ('p_only_offset', 'تحكم P فقط وظاهرة الخطأ الدائم Steady-State Error', 'P-Only Controller Offset', 1.5, 0.0, 0.0),
    ('pi_controller', 'تحكم PI لإزالة الخطأ الدائم في المحركات', 'PI Motor Speed Controller', 1.4, 0.45, 0.0),
    ('pd_fast', 'تحكم PD السريع للتثبيت الميكانيكي', 'PD Fast Mechanical Damping', 2.1, 0.0, 0.65),
    ('rocket_tv', 'توجيه دفع الصاروخ العمودي عند الهبوط', 'PID: Rocket Vertical Landing', 2.6, 0.22, 0.80),
    ('solar_track', 'متتبّع الألواح الشمسية ثنائي المحور', 'PID: Solar Dual-Axis Tracker', 1.3, 0.25, 0.40),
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
    ('ik_welding', 'ذراع لحام صناعية في مصنع سيارات', 'Industrial Welding Arm IK', 2.4, 1.7, 2.2, 2.1),
    ('ik_surgical', 'ذراع جراحية دقيقة بحركة ميكرومترية', 'Surgical Precision Arm IK', 2.0, 1.6, 1.8, 1.9),
    ('ik_3d_printer', 'رأس طابعة ثلاثية الأبعاد بنمط SCARA', 'SCARA 3D Printer Arm', 2.1, 2.0, 2.5, 1.2),
    ('ik_warehouse', 'ذراع فرز الطرود في المستودعات الذكية', 'Warehouse Sorting Arm IK', 2.3, 1.9, -1.8, 2.2),
    ('ik_agri_harvest', 'ذراع قطف الثمار الزراعية الذكية', 'Agri-Bot Fruit Harvester IK', 2.2, 1.7, -2.2, 1.6),
    ('ik_space_canadarm', 'الذراع الفضائية لمحطة الفضاء ISS', 'ISS Canadarm Space Reach', 2.5, 2.0, 2.8, 2.0),
    ('ik_lab_pipette', 'ذراع مختبر لتحضير العينات الطبية', 'Lab Pipetting Robot Arm', 1.9, 1.6, 1.5, 1.8),
    ('ik_reach_edge', 'حدود مساحة العمل القصوى Workspace Singularity', 'Workspace Boundary Singularity', 2.1, 1.8, 3.6, 1.1),
    ('ik_elbow_up', 'مقارنة وضعية المرفق للأعلى وللأسفل', 'Elbow-Up vs Elbow-Down IK', 2.2, 1.8, 2.0, 1.8),
    ('ik_pcb_solder', 'ذراع لحام الدوائر الإلكترونية PCB', 'PCB Soldering Robot Arm', 2.0, 1.7, -1.5, 2.0),
    ('ik_paint_spray', 'ذراع طلاء السيارات بمسار متوازن', 'Spray Painting Robot Arm', 2.3, 1.8, 1.9, 2.4),
    ('ik_chess_bot', 'ذراع روبوت الشطرنج فوق الرقعة', 'Chess-Playing Robot Arm', 2.1, 1.7, -2.0, 1.4),
    ('ik_coffee_barista', 'ذراع باريستا آلية لتحضير القهوة', 'Robotic Barista Arm IK', 1.9, 1.8, 2.1, 1.5),
    ('ik_underwater_rov', 'ذراع غواصة ROV لصيانة الكابلات البحرية', 'Subsea ROV Manipulator', 2.4, 1.8, -2.4, -1.2),
    ('ik_mine_disposal', 'ذراع روبوت تفكيك الألغام الآمن', 'EOD Safe Manipulator Arm', 2.3, 1.9, 2.7, -0.8),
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
    ('kalman_radar', 'مرشّح كالمان لتقدير مسافة الرادار', 'Kalman Filter: Radar Range', 0.08, 1.8),
    ('kalman_drone_z', 'مرشّح كالمان لدمج البارومتر والدرون', 'Kalman Filter: Drone Altitude', 0.03, 1.1),
    ('kalman_battery', 'مرشّح كالمان لتقدير شحن البطارية SoC', 'Kalman Filter: Battery SoC', 0.02, 0.9),
    ('kalman_lane', 'مرشّح كالمان لتثبيت مسار السيارة الذاتية', 'Kalman Filter: Self-Driving Lane', 0.06, 1.3),
    ('kalman_temp', 'مرشّح كالمان لحساس حرارة صناعي مشوّش', 'Kalman Filter: Noisy Thermocouple', 0.04, 1.6),
    ('kalman_sonar', 'مرشّح كالمان لحساس المسافة فوق الصوتي', 'Kalman Filter: Ultrasonic Sonar', 0.07, 1.5),
    ('kalman_fast_q', 'مرشّح كالمان بضوضاء عملية عالية Q', 'Kalman Filter: High Process Noise Q', 0.35, 1.2),
    ('kalman_low_r', 'مرشّح كالمان بحساس عالي الدقة (R منخفض)', 'Kalman Filter: High-Precision Sensor', 0.05, 0.3),
    ('kalman_high_r', 'مرشّح كالمان بحساس ضعيف الدقة (R مرتفع)', 'Kalman Filter: Heavy Sensor Noise R', 0.03, 3.2),
    ('motion_trap', 'ملف السرعة شبه المنحرف للمحركات الخطوية', 'Trapezoidal Motion Velocity Profile', 0.10, 0.8),
    ('motion_scurve', 'ملف التسارع الناعم S-Curve (منع الاهتزاز)', 'S-Curve Jerk-Limited Profile', 0.06, 0.6),
    ('diff_circle', 'أودوميتري روبوت تفاضلي في مسار دائري', 'Diff-Drive Circular Odometry', 0.04, 0.9),
    ('diff_fig8', 'تتبّع مسار رقم 8 لروبوت مستقل', 'Autonomous Figure-8 Path Tracker', 0.05, 1.0),
    ('potential_field', 'الحقل الكامن لتفادي العوائق للروبوتات', 'Potential Field Obstacle Avoidance', 0.08, 1.2),
    ('pure_pursuit', 'خوارزمية Pure Pursuit لتوجيه المركبات', 'Pure Pursuit Steering Control', 0.05, 1.1),
    ('dead_reckon', 'انجراف الملاحة التقديرية Dead Reckoning', 'Dead Reckoning Drift Correction', 0.09, 1.5),
    ('slam_landmark', 'تقليل عدم اليقين عند رصد معلم SLAM', 'SLAM Landmark Covariance Drop', 0.04, 1.3),
    ('torque_limit', 'تحديد العزم الأقصى لحماية المحرك المؤازر', 'Servo Torque Saturation Guard', 0.05, 0.9),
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
    ('tcp_reno', 'خوارزمية TCP Reno والاسترداد السريع', 'TCP Reno Fast Recovery', 20.0, 32.0),
    ('tcp_cubic', 'خوارزمية TCP CUBIC في الخوادم الحديثة', 'TCP CUBIC High-BDP Window', 24.0, 36.0),
    ('mm1_queue', 'نظرية الطوابير M/M/1: انفجار التأخير عند 90%', 'M/M/1 Queue Latency Explosion', 0.85, 10.0),
    ('token_bucket_api', 'دلو الرموز Token Bucket لحماية API (HTTP 429)', 'API Token Bucket Rate Limiter', 15.0, 25.0),
    ('leaky_bucket', 'دلو التسريب Leaky Bucket لتنعيم الذروة', 'Leaky Bucket Traffic Shaper', 12.0, 22.0),
    ('exp_backoff', 'إعادة المحاولة الأسّية Exponential Backoff مع Jitter', 'Exponential Backoff + Jitter', 10.0, 20.0),
    ('circuit_breaker', 'قاطع الدائرة Circuit Breaker للخدمات المصغّرة', 'Microservice Circuit Breaker', 14.0, 26.0),
    ('cache_zipf', 'نسبة إصابة الكاش LRU مع توزيع Zipf', 'LRU Cache Hit Ratio (Zipf)', 18.0, 30.0),
    ('cdn_edge', 'خفض زمن الاستجابة باستخدام شبكة CDN الطرفية', 'CDN Edge Latency Reduction', 16.0, 24.0),
    ('bdp_pipe', 'حاصل النطاق والتأخير Bandwidth-Delay Product', 'Bandwidth-Delay Product Sizing', 22.0, 34.0),
    ('http2_mux', 'تعدد الإرسال HTTP/2 مقابل HTTP/1.1 المتسلسل', 'HTTP/2 Multiplexing Speedup', 18.0, 28.0),
    ('gzip_ratio', 'توفير النطاق الترددي بضغط Gzip في قدس ويب', 'Gzip Bandwidth Savings Curve', 14.0, 26.0),
    ('ws_heartbeat', 'استقرار اتصالات WebSocket وSSE تحت الحمل', 'SSE & WebSocket Keep-Alive', 20.0, 30.0),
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
    ('ring_5_nodes', 'حلقة التجزئة المتسقة Consistent Hashing (5 عقد)', 'Consistent Hashing Ring (5 Nodes)', 5, 30),
    ('ring_8_nodes', 'حلقة التجزئة المتسقة Consistent Hashing (8 عقد)', 'Consistent Hashing Ring (8 Nodes)', 8, 36),
    ('ring_12_nodes', 'حلقة التجزئة المتسقة (12 عقدة + توزيع الحمل)', 'Consistent Hashing Ring (12 Nodes)', 12, 42),
    ('raft_3_quorum', 'إجماع Raft على 3 عقد (يتحمل سقوط عقدة واحدة)', 'Raft Quorum: 3-Node Cluster', 3, 2),
    ('raft_5_quorum', 'إجماع Raft على 5 عقد (يتحمل سقوط عقدتين)', 'Raft Quorum: 5-Node Cluster', 5, 3),
    ('raft_7_quorum', 'إجماع Raft على 7 عقد (يتحمل سقوط 3 عقد)', 'Raft Quorum: 7-Node Cluster', 7, 4),
    ('raft_9_quorum', 'إجماع Raft عالي الاعتمادية (9 عقد)', 'Raft Quorum: 9-Node Cluster', 9, 5),
    ('lb_round_robin', 'موازن الأحمال Round-Robin على 6 خوادم', 'Load Balancer: 6-Node Round-Robin', 6, 30),
    ('lb_weighted', 'موازن الأحمال الموزون Weighted LB', 'Weighted Load Balancer Topology', 5, 25),
    ('mesh_star', 'طوبولوجيا الشبكة النجمية Star Topology', 'Star Network Topology', 8, 16),
    ('mesh_full', 'الشبكة المتشابكة الكاملة Full Mesh (6 عقد)', 'Full Mesh Topology (6 Nodes)', 6, 15),
    ('cdn_pops', 'توزيع نقاط حضور CDN حول العالم (10 PoPs)', 'Global 10-PoP CDN Mesh', 10, 20),
    ('sharding_4', 'تقسيم قواعد البيانات Sharding (4 شظايا)', 'Database Sharding (4 Shards)', 4, 24),
    ('sharding_8', 'تقسيم قواعد البيانات Sharding (8 شظايا)', 'Database Sharding (8 Shards)', 8, 32),
    ('quds_cluster_4', 'عنقود Quds Web Isolate Workers (4 أنوية)', 'Quds Web 4-Worker Cluster', 4, 20),
    ('quds_cluster_8', 'عنقود Quds Web Isolate Workers (8 أنوية)', 'Quds Web 8-Worker Cluster', 8, 32),
    ('quds_ipc_hub', 'بنية قنوات IPC المعزولة في quds web panel', 'Quds Web Panel IPC Hub Topology', 5, 10),
    ('gossip_proto', 'انتشار رسائل بروتوكول Gossip بين 10 عقد', 'Gossip Protocol Propagation', 10, 25),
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
    ('cidr_29', 'شبكة مكتب صغير IPv4 /29 (6 مضيفين)', 29),
    ('cidr_28', 'شبكة خوادم DMZ فرعية IPv4 /28 (14 مضيفاً)', 28),
    ('cidr_27', 'شبكة قسم عمل IPv4 /27 (30 مضيفاً)', 27),
    ('cidr_26', 'شبكة طابق شركة IPv4 /26 (62 مضيفاً)', 26),
    ('cidr_25', 'نصف شبكة Class C — IPv4 /25 (126 مضيفاً)', 25),
    ('cidr_24', 'الشبكة المنزلية القياسية IPv4 /24 (254 مضيفاً)', 24),
    ('cidr_23', 'شبكة حرم جامعي متوسطة IPv4 /23 (510 مضيفين)', 23),
    ('cidr_22', 'شبكة مؤسسة IPv4 /22 (1022 مضيفاً)', 22),
    ('cidr_21', 'شبكة سحابية VPC فرعية IPv4 /21 (2046 مضيفاً)', 21),
    ('cidr_20', 'شبكة مركز بيانات IPv4 /20 (4094 مضيفاً)', 20),
    ('cidr_19', 'شبكة إقليمية IPv4 /19 (8190 مضيفاً)', 19),
    ('cidr_18', 'شبكة مزوّد خدمة صغير IPv4 /18 (16382 مضيفاً)', 18),
    ('cidr_17', 'نصف شبكة Class B — IPv4 /17 (32766 مضيفاً)', 17),
    ('cidr_16', 'شبكة Class B الكاملة IPv4 /16 (65534 مضيفاً)', 16),
    ('cidr_12', 'نطاق خاص 172.16.0.0/12 (RFC 1918)', 12),
    ('cidr_10', 'نطاق CGNAT 100.64.0.0/10 (Tailscale/ISP)', 10),
    ('cidr_8', 'نطاق خاص 10.0.0.0/8 (16.7 مليون مضيف)', 8),
    ('cidr_24_split4', 'تقسيم شبكة /24 إلى 4 شبكات فرعية /26', 26),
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
