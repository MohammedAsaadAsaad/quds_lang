/// Complete Live Quds Web Website Project for Quds Studio's Embedded HTTP Server.
///
/// Runs a real responsive mobile + desktop medical portal (`app/*.qhtml`,
/// `app/*.quds`, `routes.quds`, `lib/triage_math.quds`, `public/css/portal.css`,
/// `.env`, `quds_web.yaml`) directly on the user's phone via `StudioLocalWebServerController`.
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

/// Builds the full-featured multi-folder Quds Web Server workspace.
QudsWorkspace buildQudsMedWebServerProject() => QudsWorkspace(
      name: 'quds_med_web_server',
      packageName: 'quds_med_web_server',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': _qudsWebYaml,
        '.env': _dotEnv,
        'assets/clinic_config.json': _clinicConfigJson,
        'public/css/portal.css': _portalCss,
        'lib/triage_math.quds': _triageMathQuds,
        'app/_layout.qhtml': _layoutQhtml,
        'app/_partials/badge.qhtml': _badgePartialQhtml,
        'app/index.qhtml': _indexQhtml,
        'app/patients/index.qhtml': _patientsIndexQhtml,
        'app/patients/[id].qhtml': _patientDetailQhtml,
        'app/patients/create_profile.quds': _createProfileQuds,
        'app/patients/[id]/vitals.quds': _updateVitalsQuds,
        'app/patients/[id]/discharge.quds': _dischargeQuds,
        'app/triage.qhtml': _triageQhtml,
        'app/pharmacy.qhtml': _pharmacyQhtml,
        'app/pharmacy/prescribe.quds': _prescribeQuds,
        'app/analytics.qhtml': _analyticsQhtml,
        'app/login.qhtml': _loginQhtml,
        'app/404.qhtml': _notFoundQhtml,
        'routes.quds': _routesQuds,
        'main.quds': _mainStudioEntryQuds,
      },
    );

/// Registered template list exposed to `project_templates.dart`.
final List<StudioProjectTemplate> webStudioProjectTemplates = [
  StudioProjectTemplate(
    id: 'quds_med_web_server',
    nameAr: 'موقع ويب حي: بوابة قُدس الطبية',
    nameEn: 'Live Quds Web Portal (Local Server)',
    subtitleAr:
        'موقع كامل بـ Quds Web يعمل بخادم محلي على جوالك + رابط للمتصفح + تعديل حي فوري',
    subtitleEn:
        'Full responsive Quds Web site served live from your phone with local browser URL & hot-swap',
    icon: Icons.public_rounded,
    accentColor: const Color(0xFF0EA5E9),
    builder: buildQudsMedWebServerProject,
  ),
];

const String _qudsWebYaml = r'''
name: quds_med_web_server
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''';

const String _dotEnv = r'''
APP_NAME=بوابة قُدس الطبية
HOSPITAL_BRANCH=خادم جوالك المحلي — Quds Studio
SIGNING_SECRET=studio-med-key

# إعدادات الخادم والرام والتزامن (تتحدث حيّاً فور تعديل الملف بدون إعادة تشغيل)
QUDS_MAX_CONCURRENT_REQUESTS=256
QUDS_MAX_MEMORY_MB=0
QUDS_MAX_CACHE_ENTRIES=500
QUDS_MAX_SESSIONS=10000
QUDS_GZIP=true
QUDS_GZIP_MIN_BYTES=1024
QUDS_MAX_BODY_MB=10
QUDS_REQUEST_TIMEOUT_MS=30000
QUDS_HEALTH_ENDPOINTS=true
QUDS_VM_MAX_STEPS=500000
QUDS_VM_MAX_COLLECTION=50000
''';

const String _clinicConfigJson = r'''
{
  "portal": "Quds Med Portal (On-Device Web Server)",
  "engine": "Quds Web Engine 1.2",
  "mode": "Fullstack SSR (.qhtml) + REST API (routes.quds) + Server SVG",
  "routes": [
    {"path": "/", "method": "GET", "desc": "لوحة القيادة السريرية + البحث + إدخال مريض"},
    {"path": "/patients", "method": "GET", "desc": "سجل المرضى الكامل والفلترة"},
    {"path": "/patients/101", "method": "GET", "desc": "السجل الطبي الإلكتروني EHR + تحديث المؤشرات"},
    {"path": "/patients/create_profile", "method": "POST", "desc": "تسجيل مريض جديد + توقيع HMAC-SHA256"},
    {"path": "/triage", "method": "GET", "desc": "حاسبة NEWS2 و Shock Index و MAP و BMI و eGFR"},
    {"path": "/pharmacy", "method": "GET", "desc": "الصيدلية السريرية وتعديل الجرعة الكلوية"},
    {"path": "/analytics", "method": "GET", "desc": "مخططات متجهية SVG مولّدة على الخادم عبر quds:viz"},
    {"path": "/login", "method": "GET/POST", "desc": "تبديل حساب الطبيب عبر جلسة HTTP Cookie"},
    {"path": "/api/patients", "method": "GET", "desc": "واجهة REST API JSON مع ETag / 304 Cache"},
    {"path": "/api/stats", "method": "GET", "desc": "إحصاءات الأسرّة والأقسام JSON"},
    {"path": "/api/export.csv", "method": "GET", "desc": "تصدير تقرير المرضى CSV"}
  ]
}
''';

const String _mainStudioEntryQuds = r'''
use quds:assets as assets
use quds:viz as viz
use lib.triage_math as tm

cfg = assets.readJson("assets/clinic_config.json")
routes = cfg["routes"]

print("🌐 " + cfg["portal"])
print("⚙️ المحرّك: " + cfg["engine"])
print("📄 الصفحات والروابط الجاهزة للتصفح من متصفح الجوال:")

var rows = []
for r in routes:
    print("  • [" + r["method"] + "] " + r["path"] + " — " + r["desc"])
    rows.add([r["method"], r["path"], r["desc"]])

sampleScore = tm.news2Score(124, 90, 92)
sampleTier = tm.triageTier(sampleScore)
sampleSi = tm.shockIndex(124, 92)
print("🧪 فحص دالة lib.triage_math: NEWS2=" + sampleScore.toString() + " (" + sampleTier + ") · SI=" + sampleSi.toString())

viz.table(
    ["Method", "المسار Route", "الوظيفة"],
    rows,
    title: "خريطة صفحات وواجهات موقع بوابة قُدس الطبية"
)
''';

