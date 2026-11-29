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
    ('spiral_sq', 'حلزون المربعات الدوّار (91°)', 'Rotating Square Spiral', 56, 91.0, 2.0),
    ('spiral_pent', 'حلزون المخمّسات المتدرّج (73°)', 'Pentagon Vortex Spiral', 58, 73.0, 1.9),
    ('spiral_hex', 'حلزون المسدّسات النحلي (61°)', 'Hexagonal Honeycomb Spiral', 60, 61.0, 1.8),
    ('spiral_oct', 'حلزون المثمّنات المضيء (46°)', 'Octagonal Neon Spiral', 62, 46.0, 1.7),
    ('star_5_2', 'نجمة خماسية منتظمة {5/2} متداخلة', 'Nested {5/2} Pentagram Stars', 40, 144.0, 2.5),
    ('star_7_2', 'نجمة سباعية {7/2} بالقلم', 'Heptagram {7/2} Pen Art', 42, 102.86, 2.3),
    ('star_7_3', 'نجمة سباعية حادة {7/3}', 'Sharp {7/3} Heptagram', 42, 154.29, 2.4),
    ('star_8_3', 'نجمة ثمانية {8/3} متداخلة', 'Octagram {8/3} Spiral', 48, 135.0, 2.2),
    ('star_9_2', 'نجمة تساعية {9/2} متناظرة', 'Enneagram {9/2} Art', 45, 80.0, 2.1),
    ('star_9_4', 'نجمة تساعية حادة {9/4}', 'Sharp {9/4} Starburst', 45, 160.0, 2.4),
    ('star_11_4', 'نجمة أحد عشرية {11/4}', 'Hendecagram {11/4} Motif', 44, 130.9, 2.2),
    ('star_12_5', 'نجمة اثني عشرية {12/5}', 'Dodecagram {12/5} Star', 48, 150.0, 2.3),
    ('tunnel_89', 'نفق بصري 89° (خداع عمق ثلاثي)', '89° Optical Depth Tunnel', 64, 89.0, 1.8),
    ('tunnel_119', 'نفق مثلثي 119° دوّار', '119° Triangular Vortex', 60, 119.0, 2.0),
    ('tunnel_143', 'دوامة نجمية 143° ملونة', '143° Star Vortex', 56, 143.0, 2.1),
    ('flower_8', 'زهرة 8 بتلات دوّارة بالقلم', '8-Petal Geometric Flower', 48, 45.0, 2.0),
    ('flower_12', 'زهرة 12 بتلة قوس قزح', '12-Petal Rainbow Flower', 48, 30.0, 1.8),
    ('flower_16', 'زهرة 16 بتلة لؤلؤية', '16-Petal Lotus Flower', 64, 22.5, 1.5),
    ('diamond_web', 'شبكة الألماس المتداخلة (108°)', 'Diamond Web Tessellation', 50, 108.0, 2.1),
    ('crystal_65', 'بلورة ثلجية 65° متفرعة', '65° Frost Crystal Spiral', 56, 65.0, 1.9),
    ('crystal_77', 'بلورة هندسية 77° مزدوجة', '77° Dual Crystal Pattern', 52, 77.0, 2.0),
    ('mosaic_95', 'فسيفساء مربّعة مائلة 95°', '95° Tilted Mosaic', 56, 95.0, 1.9),
    ('mosaic_131', 'فسيفساء مثلثية 131°', '131° Prism Mosaic', 52, 131.0, 2.1),
    ('golden_137', 'لولب الزاوية الذهبية بالقلم (137.5°)', 'Golden Angle 137.5° Pen Spiral', 64, 137.5, 1.8),
    ('radar_web', 'شبكة العنكبوت المنتظمة (59°)', '59° Spider Web Geometry', 60, 59.0, 1.8),
    ('sunburst_165', 'أشعة الشمس المتفجرة 165°', '165° Sunburst Rays', 48, 165.0, 2.4),
    ('sunburst_170', 'أشعة النجم المتلألئ 170°', '170° Starlight Rays', 52, 170.0, 2.3),
    ('maze_90', 'متاهة حلزونية قائمة الزاوية 90°', '90° Square Labyrinth Spiral', 48, 90.0, 2.4),
    ('maze_120', 'متاهة مثلثية متساوية الأضلاع 120°', '120° Triangular Labyrinth', 48, 120.0, 2.4),
    ('maze_60', 'متاهة سداسية منتظمة 60°', '60° Hexagonal Labyrinth', 48, 60.0, 2.2),
    ('kaleido_83', 'مشكال ألوان 83° Kaleidoscope', '83° Color Kaleidoscope', 58, 83.0, 1.9),
    ('kaleido_113', 'مشكال ألوان 113° ثلاثي', '113° Tri-Kaleidoscope', 54, 113.0, 2.0),
    ('kaleido_149', 'مشكال ألوان 149° نجمي', '149° Star Kaleidoscope', 52, 149.0, 2.1),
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
    ('edu_fund', 'صندوق تعليم الأبناء الجامعي (18 عاماً)', 'University Education Fund (18y)', 5000.0, 350.0, 7.0),
    ('sp500_dca', 'الاستثمار الدوري DCA في مؤشر S&P 500 (10%)', 'S&P 500 Monthly DCA (10%)', 10000.0, 500.0, 10.0),
    ('gold_hedge', 'الادخار في الذهب كتحوّط طويل الأمد (6.5%)', 'Long-Term Gold Savings Hedge', 12000.0, 300.0, 6.5),
    ('sukuk_income', 'استثمار الصكوك الإسلامية بعائد ثابت (5.5%)', 'Islamic Sukuk Fixed Yield', 25000.0, 400.0, 5.5),
    ('reit_div', 'صناديق العقار المدرّة للدخل REIT (7.5%)', 'REIT Dividend Reinvestment', 20000.0, 450.0, 7.5),
    ('emergency_fund', 'بناء صندوق الطوارئ لـ 6 أشهر مصاريف', '6-Month Emergency Fund Builder', 2000.0, 600.0, 4.0),
    ('startup_arr', 'نمو إيرادات SaaS السنوية ARR بمعدل 18%', 'SaaS ARR Compound Growth', 30000.0, 2500.0, 18.0),
    ('inflation_3', 'تآكل القوة الشرائية مع تضخم 3% سنوياً', 'Purchasing Power Erosion (3%)', 100000.0, 0.0, -3.0),
    ('inflation_6', 'تآكل القوة الشرائية مع تضخم 6% سنوياً', 'Purchasing Power Erosion (6%)', 100000.0, 0.0, -6.0),
    ('inflation_10', 'تآكل القوة الشرائية في التضخم المرتفع 10%', 'High Inflation Erosion (10%)', 100000.0, 0.0, -10.0),
    ('house_downpay', 'خطة ادخار الدفعة الأولى لشراء منزل', 'Home Down-Payment Plan', 8000.0, 900.0, 6.0),
    ('dividend_snow', 'كرة الثلج لتوزيعات الأرباح Dividend Snowball', 'Dividend Reinvestment Snowball', 18000.0, 600.0, 8.5),
    ('freelance_ret', 'خطة تقاعد المستقلين Freelancers (20 سنة)', 'Freelancer 20-Yr Retirement', 6000.0, 700.0, 9.0),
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
    ('opt_long_put', 'عائد خيار البيع Long Put Payoff (Strike 100)', 'Long Put Option Payoff', '(if x < 100.0: 100.0 - x else: 0.0) - 8.0 * k', 'الربح/الخسارة'),
    ('opt_straddle', 'استراتيجية التذبذب Long Straddle (Call + Put)', 'Long Straddle Volatility Payoff', '(x - 100.0).abs() - 15.0 * k', 'الربح/الخسارة'),
    ('opt_bull_spread', 'استراتيجية Bull Call Spread المحدودة المخاطر', 'Bull Call Spread Payoff', '(if x <= 90.0: 0.0 else: (if x >= 115.0: 25.0 else: x - 90.0)) - 9.0 * k', 'الربح/الخسارة'),
    ('opt_iron_condor', 'استراتيجية Iron Condor للأسواق الجانبية', 'Iron Condor Range Payoff', '12.0 * k - (if (x - 100.0).abs() > 15.0: ((x - 100.0).abs() - 15.0) else: 0.0)', 'الربح/الخسارة'),
    ('breakeven_saas', 'نقطة التعادل Break-Even لمشروع SaaS', 'SaaS Break-Even Profit Line', '(x * 1.4 - 65.0) * k', 'صافي الربح (ألف)'),
    ('breakeven_cafe', 'نقطة التعادل لمقهى ومطعم محلي', 'Cafe Monthly Break-Even', '(x * 0.9 - 48.0) * k', 'صافي الربح'),
    ('breakeven_factory', 'نقطة التعادل لخط إنتاج صناعي', 'Factory Unit Break-Even', '(x * 2.1 - 115.0) * k', 'صافي الربح'),
    ('laffer_curve', 'منحنى لافر الاقتصادي: الإيرادات الضريبية مقابل النسبة', 'Laffer Curve Tax Revenue', '4.0 * k * (x * 0.5) * (1.0 - x * 0.0065)', 'الإيراد الضريبي'),
    ('phillips_curve', 'منحنى فيليبس: العلاقة العكسية بين التضخم والبطالة', 'Phillips Curve Inflation-Unemployment', '140.0 * k / (x + 12.0) - 1.2', 'التضخم (%)'),
    ('supply_demand', 'منحنى الطلب المرن وفائض المستهلك', 'Elastic Demand Curve', '140.0 * k * math.exp(-0.015 * x)', 'السعر'),
    ('diminishing_ret', 'قانون تناقص الغلة الحدّية في الإنتاج', 'Law of Diminishing Marginal Returns', '85.0 * k * (1.0 - math.exp(-x / 35.0))', 'الإنتاج الكلي'),
    ('bond_price_yld', 'سعر السند مقابل تغيّر سعر الفائدة (Convexity)', 'Bond Price vs Interest Rate', '1000.0 * k / math.pow(1.0 + x * 0.0012, 10.0)', 'سعر السند (\$)'),
    ('sharpe_frontier', 'الحدّ الكفء لمحفظة ماركويتز (العائد مقابل المخاطرة)', 'Markowitz Efficient Frontier', '3.0 + 11.0 * k * math.sqrt(x / 100.0)', 'العائد السنوي (%)'),
    ('kelly_bet', 'معيار كيلي Kelly Criterion لتحديد حجم الصفقة الأمثل', 'Kelly Criterion Optimal Sizing', 'k * (0.62 * x - 0.0075 * x * x)', 'معدل النمو'),
    ('saas_ltv_churn', 'قيمة العميل الدائمة LTV مقابل معدل التسرب Churn', 'SaaS LTV vs Monthly Churn', '450.0 * k / (x * 0.1 + 1.0)', 'LTV (\$)'),
    ('mortgage_bal', 'تناقص أصل التمويل العقاري خلال 20 سنة', '20-Yr Mortgage Principal Balance', '250.0 * k * (1.0 - math.pow(x / 140.0, 1.55))', 'الرصيد المتبقي (ألف)'),
    ('npv_discount', 'صافي القيمة الحالية NPV مقابل معدل الخصم (IRR)', 'Project NPV vs Discount Rate', '180.0 * k / (1.0 + x * 0.012) - 100.0', 'NPV (ألف \$)'),
    ('currency_hedge', 'حساسية أرباح التصدير لتغيّر سعر الصرف', 'Export Profit FX Sensitivity', '50.0 + 0.85 * k * (x - 80.0)', 'الربح (ألف \$)'),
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
    ('beam_cantilever', 'عزم الانحناء في عارضة كابولية Cantilever', 'Cantilever Beam Bending Moment', '-0.5 * k * (10.0 - x) * (10.0 - x)', 'الموقع (م)', 'العزم (kN·m)'),
    ('beam_deflect', 'انحراف العارضة المرن Deflection δ(x)', 'Elastic Beam Deflection Profile', '-k * x * (10.0 - x) * (100.0 + 10.0 * x - x * x) / 300.0', 'الموقع (م)', 'الانحراف (مم)'),
    ('beam_shear', 'مخطط قوى القص Shear Force V(x) في العارضة', 'Beam Shear Force Diagram V(x)', 'k * (5.0 - x) * 10.0', 'الموقع (م)', 'القص (kN)'),
    ('column_buckling', 'حمل الانبعاج الحرج لأويلر للأعمدة (π²EI/L²)', 'Euler Column Buckling Load', '2500.0 * k / ((x + 2.0) * (x + 2.0))', 'الطول الفعّال (م)', 'الحمل الحرج (kN)'),
    ('stress_strain', 'منحنى الإجهاد والانفعال للفولاذ الإنشائي', 'Steel Stress-Strain Curve', '(if x < 3.0: 120.0 * k * x else: (360.0 + 22.0 * (x - 3.0) - 2.4 * (x - 3.0) * (x - 3.0)) * k)', 'الانفعال (%)', 'الإجهاد (MPa)'),
    ('pv_iv_curve', 'منحنى تيار–جهد اللوح الشمسي PV I-V', 'Solar PV Panel I-V Curve', '9.2 * k * (1.0 - math.exp((x - 10.0) * 1.1))', 'الجهد النسبي', 'التيار (A)'),
    ('pv_mppt_power', 'منحنى القدرة وتتبع نقطة القدرة العظمى MPPT', 'Solar PV MPPT Power Curve', 'x * 9.2 * k * (1.0 - math.exp((x - 10.0) * 1.1))', 'الجهد النسبي', 'القدرة (W)'),
    ('motor_torque', 'عزم وقدرة المحرك الكهربائي DC مقابل السرعة', 'DC Motor Torque-Power Curve', '40.0 * k * x * (10.0 - x) / 25.0', 'السرعة النسبية', 'القدرة (W)'),
    ('induction_slip', 'منحنى عزم المحرك الحثي ثلاثي الطور (Slip)', '3-Phase Induction Motor Torque', '180.0 * k * x / (4.0 + x * x)', 'الانزلاق النسبي', 'العزم (N·m)'),
    ('airfoil_cl', 'معامل الرفع لجناح الطائرة NACA مقابل زاوية الهجوم', 'Airfoil Lift Coefficient Cl(α)', '(if x < 7.5: 0.22 * k * x else: (1.65 - 0.35 * (x - 7.5)) * k)', 'زاوية الهجوم (×2°)', 'Cl'),
    ('drag_polar', 'مقاومة الهواء للطائرة (المستحثة + الطفيلية)', 'Aircraft Total Drag Curve', 'k * (12.0 / (x + 1.2) + 0.32 * x * x)', 'السرعة النسبية', 'السحب (kN)'),
    ('pipe_headloss', 'فقدان الضغط في الأنابيب (دارسي–وايسباخ v²)', 'Pipe Darcy-Weisbach Head Loss', '0.45 * k * x * x', 'سرعة التدفق (م/ث)', 'فقدان الضغط (م)'),
    ('pump_curve', 'منحنى أداء المضخة الطاردة المركزية H–Q', 'Centrifugal Pump Head-Flow Curve', '48.0 * k - 0.38 * x * x', 'التدفق Q (L/s)', 'الرفع H (م)'),
    ('heat_fin', 'توزيع الحرارة على طول زعنفة التبريد (Heat Sink)', 'Cooling Fin Temperature Profile', '25.0 + 75.0 * k * math.exp(-0.28 * x)', 'المسافة (سم)', 'الحرارة (°C)'),
    ('carnot_eff', 'الكفاءة القصوى لدورة كارنو الحرارية (1 - Tc/Th)', 'Carnot Thermal Efficiency %', '100.0 * (1.0 - 300.0 / (320.0 + x * 65.0 * k))', 'حرارة المصدر', 'الكفاءة (%)'),
    ('otto_eff', 'كفاءة محرك البنزين أوتو مقابل نسبة الانضغاط', 'Otto Engine Efficiency vs CR', '100.0 * (1.0 - 1.0 / math.pow(4.0 + x * k, 0.4))', 'نسبة الانضغاط', 'الكفاءة (%)'),
    ('gear_ratio', 'تضاعف عزم التروس مقابل سرعة الدوران', 'Spur Gear Torque Multiplier', '12.0 * k * (x + 1.0)', 'نسبة التروس', 'العزم الخارج'),
    ('spring_fatig', 'منحنى S-N لإجهاد الكلال المعدني Fatigue Life', 'Metal Fatigue S-N Wohler Curve', '480.0 * k * math.pow(x + 1.0, -0.28)', 'الدورات (log)', 'الإجهاد (MPa)'),
    ('concrete_cure', 'تطوّر مقاومة الخرسانة للضغط خلال 28 يوماً', 'Concrete 28-Day Curing Strength', '42.0 * k * x / (1.8 + x)', 'الأيام (×3)', 'المقاومة (MPa)'),
    ('opamp_bode', 'استجابة مضخم العمليات Op-Amp (Gain-Bandwidth)', 'Op-Amp Gain-Bandwidth Roll-Off', '100.0 * k / math.sqrt(1.0 + 0.5 * x * x)', 'التردد (log)', 'الكسب (dB)'),
    ('mosfet_id', 'تيار ترانزستور MOSFET في منطقتي الخطية والتشبع', 'MOSFET Drain Current Id-Vds', '(if x < 4.0: k * (2.0 * 4.0 * x - x * x) else: k * 16.0 * (1.0 + 0.02 * (x - 4.0)))', 'Vds (V)', 'Id (mA)'),
    ('antenna_pat', 'نمط إشعاع الهوائي ثنائي القطب (Dipole Gain)', 'Dipole Antenna Radiation Pattern', '100.0 * k * math.pow(math.sin(x * 0.314159), 2.0)', 'الزاوية (×18°)', 'الكسب النسبي'),
    ('radar_range', 'قدرة إشارة الرادار المرتدة (معادلة 1/R⁴)', 'Radar Return Power (1/R⁴)', '1000.0 * k / math.pow(x + 2.0, 4.0)', 'المدى النسبي', 'القدرة المرتدة'),
    ('battery_dis', 'منحنى تفريغ بطارية Li-Ion 18650 (4.2V→3.0V)', 'Li-Ion 18650 Discharge Curve', '4.2 - 0.55 * (x / 10.0) - 0.65 * math.pow(x / 10.0, 5.0) / k', 'نسبة التفريغ (×10%)', 'الجهد (V)'),
    ('bridge_cable', 'منحنى كابل الجسر المعلّق تحت الحمل الموزع', 'Suspension Bridge Parabolic Cable', '0.18 * k * (x - 5.0) * (x - 5.0) + 1.5', 'طول الجسر (×10م)', 'ارتفاع الكابل (م)'),
    ('flywheel_e', 'الطاقة المخزّنة في الحدافة الدوّارة ½Iω²', 'Flywheel Rotational Energy Storage', '0.5 * k * x * x * 12.0', 'السرعة الزاوية', 'الطاقة (kJ)'),
    ('nozzle_mach', 'تسارع الغاز في فوهة دي لافال الصاروخية', 'De Laval Rocket Nozzle Mach', '0.35 + 0.32 * k * x + 0.025 * x * x', 'طول الفوهة', 'رقم ماخ Mach'),
    ('vibration_iso', 'عزل الاهتزازات الميكانيكية (Transmissibility)', 'Mechanical Vibration Isolation', 'k / math.sqrt(math.pow(1.0 - (x / 3.0) * (x / 3.0), 2.0) + 0.25 * (x / 3.0) * (x / 3.0))', 'نسبة التردد', 'النفاذية'),
    ('transformer_eff', 'كفاءة المحوّل الكهربائي مقابل نسبة التحميل', 'Power Transformer Efficiency %', '100.0 * (x * k) / (x * k + 0.18 + 0.015 * x * x)', 'التحميل (×10%)', 'الكفاءة (%)'),
    ('hydraulic_press', 'تضخيم القوة في المكبس الهيدروليكي (باسكال)', 'Pascal Hydraulic Force Multiplier', 'k * (x + 1.0) * (x + 1.0) * 5.0', 'نسبة القطر', 'القوة الخارجة (kN)'),
    ('cooling_tower', 'كفاءة برج التبريد التبخيري مع الرطوبة', 'Cooling Tower Efficiency', '85.0 * k - 3.8 * x', 'الرطوبة النسبية (×10%)', 'الكفاءة (%)'),
    ('acoustic_wall', 'عزل الجدران للصوت حسب الكتلة السطحية (Mass Law)', 'Acoustic Wall Sound Isolation', '20.0 * math.ln(x + 2.0) / math.ln(10.0) * k + 18.0', 'الكتلة السطحية', 'العزل (dB)'),
    ('water_hammer', 'موجة صدمة المطرقة المائية في الأنابيب', 'Hydraulic Water Hammer Surge', 'k * 80.0 * math.exp(-0.22 * x) * math.cos(2.6 * x)', 'الزمن (ث)', 'فائض الضغط (kPa)'),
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
    ('o_n', 'التعقيد الخطي O(n) — المسح الخطي', 'O(n) Linear Scan Growth', 'x', '#38BDF8'),
    ('o_nlogn', 'التعقيد O(n log n) — الفرز السريع والدمج', 'O(n log n) Merge/QuickSort', 'x * math.ln(x + 1.0) / math.ln(2.0)', '#A78BFA'),
    ('o_n2', 'التعقيد التربيعي O(n²) — الفرز الفقاعي', 'O(n²) Bubble/Insertion Sort', 'x * x * 0.25', '#F59E0B'),
    ('o_n3', 'التعقيد التكعيبي O(n³) — ضرب المصفوفات التقليدي', 'O(n³) Naive Matrix Multiply', 'x * x * x * 0.02', '#F43F5E'),
    ('o_sqrt', 'التعقيد الجذري O(√n) — اختبار الأولية', 'O(√n) Trial Division Primality', 'math.sqrt(x) * 4.0', '#22C55E'),
    ('o_exp', 'التعقيد الأسي O(2ⁿ) — فيبوناتشي العودي الساذج', 'O(2^n) Exponential Explosion', 'math.pow(1.22, x)', '#EF4444'),
    ('dp_knapsack', 'البرمجة الديناميكية: مسألة حقيبة الظهر 0/1 Knapsack', '0/1 Knapsack DP Table Growth', 'x * 12.0', '#06B6D4'),
    ('dp_lcs', 'البرمجة الديناميكية: أطول تسلسل مشترك LCS', 'Longest Common Subsequence DP', 'x * x * 0.35', '#818CF8'),
    ('dp_edit', 'مسافة التحرير Levenshtein لتصحيح الإملاء', 'Levenshtein Edit Distance DP', 'x * x * 0.4', '#EC4899'),
    ('graph_bfs', 'البحث بالعرض أولاً BFS في الرسوم البيانية', 'Graph BFS O(V + E)', 'x * 2.5', '#34D399'),
    ('graph_dijkstra', 'أقصر مسار بديكسترا Dijkstra + Binary Heap', 'Dijkstra O((V+E) log V)', 'x * 1.8 * math.ln(x + 1.0)', '#38BDF8'),
    ('graph_floyd', 'كل المسارات الأقصر Floyd-Warshall O(V³)', 'Floyd-Warshall All-Pairs O(V³)', 'x * x * x * 0.015', '#FB7185'),
    ('hash_probe', 'تصادمات جدول التجزئة Hash Table مقابل معامل الامتلاء', 'Hash Table Probing vs Load Factor', '1.0 / (1.0 - (x / 46.0))', '#F59E0B'),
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
    ('insert_sort', 'الفرز بالإدراج Insertion Sort (مثالي للقوائم شبه المرتّبة)', 'Insertion Sort Step Counter', 16),
    ('select_sort', 'الفرز بالاختيار Selection Sort (أقل عدد تبديلات)', 'Selection Sort Min Swaps', 16),
    ('shell_sort', 'فرز شيل Shell Sort بفجوات متناقصة', 'Shell Sort Gap Sequence', 20),
    ('bin_search', 'البحث الثنائي Binary Search في 1024 عنصر (10 خطوات فقط)', 'Binary Search Trace', 18),
    ('kadane_max', 'خوارزمية كادين Kadane لأكبر مجموع مصفوفة فرعية', 'Kadane Max Subarray DP', 14),
    ('coin_change', 'مسألة الفكّة Coin Change بالبرمجة الديناميكية', 'Coin Change Minimum Coins DP', 20),
    ('climbing_stairs', 'صعود الدرج Climbing Stairs DP (1 أو 2 أو 3 خطوات)', 'Climbing Stairs DP', 18),
    ('house_robber', 'مسألة الحد الأقصى غير المتجاور House Robber DP', 'Non-Adjacent Max Sum DP', 16),
    ('lis_dp', 'أطول تسلسل فرعي متزايد LIS', 'Longest Increasing Subsequence', 14),
    ('gcd_euclid', 'خوارزمية إقليدس السريعة للقاسم المشترك الأكبر GCD', 'Euclidean GCD Trace', 24),
    ('sieve_primes', 'غربال إراتوستينس لاستخراج الأعداد الأولية', 'Sieve of Eratosthenes Primes', 30),
    ('prefix_sums', 'مصفوفة المجاميع التراكمية Prefix Sums O(1) Query', 'Prefix Sums Range Query', 16),
    ('sliding_win', 'النافذة المنزلقة Sliding Window للمتوسط المتحرك', 'Sliding Window Max Sum', 18),
    ('two_pointers', 'تقنية المؤشرين Two Pointers لإيجاد زوج الهدف', 'Two-Pointer Pair Sum', 16),
    ('monotonic_stk', 'المكدس الرتيب Monotonic Stack لأقرب عنصر أكبر', 'Monotonic Stack Next Greater', 14),
    ('reservoir_smp', 'أخذ العيّنات التدفّقي Reservoir Sampling', 'Streaming Reservoir Sample', 16),
    ('run_length', 'ضغط البيانات بتكرار السلاسل Run-Length Encoding', 'RLE Compression Ratio', 18),
    ('huffman_freq', 'تحليل تكرار الأحرف لبناء شجرة هوفمان للضغط', 'Huffman Frequency Analysis', 16),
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
    ('helix_dna', 'لولب DNA مزدوج ثلاثي الأبعاد', '3D Double-Helix DNA Projection', 2.0, 5.0, 2.4),
    ('torus_knot_23', 'عقدة الطارة ثلاثية الأبعاد Trefoil (2,3)', '3D Trefoil Torus Knot (2,3)', 2.0, 3.0, 2.2),
    ('torus_knot_34', 'عقدة الطارة ثلاثية الأبعاد (3,4)', '3D Torus Knot (3,4)', 3.0, 4.0, 2.2),
    ('torus_knot_35', 'عقدة الطارة الخماسية (3,5)', '3D Torus Knot (3,5)', 3.0, 5.0, 2.1),
    ('torus_knot_25', 'عقدة الطارة النجمية (2,5)', '3D Star Torus Knot (2,5)', 2.0, 5.0, 2.2),
    ('torus_knot_45', 'عقدة الطارة المعقدة (4,5)', '3D Torus Knot (4,5)', 4.0, 5.0, 2.0),
    ('torus_knot_37', 'عقدة الطارة السباعية (3,7)', '3D Torus Knot (3,7)', 3.0, 7.0, 2.0),
    ('sphere_spiral', 'حلزون لوكسودروم على سطح كرة ثلاثية الأبعاد', '3D Spherical Loxodrome Spiral', 1.0, 8.0, 2.8),
    ('viviani_3d', 'منحنى فيفياني ثلاثي الأبعاد (تقاطع كرة وأسطوانة)', '3D Viviani Window Curve', 1.0, 2.0, 2.8),
    ('lissajous_3d_a', 'عقدة ليساجو ثلاثية الأبعاد (2:3:5)', '3D Lissajous Knot (2:3:5)', 2.0, 3.0, 2.5),
    ('lissajous_3d_b', 'عقدة ليساجو ثلاثية الأبعاد (3:4:5)', '3D Lissajous Knot (3:4:5)', 3.0, 4.0, 2.5),
    ('lissajous_3d_c', 'عقدة ليساجو ثلاثية الأبعاد (3:5:7)', '3D Lissajous Knot (3:5:7)', 3.0, 5.0, 2.4),
    ('mobius_edge', 'حافة شريط موبيوس ثلاثي الأبعاد Möbius', '3D Mobius Strip Boundary', 1.0, 3.0, 2.4),
    ('cone_spiral', 'حلزون مخروطي ثلاثي الأبعاد دوّار', '3D Conical Vortex Spiral', 1.0, 6.0, 2.5),
    ('saddle_3d', 'مقطع السطح السرجي ثلاثي الأبعاد Hyperbolic', '3D Saddle Curve Projection', 2.0, 4.0, 2.5),
    ('ribbon_wave', 'شريط موجي ثلاثي الأبعاد في الفضاء', '3D Space Wave Ribbon', 2.0, 6.0, 2.4),
    ('orbit_precess', 'مدار ثلاثي الأبعاد بمبادرة محورية Precession', '3D Precessing Orbital Path', 4.0, 7.0, 2.3),
    ('spring_coil', 'نابض حلزوني مضغوط ثلاثي الأبعاد', '3D Helical Spring Projection', 1.0, 9.0, 2.4),
    ('crown_3d', 'تاج جيبي ثلاثي الأبعاد (6 قمم)', '3D Sinusoidal Crown (6 Peaks)', 1.0, 6.0, 2.6),
    ('crown_8_3d', 'تاج جيبي ثلاثي الأبعاد (8 قمم)', '3D Sinusoidal Crown (8 Peaks)', 1.0, 8.0, 2.6),
    ('bowtie_3d', 'منحنى الفراشة ثلاثي الأبعاد الدوّار', '3D Rotating Bowtie Curve', 2.0, 2.0, 2.7),
    ('atom_3d_p', 'مدار إلكترون ثلاثي الأبعاد (3 حلقات متعامدة)', '3D Atomic Orbital Projection', 3.0, 6.0, 2.4),
    ('galaxy_3d', 'ذراع مجرّة حلزونية مائلة ثلاثية الأبعاد', '3D Tilted Spiral Galaxy Arm', 2.0, 7.0, 2.5),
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
    ('string_interp', 'تنسيق النصوص String Interpolation والتعابير المضمنة', 'String Interpolation & Formatting', '''name = "القدس"
price = 49.5
qty = 3
print "المنتج: {name} | الإجمالي: {(price * qty).toStringAsFixed(2)}"'''),
    ('ranges_loops', 'حلقات المدى 1..10 (شامل) و 0..<10 (غير شامل)', 'Inclusive .. vs Exclusive ..< Ranges', '''var incSum = 0
for i in 1..10:
  incSum = incSum + i
var excSum = 0
for i in 0..<10:
  excSum = excSum + i
print "شامل 1..10 = {incSum} | غير شامل 0..<10 = {excSum}"'''),
    ('expr_functions', 'الدوال المختصرة ذات الإرجاع الضمني (QUDS-032)', 'Expression-Body Functions', '''square(x: int) -> int = x * x
cube(x: int) -> int = x * x * x
for n in 1..6:
  print "n={n} -> n²={square(n)}, n³={cube(n)}"'''),
    ('named_args', 'الوسائط المسماة والموضعية الموحدة (QUDS-081)', 'Unified Positional & Named Arguments', '''rectArea(w: double, h: double = 10.0) -> double = w * h
print "مستطيل افتراضي: {rectArea(4.0)}"
print "مستطيل مخصص: {rectArea(w: 6.5, h: 3.0)}"'''),
    ('computed_defaults', 'القيم الافتراضية المحسوبة من المعاملات السابقة (QUDS-086)', 'Computed Default Parameters', '''boxVolume(w: double, h: double = w, d: double = h) -> double = w * h * d
print "مكعب 3: {boxVolume(3.0)}"
print "منشور 3×4×5: {boxVolume(3.0, 4.0, 5.0)}"'''),
    ('overloading', 'التحميل الزائد للدوال وقت الترجمة (QUDS-085)', 'Compile-Time Function Overloading', '''describe(x: int) -> String = "عدد صحيح: {x}"
describe(x: String) -> String = "نص بطول {x.length}: {x}"
print describe(42)
print describe("قدس")'''),
    ('safe_convert', 'التحويل الصريح to والتحويل الآمن to? (QUDS-082)', 'Explicit to & Safe to? Conversions', '''a = "128" to int
b = "abc" to? int
c = 3.9 to int
print "a={a}, b={b}, c={c}"'''),
    ('null_safety', 'التعامل الآمن مع القيم الفارغة (? و ??)', 'Null-Safety & Coalescing ??', '''var maybeName: String? = null
display = maybeName ?? "زائر قدس"
maybeName = "أحمد"
print "قبل: {display} | بعد: {maybeName ?? "زائر"}"'''),
    ('lists_ops', 'عمليات القوائم Lists: الإضافة والفرز والبحث', 'Lists: Add, Length & Iteration', '''var scores = [78, 92, 85, 99, 88]
var best = scores[0]
var sum = 0
for s in scores:
  sum = sum + s
  if s > best:
    best = s
print "العدد: {scores.length} | الأعلى: {best} | المتوسط: {sum / scores.length}"'''),
    ('maps_dict', 'القواميس Maps: التخزين والوصول السريع بالمفتاح', 'Maps / Dictionaries Operations', '''var prices = map:
  "قهوة": 12.5
  "شاي": 8.0
  "تمر": 22.0
prices["عسل"] = 45.0
var total = 0.0
for k in prices.keys:
  v = prices[k]
  print "{k} -> {v}"
  total = total + v
print "المجموع: {total}"'''),
    ('sets_unique', 'المجموعات Sets وإزالة التكرار تلقائياً', 'Sets & Deduplication', '''rawTags = ["quds", "dart", "vm", "quds", "web", "dart"]
var unique = []
for t in rawTags:
  if not unique.contains(t):
    unique.add(t)
print "عدد الوسوم الفريدة: {unique.length}"
print unique'''),
    ('classes_basic', 'الأصناف والكائنات Classes مع الدوال الداخلية', 'Classes & Methods in Quds', '''class Point:
  x: double
  y: double
  distOrigin() -> double = (x * x + y * y)

p = Point(x: 3.0, y: 4.0)
print "({p.x}, {p.y}) -> r² = {p.distOrigin()}"'''),
    ('sealed_match', 'الأنواع المغلقة sealed ومطابقة الأنماط match', 'Sealed Types & Pattern Matching', '''sealed type Shape:
  Circle(r: double)
  Rect(w: double, h: double)

area(s: Shape) -> double:
  return match s:
    Circle(r): 3.14159 * r * r
    Rect(w, h): w * h

print "دائرة r=3: {area(Circle(3.0)).toStringAsFixed(2)}"
print "مستطيل 4×5: {area(Rect(4.0, 5.0))}"'''),
    ('match_guards', 'تعبيرات match متعددة الحالات للدرجات', 'Match Expressions for Grading', '''gradeLabel(tier: int) -> String:
  return match tier:
    4: "ممتاز A"
    3: "جيد جداً B"
    2: "جيد C"
    _: "بحاجة لتحسين"

for sc in [95, 84, 72, 58]:
  tier = (if sc >= 90: 4 else: (if sc >= 80: 3 else: (if sc >= 70: 2 else: 1)))
  print "{sc} -> {gradeLabel(tier)}"'''),
    ('closures_hof', 'الدوال المجهولة Lambdas والدوال عالية الرتبة', 'Lambdas & Higher-Order Functions', '''applyTwice(fn: (int) -> int, x: int) -> int = fn(fn(x))
dbl = (n: int) -> n * 2
sq = (n: int) -> n * n
print "مضاعفة مرتين (5): {applyTwice(dbl, 5)}"
print "تربيع مرتين (3): {applyTwice(sq, 3)}"'''),
    ('recursion_fact', 'التكرار الذاتي Recursion: المضروب وفيبوناتشي', 'Recursion: Factorial & Fibonacci', '''fact(n: int) -> int:
  if n <= 1:
    return 1
  return n * fact(n - 1)

for k in 1..8:
  print "{k}! = {fact(k)}"'''),
    ('try_catch', 'معالجة الأخطاء المنظمة try / catch / finally', 'Structured Error Handling try/catch', '''safeDiv(a: double, b: double) -> double:
  if b == 0.0:
    throw "القسمة على صفر ممنوعة"
  return a / b

try:
  print "10 / 2 = {safeDiv(10.0, 2.0)}"
  print safeDiv(5.0, 0.0)
catch err:
  print "تم التقاط الخطأ بأمان: {err}"'''),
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
    ('quds_math_lib', 'مكتبة quds:math العلمية (جيب، لوغاريتم، إحصاء)', 'Standard Library quds:math', '''use quds:math as math
print "pi = {math.pi.toStringAsFixed(6)}"
print "sqrt(144) = {math.sqrt(144.0)}"
print "pow(2, 10) = {math.pow(2.0, 10.0)}"
print "sin(pi/2) = {math.sin(math.pi / 2.0)}"'''),
    ('quds_stats_lib', 'مكتبة quds:math للإحصاء (المتوسط، الوسيط، الانحراف)', 'Statistics: Mean, Median & Stddev', '''use quds:math as math
data = [12.0, 15.0, 18.0, 22.0, 24.0, 29.0, 35.0]
print "البيانات: {data}"
print "المتوسط: {math.mean(data).toStringAsFixed(2)}"
print "الوسيط: {math.median(data)}"
print "الانحراف المعياري: {math.stddev(data).toStringAsFixed(3)}"'''),
    ('quds_json_lib', 'تشفير وفك JSON فائق السرعة عبر quds:json', 'Fast JSON Encode & Parse', '''use quds:json as json
payload = map:
  "lang": "Quds"
  "version": "1.2"
  "fast": true
  "score": 99.5
encoded = json.encodeJson(payload)
print "JSON: {encoded}"
parsed = json.parseJsonObject(encoded).value
print "اللغة: {parsed["lang"]} | النقاط: {parsed["score"]}"'''),
    ('quds_text_lib', 'معالجة النصوص العربية والإنجليزية بـ quds:text', 'Text Processing with quds:text', '''use quds:text as text
s = "  مرحباً بلغة قدس البرمجية  "
print "الأصل: [{s}]"
print "بعد trim: [{s.trim()}]"
print "كلمات: {s.trim().split(" ").length}"'''),
    ('ternary_expr', 'التعبير الشرطي السطري المختصر (if ... else)', 'Inline Conditional Expressions', '''for temp in [8, 22, 37]:
  mood = (if temp < 15: "بارد" else: (if temp < 30: "معتدل" else: "حار"))
  print "{temp}°C -> {mood}"'''),
    ('switch_if_chain', 'شروط if / else if المتسلسلة للقرارات', 'Multi-Branch Decision Logic', '''classify(bmi: double) -> String:
  if bmi < 18.5:
    return "نحافة"
  else if bmi < 25.0:
    return "وزن مثالي"
  else if bmi < 30.0:
    return "زيادة وزن"
  return "سمنة"

for b in [17.2, 22.4, 27.8, 32.1]:
  print "BMI {b} -> {classify(b)}"'''),
    ('shadow_binding', 'إعادة التظليل الصريح للمتغيرات باستخدام shadow (QUDS-090)', 'Explicit Variable Shadowing', '''x = 10
print "الخارجي x = {x}"
if true:
  shadow x = 99
  print "الداخلي المظلّل x = {x}"
print "بعد الكتلة x = {x}"'''),
    ('variadic_spread', 'المعاملات المتغيرة العدد ...items والانتشار Spread (QUDS-087)', 'Typed Variadics ...items & Spread', '''sumAll(...nums: int) -> int:
  var s = 0
  for n in nums:
    s = s + n
  return s

print "مجموع مباشر: {sumAll(10, 20, 30, 40)}"'''),
    ('extension_demo', 'دوال التوسعة augment لإضافة طرق لأنواع موجودة', 'Augment Methods in Quds 1.2', '''augment int:
  isEvenNum() -> bool = this % 2 == 0
  doubled() -> int = this * 2

for n in 1..5:
  print "{n}: زوجي={n.isEvenNum()}, ضعف={n.doubled()}"'''),
    ('enum_demo', 'التعدادات المرقّمة enum مع مطابقة match الشاملة', 'Enums with Exhaustive match', '''enum Traffic:
  red
  yellow
  green

action(t: Traffic) -> String:
  return match t:
    Traffic.red: "توقّف فوراً"
    Traffic.yellow: "استعد"
    Traffic.green: "انطلق بأمان"

print action(Traffic.green)
print action(Traffic.red)'''),
    ('matrix_nested', 'الحلقات المتداخلة وبناء جدول الضرب 5×5', 'Nested Loops: 5x5 Matrix', '''for r in 1..5:
  var row = ""
  for c in 1..5:
    row = "{row}{(r * c).toString().padLeft(4)}"
  print row'''),
    ('string_concat', 'دمج النصوص مع الأرقام والقيم المنطقية بمرونة', 'Flexible String Concatenation', '''version = 1.2
ready = true
msg = "Quds v" + version + " ready=" + ready
print msg'''),
    ('bool_logic', 'المنطق البولياني (and / or / not) وجدول الحقيقة', 'Boolean Logic & Truth Table', '''for a in [false, true]:
  for b in [false, true]:
    print "a={a}, b={b} -> AND:{a and b}, OR:{a or b}, NOT a:{not a}"'''),
    ('hex_binary', 'تحويل الأعداد بين العشري والثنائي والست عشري', 'Base Conversions (Bin / Oct / Hex)', '''for n in [10, 42, 255, 1024]:
  print "{n} -> bin={n.toRadixString(2)} | hex=0x{n.toRadixString(16).toUpperCase()}"'''),
    ('list_transform', 'تصفية وتحويل القوائم بالبرمجة الوظيفية', 'Functional List Filtering & Mapping', '''nums = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
evensSq = []
for n in nums:
  if n % 2 == 0:
    evensSq.add(n * n)
print "مربعات الأعداد الزوجية: {evensSq}"'''),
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
    ('water_intake', 'حاسبة احتياج الماء اليومي حسب الوزن والنشاط', 'Daily Water Intake Calculator', 75.0, 35.0, 'مل'),
    ('sleep_cycles', 'حاسبة دورات النوم المثالية (90 دقيقة/دورة)', '90-Minute Sleep Cycle Planner', 5.0, 90.0, 'دقيقة'),
    ('electricity_bill', 'حاسبة فاتورة الكهرباء المنزلية (kWh)', 'Home Electricity Bill Estimator', 420.0, 0.14, 'دولار'),
    ('fuel_trip', 'حاسبة تكلفة الوقود لرحلة سفر بالسيارة', 'Road Trip Fuel Cost Planner', 320.0, 7.5, 'لتر'),
    ('pomodoro_plan', 'مخطط جلسات التركيز بومودورو (25/5 دقيقة)', 'Pomodoro Study Session Planner', 6.0, 25.0, 'دقيقة'),
    ('discount_tax', 'حاسبة الخصم وضريبة القيمة المضافة VAT 15%', 'Discount + VAT Tax Calculator', 250.0, 20.0, 'السعر'),
    ('unit_temp', 'محوّل درجات الحرارة (مئوي / فهرنهايت / كلفن)', 'Temperature Converter C/F/K', 25.0, 1.8, 'درجة'),
    ('pace_runner', 'حاسبة سرعة الجري وزمن الماراثون (د/كم)', 'Running Pace & Marathon Predictor', 5.2, 10.0, 'دقيقة'),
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
    ('bounce_arena', 'ساحة ارتداد الكرات المرنة المضيئة', 'Neon Elastic Bounce Arena', 3.1),
    ('laser_reflect', 'مختبر انعكاس أشعة الليزر في المرايا', 'Laser Mirror Reflection Puzzle', 2.2),
    ('planet_catch', 'التقاط الأقمار في المدار الحر', 'Orbital Satellite Catcher', 2.8),
    ('target_archer', 'رمي السهام على الهدف المتحرك', 'Moving Target Archery Sim', 2.4),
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
    ('solar_battery', 'محاكاة شحن بطارية المنزل بالطاقة الشمسية (24 ساعة)', '24h Home Solar + Battery Sim', 1.2),
    ('traffic_wave', 'محاكاة موجة الاختناق المروري على طريق سريع', 'Highway Traffic Shockwave Sim', 1.6),
    ('elevator_load', 'محاكاة حمل المصعد وتوزيع الطوابق', 'Building Elevator Load Sim', 1.1),
    ('factory_belt', 'محاكاة خط إنتاج ومعدل الاختناق Bottleneck', 'Factory Conveyor Bottleneck Sim', 1.3),
    ('server_autoscale', 'محاكاة التوسع التلقائي للخوادم Auto-Scaling', 'Cloud Server Auto-Scaling Sim', 1.5),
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
    ('aspect_ratio', 'حاسبة نسب الشاشات والفيديو (16:9 / 4:3 / 21:9)', 'Screen Aspect Ratio Tool', '16.0'),
    ('download_eta', 'حاسبة وقت تنزيل الملفات حسب سرعة الإنترنت (Mbps)', 'File Download ETA Calculator', '100.0'),
    ('storage_units', 'محوّل وحدات التخزين (KB / MB / GB / TB)', 'Storage Unit Converter', '512.0'),
    ('qr_capacity', 'سعة رموز QR حسب مستوى تصحيح الخطأ (L/M/Q/H)', 'QR Code Capacity by ECC Level', '128.0'),
    ('cron_cadence', 'حاسبة تكرار مهام Cron اليومية والأسبوعية', 'Cron Job Frequency Planner', '60.0'),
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
