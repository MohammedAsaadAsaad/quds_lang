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
    titleEn: 'Value Class, @Json & with (-80% vs Dart)',
    titleAr: 'فئة القيم و @Json والنسخ (أقصر 80%)',
    subtitleEn: 'Auto copyWith, ==, hashCode, toString, toJson & match',
    subtitleAr: 'توليد تلقائي لـ copyWith و == و toJson مع match',
    category: 'Quds vs Dart',
    source: '''# Open "Generated Dart" tab to compare Quds vs Dart!
@Json
value class Invoice:
  id: String
  customer: String
  amount: double
  paid: bool = false

statusLabel(inv: Invoice) -> String:
  return match inv.amount:
    >= 500.0: "Enterprise"
    >= 100.0: "Standard"
    _: "Starter"

main() -> void:
  inv1 = Invoice(id: "INV-101", customer: "Ahmed", amount: 250.0)
  inv2 = with inv1:
    paid: true
    amount: 540.0

  print("Original: {inv1.customer} -> \${inv1.amount} ({statusLabel(inv1)})")
  print("Updated : {inv2.customer} -> \${inv2.amount} ({statusLabel(inv2)})")
  print("Same?   : {inv1 == inv2}")
''',
  ),
  QudsPadExample(
    id: 'pipeline_match_map',
    titleEn: 'Pipeline |>, to? & for (k, v) (-55% vs Dart)',
    titleAr: 'الأنابيب |> والتحويل الآمن to? (أقصر 55%)',
    subtitleEn: 'Safe conversion, pipe operator, match & map destructuring',
    subtitleAr: 'تحويل آمن وتمرير بالأنابيب وتفكيك الخرائط',
    category: 'Quds vs Dart',
    source: '''# Pipeline |> + Safe Convert to? + Match + Pair Destructuring
clampScore(v: double, lo: double, hi: double) -> double = if v < lo: lo else: if v > hi: hi else: v

grade(score: double) -> String:
  return match score:
    >= 90.0: "A (Excellent)"
    >= 80.0: "B (Very Good)"
    >= 70.0: "C (Good)"
    _: "F (Retry)"

main() -> void:
  raw = map:
    "Ali": "94.5"
    "Sara": "not-a-number"
    "Omar": "112"
    "Mona": "83.0"

  for (name, text) in raw:
    parsed = text to? double
    score = (parsed ?? 0.0) |> clampScore(0.0, 100.0)
    print("{name}: {score} -> {score |> grade}")
''',
  ),
  QudsPadExample(
    id: 'optional_patch_api',
    titleEn: 'Optional<T> PATCH API (-68% vs Dart)',
    titleAr: 'تحديثات PATCH بـ Optional<T> (أقصر 68%)',
    subtitleEn: 'Distinguish omitted fields from explicit null safely',
    subtitleAr: 'التمييز الآمن بين حقل لم يُمرّر وحقل مُسح بـ null',
    category: 'Quds vs Dart',
    source:
        '''# In Dart you need an untyped Object? sentinel; Quds has Optional<T> built-in!
updateProfile(name: Optional<String> = missing, bio: Optional<String?> = missing) -> String:
  n = if name.isPresent: name.value else: "(unchanged)"
  b = if bio.isPresent: (bio.value ?? "(cleared)") else: "(unchanged)"
  return "name={n} | bio={b}"

main() -> void:
  print("1) Omitted all : {updateProfile()}")
  print("2) Clear bio   : {updateProfile(bio: present(null))}")
  print("3) Rename only : {updateProfile(name: present('Omar'))}")
  print("4) Update both : {updateProfile(name: present('Lina'), bio: present('Quds Dev'))}")
''',
  ),
  QudsPadExample(
    id: 'sealed_shapes_match',
    titleEn: 'Sealed Types & Pattern Match (-65% vs Dart)',
    titleAr: 'الأنواع المغلقة ومطابقة الأنماط (أقصر 65%)',
    subtitleEn: 'Algebraic data types in 4 lines vs 40+ lines of Dart classes',
    subtitleAr: 'تعريف عائلة أنواع كاملة في 4 أسطر فقط',
    category: 'Quds vs Dart',
    source: '''# Algebraic data types (sealed type) + exhaustive match
sealed type Shape:
  Circle(radius: double)
  Rect(width: double, height: double)
  Square(side: double)

area(s: Shape) -> double:
  return match s:
    Circle(radius: r): 3.14159 * r * r
    Rect(width: w, height: h): w * h
    Square(side: a): a * a

main() -> void:
  shapes = [Circle(radius: 3.0), Rect(width: 4.0, height: 6.0), Square(side: 5.0)]
  var total = 0.0
  for s in shapes:
    a = area(s)
    total += a
    print("Area = {a.toStringAsFixed(2)}")
  print("Total area = {total.toStringAsFixed(2)}")
''',
  ),
  QudsPadExample(
    id: 'shorthand_blocks_records',
    titleEn: ':name Shorthand, Blocks & Records (-65% vs Dart)',
    titleAr: 'اختصار :name والكتل المُزاحة والسجلات (أقصر 65%)',
    subtitleEn: 'Pass local variables without repeating name: name anywhere',
    subtitleAr:
        'تمرير المتغيرات دون تكرار name: name في الدوال والكتل والسجلات',
    category: 'Quds vs Dart',
    source:
        '''# Open "Generated Dart" to see every :name expanded automatically!
value class User:
  id: int required
  name: String required
  role: String = "member"
  active: bool = true

formatCard(u: User, badge: (id: int, name: String)) -> String:
  return "#{badge.id} {badge.name} [{u.role}] active={u.active}"

main() -> void:
  id = 42
  name = "Layla"
  role = "architect"

  # 1) Parenthesized constructor & copyWith with :name shorthand
  u1 = User(:id, :name, :role)
  active = false
  u2 = u1.copyWith(:active)

  # 2) Indented named block with :name rows
  u3 = User:
    :id
    :name
    role: "lead"

  # 3) Named & mixed records with :name fields
  badge = (:id, :name)
  tag = (99, :name, :role)

  print(formatCard(u1, badge))
  print("Paused : {formatCard(u2, badge)}")
  print("Lead   : {formatCard(u3, badge)}")
  print("Mixed  : #{tag.\$1} -> {tag.name} ({tag.role})")
''',
  ),
  QudsPadExample(
    id: 'exact_decimal_radix',
    titleEn: 'Exact dec"..." & Base-5 5r12.34 (-70% vs Dart)',
    titleAr: 'العشري الدقيق dec والأساسات 5r12.34 (أقصر 70%)',
    subtitleEn:
        'Compile-time validated exact base-10 & base 2..36 fractional math',
    subtitleAr: 'حسابات كسرية دقيقة بالأساس 10 وأي أساس 2..36 بلا أخطاء float',
    category: 'Quds vs Dart',
    source:
        '''# No float drift (0.1 + 0.2 == 0.3) + exact base-5, base-2, base-3, base-16!
# Try changing 2r1010 to 2r1013 to see live compile-time digit validation!

main() -> void:
  # 1) Exact Base-10 Decimal literals
  total = dec"0.1" + dec"0.2"
  invoice = dec"19.99" * dec"3"
  print("Decimal 0.1 + 0.2 = {total} (exact? {total == dec'0.3'})")
  print("Invoice 3 x 19.99 = {invoice}")

  # 2) Exact Base-5 fractional literals (12.34_5 = 7.76_10)
  a = 5r12.34
  b = 5r3.21
  sum5 = a + b
  prod5 = 5r1.2 * 5r2.3
  print("Base-5 sum  : {a.toNotation()} + {b.toNotation()} = {sum5.toNotation()} (= {sum5.toDecimal(places: 2)})")
  print("Base-5 prod : 1.2_5 * 2.3_5 = {prod5.toNotation()} (= {prod5.toDecimal(places: 2)})")

  # 3) Binary with _ separators, Base-3 exact 1/3, and Hex <-> Binary
  bin = 2r1010_0101.11
  third = 3r0.1
  print("Binary 2r1010_0101.11 = {bin.toDecimal(places: 2)}")
  print("Base-3 exact 1/3 + 1/3 + 1/3 = {(third + third + third).normalized()}")
  print("Hex 16rA.8 -> Binary = {16rA.8.toBase(2, places: 1).toNotation()}")
  print("Cross-base exact sum : {5r12.34.toFraction() + 2r10.1.toFraction()}")
''',
  ),
  QudsPadExample(
    id: 'bijection_flags_unions',
    titleEn: 'Bijection, Bitflags & Literal Unions (-85% vs Dart)',
    titleAr: 'التقابل والأعلام والاتحادات الحرفية (أقصر 85%)',
    subtitleEn:
        '15 lines of Quds replace 120+ lines of Dart maps, enums & bitmasks',
    subtitleAr: '15 سطراً في قدس تختصر أكثر من 120 سطراً في دارت',
    category: 'Quds vs Dart',
    source:
        '''# Open "Generated Dart" to see how much boilerplate Quds eliminates!
bijection HttpStatus(code: int <-> label: String):
  200 <-> "OK"
  201 <-> "Created"
  404 <-> "Not Found"
  500 <-> "Server Error"

flags Access:
  read
  write
  delete
  admin = read | write | delete

type Env = "dev" | "staging" | "prod"

main() -> void:
  env: Env = "prod"
  perms = Access.read | Access.write
  print("Env    : {env} (all={Env.values})")
  print("201 -> : {HttpStatus.toLabel(201)}")
  print("404 <- : {HttpStatus.toCode('Not Found')}")
  print("Write? : {Access.write in perms} | Admin? {Access.admin in perms}")
  print("Active : {perms.names}")
''',
  ),
  QudsPadExample(
    id: 'concurrency_regex_shorthand',
    titleEn: 'Typed regex"...", await race & settled (-72% vs Dart)',
    titleAr: 'regex الموثّق والتزامن await race و settled (أقصر 72%)',
    subtitleEn:
        'Named-group typed regex records + structured concurrency blocks',
    subtitleAr: 'استخراج مجموعات regex كسجل مُنمّط + تزامن مُهيكل بلا تعقيد',
    category: 'Quds vs Dart',
    source:
        r'''# Typed regex"..." + structured concurrency (await race / await settled)
fetchFast() async -> String:
  await Future.delayed(Duration(milliseconds: 10))
  return "edge-cache-hit"

fetchSlow() async -> String:
  await Future.delayed(Duration(milliseconds: 60))
  return "origin-db"

mayFail(ok: bool) async -> String:
  if not ok:
    throw "upstream timeout"
  return "profile-loaded"

main() async -> void:
  # 1) Compile-time validated regex returning typed record fields
  orderRx = regex"^(?<prefix>[A-Z]{3})-(?<num>\d{4})$"
  parsed = orderRx.parse("QDS-2026")
  if parsed != null:
    print("Order  : prefix={parsed.prefix}, num={parsed.num}")

  # 2) First-to-finish race in 3 lines
  fastest = await race:
    fetchFast()
    fetchSlow()
  print("Winner : {fastest}")

  # 3) Collect all outcomes as a typed Record of Result<T> without aborting
  (okRes, errRes) = await settled:
    mayFail(true)
    mayFail(false)
  print("Task 1 : isOk={okRes.isOk} -> {okRes.value}")
  print("Task 2 : isOk={errRes.isOk} -> {errRes.error}")
''',
  ),
  QudsPadExample(
    id: 'variadics_overloads',
    titleEn: 'Variadics ..., Defaults & Ranges (-55% vs Dart)',
    titleAr: 'المعاملات المتغيرة ... والمدى (أقصر 55%)',
    subtitleEn: 'Typed variadics, computed defaults & concise comprehensions',
    subtitleAr: 'معاملات متغيرة النوع وقيم افتراضية محسوبة ومولدات قوائم',
    category: 'Quds vs Dart',
    source:
        '''# Variadic parameters (...extras), computed defaults & range comprehensions
sumWithBonus(base: int, bonus: int = base * 2, ...extras: int) -> int:
  var total = base + bonus
  for x in extras:
    total += x
  return total

main() -> void:
  print("Default bonus : {sumWithBonus(10)}")
  print("With extras   : {sumWithBonus(10, 5, 1, 2, 3, 4)}")

  squares = [for n in 1..8: n * n]
  evens = [for n in squares: if n % 2 == 0: n]
  print("Squares 1..8  : {squares}")
  print("Even squares  : {evens}")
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
  QudsPadExample(
    id: 'typed_regex_flags_bijection',
    titleEn: 'Typed Regex, Flags & Bijection',
    titleAr: 'التعبيرات النمطية الموثّقة والأعلام والتقابل',
    subtitleEn:
        'Compile-time regex"...", bitflags, literal unions & 1-to-1 maps',
    subtitleAr:
        'تحقق وقت الترجمة مع regex"..." وflags وbijection والاتحادات الحرفية',
    category: 'Language',
    source: r'''
# Modern Quds: Typed Regex, Flags, Literal Unions & Bijection

flags Permission:
  read
  write
  admin

type HttpMethod = "GET" | "POST" | "DELETE"

bijection StatusCode(code: int <-> label: String):
  200 <-> "OK"
  404 <-> "Not Found"
  500 <-> "Server Error"

dateRx = regex"^(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})$"
parsed = dateRx.parse("2026-12-09")
if parsed != null:
  print("Parsed date: {parsed.year}/{parsed.month}/{parsed.day}")

perms = Permission.read | Permission.write
print("Has write: {Permission.write in perms}, names: {perms.names}")

method: HttpMethod = "POST"
print("HTTP {method} -> {StatusCode.toLabel(200)} (code={StatusCode.toCode('Not Found')})")
''',
  ),
  QudsPadExample(
    id: 'quds_160_178_expressive',
    titleEn: 'Python-Style & Dart 3 Parity (QUDS-160..178)',
    titleAr: 'أناقة بايثون وتكافؤ دارت 3 (QUDS-160..178)',
    subtitleEn:
        'Format specs, **, swap, :=, multi-var for, ?[, @memoize & sync*',
    subtitleAr:
        'التنسيق {pi:.2f}، الأس **، التبديل، :=، تفكيك for، ?[ و @memoize',
    category: 'Quds vs Dart',
    source: r'''# Quds 1.4 (QUDS-160..178) — Concise, Safe & Full Dart 3 Parity
use dart:math

@memoize(maxSize: 64)
fib(n: int) -> int:
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

main() -> void:
  # 1. Format specifiers & right-associative power **
  print("pi = {pi:.4f} | 2**3**2 = {2 ** 3 ** 2}")

  # 2. Destructuring swap + chained equality
  var a = 10
  var b = 20
  (a, b) = (b, a)
  print("Swapped: a={a}, b={b}, eq={a == 20 == b + 10}")

  # 3. Multi-variable for-in destructuring (QUDS-178)
  layers = [
    ("Outer", 8, 92.0, "#8f3274"),
    ("Mid",   8, 72.0, "#c2509d"),
    ("Inner", 6, 48.0, "#f080cb"),
  ]
  for name, petals, len, col in layers:
    print("{name}: {petals} petals (L={len:.0f}, {col})")

  # 4. Null-aware indexing ?[ + lazy generator + @memoize
  maybe: List<int>? = [10, 20, 30]
  print("Safe index: {maybe?[1]} | fib(30) = {fib(30)}")
  evens = (x * x for x in 1..6 if x % 2 == 0)
  print("Lazy squares: {evens.toList()}")
''',
  ),
  QudsPadExample(
    id: 'rainbow_hex_spiral',
    titleEn: 'Rainbow Hexagonal Spiral (quds:pen)',
    titleAr: 'الحلزون السداسي الملون (quds:pen)',
    subtitleEn:
        'Neon Turtle graphics with bgColor, lime & glowing 60fps strokes',
    subtitleAr: 'رسم قلم نيون متوهّج على خلفية سوداء بسرعة 60 إطار/ثانية',
    category: 'Graphics',
    source: r'''# Rainbow Hexagonal Spiral — quds:pen
use quds:pen as pen
use quds:viz as viz

steps = viz.slider("steps", min: 60.0, max: 220.0, value: 180.0, step: 10.0, label: "Steps")
angle = viz.slider("angle", min: 55.0, max: 65.0, value: 59.0, step: 0.5, label: "Angle °")

pen.bgColor("black")
colors = ["red", "orange", "yellow", "lime", "cyan", "violet"]
pen.width(2.0)

for i in 0..<steps.toInt():
  pen.color(colors[i % 6])
  pen.forward(i * 2.0)
  pen.right(angle)

pen.render(title: "Rainbow Hexagonal Spiral", animate: true, duration: 5.0, showPen: false, glow: true, hud: false)
print("Rainbow spiral rendered: {steps.toInt()} steps at {angle} deg.")
''',
  ),
  QudsPadExample(
    id: 'lotus_bloom_art',
    titleEn: 'Lotus Bloom Animation (QUDS-178 + pen)',
    titleAr: 'تفتّح زهرة اللوتس المتحركة (QUDS-178)',
    subtitleEn: '3 petal layers via multi-var for-in + glowing golden core',
    subtitleAr: '3 طبقات بتلات بتفكيك for متعدد المتغيرات وقلب ذهبي متوهج',
    category: 'Graphics',
    source: r'''# Lotus Bloom Animation — QUDS-178 + quds:pen
use dart:math
use quds:pen as pen
use quds:viz as viz

clk = viz.animate(fps: 60, duration: 5.0, loop: true)
var t = (clk.time % 5.0) / 5.0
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
    pen.goto(r * cos(ang) - w * sin(ang), r * sin(ang) + w * cos(ang))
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
      drawPetal(2.0 * pi * i / n + startAt * 1.4, L * (p ** 0.7), W * p, col)

pen.up()
pen.goto(0.0, 0.0)
if g > 0.04:
  pen.dot(14.0 * g, "#ffd746", glow: true)

pen.render(title: "Lotus Bloom Animation", bounds: [-120.0, 120.0, -120.0, 120.0], fps: 60, showPen: false, hud: false)
print("Lotus bloom rendered (bloom {(t * 100.0).toStringAsFixed(0)}%).")
''',
  ),
  QudsPadExample(
    id: 'double_pendulum_chaos',
    titleEn: 'Double Pendulum Chaos (150 · Float64Array)',
    titleAr: 'فوضى 150 بندولاً مزدوجاً (Float64Array)',
    subtitleEn: 'NumPy-style vectorized Lagrangian physics with glowing trails',
    subtitleAr:
        'محاكاة فيزيائية متجهية بأسلوب NumPy لـ 150 بندولاً بمسارات متوهجة',
    category: 'Graphics',
    source:
        r'''# Double Pendulum Chaos (150 Pendulums) — Vectorized Float64Array
use dart:math
use quds:viz as viz

clk = viz.animate(fps: 60)
N = 150
dt = 0.008
g = 9.81

st = viz.store(
  "qudspad_double_pendulum",
  a: 2.0 + Float64Array.arange(N) * 0.001,
  b: Float64Array.full(N, 2.0),
  u: Float64Array.zeros(N),
  v: Float64Array.zeros(N),
  t: 0.0,
  trails: [for _ in 0..<N: []],
)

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

sc = viz.scene(title: "DOUBLE PENDULUM CHAOS", bg: "#000000", grid: false, axes: false, bounds: [-2.3, 2.3, -2.3, 2.3])
for i in 0..<N:
  tr = trails[i]
  tr.add([x[i], y[i]])
  if tr.length > 22:
    tr.removeAt(0)
  col = viz.hsl(92.0 + 42.0 * (i / N), 0.95, 0.56)
  if tr.length >= 2:
    sc.trail("tr_{i}", tr, color: col, strokeWidth: 1.4, glow: true)
  sc.point("tip_{i}", x[i], y[i], color: col, radius: 2.2)

sc.hud("DOUBLE PENDULUM CHAOS", x: 0.5, y: 0.05, color: "#F8FAFC", size: 15.0)
sc.hud("t = {simT.toStringAsFixed(2)} s", x: 0.12, y: 0.94, color: "#94A3B8", size: 12.0)
sc.render()
print("Double pendulum chaos: {N} pendulums at t={simT.toStringAsFixed(2)}s.")
''',
  ),
];