const String _triageMathQuds = r'''
// Clinical scoring & responsive UI helpers written in pure Quds 1.2.

news2Score(hr: int, spo2: int, bp: int) -> int:
    var score = 0
    if hr <= 40 or hr >= 131:
        score = score + 3
    else if hr >= 111:
        score = score + 2
    else if hr <= 50 or hr >= 91:
        score = score + 1

    if spo2 <= 91:
        score = score + 3
    else if spo2 <= 93:
        score = score + 2
    else if spo2 <= 95:
        score = score + 1

    if bp <= 90 or bp >= 220:
        score = score + 3
    else if bp <= 100:
        score = score + 2
    else if bp <= 110:
        score = score + 1

    return score

shockIndex(hr: int, bp: int) -> double:
    if bp <= 0:
        return 0.0
    raw = (hr * 100) / bp
    return raw.round() / 100.0

meanArterialPressure(sbp: int, dbp: int) -> int:
    return ((sbp + 2 * dbp) / 3).round()

renalDoseFactor(gfr: int) -> double:
    if gfr >= 60:
        return 1.0
    if gfr >= 45:
        return 0.75
    if gfr >= 30:
        return 0.5
    return 0.25

bmiCalc(weightKg: double, heightCm: double) -> double:
    if heightCm <= 0.0:
        return 0.0
    m = heightCm / 100.0
    raw = (weightKg / (m * m)) * 10.0
    return raw.round() / 10.0

triageTier(score: int) -> String:
    if score >= 7:
        return "CRITICAL"
    if score >= 4:
        return "URGENT"
    return "STABLE"

tierLabelAr(tier: String) -> String:
    if tier == "CRITICAL":
        return "حرج · تدخّل فوري"
    if tier == "URGENT":
        return "عاجل · مراقبة لصيقة"
    return "مستقر · روتيني"

clampPct(used: int, total: int) -> int:
    if total <= 0:
        return 0
    pct = ((used * 100) / total).round()
    if pct < 0:
        return 0
    if pct > 100:
        return 100
    return pct

activeNavClass(curPath: String, target: String) -> String:
    if target == "/":
        if curPath == "/":
            return "active"
        return ""
    if curPath == target or curPath.startsWith(target + "/"):
        return "active"
    return ""

signPayloadText(id: int, name: String, score: int) -> String:
    return id.toString() + ":" + name + ":" + score.toString()
''';

const String _layoutQhtml = r'''
---
use lib.triage_math as tm

appName = req.env("APP_NAME", "بوابة قُدس الطبية")
branch = req.env("HOSPITAL_BRANCH", "خادم جوالك المحلي")
cacheVer = web.cacheVersion()
flashMsg = web.flash("notice", "")
curPath = req.path()
staffName = web.session("staffName", "د. أحمد الشامي")
staffRole = web.session("staffRole", "طبيب طوارئ مناوب")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"/>
  <title>{{ appName }}</title>
  <link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Ccircle cx='16' cy='16' r='14' fill='%23f43f5e'/%3E%3C/svg%3E"/>
  <link rel="stylesheet" href="{{ web.asset('/css/portal.css') }}"/>
</head>
<body>
  <div class="shell">
    <aside class="sidebar">
      <a class="brand" href="/">
        <span class="brand-dot"></span>
        <span>{{ appName }}</span>
      </a>
      <nav class="side-nav">
        <a class="side-link {{ tm.activeNavClass(curPath, '/') }}" href="/">🏥 لوحة القيادة</a>
        <a class="side-link {{ tm.activeNavClass(curPath, '/patients') }}" href="/patients">🩺 سجل المرضى</a>
        <a class="side-link {{ tm.activeNavClass(curPath, '/triage') }}" href="/triage">🚨 حاسبة NEWS2</a>
        <a class="side-link {{ tm.activeNavClass(curPath, '/pharmacy') }}" href="/pharmacy">💊 الصيدلية</a>
        <a class="side-link {{ tm.activeNavClass(curPath, '/analytics') }}" href="/analytics">📊 التحليلات SVG</a>
      </nav>
      <div class="sidebar-foot">
        <div>{{ branch }}</div>
        <div>Cache: <code>{{ cacheVer }}</code> · <a href="/api/patients" style="color:#38bdf8">REST API</a></div>
      </div>
    </aside>

    <div class="main-col">
      <header class="topbar">
        <a class="mobile-brand" href="/">
          <span class="brand-dot"></span>
          <span>{{ appName }}</span>
        </a>
        <div style="font-size:12.5px;color:#94a3b8">{{ branch }}</div>
        <div class="staff-pill">
          <span>👨‍⚕️ {{ staffName }}</span>
          <a href="/login">تبديل</a>
        </div>
      </header>

      <main class="container">
        {% if flashMsg != "" %}
          <div class="flash">{{ flashMsg }}</div>
        {% endif %}
        {% slot %}
        <footer>
          {{ branch }} · Quds Web Engine · Cache {{ cacheVer }}
        </footer>
      </main>
    </div>
  </div>

  <nav class="mobile-bottom-nav" aria-label="التنقل السريع للجوال">
    <a class="{{ tm.activeNavClass(curPath, '/') }}" href="/"><span class="m-ico">🏥</span><span>الرئيسية</span></a>
    <a class="{{ tm.activeNavClass(curPath, '/patients') }}" href="/patients"><span class="m-ico">🩺</span><span>المرضى</span></a>
    <a class="{{ tm.activeNavClass(curPath, '/triage') }}" href="/triage"><span class="m-ico">🚨</span><span>الفرز</span></a>
    <a class="{{ tm.activeNavClass(curPath, '/pharmacy') }}" href="/pharmacy"><span class="m-ico">💊</span><span>الصيدلية</span></a>
    <a class="{{ tm.activeNavClass(curPath, '/analytics') }}" href="/analytics"><span class="m-ico">📊</span><span>رسوم SVG</span></a>
  </nav>
</body>
</html>
''';

const String _badgePartialQhtml = r'''
---
use lib.triage_math as tm

tierVal = web.data["tier"] ?? "STABLE"
tierText = tm.tierLabelAr(tierVal)
---
<span class="badge badge-{{ tierVal }}">{{ tierText }}</span>
''';

