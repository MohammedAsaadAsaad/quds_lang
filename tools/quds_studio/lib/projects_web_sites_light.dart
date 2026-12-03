/// Two Additional Light-Themed, Live-Interactive Quds Web Websites:
/// 1. **Twitter Bootstrap 5.3 Light Corporate & SaaS Portal** (`quds_web_bootstrap_portal`)
///    - Classic bright Twitter Bootstrap 5 RTL theme (`#f8f9fa` / `#ffffff` / `#0d6efd`)
///    - Loads Bootstrap 5.3.3 RTL CDN + full offline local Bootstrap fallback CSS/JS
///    - Full-stack Quds Web SSR + live project management + pricing + contact tickets + JSON API
/// 2. **WhatsApp Web Simulator** (`quds_web_whatsapp`)
///    - Authentic WhatsApp Web look & feel (`#00a884` banner, `#ffffff` sidebar,
///      `#efeae2` doodle wallpaper, `#d9fdd3` outgoing & `#ffffff` incoming bubbles,
///      blue double checkmarks, unread green badges, typing indicator, voice notes,
///      emoji/attachment trays, simulated voice/video call overlay, Light/Dark toggle)
///    - Full-stack Quds Web backend with persistent `host:store` conversations,
///      smart contextual Arabic auto-replies, new-chat creation, and REST JSON API
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

