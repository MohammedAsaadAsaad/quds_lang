/// Six Complete, Mobile-Responsive, Live-Interactive Quds Web Websites
/// running natively on the user's phone via `StudioLocalWebServerController`.
///
/// Every site is a real multi-folder Quds Web application (`quds_web.yaml`,
/// `.env`, `public/css/site.css`, `app/_layout.qhtml`, `app/*.qhtml`,
/// `app/**/*.quds`, `routes.quds`, `assets/site_routes.json`, and `main.quds`)
/// with live in-memory persistence via `host:store` and instant hot-swap!
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';
import 'projects_web_sites_light.dart';

export 'projects_web_sites_light.dart';

/// Shared modern responsive Arabic RTL base CSS parameterized by accent color.
String _buildSiteCss({
  required String accent,
  required String accentSoft,
  required String bg,
  required String surface,
}) =>
    '''
:root {
  --bg: $bg;
  --surface: $surface;
  --surface2: rgba(255,255,255,0.04);
  --border: rgba(148,163,184,0.18);
  --fg: #f8fafc;
  --muted: #94a3b8;
  --accent: $accent;
  --accent-soft: $accentSoft;
  --ok: #10b981;
  --warn: #f59e0b;
  --err: #f43f5e;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  font-family: system-ui, -apple-system, "Segoe UI", Tahoma, sans-serif;
  background: var(--bg);
  color: var(--fg);
  line-height: 1.6;
  padding-bottom: 74px;
}
a { color: var(--accent); text-decoration: none; }
.topbar {
  position: sticky; top: 0; z-index: 20;
  background: rgba(7,11,20,0.88);
  backdrop-filter: blur(12px);
  border-bottom: 1px solid var(--border);
  padding: 12px 18px;
  display: flex; align-items: center; justify-content: space-between; gap: 12px;
}
.brand {
  display: flex; align-items: center; gap: 9px;
  font-weight: 800; font-size: 16px; color: var(--fg);
}
.brand-dot {
  width: 11px; height: 11px; border-radius: 99px;
  background: var(--accent);
  box-shadow: 0 0 12px var(--accent);
}
.nav { display: flex; gap: 8px; flex-wrap: wrap; }
.nav a {
  padding: 6px 12px; border-radius: 10px;
  color: var(--muted); font-size: 13.5px; font-weight: 600;
}
.nav a:hover, .nav a.active {
  background: var(--accent-soft); color: var(--accent);
}
.wrap { max-width: 1020px; margin: 0 auto; padding: 20px 16px; }
.hero {
  background: linear-gradient(135deg, var(--surface), rgba(15,23,42,0.92));
  border: 1px solid var(--border);
  border-radius: 18px;
  padding: 22px;
  margin-bottom: 18px;
}
.hero h1 { margin: 0 0 6px; font-size: 24px; }
.hero p { margin: 0; color: var(--muted); font-size: 14px; }
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(250px, 1fr));
  gap: 14px;
}
.grid-3 {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(270px, 1fr));
  gap: 14px;
}
.card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 16px;
  padding: 16px;
}
.card h3 { margin: 0 0 6px; font-size: 16px; }
.muted { color: var(--muted); font-size: 13px; }
.pill {
  display: inline-block; padding: 3px 10px; border-radius: 99px;
  font-size: 11.5px; font-weight: 700;
  background: var(--accent-soft); color: var(--accent);
}
.pill-ok { background: rgba(16,185,129,0.16); color: #34d399; }
.pill-warn { background: rgba(245,158,11,0.16); color: #fbbf24; }
.pill-err { background: rgba(244,63,94,0.16); color: #fb7185; }
.btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 6px;
  background: var(--accent); color: #04130d;
  border: none; border-radius: 11px;
  padding: 9px 15px; font-weight: 700; font-size: 13.5px;
  cursor: pointer;
}
.btn-ghost {
  background: var(--surface2); color: var(--fg);
  border: 1px solid var(--border);
}
.btn-danger { background: rgba(244,63,94,0.18); color: #fb7185; border: 1px solid rgba(244,63,94,0.35); }
.btn-sm { padding: 6px 10px; font-size: 12px; border-radius: 9px; }
.field {
  width: 100%; padding: 10px 12px; margin-bottom: 10px;
  background: rgba(2,6,23,0.65); color: var(--fg);
  border: 1px solid var(--border); border-radius: 10px;
  font-size: 14px; font-family: inherit;
}
.row { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; }
.between { display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; }
.kpi-bar {
  display: grid; grid-template-columns: repeat(auto-fit, minmax(140px, 1fr));
  gap: 10px; margin-bottom: 16px;
}
.kpi {
  background: var(--surface); border: 1px solid var(--border);
  border-radius: 14px; padding: 12px 14px;
}
.kpi .v { font-size: 22px; font-weight: 800; color: var(--accent); }
.kpi .l { font-size: 12px; color: var(--muted); }
.flash {
  background: rgba(16,185,129,0.15); color: #6ee7b7;
  border: 1px solid rgba(16,185,129,0.4);
  border-radius: 12px; padding: 10px 14px; margin-bottom: 14px;
  font-weight: 600; font-size: 13.5px;
}
table { width: 100%; border-collapse: collapse; }
th, td { padding: 10px; border-bottom: 1px solid var(--border); text-align: right; font-size: 13.5px; }
th { color: var(--muted); font-weight: 700; }
.price { font-size: 19px; font-weight: 800; color: var(--accent); }
.mono { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; direction: ltr; unicode-bidi: embed; }
footer {
  margin-top: 28px; padding-top: 14px;
  border-top: 1px solid var(--border);
  text-align: center; color: var(--muted); font-size: 12px;
}
''';

String _buildStudioSiteEntryQuds(String title) => '''
use quds:assets as assets
use quds:viz as viz

cfg = assets.readJson("assets/site_routes.json")
routes = cfg["routes"]

print("🌐 " + cfg["title"])
print("⚙️ المحرك: Quds Web Local Mobile Server")
var rows = []
for r in routes:
    print("  • [" + r["method"] + "] " + r["path"] + " — " + r["desc"])
    rows.add([r["method"], r["path"], r["desc"]])

viz.table(
    ["Method", "المسار Route", "الوظيفة"],
    rows,
    title: "$title — خريطة المسارات الحية"
)
''';

// ============================================================================
// 1. Quds E-Commerce Storefront (Catalog + Product Detail + Live Cart + API)
// ============================================================================

