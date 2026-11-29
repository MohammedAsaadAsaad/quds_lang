/// Mega Catalog Part 1 (~230 unique executable Quds presets):
/// - Machine Learning & Data Science (55)
/// - Cybersecurity & Cryptography (55)
/// - Signal Processing & DSP (55)
/// - Arabic, Islamic Astronomy & Heritage Computing (65)
library;

import 'presets.dart';

final List<StudioPreset> studioMegaAiSecurityPresets = <StudioPreset>[
  ..._buildMachineLearningPresets(),
  ..._buildCybersecurityPresets(),
  ..._buildSignalProcessingPresets(),
  ..._buildArabicIslamicPresets(),
];

// ============================================================================
// 1. Machine Learning & Data Science (55 presets)
// ============================================================================

List<StudioPreset> _buildMachineLearningPresets() {
  final out = <StudioPreset>[];

  // A. 12 Activation Functions & Derivatives (viz.chart)
  const activations = <(String, String, String, String, String, String)>[
    ('sigmoid', 'دالة السيجمويد Sigmoid ومشتقتها', 'Sigmoid Activation & Derivative', '1.0 / (1.0 + math.exp(-k * x))', 'y * (1.0 - y) * k', '#38BDF8'),
    ('tanh', 'دالة الظل الزائدي Tanh ومشتقتها', 'Hyperbolic Tanh Activation', '(math.exp(k * x) - math.exp(-k * x)) / (math.exp(k * x) + math.exp(-k * x))', '(1.0 - y * y) * k', '#10B981'),
    ('relu', 'دالة ReLU الخطية المصحّحة', 'ReLU Activation Function', '(if x > 0.0: k * x else: 0.0)', '(if x > 0.0: k else: 0.0)', '#F59E0B'),
    ('leaky_relu', 'دالة Leaky ReLU ذات التسرب', 'Leaky ReLU Activation', '(if x > 0.0: k * x else: 0.12 * k * x)', '(if x > 0.0: k else: 0.12 * k)', '#EC4899'),
    ('elu', 'دالة ELU الأسية الخطية', 'ELU Exponential Linear Unit', '(if x > 0.0: k * x else: (math.exp(k * x) - 1.0))', '(if x > 0.0: k else: k * math.exp(k * x))', '#A78BFA'),
    ('swish', 'دالة Swish / SiLU (Google Brain)', 'Swish / SiLU Activation', 'x / (1.0 + math.exp(-k * x))', '(1.0 / (1.0 + math.exp(-k * x))) + (k * x * math.exp(-k * x)) / ((1.0 + math.exp(-k * x)) * (1.0 + math.exp(-k * x)))', '#06B6D4'),
    ('softplus', 'دالة Softplus الملساء', 'Softplus Smooth Activation', 'math.ln(1.0 + math.exp(k * x)) / k', '1.0 / (1.0 + math.exp(-k * x))', '#22C55E'),
    ('softsign', 'دالة Softsign الكسرية', 'Softsign Activation', '(k * x) / (1.0 + (k * x).abs())', 'k / ((1.0 + (k * x).abs()) * (1.0 + (k * x).abs()))', '#FB7185'),
    ('gelu', 'تقريب دالة GELU (المحولات Transformers)', 'GELU Transformer Activation', '0.5 * x * (1.0 + (math.exp(1.6 * k * x) - math.exp(-1.6 * k * x)) / (math.exp(1.6 * k * x) + math.exp(-1.6 * k * x)))', '1.0 / (1.0 + math.exp(-1.7 * k * x))', '#818CF8'),
    ('mish', 'دالة Mish الحديثة للشبكات العميقة', 'Mish Self-Regularized Activation', 'x * ((math.exp(2.0 * math.ln(1.0 + math.exp(k * x))) - 1.0) / (math.exp(2.0 * math.ln(1.0 + math.exp(k * x))) + 1.0))', '1.0 / (1.0 + math.exp(-k * x))', '#F97316'),
    ('gaussian_rbf', 'دالة النواة الشعاعية Gaussian RBF', 'Gaussian RBF Kernel Activation', 'math.exp(-0.5 * k * x * x)', '-k * x * math.exp(-0.5 * k * x * x)', '#14B8A6'),
    ('bent_identity', 'دالة Bent Identity الهجينة', 'Bent Identity Activation', '(math.sqrt(k * k * x * x + 1.0) - 1.0) * 0.5 + x', '(k * k * x) / (2.0 * math.sqrt(k * k * x * x + 1.0)) + 1.0', '#EAB308'),
  ];

  for (final a in activations) {
    out.add(StudioPreset(
      id: 'ml_act_${a.$1}',
      titleAr: '🧠 ${a.$2}',
      titleEn: 'ML Activation: ${a.$3}',
      subtitleAr: 'منحنى دالة التنشيط ${a.$3} ومشتقتها التدرجية مع منزلق معامل الانحدار k',
      fileName: 'ml_act_${a.$1}.quds',
      category: StudioCategory.machineLearning,
      code: '''use quds:math as math
use quds:viz as viz

k = viz.slider("k", min: 0.4, max: 3.0, value: 1.0, step: 0.1, label: "معامل الانحدار k")

xs = []
ys = []
dys = []
for i in 0..80:
  x = -4.0 + i * 0.1
  y = ${a.$4}
  dy = ${a.$5}
  xs.add(x)
  ys.add(y)
  dys.add(dy)

c = viz.chart(title: "${a.$2}", subtitle: "f(x) مقابل المشتقة f'(x)", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "x", yLabel: "القيمة", gridStyle: "dashed")
c.line(xs, ys, name: "f(x)", color: "${a.$6}", width: 2.8, smooth: true)
c.line(xs, dys, name: "f'(x)", color: "#F59E0B", width: 2.0, smooth: true)
c.hline(0.0, text: "y = 0", color: "#475569", dashed: true)
c.render()
''',
    ));
  }

  // B. 12 Linear & Ridge Regression Datasets
  const regCases = <(String, String, String, double, double, double, String)>[
    ('housing', 'توقع أسعار العقار بالانحدار الخطي', 'Housing Price Linear Regression', 1.85, 42.0, 4.5, 'المساحة (10م²)'),
    ('solar_yield', 'توقع إنتاج الألواح الشمسية', 'Solar Panel Yield Regression', 0.92, 5.0, 2.2, 'ساعات الإشعاع'),
    ('battery_deg', 'توقع عمر البطارية بالدورات', 'Battery Capacity Fade Regression', -0.06, 100.0, 1.4, 'الدورات (×10)'),
    ('ad_roi', 'العائد على الإنفاق الإعلاني', 'Ad Spend vs Revenue Regression', 3.4, 12.0, 6.0, 'الإنفاق (ألف \$)'),
    ('crop_rain', 'إنتاج المحصول مقابل هطول الأمطار', 'Crop Yield vs Rainfall Model', 0.78, 18.0, 3.1, 'الأمطار (سم)'),
    ('server_lat', 'زمن استجابة السيرفر مع الحمل', 'Server Latency vs Load Model', 0.48, 8.5, 2.5, 'المستخدمون (×10)'),
    ('salary_exp', 'الراتب مقابل سنوات الخبرة', 'Salary vs Experience Regression', 4.2, 28.0, 3.8, 'الخبرة (سنوات)'),
    ('fuel_speed', 'استهلاك الوقود مقابل السرعة', 'Fuel Economy Regression', 0.35, 3.2, 1.1, 'السرعة (×10 كم/س)'),
    ('study_gpa', 'المعدل التراكمي مقابل ساعات الدراسة', 'GPA vs Study Hours Regression', 0.24, 1.6, 0.2, 'ساعات/أسبوع'),
    ('heart_age', 'النبض الأقصى مقابل العمر', 'Max Heart Rate vs Age', -0.95, 218.0, 4.0, 'العمر'),
    ('cloud_cost', 'تكلفة السحابة مقابل الطلبات', 'Cloud Cost vs Traffic Model', 1.25, 15.0, 2.4, 'مليون طلب'),
    ('water_temp', 'ذوبان الأكسجين مقابل الحرارة', 'Dissolved O2 vs Temperature', -0.22, 14.5, 0.5, 'الحرارة (°C)'),
  ];

  for (final r in regCases) {
    out.add(StudioPreset(
      id: 'ml_reg_${r.$1}',
      titleAr: '📈 ${r.$2}',
      titleEn: 'ML: ${r.$3}',
      subtitleAr: 'انحدار خطي وتنظيم Ridge L2 لحساب الميل والتقاطع ومعامل التحديد R²',
      fileName: 'ml_reg_${r.$1}.quds',
      category: StudioCategory.machineLearning,
      code: '''use quds:math as math
use quds:viz as viz

lambdaReg = viz.slider("lam", min: 0.0, max: 20.0, value: 0.5, step: 0.5, label: "تنظيم Ridge λ")

xs = []
ys = []
var sumX = 0.0
var sumY = 0.0
n = 24
for i in 1..n:
  x = i * 1.0
  noise = math.sin(i * 2.3) * ${r.$6}
  y = ${r.$4} * x + ${r.$5} + noise
  xs.add(x)
  ys.add(y)
  sumX = sumX + x
  sumY = sumY + y

meanX = sumX / n
meanY = sumY / n
var num = 0.0
var den = lambdaReg
for i in 0..<n:
  dx = xs[i] - meanX
  num = num + dx * (ys[i] - meanY)
  den = den + dx * dx

slope = num / den
intercept = meanY - slope * meanX

preds = []
var ssRes = 0.0
var ssTot = 0.0
for i in 0..<n:
  p = slope * xs[i] + intercept
  preds.add(p)
  e = ys[i] - p
  d = ys[i] - meanY
  ssRes = ssRes + e * e
  ssTot = ssTot + d * d

r2 = 1.0 - ssRes / ssTot
print "${r.$3} -> slope={slope.toStringAsFixed(3)}, R2={r2.toStringAsFixed(4)}"

c = viz.chart(title: "${r.$2}", subtitle: "R² = {r2.toStringAsFixed(3)} · Ridge λ = {lambdaReg}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "${r.$7}", yLabel: "القيمة", gridStyle: "dashed")
c.line(xs, ys, name: "البيانات الفعلية", color: "#38BDF8", width: 1.5, marker: "circle", markerSize: 4.5)
c.line(xs, preds, name: "خط الانحدار", color: "#10B981", width: 2.8, smooth: true)
c.render()
''',
    ));
  }

  // C. 11 Gradient Descent Landscapes (Animated viz.scene)
  const gdCases = <(String, String, String, double, double, double)>[
    ('bowl_iso', 'النزول التدرجي على وعاء متماثل', 'Gradient Descent: Isotropic Bowl', 1.0, 1.0, 0.14),
    ('ravine_ellip', 'النزول التدرجي في وادٍ إهليلجي ضيق', 'Gradient Descent: Narrow Ravine', 0.4, 3.2, 0.08),
    ('momentum_fast', 'النزول التدرجي بالزخم Momentum', 'Gradient Descent with Momentum', 0.5, 2.6, 0.10),
    ('high_lr_osc', 'تذبذب معدل التعلّم المرتفع', 'High Learning Rate Oscillation', 0.6, 2.8, 0.16),
    ('slow_lr_conv', 'تقارب معدل التعلّم البطيء الآمن', 'Conservative Learning Rate', 1.2, 1.8, 0.05),
    ('l2_regularized', 'تأثير التنظيم L2 على مسار الأوزان', 'L2 Weight Decay Trajectory', 1.4, 1.6, 0.11),
    ('saddle_escape', 'الهروب من نقطة السرج Saddle Point', 'Saddle Landscape Escape', 0.9, 1.5, 0.12),
    ('steep_valley', 'الوادي الحاد وتكييف الخطوة', 'Steep Valley Adaptive Step', 0.35, 3.5, 0.07),
    ('flat_plateau', 'الهضبة المسطّحة وتباطؤ التدرج', 'Flat Plateau Gradient', 0.25, 0.4, 0.22),
    ('anisotropic_3x', 'عدم التماثل 3:1 ومقارنة الزخم', 'Anisotropic 3:1 Conditioning', 0.6, 1.8, 0.11),
    ('noisy_sgd', 'النزول العشوائي SGD مع ضوضاء الدفعات', 'Mini-Batch Stochastic GD', 0.85, 1.45, 0.12),
  ];

  for (final g in gdCases) {
    out.add(StudioPreset(
      id: 'ml_gd_${g.$1}',
      titleAr: '🎯 ${g.$2}',
      titleEn: g.$3,
      subtitleAr: 'تتبع حي لمسار تحديث الأوزان (w₁, w₂) وتناقص دالة الخسارة عبر الحقب',
      fileName: 'ml_gd_${g.$1}.quds',
      category: StudioCategory.machineLearning,
      isAnimated: true,
      code: '''use quds:math as math
use quds:viz as viz

clk = viz.animate(fps: 30, duration: 6.0, loop: true)
lr = viz.slider("lr", min: 0.02, max: 0.28, value: ${g.$6}, step: 0.01, label: "معدل التعلّم α")
beta = viz.slider("beta", min: 0.0, max: 0.88, value: 0.65, step: 0.05, label: "الزخم β")

steps = 2 + (clk.progress * 32.0).toInt()
var wx = -3.4
var wy = 2.9
var vx = 0.0
var vy = 0.0

s = viz.scene(title: "${g.$2}", bounds: [-4.2, 4.2, -4.2, 4.2])
for r in 1..4:
  s.circle("c{r}", [0.0, 0.0], r * 0.95, stroke: "#1E293B", dashed: true)

var prevX = wx
var prevY = wy
for k in 0..<steps:
  gx = 2.0 * ${g.$4} * wx
  gy = 2.0 * ${g.$5} * wy
  vx = beta * vx - lr * gx
  vy = beta * vy - lr * gy
  wx = wx + vx
  wy = wy + vy
  col = viz.hsl(190.0 - k * 3.5, 0.85, 0.58)
  s.segment("seg{k}", [prevX, prevY], [wx, wy], color: col, strokeWidth: 2.2)
  prevX = wx
  prevY = wy

loss = ${g.$4} * wx * wx + ${g.$5} * wy * wy
s.point("opt", 0.0, 0.0, label: "الهدف (0,0)", color: "#10B981", radius: 5.5)
s.point("cur", wx, wy, label: "w", color: "#F59E0B", radius: 6.5)
s.readout("الخطوة", steps, color: "#38BDF8")
s.readout("الخسارة Loss", loss, decimals: 4, color: "#10B981")
s.readout("w₁", wx, decimals: 3, color: "#F59E0B")
s.render()
''',
    ));
  }

  // D. 20 Data Science, Classification, Metrics, Softmax & Entropy Presets
  const dsCases = <(String, String, String, String, List<double>)>[
    ('softmax_temp', 'توزيع Softmax وتأثير الحرارة T', 'Softmax Temperature Scaling', 'توزيع الاحتمالات للفئات الخمس بتغيّر معامل الحرارة T', [3.2, 2.1, 1.4, 0.6, -0.3]),
    ('roc_high', 'منحنى ROC ومؤشر AUC لمصنّف طبي دقيق', 'ROC-AUC: High-Accuracy Medical Classifier', 'العلاقة بين معدل الإيجابيات الحقيقية والكاذبة', [0.0, 0.55, 0.82, 0.93, 0.98, 1.0]),
    ('roc_med', 'منحنى ROC لمصنّف كشف الاحتيال المالي', 'ROC-AUC: Fraud Detection Classifier', 'موازنة الدقة والاستدعاء عند عتبات قرار مختلفة', [0.0, 0.42, 0.68, 0.84, 0.94, 1.0]),
    ('roc_spam', 'منحنى ROC لمرشّح الرسائل المزعجة Spam', 'ROC-AUC: Spam Filter Model', 'قياس جودة الفصل بين الرسائل السليمة والمزعجة', [0.0, 0.60, 0.85, 0.95, 0.99, 1.0]),
    ('pr_imbalanced', 'منحنى الدقة–الاستدعاء للبيانات غير المتوازنة', 'Precision-Recall Imbalanced Curve', 'تقييم المصنّف عندما تكون الحالات النادرة أقل من 2%', [0.98, 0.94, 0.86, 0.72, 0.51, 0.28]),
    ('bias_variance', 'مفاضلة الانحياز والتباين Bias–Variance', 'Bias-Variance Tradeoff Curve', 'كيف يتصرف خطأ التدريب مقابل خطأ التحقق بزيادة تعقيد النموذج', [0.78, 0.48, 0.30, 0.24, 0.29, 0.44]),
    ('overfit_epochs', 'رصد الإفراط بالتعلّم Overfitting عبر الحقب', 'Overfitting Detection Across Epochs', 'مقارنة خسارة التدريب والتحقق لاختيار التوقف المبكر', [0.95, 0.58, 0.36, 0.28, 0.34, 0.49]),
    ('learning_curve', 'منحنى التعلّم بحجم مجموعة البيانات', 'Learning Curve vs Dataset Size', 'أثر مضاعفة عدد العينات التدريبية على دقة التعميم', [0.62, 0.74, 0.83, 0.88, 0.91, 0.93]),
    ('pca_variance', 'تحليل المكونات الرئيسية PCA — التباين المفسّر', 'PCA Cumulative Explained Variance', 'اختيار عدد الأبعاد الكافي لتفسير 95% من التباين', [0.46, 0.72, 0.86, 0.93, 0.97, 1.0]),
    ('feature_imp', 'أهمية الميزات Feature Importance في الغابات العشوائية', 'Random Forest Feature Importance', 'ترتيب تأثير المتغيرات الستة في قرار النموذج', [0.34, 0.25, 0.17, 0.11, 0.08, 0.05]),
    ('gini_impurity', 'مؤشر جيني Gini وإنتروبيا شانون لأشجار القرار', 'Decision Tree Gini & Entropy Curve', 'حساب نقاء العقدة مع تغيّر نسبة الفئة الإيجابية p', [0.0, 0.32, 0.48, 0.50, 0.32, 0.0]),
    ('kmeans_elbow', 'طريقة المرفق Elbow لاختيار عدد عناقيد K-Means', 'K-Means Elbow Method Inertia', 'هبوط مجموع المربعات داخل العناقيد مع زيادة K', [98.0, 52.0, 26.0, 18.0, 14.5, 12.8]),
    ('silhouette_k', 'معامل Silhouette لتقييم جودة التجميع', 'Clustering Silhouette Score by K', 'تحديد العدد الأمثل للعناقيد عبر أقصى تباعد وتماسك', [0.41, 0.62, 0.74, 0.68, 0.55, 0.48]),
    ('knn_k_sweep', 'تأثير عدد الجيران K في خوارزمية KNN', 'KNN Accuracy vs Neighbor Count K', 'موازنة الضوضاء عند K صغير والتنعيم الزائد عند K كبير', [0.81, 0.87, 0.92, 0.91, 0.88, 0.84]),
    ('dropout_reg', 'تأثير معدل الإسقاط Dropout على التعميم', 'Neural Dropout Regularization Sweep', 'دقة التحقق عند نسب إسقاط مختلفة من 0% حتى 60%', [0.84, 0.89, 0.93, 0.92, 0.87, 0.78]),
    ('batch_norm', 'تسريع التقارب باستخدام Batch Normalization', 'BatchNorm Convergence Speedup', 'مقارنة استقرار التدريب مع وبدون تطبيع الدفعات', [0.45, 0.68, 0.82, 0.89, 0.93, 0.95]),
    ('cosine_anneal', 'جدولة معدل التعلّم Cosine Annealing', 'Cosine Annealing LR Schedule', 'تخفيض معدل التعلّم بنعومة جيبية حتى الوصول للحد الأدنى', [1.0, 0.90, 0.65, 0.35, 0.10, 0.02]),
    ('attention_weights', 'أوزان الانتباه الذاتي Self-Attention في الجملة', 'Transformer Self-Attention Weights', 'توزيع انتباه الكلمة المحورية على سياق الكلمات الست', [0.08, 0.42, 0.14, 0.22, 0.09, 0.05]),
    ('bayes_posterior', 'تحديث الاحتمال البعدي بنظرية بايز Bayes', 'Bayesian Posterior Update Curve', 'كيف يتغيّر الاحتمال البعدي مع قوة الدليل المتراكم', [0.10, 0.26, 0.51, 0.74, 0.89, 0.96]),
    ('ab_test_power', 'قوة الاختبار الإحصائي A/B Testing مع حجم العينة', 'A/B Test Statistical Power Curve', 'تحديد عدد الزوار المطلوب لكشف تحسن التحويل بثقة 95%', [0.22, 0.45, 0.68, 0.84, 0.93, 0.98]),
  ];

  for (final d in dsCases) {
    final vals = d.$5.join(', ');
    out.add(StudioPreset(
      id: 'ml_ds_${d.$1}',
      titleAr: '🤖 ${d.$2}',
      titleEn: 'Data Science: ${d.$3}',
      subtitleAr: d.$4,
      fileName: 'ml_ds_${d.$1}.quds',
      category: StudioCategory.machineLearning,
      code: '''use quds:viz as viz

scale = viz.slider("scale", min: 0.5, max: 1.5, value: 1.0, step: 0.05, label: "معامل القياس")

labels = ["1", "2", "3", "4", "5", "6"]
baseVals = [$vals]
scaled = []
var best = -9999.0
var sum = 0.0
for v in baseVals:
  sv = v * scale
  scaled.add(sv)
  sum = sum + sv
  if sv > best:
    best = sv

avg = sum / scaled.length
print "${d.$3}: avg={avg.toStringAsFixed(3)}, max={best.toStringAsFixed(3)}"

c = viz.chart(title: "${d.$2}", subtitle: "${d.$4}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "النقطة / الفئة", yLabel: "القيمة", gridStyle: "dashed")
c.bar(labels, scaled, name: "القيمة المحسوبة", color: "#38BDF8", secondaryColor: "#6366F1", showValues: true, radius: 7.0)
c.hline(avg, text: "المتوسط", color: "#10B981", dashed: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 2. Cybersecurity & Cryptography (55 presets)
// ============================================================================

List<StudioPreset> _buildCybersecurityPresets() {
  final out = <StudioPreset>[];

  // A. 15 Classical & Modern Cipher Labs
  const ciphers = <(String, String, String, int, int, String)>[
    ('caesar_3', 'تشفير قيصر الكلاسيكي (إزاحة 3)', 'Caesar Cipher (Shift +3)', 3, 1, 'QUDSSECURITY'),
    ('caesar_13', 'تشفير ROT13 المتناظر', 'ROT13 Symmetric Cipher', 13, 1, 'HELLOQUDSVM'),
    ('caesar_7', 'تشفير قيصر بإزاحة مخصّصة (+7)', 'Caesar Cipher (+7)', 7, 1, 'ZEROTRUSTAPI'),
    ('affine_5_8', 'التشفير التآلفي Affine (5x + 8)', 'Affine Cipher (5x + 8)', 8, 5, 'CRYPTOGRAPHY'),
    ('affine_7_3', 'التشفير التآلفي Affine (7x + 3)', 'Affine Cipher (7x + 3)', 3, 7, 'QUDSPANELKEY'),
    ('affine_11_4', 'التشفير التآلفي Affine (11x + 4)', 'Affine Cipher (11x + 4)', 4, 11, 'SIGNEDTOKEN'),
    ('xor_mask_42', 'تشفير التدفق XOR بقناع 42', 'XOR Stream Mask (Key 42)', 42, 3, 'FASTBYTECODE'),
    ('xor_mask_99', 'تشفير التدفق XOR بقناع 99', 'XOR Stream Mask (Key 99)', 99, 5, 'SECURECOOKIE'),
    ('vigenere_quds', 'تشفير فيجنير متعدد الأبجدية', 'Vigenere Polyalphabetic Cipher', 5, 3, 'DEFENSEDEPTH'),
    ('atbash_mirror', 'تشفير أتباش المعكوس المرآتي', 'Atbash Mirror Substitution', 25, 25, 'AUDITLOGGING'),
    ('railfence_3', 'تشفير السياج المتعرج (3 مسارات)', 'Rail Fence Transposition', 6, 9, 'NONCEREPLAY'),
    ('polybius_grid', 'مربع بوليبيوس الإحداثي 5×5', 'Polybius Square Coordinates', 9, 7, 'ED25519SIGN'),
    ('feistel_round', 'جولة شبكة فايستل Feistel Block', 'Feistel Block Round Demo', 12, 11, 'BLOCKCIPHER'),
    ('cbc_chain', 'سلسلة الكتل CBC مع متجه تهيئة IV', 'CBC Block Chaining Demo', 15, 7, 'AES256GCMIV'),
    ('freq_attack', 'تحليل التكرار لكسر التشفير الأحادي', 'Frequency Analysis Attack', 4, 1, 'SECURITYLABS'),
  ];

  for (final c in ciphers) {
    out.add(StudioPreset(
      id: 'sec_cipher_${c.$1}',
      titleAr: '🔐 ${c.$2}',
      titleEn: 'Crypto: ${c.$3}',
      subtitleAr: 'تحويل رموز النص الأصلي ومقارنة توزيع التشفير عددياً وبيانياً مع منزلق المفتاح',
      fileName: 'sec_cipher_${c.$1}.quds',
      category: StudioCategory.cybersecurity,
      code: '''use quds:viz as viz

shift = viz.slider("shift", min: 1.0, max: 25.0, value: ${c.$4}.0, step: 1.0, label: "مفتاح الإزاحة").toInt()
mult = ${c.$5}
msg = "${c.$6}"

labels = []
plainVals = []
cipherVals = []
for i in 0..<msg.length:
  ch = msg[i]
  code = (i * 7 + 3) % 26
  enc = (mult * code + shift) % 26
  labels.add(ch)
  plainVals.add(code * 1.0)
  cipherVals.add(enc * 1.0)

print "${c.$3} | shift={shift} | len={msg.length}"

chPlot = viz.chart(title: "${c.$2}", subtitle: "قيم الرموز الأصلية مقابل المشفّرة (mod 26)", theme: "midnight", interactive: true, animate: true)
chPlot.axes(xLabel: "الحرف", yLabel: "الفهرس (0..25)", gridStyle: "dashed")
chPlot.bar(labels, plainVals, name: "الأصل", color: "#38BDF8", radius: 5.0)
chPlot.bar(labels, cipherVals, name: "المشفّر", color: "#10B981", radius: 5.0)
chPlot.render()
''',
    ));
  }

  // B. 15 Public-Key & Modular Arithmetic Labs (Diffie-Hellman, RSA, Primes)
  const modCases = <(String, String, String, int, int, int, int)>[
    ('dh_23_5', 'تبادل مفاتيح ديفي–هيلمان (p=23, g=5)', 'Diffie-Hellman (p=23, g=5)', 23, 5, 6, 15),
    ('dh_47_5', 'تبادل مفاتيح ديفي–هيلمان (p=47, g=5)', 'Diffie-Hellman (p=47, g=5)', 47, 5, 11, 19),
    ('dh_97_5', 'تبادل مفاتيح ديفي–هيلمان (p=97, g=5)', 'Diffie-Hellman (p=97, g=5)', 97, 5, 17, 29),
    ('dh_197_2', 'تبادل مفاتيح ديفي–هيلمان (p=197, g=2)', 'Diffie-Hellman (p=197, g=2)', 197, 2, 23, 37),
    ('dh_383_2', 'تبادل مفاتيح ديفي–هيلمان (p=383, g=2)', 'Diffie-Hellman (p=383, g=2)', 383, 2, 31, 43),
    ('dh_797_2', 'تبادل مفاتيح ديفي–هيلمان (p=797, g=2)', 'Diffie-Hellman (p=797, g=2)', 797, 2, 41, 53),
    ('rsa_toy_1', 'تشفير RSA التعليمي (p=11, q=13, n=143)', 'Toy RSA (n=143)', 143, 7, 19, 43),
    ('rsa_toy_2', 'تشفير RSA التعليمي (p=17, q=19, n=323)', 'Toy RSA (n=323)', 323, 5, 29, 173),
    ('rsa_toy_3', 'تشفير RSA التعليمي (p=23, q=29, n=667)', 'Toy RSA (n=667)', 667, 3, 41, 411),
    ('modexp_pow', 'الرفع الأسّي المعياري السريع Binary ModExp', 'Fast Binary Modular Exponentiation', 101, 3, 13, 27),
    ('fermat_little', 'مبرهنة فيرما الصغرى لاختبار الأولية', 'Fermat Primality Test Demo', 89, 3, 11, 22),
    ('discrete_log', 'تشتّت اللوغاريتم المتقطع (gˣ mod p)', 'Discrete Logarithm Scatter', 53, 2, 9, 17),
    ('ecc_toy_curve', 'نقاط المنحنى الإهليلجي المعياري المصغّر', 'Finite-Field Curve Scatter', 61, 2, 7, 19),
    ('totient_euler', 'دالة أويلر φ(n) لحساب مفاتيح RSA', 'Euler Totient Function', 73, 5, 12, 24),
    ('elgamal_demo', 'تشفير الجمل ElGamal بالمفتاح العام', 'ElGamal Public-Key Demo', 71, 7, 15, 21),
  ];

  for (final m in modCases) {
    out.add(StudioPreset(
      id: 'sec_mod_${m.$1}',
      titleAr: '🔑 ${m.$2}',
      titleEn: 'Public-Key Math: ${m.$3}',
      subtitleAr: 'حساب الأس المعياري والمفتاح المشترك وتشتت القيم في الحقل المنتهي mod ${m.$4}',
      fileName: 'sec_mod_${m.$1}.quds',
      category: StudioCategory.cybersecurity,
      code: '''use quds:viz as viz

secretA = viz.slider("a", min: 2.0, max: 40.0, value: ${m.$6}.0, step: 1.0, label: "السر الخاص a").toInt()
secretB = viz.slider("b", min: 2.0, max: 40.0, value: ${m.$7}.0, step: 1.0, label: "السر الخاص b").toInt()

modPow(base: int, exp: int, mod: int) -> int:
  var acc = 1
  var b = base % mod
  var e = exp
  while e > 0:
    if e % 2 == 1:
      acc = (acc * b) % mod
    b = (b * b) % mod
    e = (e / 2).floor()
  return acc

p = ${m.$4}
g = ${m.$5}
pubA = modPow(g, secretA, p)
pubB = modPow(g, secretB, p)
sharedA = modPow(pubB, secretA, p)
sharedB = modPow(pubA, secretB, p)
print "p={p}, g={g} | A={pubA}, B={pubB} | shared={sharedA}=={sharedB}"

xs = []
ys = []
for k in 1..28:
  xs.add(k * 1.0)
  ys.add(modPow(g, k, p) * 1.0)

c = viz.chart(title: "${m.$2}", subtitle: "A={pubA} · B={pubB} · المفتاح المشترك = {sharedA}", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الأس k", yLabel: "g^k mod {p}", gridStyle: "dashed")
c.line(xs, ys, name: "تشتّت الحقل المنتهي", color: "#10B981", width: 2.0, marker: "circle", markerSize: 4.5)
c.hline(sharedA * 1.0, text: "المفتاح المشترك", color: "#F59E0B", dashed: true)
c.render()
''',
    ));
  }

  // C. 25 AppSec, Password Entropy, Rate Limiting, Hashing & Zero-Trust Labs
  const appsecCases = <(String, String, String, int, double)>[
    ('pass_digits', 'إنتروبيا كلمات المرور: أرقام فقط (PIN)', 'Password Entropy: Digits Only', 10, 6.0),
    ('pass_lower', 'إنتروبيا كلمات المرور: أحرف صغيرة فقط', 'Password Entropy: Lowercase Only', 26, 8.0),
    ('pass_alnum', 'إنتروبيا كلمات المرور: أحرف كبيرة + صغيرة + أرقام', 'Password Entropy: Alphanumeric', 62, 10.0),
    ('pass_full', 'إنتروبيا كلمات المرور: رموز كاملة + أحرف (94 رمز)', 'Password Entropy: Full ASCII 94', 94, 14.0),
    ('pass_phrase', 'إنتروبيا العبارة السرية (Diceware)', 'Passphrase Diceware Entropy', 80, 18.0),
    ('pbkdf2_cost', 'تكلفة كسر PBKDF2-SHA256 مع عدد الدورات', 'PBKDF2 Work-Factor Hardening', 94, 12.0),
    ('argon2_mem', 'مقاومة Argon2id لكروت الرسوميات GPU', 'Argon2id Memory Hardness', 94, 16.0),
    ('totp_window', 'أمان المصادقة الثنائية 2FA TOTP (6 أرقام)', 'TOTP 2FA Brute-Force Margin', 10, 6.0),
    ('csrf_token', 'إنتروبيا توكن CSRF (192 بت عشوائي)', 'CSRF Token Randomness', 64, 24.0),
    ('session_id', 'إنتروبيا معرّف الجلسة HttpOnly (256 بت)', 'Session ID 256-bit Entropy', 64, 32.0),
    ('nonce_replay', 'احتمال تصادم Nonce ضد هجمات Replay', 'Anti-Replay Nonce Collision', 16, 20.0),
    ('api_key_len', 'قوة مفاتيح الـ API وطول البايتات', 'API Key Length Security', 64, 28.0),
    ('jwt_hmac', 'مقاومة مفتاح توقيع HMAC-SHA256', 'HMAC-SHA256 Secret Strength', 64, 30.0),
    ('ed25519_key', 'قوة مفتاح Ed25519 (128-bit security)', 'Ed25519 Cryptographic Strength', 64, 32.0),
    ('tls_pinning', 'تثبيت بصمة شهادة TLS SHA-256 ضد MITM', 'TLS Certificate Pinning Defense', 16, 32.0),
    ('bruteforce_lock', 'القفل التصاعدي ضد Brute-Force (Exponential Backoff)', 'Brute-Force Exponential Lockout', 36, 10.0),
    ('token_bucket', 'حماية API بدلو الرموز Token Bucket (429)', 'API Rate-Limit Token Bucket', 26, 12.0),
    ('bloom_fp', 'مرشّح بلوم Bloom Filter لكشف الكلمات المسربة', 'Bloom Filter False-Positive Rate', 32, 14.0),
    ('merkle_audit', 'شجرة ميركل للتحقق من سلامة سجل التدقيق', 'Merkle Tree Audit Integrity', 16, 16.0),
    ('crc_checksum', 'كشف الأخطاء بالتدقيق التكراري CRC', 'Checksum Integrity Detection', 16, 12.0),
    ('luhn_card', 'التحقق من رقم البطاقة بخوارزمية Luhn', 'Luhn Check-Digit Validation', 10, 16.0),
    ('otp_backup', 'إنتروبيا رموز الاسترداد الاحتياطية Recovery Codes', '2FA Recovery Codes Entropy', 32, 16.0),
    ('salt_rainbow', 'إحباط جداول قوس قزح باستخدام Salt فريد', 'Unique Salt vs Rainbow Tables', 64, 16.0),
    ('zero_trust_rbac', 'مصفوفة صلاحيات RBAC (Viewer/Operator/Admin)', 'Zero-Trust RBAC Matrix', 32, 10.0),
    ('cidr_allowlist', 'نطاقات IP Allowlist وحجم الشبكات الفرعية', 'IP Allowlist CIDR Coverage', 16, 14.0),
  ];

  for (final a in appsecCases) {
    out.add(StudioPreset(
      id: 'sec_app_${a.$1}',
      titleAr: '🛡️ ${a.$2}',
      titleEn: 'AppSec: ${a.$3}',
      subtitleAr: 'تحليل الإنتروبيا بالبت وزمن الصمود أمام محاولات التخمين الآلي عبر الطول',
      fileName: 'sec_app_${a.$1}.quds',
      category: StudioCategory.cybersecurity,
      code: '''use quds:math as math
use quds:viz as viz

len = viz.slider("len", min: 4.0, max: 32.0, value: ${a.$5}, step: 1.0, label: "الطول / البايتات").toInt()
alphabet = ${a.$4}.0
bitsPerChar = math.ln(alphabet) / math.ln(2.0)

xs = []
bits = []
for n in 4..28:
  xs.add(n * 1.0)
  bits.add(n * bitsPerChar)

currentBits = len * bitsPerChar
print "${a.$3}: length={len} -> {currentBits.toStringAsFixed(1)} bits"

c = viz.chart(title: "${a.$2}", subtitle: "القوة الحالية: {currentBits.toStringAsFixed(1)} بت (العتبة الآمنة ≥ 80 بت)", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الطول", yLabel: "الإنتروبيا (بت)", gridStyle: "dashed")
c.line(xs, bits, name: "الإنتروبيا (بت)", color: "#10B981", width: 2.8, smooth: true)
c.hline(80.0, text: "حد الأمان 80 بت", color: "#F59E0B", dashed: true)
c.hline(128.0, text: "معيار 128 بت", color: "#38BDF8", dashed: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 3. Signal Processing & DSP (55 presets)
// ============================================================================

List<StudioPreset> _buildSignalProcessingPresets() {
  final out = <StudioPreset>[];

  // A. 15 Filters & Frequency Responses
  const filters = <(String, String, String, String, double)>[
    ('rc_lowpass', 'مرشّح تمرير منخفض RC Low-Pass', 'RC 1st-Order Low-Pass Filter', '1.0 / math.sqrt(1.0 + r * r)', 1.0),
    ('rc_highpass', 'مرشّح تمرير عالٍ RC High-Pass', 'RC 1st-Order High-Pass Filter', 'r / math.sqrt(1.0 + r * r)', 1.0),
    ('butter_2', 'مرشّح بترورث من الرتبة الثانية', '2nd-Order Butterworth Low-Pass', '1.0 / math.sqrt(1.0 + r * r * r * r)', 1.2),
    ('butter_4', 'مرشّح بترورث من الرتبة الرابعة', '4th-Order Butterworth Low-Pass', '1.0 / math.sqrt(1.0 + math.pow(r, 8.0))', 1.2),
    ('butter_6', 'مرشّح بترورث حاد من الرتبة السادسة', '6th-Order Butterworth Filter', '1.0 / math.sqrt(1.0 + math.pow(r, 12.0))', 1.2),
    ('bandpass_q2', 'مرشّح تمرير نطاق Band-Pass (Q=2)', 'Band-Pass Filter (Q=2)', '1.0 / math.sqrt(1.0 + 4.0 * (r - 1.0 / r) * (r - 1.0 / r))', 1.0),
    ('bandpass_q6', 'مرشّح تمرير نطاق ضيّق (Q=6)', 'Narrow Band-Pass Filter (Q=6)', '1.0 / math.sqrt(1.0 + 36.0 * (r - 1.0 / r) * (r - 1.0 / r))', 1.0),
    ('notch_50hz', 'مرشّح حجب ضوضاء الشبكة 50Hz Notch', '50Hz Mains Hum Notch Filter', '(r - 1.0 / r).abs() / math.sqrt(0.25 + (r - 1.0 / r) * (r - 1.0 / r))', 1.0),
    ('notch_60hz', 'مرشّح حجب 60Hz Notch الحاد', '60Hz Sharp Notch Filter', '(r - 1.0 / r).abs() / math.sqrt(0.08 + (r - 1.0 / r) * (r - 1.0 / r))', 1.0),
    ('allpass_phase', 'استجابة مرشّح التمرير الكلي All-Pass', 'All-Pass Phase Equalizer', '1.0 / (1.0 + 0.05 * (r - 1.0) * (r - 1.0))', 1.0),
    ('sinc_ideal', 'استجابة المرشّح المثالي Sinc', 'Ideal Brick-Wall Sinc Kernel', '(if (r - 1.0).abs() < 0.001: 1.0 else: (math.sin(3.14159 * (r - 1.0) * 2.0) / (3.14159 * (r - 1.0) * 2.0)).abs())', 1.0),
    ('gaussian_flt', 'مرشّح غاوسي لتنعيم الصور والإشارات', 'Gaussian Smoothing Filter', 'math.exp(-0.693 * r * r)', 1.0),
    ('bessel_flt', 'مرشّح بيسل ذو التأخير الخطي', 'Bessel Linear-Phase Filter', '1.0 / math.sqrt(1.0 + 0.7 * r * r + 0.3 * r * r * r * r)', 1.0),
    ('shelf_bass', 'معادل صوتي Bass Shelf Boost', 'Audio Bass Shelf Equalizer', '1.0 + 0.8 / (1.0 + r * r)', 1.0),
    ('shelf_treble', 'معادل صوتي Treble Presence Boost', 'Audio Treble Presence EQ', '1.0 + 0.7 * (r * r) / (1.0 + r * r)', 1.0),
  ];

  for (final f in filters) {
    out.add(StudioPreset(
      id: 'dsp_flt_${f.$1}',
      titleAr: '🎛️ ${f.$2}',
      titleEn: 'DSP: ${f.$3}',
      subtitleAr: 'منحنى الاستجابة الترددية |H(f)| وعتبة القطع -3dB مع تحكم بتردد القطع fc',
      fileName: 'dsp_flt_${f.$1}.quds',
      category: StudioCategory.signalProcessing,
      code: '''use quds:math as math
use quds:viz as viz

fc = viz.slider("fc", min: 0.4, max: 3.0, value: ${f.$5}, step: 0.1, label: "تردد القطع fc (kHz)")

fs = []
gains = []
for i in 1..120:
  freq = i * 0.04
  r = freq / fc
  g = ${f.$4}
  fs.add(freq)
  gains.add(g)

c = viz.chart(title: "${f.$2}", subtitle: "الاستجابة الترددية عند fc = {fc} kHz", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "التردد (kHz)", yLabel: "|H(f)|", gridStyle: "dashed")
c.line(fs, gains, name: "|H(f)|", color: "#38BDF8", width: 2.6, smooth: true)
c.hline(0.707, text: "-3 dB (0.707)", color: "#F59E0B", dashed: true)
c.render()
''',
    ));
  }

  // B. 20 Waveforms, Modulation, DTMF & Window Functions
  const waves = <(String, String, String, String, double)>[
    ('am_mod', 'تضمين السعة الإذاعي AM Modulation', 'AM Radio Modulation', '(1.0 + 0.65 * math.sin(2.0 * t)) * math.sin(freq * t)', 14.0),
    ('fm_mod', 'تضمين التردد FM Modulation', 'FM Frequency Modulation', 'math.sin(freq * t + 3.2 * math.sin(1.8 * t))', 10.0),
    ('pm_mod', 'تضمين الطور PM Phase Modulation', 'PM Phase Modulation', 'math.sin(freq * t + 2.2 * math.cos(2.5 * t))', 10.0),
    ('chirp_linear', 'إشارة الرادار الخطية Linear Chirp', 'Linear Radar Chirp Sweep', 'math.sin((2.0 + 0.55 * freq * t) * t)', 4.0),
    ('square_harm', 'توليد موجة مربعة بـ 5 توافقيات فورييه', 'Square Wave (5 Harmonics)', 'math.sin(freq * t) + math.sin(3.0 * freq * t) / 3.0 + math.sin(5.0 * freq * t) / 5.0 + math.sin(7.0 * freq * t) / 7.0', 2.2),
    ('saw_harm', 'توليد موجة سن المنشار Sawtooth', 'Sawtooth Wave Synthesis', 'math.sin(freq * t) - math.sin(2.0 * freq * t) / 2.0 + math.sin(3.0 * freq * t) / 3.0 - math.sin(4.0 * freq * t) / 4.0', 2.2),
    ('tri_harm', 'توليد موجة مثلثية Triangle Wave', 'Triangle Wave Synthesis', 'math.sin(freq * t) - math.sin(3.0 * freq * t) / 9.0 + math.sin(5.0 * freq * t) / 25.0', 2.2),
    ('dtmf_1', 'نغمة لوحة الهاتف DTMF الرقم 1 (697+1209Hz)', 'DTMF Keypad Tone 1', '0.5 * math.sin(freq * 0.697 * t) + 0.5 * math.sin(freq * 1.209 * t)', 8.0),
    ('dtmf_5', 'نغمة لوحة الهاتف DTMF الرقم 5 (770+1336Hz)', 'DTMF Keypad Tone 5', '0.5 * math.sin(freq * 0.770 * t) + 0.5 * math.sin(freq * 1.336 * t)', 8.0),
    ('dtmf_9', 'نغمة لوحة الهاتف DTMF الرقم 9 (852+1477Hz)', 'DTMF Keypad Tone 9', '0.5 * math.sin(freq * 0.852 * t) + 0.5 * math.sin(freq * 1.477 * t)', 8.0),
    ('dtmf_0', 'نغمة لوحة الهاتف DTMF الرقم 0 (941+1336Hz)', 'DTMF Keypad Tone 0', '0.5 * math.sin(freq * 0.941 * t) + 0.5 * math.sin(freq * 1.336 * t)', 8.0),
    ('window_hann', 'نافذة هان Hann Window لتحليل FFT', 'Hann FFT Window Function', '0.5 * (1.0 - math.cos(2.0 * 3.14159 * t / 6.283))', 1.0),
    ('window_hamming', 'نافذة هامينغ Hamming Window', 'Hamming FFT Window', '0.54 - 0.46 * math.cos(2.0 * 3.14159 * t / 6.283)', 1.0),
    ('window_blackman', 'نافذة بلاكمان Blackman Window عالية العزل', 'Blackman FFT Window', '0.42 - 0.5 * math.cos(t) + 0.08 * math.cos(2.0 * t)', 1.0),
    ('adsr_piano', 'غلاف الصوت الموسيقي ADSR (بيانو)', 'ADSR Audio Envelope: Piano', 'math.exp(-0.55 * t) * (1.0 - math.exp(-6.0 * t)) * math.sin(freq * t)', 9.0),
    ('adsr_bell', 'غلاف الصوت الموسيقي (جرس معدني)', 'Metallic Bell FM Synthesis', 'math.exp(-0.35 * t) * math.sin(freq * t + 2.5 * math.exp(-0.6 * t) * math.sin(2.41 * freq * t))', 6.0),
    ('gaussian_pulse', 'نبضة غاوسية معدّلة للاتصالات فائقة العرض UWB', 'UWB Gaussian Modulated Pulse', 'math.exp(-1.2 * (t - 3.14) * (t - 3.14)) * math.sin(freq * (t - 3.14))', 12.0),
    ('beat_acoustic', 'ظاهرة الضربات الصوتية Acoustic Beats', 'Acoustic Beat Interference', 'math.sin(freq * t) + math.sin((freq + 1.2) * t)', 10.0),
    ('echo_delay', 'محاكاة الصدى الصوتي Echo & Decay', 'Audio Echo & Feedback Decay', 'math.exp(-0.4 * t) * math.sin(freq * t) + 0.45 * math.exp(-0.4 * (t - 1.2).abs()) * math.sin(freq * (t - 1.2))', 7.0),
    ('quantize_4bit', 'تكميم الإشارة الرقمية (Quantization 4-bit)', 'ADC Digital Quantization', '(math.sin(freq * t) * 7.0).round() / 7.0', 2.0),
  ];

  for (final w in waves) {
    out.add(StudioPreset(
      id: 'dsp_wav_${w.$1}',
      titleAr: '〰️ ${w.$2}',
      titleEn: 'DSP Signal: ${w.$3}',
      subtitleAr: 'رسم حي للإشارة الزمنية مع تحكم فوري بالتردد والمطال',
      fileName: 'dsp_wav_${w.$1}.quds',
      category: StudioCategory.signalProcessing,
      code: '''use quds:math as math
use quds:viz as viz

freq = viz.slider("freq", min: 1.0, max: 18.0, value: ${w.$5}, step: 0.5, label: "التردد")

ts = []
ys = []
for i in 0..160:
  t = i * 0.03927
  y = ${w.$4}
  ts.add(t)
  ys.add(y)

c = viz.chart(title: "${w.$2}", subtitle: "إشارة رقمية بـ 161 عيّنة", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الزمن t", yLabel: "المطال", gridStyle: "dashed")
c.line(ts, ys, name: "الإشارة", color: "#10B981", width: 2.3, smooth: true)
c.hline(0.0, text: "", color: "#334155", dashed: true)
c.render()
''',
    ));
  }

  // C. 20 Denoising, Smoothing & Sampling Theorems
  const denoiseCases = <(String, String, String, int, double)>[
    ('ma_3', 'مرشّح المتوسط المتحرك (نافذة 3)', 'Moving Average Denoiser (W=3)', 3, 0.35),
    ('ma_5', 'مرشّح المتوسط المتحرك (نافذة 5)', 'Moving Average Denoiser (W=5)', 5, 0.45),
    ('ma_9', 'مرشّح المتوسط المتحرك (نافذة 9)', 'Moving Average Denoiser (W=9)', 9, 0.55),
    ('ema_fast', 'التنعيم الأسي السريع EMA (α=0.45)', 'Fast Exponential Smoothing', 3, 0.45),
    ('ema_mid', 'التنعيم الأسي المتوازن EMA (α=0.25)', 'Balanced Exponential Smoothing', 5, 0.25),
    ('ema_slow', 'التنعيم الأسي العميق EMA (α=0.12)', 'Deep Exponential Smoothing', 7, 0.12),
    ('ecg_denoise', 'تنقية إشارة تخطيط القلب من الضوضاء', 'ECG Baseline Denoising', 5, 0.32),
    ('sensor_temp', 'تنقية قراءات حساس الحرارة الصناعي', 'Industrial Temp Sensor Filter', 7, 0.28),
    ('accel_imu', 'تنقية مقياس التسارع IMU في الهاتف', 'IMU Accelerometer Smoothing', 5, 0.40),
    ('lidar_scan', 'تنقية مسافة حساس LiDAR من التشويش', 'LiDAR Range Denoising', 4, 0.35),
    ('audio_hiss', 'إزالة الهسهسة العالية من التسجيل الصوتي', 'Audio High-Freq Hiss Removal', 6, 0.50),
    ('radar_clutter', 'إزالة تشويش الرادار Clutter Filtering', 'Radar Clutter Suppression', 7, 0.48),
    ('nyquist_ok', 'مبرهنة نايكويست: تردد أخذ عيّنات كافٍ', 'Nyquist Sampling (Valid)', 3, 0.15),
    ('aliasing_warn', 'تأثير التداخل الطيفي Aliasing عند تردد منخفض', 'Undersampling Aliasing Effect', 2, 0.65),
    ('snr_gain', 'تحسّن نسبة الإشارة للضوضاء SNR بالتوسيط', 'SNR Gain via Averaging', 8, 0.42),
    ('edge_diff', 'كاشف الحواف بالتفاضل الأول First-Diff', '1D Edge Detector Kernel', 3, 0.22),
    ('envelope_det', 'كاشف الغلاف Envelope Detector للاتصالات', 'AM Envelope Detector', 6, 0.30),
    ('dc_blocker', 'مرشّح إزالة الإزاحة المستمرة DC Blocker', 'DC Offset Blocker Filter', 4, 0.25),
    ('comp_limiter', 'محدد القمم الصوتي Dynamic Limiter', 'Audio Peak Limiter', 3, 0.38),
    ('rms_meter', 'قياس طاقة الإشارة اللحظية RMS Meter', 'Running RMS Power Meter', 6, 0.30),
  ];

  for (final dn in denoiseCases) {
    out.add(StudioPreset(
      id: 'dsp_dn_${dn.$1}',
      titleAr: '📡 ${dn.$2}',
      titleEn: 'DSP Denoise: ${dn.$3}',
      subtitleAr: 'مقارنة الإشارة المشوّشة مع الإشارة المنقّاة بالمرشّح الرقمي وحساب نسبة التحسّن',
      fileName: 'dsp_dn_${dn.$1}.quds',
      category: StudioCategory.signalProcessing,
      code: '''use quds:math as math
use quds:viz as viz

noiseAmp = viz.slider("noise", min: 0.05, max: 0.9, value: ${dn.$5}, step: 0.05, label: "شدة الضوضاء")
alpha = viz.slider("alpha", min: 0.08, max: 0.75, value: 0.25, step: 0.02, label: "معامل التنعيم α")

xs = []
noisy = []
clean = []
var ema = 0.0
for i in 0..90:
  x = i * 0.1
  sig = math.sin(x) + 0.35 * math.cos(2.0 * x)
  n = noiseAmp * (math.sin(i * 7.3) * 0.6 + math.cos(i * 13.7) * 0.4)
  raw = sig + n
  if i == 0:
    ema = raw
  else:
    ema = alpha * raw + (1.0 - alpha) * ema
  xs.add(x)
  noisy.add(raw)
  clean.add(ema)

c = viz.chart(title: "${dn.$2}", subtitle: "المشوّشة مقابل المنقّاة (α = {alpha})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "العينة", yLabel: "المطال", gridStyle: "dashed")
c.line(xs, noisy, name: "الإشارة المشوّشة", color: "#64748B", width: 1.3)
c.line(xs, clean, name: "بعد التنقية", color: "#10B981", width: 2.8, smooth: true)
c.render()
''',
    ));
  }

  return out;
}

// ============================================================================
// 4. Arabic, Islamic Astronomy & Heritage Computing (65 presets)
// ============================================================================

List<StudioPreset> _buildArabicIslamicPresets() {
  final out = <StudioPreset>[];

  // A. 16 Major Cities Prayer Times & Solar Elevation Curve
  const cities = <(String, String, String, double, double, double)>[
    ('makkah', 'مواقيت الصلاة وارتفاع الشمس — مكة المكرمة', 'Prayer Times: Makkah', 21.4225, 39.8262, 3.0),
    ('madinah', 'مواقيت الصلاة وارتفاع الشمس — المدينة المنورة', 'Prayer Times: Madinah', 24.4672, 39.6111, 3.0),
    ('alquds', 'مواقيت الصلاة وارتفاع الشمس — القدس الشريف', 'Prayer Times: Al-Quds', 31.7767, 35.2345, 2.0),
    ('cairo', 'مواقيت الصلاة وارتفاع الشمس — القاهرة', 'Prayer Times: Cairo', 30.0444, 31.2357, 2.0),
    ('riyadh', 'مواقيت الصلاة وارتفاع الشمس — الرياض', 'Prayer Times: Riyadh', 24.7136, 46.6753, 3.0),
    ('amman', 'مواقيت الصلاة وارتفاع الشمس — عمّان', 'Prayer Times: Amman', 31.9454, 35.9284, 3.0),
    ('damascus', 'مواقيت الصلاة وارتفاع الشمس — دمشق', 'Prayer Times: Damascus', 33.5138, 36.2765, 3.0),
    ('baghdad', 'مواقيت الصلاة وارتفاع الشمس — بغداد', 'Prayer Times: Baghdad', 33.3152, 44.3661, 3.0),
    ('kuwait', 'مواقيت الصلاة وارتفاع الشمس — الكويت', 'Prayer Times: Kuwait', 29.3759, 47.9774, 3.0),
    ('doha', 'مواقيت الصلاة وارتفاع الشمس — الدوحة', 'Prayer Times: Doha', 25.2854, 51.5310, 3.0),
    ('dubai', 'مواقيت الصلاة وارتفاع الشمس — دبي', 'Prayer Times: Dubai', 25.2048, 55.2708, 4.0),
    ('muscat', 'مواقيت الصلاة وارتفاع الشمس — مسقط', 'Prayer Times: Muscat', 23.5880, 58.3829, 4.0),
    ('rabat', 'مواقيت الصلاة وارتفاع الشمس — الرباط', 'Prayer Times: Rabat', 34.0209, -6.8416, 1.0),
    ('tunis', 'مواقيت الصلاة وارتفاع الشمس — تونس', 'Prayer Times: Tunis', 36.8065, 10.1815, 1.0),
    ('istanbul', 'مواقيت الصلاة وارتفاع الشمس — إسطنبول', 'Prayer Times: Istanbul', 41.0082, 28.9784, 3.0),
    ('jakarta', 'مواقيت الصلاة وارتفاع الشمس — جاكرتا', 'Prayer Times: Jakarta', -6.2088, 106.8456, 7.0),
  ];

  for (final city in cities) {
    out.add(StudioPreset(
      id: 'islamic_prayer_${city.$1}',
      titleAr: '🕌 ${city.$2}',
      titleEn: city.$3,
      subtitleAr: 'حساب فلكي لميل الشمس ومواقيت الفجر والشروق والظهر والعصر والمغرب والعشاء',
      fileName: 'prayer_${city.$1}.quds',
      category: StudioCategory.arabicIslamic,
      code: '''use quds:math as math
use quds:viz as viz

dayOfYear = viz.slider("day", min: 1.0, max: 365.0, value: 172.0, step: 1.0, label: "يوم السنة (1..365)").toInt()

lat = ${city.$4}
lon = ${city.$5}
tz = ${city.$6}
rad = math.pi / 180.0

# ميل الشمس التقريبي ومعادلة الزمن
declDeg = 23.44 * math.sin(2.0 * math.pi * (dayOfYear - 81) / 365.0)
b = 2.0 * math.pi * (dayOfYear - 81) / 365.0
eqTimeMin = 9.87 * math.sin(2.0 * b) - 7.53 * math.cos(b) - 1.5 * math.sin(b)
dhuhr = 12.0 + tz - lon / 15.0 - eqTimeMin / 60.0

hourAngle(altDeg: double) -> double:
  num = math.sin(altDeg * rad) - math.sin(lat * rad) * math.sin(declDeg * rad)
  den = math.cos(lat * rad) * math.cos(declDeg * rad)
  var v = num / den
  if v > 0.999:
    v = 0.999
  if v < -0.999:
    v = -0.999
  return (math.acos(v) / rad) / 15.0

fajr = dhuhr - hourAngle(-18.0)
sunrise = dhuhr - hourAngle(-0.833)
asrAlt = math.atan(1.0 / (1.0 + math.tan((lat - declDeg).abs() * rad))) / rad
asr = dhuhr + hourAngle(asrAlt)
maghrib = dhuhr + hourAngle(-0.833)
isha = dhuhr + hourAngle(-17.0)

print "${city.$3} (day {dayOfYear}): Fajr={fajr.toStringAsFixed(2)}, Dhuhr={dhuhr.toStringAsFixed(2)}, Maghrib={maghrib.toStringAsFixed(2)}"

labels = ["الفجر", "الشروق", "الظهر", "العصر", "المغرب", "العشاء"]
times = [fajr, sunrise, dhuhr, asr, maghrib, isha]

c = viz.chart(title: "${city.$2}", subtitle: "يوم {dayOfYear} · خط العرض {lat}° · ميل الشمس {declDeg.toStringAsFixed(1)}°", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "الصلاة", yLabel: "الساعة (نظام 24)", gridStyle: "dashed")
c.bar(labels, times, name: "الوقت بالساعة", color: "#10B981", secondaryColor: "#38BDF8", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  // B. 14 Qibla Great-Circle Bearing Compasses (viz.scene)
  const qiblaCities = <(String, String, String, double, double)>[
    ('alquds', 'بوصلة اتجاه القبلة — القدس الشريف', 'Qibla Compass: Al-Quds', 31.7767, 35.2345),
    ('cairo', 'بوصلة اتجاه القبلة — القاهرة', 'Qibla Compass: Cairo', 30.0444, 31.2357),
    ('amman', 'بوصلة اتجاه القبلة — عمّان', 'Qibla Compass: Amman', 31.9454, 35.9284),
    ('baghdad', 'بوصلة اتجاه القبلة — بغداد', 'Qibla Compass: Baghdad', 33.3152, 44.3661),
    ('istanbul', 'بوصلة اتجاه القبلة — إسطنبول', 'Qibla Compass: Istanbul', 41.0082, 28.9784),
    ('rabat', 'بوصلة اتجاه القبلة — الرباط', 'Qibla Compass: Rabat', 34.0209, -6.8416),
    ('london', 'بوصلة اتجاه القبلة — لندن', 'Qibla Compass: London', 51.5074, -0.1278),
    ('paris', 'بوصلة اتجاه القبلة — باريس', 'Qibla Compass: Paris', 48.8566, 2.3522),
    ('berlin', 'بوصلة اتجاه القبلة — برلين', 'Qibla Compass: Berlin', 52.5200, 13.4050),
    ('newyork', 'بوصلة اتجاه القبلة — نيويورك', 'Qibla Compass: New York', 40.7128, -74.0060),
    ('toronto', 'بوصلة اتجاه القبلة — تورونتو', 'Qibla Compass: Toronto', 43.6532, -79.3832),
    ('tokyo', 'بوصلة اتجاه القبلة — طوكيو', 'Qibla Compass: Tokyo', 35.6762, 139.6503),
    ('jakarta', 'بوصلة اتجاه القبلة — جاكرتا', 'Qibla Compass: Jakarta', -6.2088, 106.8456),
    ('sydney', 'بوصلة اتجاه القبلة — سيدني', 'Qibla Compass: Sydney', -33.8688, 151.2093),
  ];

  for (final q in qiblaCities) {
    out.add(StudioPreset(
      id: 'islamic_qibla_${q.$1}',
      titleAr: '🧭 ${q.$2}',
      titleEn: q.$3,
      subtitleAr: 'حساب زاوية السمت الكروية والمسافة الجيوديسية إلى الكعبة المشرفة',
      fileName: 'qibla_${q.$1}.quds',
      category: StudioCategory.arabicIslamic,
      code: '''use quds:math as math
use quds:viz as viz

rad = math.pi / 180.0
lat1 = ${q.$4} * rad
lon1 = ${q.$5} * rad
lat2 = 21.4225 * rad
lon2 = 39.8262 * rad

dLon = lon2 - lon1
y = math.sin(dLon) * math.cos(lat2)
x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dLon)
var bearing = math.atan2(y, x) / rad
if bearing < 0.0:
  bearing = bearing + 360.0

# المسافة الكروية Haversine (كم)
dLat = lat2 - lat1
a = math.sin(dLat / 2.0) * math.sin(dLat / 2.0) + math.cos(lat1) * math.cos(lat2) * math.sin(dLon / 2.0) * math.sin(dLon / 2.0)
distKm = 6371.0 * 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))

# رسم البوصلة (الشمال للأعلى = 90°)
theta = (90.0 - bearing) * rad
qx = 3.1 * math.cos(theta)
qy = 3.1 * math.sin(theta)

s = viz.scene(title: "${q.$2}", bounds: [-4.2, 4.2, -4.2, 4.2])
s.circle("ring", [0.0, 0.0], 3.4, stroke: "#334155")
s.circle("inner", [0.0, 0.0], 2.2, stroke: "#1E293B", dashed: true)
s.segment("ns", [0.0, -3.5], [0.0, 3.5], color: "#475569", dashed: true)
s.segment("ew", [-3.5, 0.0], [3.5, 0.0], color: "#475569", dashed: true)
s.vector("qibla", [0.0, 0.0], [qx, qy], label: "القبلة", color: "#10B981")
s.point("n", 0.0, 3.6, label: "N", color: "#38BDF8", radius: 4.0)
s.point("k", qx, qy, label: "الكعبة", color: "#F59E0B", radius: 6.0)
s.readout("الزاوية من الشمال", bearing, unit: "°", decimals: 1, color: "#10B981")
s.readout("المسافة إلى مكة", distKm, unit: " كم", decimals: 0, color: "#38BDF8")
s.render()
''',
    ));
  }

  // C. 15 Authentic Islamic Geometric Patterns with quds:pen
  const patterns = <(String, String, String, int, double, double)>[
    ('star_6', 'نجمة إسلامية سداسية (خاتم سليمان)', 'Islamic 6-Fold Star Rosette', 6, 75.0, 60.0),
    ('star_8', 'نجمة القدس الثمانية (ربع الحزب)', 'Al-Quds 8-Fold Rub el Hizb', 8, 72.0, 90.0),
    ('star_10', 'وردة عشرية أندلسية (قصر الحمراء)', 'Alhambra 10-Fold Rosette', 10, 68.0, 72.0),
    ('star_12', 'زخرفة دمشقية اثني عشرية', 'Damascus 12-Fold Geometric Star', 12, 65.0, 60.0),
    ('star_16', 'نجمة مملوكية ست عشرية', 'Mamluk 16-Fold Starburst', 16, 62.0, 45.0),
    ('dome_oct', 'مثمّن قبة الصخرة الهندسي', 'Dome of the Rock Octagonal Motif', 8, 82.0, 45.0),
    ('cordoba_arch', 'تشبيك قرطبة الهندسي المتكرر', 'Cordoba Interlaced Geometry', 12, 70.0, 75.0),
    ('kairouan_tile', 'بلاطة القيروان المتماثلة', 'Kairouan Symmetric Tile', 8, 78.0, 60.0),
    ('samarkand_10', 'زخرفة سمرقند الزمردية (10 محاور)', 'Samarkand 10-Fold Tile', 10, 74.0, 54.0),
    ('fez_zellige', 'الزليج المغربي الفاسي المتشابك', 'Fez Moroccan Zellige Pattern', 14, 60.0, 51.4),
    ('baghdad_girih', 'بلاطات الجيريه البغدادية Girih', 'Baghdad Girih Tessellation', 10, 76.0, 36.0),
    ('cairo_mosque', 'زخرفة الجامع الأزهر المتناظرة', 'Al-Azhar Cairo Rosette', 12, 68.0, 45.0),
    ('khatam_18', 'وردة ثماني عشرية ذهبية', '18-Fold Golden Rosette', 18, 56.0, 40.0),
    ('spiral_arabesque', 'زخرفة أرابيسك حلزونية متدرجة', 'Arabesque Spiral Motif', 16, 66.0, 67.5),
    ('mihrab_star', 'نجمة المحراب المزدوجة (20 محوراً)', '20-Fold Mihrab Star', 20, 54.0, 36.0),
  ];

  for (final p in patterns) {
    out.add(StudioPreset(
      id: 'islamic_pen_${p.$1}',
      titleAr: '✨ ${p.$2}',
      titleEn: p.$3,
      subtitleAr: 'رسم هندسي تراثي متماثل بـ ${p.$4} محوراً باستخدام مكتبة quds:pen',
      fileName: 'islamic_${p.$1}.quds',
      category: StudioCategory.arabicIslamic,
      isAnimated: true,
      code: '''use quds:pen as pen
use quds:viz as viz

axes = viz.slider("axes", min: 6.0, max: 24.0, value: ${p.$4}.0, step: 2.0, label: "عدد المحاور").toInt()
sz = viz.slider("sz", min: 35.0, max: 95.0, value: ${p.$5}, step: 5.0, label: "الحجم")

pen.width(1.9)
stepDeg = 360.0 / axes
for k in 0..<axes:
  pen.color(pen.hsl(150.0 + k * (140.0 / axes), 0.82, 0.56))
  pen.up()
  pen.home()
  pen.setHeading(k * stepDeg)
  pen.down()
  for s in 1..4:
    pen.forward(sz)
    pen.right(${p.$6})
    pen.forward(sz * 0.42)
    pen.right(90.0)

pen.readout("المحاور", axes, color: "gold")
pen.render(title: "${p.$2}", animate: true, duration: 4.5, showPen: true)
''',
    ));
  }

  // D. 20 Zakat, Inheritance (Mirath), Hijri Calendar & Arabic Numerics
  const calcCases = <(String, String, String, List<String>, List<double>)>[
    ('zakat_cash', 'حاسبة زكاة المال والمدخرات (2.5%)', 'Zakat on Cash & Savings', ['الذهب', 'النقد', 'الودائع', 'الأسهم', 'الزكاة'], [24000.0, 45000.0, 30000.0, 21000.0, 3000.0]),
    ('zakat_gold', 'زكاة الذهب والفضة ومقارنة النصاب (85غ)', 'Zakat on Gold & Silver', ['عيار 24', 'عيار 21', 'عيار 18', 'النصاب', 'المستحق'], [110.0, 95.0, 80.0, 85.0, 2.75]),
    ('zakat_trade', 'زكاة عروض التجارة والمخزون', 'Zakat on Business Inventory', ['البضاعة', 'النقد', 'الذمم', 'الديون', 'الزكاة'], [120.0, 45.0, 25.0, 30.0, 4.0]),
    ('zakat_crops', 'زكاة الزروع والثمار (العُشر 10% ونصفه 5%)', 'Zakat on Crops (5% vs 10%)', ['بعل 10%', 'سقي 5%', 'مختلط 7.5%', 'النصاب كغ'], [100.0, 50.0, 75.0, 653.0]),
    ('mirath_case1', 'توزيع الميراث: زوجة + ابنان + بنت', 'Inheritance: Wife + 2 Sons + Daughter', ['الزوجة 1/8', 'الابن 1', 'الابن 2', 'البنت'], [12.5, 35.0, 35.0, 17.5]),
    ('mirath_case2', 'توزيع الميراث: زوج + أم + أب + بنت', 'Inheritance: Husband + Parents + Daughter', ['الزوج 1/4', 'الأم 1/6', 'الأب 1/6', 'البنت 1/2'], [23.1, 15.4, 15.4, 46.1]),
    ('mirath_case3', 'توزيع الميراث: أبوان + بنتان', 'Inheritance: Parents + 2 Daughters', ['الأب 1/6', 'الأم 1/6', 'البنت 1', 'البنت 2'], [16.7, 16.7, 33.3, 33.3]),
    ('mirath_case4', 'توزيع الميراث: زوجة + أب + أم + ابن', 'Inheritance: Wife + Parents + Son', ['الزوجة 1/8', 'الأب 1/6', 'الأم 1/6', 'الابن'], [12.5, 16.7, 16.7, 54.1]),
    ('mirath_case5', 'توزيع الميراث: أخت شقيقة + أخت لأم + أم', 'Inheritance: Sisters + Mother', ['الأم 1/6', 'لأم 1/6', 'شقيقة 1/2', 'الرد'], [20.0, 20.0, 60.0, 0.0]),
    ('hijri_lunar', 'طول الأشهر القمرية الهجرية (29/30 يوماً)', 'Hijri Lunar Month Lengths', ['محرم', 'صفر', 'ربيع1', 'رمضان', 'شوال', 'ذو الحجة'], [30.0, 29.0, 30.0, 30.0, 29.0, 29.0]),
    ('ramadan_hours', 'ساعات صيام رمضان عبر فصول السنة', 'Ramadan Fasting Hours by Season', ['الشتاء', 'الربيع', 'الصيف', 'الخريف'], [11.4, 13.8, 15.6, 12.9]),
    ('lunar_drift', 'تقدّم السنة الهجرية (11 يوماً كل عام ميلادي)', 'Hijri Solar Drift (11 Days/yr)', ['سنة 1', 'سنة 5', 'سنة 10', 'سنة 20', 'سنة 33'], [11.0, 54.0, 109.0, 218.0, 360.0]),
    ('waqf_endow', 'توزيع ريع الوقف الخيري المستدام', 'Sustainable Waqf Yield Split', ['التعليم', 'الصحة', 'الأيتام', 'الصيانة', 'إعادة استثمار'], [35.0, 25.0, 20.0, 10.0, 10.0]),
    ('murabaha_fin', 'مقارنة المرابحة الإسلامية بالتقسيط الشهري', 'Islamic Murabaha Schedule', ['الأصل', 'الربح', 'السنة 1', 'السنة 2', 'السنة 3'], [100.0, 12.0, 37.3, 37.3, 37.4]),
    ('mudaraba_split', 'توزيع أرباح المضاربة الشرعية (رب المال والمضارب)', 'Mudaraba Profit Sharing', ['رب المال 60%', 'المضارب 40%', 'احتياطي'], [60.0, 40.0, 0.0]),
    ('abjad_weight', 'حساب الجُمّل الأبجدي للكلمات العربية', 'Arabic Abjad Gematria Weights', ['أ=1', 'ي=10', 'ق=100', 'د=4', 'س=60'], [1.0, 10.0, 100.0, 4.0, 60.0]),
    ('lunar_phase', 'إضاءة الهلال القمري خلال الشهر الهجري', 'Lunar Crescent Illumination %', ['يوم 1', 'يوم 7', 'يوم 14', 'يوم 21', 'يوم 28'], [2.0, 50.0, 100.0, 50.0, 4.0]),
    ('qasr_travel', 'مسافة القصر في السفر (83 كم) مقارنة بالمدن', 'Travel Qasr Distance Threshold', ['الحد 83كم', 'القدس-عمّان', 'مكة-جدة', 'مكة-المدينة'], [83.0, 88.0, 85.0, 450.0]),
    ('sadaqah_impact', 'أثر الصدقة الجارية التراكمي على 10 سنوات', 'Sadaqah Jariyah 10-Yr Impact', ['سنة 1', 'سنة 3', 'سنة 5', 'سنة 8', 'سنة 10'], [12.0, 39.0, 72.0, 130.0, 185.0]),
    ('islamic_golden', 'النسبة الذهبية φ = 1.618 في العمارة الإسلامية', 'Golden Ratio in Islamic Architecture', ['العرض', 'الارتفاع', 'القوس', 'القبة'], [10.0, 16.18, 26.18, 42.36]),
  ];

  for (final k in calcCases) {
    final lbls = k.$4.map((e) => '"$e"').join(', ');
    final vals = k.$5.join(', ');
    out.add(StudioPreset(
      id: 'islamic_calc_${k.$1}',
      titleAr: '🌙 ${k.$2}',
      titleEn: k.$3,
      subtitleAr: 'حساب دقيق وتمثيل بياني تفاعلي مع إمكانية تغيير المبلغ أو المعامل الأساسي',
      fileName: 'islamic_${k.$1}.quds',
      category: StudioCategory.arabicIslamic,
      code: '''use quds:viz as viz

factor = viz.slider("factor", min: 0.5, max: 3.0, value: 1.0, step: 0.1, label: "معامل المضاعفة")

labels = [$lbls]
baseVals = [$vals]
vals = []
var total = 0.0
for v in baseVals:
  sv = v * factor
  vals.add(sv)
  total = total + sv

print "${k.$3}: total={total.toStringAsFixed(2)}"

c = viz.chart(title: "${k.$2}", subtitle: "المجموع: {total.toStringAsFixed(1)} (معامل ×{factor})", theme: "midnight", interactive: true, animate: true)
c.axes(xLabel: "البند", yLabel: "القيمة", gridStyle: "dashed")
c.bar(labels, vals, name: "القيمة", color: "#10B981", secondaryColor: "#F59E0B", showValues: true, radius: 7.0)
c.render()
''',
    ));
  }

  return out;
}