const String _indexQhtml = r'''
---
use host:store as store
use host:crypto as crypto
use lib.triage_math as tm

secret = req.env("SIGNING_SECRET", "studio-med-key")
q = req.query("q", "")
tierFilter = req.query("tier", "ALL")

rawPatients = store.searchPatients(q, "active")
ward = store.wardStats()

var enriched = []
var criticalCount = 0
for p in rawPatients:
    score = tm.news2Score(p["hr"], p["spo2"], p["bp"])
    si = tm.shockIndex(p["hr"], p["bp"])
    mapVal = tm.meanArterialPressure(p["bp"], p["dia"])
    tier = tm.triageTier(score)
    if tier == "CRITICAL":
        criticalCount = criticalCount + 1
    if tierFilter == "ALL" or tierFilter == "" or tierFilter == tier:
        sig = crypto.hmacSha256(secret, tm.signPayloadText(p["id"], p["name"], score))
        row = map:
            "id": p["id"]
            "name": p["name"]
            "department": p["department"]
            "bed": p["bed"]
            "hr": p["hr"]
            "spo2": p["spo2"]
            "bp": p["bp"]
            "mapVal": mapVal
            "complaint": p["complaint"]
            "news2": score
            "shockIndex": si
            "tier": tier
            "sigShort": sig.substring(0, 14)
        enriched.add(row)

csrf = web.csrfToken()
occPct = tm.clampPct(ward["active"], ward["capacity"])
---
<section class="hero">
  <h1>غرفة القيادة السريرية — بوابة قُدس الطبية</h1>
  <p>موقع ويب حقيقي يعمل مباشرة من خادم Quds Web المدمج في جوالك! عدّل أي ملف داخل <code>app/</code> في Quds Studio وحدّث الصفحة لترى التعديل فوراً.</p>
</section>

<section class="kpis">
  <div class="kpi" style="--c:#38bdf8">
    <div class="kpi-label">المرضى المنوّمون</div>
    <div class="kpi-value">{{ ward["active"] }}</div>
    <div class="kpi-sub">من سعة {{ ward["capacity"] }} سريراً ({{ occPct }}%)</div>
  </div>
  <div class="kpi" style="--c:#f43f5e">
    <div class="kpi-label">حالات حرجة (NEWS2 ≥ 7)</div>
    <div class="kpi-value">{{ criticalCount }}</div>
    <div class="kpi-sub">فرز فوري بـ lib.triage_math</div>
  </div>
  <div class="kpi" style="--c:#f59e0b">
    <div class="kpi-label">الوصفات الموقّعة</div>
    <div class="kpi-value">{{ ward["prescriptionsCount"] }}</div>
    <div class="kpi-sub">توقيع HMAC-SHA256</div>
  </div>
  <div class="kpi" style="--c:#10b981">
    <div class="kpi-label">حالة الخادم</div>
    <div class="kpi-value">LIVE</div>
    <div class="kpi-sub">Hot-Swap + Cache {{ web.cacheVersion() }}</div>
  </div>
</section>

<section class="grid-2">
  <div>
    <div class="panel">
      <h2>قائمة الحالات النشطة والفرز الفوري</h2>
      <form class="filter-bar" method="GET" action="/">
        <input name="q" value="{{ q }}" placeholder="ابحث باسم المريض أو القسم أو السرير..."/>
        <button class="btn btn-accent" type="submit" style="margin-top:0">بحث</button>
      </form>
      <div class="filter-bar">
        <a class="chip" href="/">الكل</a>
        <a class="chip" href="/?tier=CRITICAL">🚨 حرج</a>
        <a class="chip" href="/?tier=URGENT">⚠️ عاجل</a>
        <a class="chip" href="/?tier=STABLE">✅ مستقر</a>
      </div>

      {% if enriched.length == 0 %}
        <div class="empty-state">لا توجد حالات مطابقة للبحث — جرّب إزالة الفلتر أو إضافة مريض جديد.</div>
      {% else %}
        {% for item in enriched %}
          <a class="patient-card" href="/patients/{{ item["id"] }}">
            <div>
              <strong>{{ item["name"] }}</strong> <span class="patient-meta">({{ item["bed"] }})</span>
              <div class="patient-meta">{{ item["department"] }} · {{ item["complaint"] }}</div>
              <div class="patient-meta">
                HR {{ item["hr"] }} · SpO2 {{ item["spo2"] }}% · BP {{ item["bp"] }} · MAP {{ item["mapVal"] }} ·
                NEWS2 = <strong>{{ item["news2"] }}</strong> · SI = {{ item["shockIndex"] }}
              </div>
              <code class="sig">HMAC: {{ item["sigShort"] }}...</code>
            </div>
            <div>
              {% include "_partials/badge.qhtml", tier: item["tier"] %}
            </div>
          </a>
        {% endfor %}
      {% endif %}
    </div>

    <div class="panel">
      <h2>إشغال الأسرّة حسب القسم</h2>
      {% for dept in ward["departments"] %}
        <div class="prog-row">
          <div class="prog-head">
            <span>{{ dept["name"] }}</span>
            <span>{{ dept["occupied"] }} / {{ dept["beds"] }} أسرّة</span>
          </div>
          <div class="prog-track">
            <div class="prog-fill" style="width:{{ tm.clampPct(dept["occupied"], dept["beds"]) }}%"></div>
          </div>
        </div>
      {% endfor %}
    </div>
  </div>

  <div class="panel">
    <h2>تسجيل وإدخال حالة جديدة</h2>
    <form method="POST" action="/patients/create_profile">
      <input type="hidden" name="_csrf" value="{{ csrf }}"/>
      <label for="name">اسم المريض</label>
      <input id="name" name="name" required placeholder="مثال: ليلى محمود"/>
      <div class="form-row-2">
        <div>
          <label for="department">القسم</label>
          <select id="department" name="department">
            <option value="الطوارئ العامة">الطوارئ العامة</option>
            <option value="العناية القلبية CCU">العناية القلبية CCU</option>
            <option value="العناية المركزة ICU">العناية المركزة ICU</option>
            <option value="العيادة الباطنية">العيادة الباطنية</option>
          </select>
        </div>
        <div>
          <label for="age">العمر</label>
          <input id="age" name="age" type="number" value="44"/>
        </div>
      </div>
      <label for="complaint">الشكوى السريرية</label>
      <input id="complaint" name="complaint" placeholder="ألم صدري / حمى / ضيق تنفس"/>
      <div class="form-row">
        <div>
          <label for="hr">النبض HR</label>
          <input id="hr" name="hr" type="number" value="96" required/>
        </div>
        <div>
          <label for="spo2">الأكسجة %</label>
          <input id="spo2" name="spo2" type="number" value="95" required/>
        </div>
        <div>
          <label for="bp">الانقباضي SBP</label>
          <input id="bp" name="bp" type="number" value="112" required/>
        </div>
      </div>
      <div class="form-row">
        <div>
          <label for="dia">الانبساطي DBP</label>
          <input id="dia" name="dia" type="number" value="72"/>
        </div>
        <div>
          <label for="gfr">الكلى eGFR</label>
          <input id="gfr" name="gfr" type="number" value="85"/>
        </div>
        <div>
          <label for="weight">الوزن (kg)</label>
          <input id="weight" name="weight" type="number" value="74"/>
        </div>
      </div>
      <button class="btn btn-full" type="submit">حفظ وتقييم فوري + HMAC</button>
    </form>
  </div>
</section>
''';