QudsWorkspace buildQudsEcommerceWebProject() => QudsWorkspace(
      name: 'quds_web_ecommerce',
      packageName: 'quds_web_ecommerce',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_ecommerce
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=متجر قُدس الإلكتروني
QUDS_CACHE_VERSION=v1
QUDS_GZIP=true
''',
        'assets/site_routes.json': '''{
  "title": "متجر قُدس الإلكتروني — Quds E-Commerce",
  "routes": [
    {"method": "GET", "path": "/", "label": "المتجر /", "desc": "كتالوج المنتجات والبحث والفئات"},
    {"method": "GET", "path": "/cart", "label": "السلة /cart", "desc": "سلة المشتريات وإتمام الطلب"},
    {"method": "GET", "path": "/orders", "label": "الطلبات", "desc": "سجل الطلبات المؤكدة"},
    {"method": "GET", "path": "/api/products", "label": "API المنتجات", "desc": "واجهة REST JSON للمنتجات"},
    {"method": "GET", "path": "/api/cart", "label": "API السلة", "desc": "حالة السلة والمجموع JSON"},
    {"method": "POST", "path": "/cart/add", "label": "إضافة للسلة", "desc": "إضافة منتج للسلة الحية"},
    {"method": "POST", "path": "/checkout", "label": "تأكيد الطلب", "desc": "إنشاء فاتورة وإفراغ السلة"}
  ]
}
''',
        'public/css/site.css': _buildSiteCss(
          accent: '#10b981',
          accentSoft: 'rgba(16,185,129,0.16)',
          bg: '#070c16',
          surface: '#0f172a',
        ),
        'lib/store_seed.quds': '''use host:store as db

ensureProducts() -> List:
    item0 = map:
        "id": 1
        "name": "سماعة قُدس اللاسلكية Pro"
        "cat": "إلكترونيات"
        "price": 129
        "stock": 14
        "emoji": "🎧"
        "desc": "عزل ضوضاء نشط وبطارية 40 ساعة وصوت استوديو نقي."
    item1 = map:
        "id": 2
        "name": "لوحة مفاتيح ميكانيكية عربية"
        "cat": "إلكترونيات"
        "price": 89
        "stock": 9
        "emoji": "⌨️"
        "desc": "مفاتيح لمسية هادئة وإضاءة خلفية وتصميم مريح للمبرمجين."
    item2 = map:
        "id": 3
        "name": "زيت زيتون فلسطيني بكر (2 لتر)"
        "cat": "تراثيات"
        "price": 38
        "stock": 25
        "emoji": "🫒"
        "desc": "معصور على البارد من بساتين الجبل بدرجة حموضة ممتازة."
    item3 = map:
        "id": 4
        "name": "ساعة ذكية رياضية GPS"
        "cat": "إلكترونيات"
        "price": 159
        "stock": 7
        "emoji": "⌚"
        "desc": "قياس نبض القلب والأكسجين ومقاومة ماء 50 متر."
    item4 = map:
        "id": 5
        "name": "قهوة عربية محمّصة بالهيل"
        "cat": "تراثيات"
        "price": 16
        "stock": 40
        "emoji": "☕"
        "desc": "خلطة عربية فاخرة محمصة يومياً بعبوة محكمة الإغلاق."
    item5 = map:
        "id": 6
        "name": "حقيبة لابتوب ضد الماء"
        "cat": "إكسسوارات"
        "price": 49
        "stock": 18
        "emoji": "🎒"
        "desc": "حماية مبطنة للأجهزة حتى 16 بوصة مع منفذ شحن USB."
    return db.colSeed("shop_products", [item0, item1, item2, item3, item4, item5])''',
        'app/_layout.qhtml': '''---
use host:store as db
appName = req.env("APP_NAME", "متجر قُدس الإلكتروني")
cartItems = db.colList("shop_cart")
cartCount = cartItems.length
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/site.css') }}"/>
</head>
<body>
  <header class="topbar">
    <a class="brand" href="/"><span class="brand-dot"></span><span>🛍️ {{ appName }}</span></a>
    <nav class="nav">
      <a href="/">المنتجات</a>
      <a href="/cart">🛒 السلة ({{ cartCount }})</a>
      <a href="/orders">📦 الطلبات</a>
      <a href="/api/products">JSON API</a>
    </nav>
  </header>
  <main class="wrap">
    {% if flashMsg != "" %}
      <div class="flash">{{ flashMsg }}</div>
    {% endif %}
    {% slot %}
    <footer>متجر قُدس الإلكتروني · يعمل محلياً عبر Quds Web على جوالك</footer>
  </main>
</body>
</html>
''',
        'app/index.qhtml': '''---
use lib.store_seed as seed
products = seed.ensureProducts()
q = (req.query("q", "")).trim().toLowerCase()
cat = (req.query("cat", "")).trim()
var filtered = []
for p in products:
    var ok = true
    if cat != "" and p["cat"] != cat:
        ok = false
    if q != "" and not p["name"].toLowerCase().contains(q):
        ok = false
    if ok:
        filtered.add(p)
---
<section class="hero">
  <h1>🛍️ تسوّق أذكى مع متجر قُدس</h1>
  <p>متجر إلكتروني متكامل يعمل بالكامل بـ Quds Web مع سلة حية وتأكيد طلبات فوري على جهازك.</p>
  <form method="GET" action="/" class="row" style="margin-top:14px">
    <input class="field" style="flex:1;margin:0" name="q" value="{{ req.query('q', '') }}" placeholder="ابحث عن منتج..."/>
    <select class="field" style="width:150px;margin:0" name="cat">
      <option value="">كل الفئات</option>
      <option value="إلكترونيات">إلكترونيات</option>
      <option value="تراثيات">تراثيات</option>
      <option value="إكسسوارات">إكسسوارات</option>
    </select>
    <button class="btn" type="submit">🔍 بحث</button>
  </form>
</section>

<div class="grid">
  {% for p in filtered %}
    <article class="card">
      <div class="between">
        <span style="font-size:30px">{{ p["emoji"] }}</span>
        <span class="pill">{{ p["cat"] }}</span>
      </div>
      <h3 style="margin-top:10px">{{ p["name"] }}</h3>
      <p class="muted">{{ p["desc"] }}</p>
      <div class="between" style="margin-top:12px">
        <span class="price">\${{ p["price"] }}</span>
        <div class="row">
          <a class="btn btn-ghost btn-sm" href="/product/{{ p['id'] }}">التفاصيل</a>
          <form method="POST" action="/cart/add" style="margin:0">
            <input type="hidden" name="productId" value="{{ p['id'] }}"/>
            <button class="btn btn-sm" type="submit">+ للسلة</button>
          </form>
        </div>
      </div>
    </article>
  {% endfor %}
</div>
''',
        'app/product/[id].qhtml': '''---
use lib.store_seed as seed
use host:store as db
seed.ensureProducts()
prod = db.colFind("shop_products", req.param("id"))
---
{% if prod == null %}
  <div class="card"><h3>المنتج غير موجود</h3><a class="btn" href="/">العودة للمتجر</a></div>
{% else %}
  <div class="card">
    <div class="between">
      <span style="font-size:48px">{{ prod["emoji"] }}</span>
      <span class="pill">{{ prod["cat"] }}</span>
    </div>
    <h1 style="margin:10px 0 6px">{{ prod["name"] }}</h1>
    <p class="muted">{{ prod["desc"] }}</p>
    <div class="between" style="margin-top:18px">
      <div>
        <div class="price">\${{ prod["price"] }}</div>
        <div class="muted">المتوفر بالمخزون: {{ prod["stock"] }} قطعة</div>
      </div>
      <form method="POST" action="/cart/add" class="row">
        <input type="hidden" name="productId" value="{{ prod['id'] }}"/>
        <button class="btn" type="submit">🛒 أضف إلى السلة</button>
        <a class="btn btn-ghost" href="/">رجوع</a>
      </form>
    </div>
  </div>
{% endif %}
''',
        'app/cart.qhtml': '''---
use host:store as db
items = db.colList("shop_cart")
var total = 0
for it in items:
    total = total + it["price"]
---
<section class="hero between">
  <div>
    <h1>🛒 سلة المشتريات</h1>
    <p>عدد العناصر: {{ items.length }} · الإجمالي: \${{ total }}</p>
  </div>
  {% if items.length > 0 %}
    <form method="POST" action="/cart/clear" style="margin:0">
      <button class="btn btn-danger btn-sm" type="submit">إفراغ السلة</button>
    </form>
  {% endif %}
</section>

{% if items.length == 0 %}
  <div class="card">
    <p class="muted">سلتك فارغة حالياً — تصفّح المنتجات وأضف ما يعجبك.</p>
    <a class="btn" href="/">تصفح المتجر</a>
  </div>
{% else %}
  <div class="card" style="margin-bottom:16px">
    <table>
      <thead><tr><th>المنتج</th><th>السعر</th></tr></thead>
      <tbody>
        {% for it in items %}
          <tr><td>{{ it["emoji"] }} {{ it["name"] }}</td><td class="price">\${{ it["price"] }}</td></tr>
        {% endfor %}
      </tbody>
    </table>
  </div>
  <div class="card">
    <h3>إتمام الطلب</h3>
    <form method="POST" action="/checkout">
      <input class="field" name="customer" required placeholder="اسم العميل الكامل"/>
      <input class="field" name="city" required placeholder="المدينة والعنوان"/>
      <button class="btn" type="submit">✅ تأكيد الطلب (\${{ total }})</button>
    </form>
  </div>
{% endif %}
''',
        'app/orders.qhtml': '''---
use host:store as db
orders = db.colList("shop_orders")
---
<section class="hero">
  <h1>📦 سجل الطلبات المؤكدة</h1>
  <p>إجمالي الطلبات المسجلة: {{ orders.length }}</p>
</section>
{% if orders.length == 0 %}
  <div class="card"><p class="muted">لا توجد طلبات مؤكدة بعد.</p><a class="btn" href="/">ابدأ التسوق</a></div>
{% else %}
  <div class="grid">
    {% for o in orders %}
      <div class="card">
        <div class="between">
          <strong>طلب #{{ o["id"] }}</strong>
          <span class="pill pill-ok">مؤكد ✓</span>
        </div>
        <p class="muted">العميل: {{ o["customer"] }} · {{ o["city"] }}</p>
        <div class="price">\${{ o["total"] }} ({{ o["count"] }} عناصر)</div>
      </div>
    {% endfor %}
  </div>
{% endif %}
''',
        'app/cart/add.quds': '''use quds:web as web
use host:store as db
use lib.store_seed as seed

onPost(req: Object, res: Object):
    seed.ensureProducts()
    pid = req.input("productId", "").toString()
    prod = db.colFind("shop_products", pid)
    if prod != null:
        rec1 = map:
            "productId": prod["id"]
            "name": prod["name"]
            "price": prod["price"]
            "emoji": prod["emoji"]
        db.colAdd("shop_cart", rec1)
        web.setFlash("notice", "تمت إضافة " + prod["name"] + " إلى السلة 🛒")
    res.redirect("/cart")''',
        'app/cart/clear.quds': '''use quds:web as web
use host:store as db

onPost(req: Object, res: Object):
    db.colClear("shop_cart")
    web.setFlash("notice", "تم إفراغ السلة بنجاح")
    res.redirect("/cart")''',
        'app/checkout.quds': '''use quds:web as web
use host:store as db

onPost(req: Object, res: Object):
    items = db.colList("shop_cart")
    var total = 0
    for it in items:
        total = total + it["price"]
    if items.length > 0:
        rec1 = map:
            "customer": req.input("customer", "عميل").toString()
            "city": req.input("city", "القدس").toString()
            "total": total
            "count": items.length
        db.colAdd("shop_orders", rec1)
        db.colClear("shop_cart")
        web.setFlash("notice", "تم تأكيد طلبك بنجاح! شكراً لتسوقك معنا 🎉")
    res.redirect("/orders")''',
        'routes.quds': '''use quds:web as web
use host:store as db
use lib.store_seed as seed

apiProducts(req: Object, res: Object):
    return map:
        "ok": true
        "products": seed.ensureProducts()

apiCart(req: Object, res: Object):
    items = db.colList("shop_cart")
    var total = 0
    for it in items:
        total = total + it["price"]
    return map:
        "ok": true
        "count": items.length
        "total": total
        "items": items

router = web.router()
router.get("/api/products", apiProducts)
router.get("/api/cart", apiCart)''',
        'main.quds': _buildStudioSiteEntryQuds('متجر قُدس الإلكتروني'),
      },
    );

// ============================================================================
// 2. Quds Live Kanban Task Board (3 Columns + Create + Move + Delete + API)
// ============================================================================

QudsWorkspace buildQudsKanbanWebProject() => QudsWorkspace(
      name: 'quds_web_kanban',
      packageName: 'quds_web_kanban',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_kanban
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=لوحة مهام كانبان قُدس
QUDS_CACHE_VERSION=v1
''',
        'assets/site_routes.json': '''{
  "title": "لوحة مهام كانبان الحية — Quds Kanban",
  "routes": [
    {"method": "GET", "path": "/", "label": "لوحة كانبان /", "desc": "عرض الأعمدة الثلاثة ونسبة الإنجاز"},
    {"method": "GET", "path": "/api/tasks", "label": "API المهام", "desc": "استرجاع كافة المهام بصيغة JSON"},
    {"method": "POST", "path": "/tasks/create", "label": "إضافة مهمة", "desc": "إنشاء مهمة جديدة وتحديد الأولوية"},
    {"method": "POST", "path": "/tasks/move", "label": "نقل مهمة", "desc": "تحديث حالة المهمة بين الأعمدة"}
  ]
}
''',
        'public/css/site.css': _buildSiteCss(
          accent: '#38bdf8',
          accentSoft: 'rgba(56,189,248,0.16)',
          bg: '#060a14',
          surface: '#0e172a',
        ),
        'lib/kanban_seed.quds': '''use host:store as db

ensureTasks() -> List:
    item0 = map:
        "id": 1
        "title": "تصميم واجهة الصفحة الرئيسية"
        "status": "done"
        "priority": "عالية"
        "owner": "أحمد"
    item1 = map:
        "id": 2
        "title": "بناء واجهة REST API للمنتجات"
        "status": "doing"
        "priority": "عالية"
        "owner": "سارة"
    item2 = map:
        "id": 3
        "title": "اختبارات الأمان وتشفير الجلسات"
        "status": "todo"
        "priority": "متوسطة"
        "owner": "عمر"
    item3 = map:
        "id": 4
        "title": "إعداد النسخ الاحتياطي التلقائي"
        "status": "todo"
        "priority": "منخفضة"
        "owner": "ليلى"
    return db.colSeed("kanban_tasks", [item0, item1, item2, item3])''',
        'app/_layout.qhtml': '''---
appName = req.env("APP_NAME", "لوحة مهام كانبان")
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/site.css') }}"/>
</head>
<body>
  <header class="topbar">
    <a class="brand" href="/"><span class="brand-dot"></span><span>📋 {{ appName }}</span></a>
    <nav class="nav">
      <a class="active" href="/">اللوحة</a>
      <a href="/api/tasks">JSON API</a>
    </nav>
  </header>
  <main class="wrap">
    {% if flashMsg != "" %}<div class="flash">{{ flashMsg }}</div>{% endif %}
    {% slot %}
    <footer>لوحة كانبان الحية · Quds Web Local Server</footer>
  </main>
</body>
</html>
''',
        'app/index.qhtml': '''---
use lib.kanban_seed as seed
tasks = seed.ensureTasks()
var todoList = []
var doingList = []
var doneList = []
for t in tasks:
    if t["status"] == "todo":
        todoList.add(t)
    else if t["status"] == "doing":
        doingList.add(t)
    else:
        doneList.add(t)
pct = if tasks.length == 0: 0 else: ((doneList.length * 100) / tasks.length).round()
---
<section class="hero">
  <h1>📋 إدارة مهام الفريق — كانبان حي</h1>
  <p>أضف مهامك وانقلها بين «قيد الانتظار» و«قيد التنفيذ» و«مكتمل» لحظياً.</p>
  <form method="POST" action="/tasks/create" class="row" style="margin-top:14px">
    <input class="field" style="flex:2;margin:0" name="title" required placeholder="عنوان المهمة الجديدة..."/>
    <input class="field" style="flex:1;margin:0" name="owner" placeholder="المسؤول (مثلاً: محمد)"/>
    <select class="field" style="width:120px;margin:0" name="priority">
      <option value="عالية">عالية</option>
      <option value="متوسطة" selected>متوسطة</option>
      <option value="منخفضة">منخفضة</option>
    </select>
    <button class="btn" type="submit">+ إضافة</button>
  </form>
</section>

<div class="kpi-bar">
  <div class="kpi"><div class="v">{{ tasks.length }}</div><div class="l">إجمالي المهام</div></div>
  <div class="kpi"><div class="v">{{ todoList.length }}</div><div class="l">قيد الانتظار</div></div>
  <div class="kpi"><div class="v">{{ doingList.length }}</div><div class="l">قيد التنفيذ</div></div>
  <div class="kpi"><div class="v">{{ pct }}%</div><div class="l">نسبة الإنجاز</div></div>
</div>

<div class="grid-3">
  <div class="card">
    <h3>📌 قيد الانتظار ({{ todoList.length }})</h3>
    {% for item in todoList %}
      <div class="card" style="margin-top:10px;background:rgba(255,255,255,0.03)">
        <div class="between"><strong>{{ item["title"] }}</strong><span class="pill pill-warn">{{ item["priority"] }}</span></div>
        <div class="muted" style="margin:6px 0">👤 {{ item["owner"] }}</div>
        <div class="row">
          <form method="POST" action="/tasks/move" style="margin:0">
            <input type="hidden" name="id" value="{{ item['id'] }}"/><input type="hidden" name="status" value="doing"/>
            <button class="btn btn-sm" type="submit">ابدأ ▶</button>
          </form>
          <form method="POST" action="/tasks/delete" style="margin:0">
            <input type="hidden" name="id" value="{{ item['id'] }}"/>
            <button class="btn btn-danger btn-sm" type="submit">حذف</button>
          </form>
        </div>
      </div>
    {% endfor %}
  </div>

  <div class="card">
    <h3>⚡ قيد التنفيذ ({{ doingList.length }})</h3>
    {% for item in doingList %}
      <div class="card" style="margin-top:10px;background:rgba(56,189,248,0.06)">
        <div class="between"><strong>{{ item["title"] }}</strong><span class="pill">{{ item["priority"] }}</span></div>
        <div class="muted" style="margin:6px 0">👤 {{ item["owner"] }}</div>
        <div class="row">
          <form method="POST" action="/tasks/move" style="margin:0">
            <input type="hidden" name="id" value="{{ item['id'] }}"/><input type="hidden" name="status" value="done"/>
            <button class="btn btn-sm" type="submit">إكمال ✓</button>
          </form>
          <form method="POST" action="/tasks/move" style="margin:0">
            <input type="hidden" name="id" value="{{ item['id'] }}"/><input type="hidden" name="status" value="todo"/>
            <button class="btn btn-ghost btn-sm" type="submit">إرجاع</button>
          </form>
        </div>
      </div>
    {% endfor %}
  </div>

  <div class="card">
    <h3>✅ مكتمل ({{ doneList.length }})</h3>
    {% for item in doneList %}
      <div class="card" style="margin-top:10px;background:rgba(16,185,129,0.07)">
        <div class="between"><strong>{{ item["title"] }}</strong><span class="pill pill-ok">تم</span></div>
        <div class="muted" style="margin:6px 0">👤 {{ item["owner"] }}</div>
        <form method="POST" action="/tasks/delete" style="margin:0">
          <input type="hidden" name="id" value="{{ item['id'] }}"/>
          <button class="btn btn-danger btn-sm" type="submit">أرشفة</button>
        </form>
      </div>
    {% endfor %}
  </div>
</div>
''',
        'app/tasks/create.quds': '''use quds:web as web
use host:store as db
use lib.kanban_seed as seed

onPost(req: Object, res: Object):
    seed.ensureTasks()
    title = req.input("title", "").toString().trim()
    if title != "":
        rec1 = map:
            "title": title
            "owner": req.input("owner", "فريق قُدس").toString()
            "priority": req.input("priority", "متوسطة").toString()
            "status": "todo"
        db.colAdd("kanban_tasks", rec1)
        web.setFlash("notice", "تمت إضافة المهمة: " + title)
    res.redirect("/")''',
        'app/tasks/move.quds': '''use host:store as db

onPost(req: Object, res: Object):
    id = req.input("id", "").toString()
    st = req.input("status", "todo").toString()
    rec1 = map:
        "status": st
    db.colUpdate("kanban_tasks", id, rec1)
    res.redirect("/")''',
        'app/tasks/delete.quds': '''use quds:web as web
use host:store as db

onPost(req: Object, res: Object):
    db.colDelete("kanban_tasks", req.input("id", "").toString())
    web.setFlash("notice", "تم حذف المهمة")
    res.redirect("/")''',
        'routes.quds': '''use quds:web as web
use lib.kanban_seed as seed

apiTasks(req: Object, res: Object):
    return map:
        "ok": true
        "tasks": seed.ensureTasks()

router = web.router()
router.get("/api/tasks", apiTasks)''',
        'main.quds': _buildStudioSiteEntryQuds('لوحة مهام كانبان الحية'),
      },
    );

