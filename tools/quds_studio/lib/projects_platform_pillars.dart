/// Flagship Interactive Showcase Projects inside Quds Studio for Pillars 2, 3, 4 & 5:
/// - Pillar 2: Super-App Mini-Apps & CodePush Live Patch Hub (`quds_superapp_codepush_hub`)
/// - Pillar 3: Sandboxed Plugin & Extensions Commerce Pipeline (`quds_plugin_commerce_engine`)
/// - Pillar 4: AI CodeAct & Self-Healing Skill Workbench (`quds_ai_codeact_workbench`)
/// - Pillar 5: Headless BI Report & Executive Analytics Studio (`quds_bi_report_studio`)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ---------------------------------------------------------------------------
// Pillar 2 Showcase: Super-App Mini-Apps & CodePush Live Patch Hub
// ---------------------------------------------------------------------------

QudsWorkspace buildSuperAppCodePushHubProject() {
  return QudsWorkspace(
    name: 'quds_superapp_codepush_hub',
    entryPoint: 'main.quds',
    files: {
      'assets/bundles.json': '''
{
  "offers_v1": {"version": "1.0.0", "discount": 15, "badge": "v1.0 المستقرة", "headline": "عروض الموسم القياسية"},
  "offers_v2": {"version": "2.0.0", "discount": 35, "badge": "v2.0 CodePush ⚡", "headline": "تحديث فوري: عروض VIP السريعة!"}
}
''',
      'ui/kit.quds': r'''
statItem(title: String, val: String, color: String) -> Map:
    return map:
        "label": title
        "value": val
        "color": color

tabItem(routeId: String, title: String, iconName: String, badgeText: String) -> Map:
    return map:
        "id": routeId
        "route": routeId
        "label": title
        "icon": iconName
        "badge": badgeText

rowBtn(btnId: String, title: String, color: String, primaryFlag: bool) -> Map:
    return map:
        "id": btnId
        "label": title
        "color": color
        "primary": primaryFlag
''',
      'miniapps/offers_screen.quds': r'''
use quds:viz as viz
use ^.ui.kit as ui

renderOffers(app: Object, cfg: Map, appliedCoupon: bool) -> bool:
    disc = cfg["discount"]
    app.hero(
        title: cfg["headline"],
        subtitle: "تطبيق مصغّر معزول (Mini-App) · خصم فعّال " + disc.toString() + "%",
        badge: cfg["badge"]
    )
    app.stats([
        ui.statItem("الإصدار الحي", cfg["version"], "#38BDF8"),
        ui.statItem("الخصم", disc.toString() + "%", "#10B981"),
        ui.statItem("العزل", "Sandbox ✓", "#A855F7")
    ])
    app.card(
        id: "deal_card_1",
        title: "حزمة Quds Pro السنوية",
        subtitle: "السعر بعد الخصم الفوري من حزمة CodePush",
        badge: "-" + disc.toString() + "%",
        icon: "bolt",
        color: "#F59E0B"
    )
    if appliedCoupon:
        app.alert("تم تفعيل الخصم الفوري على السلة بنجاح!", tone: "success")
    app.button(id: "btn_claim_offer", label: "تفعيل العرض الفوري", primary: true, color: "#10B981")
    app.button(id: "btn_go_codepush", label: "فتح لوحة تحديث CodePush ⚡", navTo: "codepush", primary: false)
    return true
''',
      'main.quds': r'''
use quds:viz as viz
use quds:assets as assets
use quds:audio as audio
use ui.kit as ui
use miniapps.offers_screen as offers

route = viz.route("hub")
ev = viz.event()

var activeVer = viz.state("activeVer", "v1")
var lastStatus = viz.state("lastStatus", "حزمة v1.0.0 موقّعة وسليمة (SHA verified)")
var couponClaimed = viz.state("couponClaimed", false)
var lastSeq = viz.state("lastSeq", 0)

if ev.seq > lastSeq:
    lastSeq = ev.seq
    viz.setState("lastSeq", lastSeq)
    if ev.id == "btn_push_v2":
        activeVer = "v2"
        lastStatus = "تم نشر CodePush v2.0.0 حيًا بدون إعادة بناء المتجر!"
        viz.setState("activeVer", activeVer)
        viz.setState("lastStatus", lastStatus)
        audio.sfx("levelup", volume: 0.7)
    else if ev.id == "btn_rollback_v1":
        activeVer = "v1"
        lastStatus = "تم التراجع الآمن (Rollback) إلى v1.0.0 خلال 0.8ms"
        viz.setState("activeVer", activeVer)
        viz.setState("lastStatus", lastStatus)
        audio.sfx("click", volume: 0.6)
    else if ev.id == "btn_sim_broken":
        lastStatus = "تم رفض الحزمة الفاسدة v3.0 وتفعيل الاسترجاع التلقائي ✓"
        viz.setState("lastStatus", lastStatus)
        audio.sfx("alarm", volume: 0.6)
    else if ev.id == "btn_claim_offer":
        couponClaimed = true
        viz.setState("couponClaimed", true)
        audio.sfx("success", volume: 0.7)
    else:
        audio.sfx("click", volume: 0.45)

bundles = assets.readJson("assets/bundles.json")
var cfg = bundles["offers_v2"]
if activeVer == "v1":
    cfg = bundles["offers_v1"]

tabs = [
    ui.tabItem("hub", "البوابة", "home", ""),
    ui.tabItem("offers", "العروض", "store", activeVer),
    ui.tabItem("codepush", "CodePush", "rocket", ""),
    ui.tabItem("security", "الصلاحيات", "shield", "")
]

app = viz.app(
    title: "بوابة قدس Super-App · CodePush",
    route: route,
    accent: "#38BDF8",
    tabs: tabs
)

if route == "offers":
    offers.renderOffers(app, cfg, couponClaimed)
else if route == "codepush":
    app.hero(
        title: "إدارة التحديثات الحية (CodePush)",
        subtitle: "تحديث شاشات ومنطق التطبيقات المصغّرة دون انتظار المتجر",
        badge: cfg["version"]
    )
    app.alert(lastStatus, tone: "info")
    app.rowButtons([
        ui.rowBtn("btn_push_v2", "نشر v2.0 ⚡", "#10B981", true),
        ui.rowBtn("btn_rollback_v1", "تراجع v1.0", "#38BDF8", false)
    ])
    app.button(id: "btn_sim_broken", label: "اختبار رفض حزمة تالفة (Rollback تلقائي)", color: "#F43F5E", primary: false)
    app.button(id: "btn_preview_offers", label: "معاينة تطبيق العروض الآن", navTo: "offers", primary: true)
else if route == "security":
    app.hero(
        title: "عزل الصلاحيات والتحقق من السلامة",
        subtitle: "كل تطبيق مصغّر يعمل داخل Sandbox محكوم بملف Manifest",
        badge: "Verified ✓"
    )
    app.card(
        id: "sec_1",
        title: "التوقيع الرقمي للحزمة (Integrity Hash)",
        subtitle: "يُرفض أي تعديل غير مصرح به تلقائيًا قبل التنفيذ",
        badge: "FNV-128 ✓",
        icon: "shield",
        color: "#10B981"
    )
    app.card(
        id: "sec_2",
        title: "الصلاحيات الممنوحة: viz · assets · host:store",
        subtitle: "أي محاولة لاستدعاء مكتبة غير مصرح بها تُمنع فورًا",
        badge: "Scoped",
        icon: "bolt",
        color: "#38BDF8"
    )
else:
    app.hero(
        title: "منصة التطبيقات المصغرة (Super-App)",
        subtitle: "تعمل 100% بمفسّر قُدس مع عزل صلاحيات وتحديثات CodePush فورية",
        badge: "SDUI"
    )
    app.stats([
        ui.statItem("تطبيقات مصغرة", "2", "#38BDF8"),
        ui.statItem("النسخة الحية", cfg["version"], "#10B981"),
        ui.statItem("الحماية", "Signed ✓", "#F59E0B")
    ])
    app.card(
        id: "card_open_offers",
        title: "تطبيق العروض الفورية (Mini-App)",
        subtitle: "الإصدار الحالي: " + cfg["version"] + " · خصم " + cfg["discount"].toString() + "%",
        badge: activeVer,
        icon: "store",
        color: "#38BDF8",
        navTo: "offers"
    )
    app.card(
        id: "card_open_codepush",
        title: "وحدة تحكم CodePush & Rollback",
        subtitle: "انشر تحديثًا حيًا أو اختبر العزل والاسترجاع الفوري",
        badge: "OTA",
        icon: "rocket",
        color: "#10B981",
        navTo: "codepush"
    )

app.render()
''',
    },
  );
}