const String _patientsIndexQhtml = r'''
---
use host:store as store
use lib.triage_math as tm

q = req.query("q", "")
statusFilter = req.query("status", "all")
raw = store.searchPatients(q, statusFilter)

var rows = []
for p in raw:
    score = tm.news2Score(p["hr"], p["spo2"], p["bp"])
    tier = tm.triageTier(score)
    row = map:
        "id": p["id"]
        "name": p["name"]
        "age": p["age"]
        "department": p["department"]
        "bed": p["bed"]
        "hr": p["hr"]
        "spo2": p["spo2"]
        "bp": p["bp"]
        "news2": score
        "tier": tier
        "status": p["status"]
    rows.add(row)
---
<section class="hero">
  <h1>سجل المرضى الشامل ({{ rows.length }})</h1>
  <p>استعراض جميع الحالات النشطة والمُخرَّجة مع الوصول المباشر للملف الطبي الإلكتروني وتصدير CSV.</p>
</section>

<section class="panel">
  <form class="filter-bar" method="GET" action="/patients">
    <input name="q" value="{{ q }}" placeholder="ابحث بالاسم أو القسم أو السرير..."/>
    <select name="status" style="max-width:170px">
      <option value="all">جميع الحالات</option>
      <option value="active">المنوّمون فقط</option>
      <option value="discharged">المُخرَّجون فقط</option>
    </select>
    <button class="btn btn-accent" type="submit" style="margin-top:0">تصفية</button>
    <a class="btn btn-secondary" href="/api/export.csv" style="margin-top:0">⬇️ CSV</a>
  </form>

  {% if rows.length == 0 %}
    <div class="empty-state">لا توجد سجلات مطابقة لهذا الاستعلام.</div>
  {% else %}
    <div class="table-wrap">
      <table class="data-table">
        <thead>
          <tr>
            <th>#</th>
            <th>المريض</th>
            <th>القسم والسرير</th>
            <th>المؤشرات</th>
            <th>NEWS2</th>
            <th>التصنيف</th>
            <th>الحالة</th>
          </tr>
        </thead>
        <tbody>
          {% for r in rows %}
            <tr>
              <td><a href="/patients/{{ r["id"] }}" style="color:#38bdf8;font-weight:800">#{{ r["id"] }}</a></td>
              <td><a href="/patients/{{ r["id"] }}" style="font-weight:700;text-decoration:none">{{ r["name"] }}</a> ({{ r["age"] }} سنة)</td>
              <td>{{ r["department"] }} · {{ r["bed"] }}</td>
              <td>HR {{ r["hr"] }} · SpO2 {{ r["spo2"] }}% · BP {{ r["bp"] }}</td>
              <td><strong>{{ r["news2"] }}</strong></td>
              <td>{% include "_partials/badge.qhtml", tier: r["tier"] %}</td>
              <td>{{ r["status"] }}</td>
            </tr>
          {% endfor %}
        </tbody>
      </table>
    </div>
  {% endif %}
</section>
''';

const String _patientDetailQhtml = r'''
---
use host:store as store
use host:crypto as crypto
use lib.triage_math as tm

pid = req.param("id", "")
patient = store.findPatient(pid)
if patient == null:
    res.status(404)

var score = 0
var si = 0.0
var mapVal = 0
var bmi = 0.0
var renalFactor = 1.0
var tier = "STABLE"
var sig = ""
var rxList = []
if patient != null:
    score = tm.news2Score(patient["hr"], patient["spo2"], patient["bp"])
    si = tm.shockIndex(patient["hr"], patient["bp"])
    mapVal = tm.meanArterialPressure(patient["bp"], patient["dia"])
    bmi = tm.bmiCalc(patient["weight"] * 1.0, patient["height"] * 1.0)
    renalFactor = tm.renalDoseFactor(patient["gfr"])
    tier = tm.triageTier(score)
    secret = req.env("SIGNING_SECRET", "studio-med-key")
    sig = crypto.hmacSha256(secret, tm.signPayloadText(patient["id"], patient["name"], score))
    rxList = store.prescriptionsFor(patient["id"])
---
{% if patient == null %}
  <section class="panel">
    <h1>لم يتم العثور على ملف المريض #{{ pid }}</h1>
    <a class="btn btn-accent" href="/patients">العودة لسجل المرضى</a>
  </section>
{% else %}
  <section class="hero">
    <div style="display:flex;justify-content:space-between;align-items:center;gap:12px;flex-wrap:wrap">
      <div>
        <h1>{{ patient["name"] }} <span style="color:#94a3b8;font-size:17px">(#{{ patient["id"] }} · {{ patient["bed"] }})</span></h1>
        <p>{{ patient["department"] }} · العمر {{ patient["age"] }} سنة · الشكوى: {{ patient["complaint"] }}</p>
      </div>
      <div>{% include "_partials/badge.qhtml", tier: tier %}</div>
    </div>
  </section>

  <section class="kpis">
    <div class="kpi" style="--c:#f43f5e">
      <div class="kpi-label">درجة NEWS2</div>
      <div class="kpi-value">{{ score }}</div>
      <div class="kpi-sub">Shock Index: {{ si }}</div>
    </div>
    <div class="kpi" style="--c:#38bdf8">
      <div class="kpi-label">النبض / الأكسجة</div>
      <div class="kpi-value">{{ patient["hr"] }} / {{ patient["spo2"] }}%</div>
      <div class="kpi-sub">ضغط الدم: {{ patient["bp"] }}/{{ patient["dia"] }} · MAP {{ mapVal }}</div>
    </div>
    <div class="kpi" style="--c:#f59e0b">
      <div class="kpi-label">وظيفة الكلى eGFR</div>
      <div class="kpi-value">{{ patient["gfr"] }}</div>
      <div class="kpi-sub">معامل الجرعة الدوائية: ×{{ renalFactor }}</div>
    </div>
    <div class="kpi" style="--c:#10b981">
      <div class="kpi-label">مؤشر الكتلة BMI</div>
      <div class="kpi-value">{{ bmi }}</div>
      <div class="kpi-sub">الحالة: {{ patient["status"] }}</div>
    </div>
  </section>

  <section class="grid-2">
    <div>
      <div class="panel">
        <h2>تحديث العلامات الحيوية وإضافة ملاحظة سريرية</h2>
        <form method="POST" action="/patients/{{ patient["id"] }}/vitals">
          <div class="form-row">
            <div>
              <label for="hr">النبض HR</label>
              <input id="hr" name="hr" type="number" value="{{ patient["hr"] }}" required/>
            </div>
            <div>
              <label for="spo2">الأكسجة %</label>
              <input id="spo2" name="spo2" type="number" value="{{ patient["spo2"] }}" required/>
            </div>
            <div>
              <label for="bp">الانقباضي SBP</label>
              <input id="bp" name="bp" type="number" value="{{ patient["bp"] }}" required/>
            </div>
          </div>
          <div class="form-row-2">
            <div>
              <label for="dia">الانبساطي DBP</label>
              <input id="dia" name="dia" type="number" value="{{ patient["dia"] }}"/>
            </div>
            <div>
              <label for="gfr">eGFR</label>
              <input id="gfr" name="gfr" type="number" value="{{ patient["gfr"] }}"/>
            </div>
          </div>
          <label for="note">ملاحظة المتابعة السريرية</label>
          <input id="note" name="note" placeholder="مثال: تحسّن الأكسجة بعد الأكسجين الوريدي"/>
          <button class="btn btn-accent btn-full" type="submit">حفظ التحديث وإعادة حساب NEWS2</button>
        </form>
      </div>

      <div class="panel">
        <h2>الملاحظات السريرية</h2>
        {% for note in patient["notes"] %}
          <div class="note-item">{{ note }}</div>
        {% endfor %}
      </div>
    </div>

    <div>
      <div class="panel">
        <h2>التوقيع الرقمي لسلامة السجل (HMAC-SHA256)</h2>
        <p style="font-size:12.5px;color:#94a3b8;margin-top:0">توقيع مشفّر لمنع التلاعب بالملف السريري:</p>
        <code class="sig">{{ sig }}</code>
        <form method="POST" action="/patients/{{ patient["id"] }}/discharge" style="margin-top:12px">
          <button class="btn btn-secondary btn-full" type="submit">تبديل حالة التنويم / التخريج</button>
        </form>
        <a class="btn btn-full" href="/pharmacy?patientId={{ patient["id"] }}">💊 صرف وصفة طبية معدّلة كلوياً</a>
      </div>

      <div class="panel">
        <h2>الوصفات المصروفة ({{ rxList.length }})</h2>
        {% if rxList.length == 0 %}
          <div class="empty-state">لا توجد وصفات مسجّلة لهذا المريض بعد.</div>
        {% else %}
          {% for rx in rxList %}
            <div class="note-item">
              <strong>{{ rx["rxId"] }} · {{ rx["drug"] }}</strong><br/>
              الجرعة المعدّلة: <strong>{{ rx["adjustedDoseMg"] }} mg</strong> (الأصل {{ rx["baseDoseMg"] }} mg · {{ rx["frequency"] }})
            </div>
          {% endfor %}
        {% endif %}
      </div>
    </div>
  </section>
{% endif %}
''';