// ============================================================================
// 3. Quds Developer Blog & CMS (Feed + Dynamic [slug] + Publish + Comments)
// ============================================================================

QudsWorkspace buildQudsBlogWebProject() => QudsWorkspace(
      name: 'quds_web_blog',
      packageName: 'quds_web_blog',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_blog
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=مدونة قُدس التقنية
QUDS_CACHE_VERSION=v1
''',
        'assets/site_routes.json': '''{
  "title": "مدونة قُدس التقنية — Quds CMS Blog",
  "routes": [
    {"method": "GET", "path": "/", "label": "المقالات /", "desc": "آخر المقالات التقنية مع البحث"},
    {"method": "GET", "path": "/write", "label": "اكتب مقالاً", "desc": "محرر نشر مقال جديد فورياً"},
    {"method": "GET", "path": "/post/quds-web-intro", "label": "مقال نموذجي", "desc": "صفحة مقال ديناميكية + تعليقات"},
    {"method": "GET", "path": "/api/posts", "label": "API المقالات", "desc": "قائمة المقالات JSON"}
  ]
}
''',
        'public/css/site.css': _buildSiteCss(
          accent: '#a78bfa',
          accentSoft: 'rgba(167,139,250,0.16)',
          bg: '#090814',
          surface: '#141229',
        ),
        'lib/blog_seed.quds': '''use host:store as db

ensurePosts() -> List:
    item0 = map:
        "id": 1
        "slug": "quds-web-intro"
        "title": "كيف تبني موقعاً كاملاً بلغة قُدس بدون تعقيد؟"
        "author": "م. طارق"
        "tag": "Quds Web"
        "summary": "جولة عملية في التوجيه بالملفات وقوالب QHTML والتحديث الفوري على الخادم."
        "body": "يوفّر محرك Quds Web تجربة تطوير فائقة السرعة: ضع صفحاتك في مجلد app/ بامتداد .qhtml وواجهاتك البرمجية في routes.quds، وسيعمل موقعك فوراً مع ضغط Gzip وETag وحماية ضد الضغط الزائد."
    item1 = map:
        "id": 2
        "slug": "register-vm-speed"
        "title": "سر سرعة الآلة الافتراضية Register VM في قُدس"
        "author": "د. هدى"
        "tag": "الأداء VM"
        "summary": "كيف تحوّل لغة قُدس الكود إلى Bytecode سريع يعمل حتى على الهواتف بـ 60 إطار/ثانية."
        "body": "بدلاً من تفسير شجرة AST في كل دورة حلقة، يقوم مترجم Bytecode بتحويل العمليات الحسابية والحلقات إلى تعليمات سجلّات مضغوطة تحقّق تسريعاً كبيراً مع استهلاك ذاكرة منخفض."
    item2 = map:
        "id": 3
        "slug": "zero-trust-panel"
        "title": "حماية السيرفرات بتوقيع Ed25519 بدون كلمات مرور"
        "author": "م. كريم"
        "tag": "الأمن السيبراني"
        "summary": "لماذا يُعدّ الربط عبر QR ومفاتيح Ed25519 أكثر أماناً من لوحات الإدارة التقليدية."
        "body": "كل طلب يرسله Quds Control يُوقَّع رقمياً مع طابع زمني وNonce لمنع إعادة الإرسال، مع عزل تام لمجلدات المشاريع وحماية لملفات الأسرار."
    return db.colSeed("blog_posts", [item0, item1, item2])''',
        'app/_layout.qhtml': '''---
appName = req.env("APP_NAME", "مدونة قُدس التقنية")
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/site.css') }}"/>
</head>
<body>
  <header class="topbar">
    <a class="brand" href="/"><span class="brand-dot"></span><span>✍️ {{ appName }}</span></a>
    <nav class="nav">
      <a href="/">المقالات</a>
      <a href="/write">+ اكتب مقالاً</a>
      <a href="/api/posts">JSON</a>
    </nav>
  </header>
  <main class="wrap">
    {% if flashMsg != "" %}<div class="flash">{{ flashMsg }}</div>{% endif %}
    {% slot %}
    <footer>مدونة قُدس التقنية · نظام نشر CMS حي عبر Quds Web</footer>
  </main>
</body>
</html>
''',
        'app/index.qhtml': '''---
use lib.blog_seed as seed
posts = seed.ensurePosts()
q = (req.query("q", "")).trim().toLowerCase()
var items = []
for p in posts:
    if q == "" or p["title"].toLowerCase().contains(q) or p["tag"].toLowerCase().contains(q):
        items.add(p)
---
<section class="hero">
  <h1>✍️ مدونة قُدس الهندسية</h1>
  <p>منصة نشر مقالات برمجية مع مسارات ديناميكية وتعليقات ونشر فوري من المتصفح.</p>
  <form method="GET" action="/" class="row" style="margin-top:12px">
    <input class="field" style="flex:1;margin:0" name="q" value="{{ req.query('q', '') }}" placeholder="ابحث في المقالات..."/>
    <button class="btn" type="submit">بحث</button>
    <a class="btn btn-ghost" href="/write">✍️ مقال جديد</a>
  </form>
</section>
<div class="grid">
  {% for p in items %}
    <article class="card">
      <span class="pill">{{ p["tag"] }}</span>
      <h3 style="margin-top:10px">{{ p["title"] }}</h3>
      <p class="muted">{{ p["summary"] }}</p>
      <div class="between" style="margin-top:12px">
        <span class="muted">بقلم: {{ p["author"] }}</span>
        <a class="btn btn-sm" href="/post/{{ p['slug'] }}">اقرأ المقال ←</a>
      </div>
    </article>
  {% endfor %}
</div>
''',
        'app/write.qhtml': '''<section class="hero">
  <h1>✍️ نشر مقال تقني جديد</h1>
  <p>سيظهر مقالك فوراً في الصفحة الرئيسية مع رابط ديناميكي خاص به.</p>
</section>
<div class="card">
  <form method="POST" action="/post/create">
    <input class="field" name="title" required placeholder="عنوان المقال"/>
    <div class="row">
      <input class="field" style="flex:1" name="author" placeholder="اسم الكاتب"/>
      <input class="field" style="flex:1" name="tag" placeholder="التصنيف (مثلاً: برمجة)"/>
    </div>
    <input class="field" name="summary" placeholder="ملخص قصير للمقال"/>
    <textarea class="field" name="body" rows="6" required placeholder="نص المقال الكامل..."></textarea>
    <button class="btn" type="submit">🚀 نشر المقال الآن</button>
  </form>
</div>
''',
        'app/post/[slug].qhtml': '''---
use lib.blog_seed as seed
use host:store as db
seed.ensurePosts()
slug = req.param("slug")
post = db.colFind("blog_posts", slug)
allComments = db.colList("blog_comments")
var comments = []
for cm in allComments:
    if cm["slug"] == slug:
        comments.add(cm)
---
{% if post == null %}
  <div class="card"><h3>المقال غير موجود</h3><a class="btn" href="/">العودة للمدونة</a></div>
{% else %}
  <article class="card" style="margin-bottom:16px">
    <span class="pill">{{ post["tag"] }}</span>
    <h1 style="margin:10px 0 6px">{{ post["title"] }}</h1>
    <div class="muted" style="margin-bottom:16px">بقلم {{ post["author"] }}</div>
    <p style="font-size:15.5px;line-height:1.85">{{ post["body"] }}</p>
  </article>
  <section class="card">
    <h3>💬 التعليقات ({{ comments.length }})</h3>
    <form method="POST" action="/post/comment" style="margin:12px 0">
      <input type="hidden" name="slug" value="{{ slug }}"/>
      <input class="field" name="name" required placeholder="اسمك"/>
      <input class="field" name="text" required placeholder="اكتب تعليقك هنا..."/>
      <button class="btn btn-sm" type="submit">إرسال التعليق</button>
    </form>
    {% for c in comments %}
      <div class="card" style="margin-top:8px;background:rgba(255,255,255,0.03)">
        <strong>{{ c["name"] }}</strong>
        <p class="muted" style="margin:4px 0 0">{{ c["text"] }}</p>
      </div>
    {% endfor %}
  </section>
{% endif %}
''',
        'app/post/create.quds': '''use quds:web as web
use host:store as db
use lib.blog_seed as seed

onPost(req: Object, res: Object):
    seed.ensurePosts()
    title = req.input("title", "").toString().trim()
    if title != "":
        idx = db.kvInc("blog_slug_seq", 1)
        slug = "article-" + idx.toString()
        rec1 = map:
            "slug": slug
            "title": title
            "author": req.input("author", "مطور قُدس").toString()
            "tag": req.input("tag", "تقنية").toString()
            "summary": req.input("summary", title).toString()
            "body": req.input("body", "").toString()
        db.colAdd("blog_posts", rec1)
        web.setFlash("notice", "تم نشر مقالك بنجاح! 🎉")
        res.redirect("/post/" + slug)
        return
    res.redirect("/")''',
        'app/post/comment.quds': '''use quds:web as web
use host:store as db

onPost(req: Object, res: Object):
    slug = req.input("slug", "").toString()
    text = req.input("text", "").toString().trim()
    if slug != "" and text != "":
        rec1 = map:
            "slug": slug
            "name": req.input("name", "زائر").toString()
            "text": text
        db.colAdd("blog_comments", rec1)
        web.setFlash("notice", "تمت إضافة تعليقك 💬")
    res.redirect("/post/" + slug)''',
        'routes.quds': '''use quds:web as web
use lib.blog_seed as seed

apiPosts(req: Object, res: Object):
    return map:
        "ok": true
        "posts": seed.ensurePosts()

router = web.router()
router.get("/api/posts", apiPosts)''',
        'main.quds': _buildStudioSiteEntryQuds('مدونة قُدس التقنية'),
      },
    );

// ============================================================================
// 4. Quds Interactive Quiz & LMS Academy (Courses + Graded Quiz + Leaderboard)
// ============================================================================

QudsWorkspace buildQudsAcademyWebProject() => QudsWorkspace(
      name: 'quds_web_academy',
      packageName: 'quds_web_academy',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_academy
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=أكاديمية قُدس التفاعلية
QUDS_CACHE_VERSION=v1
''',
        'assets/site_routes.json': '''{
  "title": "أكاديمية واختبارات قُدس — Quds LMS",
  "routes": [
    {"method": "GET", "path": "/", "label": "الدورات /", "desc": "كتالوج المسارات التعليمية"},
    {"method": "GET", "path": "/quiz", "label": "الاختبار /quiz", "desc": "اختبار تفاعلي يُصحّح على الخادم"},
    {"method": "GET", "path": "/leaderboard", "label": "المتصدرون", "desc": "لوحة الشرف وأعلى الدرجات"},
    {"method": "GET", "path": "/api/leaderboard", "label": "API النتائج", "desc": "قائمة المتصدرين JSON"}
  ]
}
''',
        'public/css/site.css': _buildSiteCss(
          accent: '#f59e0b',
          accentSoft: 'rgba(245,158,11,0.16)',
          bg: '#0b0a12',
          surface: '#171525',
        ),
        'lib/academy_seed.quds': '''use host:store as db

ensureBoard() -> List:
    item0 = map:
        "id": 1
        "student": "نور الهدى"
        "score": 100
        "correct": 4
        "total": 4
        "badge": "🏆 امتياز"
    item1 = map:
        "id": 2
        "student": "يوسف علي"
        "score": 75
        "correct": 3
        "total": 4
        "badge": "⭐ جيد جداً"
    return db.colSeed("lms_scores", [item0, item1])''',
        'app/_layout.qhtml': '''---
appName = req.env("APP_NAME", "أكاديمية قُدس")
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/site.css') }}"/>
</head>
<body>
  <header class="topbar">
    <a class="brand" href="/"><span class="brand-dot"></span><span>🎓 {{ appName }}</span></a>
    <nav class="nav">
      <a href="/">المسارات</a>
      <a href="/quiz">📝 ابدأ الاختبار</a>
      <a href="/leaderboard">🏆 المتصدرون</a>
      <a href="/api/leaderboard">JSON</a>
    </nav>
  </header>
  <main class="wrap">
    {% if flashMsg != "" %}<div class="flash">{{ flashMsg }}</div>{% endif %}
    {% slot %}
    <footer>أكاديمية قُدس التفاعلية · تصحيح فوري على خادم Quds Web</footer>
  </main>
</body>
</html>
''',
        'app/index.qhtml': '''<section class="hero">
  <h1>🎓 تعلّم لغة قُدس وتطوير الويب</h1>
  <p>مسارات عملية واختبار تفاعلي يُصحّح فورياً على الخادم مع تسجيل اسمك في لوحة المتصدرين.</p>
  <div class="row" style="margin-top:14px">
    <a class="btn" href="/quiz">📝 ابدأ الاختبار الآن</a>
    <a class="btn btn-ghost" href="/leaderboard">🏆 لوحة المتصدرين</a>
  </div>
</section>
<div class="grid">
  <div class="card"><span class="pill">المستوى 1</span><h3 style="margin-top:8px">أساسيات لغة قُدس 1.2</h3><p class="muted">المتغيرات، الدوال، الكلاسات، والسلامة النوعية والتطابق النمطي.</p></div>
  <div class="card"><span class="pill">المستوى 2</span><h3 style="margin-top:8px">محرك Quds Web والقوالب</h3><p class="muted">بناء مواقع SSR بملفات .qhtml وواجهات REST API سريعة.</p></div>
  <div class="card"><span class="pill">المستوى 3</span><h3 style="margin-top:8px">الذكاء والأمن والرسوم</h3><p class="muted">برمجة الألعاب التفاعلية، التشفير Ed25519، والرسوم الهندسية.</p></div>
</div>
''',
        'app/quiz.qhtml': '''<section class="hero">
  <h1>📝 اختبار مهارات قُدس السريع</h1>
  <p>أجب عن الأسئلة الأربعة ليحسب الخادم درجتك ويسجلك في لوحة الشرف فوراً.</p>
</section>
<div class="card">
  <form method="POST" action="/quiz/submit">
    <input class="field" name="student" required placeholder="اسمك الذي سيظهر في لوحة المتصدرين"/>
    <p><strong>1. أي كلمة مفتاحية تُستخدم لإنشاء متغير قابل للتعديل في قُدس؟</strong></p>
    <select class="field" name="q1">
      <option value="var">var</option>
      <option value="const">const</option>
      <option value="readonly">readonly</option>
    </select>
    <p><strong>2. ما امتداد صفحات القوالب في محرك Quds Web؟</strong></p>
    <select class="field" name="q2">
      <option value="qhtml">.qhtml</option>
      <option value="php">.php</option>
      <option value="jsp">.jsp</option>
    </select>
    <p><strong>3. أي خوارزمية توقيع رقمي يستخدمها Quds Control للربط بدون كلمة مرور؟</strong></p>
    <select class="field" name="q3">
      <option value="ed25519">Ed25519</option>
      <option value="md5">MD5</option>
      <option value="base64">Base64</option>
    </select>
    <p><strong>4. ما الأمر المختصر لإنشاء مشروع موقع قدس جديد من الطرفية؟</strong></p>
    <select class="field" name="q4">
      <option value="qweb_new">qweb new</option>
      <option value="npm_init">npm init</option>
      <option value="git_clone">git clone</option>
    </select>
    <button class="btn" type="submit">✅ تسليم الإجابات وحساب النتيجة</button>
  </form>
</div>
''',
        'app/leaderboard.qhtml': '''---
use lib.academy_seed as seed
scores = seed.ensureBoard()
---
<section class="hero between">
  <div><h1>🏆 لوحة المتصدرين</h1><p>النتائج المسجلة على الخادم المحلي</p></div>
  <a class="btn" href="/quiz">📝 خض الاختبار</a>
</section>
<div class="card">
  <table>
    <thead><tr><th>الطالب</th><th>الإجابات الصحيحة</th><th>النسبة</th><th>التقدير</th></tr></thead>
    <tbody>
      {% for s in scores %}
        <tr>
          <td><strong>{{ s["student"] }}</strong></td>
          <td>{{ s["correct"] }} / {{ s["total"] }}</td>
          <td class="price">{{ s["score"] }}%</td>
          <td><span class="pill">{{ s["badge"] }}</span></td>
        </tr>
      {% endfor %}
    </tbody>
  </table>
</div>
''',
        'app/quiz/submit.quds': '''use quds:web as web
use host:store as db
use lib.academy_seed as seed

onPost(req: Object, res: Object):
    seed.ensureBoard()
    var ok = 0
    if req.input("q1", "").toString() == "var":
        ok = ok + 1
    if req.input("q2", "").toString() == "qhtml":
        ok = ok + 1
    if req.input("q3", "").toString() == "ed25519":
        ok = ok + 1
    if req.input("q4", "").toString() == "qweb_new":
        ok = ok + 1
    pct = ok * 25
    badge = if pct == 100: "🏆 امتياز" else if pct >= 75: "⭐ جيد جداً" else: "📘 حاول مجدداً"
    student = req.input("student", "متعلم").toString().trim()
    rec1 = map:
        "student": student
        "correct": ok
        "total": 4
        "score": pct
        "badge": badge
    db.colAdd("lms_scores", rec1)
    web.setFlash("notice", "أحسنت يا " + student + "! نتيجتك: " + pct.toString() + "% (" + ok.toString() + "/4)")
    res.redirect("/leaderboard")''',
        'routes.quds': '''use quds:web as web
use lib.academy_seed as seed

apiBoard(req: Object, res: Object):
    return map:
        "ok": true
        "leaderboard": seed.ensureBoard()

router = web.router()
router.get("/api/leaderboard", apiBoard)''',
        'main.quds': _buildStudioSiteEntryQuds('أكاديمية واختبارات قُدس'),
      },
    );