// ---------------------------------------------------------------------------
// Pillar 3 Showcase: Sandboxed Plugin & Extensions Commerce Engine
// ---------------------------------------------------------------------------

QudsWorkspace buildPluginCommerceEngineProject() {
  return QudsWorkspace(
    name: 'quds_plugin_commerce_engine',
    entryPoint: 'main.quds',
    files: {
      'assets/order_config.json': '''
{"regions": {"SA": 0.15, "EU": 0.20, "US": 0.08}, "vipRate": 0.12}
''',
      'plugins/vip_discount.quds': r'''
onPrice(amount: double, isVip: bool, vipRate: double) -> double:
    if isVip:
        return amount * (1.0 - vipRate)
    return amount
''',
      'plugins/regional_tax.quds': r'''
onTax(amount: double, rate: double) -> double:
    return amount * (1.0 + rate)
''',
      'plugins/fraud_guard.quds': r'''
onAudit(amount: double, simulateFault: bool) -> String:
    if simulateFault:
        return "CIRCUIT_OPEN (عزل خلل الإضافة دون تعطيل المتجر!)"
    if amount > 5000.0:
        return "REVIEW_FLAGGED (تتطلب موافقة مدير)"
    return "APPROVED ✓ (اجتازت فحص المخاطر)"
''',
      'main.quds': r'''
use quds:assets as assets
use quds:viz as viz
use plugins.vip_discount as pVip
use plugins.regional_tax as pTax
use plugins.fraud_guard as pFraud

baseAmount = viz.slider("amount", min: 200.0, max: 6000.0, value: 1800.0, label: "قيمة الطلب ($)")
region = viz.select("region", ["SA", "EU", "US"], value: "SA", label: "المنطقة الضريبية")
isVip = viz.toggle("vip", value: true, label: "إضافة خصم VIP")
enableTax = viz.toggle("tax", value: true, label: "إضافة الضريبة الإقليمية")
simFault = viz.toggle("fault", value: false, label: "محاكاة خلل إضافة (Circuit Breaker)")

cfg = assets.readJson("assets/order_config.json")
regions = cfg["regions"]
taxRate = regions[region]
vipRate = cfg["vipRate"]

afterVip = pVip.onPrice(baseAmount, isVip, vipRate)
var afterTax = afterVip
if enableTax:
    afterTax = pTax.onTax(afterVip, taxRate)
auditVerdict = pFraud.onAudit(afterTax, simFault)

c = viz.chart(
    title: "مسار معالجة الإضافات المتعاقب (Waterfall Plugin Pipeline)",
    subtitle: "تحوّل قيمة الطلب عبر 3 إضافات معزولة بالصلاحيات",
    theme: "midnight",
    interactive: true,
    animate: true,
    animateMs: 1100
)
c.axes(xLabel: "مرحلة الإضافة", yLabel: "المبلغ ($)")
c.bar(
    ["الأساسي", "بعد VIP", "بعد الضريبة"],
    [baseAmount, afterVip, afterTax],
    name: "خط الإضافات",
    colors: ["#38BDF8", "#10B981", "#8B5CF6"],
    showValues: true,
    radius: 9.0
)
c.render()

summary = map:
    "المبلغ الأساسي": baseAmount
    "بعد إضافة VIP": afterVip
    "الإجمالي النهائي": afterTax
    "حكم إضافة الحماية": auditVerdict

viz.form(summary, title: "ملخص نظام الإضافات (Plugin Host)")
''',
    },
  );
}

