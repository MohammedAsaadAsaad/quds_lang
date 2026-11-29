/// Embedded strict-CSP, bilingual (Arabic RTL / English LTR) web dashboard
/// served by `quds web panel` (`qweb panel`).
///
/// Zero external CDN requests and zero inline `<script>` tags so the panel runs
/// cleanly air-gapped under `Content-Security-Policy: script-src 'self'`.
library;

/// HTML shell for `/` (loads `/assets/style.css` and `/assets/app.js`).
const String kQudsPanelIndexHtml = r'''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Quds Web Panel — لوحة إدارة سيرفرات قدس</title>
  <link rel="stylesheet" href="/assets/style.css">
</head>
<body>
  <div id="toast-container" class="toast-container" aria-live="polite"></div>

  <!-- Login View -->
  <main id="login-view" class="login-shell">
    <section class="login-card">
      <div class="brand-row">
        <div class="brand-badge">ق</div>
        <div>
          <h1 data-i18n="appTitle">لوحة إدارة سيرفرات قدس</h1>
          <p class="muted" data-i18n="appSubtitle">Quds Web Control Plane — محمي بالمصادقة الثنائية والتوقيع الرقمي</p>
        </div>
      </div>

      <form id="login-form" class="stack" autocomplete="off">
        <label class="field">
          <span data-i18n="username">اسم المستخدم</span>
          <input id="login-username" type="text" required autocomplete="username" placeholder="admin">
        </label>
        <label class="field">
          <span data-i18n="password">كلمة المرور</span>
          <input id="login-password" type="password" required autocomplete="current-password" placeholder="••••••••••••">
        </label>
        <label id="login-totp-wrap" class="field hidden">
          <span data-i18n="totpCode">رمز المصادقة الثنائية (6 أرقام)</span>
          <input id="login-totp" type="text" inputmode="numeric" maxlength="8" placeholder="123456">
        </label>
        <div id="login-error" class="alert alert-danger hidden"></div>
        <button id="login-submit" type="submit" class="btn btn-primary btn-lg" data-i18n="signIn">تسجيل الدخول</button>
      </form>

      <div class="login-footer">
        <button id="login-lang-toggle" type="button" class="btn btn-ghost btn-sm">English</button>
        <span class="muted small">Zero-Trust • PBKDF2 • 2FA • Ed25519</span>
      </div>
    </section>
  </main>

  <!-- Main Dashboard App -->
  <div id="app-view" class="app-shell hidden">
    <aside class="sidebar">
      <div class="sidebar-brand">
        <div class="brand-badge">ق</div>
        <div>
          <div class="brand-title">Quds Panel</div>
          <div class="brand-sub" id="node-host-label">127.0.0.1</div>
        </div>
      </div>

      <nav class="nav-list">
        <button class="nav-item active" data-tab="overview">
          <span class="nav-dot"></span>
          <span data-i18n="tabOverview">لوحة القيادة</span>
        </button>
        <button class="nav-item" data-tab="servers">
          <span class="nav-dot"></span>
          <span data-i18n="tabServers">السيرفرات والمواقع</span>
        </button>
        <button class="nav-item" data-tab="env">
          <span class="nav-dot"></span>
          <span data-i18n="tabEnv">محرر .env الحي</span>
        </button>
        <button class="nav-item" data-tab="logs">
          <span class="nav-dot"></span>
          <span data-i18n="tabLogs">السجلات الحية</span>
        </button>
        <button class="nav-item" data-tab="security">
          <span class="nav-dot"></span>
          <span data-i18n="tabSecurity">الأمان والأجهزة</span>
        </button>
      </nav>

      <div class="sidebar-footer">
        <div class="user-pill">
          <div class="user-name" id="me-username">-</div>
          <span class="badge badge-role" id="me-role">-</span>
        </div>
        <div class="row gap-xs">
          <button id="lang-toggle" type="button" class="btn btn-ghost btn-sm flex-1">EN</button>
          <button id="logout-btn" type="button" class="btn btn-danger-outline btn-sm flex-1" data-i18n="logout">خروج</button>
        </div>
      </div>
    </aside>

    <main class="main-area">
      <header class="topbar">
        <div>
          <h2 id="page-title" data-i18n="tabOverview">لوحة القيادة</h2>
          <div class="muted small" id="sse-status">● متصل بالبث الحي (SSE)</div>
        </div>
        <div class="row gap-sm">
          <button id="btn-refresh" type="button" class="btn btn-ghost btn-sm" data-i18n="refresh">تحديث</button>
          <button id="btn-open-deploy" type="button" class="btn btn-primary btn-sm" data-min-role="operator" data-i18n="deploySite">+ تشغيل موقع</button>
        </div>
      </header>

      <!-- TAB 1: Overview -->
      <section id="tab-overview" class="tab-panel">
        <div class="kpi-grid">
          <article class="kpi-card">
            <div class="kpi-label" data-i18n="kpiServers">السيرفرات النشطة</div>
            <div class="kpi-value" id="kpi-live-count">0</div>
            <div class="kpi-sub" id="kpi-workers-sub">0 workers</div>
          </article>
          <article class="kpi-card">
            <div class="kpi-label" data-i18n="kpiRequests">إجمالي الطلبات</div>
            <div class="kpi-value" id="kpi-total-req">0</div>
            <div class="kpi-sub" id="kpi-rps-sub">0.0 req/s</div>
          </article>
          <article class="kpi-card">
            <div class="kpi-label" data-i18n="kpiRam">الذاكرة المستهلكة (RSS)</div>
            <div class="kpi-value" id="kpi-ram-mb">0 MB</div>
            <div class="kpi-sub" id="kpi-active-conn">0 اتصال نشط</div>
          </article>
          <article class="kpi-card">
            <div class="kpi-label" data-i18n="kpiCache">نسبة إصابة الكاش</div>
            <div class="kpi-value" id="kpi-cache-hit">0%</div>
            <div class="kpi-sub" id="kpi-gzip-sub">0 مضغوط Gzip</div>
          </article>
          <article class="kpi-card">
            <div class="kpi-label" data-i18n="kpiAlerts">حماية 429 / 503</div>
            <div class="kpi-value" id="kpi-alerts">0</div>
            <div class="kpi-sub" id="kpi-alerts-sub">سليم 100%</div>
          </article>
        </div>

        <div class="charts-grid">
          <article class="card">
            <div class="card-head">
              <h3 data-i18n="chartRamTitle">الذاكرة الحية عبر الزمن (MB)</h3>
              <span class="muted small" id="chart-ram-latest">0 MB</span>
            </div>
            <svg id="chart-ram" class="sparkline" viewBox="0 0 420 110" preserveAspectRatio="none"></svg>
          </article>
          <article class="card">
            <div class="card-head">
              <h3 data-i18n="chartReqTitle">معدل الطلبات الحي (Req/s)</h3>
              <span class="muted small" id="chart-rps-latest">0.0 /s</span>
            </div>
            <svg id="chart-rps" class="sparkline" viewBox="0 0 420 110" preserveAspectRatio="none"></svg>
          </article>
        </div>

        <article class="card">
          <div class="card-head">
            <h3 data-i18n="activeServersQuick">ملخص السيرفرات العاملة</h3>
          </div>
          <div id="overview-servers-list" class="server-cards-grid"></div>
        </article>
      </section>

      <!-- TAB 2: Servers -->
      <section id="tab-servers" class="tab-panel hidden">
        <article class="card">
          <div class="card-head">
            <h3 data-i18n="managedServers">جميع سيرفرات ومواقع قدس</h3>
            <span class="muted small" id="allowed-roots-label"></span>
          </div>
          <div class="table-wrap">
            <table class="data-table">
              <thead>
                <tr>
                  <th data-i18n="colStatus">الحالة</th>
                  <th data-i18n="colEndpoint">العنوان / المنفذ</th>
                  <th data-i18n="colRoot">المسار</th>
                  <th data-i18n="colMetrics">الطلبات / الكاش</th>
                  <th data-i18n="colRam">الذاكرة / التزامن</th>
                  <th data-i18n="colActions">إجراءات</th>
                </tr>
              </thead>
              <tbody id="servers-table-body"></tbody>
            </table>
          </div>
        </article>
      </section>

      <!-- TAB 3: Live .env Editor -->
      <section id="tab-env" class="tab-panel hidden">
        <article class="card">
          <div class="card-head">
            <div>
              <h3 data-i18n="envTitle">محرر ملف .env الحي (Hot-Swap فوري)</h3>
              <p class="muted small" data-i18n="envDesc">التعديلات تُحفظ ذرياً وتُطبّق فوراً بدون إعادة تشغيل السيرفر. الأسرار محمية بنمط الكتابة فقط.</p>
            </div>
            <div class="row gap-sm">
              <select id="env-server-select" class="input-select"></select>
              <button id="env-add-row" type="button" class="btn btn-ghost btn-sm" data-min-role="admin" data-i18n="addKey">+ مفتاح</button>
              <button id="env-save-btn" type="button" class="btn btn-primary btn-sm" data-min-role="admin" data-i18n="saveEnv">حفظ وتطبيق فوري</button>
            </div>
          </div>
          <div id="env-rows" class="env-grid"></div>
        </article>
      </section>

      <!-- TAB 4: Live Logs -->
      <section id="tab-logs" class="tab-panel hidden">
        <article class="card">
          <div class="card-head">
            <h3 data-i18n="logsTitle">بث السجلات الحي (SSE)</h3>
            <div class="row gap-sm wrap">
              <select id="logs-server-select" class="input-select"></select>
              <input id="logs-search" type="search" class="input-sm" placeholder="بحث في السجل...">
              <select id="logs-level" class="input-select">
                <option value="all">الكل</option>
                <option value="error">أخطاء (5xx / ERROR)</option>
                <option value="warn">تحذيرات (429 / 503)</option>
              </select>
              <button id="logs-pause-btn" type="button" class="btn btn-ghost btn-sm">إيقاف مؤقت</button>
              <button id="logs-clear-btn" type="button" class="btn btn-ghost btn-sm">مسح الشاشة</button>
            </div>
          </div>
          <pre id="logs-output" class="log-console"></pre>
        </article>
      </section>

      <!-- TAB 5: Security Center -->
      <section id="tab-security" class="tab-panel hidden">
        <div class="two-col">
          <!-- 2FA & Sessions -->
          <article class="card stack">
            <div class="card-head">
              <h3 data-i18n="sec2faTitle">المصادقة الثنائية (2FA TOTP) والجلسات</h3>
              <span id="totp-status-badge" class="badge">غير مفعّل</span>
            </div>
            <p class="muted small" data-i18n="sec2faDesc">متوافقة مع Google Authenticator وAegis و1Password.</p>
            <div class="row gap-sm wrap">
              <button id="btn-totp-setup" type="button" class="btn btn-primary btn-sm">تفعيل 2FA</button>
              <button id="btn-totp-disable" type="button" class="btn btn-danger-outline btn-sm hidden">تعطيل 2FA</button>
              <button id="btn-panic-revoke" type="button" class="btn btn-danger btn-sm" data-min-role="admin">إلغاء كل الجلسات فوراً</button>
            </div>
            <div id="totp-setup-box" class="callout hidden stack">
              <div class="small"><strong>المفتاح السري (Base32):</strong> <code id="totp-secret-text"></code></div>
              <div class="small"><strong>رابط otpauth:</strong> <code id="totp-uri-text" class="break-all"></code></div>
              <div class="row gap-sm">
                <input id="totp-verify-input" type="text" class="input-sm" maxlength="8" placeholder="أدخل الرمز المكون من 6 أرقام">
                <button id="btn-totp-confirm" type="button" class="btn btn-primary btn-sm">تأكيد التفعيل</button>
              </div>
            </div>

            <hr class="sep">
            <h4 data-i18n="changePassTitle">تغيير كلمة المرور</h4>
            <form id="change-pass-form" class="stack">
              <input id="cur-pass" type="password" class="input-sm" placeholder="كلمة المرور الحالية" required>
              <input id="new-pass" type="password" class="input-sm" placeholder="كلمة المرور الجديدة (10 أحرف فأكثر)" required minlength="10">
              <button type="submit" class="btn btn-ghost btn-sm">تحديث كلمة المرور</button>
            </form>
          </article>

          <!-- Paired Flutter Devices (Ed25519) -->
          <article class="card stack">
            <div class="card-head">
              <h3 data-i18n="devicesTitle">أجهزة تطبيق Quds Control (Ed25519)</h3>
              <button id="btn-create-pairing" type="button" class="btn btn-primary btn-sm" data-min-role="admin">+ ربط جهاز جديد</button>
            </div>
            <p class="muted small" data-i18n="devicesDesc">ربط بدون كلمة مرور عبر رمز لمرة واحدة (90 ثانية) وتوقيع Ed25519 لكل طلب.</p>
            <div id="pairing-box" class="callout hidden stack">
              <div class="small"><strong>رمز الربط (ينتهي خلال 90 ثانية):</strong></div>
              <code id="pairing-code-text" class="break-all"></code>
              <div class="small"><strong>حمولة QR لتطبيق Quds Control:</strong></div>
              <textarea id="pairing-qr-json" class="code-box" rows="4" readonly></textarea>
            </div>
            <div id="devices-list" class="stack"></div>
          </article>
        </div>

        <!-- RBAC Users (Admin) -->
        <article class="card stack" data-min-role="admin">
          <div class="card-head">
            <h3 data-i18n="usersTitle">المستخدمون والصلاحيات (RBAC)</h3>
          </div>
          <form id="create-user-form" class="row gap-sm wrap">
            <input id="new-user-name" type="text" class="input-sm" placeholder="اسم المستخدم (مثل ops1)" required>
            <input id="new-user-pass" type="password" class="input-sm" placeholder="كلمة مرور قوية (10+)" required minlength="10">
            <select id="new-user-role" class="input-select">
              <option value="viewer">Viewer (مراقبة فقط)</option>
              <option value="operator">Operator (تشغيل/إيقاف)</option>
              <option value="admin">Admin (إدارة كاملة)</option>
            </select>
            <button type="submit" class="btn btn-primary btn-sm">إضافة مستخدم</button>
          </form>
          <div id="users-list" class="stack"></div>
        </article>

        <!-- Append-Only Audit Log -->
        <article class="card stack">
          <div class="card-head">
            <h3 data-i18n="auditTitle">سجل التدقيق الأمني (Append-Only Audit Log)</h3>
            <button id="btn-refresh-audit" type="button" class="btn btn-ghost btn-sm">تحديث السجل</button>
          </div>
          <div class="table-wrap">
            <table class="data-table">
              <thead>
                <tr>
                  <th>الوقت (UTC)</th>
                  <th>الحدث</th>
                  <th>الفاعل</th>
                  <th>الدور</th>
                  <th>IP</th>
                  <th>الهدف / التفاصيل</th>
                </tr>
              </thead>
              <tbody id="audit-table-body"></tbody>
            </table>
          </div>
        </article>
      </section>
    </main>
  </div>

  <!-- Deploy Site Modal -->
  <div id="deploy-modal" class="modal hidden">
    <div class="modal-card stack">
      <div class="card-head">
        <h3>تشغيل موقع قدس جديد</h3>
        <button type="button" class="btn btn-ghost btn-sm" data-close-modal="deploy-modal">✕</button>
      </div>
      <form id="deploy-form" class="stack">
        <label class="field">
          <span>مجلد المشروع (ضمن المسارات المسموحة)</span>
          <input id="deploy-dir" type="text" required placeholder="/var/www/my_quds_site">
        </label>
        <div class="row gap-sm">
          <label class="field flex-1">
            <span>المنفذ (Port)</span>
            <input id="deploy-port" type="number" min="1024" max="65535" value="8080" required>
          </label>
          <label class="field flex-1">
            <span>عدد العمال (Workers)</span>
            <input id="deploy-workers" type="number" min="1" max="64" value="1">
          </label>
        </div>
        <div class="row gap-sm">
          <label class="field flex-1">
            <span>الوضع</span>
            <select id="deploy-mode" class="input-select">
              <option value="full">Full Web + API</option>
              <option value="api">API Only</option>
            </select>
          </label>
          <label class="field flex-1">
            <span>حد الذاكرة MB (0 = بلا حد)</span>
            <input id="deploy-mem" type="number" min="0" value="512">
          </label>
        </div>
        <label class="row gap-xs">
          <input id="deploy-prod" type="checkbox" checked>
          <span>وضع الإنتاج (Production + Gzip + Security Headers)</span>
        </label>
        <div class="row gap-sm">
          <button type="submit" class="btn btn-primary flex-1">تشغيل الآن</button>
          <button type="button" class="btn btn-ghost" data-close-modal="deploy-modal">إلغاء</button>
        </div>
      </form>
    </div>
  </div>

  <!-- Reverse Proxy / systemd Templates Modal -->
  <div id="templates-modal" class="modal hidden">
    <div class="modal-card modal-lg stack">
      <div class="card-head">
        <h3>قوالب النشر الإنتاجي (systemd • Caddy • Nginx)</h3>
        <button type="button" class="btn btn-ghost btn-sm" data-close-modal="templates-modal">✕</button>
      </div>
      <div class="stack">
        <label class="small"><strong>systemd Service</strong></label>
        <textarea id="tpl-systemd" class="code-box" rows="7" readonly></textarea>
        <label class="small"><strong>Caddyfile (HTTPS تلقائي)</strong></label>
        <textarea id="tpl-caddy" class="code-box" rows="5" readonly></textarea>
        <label class="small"><strong>Nginx Reverse Proxy</strong></label>
        <textarea id="tpl-nginx" class="code-box" rows="8" readonly></textarea>
      </div>
    </div>
  </div>

  <script src="/assets/app.js"></script>
</body>
</html>
''';

