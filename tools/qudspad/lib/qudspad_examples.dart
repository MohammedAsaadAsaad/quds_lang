/// Curated runnable QudsPad examples, starting with Hello World as the
/// default landing snippet.
library;

class QudsPadExample {
  const QudsPadExample({
    required this.id,
    required this.titleEn,
    required this.titleAr,
    required this.subtitleEn,
    required this.subtitleAr,
    required this.category,
    required this.source,
  });

  final String id;
  final String titleEn;
  final String titleAr;
  final String subtitleEn;
  final String subtitleAr;
  final String category;
  final String source;

  String title(bool isArabic) => isArabic ? titleAr : titleEn;
  String subtitle(bool isArabic) => isArabic ? subtitleAr : subtitleEn;
}

const List<QudsPadExample> qudsPadExamples = [
  QudsPadExample(
    id: 'hello_world',
    titleEn: 'Hello World',
    titleAr: 'مرحباً بالعالم (Hello World)',
    subtitleEn: 'Quick start: functions, interpolation & collections',
    subtitleAr: 'البداية السريعة: الدوال، التنسيق النصي والمجموعات',
    category: 'Basics',
    source: '''# Welcome to QudsPad! 👋
# Edit the code below and press Run (Ctrl+Enter)

greet(name: String) -> String = "Hello, {name}! Welcome to Quds."

main() -> void:
  print(greet("World"))
  nums = [1, 2, 3, 4, 5]
  doubled = nums.map(n -> n * 2)
  print("Numbers : {nums}")
  print("Doubled : {doubled}")
  print("Total   : {doubled.fold(0, (a, b) -> a + b)}")
''',
  ),
  QudsPadExample(
    id: 'value_class_pattern',
    titleEn: 'Value Class & Pattern Match',
    titleAr: 'فئة القيم ومطابقة الأنماط',
    subtitleEn: 'Immutable value classes, copy-with & exhaustive match',
    subtitleAr: 'value class ونسخ الحقول مع match الشاملة',
    category: 'Language',
    source: '''# Value classes + with-copy + pattern matching in Quds
value class Book:
  title: String
  pages: int
  rating: double = 4.5

describe(score: double) -> String:
  return match score:
    >= 4.8: "Masterpiece"
    >= 4.0: "Recommended"
    _: "Worth a read"

main() -> void:
  b1 = Book(title: "Quds in Action", pages: 240)
  b2 = with b1:
    pages: 310
    rating: 4.9

  print("Original: {b1.title} ({b1.pages}p) -> {describe(b1.rating)}")
  print("Updated : {b2.title} ({b2.pages}p) -> {describe(b2.rating)}")
''',
  ),
  QudsPadExample(
    id: 'quds14_lambdas_regex',
    titleEn: 'Async Lambdas & RegExp (Quds 1.4)',
    titleAr: 'دوال async و RegExp (قدس 1.4)',
    subtitleEn: 'Inline multiline lambdas, async () -> & RegExp patterns',
    subtitleAr: 'دوال متعددة الأسطر و async () -> وتمرير RegExp مباشرة',
    category: 'Language',
    source:
        '''# Quds 1.4: Inline multiline lambdas, async lambdas & Pattern/RegExp
applyTwice(value: int, fn: (int) -> int) -> int:
  return fn(fn(value))

sanitizeSlug(raw: String) -> String:
  cleaned = raw.trim().toLowerCase().replaceAll(RegExp(r"[^a-z0-9]+"), "-")
  return cleaned

main() async -> Future<void>:
  # Inline multiline lambda right inside a call
  score = applyTwice(3, (x) -> :
    step = x * 2
    return step + 1
  )
  print("Computed score: {score}")

  # Explicit async lambda
  fetchGreeting = async (who: String) -> :
    return "Ready for {who}!"
  print(await fetchGreeting("Quds 1.4"))

  # RegExp passed directly to String methods
  slug = sanitizeSlug("Quds Pad Playground 2026!")
  tokens = "alpha, beta;  gamma".split(RegExp(r"[,;\\s]+"))
  print("Slug  : {slug}")
  print("Tokens: {tokens.join(' | ')}")
''',
  ),
  QudsPadExample(
    id: 'math_lab',
    titleEn: 'Scientific Math & Stats',
    titleAr: 'الرياضيات والإحصاء (quds:math)',
    subtitleEn: 'Statistics, primes, geometry & trigonometry',
    subtitleAr: 'الإحصاء والأعداد الأولية وحساب المثلثات',
    category: 'Math',
    source: '''# Pure Quds Math & Statistics Lab
use quds:math as math

main() -> void:
  samples = [12.0, 15.5, 19.0, 21.5, 24.0, 28.0]
  avg = samples.fold(0.0, (a, b) -> a + b) / samples.length
  primes = [for n in 2..30: if math.isPrime(n): n]

  print("Samples : {samples}")
  print("Mean    : {avg.toStringAsFixed(2)}")
  print("Primes  : {primes}")
  print("GCD(84, 36) = {math.gcd(84, 36)}")
  print("sin(pi/6)   = {math.sin(math.pi / 6.0).toStringAsFixed(4)}")
''',
  ),
  QudsPadExample(
    id: 'interactive_ui',
    titleEn: 'Interactive Calculator (quds:viz)',
    titleAr: 'حاسبة تفاعلية (quds:viz)',
    subtitleEn: 'Live sliders, toggles, summary card & table in the browser',
    subtitleAr: 'عناصر تحكم تفاعلية وجدول حيّ داخل المتصفح',
    category: 'UI',
    source: '''# Interactive Quds App — drag the sliders in the Live Preview!
use quds:viz as viz

hours = viz.slider("hours", min: 5.0, max: 60.0, value: 24.0, step: 1.0, label: "Development Hours")
rate = viz.slider("rate", min: 25.0, max: 150.0, value: 65.0, step: 5.0, label: "Hourly Rate (\$)")
discount = viz.slider("discount", min: 0.0, max: 30.0, value: 10.0, step: 5.0, label: "Discount (%)")
includeTax = viz.toggle("includeTax", value: true, label: "Include 15% VAT")

subtotal = hours * rate
discAmt = subtotal * (discount / 100.0)
afterDisc = subtotal - discAmt
vat = if includeTax: afterDisc * 0.15 else: 0.0
total = afterDisc + vat

summary = map:
  "Subtotal": "\${subtotal.toStringAsFixed(2)}"
  "Discount": "-\${discAmt.toStringAsFixed(2)}"
  "VAT (15%)": "\${vat.toStringAsFixed(2)}"
  "Grand Total": "\${total.toStringAsFixed(2)}"

viz.form(summary, title: "Live Invoice Summary", summary: "Adjust sliders above to recalculate instantly")
viz.table(
  ["Item", "Qty", "Rate", "Total"],
  [
    ["Engineering", "{hours.toInt()} h", "\${rate.toStringAsFixed(0)}", "\${subtotal.toStringAsFixed(2)}"],
    ["Discount", "{discount.toInt()}%", "—", "-\${discAmt.toStringAsFixed(2)}"],
    ["VAT", if includeTax: "15%" else: "0%", "—", "\${vat.toStringAsFixed(2)}"]
  ],
  title: "Breakdown"
)
print("Total due: \${total.toStringAsFixed(2)}")
''',
  ),
  QudsPadExample(
    id: 'viz_chart',
    titleEn: '2D Wave Plot (quds:viz)',
    titleAr: 'رسم بياني ثنائي الأبعاد (quds:viz)',
    subtitleEn: 'Live damped sine & cosine scientific plot',
    subtitleAr: 'مخطط علمي حيّ لموجات الجيب وجيب التمام',
    category: 'Charts',
    source: '''# 2D Scientific Plot using quds:viz
use quds:math as math
use quds:viz as viz

damping = viz.slider("damping", min: 0.05, max: 0.50, value: 0.18, step: 0.01, label: "Damping ζ")
freq = viz.slider("freq", min: 1.0, max: 5.0, value: 2.5, step: 0.25, label: "Frequency ω")

var xs: List<double> = []
var sinY: List<double> = []
var cosY: List<double> = []

for i in 0..80:
  x = i * 0.12
  decay = math.exp(-damping * x)
  xs.add(x)
  sinY.add(decay * math.sin(x * freq))
  cosY.add(decay * math.cos(x * freq))

c = viz.chart(title: "Damped Harmonic Oscillator", subtitle: "e^(-ζt)·sin(ωt) & cos(ωt)", theme: "midnight")
c.axes(xLabel: "Time (s)", yLabel: "Amplitude", gridStyle: "dashed")
c.line(xs, sinY, name: "sin(ωt)", color: "#10B981", width: 2.6, smooth: true)
c.line(xs, cosY, name: "cos(ωt)", color: "#38BDF8", width: 2.4, smooth: true)
c.render()
print("Plotted {xs.length} samples (ζ={damping.toStringAsFixed(2)}, ω={freq.toStringAsFixed(2)})")
''',
  ),
  QudsPadExample(
    id: 'scene_3d',
    titleEn: '3D Scene (quds:engine3d)',
    titleAr: 'مشهد ثلاثي الأبعاد (quds:engine3d)',
    subtitleEn: 'Pure-Dart 3D primitives & camera rendered live in QudsPad',
    subtitleAr: 'مشهد ثلاثي الأبعاد يُرسم مباشرة في المتصفح',
    category: '3D',
    source: '''# 3D Scene rendered with quds:engine3d
use quds:math as math
use quds:viz as viz
use quds:engine3d as e3d

angle = viz.slider("angle", min: 0.0, max: 6.28, value: 0.75, step: 0.05, label: "Camera Orbit (rad)")
radius = 8.5
camX = math.cos(angle) * radius
camZ = math.sin(angle) * radius

s = e3d.scene("Quds 3D Prism Lab", preset: "night_neon")
s.camera(pos: [camX, 4.4, camZ], target: [0.0, 1.0, 0.0], fov: 55.0)
s.plane("floor", pos: [0.0, 0.0, 0.0], size: [14.0, 14.0], color: "#111827", gridColor: "#38BDF8", gridStep: 2.0, material: "metal")
s.box("prism", pos: [0.0, 1.1, 0.0], size: [1.8, 2.2, 1.8], color: "#10B981", accent: "#34D399", material: "glossy")
s.sphere("orb", pos: [2.6, 0.9, -0.7], radius: 0.9, color: "#38BDF8", material: "metal")
s.box("amber", pos: [-2.4, 0.7, 0.9], size: [1.3, 1.4, 1.3], color: "#F59E0B", material: "matte")
s.render()
print("3D scene rendered! Drag the Camera Orbit slider to rotate.")
''',
  ),
];