String _buildLightSiteEntryQuds(String title) => '''
use quds:assets as assets
use quds:viz as viz

cfg = assets.readJson("assets/site_routes.json")
routes = cfg["routes"]

print("🌐 " + cfg["title"])
print("⚙️ المحرك: Quds Web Local Server")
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
// 1. Twitter Bootstrap 5.3 Light Corporate & SaaS Portal
// ============================================================================

const String _bootstrapLocalCss = r'''
/* Offline-first Twitter Bootstrap 5.3 RTL compatible light theme + polish */
:root {
  --bs-blue: #0d6efd;
  --bs-indigo: #6610f2;
  --bs-purple: #6f42c1;
  --bs-green: #198754;
  --bs-teal: #20c997;
  --bs-cyan: #0dcaf0;
  --bs-yellow: #ffc107;
  --bs-red: #dc3545;
  --bs-gray-100: #f8f9fa;
  --bs-gray-200: #e9ecef;
  --bs-gray-300: #dee2e6;
  --bs-gray-600: #6c757d;
  --bs-gray-900: #212529;
  --bs-primary: #0d6efd;
  --bs-secondary: #6c757d;
  --bs-success: #198754;
  --bs-info: #0dcaf0;
  --bs-warning: #ffc107;
  --bs-danger: #dc3545;
  --bs-light: #f8f9fa;
  --bs-body-bg: #f8f9fa;
  --bs-body-color: #212529;
  --bs-border-color: #dee2e6;
  --bs-border-radius: 0.5rem;
}
*, *::before, *::after { box-sizing: border-box; }
body {
  margin: 0;
  font-family: system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Tahoma, Arial, sans-serif;
  font-size: 0.96rem;
  line-height: 1.6;
  color: var(--bs-body-color);
  background-color: var(--bs-body-bg);
}
a { color: var(--bs-primary); text-decoration: none; }
a:hover { text-decoration: underline; }
.container { width: 100%; max-width: 1140px; margin-inline: auto; padding-inline: 1rem; }
.navbar {
  position: sticky; top: 0; z-index: 1030;
  background: #ffffff;
  border-bottom: 1px solid var(--bs-border-color);
  padding: 0.72rem 0;
}
.navbar .container {
  display: flex; align-items: center; justify-content: space-between;
  flex-wrap: wrap; gap: 0.75rem;
}
.navbar-brand {
  display: inline-flex; align-items: center; gap: 0.6rem;
  font-weight: 800; font-size: 1.15rem; color: var(--bs-gray-900);
  text-decoration: none !important;
}
.bs-brand-badge {
  width: 34px; height: 34px; border-radius: 0.55rem;
  background: linear-gradient(135deg, #7952b3, #0d6efd);
  color: #ffffff; font-weight: 900; font-size: 1.05rem;
  display: inline-flex; align-items: center; justify-content: center;
  box-shadow: 0 3px 10px rgba(13, 110, 253, 0.25);
}
.navbar-nav {
  display: flex; align-items: center; gap: 0.35rem;
  list-style: none; margin: 0; padding: 0; flex-wrap: wrap;
}
.nav-link {
  display: inline-flex; align-items: center; gap: 0.35rem;
  padding: 0.45rem 0.85rem; border-radius: 0.45rem;
  color: #495057; font-weight: 600; font-size: 0.92rem;
  text-decoration: none !important; transition: background .15s, color .15s;
}
.nav-link:hover, .nav-link.active {
  background: rgba(13, 110, 253, 0.09); color: var(--bs-primary);
}
.row { display: flex; flex-wrap: wrap; margin-inline: -0.65rem; }
.row > * { padding-inline: 0.65rem; margin-bottom: 1.15rem; width: 100%; }
.g-3 { margin-inline: -0.5rem; }
.g-3 > * { padding-inline: 0.5rem; margin-bottom: 1rem; }
.g-4 { margin-inline: -0.75rem; }
.g-4 > * { padding-inline: 0.75rem; margin-bottom: 1.35rem; }
.col-6 { width: 50%; }
@media (min-width: 768px) {
  .col-md-4 { width: 33.3333%; }
  .col-md-6 { width: 50%; }
  .col-md-8 { width: 66.6667%; }
}
@media (min-width: 992px) {
  .col-lg-3 { width: 25%; }
  .col-lg-4 { width: 33.3333%; }
  .col-lg-5 { width: 41.6667%; }
  .col-lg-6 { width: 50%; }
  .col-lg-7 { width: 58.3333%; }
  .col-lg-8 { width: 66.6667%; }
}
.card {
  background: #ffffff;
  border: 1px solid var(--bs-border-color);
  border-radius: 0.75rem;
  overflow: hidden;
  display: flex; flex-direction: column;
}
.card.border-primary { border: 2px solid var(--bs-primary) !important; }
.card-header {
  background: #f8f9fa; border-bottom: 1px solid var(--bs-border-color);
  padding: 0.85rem 1.15rem; font-weight: 700;
}
.card-body { padding: 1.2rem; flex: 1 1 auto; }
.card-footer {
  background: #f8f9fa; border-top: 1px solid var(--bs-border-color);
  padding: 0.85rem 1.15rem;
}
.h-100 { height: 100%; }
.shadow-sm { box-shadow: 0 0.125rem 0.35rem rgba(33, 37, 41, 0.06) !important; }
.shadow { box-shadow: 0 0.5rem 1.25rem rgba(13, 110, 253, 0.12) !important; }
.bg-white { background-color: #ffffff !important; }
.bg-light { background-color: #f8f9fa !important; }
.bg-primary-subtle { background-color: #cfe2ff !important; color: #084298 !important; }
.bg-success-subtle { background-color: #d1e7dd !important; color: #0f5132 !important; }
.bg-warning-subtle { background-color: #fff3cd !important; color: #664d03 !important; }
.bg-info-subtle { background-color: #cff4fc !important; color: #055160 !important; }
.border { border: 1px solid var(--bs-border-color) !important; }
.border-top { border-top: 1px solid var(--bs-border-color) !important; }
.border-bottom { border-bottom: 1px solid var(--bs-border-color) !important; }
.rounded-3 { border-radius: 0.6rem !important; }
.rounded-4 { border-radius: 0.9rem !important; }
.rounded-pill { border-radius: 999px !important; }
.btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 0.4rem;
  font-weight: 600; font-size: 0.9rem; line-height: 1.4;
  padding: 0.48rem 0.95rem; border-radius: 0.45rem;
  border: 1px solid transparent; cursor: pointer;
  text-decoration: none !important; transition: all .15s ease;
  font-family: inherit;
}
.btn-lg { padding: 0.65rem 1.35rem; font-size: 1rem; border-radius: 0.55rem; }
.btn-sm { padding: 0.28rem 0.65rem; font-size: 0.8rem; border-radius: 0.35rem; }
.btn-primary { background: var(--bs-primary); border-color: var(--bs-primary); color: #ffffff !important; }
.btn-primary:hover { background: #0b5ed7; border-color: #0a58ca; }
.btn-success { background: var(--bs-success); border-color: var(--bs-success); color: #ffffff !important; }
.btn-success:hover { background: #157347; }
.btn-outline-primary { background: #ffffff; border-color: var(--bs-primary); color: var(--bs-primary) !important; }
.btn-outline-primary:hover { background: var(--bs-primary); color: #ffffff !important; }
.btn-outline-secondary { background: #ffffff; border-color: #ced4da; color: #495057 !important; }
.btn-outline-secondary:hover { background: #e9ecef; color: #212529 !important; }
.btn-outline-danger { background: #ffffff; border-color: #f1aeb5; color: var(--bs-danger) !important; }
.btn-outline-danger:hover { background: var(--bs-danger); color: #ffffff !important; }
.badge {
  display: inline-flex; align-items: center; gap: 0.25rem;
  padding: 0.3em 0.68em; font-size: 0.76rem; font-weight: 700;
  border-radius: 0.4rem; line-height: 1.1;
}
.text-bg-primary { background: var(--bs-primary); color: #ffffff; }
.text-bg-success { background: var(--bs-success); color: #ffffff; }
.text-bg-warning { background: var(--bs-warning); color: #212529; }
.text-bg-info { background: var(--bs-info); color: #055160; }
.text-bg-secondary { background: var(--bs-secondary); color: #ffffff; }
.text-bg-light { background: #e9ecef; color: #212529; }
.alert {
  padding: 0.85rem 1.1rem; border-radius: 0.6rem; margin-bottom: 1.15rem;
  border: 1px solid transparent; font-weight: 500;
  display: flex; align-items: center; justify-content: space-between; gap: 0.75rem;
}
.alert-success { background: #d1e7dd; border-color: #a3cfbb; color: #0a3622; }
.alert-info { background: #cff4fc; border-color: #9eeaf9; color: #055160; }
.progress {
  height: 0.62rem; background: #e9ecef; border-radius: 999px; overflow: hidden;
  display: flex;
}
.progress-bar {
  background: var(--bs-primary); color: #fff; font-size: 0.68rem;
  transition: width 0.35s ease;
}
.progress-bar.bg-success { background: var(--bs-success); }
.progress-bar.bg-warning { background: var(--bs-warning); }
.progress-bar.bg-info { background: var(--bs-info); }
.table-responsive { overflow-x: auto; }
.table { width: 100%; border-collapse: collapse; margin-bottom: 0; }
.table th, .table td {
  padding: 0.78rem 0.9rem; border-bottom: 1px solid var(--bs-border-color);
  text-align: right; vertical-align: middle; font-size: 0.9rem;
}
.table thead th {
  background: #f8f9fa; color: #495057; font-weight: 700; font-size: 0.83rem;
}
.table-hover tbody tr:hover { background: #f1f5ff; }
.table-bordered th, .table-bordered td { border: 1px solid var(--bs-border-color); }
.form-label { display: block; font-weight: 600; font-size: 0.86rem; margin-bottom: 0.35rem; color: #343a40; }
.form-control, .form-select {
  display: block; width: 100%; padding: 0.52rem 0.8rem;
  font-size: 0.93rem; font-family: inherit; color: #212529;
  background-color: #ffffff; border: 1px solid #ced4da; border-radius: 0.45rem;
  transition: border-color .15s, box-shadow .15s;
}
.form-control:focus, .form-select:focus {
  outline: none; border-color: #86b7fe;
  box-shadow: 0 0 0 0.22rem rgba(13, 110, 253, 0.2);
}
.input-group { display: flex; align-items: stretch; gap: 0.5rem; flex-wrap: wrap; }
.list-group { display: flex; flex-direction: column; border-radius: 0.6rem; overflow: hidden; border: 1px solid var(--bs-border-color); }
.list-group-item { padding: 0.85rem 1rem; background: #ffffff; border-bottom: 1px solid var(--bs-border-color); }
.list-group-item:last-child { border-bottom: 0; }
.nav-pills { display: flex; gap: 0.4rem; flex-wrap: wrap; list-style: none; padding: 0; margin: 0; }
.nav-pills .nav-link.active { background: var(--bs-primary); color: #ffffff !important; }
.breadcrumb { display: flex; gap: 0.45rem; list-style: none; padding: 0; margin: 0 0 1rem; font-size: 0.86rem; color: var(--bs-gray-600); }
.breadcrumb-item + .breadcrumb-item::before { content: "/"; margin-left: 0.45rem; color: #adb5bd; }
.accordion-item { background: #ffffff; border: 1px solid var(--bs-border-color); border-radius: 0.6rem; margin-bottom: 0.6rem; overflow: hidden; }
.accordion-button {
  width: 100%; text-align: right; background: #ffffff; border: 0;
  padding: 0.95rem 1.15rem; font-weight: 700; font-size: 0.95rem;
  color: #212529; cursor: pointer; display: flex; justify-content: space-between; align-items: center;
  font-family: inherit;
}
.accordion-button:not(.collapsed) { background: #e7f1ff; color: #0c63e4; }
.accordion-body { padding: 0.95rem 1.15rem; color: #495057; border-top: 1px solid var(--bs-border-color); }
.accordion-collapse:not(.show) { display: none; }
.d-flex { display: flex !important; }
.flex-wrap { flex-wrap: wrap !important; }
.align-items-center { align-items: center !important; }
.justify-content-between { justify-content: space-between !important; }
.gap-2 { gap: 0.5rem !important; }
.gap-3 { gap: 1rem !important; }
.text-muted { color: var(--bs-gray-600) !important; }
.text-primary { color: var(--bs-primary) !important; }
.text-success { color: var(--bs-success) !important; }
.text-center { text-align: center !important; }
.fw-bold { font-weight: 700 !important; }
.fw-semibold { font-weight: 600 !important; }
.small { font-size: 0.84rem !important; }
.mb-0 { margin-bottom: 0 !important; }
.mb-1 { margin-bottom: 0.25rem !important; }
.mb-2 { margin-bottom: 0.5rem !important; }
.mb-3 { margin-bottom: 1rem !important; }
.mb-4 { margin-bottom: 1.5rem !important; }
.mt-2 { margin-top: 0.5rem !important; }
.mt-3 { margin-top: 1rem !important; }
.mt-4 { margin-top: 1.5rem !important; }
.mt-5 { margin-top: 2.5rem !important; }
.py-4 { padding-block: 1.5rem !important; }
.p-3 { padding: 1rem !important; }
.p-4 { padding: 1.5rem !important; }
.w-100 { width: 100% !important; }

/* Custom Bootstrap Hero & Icon Polish */
.bs-hero {
  background: linear-gradient(135deg, #ffffff 0%, #f0f6ff 55%, #eef2ff 100%);
  border: 1px solid #d9e6ff;
  border-radius: 1rem;
  padding: 2rem 1.8rem;
}
.bs-icon-box {
  width: 48px; height: 48px; border-radius: 0.75rem;
  display: inline-flex; align-items: center; justify-content: center;
  font-size: 1.45rem; margin-bottom: 0.85rem;
}
.bs-kpi-value { font-size: 1.85rem; font-weight: 800; line-height: 1.15; }
.bs-price-big { font-size: 2.25rem; font-weight: 800; color: #212529; }
''';

const String _bootstrapLocalJs = r'''
// Lightweight offline-safe Bootstrap interactive fallback (Accordion + Alert dismiss)
document.addEventListener('click', function (ev) {
  var btn = ev.target.closest('[data-bs-toggle="collapse"]');
  if (btn && typeof window.bootstrap === 'undefined') {
    var sel = btn.getAttribute('data-bs-target');
    var panel = sel ? document.querySelector(sel) : null;
    if (panel) {
      var isOpen = panel.classList.contains('show');
      panel.classList.toggle('show', !isOpen);
      btn.classList.toggle('collapsed', isOpen);
    }
  }
  var closeBtn = ev.target.closest('[data-bs-dismiss="alert"]');
  if (closeBtn) {
    var alertBox = closeBtn.closest('.alert');
    if (alertBox) alertBox.remove();
  }
});
''';

QudsWorkspace buildQudsBootstrapPortalWebProject() => QudsWorkspace(
      name: 'quds_web_bootstrap_portal',
      packageName: 'quds_web_bootstrap_portal',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_bootstrap_portal
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=بوابة قُدس Bootstrap 5
QUDS_CACHE_VERSION=v1
QUDS_GZIP=true
''',
        'assets/site_routes.json': '''{
  "title": "بوابة أعمال Bootstrap 5 الفاتحة — Quds Bootstrap Portal",
  "routes": [
    {"method": "GET", "path": "/", "label": "الرئيسية /", "desc": "صفحة هبوط ولوحة مؤشرات Bootstrap 5 فاتحة"},
    {"method": "GET", "path": "/projects", "label": "المشاريع", "desc": "إدارة المشاريع وتحديث نسب الإنجاز"},
    {"method": "GET", "path": "/pricing", "label": "الخطط والأسعار", "desc": "بطاقات الأسعار وجدول المقارنة"},
    {"method": "GET", "path": "/contact", "label": "تواصل معنا", "desc": "نموذج التواصل وسجل التذاكر الحي"},
    {"method": "GET", "path": "/api/projects", "label": "API المشاريع", "desc": "واجهة REST JSON للمشاريع"},
    {"method": "POST", "path": "/projects/create", "label": "إضافة مشروع", "desc": "إنشاء مشروع جديد في host:store"},
    {"method": "POST", "path": "/projects/advance", "label": "تقدم المشروع", "desc": "زيادة نسبة الإنجاز +20%"},
    {"method": "POST", "path": "/contact/send", "label": "إرسال تذكرة", "desc": "حفظ رسالة تواصل جديدة"}
  ]
}
''',
        'public/css/bootstrap-local.css': _bootstrapLocalCss,
        'public/js/bootstrap-local.js': _bootstrapLocalJs,
        'lib/bootstrap_seed.quds': '''use host:store as db

ensureProjects() -> List:
    p1 = map:
        "id": 1
        "name": "بوابة الموارد البشرية السحابية"
        "client": "شركة الأفق للتقنية"
        "category": "تطبيقات ويب"
        "owner": "م. سارة الخطيب"
        "budget": 14500
        "progress": 80
        "status": "قيد التنفيذ"
    p2 = map:
        "id": 2
        "name": "نظام الفوترة والمحاسبة الفوري"
        "client": "مجموعة النخيل التجارية"
        "category": "أنظمة مالية"
        "owner": "م. طارق منصور"
        "budget": 22000
        "progress": 100
        "status": "مكتمل"
    p3 = map:
        "id": 3
        "name": "منصة المتاجر المتعددة RTL"
        "client": "دار القدس للبرمجيات"
        "category": "تجارة إلكترونية"
        "owner": "م. عمر الصالح"
        "budget": 18200
        "progress": 55
        "status": "قيد التنفيذ"
    p4 = map:
        "id": 4
        "name": "لوحة تحليلات المستودعات الذكية"
        "client": "شركة المسار اللوجستي"
        "category": "ذكاء أعمال"
        "owner": "م. ليلى الشامي"
        "budget": 9800
        "progress": 25
        "status": "تخطيط"
    return db.colSeed("bs_projects", [p1, p2, p3, p4])

ensureTickets() -> List:
    t1 = map:
        "id": 1
        "sender": "خالد عبد الرحمن"
        "email": "khaled@horizon.example"
        "topic": "طلب عرض سعر للمؤسسات"
        "message": "نرغب في نشر بوابة داخلية بـ Quds Web وBootstrap لـ 120 موظفاً."
        "status": "تم الاستلام"
    t2 = map:
        "id": 2
        "sender": "د. ندى الحسن"
        "email": "nada@clinic.example"
        "topic": "دعم فني وتكامل API"
        "message": "هل يمكن ربط واجهة JSON مع تطبيق الجوال مباشرة؟"
        "status": "قيد المراجعة"
    return db.colSeed("bs_tickets", [t1, t2])''',
        'app/_layout.qhtml': r'''---
use lib.bootstrap_seed as seed
appName = req.env("APP_NAME", "بوابة قُدس Bootstrap 5")
allProjects = seed.ensureProjects()
flashMsg = web.flash("notice", "")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/bootstrap-local.css') }}"/>
  <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.rtl.min.css"/>
</head>
<body class="bg-light text-dark">
  <nav class="navbar navbar-expand-lg navbar-light bg-white border-bottom shadow-sm sticky-top">
    <div class="container">
      <a class="navbar-brand" href="/">
        <span class="bs-brand-badge">B</span>
        <span>{{ appName }}</span>
      </a>
      <ul class="navbar-nav me-auto">
        <li><a class="nav-link" href="/">الرئيسية</a></li>
        <li>
          <a class="nav-link" href="/projects">
            المشاريع
            <span class="badge rounded-pill text-bg-primary">{{ allProjects.length }}</span>
          </a>
        </li>
        <li><a class="nav-link" href="/pricing">الخطط والأسعار</a></li>
        <li><a class="nav-link" href="/contact">تواصل معنا</a></li>
        <li><a class="nav-link" href="/api/projects">JSON API</a></li>
      </ul>
      <div class="d-flex gap-2">
        <a class="btn btn-primary btn-sm" href="/projects#new-project">+ مشروع جديد</a>
      </div>
    </div>
  </nav>

  <main class="container py-4">
    {% if flashMsg != "" %}
      <div class="alert alert-success alert-dismissible fade show shadow-sm" role="alert">
        <span>✅ {{ flashMsg }}</span>
        <button type="button" class="btn btn-sm btn-outline-secondary" data-bs-dismiss="alert" aria-label="إغلاق">✕</button>
      </div>
    {% endif %}
    {% slot %}
  </main>

  <footer class="bg-white border-top mt-5 py-4">
    <div class="container d-flex flex-wrap justify-content-between align-items-center gap-2 text-muted small">
      <div>
        <strong class="text-dark">بوابة قُدس Bootstrap 5</strong> · ثيم فاتح رسمي مدعوم بـ Twitter Bootstrap RTL + Quds Web
      </div>
      <div class="d-flex gap-3">
        <a href="/" class="text-muted">الرئيسية</a>
        <a href="/projects" class="text-muted">المشاريع</a>
        <a href="/pricing" class="text-muted">الأسعار</a>
        <a href="/contact" class="text-muted">الدعم</a>
      </div>
    </div>
  </footer>

  <script src="{{ web.asset('/js/bootstrap-local.js') }}"></script>
  <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js" defer></script>
</body>
</html>
''',
        'app/index.qhtml': r'''---
use lib.bootstrap_seed as seed
projects = seed.ensureProjects()
tickets = seed.ensureTickets()
var doneCount = 0
var activeCount = 0
var sumProg = 0
for p in projects:
    sumProg = sumProg + p["progress"]
    if p["progress"] >= 100:
        doneCount = doneCount + 1
    else:
        activeCount = activeCount + 1
var avgProg = 0
if projects.length > 0:
    avgProg = (sumProg / projects.length) to int
---
<section class="bs-hero shadow-sm mb-4">
  <div class="row align-items-center">
    <div class="col-lg-7">
      <div class="d-flex flex-wrap gap-2 mb-3">
        <span class="badge rounded-pill bg-primary-subtle">Bootstrap 5.3 RTL</span>
        <span class="badge rounded-pill bg-success-subtle">ثيم نهاري فاتح</span>
        <span class="badge rounded-pill bg-info-subtle">Quds Web SSR</span>
      </div>
      <h1 class="fw-bold mb-2" style="font-size:2rem;color:#0f172a">
        منصة أعمال احترافية بتصميم Twitter Bootstrap الفاتح
      </h1>
      <p class="text-muted mb-4" style="font-size:1.02rem">
        مثال متكامل يجمع أناقة مكتبة Bootstrap 5 الفاتحة مع قوة خادم Quds Web المحلي:
        لوحة مشاريع حية، أشرطة تقدم، جدول بيانات تفاعلي، بطاقات أسعار، ونظام تذاكر دعم فني يعمل بدون إنترنت أو معه.
      </p>
      <div class="d-flex flex-wrap gap-2">
        <a href="/projects" class="btn btn-primary btn-lg">🚀 استعراض المشاريع</a>
        <a href="/pricing" class="btn btn-outline-primary btn-lg">💎 الخطط والأسعار</a>
        <a href="/contact" class="btn btn-outline-secondary btn-lg">✉️ تواصل معنا</a>
      </div>
    </div>
    <div class="col-lg-5">
      <div class="card border shadow-sm">
        <div class="card-header d-flex justify-content-between align-items-center">
          <span>📊 ملخص الأداء الحي</span>
          <span class="badge text-bg-success">متصل ●</span>
        </div>
        <div class="card-body">
          <div class="d-flex justify-content-between mb-1 small">
            <span class="fw-semibold">متوسط إنجاز المشاريع</span>
            <span class="fw-bold text-primary">{{ avgProg }}%</span>
          </div>
          <div class="progress mb-3">
            <div class="progress-bar" style="width: {{ avgProg }}%"></div>
          </div>
          <div class="row g-3">
            <div class="col-6">
              <div class="p-3 bg-light rounded-3 border">
                <div class="small text-muted">المشاريع الجارية</div>
                <div class="bs-kpi-value text-primary">{{ activeCount }}</div>
              </div>
            </div>
            <div class="col-6">
              <div class="p-3 bg-light rounded-3 border">
                <div class="small text-muted">المشاريع المكتملة</div>
                <div class="bs-kpi-value text-success">{{ doneCount }}</div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</section>

<div class="row g-3 mb-4">
  <div class="col-6 col-lg-3">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="small text-muted mb-1">إجمالي المشاريع</div>
        <div class="bs-kpi-value text-primary">{{ projects.length }}</div>
        <span class="badge bg-primary-subtle mt-2">مُحدّث فورياً</span>
      </div>
    </div>
  </div>
  <div class="col-6 col-lg-3">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="small text-muted mb-1">مشاريع مكتملة</div>
        <div class="bs-kpi-value text-success">{{ doneCount }}</div>
        <span class="badge bg-success-subtle mt-2">جودة 100%</span>
      </div>
    </div>
  </div>
  <div class="col-6 col-lg-3">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="small text-muted mb-1">متوسط الإنجاز</div>
        <div class="bs-kpi-value" style="color:#6610f2">{{ avgProg }}%</div>
        <span class="badge bg-info-subtle mt-2">أداء ممتاز</span>
      </div>
    </div>
  </div>
  <div class="col-6 col-lg-3">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="small text-muted mb-1">تذاكر التواصل</div>
        <div class="bs-kpi-value" style="color:#d97706">{{ tickets.length }}</div>
        <span class="badge bg-warning-subtle mt-2">بانتظار الرد</span>
      </div>
    </div>
  </div>
</div>

<div class="row g-4 mb-4">
  <div class="col-md-4">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="bs-icon-box bg-primary-subtle">🎨</div>
        <h3 class="fw-bold mb-2" style="font-size:1.1rem">تصميم Bootstrap 5 فاتح ونقي</h3>
        <p class="text-muted mb-0">
          ألوان نهارية مريحة للعين (`#f8f9fa` و`#ffffff` والأزرق الكلاسيكي `#0d6efd`) مع دعم كامل للغة العربية RTL.
        </p>
      </div>
    </div>
  </div>
  <div class="col-md-4">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="bs-icon-box bg-success-subtle">⚡</div>
        <h3 class="fw-bold mb-2" style="font-size:1.1rem">يعمل أونلاين وأوفلاين بسلاسة</h3>
        <p class="text-muted mb-0">
          يُحمّل Bootstrap 5.3 RTL الرسمي من CDN ويضم ملف CSS محلي بديل كامل ليظهر بنفس الدقة حتى بدون اتصال بالإنترنت.
        </p>
      </div>
    </div>
  </div>
  <div class="col-md-4">
    <div class="card shadow-sm h-100">
      <div class="card-body">
        <div class="bs-icon-box bg-info-subtle">🧩</div>
        <h3 class="fw-bold mb-2" style="font-size:1.1rem">خلفية Quds Web وREST API</h3>
        <p class="text-muted mb-0">
          إضافة مشاريع، تحديث نسب الإنجاز، حفظ التذاكر في `host:store`، وواجهات JSON جاهزة من نفس الخادم.
        </p>
      </div>
    </div>
  </div>
</div>

<div class="card shadow-sm mb-4">
  <div class="card-header d-flex justify-content-between align-items-center flex-wrap gap-2">
    <span>📋 المشاريع النشطة</span>
    <a href="/projects" class="btn btn-outline-primary btn-sm">إدارة كل المشاريع ←</a>
  </div>
  <div class="table-responsive">
    <table class="table table-hover align-middle mb-0">
      <thead>
        <tr>
          <th>المشروع</th>
          <th>العميل</th>
          <th>التصنيف</th>
          <th style="min-width:170px">التقدم</th>
          <th>الحالة</th>
          <th>إجراء سريع</th>
        </tr>
      </thead>
      <tbody>
        {% for p in projects %}
          <tr>
            <td>
              <div class="fw-bold">{{ p["name"] }}</div>
              <div class="small text-muted">{{ p["owner"] }}</div>
            </td>
            <td>{{ p["client"] }}</td>
            <td><span class="badge text-bg-light border">{{ p["category"] }}</span></td>
            <td>
              <div class="d-flex justify-content-between small mb-1">
                <span>الإنجاز</span>
                <strong>{{ p["progress"] }}%</strong>
              </div>
              <div class="progress">
                {% if p["progress"] >= 100 %}
                  <div class="progress-bar bg-success" style="width: 100%"></div>
                {% else %}
                  <div class="progress-bar" style="width: {{ p['progress'] }}%"></div>
                {% endif %}
              </div>
            </td>
            <td>
              {% if p["status"] == "مكتمل" %}
                <span class="badge rounded-pill text-bg-success">مكتمل ✓</span>
              {% else %}
                {% if p["status"] == "تخطيط" %}
                  <span class="badge rounded-pill text-bg-warning">تخطيط</span>
                {% else %}
                  <span class="badge rounded-pill text-bg-primary">قيد التنفيذ</span>
                {% endif %}
              {% endif %}
            </td>
            <td>
              {% if p["progress"] < 100 %}
                <form method="POST" action="/projects/advance" style="margin:0">
                  <input type="hidden" name="id" value="{{ p['id'] }}"/>
                  <input type="hidden" name="back" value="/"/>
                  <button class="btn btn-outline-primary btn-sm" type="submit">+20% تقدم</button>
                </form>
              {% else %}
                <span class="text-success small fw-bold">تم التسليم</span>
              {% endif %}
            </td>
          </tr>
        {% endfor %}
      </tbody>
    </table>
  </div>
</div>

<div class="card shadow-sm">
  <div class="card-header">❓ الأسئلة الشائعة (Bootstrap Accordion)</div>
  <div class="card-body">
    <div class="accordion" id="faqAccordion">
      <div class="accordion-item">
        <button class="accordion-button" type="button" data-bs-toggle="collapse" data-bs-target="#faq1">
          <span>هل يمكن استخدام Bootstrap 5 مباشرة داخل قوالب .qhtml؟</span>
          <span>▾</span>
        </button>
        <div id="faq1" class="accordion-collapse show">
          <div class="accordion-body">
            نعم! قوالب <code>.qhtml</code> تُنتج HTML5 معيارياً بالكامل، ويمكنك تضمين Bootstrap أو Tailwind أو أي مكتبة CSS وتمرير بيانات Quds مباشرة بـ <code>&#123;&#123; variable &#125;&#125;</code>.
          </div>
        </div>
      </div>
      <div class="accordion-item">
        <button class="accordion-button collapsed" type="button" data-bs-toggle="collapse" data-bs-target="#faq2">
          <span>أين تُحفظ المشاريع وتذاكر التواصل المضافة؟</span>
          <span>▾</span>
        </button>
        <div id="faq2" class="accordion-collapse">
          <div class="accordion-body">
            تُحفظ فورياً في مخزن <code>host:store</code> داخل الخادم المحلي وتظهر في الصفحات وفي مسارات JSON API مثل <code>/api/projects</code>.
          </div>
        </div>
      </div>
      <div class="accordion-item">
        <button class="accordion-button collapsed" type="button" data-bs-toggle="collapse" data-bs-target="#faq3">
          <span>هل يعمل التصميم إذا لم يتوفر اتصال إنترنت؟</span>
          <span>▾</span>
        </button>
        <div id="faq3" class="accordion-collapse">
          <div class="accordion-body">
            نعم تماماً، فقد أرفقنا <code>public/css/bootstrap-local.css</code> كطبقة احتياطية كاملة مطابقة لألوان وشبكة ومكونات Bootstrap 5 RTL.
          </div>
        </div>
      </div>
    </div>
  </div>
</div>
''',
        'app/projects.qhtml': r'''---
use lib.bootstrap_seed as seed
projects = seed.ensureProjects()
q = req.query("q", "").trim().toLowerCase()
st = req.query("status", "").trim()
var filtered = []
for p in projects:
    var ok = true
    if st != "" and p["status"] != st:
        ok = false
    if q != "" and not p["name"].toLowerCase().contains(q) and not p["client"].toLowerCase().contains(q):
        ok = false
    if ok:
        filtered.add(p)
---
<nav aria-label="breadcrumb">
  <ol class="breadcrumb">
    <li class="breadcrumb-item"><a href="/">الرئيسية</a></li>
    <li class="breadcrumb-item">المشاريع</li>
  </ol>
</nav>

<div class="card shadow-sm mb-4">
  <div class="card-body">
    <div class="d-flex flex-wrap justify-content-between align-items-center gap-3 mb-3">
      <div>
        <h1 class="fw-bold mb-1" style="font-size:1.55rem">📁 إدارة المشاريع</h1>
        <p class="text-muted mb-0">تصفية وبحث وتحديث نسب الإنجاز بواجهة Bootstrap 5 الفاتحة.</p>
      </div>
      <ul class="nav-pills">
        <li><a class="nav-link {% if st == '' %}active{% endif %}" href="/projects">الكل</a></li>
        <li><a class="nav-link {% if st == 'قيد التنفيذ' %}active{% endif %}" href="/projects?status=قيد التنفيذ">قيد التنفيذ</a></li>
        <li><a class="nav-link {% if st == 'مكتمل' %}active{% endif %}" href="/projects?status=مكتمل">مكتمل</a></li>
        <li><a class="nav-link {% if st == 'تخطيط' %}active{% endif %}" href="/projects?status=تخطيط">تخطيط</a></li>
      </ul>
    </div>
    <form method="GET" action="/projects" class="input-group">
      <input class="form-control" style="flex:1" name="q" value="{{ req.query('q', '') }}" placeholder="ابحث باسم المشروع أو العميل..."/>
      <button class="btn btn-primary" type="submit">🔍 بحث</button>
      {% if q != "" or st != "" %}
        <a class="btn btn-outline-secondary" href="/projects">إعادة ضبط</a>
      {% endif %}
    </form>
  </div>
</div>

<div class="row g-4 mb-4">
  {% for p in filtered %}
    <div class="col-md-6">
      <div class="card shadow-sm h-100">
        <div class="card-body">
          <div class="d-flex justify-content-between align-items-center mb-2">
            <span class="badge bg-primary-subtle">{{ p["category"] }}</span>
            {% if p["status"] == "مكتمل" %}
              <span class="badge rounded-pill text-bg-success">مكتمل ✓</span>
            {% else %}
              <span class="badge rounded-pill text-bg-primary">{{ p["status"] }}</span>
            {% endif %}
          </div>
          <h3 class="fw-bold mb-1" style="font-size:1.12rem">{{ p["name"] }}</h3>
          <div class="small text-muted mb-3">العميل: {{ p["client"] }} · المسؤول: {{ p["owner"] }}</div>
          <div class="d-flex justify-content-between small mb-1">
            <span>نسبة الإنجاز</span>
            <strong>{{ p["progress"] }}%</strong>
          </div>
          <div class="progress mb-3">
            {% if p["progress"] >= 100 %}
              <div class="progress-bar bg-success" style="width: 100%"></div>
            {% else %}
              <div class="progress-bar" style="width: {{ p['progress'] }}%"></div>
            {% endif %}
          </div>
          <div class="d-flex justify-content-between align-items-center">
            <span class="fw-bold text-dark">الميزانية: ${{ p["budget"] }}</span>
            <div class="d-flex gap-2">
              {% if p["progress"] < 100 %}
                <form method="POST" action="/projects/advance" style="margin:0">
                  <input type="hidden" name="id" value="{{ p['id'] }}"/>
                  <input type="hidden" name="back" value="/projects"/>
                  <button class="btn btn-primary btn-sm" type="submit">+20% تقدم</button>
                </form>
              {% endif %}
              <form method="POST" action="/projects/delete" style="margin:0">
                <input type="hidden" name="id" value="{{ p['id'] }}"/>
                <button class="btn btn-outline-danger btn-sm" type="submit">حذف</button>
              </form>
            </div>
          </div>
        </div>
      </div>
    </div>
  {% endfor %}
</div>

<div class="card shadow-sm" id="new-project">
  <div class="card-header">➕ إضافة مشروع جديد</div>
  <div class="card-body">
    <form method="POST" action="/projects/create">
      <div class="row g-3">
        <div class="col-md-6">
          <label class="form-label">اسم المشروع</label>
          <input class="form-control" name="name" required placeholder="مثال: بوابة الخدمات الإلكترونية"/>
        </div>
        <div class="col-md-6">
          <label class="form-label">اسم العميل</label>
          <input class="form-control" name="client" required placeholder="مثال: شركة الرواد"/>
        </div>
        <div class="col-md-4">
          <label class="form-label">التصنيف</label>
          <select class="form-select" name="category">
            <option value="تطبيقات ويب">تطبيقات ويب</option>
            <option value="تجارة إلكترونية">تجارة إلكترونية</option>
            <option value="أنظمة مالية">أنظمة مالية</option>
            <option value="ذكاء أعمال">ذكاء أعمال</option>
          </select>
        </div>
        <div class="col-md-4">
          <label class="form-label">المسؤول</label>
          <input class="form-control" name="owner" value="فريق قُدس"/>
        </div>
        <div class="col-md-4">
          <label class="form-label">الميزانية ($)</label>
          <input class="form-control" type="number" name="budget" value="12000"/>
        </div>
      </div>
      <button class="btn btn-primary mt-2" type="submit">💾 حفظ المشروع</button>
    </form>
  </div>
</div>
''',
        'app/pricing.qhtml': r'''<div class="text-center mb-4">
  <span class="badge rounded-pill bg-primary-subtle mb-2">باقات مرنة وواضحة</span>
  <h1 class="fw-bold mb-2">💎 الخطط والأسعار</h1>
  <p class="text-muted">نموذج بطاقات تسعير Bootstrap 5 الكلاسيكية بوضوح عالٍ وتباين مريح.</p>
</div>

<div class="row g-4 mb-4">
  <div class="col-md-4">
    <div class="card shadow-sm h-100 text-center">
      <div class="card-header">المجانية · Starter</div>
      <div class="card-body">
        <div class="bs-price-big mb-2">$0 <span class="small text-muted fw-semibold">/ شهرياً</span></div>
        <p class="text-muted small mb-4">مناسبة للتجارب والمشاريع الشخصية</p>
        <ul class="list-group mb-4 text-start" style="text-align:right">
          <li class="list-group-item">✓ حتى 5 مشاريع نشطة</li>
          <li class="list-group-item">✓ قوالب QHTML + Bootstrap 5</li>
          <li class="list-group-item">✓ خادم محلي مع Hot-Reload</li>
          <li class="list-group-item text-muted">✕ دعم أولوية 24/7</li>
        </ul>
        <a href="/contact" class="btn btn-outline-primary w-100">ابدأ مجاناً</a>
      </div>
    </div>
  </div>

  <div class="col-md-4">
    <div class="card border-primary shadow h-100 text-center">
      <div class="card-header" style="background:#0d6efd;color:#ffffff">
        الاحترافية · Pro <span class="badge text-bg-warning" style="margin-right:6px">الأكثر طلباً</span>
      </div>
      <div class="card-body">
        <div class="bs-price-big mb-2 text-primary">$29 <span class="small text-muted fw-semibold">/ شهرياً</span></div>
        <p class="text-muted small mb-4">لفرق التطوير والشركات الناشئة</p>
        <ul class="list-group mb-4" style="text-align:right">
          <li class="list-group-item">✓ مشاريع غير محدودة</li>
          <li class="list-group-item">✓ واجهات REST &amp; OpenAPI تلقائية</li>
          <li class="list-group-item">✓ تقارير أداء وSSL تلقائي</li>
          <li class="list-group-item">✓ دعم فني سريع عبر البريد</li>
        </ul>
        <a href="/contact" class="btn btn-primary w-100">اختر الباقة الاحترافية</a>
      </div>
    </div>
  </div>

  <div class="col-md-4">
    <div class="card shadow-sm h-100 text-center">
      <div class="card-header">المؤسسات · Enterprise</div>
      <div class="card-body">
        <div class="bs-price-big mb-2">$99 <span class="small text-muted fw-semibold">/ شهرياً</span></div>
        <p class="text-muted small mb-4">للشركات الكبرى والأنظمة الحساسة</p>
        <ul class="list-group mb-4" style="text-align:right">
          <li class="list-group-item">✓ كل مزايا الباقة الاحترافية</li>
          <li class="list-group-item">✓ استضافة متعددة العقد Cluster</li>
          <li class="list-group-item">✓ اتفاقية مستوى خدمة SLA 99.99%</li>
          <li class="list-group-item">✓ مهندس دعم مخصص 24/7</li>
        </ul>
        <a href="/contact" class="btn btn-outline-primary w-100">تواصل مع المبيعات</a>
      </div>
    </div>
  </div>
</div>
''',
        'app/contact.qhtml': r'''---
use lib.bootstrap_seed as seed
tickets = seed.ensureTickets()
---
<div class="row g-4">
  <div class="col-lg-6">
    <div class="card shadow-sm">
      <div class="card-header">✉️ أرسل رسالة أو طلب دعم</div>
      <div class="card-body">
        <form method="POST" action="/contact/send">
          <div class="mb-3">
            <label class="form-label">الاسم الكامل</label>
            <input class="form-control" name="sender" required placeholder="أحمد محمود"/>
          </div>
          <div class="mb-3">
            <label class="form-label">البريد الإلكتروني</label>
            <input class="form-control" type="email" name="email" required placeholder="name@company.com"/>
          </div>
          <div class="mb-3">
            <label class="form-label">الموضوع</label>
            <select class="form-select" name="topic">
              <option value="طلب عرض سعر للمؤسسات">طلب عرض سعر للمؤسسات</option>
              <option value="دعم فني وتكامل API">دعم فني وتكامل API</option>
              <option value="تخصيص قوالب Bootstrap">تخصيص قوالب Bootstrap</option>
              <option value="استفسار عام">استفسار عام</option>
            </select>
          </div>
          <div class="mb-3">
            <label class="form-label">تفاصيل الرسالة</label>
            <textarea class="form-control" name="message" rows="4" required placeholder="اكتب رسالتك هنا..."></textarea>
          </div>
          <button class="btn btn-primary w-100" type="submit">📨 إرسال الرسالة</button>
        </form>
      </div>
    </div>
  </div>

  <div class="col-lg-6">
    <div class="card shadow-sm">
      <div class="card-header d-flex justify-content-between align-items-center">
        <span>📥 التذاكر المستلمة حياً</span>
        <span class="badge rounded-pill text-bg-primary">{{ tickets.length }}</span>
      </div>
      <div class="card-body">
        <div class="list-group">
          {% for t in tickets %}
            <div class="list-group-item">
              <div class="d-flex justify-content-between align-items-center mb-1">
                <strong>{{ t["sender"] }}</strong>
                <span class="badge bg-success-subtle">{{ t["status"] }}</span>
              </div>
              <div class="small text-primary fw-semibold mb-1">{{ t["topic"] }} · {{ t["email"] }}</div>
              <p class="small text-muted mb-0">{{ t["message"] }}</p>
            </div>
          {% endfor %}
        </div>
      </div>
    </div>
  </div>
</div>
''',
        'app/projects/create.quds': '''use quds:web as web
use host:store as db
use lib.bootstrap_seed as seed

onPost(req: Object, res: Object):
    seed.ensureProjects()
    name = req.input("name", "").toString().trim()
    if name != "":
        budget = req.input("budget", "10000") to int
        rec = map:
            "name": name
            "client": req.input("client", "عميل جديد").toString().trim()
            "category": req.input("category", "تطبيقات ويب").toString()
            "owner": req.input("owner", "فريق قُدس").toString()
            "budget": budget
            "progress": 10
            "status": "تخطيط"
        db.colAdd("bs_projects", rec)
        web.setFlash("notice", "تم إنشاء المشروع بنجاح: " + name)
    res.redirect("/projects")''',
        'app/projects/advance.quds': '''use quds:web as web
use host:store as db
use lib.bootstrap_seed as seed

onPost(req: Object, res: Object):
    seed.ensureProjects()
    pid = req.input("id", "").toString()
    back = req.input("back", "/projects").toString()
    found = db.colFind("bs_projects", pid)
    if found != null:
        var nextProg = found["progress"] + 20
        var nextStatus = "قيد التنفيذ"
        if nextProg >= 100:
            nextProg = 100
            nextStatus = "مكتمل"
        patch = map:
            "progress": nextProg
            "status": nextStatus
        db.colUpdate("bs_projects", pid, patch)
        web.setFlash("notice", "تم تحديث تقدم " + found["name"] + " إلى " + nextProg.toString() + "%")
    res.redirect(back)''',
        'app/projects/delete.quds': '''use quds:web as web
use host:store as db

onPost(req: Object, res: Object):
    pid = req.input("id", "").toString()
    db.colDelete("bs_projects", pid)
    web.setFlash("notice", "تم حذف المشروع من القائمة.")
    res.redirect("/projects")''',
        'app/contact/send.quds': '''use quds:web as web
use host:store as db
use lib.bootstrap_seed as seed

onPost(req: Object, res: Object):
    seed.ensureTickets()
    sender = req.input("sender", "").toString().trim()
    msg = req.input("message", "").toString().trim()
    if sender != "" and msg != "":
        rec = map:
            "sender": sender
            "email": req.input("email", "user@example.com").toString().trim()
            "topic": req.input("topic", "استفسار عام").toString()
            "message": msg
            "status": "تم الاستلام"
        db.colAdd("bs_tickets", rec)
        web.setFlash("notice", "شكراً " + sender + "، تم استلام رسالتك بنجاح!")
    res.redirect("/contact")''',
        'routes.quds': '''use quds:web as web
use lib.bootstrap_seed as seed

apiProjects(req: Object, res: Object):
    return map:
        "ok": true
        "theme": "bootstrap-5-light-rtl"
        "projects": seed.ensureProjects()

apiTickets(req: Object, res: Object):
    return map:
        "ok": true
        "tickets": seed.ensureTickets()

router = web.router()
router.get("/api/projects", apiProjects)
router.get("/api/tickets", apiTickets)''',
        'main.quds':
            _buildLightSiteEntryQuds('بوابة أعمال Bootstrap 5 الفاتحة'),
      },
    );

// ============================================================================
// 2. WhatsApp Web Simulator (Authentic Light WhatsApp UI + Live Quds Backend)
// ============================================================================

const String _whatsappCss = r'''
/* Authentic WhatsApp Web Light Theme + Optional Dark Mode */
:root {
  --wa-brand: #00a884;
  --wa-brand-dark: #008069;
  --wa-unread: #25d366;
  --wa-outer-bg: #dfdcdc;
  --wa-panel: #ffffff;
  --wa-header: #f0f2f5;
  --wa-hover: #f5f6f6;
  --wa-active: #f0f2f5;
  --wa-border: #e9edef;
  --wa-divider: #d1d7db;
  --wa-text: #111b21;
  --wa-muted: #667781;
  --wa-chat-bg: #efeae2;
  --wa-bubble-out: #d9fdd3;
  --wa-bubble-in: #ffffff;
  --wa-sys-pill: #ffffff;
  --wa-enc-pill: #ffeecd;
  --wa-enc-text: #54656f;
  --wa-input-bg: #ffffff;
  --wa-search-bg: #f0f2f5;
  --wa-blue-tick: #53bdeb;
  --wa-doodle-opacity: 0.065;
}
body.wa-dark {
  --wa-outer-bg: #0c1317;
  --wa-panel: #111b21;
  --wa-header: #202c33;
  --wa-hover: #202c33;
  --wa-active: #2a3942;
  --wa-border: #222d34;
  --wa-divider: #2a3942;
  --wa-text: #e9edef;
  --wa-muted: #8696a0;
  --wa-chat-bg: #0b141a;
  --wa-bubble-out: #005c4b;
  --wa-bubble-in: #202c33;
  --wa-sys-pill: #182229;
  --wa-enc-pill: #182229;
  --wa-enc-text: #ffd279;
  --wa-input-bg: #2a3942;
  --wa-search-bg: #202c33;
  --wa-doodle-opacity: 0.04;
}
*, *::before, *::after { box-sizing: border-box; }
html, body {
  margin: 0; padding: 0; height: 100%; overflow: hidden;
  font-family: "Segoe UI", "Helvetica Neue", Helvetica, Tahoma, system-ui, sans-serif;
  background: var(--wa-outer-bg);
  color: var(--wa-text);
}
.wa-top-strip {
  position: fixed; inset: 0 0 auto 0; height: 127px;
  background: var(--wa-brand); z-index: 0;
}
body.wa-dark .wa-top-strip { background: #111b21; }
.wa-shell {
  position: relative; z-index: 1;
  width: min(1440px, 100vw);
  height: calc(100vh - 34px);
  margin: 17px auto;
  background: var(--wa-panel);
  box-shadow: 0 6px 24px rgba(11, 20, 26, 0.14);
  display: flex; overflow: hidden;
}
@media (max-width: 1180px) {
  .wa-shell { width: 100vw; height: 100vh; margin: 0; box-shadow: none; }
  .wa-top-strip { display: none; }
}

/* Sidebar */
.wa-sidebar {
  width: 380px; min-width: 310px; max-width: 420px;
  display: flex; flex-direction: column;
  background: var(--wa-panel);
  border-left: 1px solid var(--wa-divider);
  height: 100%;
}
.wa-bar {
  height: 60px; min-height: 60px;
  background: var(--wa-header);
  padding: 0 14px;
  display: flex; align-items: center; justify-content: space-between; gap: 10px;
  border-bottom: 1px solid var(--wa-border);
}
.wa-me {
  display: flex; align-items: center; gap: 10px;
  font-weight: 700; font-size: 15px;
}
.wa-avatar {
  width: 42px; height: 42px; border-radius: 50%;
  display: inline-flex; align-items: center; justify-content: center;
  font-size: 20px; font-weight: 700; color: #fff;
  flex-shrink: 0; position: relative;
  user-select: none;
}
.wa-avatar-lg { width: 49px; height: 49px; font-size: 22px; }
.wa-avatar-xl { width: 92px; height: 92px; font-size: 40px; }
.wa-online-dot {
  position: absolute; bottom: 1px; left: 1px;
  width: 11px; height: 11px; border-radius: 50%;
  background: var(--wa-unread); border: 2px solid var(--wa-panel);
}
.wa-actions { display: flex; align-items: center; gap: 4px; }
.wa-icon-btn {
  width: 36px; height: 36px; border-radius: 50%;
  border: 0; background: transparent; color: var(--wa-muted);
  display: inline-flex; align-items: center; justify-content: center;
  cursor: pointer; font-size: 18px; transition: background .15s;
}
.wa-icon-btn:hover { background: rgba(134, 150, 160, 0.16); color: var(--wa-text); }

/* Search & Filter Chips */
.wa-search-wrap {
  padding: 8px 12px 6px; background: var(--wa-panel);
  border-bottom: 1px solid var(--wa-border);
}
.wa-search-box {
  display: flex; align-items: center; gap: 8px;
  background: var(--wa-search-bg); border-radius: 8px;
  padding: 7px 12px;
}
.wa-search-box input {
  border: 0; background: transparent; width: 100%;
  color: var(--wa-text); font-size: 13.5px; outline: none; font-family: inherit;
}
.wa-filter-chips {
  display: flex; gap: 6px; padding: 7px 0 2px; flex-wrap: wrap;
}
.wa-chip {
  border: 0; background: var(--wa-search-bg); color: var(--wa-muted);
  padding: 4px 11px; border-radius: 999px; font-size: 12.5px; font-weight: 600;
  cursor: pointer; font-family: inherit;
}
.wa-chip.active { background: #e7fce3; color: #008069; }
body.wa-dark .wa-chip.active { background: #0a332c; color: #00a884; }

/* Chat List */
.wa-chat-list { flex: 1; overflow-y: auto; }
.wa-chat-item {
  display: flex; align-items: center; gap: 12px;
  padding: 11px 14px; cursor: pointer;
  border-bottom: 1px solid var(--wa-border);
  text-decoration: none; color: inherit;
  transition: background .12s;
}
.wa-chat-item:hover { background: var(--wa-hover); }
.wa-chat-item.active { background: var(--wa-active); }
.wa-chat-meta { flex: 1; min-width: 0; }
.wa-chat-top {
  display: flex; justify-content: space-between; align-items: baseline; gap: 6px;
}
.wa-chat-name {
  font-weight: 600; font-size: 15.5px;
  white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
}
.wa-chat-time { font-size: 11.5px; color: var(--wa-muted); flex-shrink: 0; }
.wa-chat-time.has-unread { color: var(--wa-brand); font-weight: 600; }
.wa-chat-bottom {
  display: flex; justify-content: space-between; align-items: center; gap: 6px;
  margin-top: 3px;
}
.wa-chat-preview {
  font-size: 13.5px; color: var(--wa-muted);
  white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
  display: flex; align-items: center; gap: 4px;
}
.wa-unread-badge {
  min-width: 20px; height: 20px; padding: 0 6px; border-radius: 999px;
  background: var(--wa-unread); color: #ffffff;
  font-size: 11.5px; font-weight: 700;
  display: inline-flex; align-items: center; justify-content: center;
  flex-shrink: 0;
}

/* Main Chat Pane */
.wa-main {
  flex: 1; display: flex; flex-direction: column;
  background: var(--wa-chat-bg); height: 100%; min-width: 0;
  position: relative;
}
.wa-chat-header-info {
  display: flex; align-items: center; gap: 11px; min-width: 0; cursor: pointer;
}
.wa-header-title { font-weight: 700; font-size: 15.5px; line-height: 1.25; }
.wa-header-sub { font-size: 12.5px; color: var(--wa-muted); line-height: 1.25; }
.wa-header-sub.typing { color: var(--wa-brand); font-weight: 700; }
.wa-back-btn { display: none; }

/* Subtle WhatsApp Doodle Background */
.wa-messages {
  flex: 1; overflow-y: auto; padding: 16px 6% 18px;
  display: flex; flex-direction: column; gap: 5px;
  position: relative;
  background-color: var(--wa-chat-bg);
  background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='180' height='180' viewBox='0 0 180 180'%3E%3Cg fill='none' stroke='%2354656f' stroke-opacity='0.09' stroke-width='1.5'%3E%3Ccircle cx='28' cy='28' r='10'/%3E%3Cpath d='M78 24h24a6 6 0 0 1 6 6v10a6 6 0 0 1-6 6H86l-8 6v-6h0a6 6 0 0 1-6-6V30a6 6 0 0 1 6-6z'/%3E%3Cpath d='M145 26l4 8 9 1-6 6 2 9-9-4-8 4 2-9-7-6 9-1z'/%3E%3Crect x='22' y='88' width='22' height='16' rx='3'/%3E%3Ccircle cx='33' cy='96' r='3'/%3E%3Cpath d='M88 94c0-5 8-9 12-3 4-6 12-2 12 3 0 8-12 14-12 14s-12-6-12-14z'/%3E%3Cpath d='M144 92a10 10 0 1 0 16 8'/%3E%3Cpath d='M36 146v-16l16-4v16'/%3E%3Ccircle cx='33' cy='148' r='4'/%3E%3Ccircle cx='49' cy='144' r='4'/%3E%3Crect x='92' y='138' width='14' height='22' rx='3'/%3E%3Cpath d='M142 146h20v8a8 8 0 0 1-8 8h-4a8 8 0 0 1-8-8z'/%3E%3C/g%3E%3C/svg%3E");
}
.wa-date-pill {
  align-self: center; background: var(--wa-sys-pill); color: var(--wa-muted);
  font-size: 12px; font-weight: 600; padding: 5px 12px; border-radius: 8px;
  box-shadow: 0 1px 1px rgba(11, 20, 26, 0.12); margin: 4px 0 6px;
}
.wa-enc-banner {
  align-self: center; max-width: 560px; text-align: center;
  background: var(--wa-enc-pill); color: var(--wa-enc-text);
  font-size: 12.2px; padding: 7px 14px; border-radius: 8px;
  box-shadow: 0 1px 1px rgba(11, 20, 26, 0.08); margin-bottom: 10px;
}

/* Message Bubbles */
.wa-msg-row { display: flex; flex-direction: column; width: 100%; }
.wa-msg-row.out { align-items: flex-start; } /* RTL start = Right side! */
.wa-msg-row.in { align-items: flex-end; }    /* RTL end = Left side! */
.wa-bubble {
  position: relative; max-width: min(68%, 540px);
  padding: 7px 11px 6px; border-radius: 9px;
  box-shadow: 0 1px 1.5px rgba(11, 20, 26, 0.13);
  font-size: 14.3px; line-height: 1.48; word-wrap: break-word;
  cursor: pointer;
}
.wa-msg-row.out .wa-bubble {
  background: var(--wa-bubble-out);
  border-top-right-radius: 0;
}
.wa-msg-row.out .wa-bubble::before {
  content: ""; position: absolute; top: 0; right: -8px;
  border-width: 0 0 10px 9px; border-style: solid;
  border-color: transparent transparent transparent var(--wa-bubble-out);
}
.wa-msg-row.in .wa-bubble {
  background: var(--wa-bubble-in);
  border-top-left-radius: 0;
}
.wa-msg-row.in .wa-bubble::before {
  content: ""; position: absolute; top: 0; left: -8px;
  border-width: 0 9px 10px 0; border-style: solid;
  border-color: transparent var(--wa-bubble-in) transparent transparent;
}
.wa-sender-name {
  font-size: 12.2px; font-weight: 700; color: #008069; margin-bottom: 2px;
}
body.wa-dark .wa-sender-name { color: #53bdeb; }
.wa-bubble-meta {
  display: flex; align-items: center; justify-content: flex-end; gap: 4px;
  margin-top: 2px; font-size: 11px; color: var(--wa-muted);
}
.wa-ticks { color: var(--wa-blue-tick); font-size: 13px; letter-spacing: -2px; font-weight: 700; }
.wa-reaction-pill {
  display: inline-flex; align-items: center; gap: 3px;
  background: var(--wa-panel); border: 1px solid var(--wa-border);
  border-radius: 999px; padding: 1px 6px; font-size: 12.5px;
  margin-top: -5px; margin-inline: 8px;
  box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12);
}

/* Voice Note & Media Cards inside Bubbles */
.wa-voice-card {
  display: flex; align-items: center; gap: 10px; min-width: 215px; padding: 4px 2px;
}
.wa-voice-play {
  width: 34px; height: 34px; border-radius: 50%; border: 0;
  background: var(--wa-brand); color: #fff; cursor: pointer;
  display: inline-flex; align-items: center; justify-content: center; font-size: 13px;
}
.wa-waveform {
  flex: 1; display: flex; align-items: center; gap: 2.5px; height: 26px;
}
.wa-waveform span {
  display: block; width: 3px; border-radius: 3px; background: #8696a0;
}
.wa-voice-card.playing .wa-waveform span { background: var(--wa-brand); animation: waWave .6s infinite alternate; }
@keyframes waWave { from { opacity: .45; } to { opacity: 1; } }
.wa-media-card {
  border-radius: 7px; overflow: hidden; margin-bottom: 5px;
  background: linear-gradient(135deg, #00a884, #0ea5e9);
  color: #fff; padding: 14px 16px; min-width: 220px;
}
.wa-loc-card {
  border-radius: 7px; overflow: hidden; margin-bottom: 5px;
  background: linear-gradient(135deg, #e0f2fe, #dcfce7);
  color: #0f172a; padding: 12px 14px; border: 1px solid rgba(0, 0, 0, 0.08);
  min-width: 220px;
}

/* Typing Dots */
.wa-typing-dots { display: inline-flex; gap: 4px; padding: 4px 6px; align-items: center; }
.wa-typing-dots span {
  width: 7px; height: 7px; border-radius: 50%; background: var(--wa-muted);
  animation: waBounce 1.1s infinite ease-in-out;
}
.wa-typing-dots span:nth-child(2) { animation-delay: .18s; }
.wa-typing-dots span:nth-child(3) { animation-delay: .36s; }
@keyframes waBounce {
  0%, 80%, 100% { transform: translateY(0); opacity: .4; }
  40% { transform: translateY(-4px); opacity: 1; }
}

/* Composer */
.wa-composer {
  background: var(--wa-header);
  padding: 9px 14px;
  display: flex; align-items: center; gap: 8px;
  border-top: 1px solid var(--wa-border);
  position: relative;
}
.wa-input {
  flex: 1; background: var(--wa-input-bg); color: var(--wa-text);
  border: 0; border-radius: 22px; padding: 10px 16px;
  font-size: 14.5px; font-family: inherit; outline: none;
}
.wa-send-btn {
  width: 42px; height: 42px; border-radius: 50%; border: 0;
  background: var(--wa-brand); color: #ffffff; cursor: pointer;
  display: inline-flex; align-items: center; justify-content: center;
  font-size: 18px; flex-shrink: 0; transition: background .15s, transform .1s;
}
.wa-send-btn:hover { background: var(--wa-brand-dark); }
.wa-send-btn:active { transform: scale(0.94); }

/* Floating Emoji & Attachment Popovers */
.wa-popover {
  position: absolute; bottom: 64px; right: 14px; z-index: 30;
  background: var(--wa-panel); border: 1px solid var(--wa-border);
  border-radius: 12px; padding: 10px; box-shadow: 0 8px 24px rgba(0, 0, 0, 0.16);
  display: none;
}
.wa-popover.open { display: flex; flex-wrap: wrap; gap: 6px; max-width: 280px; }
.wa-emoji-btn {
  border: 0; background: transparent; font-size: 22px; padding: 4px;
  border-radius: 8px; cursor: pointer;
}
.wa-emoji-btn:hover { background: var(--wa-hover); }
.wa-attach-btn {
  border: 0; background: var(--wa-search-bg); color: var(--wa-text);
  padding: 8px 12px; border-radius: 9px; font-size: 13px; font-weight: 600;
  cursor: pointer; font-family: inherit; width: 100%; text-align: right;
}
.wa-attach-btn:hover { background: var(--wa-hover); }

/* Contact Info Drawer */
.wa-info-drawer {
  width: 310px; background: var(--wa-panel);
  border-right: 1px solid var(--wa-divider);
  display: none; flex-direction: column; height: 100%;
}
.wa-info-drawer.open { display: flex; }
.wa-info-body { padding: 20px 16px; overflow-y: auto; text-align: center; }
.wa-info-card {
  background: var(--wa-header); border-radius: 10px; padding: 12px;
  text-align: right; margin-top: 14px; font-size: 13.5px;
}

/* Modal (New Chat & Simulated Call) */
.wa-modal-backdrop {
  position: fixed; inset: 0; z-index: 60;
  background: rgba(11, 20, 26, 0.55);
  display: none; align-items: center; justify-content: center; padding: 16px;
}
.wa-modal-backdrop.open { display: flex; }
.wa-modal {
  background: var(--wa-panel); color: var(--wa-text);
  border-radius: 14px; width: min(380px, 100%); padding: 20px;
  box-shadow: 0 16px 40px rgba(0, 0, 0, 0.28);
}
.wa-call-box {
  background: linear-gradient(160deg, #075e54, #111b21);
  color: #ffffff; text-align: center; padding: 28px 20px; border-radius: 16px;
  width: min(340px, 100%);
}
.wa-hangup {
  width: 56px; height: 56px; border-radius: 50%; border: 0;
  background: #ef4444; color: #fff; font-size: 22px; cursor: pointer;
  margin-top: 22px;
}

/* Mobile Responsive Mode */
@media (max-width: 760px) {
  .wa-sidebar { width: 100%; max-width: none; border-left: 0; }
  .wa-main { display: none; }
  .wa-shell.mobile-chat-open .wa-sidebar { display: none; }
  .wa-shell.mobile-chat-open .wa-main { display: flex; }
  .wa-back-btn { display: inline-flex; }
  .wa-info-drawer { position: fixed; inset: 0; width: 100%; z-index: 50; }
}
''';

const String _whatsappJs = r'''
(function () {
  var shell = document.getElementById('waShell');
  var chatListEl = document.getElementById('waChatList');
  var messagesEl = document.getElementById('waMessages');
  var inputEl = document.getElementById('waMessageInput');
  var formEl = document.getElementById('waComposerForm');
  var searchEl = document.getElementById('waSearchInput');
  var emojiPop = document.getElementById('waEmojiPopover');
  var attachPop = document.getElementById('waAttachPopover');
  var infoDrawer = document.getElementById('waInfoDrawer');
  var activeChatId = shell ? shell.getAttribute('data-active-chat') || 'c1' : 'c1';
  var activeFilter = 'all';
  var soundEnabled = true;
  var chatsCache = [];
  var callTimer = null;
  var callSeconds = 0;

  function playChime() {
    if (!soundEnabled) return;
    try {
      var ctx = new (window.AudioContext || window.webkitAudioContext)();
      var osc = ctx.createOscillator();
      var gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(660, ctx.currentTime);
      osc.frequency.exponentialRampToValueAtTime(880, ctx.currentTime + 0.09);
      gain.gain.setValueAtTime(0.06, ctx.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.16);
      osc.connect(gain); gain.connect(ctx.destination);
      osc.start(); osc.stop(ctx.currentTime + 0.16);
    } catch (_) {}
  }

  function escapeHtml(s) {
    return String(s || '')
      .replace(/&/g, '&amp;').replace(/</g, '&lt;')
      .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  function scrollBottom() {
    if (messagesEl) messagesEl.scrollTop = messagesEl.scrollHeight;
  }

  function renderBubbleHtml(m) {
    var cls = m.fromMe ? 'out' : 'in';
    var senderHtml = (!m.fromMe && m.sender && m.sender !== '')
      ? '<div class="wa-sender-name">' + escapeHtml(m.sender) + '</div>'
      : '';
    var bodyHtml = '';
    if (m.kind === 'voice') {
      bodyHtml =
        '<div class="wa-voice-card" onclick="this.classList.toggle(\'playing\')">' +
        '<button type="button" class="wa-voice-play">▶</button>' +
        '<div class="wa-waveform">' +
        '<span style="height:8px"></span><span style="height:16px"></span><span style="height:22px"></span>' +
        '<span style="height:12px"></span><span style="height:24px"></span><span style="height:18px"></span>' +
        '<span style="height:10px"></span><span style="height:20px"></span><span style="height:14px"></span>' +
        '<span style="height:22px"></span><span style="height:9px"></span><span style="height:15px"></span>' +
        '</div><span style="font-size:11.5px;color:var(--wa-muted)">0:08</span></div>';
    } else if (m.kind === 'photo') {
      bodyHtml =
        '<div class="wa-media-card">' +
        '<div style="font-size:28px;margin-bottom:4px">🖼️</div>' +
        '<div style="font-weight:700">' + escapeHtml(m.text || 'صورة مشاركة') + '</div>' +
        '<div style="font-size:11.5px;opacity:.88">1280×720 · محاكاة محلية</div></div>';
    } else if (m.kind === 'location') {
      bodyHtml =
        '<div class="wa-loc-card">' +
        '<div style="font-weight:700;margin-bottom:3px">📍 ' + escapeHtml(m.text || 'القدس الشريف') + '</div>' +
        '<div style="font-size:11.5px;color:#475569">31.7767° N, 35.2345° E · مشاركة موقع مباشر</div></div>';
    } else {
      bodyHtml = '<div>' + escapeHtml(m.text) + '</div>';
    }
    var ticks = m.fromMe ? '<span class="wa-ticks">✓✓</span>' : '';
    var reactHtml = m.reaction ? '<div class="wa-reaction-pill">' + escapeHtml(m.reaction) + '</div>' : '';
    return '<div class="wa-msg-row ' + cls + '" data-msg-id="' + escapeHtml(m.id) + '">' +
      '<div class="wa-bubble" title="اضغط للتفاعل بإيموجي">' +
      senderHtml + bodyHtml +
      '<div class="wa-bubble-meta"><span>' + escapeHtml(m.time || 'الآن') + '</span>' + ticks + '</div>' +
      '</div>' + reactHtml + '</div>';
  }

  function renderMessages(list) {
    var html = '<div class="wa-date-pill">اليوم</div>' +
      '<div class="wa-enc-banner">🔒 هذه محاكاة كاملة لواتساب ويب تعمل محلياً على خادم Quds Web على جهازك — كل الرسائل محفوظة في <code>host:store</code>.</div>';
    for (var i = 0; i < list.length; i++) {
      html += renderBubbleHtml(list[i]);
    }
    messagesEl.innerHTML = html;
    scrollBottom();
  }

  function updateHeader(chat) {
    if (!chat) return;
    var av = document.getElementById('waHeaderAvatar');
    var name = document.getElementById('waHeaderName');
    var sub = document.getElementById('waHeaderSub');
    if (av) { av.style.background = chat.color; av.textContent = chat.avatar; }
    if (name) name.textContent = chat.name;
    if (sub) { sub.textContent = chat.statusText || 'متصل الآن'; sub.classList.remove('typing'); }
    // Sync info drawer
    var infoAv = document.getElementById('waInfoAvatar');
    var infoName = document.getElementById('waInfoName');
    var infoPhone = document.getElementById('waInfoPhone');
    var infoBio = document.getElementById('waInfoBio');
    if (infoAv) { infoAv.style.background = chat.color; infoAv.textContent = chat.avatar; }
    if (infoName) infoName.textContent = chat.name;
    if (infoPhone) infoPhone.textContent = chat.phone || '+970 59 000 0000';
    if (infoBio) infoBio.textContent = chat.bio || 'متاح · مستخدم Quds Web';
  }

  function renderSidebar() {
    if (!chatListEl || !chatsCache.length) return;
    var q = (searchEl ? searchEl.value : '').trim().toLowerCase();
    var html = '';
    for (var i = 0; i < chatsCache.length; i++) {
      var c = chatsCache[i];
      if (activeFilter === 'unread' && !(c.unread > 0)) continue;
      if (activeFilter === 'groups' && !c.isGroup) continue;
      if (q && c.name.toLowerCase().indexOf(q) === -1 && (c.lastMsg || '').toLowerCase().indexOf(q) === -1) continue;
      var activeCls = c.id === activeChatId ? ' active' : '';
      var onlineDot = c.online ? '<span class="wa-online-dot"></span>' : '';
      var unreadBadge = c.unread > 0 ? '<span class="wa-unread-badge">' + c.unread + '</span>' : '';
      var timeCls = c.unread > 0 ? ' has-unread' : '';
      html += '<a class="wa-chat-item' + activeCls + '" href="/?chat=' + encodeURIComponent(c.id) + '" data-chat-id="' + escapeHtml(c.id) + '">' +
        '<div class="wa-avatar wa-avatar-lg" style="background:' + escapeHtml(c.color) + '">' + escapeHtml(c.avatar) + onlineDot + '</div>' +
        '<div class="wa-chat-meta">' +
          '<div class="wa-chat-top"><span class="wa-chat-name">' + escapeHtml(c.name) + '</span>' +
          '<span class="wa-chat-time' + timeCls + '">' + escapeHtml(c.lastTime || 'الآن') + '</span></div>' +
          '<div class="wa-chat-bottom"><span class="wa-chat-preview">' + escapeHtml(c.lastMsg || '') + '</span>' + unreadBadge + '</div>' +
        '</div></a>';
    }
    chatListEl.innerHTML = html || '<div style="padding:24px;text-align:center;color:var(--wa-muted);font-size:13.5px">لا توجد محادثات مطابقة</div>';
  }

  async function refreshChats() {
    var r = await fetch('/api/chats');
    var data = await r.json();
    if (data && data.chats) {
      chatsCache = data.chats;
      renderSidebar();
    }
  }

  async function selectChat(chatId, openMobile) {
    activeChatId = chatId;
    if (shell) shell.setAttribute('data-active-chat', chatId);
    var hiddenInput = document.getElementById('waHiddenChatId');
    if (hiddenInput) hiddenInput.value = chatId;
    if (openMobile && shell) shell.classList.add('mobile-chat-open');
    var r = await fetch('/api/messages?chat=' + encodeURIComponent(chatId));
    var data = await r.json();
    if (data && data.ok) {
      updateHeader(data.chat);
      renderMessages(data.messages || []);
      await refreshChats();
    }
  }

  async function sendPayload(text, kind) {
    var clean = String(text || '').trim();
    if (!clean && kind === 'text') return;
    if (inputEl && kind === 'text') inputEl.value = '';
    emojiPop.classList.remove('open');
    attachPop.classList.remove('open');

    var r = await fetch('/api/send', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ chatId: activeChatId, text: clean, kind: kind || 'text' })
    });
    var data = await r.json();
    if (!data || !data.ok) return;

    if (data.sent) {
      messagesEl.insertAdjacentHTML('beforeend', renderBubbleHtml(data.sent));
      scrollBottom();
    }
    await refreshChats();

    if (data.reply) {
      var sub = document.getElementById('waHeaderSub');
      var prevSub = sub ? sub.textContent : 'متصل الآن';
      if (sub) { sub.textContent = 'يكتب الآن...'; sub.classList.add('typing'); }
      var typingEl = document.createElement('div');
      typingEl.className = 'wa-msg-row in';
      typingEl.innerHTML = '<div class="wa-bubble"><div class="wa-typing-dots"><span></span><span></span><span></span></div></div>';
      messagesEl.appendChild(typingEl);
      scrollBottom();
      setTimeout(function () {
        typingEl.remove();
        if (sub) { sub.textContent = prevSub; sub.classList.remove('typing'); }
        messagesEl.insertAdjacentHTML('beforeend', renderBubbleHtml(data.reply));
        playChime();
        scrollBottom();
        refreshChats();
      }, 650);
    }
  }

  // Click delegation on chat list
  if (chatListEl) {
    chatListEl.addEventListener('click', function (ev) {
      var item = ev.target.closest('.wa-chat-item');
      if (!item) return;
      ev.preventDefault();
      var cid = item.getAttribute('data-chat-id');
      if (cid) selectChat(cid, true);
    });
  }

  // Form submit via AJAX (gracefully falls back to POST /chat/send if JS disabled)
  if (formEl) {
    formEl.addEventListener('submit', function (ev) {
      ev.preventDefault();
      sendPayload(inputEl.value, 'text');
    });
  }

  // Bubble quick reaction toggle on click
  if (messagesEl) {
    messagesEl.addEventListener('click', function (ev) {
      if (ev.target.closest('.wa-voice-card')) return;
      var row = ev.target.closest('.wa-msg-row');
      if (!row) return;
      var existing = row.querySelector('.wa-reaction-pill');
      var cycle = ['❤️', '👍', '😂', '🔥', ''];
      var cur = existing ? existing.textContent.trim() : '';
      var next = cycle[(cycle.indexOf(cur) + 1) % cycle.length];
      if (existing) existing.remove();
      if (next) {
        row.insertAdjacentHTML('beforeend', '<div class="wa-reaction-pill">' + next + '</div>');
      }
    });
  }

  // Search & Filter chips
  if (searchEl) searchEl.addEventListener('input', renderSidebar);
  document.querySelectorAll('.wa-chip').forEach(function (chip) {
    chip.addEventListener('click', function () {
      document.querySelectorAll('.wa-chip').forEach(function (c) { c.classList.remove('active'); });
      chip.classList.add('active');
      activeFilter = chip.getAttribute('data-filter') || 'all';
      renderSidebar();
    });
  });

  // Popovers (Emoji & Attachments)
  var emojiToggle = document.getElementById('waEmojiToggle');
  var attachToggle = document.getElementById('waAttachToggle');
  if (emojiToggle) {
    emojiToggle.addEventListener('click', function () {
      attachPop.classList.remove('open');
      emojiPop.classList.toggle('open');
    });
  }
  if (attachToggle) {
    attachToggle.addEventListener('click', function () {
      emojiPop.classList.remove('open');
      attachPop.classList.toggle('open');
    });
  }
  document.querySelectorAll('.wa-emoji-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      inputEl.value += btn.textContent;
      inputEl.focus();
    });
  });
  document.querySelectorAll('.wa-attach-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var kind = btn.getAttribute('data-kind');
      var label = btn.getAttribute('data-label');
      sendPayload(label, kind);
    });
  });

  // Theme & Sound toggles
  var themeBtn = document.getElementById('waThemeToggle');
  if (themeBtn) {
    themeBtn.addEventListener('click', function () {
      document.body.classList.toggle('wa-dark');
      themeBtn.textContent = document.body.classList.contains('wa-dark') ? '☀️' : '🌙';
    });
  }
  var soundBtn = document.getElementById('waSoundToggle');
  if (soundBtn) {
    soundBtn.addEventListener('click', function () {
      soundEnabled = !soundEnabled;
      soundBtn.textContent = soundEnabled ? '🔊' : '🔇';
    });
  }

  // Mobile Back button & Info drawer
  var backBtn = document.getElementById('waBackBtn');
  if (backBtn) backBtn.addEventListener('click', function () { shell.classList.remove('mobile-chat-open'); });
  var infoToggle = document.getElementById('waInfoToggle');
  var headerInfo = document.getElementById('waHeaderInfo');
  var infoClose = document.getElementById('waInfoClose');
  if (infoToggle) infoToggle.addEventListener('click', function () { infoDrawer.classList.toggle('open'); });
  if (headerInfo) headerInfo.addEventListener('click', function () { infoDrawer.classList.toggle('open'); });
  if (infoClose) infoClose.addEventListener('click', function () { infoDrawer.classList.remove('open'); });

  // New Chat Modal
  var newChatModal = document.getElementById('waNewChatModal');
  var newChatBtn = document.getElementById('waNewChatBtn');
  var newChatCancel = document.getElementById('waNewChatCancel');
  var newChatForm = document.getElementById('waNewChatForm');
  if (newChatBtn) newChatBtn.addEventListener('click', function () { newChatModal.classList.add('open'); });
  if (newChatCancel) newChatCancel.addEventListener('click', function () { newChatModal.classList.remove('open'); });
  if (newChatForm) {
    newChatForm.addEventListener('submit', async function (ev) {
      ev.preventDefault();
      var name = document.getElementById('waNewChatName').value.trim();
      var emoji = document.getElementById('waNewChatEmoji').value.trim() || '👤';
      if (!name) return;
      var r = await fetch('/api/chats/new', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: name, avatar: emoji })
      });
      var data = await r.json();
      newChatModal.classList.remove('open');
      document.getElementById('waNewChatName').value = '';
      if (data && data.ok && data.chat) {
        await refreshChats();
        selectChat(data.chat.id, true);
      }
    });
  }

  // Simulated Voice / Video Call Overlay
  var callModal = document.getElementById('waCallModal');
  var callKindEl = document.getElementById('waCallKind');
  var callNameEl = document.getElementById('waCallName');
  var callTimerEl = document.getElementById('waCallTimer');
  function openCall(kindLabel) {
    callKindEl.textContent = kindLabel;
    callNameEl.textContent = document.getElementById('waHeaderName').textContent;
    callSeconds = 0;
    callTimerEl.textContent = 'جاري الاتصال...';
    callModal.classList.add('open');
    clearInterval(callTimer);
    callTimer = setInterval(function () {
      callSeconds += 1;
      var mm = String(Math.floor(callSeconds / 60)).padStart(2, '0');
      var ss = String(callSeconds % 60).padStart(2, '0');
      callTimerEl.textContent = 'متصل · ' + mm + ':' + ss;
    }, 1000);
  }
  var voiceCallBtn = document.getElementById('waVoiceCallBtn');
  var videoCallBtn = document.getElementById('waVideoCallBtn');
  var hangupBtn = document.getElementById('waHangupBtn');
  if (voiceCallBtn) voiceCallBtn.addEventListener('click', function () { openCall('📞 مكالمة صوتية تجريبية'); });
  if (videoCallBtn) videoCallBtn.addEventListener('click', function () { openCall('📹 مكالمة فيديو تجريبية'); });
  if (hangupBtn) hangupBtn.addEventListener('click', function () { clearInterval(callTimer); callModal.classList.remove('open'); });

  // Initial sync
  refreshChats();
  scrollBottom();
})();
''';

QudsWorkspace buildQudsWhatsAppSimWebProject() => QudsWorkspace(
      name: 'quds_web_whatsapp',
      packageName: 'quds_web_whatsapp',
      entryPoint: 'main.quds',
      files: {
        'quds_web.yaml': '''name: quds_web_whatsapp
mode: web
app_dir: app
public_dir: public
cache_version: v1
cors: "*"
''',
        '.env': '''APP_NAME=واتساب قُدس — محاكاة WhatsApp Web
QUDS_CACHE_VERSION=v1
QUDS_GZIP=true
''',
        'assets/site_routes.json': '''{
  "title": "محاكي واتساب ويب — Quds WhatsApp Web Simulator",
  "routes": [
    {"method": "GET", "path": "/", "label": "الدردشات /", "desc": "واجهة واتساب ويب الكاملة التفاعلية"},
    {"method": "GET", "path": "/?chat=c2", "label": "مجموعة الفريق", "desc": "فتح دردشة مجموعة تطوير قُدس"},
    {"method": "GET", "path": "/api/chats", "label": "API المحادثات", "desc": "قائمة الدردشات والرسائل غير المقروءة JSON"},
    {"method": "GET", "path": "/api/messages?chat=c1", "label": "API الرسائل", "desc": "سجل رسائل محادثة محددة JSON"},
    {"method": "POST", "path": "/api/send", "label": "إرسال رسالة", "desc": "إرسال رسالة وتوليد رد تلقائي ذكي"},
    {"method": "POST", "path": "/api/chats/new", "label": "دردشة جديدة", "desc": "إنشاء جهة اتصال تجريبية جديدة"}
  ]
}
''',
        'public/css/whatsapp.css': _whatsappCss,
        'public/js/whatsapp.js': _whatsappJs,
        'lib/whatsapp_seed.quds': '''use host:store as db

ensureChats() -> List:
    c1 = map:
        "id": "c1"
        "name": "أحمد — مهندس قُدس"
        "avatar": "👨‍💻"
        "color": "#00a884"
        "phone": "+970 59 241 8810"
        "bio": "أبني تطبيقات ومواقع سريعة بلغة قُدس ⚡"
        "statusText": "متصل الآن"
        "online": true
        "isGroup": false
        "unread": 0
        "lastMsg": "ممتاز! جرّب إرسال رسالة أو تسجيل صوتي الآن 👇"
        "lastTime": "10:42 ص"
    c2 = map:
        "id": "c2"
        "name": "فريق تطوير قُدس 🚀"
        "avatar": "🚀"
        "color": "#0ea5e9"
        "phone": "مجموعة · 4 أعضاء"
        "bio": "مجموعة تنسيق إطلاق Quds Web وQuds Studio"
        "statusText": "أنت، سارة، عمر، يوسف"
        "online": true
        "isGroup": true
        "unread": 2
        "lastMsg": "سارة: تم تحديث واجهة الاستوديو بنجاح 🎉"
        "lastTime": "10:18 ص"
    c3 = map:
        "id": "c3"
        "name": "الوالدة ❤️"
        "avatar": "🌷"
        "color": "#ec4899"
        "phone": "+970 59 710 3301"
        "bio": "الله يرضى عليك ويوفقك 🤍"
        "statusText": "آخر ظهور اليوم الساعة 09:50 ص"
        "online": false
        "isGroup": false
        "unread": 1
        "lastMsg": "لا تنسَ تمر اليوم على الغداء يا ابني"
        "lastTime": "09:48 ص"
    c4 = map:
        "id": "c4"
        "name": "د. طارق (العيادة)"
        "avatar": "🩺"
        "color": "#6366f1"
        "phone": "+970 2 295 4411"
        "bio": "عيادة القلب والباطنية — المواعيد يومياً 9ص - 5م"
        "statusText": "متصل الآن"
        "online": true
        "isGroup": false
        "unread": 0
        "lastMsg": "تم تأكيد موعد المراجعة ليوم الخميس الساعة 4:00 عصراً"
        "lastTime": "أمس"
    c5 = map:
        "id": "c5"
        "name": "متجر قُدس للتقنية"
        "avatar": "🛍️"
        "color": "#f59e0b"
        "phone": "+970 59 900 1200"
        "bio": "حساب تجاري رسمي · شحن سريع خلال 24 ساعة"
        "statusText": "حساب تجاري"
        "online": false
        "isGroup": false
        "unread": 0
        "lastMsg": "طلبك رقم #4821 خرج للتوصيل مع المندوب 🚚"
        "lastTime": "أمس"
    c6 = map:
        "id": "c6"
        "name": "الملاحظات المحفوظة (أنت)"
        "avatar": "📌"
        "color": "#14b8a6"
        "phone": "رسائلك الشخصية"
        "bio": "مساحة لحفظ روابطك وملاحظاتك السريعة"
        "statusText": "راسل نفسك"
        "online": true
        "isGroup": false
        "unread": 0
        "lastMsg": "قائمة مهام اليوم: تجربة محاكي واتساب وبوابة Bootstrap"
        "lastTime": "08:15 ص"
    return db.colSeed("wa_chats", [c1, c2, c3, c4, c5, c6])

ensureMessages() -> List:
    m1 = map:
        "id": 1
        "seq": 1
        "chatId": "c1"
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "السلام عليكم! أهلاً بك في محاكي واتساب ويب المبني بالكامل بلغة قُدس 👋"
        "time": "10:40 ص"
        "reaction": "❤️"
    m2 = map:
        "id": 2
        "seq": 2
        "chatId": "c1"
        "fromMe": true
        "sender": ""
        "kind": "text"
        "text": "وعليكم السلام! التصميم مطابق جداً لواتساب ويب الفاتح 🔥"
        "time": "10:41 ص"
        "reaction": ""
    m3 = map:
        "id": 3
        "seq": 3
        "chatId": "c1"
        "fromMe": false
        "sender": ""
        "kind": "voice"
        "text": "رسالة صوتية"
        "time": "10:41 ص"
        "reaction": ""
    m4 = map:
        "id": 4
        "seq": 4
        "chatId": "c1"
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "ممتاز! جرّب إرسال رسالة أو تسجيل صوتي الآن 👇"
        "time": "10:42 ص"
        "reaction": ""
    m5 = map:
        "id": 5
        "seq": 5
        "chatId": "c2"
        "fromMe": false
        "sender": "عمر"
        "kind": "text"
        "text": "شباب، اختبارات محرك الويب عدّت كلها 100% ✅"
        "time": "10:12 ص"
        "reaction": "🔥"
    m6 = map:
        "id": 6
        "seq": 6
        "chatId": "c2"
        "fromMe": true
        "sender": ""
        "kind": "text"
        "text": "يعطيكم العافية جميعاً! أضفنا اليوم موقع Bootstrap الفاتح ومحاكي واتساب."
        "time": "10:15 ص"
        "reaction": "👍"
    m7 = map:
        "id": 7
        "seq": 7
        "chatId": "c2"
        "fromMe": false
        "sender": "سارة"
        "kind": "text"
        "text": "تم تحديث واجهة الاستوديو بنجاح 🎉"
        "time": "10:18 ص"
        "reaction": ""
    m8 = map:
        "id": 8
        "seq": 8
        "chatId": "c3"
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "صباح الخير حبيبي، كيف شغلك اليوم؟"
        "time": "09:45 ص"
        "reaction": "❤️"
    m9 = map:
        "id": 9
        "seq": 9
        "chatId": "c3"
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "لا تنسَ تمر اليوم على الغداء يا ابني"
        "time": "09:48 ص"
        "reaction": ""
    m10 = map:
        "id": 10
        "seq": 10
        "chatId": "c4"
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "تم تأكيد موعد المراجعة ليوم الخميس الساعة 4:00 عصراً"
        "time": "أمس"
        "reaction": ""
    m11 = map:
        "id": 11
        "seq": 11
        "chatId": "c5"
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "طلبك رقم #4821 خرج للتوصيل مع المندوب 🚚"
        "time": "أمس"
        "reaction": ""
    m12 = map:
        "id": 12
        "seq": 12
        "chatId": "c6"
        "fromMe": true
        "sender": ""
        "kind": "text"
        "text": "قائمة مهام اليوم: تجربة محاكي واتساب وبوابة Bootstrap"
        "time": "08:15 ص"
        "reaction": ""
    return db.colSeed("wa_messages", [m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12])

messagesForChat(chatId: Object) -> List:
    ensureMessages()
    all = db.colList("wa_messages")
    var out = []
    for m in all:
        if m["chatId"] == chatId:
            out.add(m)
    # Sort ascending by seq (simple insertion sort)
    var i = 1
    while i < out.length:
        var cur = out[i]
        var j = i - 1
        while j >= 0 and out[j]["seq"] > cur["seq"]:
            out[j + 1] = out[j]
            j = j - 1
        out[j + 1] = cur
        i = i + 1
    return out

nextSeq() -> int:
    return 100 + db.kvInc("wa_msg_seq", 1)

smartReplyText(chatId: Object, text: Object, kind: Object) -> String:
    if chatId == "c6":
        return ""
    if kind == "voice":
        return "وصلتني رسالتك الصوتية بوضوح 🎙️👍"
    if kind == "photo":
        return "صورة رائعة جداً! شكراً للمشاركة 🖼️✨"
    if kind == "location":
        return "تم استلام الموقع الجغرافي، سأكون هناك قريباً 📍"
    low = text.toString().toLowerCase()
    if low.contains("سلام") or low.contains("مرحب") or low.contains("هلا") or low.contains("hi") or low.contains("hello"):
        return "وعليكم السلام وأهلاً بك! كيف أساعدك اليوم؟ 😊"
    if low.contains("شكر") or low.contains("يسلم"):
        return "العفو بكل سرور! دائماً في الخدمة 🤍"
    if chatId == "c2":
        return "عمر: فكرة ممتازة! لنعتمدها في التحديث القادم لـ Quds Web 🚀"
    if chatId == "c3":
        return "الله يرضى عليك يا ابني، بانتظارك بالسلامة ❤️"
    if chatId == "c4":
        return "تم تسجيل ملاحظتك في ملف المراجعة، مع تمنياتنا لك بالصحة والعافية 🩺"
    if chatId == "c5":
        return "شكراً لتواصلك مع متجر قُدس! سيصلك المندوب خلال ساعتين بإذن الله 🛍️"
    if low.contains("قدس") or low.contains("قُدس") or low.contains("quds"):
        return "لغة قُدس مع Quds Web تجعل بناء المواقع التفاعلية سريعاً وممتعاً جداً ⚡"
    return "تم استلام رسالتك: «" + text.toString() + "» — كل شيء يعمل حياً على خادم Quds المحلي! ✅"

replySenderName(chatId: Object) -> String:
    if chatId == "c2":
        return "عمر"
    return ""''',
        'app/_layout.qhtml': r'''---
appName = req.env("APP_NAME", "واتساب قُدس — محاكاة WhatsApp Web")
---
<!DOCTYPE html>
<html dir="rtl" lang="ar">
<head>
  <meta charset="utf-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1"/>
  <title>{{ appName }}</title>
  <link rel="stylesheet" href="{{ web.asset('/css/whatsapp.css') }}"/>
</head>
<body>
  <div class="wa-top-strip"></div>
  {% slot %}
  <script src="{{ web.asset('/js/whatsapp.js') }}"></script>
</body>
</html>
''',
        'app/index.qhtml': r'''---
use host:store as db
use lib.whatsapp_seed as seed

var chats = seed.ensureChats()
seed.ensureMessages()
var activeId = req.query("chat", "c1").trim()
var activeChat = db.colFind("wa_chats", activeId)
if activeChat == null and chats.length > 0:
    activeChat = chats[0]
    activeId = activeChat["id"]
if activeChat != null:
    clearPatch = map:
        "unread": 0
    db.colUpdate("wa_chats", activeId, clearPatch)
chats = seed.ensureChats()
messages = seed.messagesForChat(activeId)
---
<div class="wa-shell" id="waShell" data-active-chat="{{ activeId }}">
  <!-- Right Sidebar: Chat List -->
  <aside class="wa-sidebar">
    <div class="wa-bar">
      <div class="wa-me">
        <div class="wa-avatar" style="background:#00a884">أنت</div>
        <span>واتساب قُدس</span>
      </div>
      <div class="wa-actions">
        <button type="button" class="wa-icon-btn" id="waNewChatBtn" title="محادثة جديدة">➕</button>
        <button type="button" class="wa-icon-btn" id="waThemeToggle" title="الوضع الفاتح / الداكن">🌙</button>
        <button type="button" class="wa-icon-btn" id="waSoundToggle" title="صوت الإشعار">🔊</button>
      </div>
    </div>

    <div class="wa-search-wrap">
      <div class="wa-search-box">
        <span>🔍</span>
        <input id="waSearchInput" type="search" placeholder="ابحث أو ابدأ دردشة جديدة..."/>
      </div>
      <div class="wa-filter-chips">
        <button type="button" class="wa-chip active" data-filter="all">الكل</button>
        <button type="button" class="wa-chip" data-filter="unread">غير مقروءة</button>
        <button type="button" class="wa-chip" data-filter="groups">المجموعات</button>
      </div>
    </div>

    <div class="wa-chat-list" id="waChatList">
      {% for c in chats %}
        <a class="wa-chat-item {% if c['id'] == activeId %}active{% endif %}" href="/?chat={{ c['id'] }}" data-chat-id="{{ c['id'] }}">
          <div class="wa-avatar wa-avatar-lg" style="background:{{ c['color'] }}">
            {{ c["avatar"] }}
            {% if c["online"] %}
              <span class="wa-online-dot"></span>
            {% endif %}
          </div>
          <div class="wa-chat-meta">
            <div class="wa-chat-top">
              <span class="wa-chat-name">{{ c["name"] }}</span>
              <span class="wa-chat-time {% if c['unread'] > 0 %}has-unread{% endif %}">{{ c["lastTime"] }}</span>
            </div>
            <div class="wa-chat-bottom">
              <span class="wa-chat-preview">{{ c["lastMsg"] }}</span>
              {% if c["unread"] > 0 %}
                <span class="wa-unread-badge">{{ c["unread"] }}</span>
              {% endif %}
            </div>
          </div>
        </a>
      {% endfor %}
    </div>
  </aside>

  <!-- Active Conversation Pane -->
  <section class="wa-main">
    <div class="wa-bar">
      <div class="wa-chat-header-info" id="waHeaderInfo">
        <button type="button" class="wa-icon-btn wa-back-btn" id="waBackBtn" title="رجوع">→</button>
        <div class="wa-avatar" id="waHeaderAvatar" style="background:{{ activeChat['color'] }}">{{ activeChat["avatar"] }}</div>
        <div>
          <div class="wa-header-title" id="waHeaderName">{{ activeChat["name"] }}</div>
          <div class="wa-header-sub" id="waHeaderSub">{{ activeChat["statusText"] }}</div>
        </div>
      </div>
      <div class="wa-actions">
        <button type="button" class="wa-icon-btn" id="waVoiceCallBtn" title="مكالمة صوتية تجريبية">📞</button>
        <button type="button" class="wa-icon-btn" id="waVideoCallBtn" title="مكالمة فيديو تجريبية">📹</button>
        <button type="button" class="wa-icon-btn" id="waInfoToggle" title="معلومات جهة الاتصال">ℹ️</button>
      </div>
    </div>

    <div class="wa-messages" id="waMessages">
      <div class="wa-date-pill">اليوم</div>
      <div class="wa-enc-banner">
        🔒 هذه محاكاة كاملة لواتساب ويب تعمل محلياً على خادم Quds Web على جهازك — كل الرسائل محفوظة في <code>host:store</code>.
      </div>
      {% for m in messages %}
        <div class="wa-msg-row {% if m['fromMe'] %}out{% else %}in{% endif %}" data-msg-id="{{ m['id'] }}">
          <div class="wa-bubble" title="اضغط للتفاعل بإيموجي">
            {% if not m["fromMe"] and m["sender"] != "" %}
              <div class="wa-sender-name">{{ m["sender"] }}</div>
            {% endif %}
            {% if m["kind"] == "voice" %}
              <div class="wa-voice-card" onclick="this.classList.toggle('playing')">
                <button type="button" class="wa-voice-play">▶</button>
                <div class="wa-waveform">
                  <span style="height:8px"></span><span style="height:16px"></span><span style="height:22px"></span>
                  <span style="height:12px"></span><span style="height:24px"></span><span style="height:18px"></span>
                  <span style="height:10px"></span><span style="height:20px"></span><span style="height:14px"></span>
                  <span style="height:22px"></span><span style="height:9px"></span><span style="height:15px"></span>
                </div>
                <span style="font-size:11.5px;color:var(--wa-muted)">0:08</span>
              </div>
            {% else %}
              <div>{{ m["text"] }}</div>
            {% endif %}
            <div class="wa-bubble-meta">
              <span>{{ m["time"] }}</span>
              {% if m["fromMe"] %}
                <span class="wa-ticks">✓✓</span>
              {% endif %}
            </div>
          </div>
          {% if m["reaction"] != "" %}
            <div class="wa-reaction-pill">{{ m["reaction"] }}</div>
          {% endif %}
        </div>
      {% endfor %}
    </div>

    <!-- Floating Emoji Picker -->
    <div class="wa-popover" id="waEmojiPopover">
      <button type="button" class="wa-emoji-btn">😀</button>
      <button type="button" class="wa-emoji-btn">😂</button>
      <button type="button" class="wa-emoji-btn">😍</button>
      <button type="button" class="wa-emoji-btn">🔥</button>
      <button type="button" class="wa-emoji-btn">👍</button>
      <button type="button" class="wa-emoji-btn">❤️</button>
      <button type="button" class="wa-emoji-btn">🎉</button>
      <button type="button" class="wa-emoji-btn">🚀</button>
      <button type="button" class="wa-emoji-btn">☕</button>
      <button type="button" class="wa-emoji-btn">💻</button>
      <button type="button" class="wa-emoji-btn">✨</button>
      <button type="button" class="wa-emoji-btn">🙏</button>
    </div>

    <!-- Floating Attachment Menu -->
    <div class="wa-popover" id="waAttachPopover" style="flex-direction:column;min-width:205px">
      <button type="button" class="wa-attach-btn" data-kind="photo" data-label="لقطة من مشروع Quds Web">🖼️ إرسال صورة تجريبية</button>
      <button type="button" class="wa-attach-btn" data-kind="voice" data-label="رسالة صوتية">🎙️ إرسال رسالة صوتية</button>
      <button type="button" class="wa-attach-btn" data-kind="location" data-label="القدس الشريف — المركز">📍 مشاركة موقع جغرافي</button>
    </div>

    <form class="wa-composer" id="waComposerForm" method="POST" action="/chat/send">
      <input type="hidden" id="waHiddenChatId" name="chatId" value="{{ activeId }}"/>
      <button type="button" class="wa-icon-btn" id="waEmojiToggle" title="رموز تعبيرية">😊</button>
      <button type="button" class="wa-icon-btn" id="waAttachToggle" title="إرفاق وسائط تجريبية">📎</button>
      <input class="wa-input" id="waMessageInput" name="text" autocomplete="off" placeholder="اكتب رسالة..."/>
      <button type="submit" class="wa-send-btn" title="إرسال">➤</button>
    </form>
  </section>

  <!-- Contact Info Drawer -->
  <aside class="wa-info-drawer" id="waInfoDrawer">
    <div class="wa-bar">
      <span style="font-weight:700">معلومات جهة الاتصال</span>
      <button type="button" class="wa-icon-btn" id="waInfoClose">✕</button>
    </div>
    <div class="wa-info-body">
      <div class="wa-avatar wa-avatar-xl" id="waInfoAvatar" style="background:{{ activeChat['color'] }};margin:0 auto 12px">{{ activeChat["avatar"] }}</div>
      <div style="font-size:18px;font-weight:700" id="waInfoName">{{ activeChat["name"] }}</div>
      <div style="font-size:13px;color:var(--wa-muted);margin-top:4px;direction:ltr" id="waInfoPhone">{{ activeChat["phone"] }}</div>
      <div class="wa-info-card">
        <div style="font-size:12px;color:var(--wa-brand);font-weight:700;margin-bottom:4px">الأخبار / النبذة</div>
        <div id="waInfoBio">{{ activeChat["bio"] }}</div>
      </div>
      <div class="wa-info-card">
        <div style="font-size:12px;color:var(--wa-brand);font-weight:700;margin-bottom:4px">التشفير والمحاكاة</div>
        <div style="font-size:12.5px;color:var(--wa-muted)">محاكاة تعليمية 100% تعمل محلياً عبر Quds Web و<code>/api/chats</code>.</div>
      </div>
    </div>
  </aside>
</div>

<!-- New Simulated Chat Modal -->
<div class="wa-modal-backdrop" id="waNewChatModal">
  <div class="wa-modal">
    <h3 style="margin:0 0 12px">➕ بدء محادثة تجريبية جديدة</h3>
    <form id="waNewChatForm">
      <input class="wa-input" id="waNewChatName" style="width:100%;border:1px solid var(--wa-border);margin-bottom:10px" required placeholder="اسم جهة الاتصال (مثلاً: م. كريم)"/>
      <input class="wa-input" id="waNewChatEmoji" style="width:100%;border:1px solid var(--wa-border);margin-bottom:14px" value="🧑‍🚀" placeholder="رمز رمزي (إيموجي)"/>
      <div style="display:flex;gap:8px;justify-content:flex-end">
        <button type="button" class="wa-chip" id="waNewChatCancel" style="padding:8px 14px">إلغاء</button>
        <button type="submit" class="wa-chip active" style="padding:8px 16px;background:var(--wa-brand);color:#fff">إنشاء المحادثة</button>
      </div>
    </form>
  </div>
</div>

<!-- Simulated Call Modal -->
<div class="wa-modal-backdrop" id="waCallModal">
  <div class="wa-call-box">
    <div style="font-size:13px;opacity:.85;margin-bottom:10px" id="waCallKind">📞 مكالمة صوتية تجريبية</div>
    <div style="font-size:52px;margin:10px 0">🟢</div>
    <div style="font-size:20px;font-weight:700" id="waCallName">أحمد</div>
    <div style="font-size:13.5px;opacity:.8;margin-top:6px" id="waCallTimer">جاري الاتصال...</div>
    <button type="button" class="wa-hangup" id="waHangupBtn" title="إنهاء المكالمة">📵</button>
  </div>
</div>
''',
        'app/chat/send.quds': '''use quds:web as web
use host:store as db
use lib.whatsapp_seed as seed

onPost(req: Object, res: Object):
    seed.ensureChats()
    seed.ensureMessages()
    chatId = req.input("chatId", "c1").toString()
    text = req.input("text", "").toString().trim()
    kind = req.input("kind", "text").toString()
    if text != "" or kind != "text":
        sentMsg = map:
            "seq": seed.nextSeq()
            "chatId": chatId
            "fromMe": true
            "sender": ""
            "kind": kind
            "text": text
            "time": "الآن"
            "reaction": ""
        db.colAdd("wa_messages", sentMsg)
        replyText = seed.smartReplyText(chatId, text, kind)
        var previewText = text
        if replyText != "":
            replyMsg = map:
                "seq": seed.nextSeq()
                "chatId": chatId
                "fromMe": false
                "sender": seed.replySenderName(chatId)
                "kind": "text"
                "text": replyText
                "time": "الآن"
                "reaction": ""
            db.colAdd("wa_messages", replyMsg)
            previewText = replyText
        patch = map:
            "lastMsg": previewText
            "lastTime": "الآن"
            "unread": 0
        db.colUpdate("wa_chats", chatId, patch)
    res.redirect("/?chat=" + chatId)''',
        'routes.quds': '''use quds:web as web
use host:store as db
use lib.whatsapp_seed as seed

apiChats(req: Object, res: Object):
    return map:
        "ok": true
        "chats": seed.ensureChats()

apiMessages(req: Object, res: Object):
    seed.ensureChats()
    chatId = req.query("chat", "c1").toString()
    var chat = db.colFind("wa_chats", chatId)
    if chat != null:
        patch = map:
            "unread": 0
        db.colUpdate("wa_chats", chatId, patch)
        chat = db.colFind("wa_chats", chatId)
    return map:
        "ok": true
        "chat": chat
        "messages": seed.messagesForChat(chatId)

apiSend(req: Object, res: Object):
    seed.ensureChats()
    seed.ensureMessages()
    chatId = req.input("chatId", "c1").toString()
    text = req.input("text", "").toString().trim()
    kind = req.input("kind", "text").toString()
    if text == "" and kind == "text":
        res.status(400)
        return map:
            "ok": false
            "error": "Empty message"
    sentRec = map:
        "seq": seed.nextSeq()
        "chatId": chatId
        "fromMe": true
        "sender": ""
        "kind": kind
        "text": text
        "time": "الآن"
        "reaction": ""
    savedSent = db.colAdd("wa_messages", sentRec)
    var savedReply = null
    var preview = text
    replyText = seed.smartReplyText(chatId, text, kind)
    if replyText != "":
        replyRec = map:
            "seq": seed.nextSeq()
            "chatId": chatId
            "fromMe": false
            "sender": seed.replySenderName(chatId)
            "kind": "text"
            "text": replyText
            "time": "الآن"
            "reaction": ""
        savedReply = db.colAdd("wa_messages", replyRec)
        preview = replyText
    patch = map:
        "lastMsg": preview
        "lastTime": "الآن"
        "unread": 0
    updatedChat = db.colUpdate("wa_chats", chatId, patch)
    return map:
        "ok": true
        "sent": savedSent
        "reply": savedReply
        "chat": updatedChat

apiNewChat(req: Object, res: Object):
    seed.ensureChats()
    seed.ensureMessages()
    name = req.input("name", "").toString().trim()
    avatar = req.input("avatar", "👤").toString().trim()
    if name == "":
        res.status(400)
        return map:
            "ok": false
            "error": "Name required"
    cid = "c" + (10 + db.kvInc("wa_chat_seq", 1)).toString()
    chatRec = map:
        "id": cid
        "name": name
        "avatar": avatar
        "color": "#00a884"
        "phone": "+970 59 555 0199"
        "bio": "محادثة تجريبية جديدة في واتساب قُدس"
        "statusText": "متصل الآن"
        "online": true
        "isGroup": false
        "unread": 0
        "lastMsg": "أهلاً! بدأت محادثة جديدة مع " + name
        "lastTime": "الآن"
    created = db.colAdd("wa_chats", chatRec)
    welcome = map:
        "seq": seed.nextSeq()
        "chatId": cid
        "fromMe": false
        "sender": ""
        "kind": "text"
        "text": "أهلاً بك! أنا " + name + " 👋 جرّب مراسلتي الآن."
        "time": "الآن"
        "reaction": ""
    db.colAdd("wa_messages", welcome)
    return map:
        "ok": true
        "chat": created

router = web.router()
router.get("/api/chats", apiChats)
router.get("/api/messages", apiMessages)
router.post("/api/send", apiSend)
router.post("/api/chats/new", apiNewChat)''',
        'main.quds':
            _buildLightSiteEntryQuds('محاكي واتساب ويب (WhatsApp Web)'),
      },
    );

/// Registered list of the light-themed & simulation Quds Web site templates.
final List<StudioProjectTemplate> lightAndSimWebSiteProjectTemplates = [
  StudioProjectTemplate(
    id: 'quds_web_bootstrap_portal',
    nameAr: 'موقع ويب حي: بوابة أعمال Bootstrap 5 (فاتح)',
    nameEn: 'Live Quds Web: Bootstrap 5 Light Portal',
    subtitleAr:
        'ثيم نهاري فاتح بتنسيق Twitter Bootstrap 5 RTL: لوحة مشاريع، أشرطة تقدم، أسعار، وتذاكر دعم حية',
    subtitleEn:
        'Crisp light Twitter Bootstrap 5 RTL portal with projects dashboard, pricing & live tickets',
    icon: Icons.dashboard_customize_rounded,
    accentColor: const Color(0xFF0D6EFD),
    builder: buildQudsBootstrapPortalWebProject,
  ),
  StudioProjectTemplate(
    id: 'quds_web_whatsapp',
    nameAr: 'موقع ويب حي: محاكي واتساب ويب (WhatsApp)',
    nameEn: 'Live Quds Web: WhatsApp Web Simulator',
    subtitleAr:
        'محاكاة كاملة لشكل واتساب ويب: قائمة دردشات، فقاعات خضراء وعلامتي صح زرقاء، رد تلقائي، صوتيات، ومكالمة تجريبية',
    subtitleEn:
        'Authentic WhatsApp Web simulator with live chats, blue ticks, typing indicator, voice notes & API',
    icon: Icons.chat_rounded,
    accentColor: const Color(0xFF25D366),
    builder: buildQudsWhatsAppSimWebProject,
  ),
];