/// Stylesheet served at `/assets/style.css`.
const String kQudsPanelStyleCss = r'''
:root {
  --bg: #0b101b;
  --surface: #121928;
  --surface-2: #182235;
  --border: rgba(148, 163, 184, 0.16);
  --text: #e2e8f0;
  --muted: #94a3b8;
  --primary: #10b981;
  --primary-hover: #059669;
  --accent: #38bdf8;
  --danger: #ef4444;
  --warn: #f59e0b;
  --radius: 12px;
  --font: system-ui, -apple-system, "Segoe UI", Tahoma, sans-serif;
  --mono: ui-monospace, "Cascadia Code", Consolas, monospace;
}

* { box-sizing: border-box; }
html, body {
  margin: 0;
  padding: 0;
  background: radial-gradient(circle at top right, #132238 0%, var(--bg) 55%);
  color: var(--text);
  font-family: var(--font);
  min-height: 100vh;
}

.hidden { display: none !important; }
.muted { color: var(--muted); }
.small { font-size: 0.84rem; }
.break-all { word-break: break-all; }
.stack { display: flex; flex-direction: column; gap: 12px; }
.row { display: flex; align-items: center; }
.wrap { flex-wrap: wrap; }
.gap-xs { gap: 6px; }
.gap-sm { gap: 10px; }
.flex-1 { flex: 1; }
.sep { border: none; border-top: 1px solid var(--border); margin: 4px 0; }

/* Login */
.login-shell {
  min-height: 100vh;
  display: grid;
  place-items: center;
  padding: 20px;
}
.login-card {
  width: 100%;
  max-width: 440px;
  background: rgba(18, 25, 40, 0.92);
  border: 1px solid var(--border);
  border-radius: 18px;
  padding: 28px;
  box-shadow: 0 24px 60px rgba(0, 0, 0, 0.45);
}
.brand-row { display: flex; align-items: center; gap: 14px; margin-bottom: 22px; }
.brand-row h1 { margin: 0; font-size: 1.3rem; }
.brand-row p { margin: 4px 0 0; font-size: 0.85rem; }
.brand-badge {
  width: 44px; height: 44px; border-radius: 12px;
  background: linear-gradient(135deg, var(--primary), var(--accent));
  color: #06131a; font-weight: 800; font-size: 1.4rem;
  display: grid; place-items: center; flex-shrink: 0;
}
.login-footer {
  margin-top: 18px;
  display: flex; align-items: center; justify-content: space-between;
}

/* App Shell */
.app-shell {
  display: grid;
  grid-template-columns: 250px 1fr;
  min-height: 100vh;
}
.sidebar {
  background: rgba(15, 22, 36, 0.96);
  border-inline-end: 1px solid var(--border);
  padding: 20px 14px;
  display: flex;
  flex-direction: column;
  gap: 18px;
}
.sidebar-brand { display: flex; align-items: center; gap: 12px; padding: 0 6px; }
.brand-title { font-weight: 700; font-size: 1.05rem; }
.brand-sub { color: var(--muted); font-size: 0.78rem; font-family: var(--mono); }
.nav-list { display: flex; flex-direction: column; gap: 6px; flex: 1; }
.nav-item {
  display: flex; align-items: center; gap: 10px;
  background: transparent; border: 1px solid transparent;
  color: var(--muted); padding: 10px 12px; border-radius: 10px;
  cursor: pointer; font-size: 0.94rem; text-align: start;
  transition: all 0.15s ease;
}
.nav-item:hover { background: var(--surface-2); color: var(--text); }
.nav-item.active {
  background: rgba(16, 185, 129, 0.14);
  border-color: rgba(16, 185, 129, 0.35);
  color: #a7f3d0; font-weight: 600;
}
.nav-dot {
  width: 8px; height: 8px; border-radius: 50%;
  background: currentColor; opacity: 0.6;
}
.sidebar-footer { display: flex; flex-direction: column; gap: 10px; border-top: 1px solid var(--border); padding-top: 14px; }
.user-pill { display: flex; align-items: center; justify-content: space-between; padding: 0 4px; }
.user-name { font-weight: 600; font-size: 0.92rem; }

.main-area { padding: 20px 26px; display: flex; flex-direction: column; gap: 18px; overflow-x: hidden; }
.topbar { display: flex; align-items: center; justify-content: space-between; gap: 12px; }
.topbar h2 { margin: 0; font-size: 1.35rem; }

/* Cards & Grids */
.kpi-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(185px, 1fr)); gap: 14px; }
.kpi-card, .card {
  background: rgba(18, 25, 40, 0.88);
  border: 1px solid var(--border);
  border-radius: var(--radius);
  padding: 16px 18px;
}
.kpi-label { color: var(--muted); font-size: 0.82rem; }
.kpi-value { font-size: 1.7rem; font-weight: 700; margin: 6px 0 4px; font-variant-numeric: tabular-nums; }
.kpi-sub { color: var(--muted); font-size: 0.8rem; }

.charts-grid, .two-col { display: grid; grid-template-columns: repeat(auto-fit, minmax(320px, 1fr)); gap: 14px; }
.tab-panel { display: flex; flex-direction: column; gap: 16px; }
.card-head { display: flex; align-items: center; justify-content: space-between; gap: 10px; margin-bottom: 12px; flex-wrap: wrap; }
.card-head h3 { margin: 0; font-size: 1.02rem; }
.sparkline { width: 100%; height: 110px; background: rgba(11, 16, 27, 0.55); border-radius: 8px; }

.server-cards-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(270px, 1fr)); gap: 12px; }
.mini-server {
  background: var(--surface-2); border: 1px solid var(--border);
  border-radius: 10px; padding: 14px; display: flex; flex-direction: column; gap: 8px;
}

/* Inputs & Buttons */
.field { display: flex; flex-direction: column; gap: 6px; font-size: 0.88rem; }
input[type="text"], input[type="password"], input[type="number"], input[type="search"], .input-select, .code-box {
  background: #0d1422; border: 1px solid var(--border); color: var(--text);
  border-radius: 8px; padding: 9px 12px; font-size: 0.9rem; font-family: inherit;
}
.input-sm { padding: 7px 10px !important; font-size: 0.85rem !important; }
.code-box { font-family: var(--mono); font-size: 0.8rem; width: 100%; resize: vertical; }
input:focus, select:focus { outline: 2px solid rgba(16, 185, 129, 0.45); border-color: var(--primary); }

.btn {
  border: 1px solid transparent; border-radius: 8px; padding: 8px 14px;
  cursor: pointer; font-weight: 600; font-size: 0.88rem; font-family: inherit;
  transition: all 0.14s ease;
}
.btn-lg { padding: 11px 16px; font-size: 0.95rem; }
.btn-sm { padding: 6px 10px; font-size: 0.8rem; }
.btn-primary { background: var(--primary); color: #04130e; }
.btn-primary:hover { background: var(--primary-hover); color: #ecfdf5; }
.btn-ghost { background: var(--surface-2); color: var(--text); border-color: var(--border); }
.btn-ghost:hover { border-color: rgba(148, 163, 184, 0.4); }
.btn-danger { background: var(--danger); color: #fff; }
.btn-danger-outline { background: transparent; color: #fca5a5; border-color: rgba(239, 68, 68, 0.4); }
.btn-danger-outline:hover { background: rgba(239, 68, 68, 0.15); }

/* Badges & Tables */
.badge {
  display: inline-block; padding: 3px 9px; border-radius: 999px;
  font-size: 0.75rem; font-weight: 600; background: var(--surface-2); color: var(--muted);
}
.badge-ok { background: rgba(16, 185, 129, 0.18); color: #6ee7b7; }
.badge-stop { background: rgba(148, 163, 184, 0.18); color: #cbd5e1; }
.badge-warn { background: rgba(245, 158, 11, 0.2); color: #fcd34d; }
.badge-danger { background: rgba(239, 68, 68, 0.2); color: #fca5a5; }
.badge-role { background: rgba(56, 189, 248, 0.18); color: #7dd3fc; }

.table-wrap { overflow-x: auto; }
.data-table { width: 100%; border-collapse: collapse; font-size: 0.86rem; }
.data-table th, .data-table td {
  padding: 10px 10px; text-align: start; border-bottom: 1px solid var(--border);
  vertical-align: middle;
}
.data-table th { color: var(--muted); font-weight: 600; font-size: 0.78rem; }

/* Env Editor */
.env-grid { display: flex; flex-direction: column; gap: 8px; }
.env-row { display: grid; grid-template-columns: 240px 1fr auto; gap: 8px; align-items: center; }

/* Logs Console */
.log-console {
  background: #070b13; border: 1px solid var(--border); border-radius: 10px;
  padding: 14px; min-height: 360px; max-height: 62vh; overflow: auto;
  font-family: var(--mono); font-size: 0.8rem; line-height: 1.5;
  direction: ltr; text-align: left; white-space: pre-wrap; word-break: break-word;
}
.log-err { color: #fca5a5; }
.log-warn { color: #fcd34d; }
.log-ok { color: #86efac; }

/* Callouts, Alerts, Modals, Toasts */
.callout {
  background: rgba(56, 189, 248, 0.08);
  border: 1px solid rgba(56, 189, 248, 0.28);
  border-radius: 10px; padding: 12px;
}
.alert { padding: 10px 12px; border-radius: 8px; font-size: 0.86rem; }
.alert-danger { background: rgba(239, 68, 68, 0.15); border: 1px solid rgba(239, 68, 68, 0.4); color: #fecaca; }

.modal {
  position: fixed; inset: 0; background: rgba(4, 8, 15, 0.72);
  display: grid; place-items: center; padding: 20px; z-index: 40;
}
.modal-card {
  width: 100%; max-width: 480px; background: var(--surface);
  border: 1px solid var(--border); border-radius: 14px; padding: 22px;
}
.modal-lg { max-width: 680px; }

.toast-container { position: fixed; bottom: 18px; inset-inline-end: 18px; display: flex; flex-direction: column; gap: 8px; z-index: 50; }
.toast {
  background: var(--surface-2); border: 1px solid var(--border);
  border-inline-start: 4px solid var(--primary); padding: 10px 14px;
  border-radius: 8px; font-size: 0.86rem; box-shadow: 0 12px 30px rgba(0, 0, 0, 0.4);
}
.toast.err { border-inline-start-color: var(--danger); }

.item-row {
  display: flex; align-items: center; justify-content: space-between; gap: 10px;
  background: var(--surface-2); border: 1px solid var(--border);
  border-radius: 8px; padding: 10px 12px;
}

@media (max-width: 860px) {
  .app-shell { grid-template-columns: 1fr; }
  .sidebar { border-inline-end: none; border-bottom: 1px solid var(--border); }
  .env-row { grid-template-columns: 1fr; }
}
''';