// ---------------------------------------------------------------------------
// Pillar 4 Showcase: AI CodeAct & Self-Healing Skill Workbench
// ---------------------------------------------------------------------------

QudsWorkspace buildAiCodeActWorkbenchProject() {
  return QudsWorkspace(
    name: 'quds_ai_codeact_workbench',
    entryPoint: 'main.quds',
    files: {
      'assets/telemetry_stream.json': '''
{"readings": [42.0, 44.5, 43.2, 46.1, 45.0, 89.4, 47.2, 46.8, 94.1, 48.0, 47.5, 49.1]}
''',
      'skills/compound_interest.quds': r'''
forecastSeries(principal: double, rate: double, years: int) -> List:
    out = []
    var acc = principal
    var i = 0
    while i <= years:
        out.add(acc)
        acc = acc * (1.0 + rate)
        i = i + 1
    return out
''',
      'skills/anomaly_detector.quds': r'''
detectSpikes(values: List, threshold: double) -> List:
    spikes = []
    var i = 0
    while i < values.length:
        if values[i] > threshold:
            spikes.add(values[i])
        else:
            spikes.add(0.0)
        i = i + 1
    return spikes
''',
      'main.quds': r'''
use quds:assets as assets
use quds:viz as viz
use skills.compound_interest as finSkill
use skills.anomaly_detector as aiSkill

scenario = viz.select("scenario", ["مهارة النمو المركّب", "كشف الشذوذ الحيّ", "اختبار صد Prompt-Injection"], value: "مهارة النمو المركّب", label: "سيناريو الوكيل")
ratePct = viz.slider("rate", min: 4.0, max: 22.0, value: 12.0, label: "نسبة العائد السنوي %")
thresh = viz.slider("thresh", min: 55.0, max: 90.0, value: 70.0, label: "عتبة الشذوذ")

if scenario == "كشف الشذوذ الحيّ":
    data = assets.readJson("assets/telemetry_stream.json")
    readings = data["readings"]
    spikes = aiSkill.detectSpikes(readings, thresh)
    xs = [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0]
    c = viz.chart(
        title: "مهارة AI: كشف القفزات الشاذة داخل Sandbox",
        subtitle: "skills.anomaly_detector · دقة رياضية 100% بدون هلوسة",
        theme: "neon",
        interactive: true,
        animate: true
    )
    c.axes(xLabel: "العينة", yLabel: "القراءة")
    c.area(xs, readings, name: "الإشارة", color: "#38BDF8", opacity: 0.25)
    c.bar(xs, spikes, name: "الشذوذ المكتشف", color: "#F43F5E", showValues: true)
    c.hline(thresh, text: "عتبة الإنذار", color: "#F59E0B")
    c.render()
else if scenario == "اختبار صد Prompt-Injection":
    guardEntries = map:
        "الهجوم المحاكى": "use host:secrets; secrets.dumpKeys()"
        "الفحص الاستباقي (Pre-Scan)": "BLOCKED ⛔ (Disallowed library host:secrets)"
        "الأدوات ذات الأثر الجانبي": "تتطلب موافقة صريحة (Approval Guard ✓)"
        "حالة النظام": "معزول وآمن 100%"
    viz.form(guardEntries, title: "تقرير الحماية الاستباقية للوكيل (AI Safety Guard)")
else:
    ys = finSkill.forecastSeries(10000.0, ratePct / 100.0, 8)
    xs = [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
    c = viz.chart(
        title: "توقع العائد المركّب بمهارة AI موثّقة (CodeAct)",
        subtitle: "تم التحقق من المهارة تلقائيًا (2/2 اختبارات ناجحة) قبل تفعيلها",
        theme: "midnight",
        interactive: true,
        animate: true
    )
    c.axes(xLabel: "السنة", yLabel: "القيمة ($)")
    c.area(xs, ys, name: "نمو المحفظة", color: "#10B981", secondaryColor: "#38BDF8", width: 2.8, marker: "circle")
    c.callout(8.0, ys[8], "الناتج النهائي", color: "#F59E0B")
    c.render()
    auditEntries = map:
        "المهارة المستخدمة": "skills.compound_interest v1 (Verified ✓)"
        "رأس المال": "$10,000"
        "القيمة بعد 8 سنوات": ys[8]
        "وضع التنفيذ": "strictSandbox (Pure Dart)"
    viz.form(auditEntries, title: "سجل تدقيق الوكيل (CodeAct Audit Trail)")
''',
    },
  );
}