const String _createProfileQuds = r'''
use quds:web as web
use host:store as store
use host:crypto as crypto
use lib.triage_math as tm

onPost(req: Object, res: Object):
    body = req.require(["name", "hr", "spo2", "bp"])
    saved = store.addPatient(body)
    score = tm.news2Score(saved["hr"], saved["spo2"], saved["bp"])
    si = tm.shockIndex(saved["hr"], saved["bp"])
    mapVal = tm.meanArterialPressure(saved["bp"], saved["dia"])
    tier = tm.triageTier(score)
    secret = req.env("SIGNING_SECRET", "studio-med-key")
    sig = crypto.hmacSha256(secret, tm.signPayloadText(saved["id"], saved["name"], score))

    if not req.isJson():
        web.setFlash("notice", "تم تسجيل المريض " + saved["name"] + " بنجاح (NEWS2 = " + score.toString() + ")")
        res.redirect("/patients/" + saved["id"].toString())

    res.status(201)
    res.cache(maxAge: 0, noStore: true)
    return map:
        "ok": true
        "patient": saved
        "news2": score
        "shock_index": si
        "map": mapVal
        "tier": tier
        "signature": sig
''';

const String _updateVitalsQuds = r'''
use quds:web as web
use host:store as store
use lib.triage_math as tm

onPost(req: Object, res: Object):
    pid = req.param("id", "")
    body = req.body()
    updated = store.updateVitals(pid, body)
    if updated == null:
        res.status(404)
        return map:
            "ok": false
            "error": "Patient not found"
    score = tm.news2Score(updated["hr"], updated["spo2"], updated["bp"])
    if not req.isJson():
        web.setFlash("notice", "تم تحديث العلامات الحيوية — NEWS2 الجديد = " + score.toString())
        res.redirect("/patients/" + updated["id"].toString())
    return map:
        "ok": true
        "patient": updated
        "news2": score
''';

const String _dischargeQuds = r'''
use quds:web as web
use host:store as store

onPost(req: Object, res: Object):
    pid = req.param("id", "")
    updated = store.toggleDischarge(pid)
    if updated == null:
        res.status(404)
        return map:
            "ok": false
            "error": "Patient not found"
    if not req.isJson():
        web.setFlash("notice", "تم تغيير حالة الملف إلى: " + updated["status"])
        res.redirect("/patients/" + updated["id"].toString())
    return map:
        "ok": true
        "patient": updated
''';

const String _triageQhtml = r'''
---
use lib.triage_math as tm

hr = req.query("hr", "118") to int
spo2 = req.query("spo2", "92") to int
bp = req.query("bp", "96") to int
dia = req.query("dia", "62") to int
weight = req.query("weight", "78") to double
height = req.query("height", "172") to double
gfr = req.query("gfr", "48") to int

score = tm.news2Score(hr, spo2, bp)
si = tm.shockIndex(hr, bp)
mapVal = tm.meanArterialPressure(bp, dia)
bmi = tm.bmiCalc(weight, height)
renalFactor = tm.renalDoseFactor(gfr)
tier = tm.triageTier(score)
---
<section class="hero">
  <h1>حاسبة الفرز السريري الذكية (NEWS2 + MAP + BMI + eGFR)</h1>
  <p>أدخل المؤشرات الحيوية ليحسب الخادم التصنيف الفوري ومعامل الجرعة الدوائية.</p>
</section>

<section class="grid-2">
  <div class="panel">
    <h2>إدخال العلامات الحيوية</h2>
    <form method="GET" action="/triage">
      <div class="form-row">
        <div>
          <label for="hr">النبض HR</label>
          <input id="hr" name="hr" type="number" value="{{ hr }}"/>
        </div>
        <div>
          <label for="spo2">الأكسجة SpO2 %</label>
          <input id="spo2" name="spo2" type="number" value="{{ spo2 }}"/>
        </div>
        <div>
          <label for="bp">الانقباضي SBP</label>
          <input id="bp" name="bp" type="number" value="{{ bp }}"/>
        </div>
      </div>
      <div class="form-row">
        <div>
          <label for="dia">الانبساطي DBP</label>
          <input id="dia" name="dia" type="number" value="{{ dia }}"/>
        </div>
        <div>
          <label for="weight">الوزن (kg)</label>
          <input id="weight" name="weight" type="number" value="{{ weight }}"/>
        </div>
        <div>
          <label for="height">الطول (cm)</label>
          <input id="height" name="height" type="number" value="{{ height }}"/>
        </div>
      </div>
      <label for="gfr">معدل الترشيح الكلوي eGFR</label>
      <input id="gfr" name="gfr" type="number" value="{{ gfr }}"/>
      <button class="btn btn-accent btn-full" type="submit">احسب الفرز الآن</button>
    </form>
  </div>

  <div class="panel">
    <h2>النتيجة السريرية</h2>
    <div style="margin-bottom:14px">{% include "_partials/badge.qhtml", tier: tier %}</div>
    <div class="kpis" style="grid-template-columns:repeat(2,1fr)">
      <div class="kpi" style="--c:#f43f5e">
        <div class="kpi-label">NEWS2</div>
        <div class="kpi-value">{{ score }}</div>
      </div>
      <div class="kpi" style="--c:#38bdf8">
        <div class="kpi-label">Shock Index</div>
        <div class="kpi-value">{{ si }}</div>
      </div>
      <div class="kpi" style="--c:#10b981">
        <div class="kpi-label">MAP</div>
        <div class="kpi-value">{{ mapVal }}</div>
      </div>
      <div class="kpi" style="--c:#f59e0b">
        <div class="kpi-label">BMI / Renal</div>
        <div class="kpi-value">{{ bmi }} · ×{{ renalFactor }}</div>
      </div>
    </div>
  </div>
</section>
''';

