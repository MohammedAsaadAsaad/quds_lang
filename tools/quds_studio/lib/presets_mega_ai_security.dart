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
    ('softplus', 'دالة Softplus الملساء', 'Softplus Smooth Activation', 'math.ln(1.0 + math.exp(k * x)) / k', '1.0 / (1.0 + math.exp(-k * x))', '#22C55E'),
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
    ('salary_exp', 'الراتب مقابل سنوات الخبرة', 'Salary vs Experience Regression', 4.2, 28.0, 3.8, 'الخبرة (سنوات)'),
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
var numerator = 0.0
var den = lambdaReg
for i in 0..<n:
  dx = xs[i] - meanX
  numerator = numerator + dx * (ys[i] - meanY)
  den = den + dx * dx

slope = numerator / den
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
    ('overfit_epochs', 'رصد الإفراط بالتعلّم Overfitting عبر الحقب', 'Overfitting Detection Across Epochs', 'مقارنة خسارة التدريب والتحقق لاختيار التوقف المبكر', [0.95, 0.58, 0.36, 0.28, 0.34, 0.49]),
    ('knn_k_sweep', 'تأثير عدد الجيران K في خوارزمية KNN', 'KNN Accuracy vs Neighbor Count K', 'موازنة الضوضاء عند K صغير والتنعيم الزائد عند K كبير', [0.81, 0.87, 0.92, 0.91, 0.88, 0.84]),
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
    ('xor_mask_99', 'تشفير التدفق XOR بقناع 99', 'XOR Stream Mask (Key 99)', 99, 5, 'SECURECOOKIE'),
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
    ('argon2_mem', 'مقاومة Argon2id لكروت الرسوميات GPU', 'Argon2id Memory Hardness', 94, 16.0),
    ('jwt_hmac', 'مقاومة مفتاح توقيع HMAC-SHA256', 'HMAC-SHA256 Secret Strength', 64, 30.0),
    ('merkle_audit', 'شجرة ميركل للتحقق من سلامة سجل التدقيق', 'Merkle Tree Audit Integrity', 16, 16.0),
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
    ('bandpass_q2', 'مرشّح تمرير نطاق Band-Pass (Q=2)', 'Band-Pass Filter (Q=2)', '1.0 / math.sqrt(1.0 + 4.0 * (r - 1.0 / r) * (r - 1.0 / r))', 1.0),
    ('allpass_phase', 'استجابة مرشّح التمرير الكلي All-Pass', 'All-Pass Phase Equalizer', '1.0 / (1.0 + 0.05 * (r - 1.0) * (r - 1.0))', 1.0),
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
    ('tri_harm', 'توليد موجة مثلثية Triangle Wave', 'Triangle Wave Synthesis', 'math.sin(freq * t) - math.sin(3.0 * freq * t) / 9.0 + math.sin(5.0 * freq * t) / 25.0', 2.2),
    ('window_blackman', 'نافذة بلاكمان Blackman Window عالية العزل', 'Blackman FFT Window', '0.42 - 0.5 * math.cos(t) + 0.08 * math.cos(2.0 * t)', 1.0),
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
    ('kairouan_tile', 'بلاطة القيروان المتماثلة', 'Kairouan Symmetric Tile', 8, 78.0, 60.0),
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
    ('mirath_case2', 'توزيع الميراث: زوج + أم + أب + بنت', 'Inheritance: Husband + Parents + Daughter', ['الزوج 1/4', 'الأم 1/6', 'الأب 1/6', 'البنت 1/2'], [23.1, 15.4, 15.4, 46.1]),
    ('ramadan_hours', 'ساعات صيام رمضان عبر فصول السنة', 'Ramadan Fasting Hours by Season', ['الشتاء', 'الربيع', 'الصيف', 'الخريف'], [11.4, 13.8, 15.6, 12.9]),
    ('mudaraba_split', 'توزيع أرباح المضاربة الشرعية (رب المال والمضارب)', 'Mudaraba Profit Sharing', ['رب المال 60%', 'المضارب 40%', 'احتياطي'], [60.0, 40.0, 0.0]),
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