// ---------------------------------------------------------------------------
// Pillar 5 Showcase: Headless BI Report & Executive Analytics Studio
// ---------------------------------------------------------------------------

QudsWorkspace buildBiReportStudioProject() {
  return QudsWorkspace(
    name: 'quds_bi_report_studio',
    entryPoint: 'main.quds',
    files: {
      'assets/branches.json': '''
{
  "القدس": [54.0, 68.0, 82.0, 104.0],
  "الرياض": [78.0, 92.0, 110.0, 134.0],
  "عمّان": [41.0, 53.0, 66.0, 81.0],
  "القاهرة": [62.0, 74.0, 91.0, 115.0]
}
''',
      'modules/analytics.quds': r'''
sumList(xs: List) -> double:
    var s = 0.0
    var i = 0
    while i < xs.length:
        s = s + xs[i]
        i = i + 1
    return s

growthPct(xs: List) -> double:
    first = xs[0]
    last = xs[xs.length - 1]
    return ((last - first) / first) * 100.0
''',
      'main.quds': r'''
use quds:assets as assets
use quds:math as math
use quds:viz as viz
use modules.analytics as an

branch = viz.select("branch", ["القدس", "الرياض", "عمّان", "القاهرة"], value: "القدس", label: "الفرع")
theme = viz.select("theme", ["paper", "midnight", "ocean", "light"], value: "paper", label: "قالب التقرير")
staticPrint = viz.toggle("staticPrint", value: true, label: "نسخة طباعة صماء (Static)")

allData = assets.readJson("assets/branches.json")
sales = allData[branch]
total = an.sumList(sales)
growth = an.growthPct(sales)

c = viz.chart(
    title: "التقرير التنفيذي — فرع " + branch,
    subtitle: "جاهز للتصدير كـ SVG و HTML للطباعة على السيرفر بدون Flutter",
    theme: theme,
    interactive: not staticPrint,
    animate: not staticPrint
)
c.axes(xLabel: "الربع المالي", yLabel: "المبيعات (ألف $)")
c.bar(["Q1", "Q2", "Q3", "Q4"], sales, name: "مبيعات " + branch, color: "#2563EB", secondaryColor: "#38BDF8", showValues: true, radius: 8.0)
c.line([0, 1, 2, 3], sales, name: "منحنى النمو", color: "#F59E0B", smooth: true, marker: "circle")
c.render()

demandSurface(x: double, y: double) -> double:
    return (total / 300.0) * math.cos(x * 0.7) * math.cos(y * 0.7)

c3 = viz.chart3d(
    title: "نموذج توزيع الطلب ثلاثي الأبعاد — " + branch,
    theme: theme,
    colorMap: "viridis",
    interactive: not staticPrint,
    animate: false
)
c3.surface(demandSurface, xMin: -2.2, xMax: 2.2, yMin: -2.2, yMax: 2.2, steps: 14)
c3.render()

viz.table(
    ["الربع", "الإيراد (ألف $)", "الحالة"],
    [
        ["Q1", sales[0], "محقق"],
        ["Q2", sales[1], "محقق"],
        ["Q3", sales[2], "محقق"],
        ["Q4", sales[3], "ذروة"]
    ],
    title: "جدول الأرباع المالية — " + branch
)

kpiEntries = map:
    "الفرع": branch
    "إجمالي الإيراد (ألف $)": total
    "نمو Q1→Q4 (%)": growth
    "التصدير المتاح": "HTML5 + SVG 2D/3D + Markdown + JSON"

viz.form(kpiEntries, title: "مؤشرات الأداء الرئيسية (BI KPIs)")
''',
    },
  );
}