const String _pharmacyQhtml = r'''
---
use host:store as store

patients = store.allPatients()
rxList = store.allPrescriptions()
selectedId = req.query("patientId", "")
---
<section class="hero">
  <h1>الصيدلية السريرية وتعديل الجرعة الكلوية</h1>
  <p>ضبط الجرعة تلقائياً وفق معدل الترشيح الكلوي eGFR للمريض وتوقيع الوصفة بـ HMAC-SHA256.</p>
</section>

<section class="grid-2">
  <div class="panel">
    <h2>الوصفات الموقّعة رقمياً ({{ rxList.length }})</h2>
    {% for rx in rxList %}
      <div class="note-item">
        <strong>{{ rx["rxId"] }} · {{ rx["drug"] }}</strong> — للمريض <strong>{{ rx["patientName"] }}</strong><br/>
        الجرعة المعتمدة: <strong>{{ rx["adjustedDoseMg"] }} mg</strong> (الأساسية {{ rx["baseDoseMg"] }} mg · eGFR={{ rx["gfr"] }}) · {{ rx["frequency"] }}<br/>
        <code class="sig">HMAC: {{ rx["signature"] }}</code>
      </div>
    {% endfor %}
  </div>

  <div class="panel">
    <h2>صرف وصفة طبية جديدة</h2>
    <form method="POST" action="/pharmacy/prescribe">
      <label for="patientId">المريض</label>
      <select id="patientId" name="patientId">
        {% for p in patients %}
          <option value="{{ p["id"] }}">#{{ p["id"] }} · {{ p["name"] }} (eGFR={{ p["gfr"] }})</option>
        {% endfor %}
      </select>
      <label for="drug">اسم الدواء</label>
      <input id="drug" name="drug" required placeholder="مثال: Ceftriaxone IV / Vancomycin"/>
      <div class="form-row-2">
        <div>
          <label for="baseDoseMg">الجرعة القياسية (mg)</label>
          <input id="baseDoseMg" name="baseDoseMg" type="number" value="1000" required/>
        </div>
        <div>
          <label for="frequency">التكرار</label>
          <input id="frequency" name="frequency" value="كل 12 ساعة"/>
        </div>
      </div>
      <button class="btn btn-full" type="submit">حساب الجرعة الكلوية وتوقيع الوصفة</button>
    </form>
  </div>
</section>
''';

const String _prescribeQuds = r'''
use quds:web as web
use host:store as store
use host:crypto as crypto
use lib.triage_math as tm

onPost(req: Object, res: Object):
    body = req.require(["patientId", "drug", "baseDoseMg"])
    patient = store.findPatient(body["patientId"])
    if patient == null:
        res.status(404)
        return map:
            "ok": false
            "error": "Patient not found"
    baseDose = body["baseDoseMg"].toString() to int
    gfr = patient["gfr"]
    factor = tm.renalDoseFactor(gfr)
    adjusted = (baseDose * factor).round()
    secret = req.env("SIGNING_SECRET", "studio-med-key")
    sig = crypto.hmacSha256(secret, patient["id"].toString() + ":" + body["drug"].toString() + ":" + adjusted.toString())
    rxPayload = map:
        "patientId": patient["id"]
        "patientName": patient["name"]
        "drug": body["drug"]
        "baseDoseMg": baseDose
        "gfr": gfr
        "adjustedDoseMg": adjusted
        "frequency": req.post("frequency", "كل 12 ساعة")
        "doctor": web.session("staffName", "د. أحمد الشامي")
        "signature": sig
    saved = store.addPrescription(rxPayload)
    if not req.isJson():
        web.setFlash("notice", "تم صرف الوصفة " + saved["rxId"] + " بجرعة معدّلة " + adjusted.toString() + " mg")
        res.redirect("/pharmacy")
    res.status(201)
    return map:
        "ok": true
        "prescription": saved
''';

const String _analyticsQhtml = r'''
---
use quds:viz as viz
use host:store as store
use lib.triage_math as tm

patients = store.allPatients()
var xs = []
var hrVals = []
var riskVals = []
var idx = 1
for p in patients:
    xs.add(idx)
    hrVals.add(p["hr"])
    riskVals.add(tm.news2Score(p["hr"], p["spo2"], p["bp"]))
    idx = idx + 1

viz.plot(
    xs,
    hrVals,
    title: "توزيع معدل النبض الحي للمرضى (BPM — Server SVG)",
    xLabel: "رقم الحالة",
    yLabel: "النبض BPM",
    color: "#38BDF8"
)
hrSvg = web.vizSvg(width: 720, height: 300)

viz.plot(
    xs,
    riskVals,
    title: "مؤشر الخطورة السريرية NEWS2 (Server SVG)",
    xLabel: "رقم الحالة",
    yLabel: "درجة NEWS2",
    color: "#F43F5E"
)
riskSvg = web.vizSvg(width: 720, height: 300)
res.cache(maxAge: 60, public: true)
---
<section class="hero">
  <h1>التحليلات السريرية والرسوم المتجهية الخادمية (SVG)</h1>
  <p>مخططات متجهية عالية الدقة تُولَّد مباشرة على خادم جوالك عبر <code>quds:viz</code>.</p>
</section>

<div class="grid-even">
  <section class="panel chart-box">
    <h2>مخطط النبض القلبي</h2>
    {{{ hrSvg }}}
  </section>
  <section class="panel chart-box">
    <h2>مخطط درجة الخطورة NEWS2</h2>
    {{{ riskSvg }}}
  </section>
</div>

<section class="panel">
  <h2>تصدير البيانات وواجهات REST API</h2>
  <a class="btn btn-accent" href="/api/export.csv">⬇️ تحميل تقرير المرضى (CSV)</a>
  <a class="btn btn-secondary" href="/api/stats" style="margin-inline-start:8px">📄 الإحصاءات JSON</a>
  <a class="btn btn-secondary" href="/api/patients" style="margin-inline-start:8px">🩺 المرضى JSON</a>
</section>
''';

const String _loginQhtml = r'''
---
if req.isPost():
    staff = req.post("staffName", "د. أحمد الشامي")
    role = req.post("staffRole", "طبيب طوارئ مناوب")
    web.setSession("staffName", staff)
    web.setSession("staffRole", role)
    web.setFlash("notice", "تم تسجيل الدخول بصلاحية: " + staff + " (" + role + ")")
    res.redirect("/")

curName = web.session("staffName", "د. أحمد الشامي")
curRole = web.session("staffRole", "طبيب طوارئ مناوب")
---
<section class="panel" style="max-width:520px;margin:16px auto">
  <h1>تبديل حساب الطاقم الطبي (جلسة HTTP Cookie)</h1>
  <p style="color:#94a3b8">الحساب النشط حالياً: <strong>{{ curName }}</strong> ({{ curRole }})</p>
  <form method="POST" action="/login">
    <label for="staffName">الاسم</label>
    <input id="staffName" name="staffName" value="{{ curName }}" required/>
    <label for="staffRole">الدور السريري</label>
    <select id="staffRole" name="staffRole">
      <option value="طبيب طوارئ مناوب">طبيب طوارئ مناوب</option>
      <option value="استشاري العناية المركزة">استشاري العناية المركزة</option>
      <option value="صيدلي سريري">صيدلي سريري</option>
      <option value="مدير العمليات الطبية">مدير العمليات الطبية</option>
    </select>
    <button class="btn btn-full btn-accent" type="submit">حفظ الجلسة والعودة للوحة</button>
  </form>
</section>
''';