// ============================================================================
// 5. Quds Restaurant Menu & Table Booking Website
// ============================================================================

QudsWorkspace buildQudsRestaurantWebProject() => QudsWorkspace(
      name: 'quds_web_restaurant',
      packageName: 'quds_web_restaurant',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_restaurant
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=مطعم ومقهى قُدس
QUDS_CACHE_VERSION=v1
''',
        'assets/site_routes.json': '''{
  "title": "مطعم ومقهى قُدس — القائمة وحجز الطاولات",
  "routes": [
    {"method": "GET", "path": "/", "label": "القائمة /", "desc": "قائمة الأطباق والمشروبات مع الفلترة"},
    {"method": "GET", "path": "/reserve", "label": "احجز طاولة", "desc": "نموذج حجز طاولة مباشر"},
    {"method": "GET", "path": "/bookings", "label": "الحجوزات", "desc": "لوحة الحجوزات الحية للمطعم"},
    {"method": "GET", "path": "/api/menu", "label": "API القائمة", "desc": "قائمة الطعام JSON"}
  ]
}
''',
        'public/css/site.css': _buildSiteCss(
          accent: '#f97316',
          accentSoft: 'rgba(249,115,22,0.16)',
          bg: '#0c0908',
          surface: '#1c1512',
        ),
        'lib/menu_seed.quds': '''use host:store as db

ensureMenu() -> List:
    item0 = map:
        "id": 1
        "name": "مسخّن فلسطيني على الطابون"
        "cat": "أطباق رئيسية"
        "price": 18
        "emoji": "🍗"
        "desc": "دجاج محمّر بالسماق البلدي وزيت الزيتون والصنوبر."
    item1 = map:
        "id": 2
        "name": "مقلوبة باذنجان وخضار"
        "cat": "أطباق رئيسية"
        "price": 16
        "emoji": "🍲"
        "desc": "تُقدّم ساخنة مع سلطة عربية ولبن طازج."
    item2 = map:
        "id": 3
        "name": "كنافة نابلسية ساخنة"
        "cat": "حلويات"
        "price": 9
        "emoji": "🧀"
        "desc": "جبنة عكاوي ذائبة وقطر خفيف وفستق حلبي."
    item3 = map:
        "id": 4
        "name": "ليموناضة بالنعناع الطازج"
        "cat": "مشروبات"
        "price": 5
        "emoji": "🍋"
        "desc": "عصير ليمون طبيعي مثلج مع أوراق النعناع."
    return db.colSeed("rest_menu", [item0, item1, item2, item3])

ensureBookings() -> List:
    item0 = map:
        "id": 1
        "guest": "عائلة أبو كريم"
        "guests": 5
        "time": "20:00"
        "notes": "طاولة قريبة من التراس"
    return db.colSeed("rest_bookings", [item0])''',
        'app/_layout.qhtml': '''---
appName = req.env("APP_NAME", "مطعم ومقهى قُدس")
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/site.css') }}"/>
</head>
<body>
  <header class="topbar">
    <a class="brand" href="/"><span class="brand-dot"></span><span>🍽️ {{ appName }}</span></a>
    <nav class="nav">
      <a href="/">القائمة</a>
      <a href="/reserve">📅 احجز طاولة</a>
      <a href="/bookings">الحجوزات</a>
      <a href="/api/menu">JSON</a>
    </nav>
  </header>
  <main class="wrap">
    {% if flashMsg != "" %}<div class="flash">{{ flashMsg }}</div>{% endif %}
    {% slot %}
    <footer>مطعم ومقهى قُدس · موقع حجوزات حي بـ Quds Web</footer>
  </main>
</body>
</html>
''',
        'app/index.qhtml': '''---
use lib.menu_seed as seed
dishes = seed.ensureMenu()
cat = req.query("cat", "")
var shown = []
for d in dishes:
    if cat == "" or d["cat"] == cat:
        shown.add(d)
---
<section class="hero between">
  <div>
    <h1>🍽️ أطيب المأكولات الشامية والشرقية</h1>
    <p>تصفّح القائمة اليومية الطازجة واحجز طاولتك بضغطة زر.</p>
  </div>
  <a class="btn" href="/reserve">📅 احجز طاولتك الآن</a>
</section>
<div class="row" style="margin-bottom:14px">
  <a class="btn btn-ghost btn-sm" href="/">الكل</a>
  <a class="btn btn-ghost btn-sm" href="/?cat=أطباق رئيسية">أطباق رئيسية</a>
  <a class="btn btn-ghost btn-sm" href="/?cat=حلويات">حلويات</a>
  <a class="btn btn-ghost btn-sm" href="/?cat=مشروبات">مشروبات</a>
</div>
<div class="grid">
  {% for d in shown %}
    <div class="card">
      <div class="between"><span style="font-size:32px">{{ d["emoji"] }}</span><span class="pill">{{ d["cat"] }}</span></div>
      <h3 style="margin-top:8px">{{ d["name"] }}</h3>
      <p class="muted">{{ d["desc"] }}</p>
      <div class="price">\${{ d["price"] }}</div>
    </div>
  {% endfor %}
</div>
''',
        'app/reserve.qhtml': '''<section class="hero">
  <h1>📅 حجز طاولة فوري</h1>
  <p>أدخل تفاصيل الحجز وسيتم تأكيده فوراً في جدول حجوزات المطعم.</p>
</section>
<div class="card">
  <form method="POST" action="/reserve/create">
    <input class="field" name="guest" required placeholder="الاسم الكريم"/>
    <div class="row">
      <input class="field" style="flex:1" name="guests" type="number" min="1" max="20" value="4" placeholder="عدد الضيوف"/>
      <input class="field" style="flex:1" name="time" value="19:30" placeholder="الوقت (مثلاً 20:00)"/>
    </div>
    <input class="field" name="notes" placeholder="ملاحظات إضافية (جلسة خارجية، كرسي طفل...)"/>
    <button class="btn" type="submit">✅ تأكيد حجز الطاولة</button>
  </form>
</div>
''',
        'app/bookings.qhtml': '''---
use lib.menu_seed as seed
bookings = seed.ensureBookings()
---
<section class="hero between">
  <div><h1>🗓️ الحجوزات المؤكدة ({{ bookings.length }})</h1><p>لوحة استقبال المطعم الحية</p></div>
  <a class="btn" href="/reserve">+ حجز جديد</a>
</section>
<div class="grid">
  {% for b in bookings %}
    <div class="card">
      <div class="between"><strong>{{ b["guest"] }}</strong><span class="pill pill-ok">⏰ {{ b["time"] }}</span></div>
      <p class="muted" style="margin:6px 0">👥 {{ b["guests"] }} أشخاص · {{ b["notes"] }}</p>
    </div>
  {% endfor %}
</div>
''',
        'app/reserve/create.quds': '''use quds:web as web
use host:store as db
use lib.menu_seed as seed

onPost(req: Object, res: Object):
    seed.ensureBookings()
    guest = req.input("guest", "").toString().trim()
    if guest != "":
        rec1 = map:
            "guest": guest
            "guests": req.input("guests", "2").toString()
            "time": req.input("time", "20:00").toString()
            "notes": req.input("notes", "بدون ملاحظات").toString()
        db.colAdd("rest_bookings", rec1)
        web.setFlash("notice", "تم تأكيد حجز الطاولة باسم " + guest + " 🍽️")
    res.redirect("/bookings")''',
        'routes.quds': '''use quds:web as web
use lib.menu_seed as seed

apiMenu(req: Object, res: Object):
    return map:
        "ok": true
        "menu": seed.ensureMenu()

apiBookings(req: Object, res: Object):
    return map:
        "ok": true
        "bookings": seed.ensureBookings()

router = web.router()
router.get("/api/menu", apiMenu)
router.get("/api/bookings", apiBookings)''',
        'main.quds': _buildStudioSiteEntryQuds('مطعم ومقهى قُدس'),
      },
    );

// ============================================================================
// 6. Quds ShortLink URL Shortener & Click Analytics Micro-SaaS
// ============================================================================

QudsWorkspace buildQudsShortLinkWebProject() => QudsWorkspace(
      name: 'quds_web_shortlink',
      packageName: 'quds_web_shortlink',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_shortlink
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=مُقصّر روابط قُدس
QUDS_CACHE_VERSION=v1
''',
        'assets/site_routes.json': '''{
  "title": "مُقصّر الروابط والتحليلات — Quds ShortLink",
  "routes": [
    {"method": "GET", "path": "/", "label": "تقصير رابط /", "desc": "إنشاء روابط قصيرة ومخصصة"},
    {"method": "GET", "path": "/stats", "label": "التحليلات /stats", "desc": "إحصاءات النقرات الحية"},
    {"method": "GET", "path": "/api/links", "label": "API الروابط", "desc": "قائمة الروابط وعدد النقرات JSON"},
    {"method": "POST", "path": "/shorten", "label": "إنشاء رابط", "desc": "توليد رمز قصير وإضافته"}
  ]
}
''',
        'public/css/site.css': _buildSiteCss(
          accent: '#ec4899',
          accentSoft: 'rgba(236,72,153,0.16)',
          bg: '#0a0712',
          surface: '#171024',
        ),
        'lib/links_seed.quds': '''use host:store as db

ensureLinks() -> List:
    item0 = map:
        "id": 1
        "code": "quds"
        "url": "https://github.com/MohammedAsaadAsaad/quds_lang"
        "label": "مستودع لغة قُدس الرسمي"
        "clicks": 12
    item1 = map:
        "id": 2
        "code": "docs"
        "url": "/stats"
        "label": "لوحة التحليلات الداخلية"
        "clicks": 5
    return db.colSeed("short_links", [item0, item1])''',
        'app/_layout.qhtml': '''---
appName = req.env("APP_NAME", "مُقصّر روابط قُدس")
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/site.css') }}"/>
</head>
<body>
  <header class="topbar">
    <a class="brand" href="/"><span class="brand-dot"></span><span>🔗 {{ appName }}</span></a>
    <nav class="nav">
      <a href="/">تقصير رابط</a>
      <a href="/stats">📊 التحليلات</a>
      <a href="/api/links">JSON</a>
    </nav>
  </header>
  <main class="wrap">
    {% if flashMsg != "" %}<div class="flash">{{ flashMsg }}</div>{% endif %}
    {% slot %}
    <footer>مُقصّر الروابط والتحليلات · تحويل HTTP 302 حي بـ Quds Web</footer>
  </main>
</body>
</html>
''',
        'app/index.qhtml': '''---
use lib.links_seed as seed
links = seed.ensureLinks()
---
<section class="hero">
  <h1>🔗 قصّر روابطك وتابع النقرات لحظياً</h1>
  <p>كل ضغطة على الرابط المختصر <code class="mono">/r/code</code> تُسجَّل فوراً وتعيد التوجيه عبر HTTP 302.</p>
  <form method="POST" action="/shorten" style="margin-top:14px">
    <input class="field" name="url" required placeholder="الرابط الطويل (مثلاً https://example.com أو /stats)"/>
    <div class="row">
      <input class="field" style="flex:1;margin:0" name="code" placeholder="الرمز المختصر (اختياري، مثل: promo)"/>
      <input class="field" style="flex:1;margin:0" name="label" placeholder="وصف الرابط"/>
      <button class="btn" type="submit">⚡ قصّر الآن</button>
    </div>
  </form>
</section>
<div class="card">
  <h3>الروابط النشطة ({{ links.length }})</h3>
  <table>
    <thead><tr><th>الرابط المختصر</th><th>الوصف</th><th>النقرات</th><th>تجربة</th></tr></thead>
    <tbody>
      {% for l in links %}
        <tr>
          <td class="mono"><a href="/r/{{ l['code'] }}">/r/{{ l["code"] }}</a></td>
          <td>{{ l["label"] }}</td>
          <td><span class="pill">{{ l["clicks"] }}</span></td>
          <td><a class="btn btn-sm" href="/r/{{ l['code'] }}">فتح ↗</a></td>
        </tr>
      {% endfor %}
    </tbody>
  </table>
</div>
''',
        'app/stats.qhtml': '''---
use lib.links_seed as seed
links = seed.ensureLinks()
var totalClicks = 0
for l in links:
    totalClicks = totalClicks + l["clicks"]
---
<section class="hero">
  <h1>📊 إحصاءات النقرات الحية</h1>
  <p>إجمالي الروابط: {{ links.length }} · مجموع النقرات: {{ totalClicks }}</p>
</section>
<div class="kpi-bar">
  <div class="kpi"><div class="v">{{ links.length }}</div><div class="l">روابط نشطة</div></div>
  <div class="kpi"><div class="v">{{ totalClicks }}</div><div class="l">إجمالي النقرات</div></div>
</div>
<div class="grid">
  {% for l in links %}
    <div class="card">
      <div class="between">
        <strong class="mono">/r/{{ l["code"] }}</strong>
        <span class="pill pill-ok">{{ l["clicks"] }} نقرة</span>
      </div>
      <p class="muted">{{ l["label"] }}</p>
      <div class="mono muted" style="font-size:12px">{{ l["url"] }}</div>
    </div>
  {% endfor %}
</div>
''',
        'app/shorten.quds': '''use quds:web as web
use host:store as db
use lib.links_seed as seed

onPost(req: Object, res: Object):
    seed.ensureLinks()
    url = req.input("url", "").toString().trim()
    if url != "":
        var code = req.input("code", "").toString().trim().toLowerCase()
        if code == "":
            seq = db.kvInc("short_seq", 1)
            code = "go" + seq.toString()
        rec1 = map:
            "code": code
            "url": url
            "label": req.input("label", code).toString()
            "clicks": 0
        db.colAdd("short_links", rec1)
        web.setFlash("notice", "تم إنشاء الرابط المختصر: /r/" + code)
    res.redirect("/")''',
        'app/r/[code].quds': '''use host:store as db
use lib.links_seed as seed

onGet(req: Object, res: Object):
    seed.ensureLinks()
    code = req.param("code")
    found = db.colFind("short_links", code)
    if found == null:
        res.status(404)
        res.text("Short link not found: " + code)
        return
    nextClicks = found["clicks"] + 1
    rec1 = map:
        "clicks": nextClicks
    db.colUpdate("short_links", code, rec1)
    res.redirect(found["url"])''',
        'routes.quds': '''use quds:web as web
use lib.links_seed as seed

apiLinks(req: Object, res: Object):
    return map:
        "ok": true
        "links": seed.ensureLinks()

router = web.router()
router.get("/api/links", apiLinks)''',
        'main.quds': _buildStudioSiteEntryQuds('مُقصّر الروابط والتحليلات'),
      },
    );

