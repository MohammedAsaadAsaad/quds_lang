/// Curated Medical & Biomedical Simulation Presets for Quds Studio
/// (ICU Ventilator, Pharmacokinetics PK, Insulin Pump, Defibrillator, 3D Brain EEG, 3D Tumor Ablation).
library;

import 'presets.dart';

const List<StudioPreset> studioMedicalPresets = <StudioPreset>[
  StudioPreset(
    id: 'med_ventilator_lung_sim',
    titleAr: '🫁 محاكاة جهاز التنفس الاصطناعي ICU والرئتين',
    titleEn: '🫁 ICU Mechanical Ventilator & Lung Mechanics',
    subtitleAr:
        'محاكاة حية 60fps لتمدد وانقباض الرئتين مع موجة ضغط مجرى الهواء Paw ومؤشرات SpO2 والإنذار الصوتي.',
    fileName: 'med_ventilator_icu.quds',
    category: StudioCategory.biology,
    isAnimated: true,
    code: r'''
use quds:math as math
use quds:viz as viz
use quds:audio as audio

viz.animate(fps: 24, duration: 12.0)
t = viz.time()

rr = viz.slider("rr", min: 10.0, max: 28.0, value: 16.0, label: "معدل التنفس (نفس/د)")
vt = viz.slider("vt", min: 300.0, max: 750.0, value: 480.0, label: "الحجم المدي Vt (mL)")
peep = viz.slider("peep", min: 4.0, max: 16.0, value: 6.0, label: "ضغط PEEP (cmH2O)")
compliance = viz.slider("comp", min: 25.0, max: 80.0, value: 55.0, label: "مطاوعة الرئة")

cycleSec = 60.0 / rr
phase = (t % cycleSec) / cycleSec
var insp = 0.0
if phase < 0.38:
    insp = math.sin((phase / 0.38) * 1.5708)
else:
    exP = (phase - 0.38) / 0.62
    insp = math.exp(-3.4 * exP)

peakPaw = peep + (vt / compliance)
paw = peep + (peakPaw - peep) * insp
minuteVent = (rr * vt) / 1000.0
var spo2 = 91.0 + (minuteVent - 4.0) * 1.6 + peep * 0.25
if spo2 > 100.0:
    spo2 = 100.0
if spo2 < 78.0:
    spo2 = 78.0

# State-reactive ventilator cadence & hypoxia alarm
if phase < 0.06:
    audio.tone(240.0 + paw * 5.0, durationMs: 90, volume: 0.25)
if spo2 < 90.0 and phase > 0.50 and phase < 0.58:
    audio.sfx("alarm", volume: 0.55)

s = viz.scene(
    title: "جهاز التنفس الاصطناعي ICU — الرئتان وموجة الضغط Paw",
    bounds: [-8.0, 8.0, -5.5, 5.5],
    grid: true,
    axes: false
)

# Trachea & Bronchi
s.segment("trachea", [0.0, 4.6], [0.0, 2.2], color: "#94A3B8", strokeWidth: 7.0)
s.segment("bronch_l", [0.0, 2.2], [-2.1, 1.0], color: "#94A3B8", strokeWidth: 4.5)
s.segment("bronch_r", [0.0, 2.2], [2.1, 1.0], color: "#94A3B8", strokeWidth: 4.5)

# Dynamic expanding Lungs (Left & Right lobes)
lungR = 1.45 + insp * (vt / 750.0) * 0.85
var lungCol = "#38BDF8"
if spo2 < 90.0:
    lungCol = "#F43F5E"
s.circle("lung_l_top", [-2.4, 0.9], lungR * 0.88, stroke: lungCol, fill: "#1E3A5F")
s.circle("lung_l_bot", [-2.7, -0.35], lungR, stroke: lungCol, fill: "#1E3A5F")
s.circle("lung_r_top", [2.4, 0.9], lungR * 0.88, stroke: lungCol, fill: "#1E3A5F")
s.circle("lung_r_bot", [2.7, -0.35], lungR, stroke: lungCol, fill: "#1E3A5F")

# Diaphragm moving downward on inspiration
diaphY = -2.1 - insp * 0.55
s.segment("diaphragm", [-4.6, diaphY], [4.6, diaphY], color: "#F59E0B", strokeWidth: 3.5, dashed: true)
s.label("lbl_diaph", [0.0, diaphY - 0.45], "الحجاب الحاجز", color: "#F59E0B")

# Real-time Airway Pressure (Paw) waveform along bottom strip
wavePts = []
for i in 0..70:
    x = -7.2 + i * 0.205
    wt = t - (70 - i) * 0.06
    var wp = (wt % cycleSec) / cycleSec
    if wp < 0.0:
        wp = wp + 1.0
    var wi = 0.0
    if wp < 0.38:
        wi = math.sin((wp / 0.38) * 1.5708)
    else:
        wi = math.exp(-3.4 * ((wp - 0.38) / 0.62))
    wy = -4.9 + ((peep + (peakPaw - peep) * wi) / 36.0) * 2.1
    wavePts.add([x, wy])
s.curve("paw_wave", wavePts, color: "#10B981", strokeWidth: 2.6)
s.label("lbl_paw", [-5.2, -3.1], "موجة ضغط المجرى Paw (cmH2O)", color: "#10B981")

s.readout("SpO2", spo2, unit: "%", color: lungCol)
s.readout("Paw", paw, unit: "cmH2O", color: "#10B981")
s.readout("Peak", peakPaw, unit: "cmH2O", color: "#F59E0B")
s.readout("MV", minuteVent, unit: "L/min", color: "#A855F7")
s.render()
''',
  ),
  StudioPreset(
    id: 'med_pharmacokinetics_pk',
    titleAr: '💊 الحرائك الدوائية والنافذة العلاجية (PK 2D)',
    titleEn: '💊 Pharmacokinetics Multi-Dose Therapeutic Window (2D)',
    subtitleAr:
        'محاكاة تركيز الدواء في البلازما عبر 72 ساعة مع النافذة العلاجية (الحد الفعّال MEC والحد السمي MTC).',
    fileName: 'med_pharmacokinetics.quds',
    category: StudioCategory.chemistry,
    code: r'''
use quds:math as math
use quds:viz as viz

dose = viz.slider("dose", min: 150.0, max: 900.0, value: 500.0, label: "الجرعة (mg)")
intervalH = viz.slider("interval", min: 4.0, max: 24.0, value: 8.0, label: "كل كم ساعة (h)")
halfLife = viz.slider("hl", min: 2.0, max: 16.0, value: 6.0, label: "عمر النصف t½ (h)")
theme = viz.select("theme", ["midnight", "paper", "ocean", "light"], value: "midnight", label: "الثيم")

ke = 0.69315 / halfLife
ka = 1.45
vd = 28.0
xs = []
conc = []
var peakC = 0.0
var peakT = 0.0

for step in 0..144:
    t = step * 0.5
    var cTot = 0.0
    var dTime = 0.0
    while dTime <= t:
        dt = t - dTime
        term = (dose * ka / (vd * (ka - ke))) * (math.exp(-ke * dt) - math.exp(-ka * dt))
        if term > 0.0:
            cTot = cTot + term
        dTime = dTime + intervalH
    xs.add(t)
    conc.add(cTot)
    if cTot > peakC:
        peakC = cTot
        peakT = t

c = viz.chart(
    title: "منحنى تركيز الدواء في البلازما C(t) — 72 ساعة",
    subtitle: "نموذج الحجرة الواحدة مع جرعات متكررة والنافذة العلاجية الآمنة",
    theme: theme,
    interactive: true,
    animate: true,
    animateMs: 1300
)
c.axes(xLabel: "الزمن (ساعة)", yLabel: "التركيز (mg/L)", yMin: 0.0, gridStyle: "dashed")
c.area(xs, conc, name: "تركيز البلازما C(t)", color: "#38BDF8", secondaryColor: "#6366F1", width: 2.6, opacity: 0.30)
c.hline(12.0, text: "الحد الأدنى الفعّال MEC", color: "#10B981", dashed: true)
c.hline(34.0, text: "عتبة السميّة MTC ⚠️", color: "#F43F5E", dashed: true)
c.callout(peakT, peakC, "الذروة Cmax", color: "#F59E0B")
c.render()
''',
  ),
  StudioPreset(
    id: 'med_glucose_insulin_pump',
    titleAr: '🩸 البنكرياس الصناعي ومضخة الأنسولين (24 ساعة)',
    titleEn: '🩸 Artificial Pancreas & 24h Glucose-Insulin Loop (2D)',
    subtitleAr:
        'محاكاة تنظيم سكر الدم على مدار 24 ساعة عبر 3 وجبات مع التحكم في جرعة الأنسولين القاعدي والبلعة.',
    fileName: 'med_insulin_pump.quds',
    category: StudioCategory.biology,
    code: r'''
use quds:math as math
use quds:viz as viz

bolusFactor = viz.slider("bolus", min: 0.4, max: 1.6, value: 1.0, label: "قوة جرعة الأنسولين")
carbLoad = viz.slider("carbs", min: 40.0, max: 130.0, value: 75.0, label: "متوسط الكربوهيدرات (g)")
animated = viz.toggle("anim", value: true, label: "رسم بحركة")

xs = []
glucose = []
insulin = []
var g = 105.0
var ins = 8.0
var inRange = 0

for i in 0..96:
    h = i * 0.25
    # 3 meals at 7:00, 13:00, 19:30
    m1 = math.exp(-((h - 7.5) * (h - 7.5)) / 0.7)
    m2 = math.exp(-((h - 13.5) * (h - 13.5)) / 0.9)
    m3 = math.exp(-((h - 19.8) * (h - 19.8)) / 0.8)
    mealIn = (m1 * 0.85 + m2 * 1.15 + m3 * 1.0) * (carbLoad / 75.0) * 28.0

    # Closed-loop PID-like insulin pump response
    var targetIns = 8.0 + ((g - 95.0) * 0.22 + mealIn * 0.65) * bolusFactor
    if targetIns < 2.0:
        targetIns = 2.0
    ins = ins + (targetIns - ins) * 0.35
    g = g + (mealIn - (ins - 4.0) * 1.18 + (100.0 - g) * 0.08) * 0.32
    if g < 48.0:
        g = 48.0

    xs.add(h)
    glucose.add(g)
    insulin.add(ins * 3.0)
    if g >= 70.0 and g <= 180.0:
        inRange = inRange + 1

tir = (inRange * 100.0) / 97.0

c = viz.chart(
    title: "محاكاة البنكرياس الصناعي — سكر الدم خلال 24 ساعة",
    subtitle: "نسبة البقاء ضمن النطاق الآمن (TIR): " + tir.toStringAsFixed(1) + "%",
    theme: "ocean",
    interactive: true,
    animate: animated,
    animateMs: 1350
)
c.axes(xLabel: "الساعة (0 - 24)", yLabel: "سكر الدم (mg/dL)", yMin: 40.0, yMax: 260.0)
c.area(xs, glucose, name: "سكر الدم (mg/dL)", color: "#38BDF8", secondaryColor: "#8B5CF6", width: 2.8, opacity: 0.32)
c.line(xs, insulin, name: "الأنسولين النشط ×3", color: "#10B981", width: 2.0, dash: "dashed")
c.hline(180.0, text: "حد الارتفاع 180", color: "#F59E0B", dashed: true)
c.hline(70.0, text: "حد الهبوط 70 ⚠️", color: "#F43F5E", dashed: true)
c.render()
''',
  ),
  StudioPreset(
    id: 'med_defibrillator_cardioversion',
    titleAr: '⚡ محاكاة الصاعق القلبي وعودة النظم الجيبي (Live)',
    titleEn: '⚡ Cardiac Defibrillator & Rhythm Cardioversion (Live)',
    subtitleAr:
        'تفاعل حيّ مع رجفان بطيني V-Fib، اختر الطاقة بالجول واضغط صدمة مزيل الرجفان لاستعادة النظم الجيبي مع الصوت.',
    fileName: 'med_defibrillator.quds',
    category: StudioCategory.biology,
    isAnimated: true,
    code: r'''
use quds:math as math
use quds:viz as viz
use quds:audio as audio

viz.animate(fps: 24, duration: 12.0)
t = viz.time()

energy = viz.slider("joules", min: 100.0, max: 360.0, value: 200.0, label: "طاقة الصدمة (Joules)")
shocks = viz.button("deliver_shock", label: "⚡ إطلاق صدمة مزيل الرجفان")
resetVf = viz.button("trigger_vfib", label: "محاكاة رجفان بطيني V-Fib")

var lastShocks = viz.state("lastShocks", 0)
var lastReset = viz.state("lastReset", 0)
var sinus = viz.state("sinus", false)
var flashFrames = viz.state("flashFrames", 0)

if shocks > lastShocks:
    lastShocks = shocks
    viz.setState("lastShocks", lastShocks)
    flashFrames = 6
    viz.setState("flashFrames", flashFrames)
    audio.sfx("laser", volume: 0.85)
    if energy >= 150.0:
        sinus = true
        viz.setState("sinus", true)
        audio.sfx("success", volume: 0.7)

if resetVf > lastReset:
    lastReset = resetVf
    viz.setState("lastReset", lastReset)
    sinus = false
    viz.setState("sinus", false)
    audio.sfx("alarm", volume: 0.7)

if flashFrames > 0:
    flashFrames = flashFrames - 1
    viz.setState("flashFrames", flashFrames)

# Live heartbeat beep in Sinus rhythm, alarm pulse in V-Fib
beatPhase = (t * 1.25) % 1.0
if sinus:
    if beatPhase < 0.07:
        audio.sfx("heartbeat", volume: 0.65)
else:
    if beatPhase < 0.06:
        audio.sfx("alarm", volume: 0.45)

s = viz.scene(
    title: "جهاز مزيل الرجفان (AED / Defibrillator) — راقب الموجة وأطلق الصدمة",
    bounds: [-8.0, 8.0, -4.5, 4.5],
    grid: true,
    axes: false
)

# Draw ECG Strip (Sinus P-QRS-T vs chaotic V-Fib)
pts = []
for i in 0..110:
    x = -7.6 + i * 0.138
    tau = t - (110 - i) * 0.025
    var y = 0.0
    if sinus:
        var ph = (tau * 1.25) % 1.0
        if ph < 0.0:
            ph = ph + 1.0
        pW = 0.28 * math.exp(-((ph - 0.16) * (ph - 0.16)) / 0.0014)
        qW = -0.35 * math.exp(-((ph - 0.27) * (ph - 0.27)) / 0.0003)
        rW = 2.65 * math.exp(-((ph - 0.30) * (ph - 0.30)) / 0.00025)
        sW = -0.65 * math.exp(-((ph - 0.33) * (ph - 0.33)) / 0.0003)
        tW = 0.52 * math.exp(-((ph - 0.56) * (ph - 0.56)) / 0.0038)
        y = pW + qW + rW + sW + tW
    else:
        y = 1.15 * math.sin(tau * 19.0) + 0.75 * math.cos(tau * 31.0) + 0.55 * math.sin(tau * 47.0)
    pts.add([x, y])

var traceCol = "#F43F5E"
if sinus:
    traceCol = "#10B981"
if flashFrames > 0:
    traceCol = "#FACC15"
    s.circle("shock_flash", [0.0, 0.0], 3.8, stroke: "#FACC15", fill: "#422006")
    s.label("lbl_shock", [0.0, 2.9], "⚡ تفريغ الصدمة الكهربائية!", color: "#FACC15")

s.curve("ecg_trace", pts, color: traceCol, strokeWidth: 2.8)
if sinus:
    s.label("rhythm_lbl", [-4.5, 3.6], "النظم الجيبي الطبيعي (Normal Sinus Rhythm ✓)", color: "#10B981")
    s.readout("HR", 75.0, unit: "BPM", color: "#10B981")
else:
    s.label("rhythm_lbl", [-4.5, 3.6], "⚠️ رجفان بطيني حرج (V-Fib) — أطلق الصدمة ≥150J", color: "#F43F5E")
    s.readout("HR", 240.0, unit: "V-Fib", color: "#F43F5E")

s.readout("Energy", energy, unit: "J", color: "#F59E0B")
s.readout("Shocks", shocks * 1.0, unit: "#", color: "#38BDF8")
s.render()
''',
  ),
  StudioPreset(
    id: 'med_brain_eeg_3d_cortex',
    titleAr: '🧠 خريطة نشاط قشرة الدماغ EEG ثلاثية الأبعاد (3D)',
    titleEn: '🧠 3D Brain Cortical EEG Topography Map (3D Surface)',
    subtitleAr:
        'تصوير طبوغرافي ثلاثي الأبعاد للنشاط الكهربائي للدماغ (ألفا، بيتا، دلتا، وبؤرة صرع) مع إضاءة وتدوير 3D.',
    fileName: 'med_brain_eeg_3d.quds',
    category: StudioCategory.biology,
    code: r'''
use quds:math as math
use quds:viz as viz

brainMode = viz.select("brainMode", ["ألفا (استرخاء 10Hz)", "بيتا (تركيز 20Hz)", "بؤرة صرع موضعية", "دلتا (نوم عميق)"], value: "ألفا (استرخاء 10Hz)", label: "حالة الدماغ")
cmap = viz.select("cmap", ["turbo", "plasma", "inferno", "coolwarm", "viridis"], value: "turbo", label: "خريطة الألوان")
gain = viz.slider("gain", min: 0.6, max: 2.0, value: 1.15, label: "تضخيم الإشارة μV")

eegField(x: double, y: double) -> double:
    # Mask softly outside cranial contour
    r2 = x * x + y * y
    mask = math.exp(-r2 * 0.16)
    if brainMode == "بؤرة صرع موضعية":
        spike = 2.6 * math.exp(-((x - 1.1) * (x - 1.1) + (y - 0.8) * (y - 0.8)) / 0.35)
        return (spike + 0.35 * math.cos(x * 1.5) * math.sin(y * 1.5)) * mask * gain
    else if brainMode == "بيتا (تركيز 20Hz)":
        frontal = 1.65 * math.exp(-((x) * (x) + (y - 1.3) * (y - 1.3)) / 1.1)
        return (frontal + 0.55 * math.sin(x * 2.4) * math.cos(y * 2.2)) * mask * gain
    else if brainMode == "دلتا (نوم عميق)":
        return (1.35 * math.cos(r2 * 0.45)) * mask * gain
    else:
        occipital = 1.85 * math.exp(-((x) * (x) + (y + 1.3) * (y + 1.3)) / 1.2)
        return (occipital + 0.4 * math.cos(x * 1.4)) * mask * gain

c3 = viz.chart3d(
    title: "خريطة النشاط القشري للدماغ (3D EEG Topography) — " + brainMode,
    subtitle: "الفص الجبهي (+Y) مقابل القذالي (-Y) · اسحب لتدوير الدماغ 3D",
    theme: "midnight",
    colorMap: cmap,
    shading: "lit",
    lighting: 0.85,
    interactive: true,
    animate: true,
    animateMs: 1400,
    animateStyle: "build"
)
c3.axes(xLabel: "يسار / يمين", yLabel: "قذالي / جبهي", zLabel: "الجهد μV")
c3.camera(yaw: 0.66, pitch: 0.58, zoom: 1.06)
c3.surface(eegField, xMin: -2.8, xMax: 2.8, yMin: -2.8, yMax: 2.8, steps: 22)
c3.render()
''',
  ),
  StudioPreset(
    id: 'med_tumor_thermal_ablation_3d',
    titleAr: '🎯 محاكاة الكي الحراري للأورام بالتردد الراديوي (3D)',
    titleEn: '🎯 3D RF Thermal Tumor Ablation Bio-Heat Map (3D)',
    subtitleAr:
        'توزيع الحرارة ثلاثي الأبعاد داخل النسيج الحي حول مسبار الكي الحراري (من 37°C حتى منطقة النخر >60°C).',
    fileName: 'med_tumor_ablation_3d.quds',
    category: StudioCategory.biology,
    code: r'''
use quds:math as math
use quds:viz as viz

powerW = viz.slider("power", min: 20.0, max: 90.0, value: 55.0, label: "قدرة المسبار (واط)")
perfusion = viz.slider("perf", min: 0.4, max: 1.8, value: 0.85, label: "التروية الدموية (التبريد)")
shading = viz.select("shading", ["contour", "lit", "flat"], value: "contour", label: "التظليل")

bioHeat(x: double, y: double) -> double:
    r2 = x * x + y * y
    deltaT = (powerW * 0.92) * math.exp(-r2 * (0.42 * perfusion))
    return 37.0 + deltaT

c3 = viz.chart3d(
    title: "توزيع الحرارة الحيوية أثناء الكي الحراري للورم (°C)",
    subtitle: "نواة الكي >60°C تدمّر الورم وتحفظ النسيج السليم (37°C)",
    theme: "midnight",
    colorMap: "inferno",
    shading: shading,
    lighting: 0.82,
    interactive: true,
    animate: true,
    animateMs: 1400,
    animateStyle: "rise"
)
c3.axes(xLabel: "X (cm)", yLabel: "Y (cm)", zLabel: "الحرارة °C")
c3.camera(yaw: 0.72, pitch: 0.54, zoom: 1.06)
c3.surface(bioHeat, xMin: -3.0, xMax: 3.0, yMin: -3.0, yMax: 3.0, steps: 20)
c3.render()
''',
  ),
];