const String _notFoundQhtml = r'''
---
missingPath = req.path()
---
<section class="panel" style="text-align:center;padding:36px 20px">
  <h1>404 — الصفحة غير موجودة</h1>
  <p style="color:#94a3b8">لم نجد مساراً مطابقاً لـ <code>{{ missingPath }}</code>.</p>
  <a class="btn btn-accent" href="/">العودة إلى لوحة القيادة</a>
</section>
''';

const String _routesQuds = r'''
use quds:web as web
use host:store as store
use host:crypto as crypto
use lib.triage_math as tm

@web.controller("/api")
class MedApiController:
    @web.get("/patients")
    @web.withHeader("X-Quds-Engine", "QUDS-116-Decorators")
    listPatients(req: Object, res: Object):
        secret = req.env("SIGNING_SECRET", "studio-med-key")
        raw = store.allPatients()
        var items = []
        for p in raw:
            score = tm.news2Score(p["hr"], p["spo2"], p["bp"])
            tier = tm.triageTier(score)
            entry = map:
                "id": p["id"]
                "name": p["name"]
                "department": p["department"]
                "bed": p["bed"]
                "status": p["status"]
                "news2": score
                "shock_index": tm.shockIndex(p["hr"], p["bp"])
                "map": tm.meanArterialPressure(p["bp"], p["dia"])
                "tier": tier
                "signature": crypto.hmacSha256(secret, tm.signPayloadText(p["id"], p["name"], score))
            items.add(entry)
        res.cache(maxAge: 30, public: true)
        return map:
            "engine": "Quds Web On-Device Server"
            "cache_version": web.cacheVersion()
            "count": items.length
            "patients": items

    @web.get("/stats")
    getStats(req: Object, res: Object):
        ward = store.wardStats()
        res.cache(maxAge: 30, public: true)
        return map:
            "ok": true
            "cache_version": web.cacheVersion()
            "ward": ward

    @web.get("/export.csv")
    exportCsv(req: Object, res: Object):
        raw = store.allPatients()
        var lines = "id,name,department,bed,hr,spo2,sbp,dbp,news2,tier,status\n"
        for p in raw:
            score = tm.news2Score(p["hr"], p["spo2"], p["bp"])
            tier = tm.triageTier(score)
            lines = lines + p["id"].toString() + "," + p["name"] + "," + p["department"] + "," + p["bed"] + "," + p["hr"].toString() + "," + p["spo2"].toString() + "," + p["bp"].toString() + "," + p["dia"].toString() + "," + score.toString() + "," + tier + "," + p["status"] + "\n"
        res.setHeader("content-disposition", "attachment; filename=\"quds_patients.csv\"")
        res.setHeader("content-type", "text/csv; charset=utf-8")
        res.write(lines)
''';