final List<StudioProjectTemplate> platformPillarsProjectTemplates = [
  StudioProjectTemplate(
    id: 'quds_superapp_codepush_hub',
    nameAr: '🚀 بوابة Super-App و CodePush',
    nameEn: '🚀 Super-App & CodePush Hub',
    subtitleAr: 'البند 2: تطبيقات مصغرة + تحديث حي فوري + Rollback تلقائي',
    subtitleEn: 'Pillar 2: Sandboxed Mini-Apps, Live CodePush & Rollback',
    icon: Icons.rocket_launch_rounded,
    accentColor: const Color(0xFF0EA5E9),
    builder: buildSuperAppCodePushHubProject,
  ),
  StudioProjectTemplate(
    id: 'quds_plugin_commerce_engine',
    nameAr: '🧩 محرك إضافات التجارة (Plugins)',
    nameEn: '🧩 Plugin Commerce Engine',
    subtitleAr: 'البند 3: خط إضافات Waterfall + عزل الأعطال Circuit Breaker',
    subtitleEn:
        'Pillar 3: Waterfall Plugin Pipeline & Circuit Breaker Isolation',
    icon: Icons.extension_rounded,
    accentColor: const Color(0xFF8B5CF6),
    builder: buildPluginCommerceEngineProject,
  ),
  StudioProjectTemplate(
    id: 'quds_ai_codeact_workbench',
    nameAr: '🤖 مختبر AI CodeAct والمهارات',
    nameEn: '🤖 AI CodeAct & Skills Lab',
    subtitleAr: 'البند 4: تنفيذ كود AI آمن + مهارات موثقة + صد الحقن',
    subtitleEn:
        'Pillar 4: Audited AI Sandbox, Verified Skills & Injection Guard',
    icon: Icons.psychology_rounded,
    accentColor: const Color(0xFF10B981),
    builder: buildAiCodeActWorkbenchProject,
  ),
  StudioProjectTemplate(
    id: 'quds_bi_report_studio',
    nameAr: '📑 استوديو تقارير BI (HTML/SVG)',
    nameEn: '📑 Headless BI Report Studio',
    subtitleAr: 'البند 5: تقارير تنفيذية 2D+3D + جداول + تصدير صامت للطباعة',
    subtitleEn:
        'Pillar 5: Executive 2D+3D BI Reports with Print-Ready SVG/HTML',
    icon: Icons.summarize_rounded,
    accentColor: const Color(0xFFF59E0B),
    builder: buildBiReportStudioProject,
  ),
];
