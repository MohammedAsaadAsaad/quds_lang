/// Complete Multi-Folder Medical & Biomedical Simulation Projects for Quds Studio:
/// 1. `med_icu_bedside_monitor` — 3-Trace Live ICU Bedside Monitor (ECG + ABP + SpO2 + BMP X-Ray + Audio)
/// 2. `med_surgical_robot_arm` — Finger-Interactive Robotic Surgery Arm (Da Vinci IK + Vessel Safety + Audio)
/// 3. `med_pharma_dosing_lab` — Clinical Pharmacology Dosing Lab (2D PK + 3D Safety Surface + Drug DB)
/// 4. `med_emergency_triage_app` — 5-Screen Standalone ER Triage & NEWS2 Early Warning App
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ---------------------------------------------------------------------------
// Procedural 24-bit Medical BMP Assets (Radiograph & ECG Banner)
// ---------------------------------------------------------------------------

Uint8List _buildChestXrayBmp() {
  const w = 36;
  const h = 24;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      final dx = (x - w * 0.5).abs();
      final dy = (y - h * 0.52).abs();
      // Spine down the middle (bright bone)
      if (dx <= 1.6 && y >= 2 && y <= h - 3) {
        return [215, 228, 242];
      }
      // Left & right lung fields (darker air cavities with subtle ribs)
      final inLung = dx >= 3.5 && dx <= 13.0 && dy <= 8.5;
      if (inLung) {
        final rib = (y % 4 == 0) ? 45 : 0;
        return [32 + rib, 48 + rib, 64 + rib];
      }
      // Outer ribcage silhouette
      if (dx <= 14.5 && dy <= 9.5) {
        return [135, 155, 175];
      }
      return [10, 16, 28];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

Uint8List _buildMedicalCrossBmp() {
  const w = 32;
  const h = 20;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      final inV = x >= 13 && x <= 18 && y >= 3 && y <= 16;
      final inH = x >= 9 && x <= 22 && y >= 8 && y <= 11;
      if (inV || inH) return [244, 63, 94];
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) return [56, 189, 248];
      return [15, 23, 42];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

// ---------------------------------------------------------------------------
// Project 1: 3-Trace Live ICU Bedside Monitor + Chest X-Ray BMP + Audio
// ---------------------------------------------------------------------------

QudsWorkspace buildIcuBedsideMonitorProject() {
  return QudsWorkspace(
    name: 'med_icu_bedside_monitor',
    entryPoint: 'main.quds',
    binaryAssets: {
      'assets/chest_xray.bmp': _buildChestXrayBmp(),
    },
    files: {
      'assets/icu_protocols.json': '''
{
  "مستقر": {"hr": 74.0, "sys": 118.0, "dia": 76.0, "spo2": 99.0, "rr": 14.0, "temp": 36.8, "note": "علامات حيوية طبيعية — متابعة روتينية"},
  "تسرع قلبي": {"hr": 142.0, "sys": 104.0, "dia": 68.0, "spo2": 96.0, "rr": 22.0, "temp": 37.2, "note": "تسرّع فوق بطيني SVT — راقب تخطيط القلب وحضّر الأدينوزين"},
  "نقص أكسجة": {"hr": 118.0, "sys": 126.0, "dia": 82.0, "spo2": 84.0, "rr": 28.0, "temp": 37.5, "note": "⚠️ هبوط حاد في SpO2 — ارفع FiO2 وفحص مجرى الهواء فورًا"},
  "صدمة إنتانية": {"hr": 134.0, "sys": 78.0, "dia": 46.0, "spo2": 91.0, "rr": 26.0, "temp": 39.4, "note": "🚨 صدمة إنتانية — سوائل وريدية + رافع ضغط + مضاد حيوي فوري"}
}
''',
      'physiology/waveforms.quds': r'''
use quds:math as math

ecgSample(tau: double, hr: double) -> double:
    freq = hr / 60.0
    var ph = (tau * freq) % 1.0
    if ph < 0.0:
        ph = ph + 1.0
    pW = 0.16 * math.exp(-((ph - 0.16) * (ph - 0.16)) / 0.0014)
    qW = -0.20 * math.exp(-((ph - 0.27) * (ph - 0.27)) / 0.0003)
    rW = 1.45 * math.exp(-((ph - 0.30) * (ph - 0.30)) / 0.00025)
    sW = -0.38 * math.exp(-((ph - 0.33) * (ph - 0.33)) / 0.0003)
    tW = 0.32 * math.exp(-((ph - 0.56) * (ph - 0.56)) / 0.0038)
    return pW + qW + rW + sW + tW

abpSample(tau: double, hr: double, sys: double, dia: double) -> double:
    freq = hr / 60.0
    var ph = ((tau - 0.08) * freq) % 1.0
    if ph < 0.0:
        ph = ph + 1.0
    sysPeak = math.exp(-((ph - 0.22) * (ph - 0.22)) / 0.012)
    dicrotic = 0.42 * math.exp(-((ph - 0.48) * (ph - 0.48)) / 0.024)
    amp = (sys - dia) / 55.0
    return (sysPeak + dicrotic) * amp

plethSample(tau: double, hr: double, spo2: double) -> double:
    freq = hr / 60.0
    var ph = ((tau - 0.14) * freq) % 1.0
    if ph < 0.0:
        ph = ph + 1.0
    p1 = math.exp(-((ph - 0.25) * (ph - 0.25)) / 0.016)
    p2 = 0.36 * math.exp(-((ph - 0.54) * (ph - 0.54)) / 0.025)
    return (p1 + p2) * (spo2 / 100.0)
''',
      'main.quds': r'''
use quds:assets as assets
use quds:viz as viz
use quds:audio as audio
use physiology.waveforms as wf

viz.animate(fps: 24, duration: 12.0)
t = viz.time()

caseName = viz.select("case", ["مستقر", "تسرع قلبي", "نقص أكسجة", "صدمة إنتانية"], value: "مستقر", label: "حالة المريض")
o2Flow = viz.slider("o2", min: 0.0, max: 15.0, value: 4.0, label: "تدفق الأكسجين (L/min)")

cases = assets.readJson("assets/icu_protocols.json")
c = cases[caseName]
hr = c["hr"]
sys = c["sys"]
dia = c["dia"]
var spo2 = c["spo2"] + o2Flow * 0.45
if spo2 > 100.0:
    spo2 = 100.0
rr = c["rr"]
temp = c["temp"]
mapVal = dia + (sys - dia) / 3.0

# State-reactive clinical audio: synced heartbeat + critical alarm
beatPh = (t * (hr / 60.0)) % 1.0
if beatPh < 0.07:
    audio.sfx("heartbeat", volume: 0.55)
if spo2 < 90.0 or sys < 85.0:
    if beatPh > 0.50 and beatPh < 0.58:
        audio.sfx("alarm", volume: 0.65)

s = viz.scene(
    title: "مرقاب العناية المركزة ICU (ECG + ABP + SpO2) — " + caseName,
    bounds: [-8.0, 8.0, -5.2, 5.2],
    grid: true,
    axes: false
)

ecgPts = []
abpPts = []
plethPts = []
for i in 0..95:
    x = -7.6 + i * 0.16
    tau = t - (95 - i) * 0.028
    ecgPts.add([x, 2.7 + wf.ecgSample(tau, hr)])
    abpPts.add([x, -0.4 + wf.abpSample(tau, hr, sys, dia) * 1.15])
    plethPts.add([x, -3.7 + wf.plethSample(tau, hr, spo2) * 1.15])

s.curve("ecg_ii", ecgPts, color: "#10B981", strokeWidth: 2.5)
s.label("lbl_ecg", [-6.1, 4.5], "Lead II ECG (mV)", color: "#10B981")

s.curve("abp_wave", abpPts, color: "#F43F5E", strokeWidth: 2.4)
s.label("lbl_abp", [-5.8, 1.35], "ضغط شرياني ABP (mmHg)", color: "#F43F5E")

s.curve("pleth_wave", plethPts, color: "#38BDF8", strokeWidth: 2.4)
s.label("lbl_pleth", [-5.8, -1.9], "موجة الأكسجة Pleth SpO2", color: "#38BDF8")

s.readout("HR", hr, unit: "BPM", color: "#10B981")
s.readout("MAP", mapVal, unit: "mmHg", color: "#F43F5E")
s.readout("SpO2", spo2, unit: "%", color: "#38BDF8")
s.readout("Temp", temp, unit: "°C", color: "#F59E0B")
s.render()

assets.renderImage("assets/chest_xray.bmp", title: "صورة الأشعة الصدرية (Chest X-Ray)")

clinicalCard = map:
    "الحالة السريرية": caseName
    "ضغط الدم": sys.toString() + " / " + dia.toString() + " mmHg"
    "التنفس RR": rr.toString() + " /min"
    "البروتوكول العلاجي": c["note"]

viz.form(clinicalCard, title: "مذكرة العناية المركزة (ICU Protocol)")
''',
    },
  );
}

// ---------------------------------------------------------------------------
// Project 2: Finger-Interactive Robotic Surgery Arm (2-DOF IK + Vessel Safety)
// ---------------------------------------------------------------------------

QudsWorkspace buildSurgicalRobotArmProject() {
  return QudsWorkspace(
    name: 'med_surgical_robot_arm',
    entryPoint: 'main.quds',
    binaryAssets: {
      'assets/laparoscopy_banner.bmp': _buildMedicalCrossBmp(),
    },
    files: {
      'assets/organ_map.json': '''
{
  "tumors": [
    {"x": 2.4, "y": 1.8, "r": 0.65},
    {"x": -1.8, "y": 2.4, "r": 0.55},
    {"x": 1.6, "y": -0.6, "r": 0.60}
  ],
  "artery": {"x": 0.2, "y": 1.1, "r": 0.85}
}
''',
      'kinematics/ik_solver.quds': r'''
use quds:math as math

solveElbow(tx: double, ty: double, l1: double, l2: double) -> List:
    # Base mounted at (0, -4.6)
    bx = 0.0
    by = -4.6
    var dx = tx - bx
    var dy = ty - by
    var d = math.sqrt(dx * dx + dy * dy)
    if d < 0.4:
        d = 0.4
    maxReach = l1 + l2 - 0.05
    if d > maxReach:
        dx = dx * (maxReach / d)
        dy = dy * (maxReach / d)
        d = maxReach
    cosA = (l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d)
    var clamped = cosA
    if clamped > 1.0:
        clamped = 1.0
    if clamped < -1.0:
        clamped = -1.0
    baseAngle = math.atan2(dy, dx)
    a1 = baseAngle + math.acos(clamped)
    ex = bx + l1 * math.cos(a1)
    ey = by + l1 * math.sin(a1)
    return [ex, ey, bx + dx, by + dy]
''',
      'main.quds': r'''
use quds:assets as assets
use quds:math as math
use quds:viz as viz
use quds:audio as audio
use kinematics.ik_solver as ik

viz.animate(fps: 24, duration: 15.0)
ptr = viz.pointer()
damping = viz.slider("filter", min: 0.15, max: 0.85, value: 0.45, label: "فلتر إزالة الارتعاش")
ablateOn = viz.toggle("laser", value: true, label: "تفعيل ليزر الاستئصال")

organ = assets.readJson("assets/organ_map.json")
tumors = organ["tumors"]
artery = organ["artery"]

var tipX = viz.state("tipX", 1.8)
var tipY = viz.state("tipY", 1.2)
var ablatedCount = viz.state("ablatedCount", 0)

if ptr.down:
    # Tremor-filtered robotic tele-operation toward finger position
    tipX = tipX + (ptr.x - tipX) * damping
    tipY = tipY + (ptr.y - tipY) * damping
    viz.setState("tipX", tipX)
    viz.setState("tipY", tipY)

solved = ik.solveElbow(tipX, tipY, 4.4, 4.0)
ex = solved[0]
ey = solved[1]
fx = solved[2]
fy = solved[3]

# Artery safety margin check
adx = fx - artery["x"]
ady = fy - artery["y"]
distArtery = math.sqrt(adx * adx + ady * ady) - artery["r"]
var arteryWarning = false
if distArtery < 0.45:
    arteryWarning = true
    audio.sfx("alarm", volume: 0.7)

# Check if robotic laser tip is inside any tumor nodule
var onTumor = false
var i = 0
while i < tumors.length:
    tm = tumors[i]
    tdx = fx - tm["x"]
    tdy = fy - tm["y"]
    if math.sqrt(tdx * tdx + tdy * tdy) <= tm["r"]:
        onTumor = true
    i = i + 1

if onTumor and ablateOn and ptr.down:
    ablatedCount = ablatedCount + 1
    viz.setState("ablatedCount", ablatedCount)
    audio.sfx("laser", volume: 0.45)

s = viz.scene(
    title: "الذراع الجراحية الروبوتية (اسحب بإصبعك لتوجيه الليزر وتجنب الشريان)",
    bounds: [-6.0, 6.0, -5.0, 5.0],
    grid: true,
    axes: false
)

# Organ boundary
s.circle("organ_field", [0.4, 1.0], 3.8, stroke: "#64748B", fill: "#1E1B2E")

# Critical Blood Vessel (Artery — DO NOT TOUCH!)
var artCol = "#F43F5E"
if arteryWarning:
    artCol = "#FACC15"
s.circle("artery", [artery["x"], artery["y"]], artery["r"], stroke: artCol, fill: "#7F1D1D")
s.label("lbl_art", [artery["x"], artery["y"]], "شريان رئيسي ⚠️", color: "#FCA5A5")

# Tumor Nodules
var k = 0
while k < tumors.length:
    tm = tumors[k]
    s.circle("tumor_" + k.toString(), [tm["x"], tm["y"]], tm["r"], stroke: "#A855F7", fill: "#3B0764")
    k = k + 1

# Robotic Arm Links (Base -> Elbow -> Micro End-Effector)
s.segment("link1", [0.0, -4.6], [ex, ey], color: "#38BDF8", strokeWidth: 7.0)
s.segment("link2", [ex, ey], [fx, fy], color: "#E2E8F0", strokeWidth: 4.8)
s.point("base_joint", 0.0, -4.6, color: "#0EA5E9", radius: 8.0)
s.point("elbow_joint", ex, ey, color: "#F59E0B", radius: 6.5)

var tipCol = "#10B981"
if arteryWarning:
    tipCol = "#F43F5E"
else if onTumor and ablateOn:
    tipCol = "#FACC15"
s.circle("laser_spot", [fx, fy], 0.32, stroke: tipCol, fill: tipCol)

s.readout("ArteryDist", distArtery * 10.0, unit: "mm", color: artCol)
s.readout("LaserHits", ablatedCount * 1.0, unit: "pts", color: "#10B981")
s.readout("Filter", damping * 100.0, unit: "%", color: "#38BDF8")
s.render()
assets.renderImage("assets/laparoscopy_banner.bmp", title: "وحدة المنظار الجراحي الروبوتي")
''',
    },
  );
}

// ---------------------------------------------------------------------------
// Project 3: Clinical Pharmacology & Renal Dosing Lab (2D + 3D + Table)
// ---------------------------------------------------------------------------

QudsWorkspace buildPharmaDosingLabProject() {
  return QudsWorkspace(
    name: 'med_pharma_dosing_lab',
    entryPoint: 'main.quds',
    files: {
      'assets/drugs_db.json': '''
{
  "Amoxicillin (مضاد حيوي)": {"vd": 24.0, "baseHl": 2.2, "mec": 4.0, "mtc": 35.0, "stdDose": 500.0, "interval": 8.0},
  "Vancomycin (وريدي حرج)": {"vd": 42.0, "baseHl": 6.5, "mec": 10.0, "mtc": 22.0, "stdDose": 1000.0, "interval": 12.0},
  "Ibuprofen (مسكن التهاب)": {"vd": 14.0, "baseHl": 2.5, "mec": 12.0, "mtc": 55.0, "stdDose": 400.0, "interval": 6.0},
  "Digoxin (قلبي دقيق)": {"vd": 350.0, "baseHl": 36.0, "mec": 0.6, "mtc": 2.0, "stdDose": 250.0, "interval": 24.0}
}
''',
      'pk/compartment_model.quds': r'''
use quds:math as math

simulatePk(dose: double, intervalH: double, vd: double, hl: double, hours: int) -> List:
    ke = 0.69315 / hl
    ka = 1.35
    out = []
    var step = 0
    while step <= hours * 2:
        t = step * 0.5
        var c = 0.0
        var dt0 = 0.0
        while dt0 <= t:
            dt = t - dt0
            term = (dose * ka / (vd * (ka - ke))) * (math.exp(-ke * dt) - math.exp(-ka * dt))
            if term > 0.0:
                c = c + term
            dt0 = dt0 + intervalH
        out.add(c)
        step = step + 1
    return out
''',
      'main.quds': r'''
use quds:assets as assets
use quds:math as math
use quds:viz as viz
use pk.compartment_model as pk

drugName = viz.select("drug", ["Amoxicillin (مضاد حيوي)", "Vancomycin (وريدي حرج)", "Ibuprofen (مسكن التهاب)", "Digoxin (قلبي دقيق)"], value: "Vancomycin (وريدي حرج)", label: "الدواء")
weightKg = viz.slider("weight", min: 40.0, max: 120.0, value: 72.0, label: "وزن المريض (kg)")
renalPct = viz.slider("gfr", min: 25.0, max: 120.0, value: 90.0, label: "كفاءة الكلى GFR (%)")
doseScale = viz.slider("scale", min: 0.5, max: 1.6, value: 1.0, label: "معامل الجرعة")

db = assets.readJson("assets/drugs_db.json")
d = db[drugName]
effDose = d["stdDose"] * doseScale
effVd = d["vd"] * (weightKg / 70.0)
effHl = d["baseHl"] * (100.0 / renalPct)
intervalH = d["interval"]
mec = d["mec"]
mtc = d["mtc"]

conc = pk.simulatePk(effDose, intervalH, effVd, effHl, 48)
xs = []
var cMax = 0.0
var cTrough = conc[conc.length - 1]
var i = 0
while i < conc.length:
    xs.add(i * 0.5)
    if conc[i] > cMax:
        cMax = conc[i]
    i = i + 1

var status = "آمن وفعّال ضمن النافذة العلاجية ✓"
if cMax > mtc:
    status = "⚠️ خطر سميّة (Cmax تجاوز MTC) — خفّض الجرعة أو وسّع الفترة!"
else if cMax < mec:
    status = "⬇️ جرعة دون الحد العلاجي (تحت MEC)"

c = viz.chart(
    title: "منحنى البلازما السريري — " + drugName,
    subtitle: "عمر النصف المعدّل حسب الكلى: " + effHl.toStringAsFixed(1) + " ساعة",
    theme: "midnight",
    interactive: true,
    animate: true
)
c.axes(xLabel: "الزمن (ساعة)", yLabel: "التركيز (mg/L)", yMin: 0.0)
c.area(xs, conc, name: "تركيز البلازما", color: "#38BDF8", secondaryColor: "#8B5CF6", width: 2.6, opacity: 0.30)
c.hline(mec, text: "الحد الفعّال MEC", color: "#10B981", dashed: true)
c.hline(mtc, text: "عتبة السميّة MTC", color: "#F43F5E", dashed: true)
c.render()

# 3D Safety Surface: Steady-State Concentration vs Dose & Renal Clearance
safetySurf(doseMul: double, gfrVal: double) -> double:
    hlLocal = d["baseHl"] * (100.0 / gfrVal)
    keLocal = 0.69315 / hlLocal
    return (d["stdDose"] * doseMul) / (effVd * keLocal * intervalH)

c3 = viz.chart3d(
    title: "سطح الأمان الدوائي 3D (الجرعة × كفاءة الكلى)",
    theme: "midnight",
    colorMap: "coolwarm",
    shading: "contour",
    interactive: true,
    animate: false
)
c3.axes(xLabel: "معامل الجرعة", yLabel: "كفاءة الكلى %", zLabel: "التركيز المستقر")
c3.surface(safetySurf, xMin: 0.5, xMax: 1.6, yMin: 30.0, yMax: 120.0, steps: 14)
c3.render()

verdictMap = map:
    "الدواء": drugName
    "الجرعة الفعّالة": effDose.toStringAsFixed(0) + " mg كل " + intervalH.toStringAsFixed(0) + "h"
    "ذروة التركيز Cmax": cMax.toStringAsFixed(2) + " mg/L"
    "التركيز عند 48h": cTrough.toStringAsFixed(2) + " mg/L"
    "التقييم السريري": status

viz.form(verdictMap, title: "قرار الصيدلة السريرية")
''',
    },
  );
}

// ---------------------------------------------------------------------------
// Project 4: 5-Screen Standalone ER Triage & NEWS2 Clinical App
// ---------------------------------------------------------------------------

QudsWorkspace buildEmergencyTriageAppProject() {
  return QudsWorkspace(
    name: 'med_emergency_triage_app',
    entryPoint: 'main.quds',
    binaryAssets: {
      'assets/er_badge.bmp': _buildMedicalCrossBmp(),
    },
    files: {
      'assets/er_cases.json': '''
[
  {"id": "ER-101", "name": "خالد منصور (58 سنة)", "complaint": "ألم صدري ضاغط + تعرّق", "hr": 124, "spo2": 91, "bp": 94, "level": "أحمر فوري (ESI-1)", "color": "#F43F5E"},
  {"id": "ER-102", "name": "سارة العلي (34 سنة)", "complaint": "ضيق تنفس حاد وصفير صدري", "hr": 112, "spo2": 88, "bp": 118, "level": "برتقالي عاجل (ESI-2)", "color": "#F97316"},
  {"id": "ER-103", "name": "عمر الحسن (19 سنة)", "complaint": "كسر في الساعد الأيمن", "hr": 88, "spo2": 99, "bp": 122, "level": "أصفر متوسط (ESI-3)", "color": "#F59E0B"},
  {"id": "ER-104", "name": "نور الدين (41 سنة)", "complaint": "التهاب حلق خفيف وحرارة 37.8", "hr": 78, "spo2": 99, "bp": 120, "level": "أخضر مستقر (ESI-4)", "color": "#10B981"}
]
''',
      'ui/med_kit.quds': r'''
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

computeNews2(hr: int, spo2: int, sysBp: int) -> int:
    var score = 0
    if hr >= 131 or hr <= 40:
        score = score + 3
    else if hr >= 111:
        score = score + 2
    else if hr >= 91 or hr <= 50:
        score = score + 1
    if spo2 <= 91:
        score = score + 3
    else if spo2 <= 93:
        score = score + 2
    else if spo2 <= 95:
        score = score + 1
    if sysBp <= 90 or sysBp >= 220:
        score = score + 3
    else if sysBp <= 100:
        score = score + 2
    else if sysBp <= 110:
        score = score + 1
    return score
''',
      'main.quds': r'''
use quds:viz as viz
use quds:assets as assets
use quds:audio as audio
use ui.med_kit as kit

route = viz.route("dashboard")
param = viz.routeParam()
ev = viz.event()

var hr = viz.state("hr", 118)
var spo2 = viz.state("spo2", 90)
var sysBp = viz.state("sysBp", 96)
var codeBlue = viz.state("codeBlue", false)
var lastSeq = viz.state("lastSeq", 0)

if ev.seq > lastSeq:
    lastSeq = ev.seq
    viz.setState("lastSeq", lastSeq)
    if ev.id == "btn_hr_up":
        hr = hr + 10
        viz.setState("hr", hr)
        audio.sfx("heartbeat", volume: 0.6)
    else if ev.id == "btn_hr_dn":
        hr = hr - 10
        viz.setState("hr", hr)
        audio.sfx("heartbeat", volume: 0.5)
    else if ev.id == "btn_o2_up":
        spo2 = spo2 + 3
        if spo2 > 100:
            spo2 = 100
        viz.setState("spo2", spo2)
        audio.sfx("success", volume: 0.5)
    else if ev.id == "btn_o2_dn":
        spo2 = spo2 - 3
        if spo2 < 75:
            spo2 = 75
        viz.setState("spo2", spo2)
        audio.sfx("alarm", volume: 0.65)
    else if ev.id == "btn_code_blue":
        codeBlue = not codeBlue
        viz.setState("codeBlue", codeBlue)
        if codeBlue:
            audio.sfx("alarm", volume: 0.8)
        else:
            audio.sfx("success", volume: 0.6)
    else:
        audio.sfx("click", volume: 0.45)

cases = assets.readJson("assets/er_cases.json")
news2 = kit.computeNews2(hr, spo2, sysBp)

var triageTone = "success"
var triageText = "أخضر مستقر (NEWS2 = " + news2.toString() + ")"
if news2 >= 7:
    triageTone = "error"
    triageText = "🚨 أحمر حرج فوري (NEWS2 = " + news2.toString() + ") — استدعاء فريق الإنعاش!"
else if news2 >= 5:
    triageTone = "warning"
    triageText = "⚠️ برتقالي عاجل (NEWS2 = " + news2.toString() + ") — تقييم طبي خلال 10 دقائق"

tabs = [
    kit.tabItem("dashboard", "الطوارئ", "home", ""),
    kit.tabItem("patients", "المرضى", "people", "4"),
    kit.tabItem("triage", "حاسبة NEWS2", "heart", news2.toString()),
    kit.tabItem("protocols", "البروتوكولات", "book", "")
]

app = viz.app(
    title: "طوارئ قدس · ER Triage & NEWS2",
    route: route,
    accent: "#F43F5E",
    tabs: tabs
)

if route == "patients":
    app.hero(title: "قائمة فرز حالات الطوارئ", subtitle: "مرتّبة حسب الأولوية السريرية ESI", badge: "4 حالات")
    var i = 0
    while i < cases.length:
        pt = cases[i]
        app.card(
            id: "pt_" + pt["id"],
            title: pt["name"],
            subtitle: pt["complaint"] + " · HR " + pt["hr"].toString() + " · SpO2 " + pt["spo2"].toString() + "%",
            badge: pt["level"],
            icon: "heart",
            color: pt["color"],
            navTo: "case_detail",
            navParam: pt["id"]
        )
        i = i + 1
else if route == "case_detail":
    var chosen = cases[0]
    var j = 0
    while j < cases.length:
        if cases[j]["id"] == param:
            chosen = cases[j]
        j = j + 1
    app.hero(title: chosen["name"], subtitle: chosen["complaint"], badge: chosen["level"])
    app.stats([
        kit.statItem("النبض", chosen["hr"].toString() + " BPM", "#F43F5E"),
        kit.statItem("الأكسجة", chosen["spo2"].toString() + "%", "#38BDF8"),
        kit.statItem("الضغط", chosen["bp"].toString() + " mmHg", "#F59E0B")
    ])
    app.button(id: "btn_go_triage", label: "فتح حاسبة الإنذار المبكر NEWS2", navTo: "triage", primary: true, color: "#F43F5E")
else if route == "triage":
    app.hero(title: "حاسبة الإنذار المبكر NEWS2", subtitle: "تقييم فوري لدرجة الخطورة السريرية", badge: "Score " + news2.toString())
    app.alert(triageText, tone: triageTone)
    app.stats([
        kit.statItem("النبض HR", hr.toString() + " BPM", "#F43F5E"),
        kit.statItem("الأكسجة SpO2", spo2.toString() + "%", "#38BDF8"),
        kit.statItem("الضغط الانقباضي", sysBp.toString(), "#F59E0B")
    ])
    app.rowButtons([
        kit.rowBtn("btn_hr_up", "النبض +10", "#F43F5E", true),
        kit.rowBtn("btn_hr_dn", "النبض -10", "#38BDF8", false)
    ])
    app.rowButtons([
        kit.rowBtn("btn_o2_up", "SpO2 +3%", "#10B981", true),
        kit.rowBtn("btn_o2_dn", "SpO2 -3%", "#F59E0B", false)
    ])
else if route == "protocols":
    app.hero(title: "بروتوكولات الطوارئ السريعة", subtitle: "ACLS · Sepsis-6 · Stroke Fast-Track", badge: "ER Guide")
    app.card(id: "pr_1", title: "بروتوكول الإنعاش القلبي ACLS", subtitle: "ضغطات صدرية 100-120/د · صدمة 200J · إبينفرين 1mg كل 3-5 دقائق", badge: "Code Blue", icon: "bolt", color: "#F43F5E")
    app.card(id: "pr_2", title: "حزمة الإنتان الذهبية (Sepsis-6)", subtitle: "أكسجين + مزرعة دم + مضاد حيوي وريدي + لاكتات + سوائل 30mL/kg خلال ساعة", badge: "1-Hour", icon: "shield", color: "#F59E0B")
    app.card(id: "pr_3", title: "الجلطة الدماغية الحادة (FAST)", subtitle: "أشعة CT فورية خلال 20 دقيقة · تقييم إذابة الجلطة tPA", badge: "Neuro", icon: "heart", color: "#38BDF8")
else:
    app.hero(
        title: "غرفة عمليات الطوارئ (ER Command)",
        subtitle: "نظام فرز وإدارة الحالات الحرجة يعمل 100% بمفسّر قُدس",
        badge: "LIVE ER",
        imageAsset: "assets/er_badge.bmp"
    )
    if codeBlue:
        app.alert("🚨 إنذار CODE BLUE نشط — توجه فريق الإنعاش للسرير رقم 1!", tone: "error")
    app.stats([
        kit.statItem("حالات حرجة", "2", "#F43F5E"),
        kit.statItem("الأسرة المتاحة", "5", "#10B981"),
        kit.statItem("NEWS2 الحالي", news2.toString(), "#F59E0B")
    ])
    app.button(id: "btn_open_patients", label: "عرض قائمة المرضى والفرز", navTo: "patients", primary: true, color: "#38BDF8")
    app.button(id: "btn_code_blue", label: "تفعيل / إيقاف إنذار CODE BLUE 🚨", primary: false, color: "#F43F5E")

app.render()
''',
    },
  );
}

final List<StudioProjectTemplate> medicalStudioProjectTemplates = [
  StudioProjectTemplate(
    id: 'med_icu_bedside_monitor',
    nameAr: '🏥 مرقاب العناية المركزة ICU',
    nameEn: '🏥 ICU 3-Trace Bedside Monitor',
    subtitleAr: 'ECG + ABP + SpO2 حية + أشعة BMP + صوت وإنذار',
    subtitleEn: 'Live ECG, ABP & SpO2 traces + Chest X-Ray BMP + Alarms',
    icon: Icons.monitor_heart_rounded,
    accentColor: const Color(0xFF10B981),
    builder: buildIcuBedsideMonitorProject,
  ),
  StudioProjectTemplate(
    id: 'med_surgical_robot_arm',
    nameAr: '🦾 الذراع الجراحية الروبوتية باللمس',
    nameEn: '🦾 Touch Robotic Surgery Arm (IK)',
    subtitleAr: 'توجيه باللمس + فلتر ارتعاش + حماية الشريان + ليزر',
    subtitleEn: 'Finger-guided 2-DOF IK + Tremor filter + Artery safety',
    icon: Icons.precision_manufacturing_rounded,
    accentColor: const Color(0xFF38BDF8),
    builder: buildSurgicalRobotArmProject,
  ),
  StudioProjectTemplate(
    id: 'med_pharma_dosing_lab',
    nameAr: '💊 مختبر الصيدلة السريرية والجرعات',
    nameEn: '💊 Clinical Pharmacology PK Lab',
    subtitleAr: 'منحنى البلازما 2D + سطح أمان الكلى 3D + قاعدة أدوية',
    subtitleEn: '2D PK curve + 3D Renal safety surface + Drug DB JSON',
    icon: Icons.medication_rounded,
    accentColor: const Color(0xFFA855F7),
    builder: buildPharmaDosingLabProject,
  ),
  StudioProjectTemplate(
    id: 'med_emergency_triage_app',
    nameAr: '🚑 تطبيق طوارئ وفرز الحالات ER',
    nameEn: '🚑 ER Triage & NEWS2 Clinical App',
    subtitleAr: '5 شاشات بملء الشاشة + حاسبة NEWS2 + بروتوكولات + إنذار',
    subtitleEn: '5-screen standalone ER app + NEWS2 score + Code Blue',
    icon: Icons.local_hospital_rounded,
    accentColor: const Color(0xFFF43F5E),
    builder: buildEmergencyTriageAppProject,
  ),
];