const String _portalCss = r'''
:root {
  --bg: #070d1b;
  --surface: #0f172a;
  --surface-2: #16223a;
  --border: #1e293b;
  --fg: #f1f5f9;
  --muted: #94a3b8;
  --accent: #38bdf8;
  --danger: #f43f5e;
  --warn: #f59e0b;
  --ok: #10b981;
  --sidebar-w: 248px;
}

* { box-sizing: border-box; }
html, body {
  margin: 0;
  padding: 0;
  font-family: system-ui, -apple-system, "Segoe UI", Tahoma, sans-serif;
  background: radial-gradient(circle at top right, #13213e 0%, var(--bg) 52%);
  color: var(--fg);
  line-height: 1.6;
  min-height: 100vh;
}
a { color: inherit; }

.shell { display: flex; min-height: 100vh; }
.sidebar {
  width: var(--sidebar-w);
  flex-shrink: 0;
  background: rgba(11, 18, 34, 0.96);
  border-inline-end: 1px solid var(--border);
  padding: 20px 14px;
  display: flex;
  flex-direction: column;
  gap: 8px;
  position: sticky;
  top: 0;
  height: 100vh;
  overflow-y: auto;
}
.brand {
  display: flex;
  align-items: center;
  gap: 10px;
  font-weight: 800;
  font-size: 16.5px;
  color: var(--fg);
  text-decoration: none;
  padding: 8px 10px 14px;
  border-bottom: 1px solid var(--border);
  margin-bottom: 6px;
}
.brand-dot {
  width: 11px;
  height: 11px;
  border-radius: 50%;
  background: var(--danger);
  box-shadow: 0 0 12px var(--danger);
  flex-shrink: 0;
}
.side-nav { display: flex; flex-direction: column; gap: 4px; }
.side-link {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 10px 12px;
  border-radius: 10px;
  text-decoration: none;
  color: var(--muted);
  font-weight: 600;
  font-size: 14px;
  transition: 0.16s;
}
.side-link:hover { background: var(--surface-2); color: var(--fg); }
.side-link.active {
  background: rgba(56, 189, 248, 0.14);
  color: var(--accent);
  border: 1px solid rgba(56, 189, 248, 0.35);
}
.sidebar-foot {
  margin-top: auto;
  padding-top: 14px;
  border-top: 1px solid var(--border);
  font-size: 12px;
  color: var(--muted);
}

.main-col { flex: 1; min-width: 0; display: flex; flex-direction: column; }
.topbar {
  background: rgba(15, 23, 42, 0.88);
  backdrop-filter: blur(10px);
  border-bottom: 1px solid var(--border);
  position: sticky;
  top: 0;
  z-index: 25;
  padding: 12px 18px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  flex-wrap: wrap;
}
.mobile-brand {
  display: none;
  align-items: center;
  gap: 8px;
  font-weight: 800;
  font-size: 15.5px;
  text-decoration: none;
}
.staff-pill {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  background: var(--surface-2);
  border: 1px solid var(--border);
  padding: 6px 12px;
  border-radius: 99px;
  font-size: 12px;
  font-weight: 700;
}
.staff-pill a { color: var(--accent); text-decoration: none; }

.container { width: 100%; max-width: 1180px; margin: 0 auto; padding: 20px 18px 48px; }

.mobile-bottom-nav {
  display: none;
  position: fixed;
  inset-inline: 0;
  bottom: 0;
  z-index: 40;
  background: rgba(11, 18, 34, 0.96);
  backdrop-filter: blur(12px);
  border-top: 1px solid var(--border);
  padding: 6px 4px calc(6px + env(safe-area-inset-bottom, 0px));
  grid-template-columns: repeat(5, 1fr);
  gap: 2px;
}
.mobile-bottom-nav a {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 2px;
  padding: 6px 2px;
  border-radius: 10px;
  text-decoration: none;
  color: var(--muted);
  font-size: 11px;
  font-weight: 700;
}
.mobile-bottom-nav a.active { color: var(--accent); background: rgba(56, 189, 248, 0.14); }
.mobile-bottom-nav .m-ico { font-size: 17px; line-height: 1.1; }

.hero {
  background: linear-gradient(135deg, rgba(244, 63, 94, 0.16), rgba(56, 189, 248, 0.10) 60%, var(--surface));
  border: 1px solid rgba(56, 189, 248, 0.28);
  border-radius: 18px;
  padding: 20px;
  margin-bottom: 18px;
}
.hero h1 { margin: 0 0 6px; font-size: 22px; }
.hero p { margin: 0; color: var(--muted); font-size: 13.5px; }

.kpis {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(185px, 1fr));
  gap: 12px;
  margin-bottom: 18px;
}
.kpi {
  background: var(--surface);
  border: 1px solid var(--border);
  border-top: 3px solid var(--c, var(--accent));
  border-radius: 14px;
  padding: 14px;
}
.kpi-label { font-size: 12px; color: var(--muted); font-weight: 600; }
.kpi-value { font-size: 24px; font-weight: 800; margin-top: 4px; color: var(--c, var(--fg)); }
.kpi-sub { font-size: 11.5px; color: var(--muted); margin-top: 2px; }

.grid-2 { display: grid; grid-template-columns: 1.55fr 1fr; gap: 18px; align-items: start; }
.grid-even { display: grid; grid-template-columns: repeat(2, 1fr); gap: 16px; }
.panel {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 16px;
  padding: 16px;
  margin-bottom: 16px;
}
.panel h2 { margin: 0 0 12px; font-size: 16px; }

.filter-bar { display: flex; gap: 8px; flex-wrap: wrap; align-items: center; margin-bottom: 12px; }
.filter-bar input { flex: 1; min-width: 170px; }
.chip {
  display: inline-block;
  padding: 6px 12px;
  border-radius: 99px;
  border: 1px solid var(--border);
  background: var(--surface-2);
  color: var(--muted);
  text-decoration: none;
  font-size: 12px;
  font-weight: 700;
}
.chip:hover { border-color: var(--accent); color: var(--fg); background: rgba(56, 189, 248, 0.16); }

.patient-card {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  padding: 13px;
  border-radius: 12px;
  background: var(--surface-2);
  border: 1px solid var(--border);
  margin-bottom: 10px;
  text-decoration: none;
  color: inherit;
}
.patient-card:hover { border-color: var(--accent); }
.patient-meta { font-size: 12.5px; color: var(--muted); margin-top: 2px; }

.badge {
  display: inline-block;
  padding: 3px 10px;
  border-radius: 99px;
  font-size: 11.5px;
  font-weight: 800;
  white-space: nowrap;
}
.badge-CRITICAL { background: rgba(244, 63, 94, 0.20); color: #fb7185; border: 1px solid rgba(244, 63, 94, 0.45); }
.badge-URGENT { background: rgba(245, 158, 11, 0.20); color: #fbbf24; border: 1px solid rgba(245, 158, 11, 0.45); }
.badge-STABLE { background: rgba(16, 185, 129, 0.20); color: #34d399; border: 1px solid rgba(16, 185, 129, 0.45); }

.table-wrap { width: 100%; overflow-x: auto; }
table.data-table { width: 100%; border-collapse: collapse; font-size: 13.5px; }
table.data-table th, table.data-table td {
  padding: 10px 12px;
  border-bottom: 1px solid var(--border);
  text-align: right;
  white-space: nowrap;
}
table.data-table th { color: var(--muted); font-size: 12px; }

.prog-row { margin-bottom: 12px; }
.prog-head { display: flex; justify-content: space-between; font-size: 12.5px; margin-bottom: 4px; }
.prog-track { height: 8px; background: #091122; border-radius: 99px; overflow: hidden; }
.prog-fill { height: 100%; background: linear-gradient(90deg, #38bdf8, #10b981); border-radius: 99px; }

label { display: block; font-size: 12.5px; color: var(--muted); margin: 10px 0 4px; font-weight: 600; }
input, select, textarea {
  width: 100%;
  padding: 10px 12px;
  border-radius: 10px;
  border: 1px solid var(--border);
  background: #091122;
  color: var(--fg);
  font-size: 14px;
}
.form-row { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; }
.form-row-2 { display: grid; grid-template-columns: repeat(2, 1fr); gap: 8px; }
button.btn, a.btn {
  display: inline-block;
  text-align: center;
  text-decoration: none;
  margin-top: 12px;
  padding: 11px 16px;
  border: none;
  border-radius: 10px;
  background: linear-gradient(90deg, #f43f5e, #fb7185);
  color: #fff;
  font-weight: 800;
  font-size: 14px;
  cursor: pointer;
}
.btn-full { width: 100%; }
.btn-secondary {
  background: var(--surface-2) !important;
  border: 1px solid var(--border) !important;
  color: var(--fg) !important;
}
.btn-accent { background: linear-gradient(90deg, #0284c7, #38bdf8) !important; }

code.sig {
  display: inline-block;
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
  font-size: 11px;
  color: var(--accent);
  background: rgba(56, 189, 248, 0.10);
  padding: 3px 8px;
  border-radius: 6px;
  word-break: break-all;
}
.flash {
  background: rgba(16, 185, 129, 0.14);
  border: 1px solid rgba(16, 185, 129, 0.45);
  color: #6ee7b7;
  padding: 10px 14px;
  border-radius: 10px;
  margin-bottom: 14px;
  font-weight: 700;
  font-size: 13.5px;
}
.empty-state {
  text-align: center;
  padding: 28px 16px;
  color: var(--muted);
  border: 1px dashed var(--border);
  border-radius: 12px;
}
.note-item {
  padding: 10px 12px;
  background: var(--surface-2);
  border-inline-start: 3px solid var(--accent);
  border-radius: 8px;
  margin-bottom: 8px;
  font-size: 13px;
}
.chart-box svg { width: 100%; height: auto; display: block; border-radius: 12px; }
footer { text-align: center; color: var(--muted); font-size: 12px; margin-top: 24px; }

@media (max-width: 960px) {
  .sidebar { display: none; }
  .mobile-brand { display: inline-flex; }
  .mobile-bottom-nav { display: grid; }
  .container { padding: 14px 12px 92px; }
  .grid-2, .grid-even { grid-template-columns: 1fr; }
  .hero { padding: 16px; }
  .hero h1 { font-size: 19px; }
  .kpis { grid-template-columns: repeat(2, 1fr); gap: 10px; }
  .kpi-value { font-size: 20px; }
  .patient-card { flex-direction: column; align-items: flex-start; }
  .form-row { grid-template-columns: 1fr; }
}
''';