/// Client application logic served at `/assets/app.js` (strict CSP compliant).
const String kQudsPanelAppJs = r'''
(() => {
  'use strict';

  const state = {
    lang: 'ar',
    user: null,
    csrfToken: '',
    servers: [],
    allowedRoots: [],
    history: [],
    eventSource: null,
    logSource: null,
    logsPaused: false,
    logLines: [],
    activeTab: 'overview',
  };

  const roleLevels = { viewer: 1, operator: 2, admin: 3 };
  const $ = (id) => document.getElementById(id);

  function canAtLeast(minRole) {
    if (!state.user) return false;
    return (roleLevels[state.user.role] || 0) >= (roleLevels[minRole] || 99);
  }

  function toast(msg, isError = false) {
    const box = $('toast-container');
    const el = document.createElement('div');
    el.className = 'toast' + (isError ? ' err' : '');
    el.textContent = msg;
    box.appendChild(el);
    setTimeout(() => el.remove(), 4200);
  }

  async function api(path, opts = {}) {
    const headers = Object.assign({}, opts.headers || {});
    if (opts.body !== undefined) {
      headers['Content-Type'] = 'application/json';
    }
    if (opts.method && opts.method !== 'GET' && state.csrfToken) {
      headers['X-Quds-CSRF'] = state.csrfToken;
    }
    const res = await fetch(path, {
      method: opts.method || 'GET',
      credentials: 'same-origin',
      headers,
      body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
    });
    const text = await res.text();
    let data = {};
    try { data = text ? JSON.parse(text) : {}; } catch (_) { data = { raw: text }; }
    if (!res.ok) {
      throw new Error(data.error || ('HTTP ' + res.status));
    }
    return data;
  }

  function applyRoleVisibility() {
    document.querySelectorAll('[data-min-role]').forEach((el) => {
      const req = el.getAttribute('data-min-role');
      el.classList.toggle('hidden', !canAtLeast(req));
    });
  }

  function toggleLang() {
    state.lang = state.lang === 'ar' ? 'en' : 'ar';
    document.documentElement.lang = state.lang;
    document.documentElement.dir = state.lang === 'ar' ? 'rtl' : 'ltr';
    $('lang-toggle').textContent = state.lang === 'ar' ? 'EN' : 'عربي';
    $('login-lang-toggle').textContent = state.lang === 'ar' ? 'English' : 'العربية';
  }

  function switchTab(tab) {
    state.activeTab = tab;
    document.querySelectorAll('.nav-item').forEach((b) => {
      b.classList.toggle('active', b.getAttribute('data-tab') === tab);
    });
    document.querySelectorAll('.tab-panel').forEach((p) => {
      p.classList.toggle('hidden', p.id !== 'tab-' + tab);
    });
    if (tab === 'env') loadSelectedEnv();
    if (tab === 'logs') connectLogStream();
    if (tab === 'security') loadSecurityData();
  }

  function renderSparkline(svgId, values, strokeColor) {
    const svg = $(svgId);
    if (!svg) return;
    while (svg.firstChild) svg.removeChild(svg.firstChild);
    if (!values.length) return;
    const w = 420, h = 110, pad = 10;
    const max = Math.max(1, ...values);
    const step = values.length > 1 ? (w - pad * 2) / (values.length - 1) : 0;
    const pts = values.map((v, i) => {
      const x = pad + i * step;
      const y = h - pad - ((v / max) * (h - pad * 2));
      return `${x.toFixed(1)},${y.toFixed(1)}`;
    });
    const poly = document.createElementNS('http://www.w3.org/2000/svg', 'polyline');
    poly.setAttribute('fill', 'none');
    poly.setAttribute('stroke', strokeColor);
    poly.setAttribute('stroke-width', '2.5');
    poly.setAttribute('points', pts.join(' '));
    svg.appendChild(poly);
  }

  function updateOverview(overview) {
    const s = overview.summary || {};
    $('kpi-live-count').textContent = String(s.liveServers || 0);
    $('kpi-workers-sub').textContent = `${s.totalWorkers || 0} workers • ${s.savedSites || 0} saved`;
    $('kpi-total-req').textContent = String(s.totalRequests || 0);
    $('kpi-rps-sub').textContent = `${(s.requestsPerSec || 0).toFixed(1)} req/s`;
    $('kpi-ram-mb').textContent = `${(s.totalRssMb || 0).toFixed(1)} MB`;
    $('kpi-active-conn').textContent = `${s.activeConnections || 0} active`;
    $('kpi-cache-hit').textContent = `${(s.cacheHitRatePct || 0).toFixed(1)}%`;
    $('kpi-gzip-sub').textContent = `${s.compressedResponses || 0} gzip`;
    const alerts = (s.rateLimited429 || 0) + (s.overloaded503 || 0) + (s.memoryShed503 || 0);
    $('kpi-alerts').textContent = String(alerts);
    $('kpi-alerts-sub').textContent = alerts === 0
      ? 'OK (0)'
      : `429:${s.rateLimited429 || 0} • 503:${(s.overloaded503 || 0) + (s.memoryShed503 || 0)}`;

    const hist = overview.history || [];
    const rams = hist.map((p) => Number(p.rssMb || 0));
    const rpss = hist.map((p) => Number(p.rps || 0));
    $('chart-ram-latest').textContent = `${(rams[rams.length - 1] || 0).toFixed(1)} MB`;
    $('chart-rps-latest').textContent = `${(rpss[rpss.length - 1] || 0).toFixed(1)} /s`;
    renderSparkline('chart-ram', rams, '#10b981');
    renderSparkline('chart-rps', rpss, '#38bdf8');
  }

  function renderServers(servers, allowedRoots) {
    state.servers = servers || [];
    state.allowedRoots = allowedRoots || state.allowedRoots;
    $('allowed-roots-label').textContent = state.allowedRoots.length
      ? 'Allowed: ' + state.allowedRoots.join(' | ')
      : '';

    const quick = $('overview-servers-list');
    quick.textContent = '';
    const tbody = $('servers-table-body');
    tbody.textContent = '';

    const envSel = $('env-server-select');
    const logSel = $('logs-server-select');
    const prevEnv = envSel.value;
    const prevLog = logSel.value;
    envSel.textContent = '';
    logSel.textContent = '';

    if (!state.servers.length) {
      const empty = document.createElement('div');
      empty.className = 'muted small';
      empty.textContent = 'لا توجد سيرفرات قدس نشطة حالياً — اضغط «+ تشغيل موقع» للبدء.';
      quick.appendChild(empty);
      return;
    }

    state.servers.forEach((srv) => {
      const target = String(srv.port || srv.id);
      const opt1 = document.createElement('option');
      opt1.value = target;
      opt1.textContent = `:${srv.port} — ${srv.rootDir}`;
      envSel.appendChild(opt1);

      if (srv.running) {
        const opt2 = document.createElement('option');
        opt2.value = target;
        opt2.textContent = `:${srv.port} (PID ${srv.pid})`;
        logSel.appendChild(opt2);

        const card = document.createElement('div');
        card.className = 'mini-server';
        const head = document.createElement('div');
        head.className = 'row';
        head.style.justifyContent = 'space-between';
        const title = document.createElement('strong');
        title.textContent = `${srv.host}:${srv.port}`;
        const badge = document.createElement('span');
        badge.className = 'badge badge-ok';
        badge.textContent = `LIVE • PID ${srv.pid}`;
        head.append(title, badge);
        const pathEl = document.createElement('div');
        pathEl.className = 'muted small break-all';
        pathEl.textContent = srv.rootDir;
        const statsEl = document.createElement('div');
        statsEl.className = 'small';
        statsEl.textContent = `RAM: ${srv.rssMb} MB | Req: ${srv.totalRequests} | Cache: ${srv.cacheVersion}`;
        card.append(head, pathEl, statsEl);
        quick.appendChild(card);
      }

      const tr = document.createElement('tr');
      const tdStatus = document.createElement('td');
      const st = document.createElement('span');
      st.className = 'badge ' + (srv.running ? 'badge-ok' : 'badge-stop');
      st.textContent = srv.running ? `LIVE (${srv.pid})` : 'STOPPED';
      tdStatus.appendChild(st);

      const tdEnd = document.createElement('td');
      tdEnd.textContent = `${srv.host}:${srv.port} (${srv.mode})`;

      const tdRoot = document.createElement('td');
      tdRoot.className = 'small break-all';
      tdRoot.textContent = srv.rootDir;

      const tdMet = document.createElement('td');
      tdMet.className = 'small';
      tdMet.textContent = srv.running
        ? `${srv.totalRequests} req • ${srv.cacheHits} hits • ${srv.cacheVersion}`
        : '-';

      const tdRam = document.createElement('td');
      tdRam.className = 'small';
      tdRam.textContent = srv.running
        ? `${srv.rssMb} / ${srv.maxMemoryMb || '∞'} MB • ${srv.activeConnections}/${srv.maxConcurrentRequests}`
        : '-';

      const tdAct = document.createElement('td');
      const actRow = document.createElement('div');
      actRow.className = 'row gap-xs wrap';

      if (canAtLeast('operator')) {
        if (srv.running) {
          const btnStop = document.createElement('button');
          btnStop.className = 'btn btn-danger-outline btn-sm';
          btnStop.textContent = 'إيقاف';
          btnStop.onclick = () => serverAction(target, 'stop');

          const btnRestart = document.createElement('button');
          btnRestart.className = 'btn btn-ghost btn-sm';
          btnRestart.textContent = 'إعادة تشغيل';
          btnRestart.onclick = () => serverAction(target, 'restart');

          const btnBump = document.createElement('button');
          btnBump.className = 'btn btn-ghost btn-sm';
          btnBump.textContent = 'تحديث الكاش';
          btnBump.onclick = () => bumpCache(target);

          actRow.append(btnRestart, btnBump, btnStop);
        } else {
          const btnStart = document.createElement('button');
          btnStart.className = 'btn btn-primary btn-sm';
          btnStart.textContent = 'تشغيل';
          btnStart.onclick = () => startSavedSite(srv);
          actRow.append(btnStart);
        }
      }

      const btnTpl = document.createElement('button');
      btnTpl.className = 'btn btn-ghost btn-sm';
      btnTpl.textContent = 'Nginx/systemd';
      btnTpl.onclick = () => openTemplates(target);
      actRow.append(btnTpl);

      tdAct.appendChild(actRow);
      tr.append(tdStatus, tdEnd, tdRoot, tdMet, tdRam, tdAct);
      tbody.appendChild(tr);
    });

    if (prevEnv && [...envSel.options].some((o) => o.value === prevEnv)) envSel.value = prevEnv;
    if (prevLog && [...logSel.options].some((o) => o.value === prevLog)) logSel.value = prevLog;
  }

  async function serverAction(target, action) {
    try {
      await api(`/api/servers/${encodeURIComponent(target)}/${action}`, { method: 'POST', body: {} });
      toast(`تم تنفيذ ${action} على المنفذ ${target}`);
      await refreshAll();
    } catch (e) {
      toast(e.message, true);
    }
  }

  async function bumpCache(target) {
    const version = 'v' + Math.floor(Date.now() / 1000);
    try {
      const r = await api(`/api/servers/${encodeURIComponent(target)}/bump-cache`, {
        method: 'POST',
        body: { version },
      });
      toast(`تم تحديث الكاش -> ${r.cacheVersion}`);
      await refreshAll();
    } catch (e) {
      toast(e.message, true);
    }
  }

  async function startSavedSite(srv) {
    try {
      await api('/api/servers/start', {
        method: 'POST',
        body: {
          rootDir: srv.rootDir,
          port: srv.port,
          host: srv.host || '127.0.0.1',
          mode: srv.mode || 'full',
          workers: srv.workers || 1,
          production: Boolean(srv.production),
        },
      });
      toast(`تم تشغيل الموقع على المنفذ ${srv.port}`);
      await refreshAll();
    } catch (e) {
      toast(e.message, true);
    }
  }

  async function openTemplates(target) {
    try {
      const data = await api(`/api/deploy/templates?target=${encodeURIComponent(target)}`);
      $('tpl-systemd').value = data.systemd || '';
      $('tpl-caddy').value = data.caddy || '';
      $('tpl-nginx').value = data.nginx || '';
      $('templates-modal').classList.remove('hidden');
    } catch (e) {
      toast(e.message, true);
    }
  }

  async function loadSelectedEnv() {
    const target = $('env-server-select').value;
    const container = $('env-rows');
    container.textContent = '';
    if (!target) return;
    try {
      const data = await api(`/api/servers/${encodeURIComponent(target)}/env`);
      (data.entries || []).forEach((item) => appendEnvRow(item.key, item.value, item.secret));
      if (!(data.entries || []).length) {
        appendEnvRow('QUDS_WEB_MAX_MEMORY_MB', '512', false);
        appendEnvRow('QUDS_WEB_MAX_CONCURRENT_REQUESTS', '256', false);
      }
    } catch (e) {
      toast(e.message, true);
    }
  }

  function appendEnvRow(key = '', value = '', isSecret = false) {
    const row = document.createElement('div');
    row.className = 'env-row';
    const kIn = document.createElement('input');
    kIn.type = 'text';
    kIn.value = key;
    kIn.placeholder = 'QUDS_WEB_...';
    const vIn = document.createElement('input');
    vIn.type = isSecret ? 'password' : 'text';
    vIn.value = value;
    vIn.placeholder = isSecret ? '•••••••• (write-only)' : 'value';
    const del = document.createElement('button');
    del.type = 'button';
    del.className = 'btn btn-danger-outline btn-sm';
    del.textContent = 'حذف';
    del.onclick = () => row.remove();
    row.append(kIn, vIn, del);
    $('env-rows').appendChild(row);
  }

  async function saveSelectedEnv() {
    const target = $('env-server-select').value;
    if (!target) return;
    const updates = {};
    $('env-rows').querySelectorAll('.env-row').forEach((row) => {
      const inputs = row.querySelectorAll('input');
      const k = inputs[0].value.trim();
      if (k) updates[k] = inputs[1].value;
    });
    try {
      const res = await api(`/api/servers/${encodeURIComponent(target)}/env`, {
        method: 'PUT',
        body: { updates },
      });
      toast(`تم حفظ .env وتطبيقه فوراً (${(res.changedKeys || []).length} تعديلات)`);
      await loadSelectedEnv();
    } catch (e) {
      toast(e.message, true);
    }
  }

  function renderLogLines() {
    const out = $('logs-output');
    const q = $('logs-search').value.trim().toLowerCase();
    const lvl = $('logs-level').value;
    out.textContent = '';
    for (const line of state.logLines) {
      if (q && !line.toLowerCase().includes(q)) continue;
      if (lvl === 'error' && !/(5\d\d|error|fatal|exception)/i.test(line)) continue;
      if (lvl === 'warn' && !/(429|503|warn|overload|memory)/i.test(line)) continue;
      const span = document.createElement('div');
      if (/(5\d\d|fatal|error)/i.test(line)) span.className = 'log-err';
      else if (/(429|503|warn)/i.test(line)) span.className = 'log-warn';
      else if (/\b200\b/.test(line)) span.className = 'log-ok';
      span.textContent = line;
      out.appendChild(span);
    }
    out.scrollTop = out.scrollHeight;
  }

  function connectLogStream() {
    if (state.logSource) { state.logSource.close(); state.logSource = null; }
    const target = $('logs-server-select').value;
    if (!target) {
      $('logs-output').textContent = 'اختر سيرفراً نشطاً لعرض السجلات الحية.';
      return;
    }
    state.logLines = [];
    renderLogLines();
    const es = new EventSource(`/api/servers/${encodeURIComponent(target)}/logs/stream`);
    es.onmessage = (ev) => {
      if (state.logsPaused) return;
      try {
        const d = JSON.parse(ev.data);
        if (d.line) {
          state.logLines.push(d.line);
          if (state.logLines.length > 600) state.logLines.shift();
          renderLogLines();
        }
      } catch (_) {}
    };
    state.logSource = es;
  }

  async function loadSecurityData() {
    if (!state.user) return;
    $('totp-status-badge').textContent = state.user.totpEnabled ? 'مفعّل ✓' : 'غير مفعّل';
    $('totp-status-badge').className = 'badge ' + (state.user.totpEnabled ? 'badge-ok' : 'badge-warn');
    $('btn-totp-disable').classList.toggle('hidden', !state.user.totpEnabled);

    try {
      const devData = await api('/api/devices');
      const dList = $('devices-list');
      dList.textContent = '';
      (devData.devices || []).forEach((d) => {
        const row = document.createElement('div');
        row.className = 'item-row';
        const info = document.createElement('div');
        info.innerHTML = '';
        const name = document.createElement('strong');
        name.textContent = `${d.name} (${d.role})`;
        const meta = document.createElement('div');
        meta.className = 'muted small';
        meta.textContent = `FP: ${d.fingerprint} • ${d.revoked ? 'REVOKED' : ('Last IP: ' + (d.lastIp || '-'))}`;
        info.append(name, meta);
        row.appendChild(info);
        if (!d.revoked && canAtLeast('admin')) {
          const btn = document.createElement('button');
          btn.className = 'btn btn-danger-outline btn-sm';
          btn.textContent = 'إلغاء';
          btn.onclick = async () => {
            await api(`/api/devices/${encodeURIComponent(d.id)}`, { method: 'DELETE' });
            toast('تم إلغاء الجهاز');
            loadSecurityData();
          };
          row.appendChild(btn);
        }
        dList.appendChild(row);
      });
    } catch (_) {}

    if (canAtLeast('admin')) {
      try {
        const uData = await api('/api/users');
        const uList = $('users-list');
        uList.textContent = '';
        (uData.users || []).forEach((u) => {
          const row = document.createElement('div');
          row.className = 'item-row';
          const info = document.createElement('div');
          info.textContent = `${u.username} — ${u.role} ${u.totpEnabled ? '[2FA]' : ''}`;
          row.appendChild(info);
          if (u.username !== state.user.username) {
            const btn = document.createElement('button');
            btn.className = 'btn btn-danger-outline btn-sm';
            btn.textContent = 'حذف';
            btn.onclick = async () => {
              await api(`/api/users/${encodeURIComponent(u.username)}`, { method: 'DELETE' });
              toast('تم حذف المستخدم');
              loadSecurityData();
            };
            row.appendChild(btn);
          }
          uList.appendChild(row);
        });
      } catch (_) {}
    }

    try {
      const aData = await api('/api/audit?limit=50');
      const tbody = $('audit-table-body');
      tbody.textContent = '';
      (aData.entries || []).forEach((e) => {
        const tr = document.createElement('tr');
        [
          e.timestampIso || '',
          `${e.ok ? '✓' : '✕'} ${e.event}`,
          `${e.actor} (${e.actorType})`,
          e.role || '',
          e.ip || '',
          [e.target, e.detail].filter(Boolean).join(' — '),
        ].forEach((val) => {
          const td = document.createElement('td');
          td.className = 'small';
          td.textContent = val;
          tr.appendChild(td);
        });
        tbody.appendChild(tr);
      });
    } catch (_) {}
  }

  function connectTelemetrySse() {
    if (state.eventSource) state.eventSource.close();
    const es = new EventSource('/api/events/stream');
    es.onopen = () => { $('sse-status').textContent = '● متصل بالبث الحي (SSE)'; };
    es.onerror = () => { $('sse-status').textContent = '○ إعادة الاتصال بالبث الحي...'; };
    es.onmessage = (ev) => {
      try {
        const data = JSON.parse(ev.data);
        if (data.overview) updateOverview(data.overview);
        if (data.servers) renderServers(data.servers, data.allowedRoots);
      } catch (_) {}
    };
    state.eventSource = es;
  }

  async function refreshAll() {
    const [ov, sv] = await Promise.all([api('/api/overview'), api('/api/servers')]);
    updateOverview(ov);
    renderServers(sv.servers || [], sv.allowedRoots || []);
  }

  async function enterApp(meData) {
    state.user = meData.user;
    state.csrfToken = meData.csrfToken || '';
    $('me-username').textContent = state.user.username;
    $('me-role').textContent = state.user.role;
    $('node-host-label').textContent = location.host;
    $('login-view').classList.add('hidden');
    $('app-view').classList.remove('hidden');
    applyRoleVisibility();
    await refreshAll();
    connectTelemetrySse();
  }

  function leaveApp() {
    if (state.eventSource) state.eventSource.close();
    if (state.logSource) state.logSource.close();
    state.user = null;
    state.csrfToken = '';
    $('app-view').classList.add('hidden');
    $('login-view').classList.remove('hidden');
    $('login-password').value = '';
    $('login-totp').value = '';
  }

  // Event wiring
  $('login-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    $('login-error').classList.add('hidden');
    try {
      const data = await api('/api/auth/login', {
        method: 'POST',
        body: {
          username: $('login-username').value.trim(),
          password: $('login-password').value,
          totpCode: $('login-totp').value.trim(),
        },
      });
      if (data.requiresTotp) {
        $('login-totp-wrap').classList.remove('hidden');
        $('login-totp').focus();
        return;
      }
      await enterApp(data);
    } catch (err) {
      $('login-error').textContent = err.message;
      $('login-error').classList.remove('hidden');
    }
  });

  $('logout-btn').addEventListener('click', async () => {
    try { await api('/api/auth/logout', { method: 'POST', body: {} }); } catch (_) {}
    leaveApp();
  });

  $('lang-toggle').addEventListener('click', toggleLang);
  $('login-lang-toggle').addEventListener('click', toggleLang);
  $('btn-refresh').addEventListener('click', () => refreshAll().catch((e) => toast(e.message, true)));

  document.querySelectorAll('.nav-item').forEach((btn) => {
    btn.addEventListener('click', () => switchTab(btn.getAttribute('data-tab')));
  });

  document.querySelectorAll('[data-close-modal]').forEach((btn) => {
    btn.addEventListener('click', () => {
      $(btn.getAttribute('data-close-modal')).classList.add('hidden');
    });
  });

  $('btn-open-deploy').addEventListener('click', () => {
    if (state.allowedRoots.length && !$('deploy-dir').value) {
      $('deploy-dir').value = state.allowedRoots[0];
    }
    $('deploy-modal').classList.remove('hidden');
  });

  $('deploy-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      await api('/api/servers/start', {
        method: 'POST',
        body: {
          rootDir: $('deploy-dir').value.trim(),
          port: Number($('deploy-port').value),
          workers: Number($('deploy-workers').value) || 1,
          mode: $('deploy-mode').value,
          maxMemoryMb: Number($('deploy-mem').value) || 0,
          production: $('deploy-prod').checked,
        },
      });
      $('deploy-modal').classList.add('hidden');
      toast('تم تشغيل السيرفر بنجاح');
      await refreshAll();
    } catch (err) {
      toast(err.message, true);
    }
  });

  $('env-server-select').addEventListener('change', loadSelectedEnv);
  $('env-add-row').addEventListener('click', () => appendEnvRow('', '', false));
  $('env-save-btn').addEventListener('click', saveSelectedEnv);

  $('logs-server-select').addEventListener('change', connectLogStream);
  $('logs-search').addEventListener('input', renderLogLines);
  $('logs-level').addEventListener('change', renderLogLines);
  $('logs-pause-btn').addEventListener('click', () => {
    state.logsPaused = !state.logsPaused;
    $('logs-pause-btn').textContent = state.logsPaused ? 'استئناف' : 'إيقاف مؤقت';
  });
  $('logs-clear-btn').addEventListener('click', () => { state.logLines = []; renderLogLines(); });

  $('btn-totp-setup').addEventListener('click', async () => {
    try {
      const r = await api('/api/auth/totp/setup', { method: 'POST', body: {} });
      $('totp-secret-text').textContent = r.secret;
      $('totp-uri-text').textContent = r.provisioningUri;
      $('totp-setup-box').classList.remove('hidden');
    } catch (e) { toast(e.message, true); }
  });

  $('btn-totp-confirm').addEventListener('click', async () => {
    try {
      await api('/api/auth/totp/enable', {
        method: 'POST',
        body: { code: $('totp-verify-input').value.trim() },
      });
      state.user.totpEnabled = true;
      $('totp-setup-box').classList.add('hidden');
      toast('تم تفعيل المصادقة الثنائية بنجاح');
      loadSecurityData();
    } catch (e) { toast(e.message, true); }
  });

  $('btn-totp-disable').addEventListener('click', async () => {
    try {
      await api('/api/auth/totp/disable', { method: 'POST', body: {} });
      state.user.totpEnabled = false;
      toast('تم تعطيل المصادقة الثنائية');
      loadSecurityData();
    } catch (e) { toast(e.message, true); }
  });

  $('btn-panic-revoke').addEventListener('click', async () => {
    try {
      await api('/api/auth/revoke-all', { method: 'POST', body: {} });
      toast('تم إلغاء جميع الجلسات');
      leaveApp();
    } catch (e) { toast(e.message, true); }
  });

  $('change-pass-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      await api('/api/auth/password', {
        method: 'POST',
        body: { currentPassword: $('cur-pass').value, newPassword: $('new-pass').value },
      });
      $('cur-pass').value = '';
      $('new-pass').value = '';
      toast('تم تحديث كلمة المرور بنجاح');
    } catch (err) { toast(err.message, true); }
  });

  $('btn-create-pairing').addEventListener('click', async () => {
    try {
      const r = await api('/api/pairing/create', {
        method: 'POST',
        body: { role: 'admin', label: 'Quds Control Flutter' },
      });
      $('pairing-code-text').textContent = r.pairingCode;
      $('pairing-qr-json').value = JSON.stringify(r.qrPayload, null, 2);
      $('pairing-box').classList.remove('hidden');
      toast('تم إنشاء رمز ربط صالح لمدة 90 ثانية');
    } catch (e) { toast(e.message, true); }
  });

  $('create-user-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      await api('/api/users', {
        method: 'POST',
        body: {
          username: $('new-user-name').value.trim(),
          password: $('new-user-pass').value,
          role: $('new-user-role').value,
        },
      });
      $('new-user-name').value = '';
      $('new-user-pass').value = '';
      toast('تمت إضافة المستخدم');
      loadSecurityData();
    } catch (err) { toast(err.message, true); }
  });

  $('btn-refresh-audit').addEventListener('click', loadSecurityData);

  // Check active session on boot
  api('/api/auth/me')
    .then((me) => enterApp(me))
    .catch(() => leaveApp());
})();
''';