/// Registered list of all full-stack mobile/desktop-runnable Quds Web sites.
final List<StudioProjectTemplate> extraWebSiteProjectTemplates = [
  ...lightAndSimWebSiteProjectTemplates,
  StudioProjectTemplate(
    id: 'quds_web_ecommerce',
    nameAr: 'موقع ويب حي: متجر قُدس الإلكتروني',
    nameEn: 'Live Quds Web: E-Commerce Store',
    subtitleAr:
        'متجر متكامل مع كتالوج وبحث وسلة مشتريات حية وتأكيد طلبات وREST API يعمل محلياً على جوالك',
    subtitleEn:
        'Full Quds Web storefront with catalog, live cart, checkout & REST API on your phone',
    icon: Icons.shopping_bag_rounded,
    accentColor: const Color(0xFF10B981),
    builder: buildQudsEcommerceWebProject,
  ),
  StudioProjectTemplate(
    id: 'quds_web_kanban',
    nameAr: 'موقع ويب حي: لوحة مهام كانبان',
    nameEn: 'Live Quds Web: Kanban Task Board',
    subtitleAr:
        'لوحة مهام 3 أعمدة تفاعلية مع إضافة ونقل وحذف فوري ونسبة إنجاز وJSON API على جوالك',
    subtitleEn:
        'Interactive 3-column Kanban board with live task creation, column moves & JSON API',
    icon: Icons.view_kanban_rounded,
    accentColor: const Color(0xFF38BDF8),
    builder: buildQudsKanbanWebProject,
  ),
  StudioProjectTemplate(
    id: 'quds_web_blog',
    nameAr: 'موقع ويب حي: مدونة قُدس التقنية CMS',
    nameEn: 'Live Quds Web: Tech Blog & CMS',
    subtitleAr:
        'نظام نشر مقالات كامل مع البحث ومسارات ديناميكية [slug] ونشر مقالات وتعليقات حية',
    subtitleEn:
        'Complete blog CMS with search, dynamic [slug] routes, live publishing & comments',
    icon: Icons.article_rounded,
    accentColor: const Color(0xFFA78BFA),
    builder: buildQudsBlogWebProject,
  ),
  StudioProjectTemplate(
    id: 'quds_web_academy',
    nameAr: 'موقع ويب حي: أكاديمية واختبارات قُدس',
    nameEn: 'Live Quds Web: Interactive Quiz LMS',
    subtitleAr:
        'بوابة تعليمية واختبارات تُصحَّح على الخادم فورياً مع لوحة متصدرين وAPI للنتائج',
    subtitleEn:
        'Interactive LMS with server-graded quizzes, live leaderboard & JSON API',
    icon: Icons.school_rounded,
    accentColor: const Color(0xFFF59E0B),
    builder: buildQudsAcademyWebProject,
  ),
  StudioProjectTemplate(
    id: 'quds_web_restaurant',
    nameAr: 'موقع ويب حي: مطعم قُدس وحجز الطاولات',
    nameEn: 'Live Quds Web: Restaurant & Booking',
    subtitleAr:
        'قائمة طعام مصنّفة + نموذج حجز طاولات فوري + لوحة حجوزات حية للمطعم',
    subtitleEn:
        'Filterable restaurant menu, instant table reservations & live bookings board',
    icon: Icons.restaurant_menu_rounded,
    accentColor: const Color(0xFFF97316),
    builder: buildQudsRestaurantWebProject,
  ),
  StudioProjectTemplate(
    id: 'quds_web_shortlink',
    nameAr: 'موقع ويب حي: مُقصّر الروابط والتحليلات',
    nameEn: 'Live Quds Web: URL Shortener SaaS',
    subtitleAr:
        'خدمة تقصير روابط مع إعادة توجيه حقيقية HTTP 302 وعدّاد نقرات حي ولوحة تحليلات',
    subtitleEn:
        'URL shortener micro-SaaS with real HTTP 302 redirects & live click analytics',
    icon: Icons.link_rounded,
    accentColor: const Color(0xFFEC4899),
    builder: buildQudsShortLinkWebProject,
  ),
];
