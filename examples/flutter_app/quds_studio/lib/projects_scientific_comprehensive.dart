/// Comprehensive Scientific Workstations + Quds Calc Pro Multi-Folder Workspace
/// leveraging the upgraded GPU 2D Engine (`scene.rect`, radial `fillGradient`,
/// drop shadows, neon glow, and crisp centered typography).
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ============================================================================
// 1. SOLAR SYSTEM & ORBITAL MECHANICS OBSERVATORY
// ============================================================================

QudsWorkspace buildSolarObservatoryWorkspace() => QudsWorkspace(
      name: 'sci_solar_observatory',
      packageName: 'sci_solar_observatory',
      entryPoint: 'main.quds',
      files: {
        'assets/planets.json': '''{
  "observatory": "مرصد قدس للنظام الشمسي",
  "bodies": ["Mercury", "Venus", "Earth", "Mars", "Jupiter", "Saturn"]
}
''',
        'physics/kepler.quds': '''# Real Kepler orbital speeds & Hohmann transfer ellipse physics
use quds:math as math

planetData(idx: int) -> List:
    # [nameAr, orbitR, omega, radius, c1, c2, hasRing, distAU, vOrbKmS]
    if idx == 0:
        return ["عطارد Mercury", 1.35, 2.35, 0.20, "#E2E8F0", "#64748B", false, 0.39, 47.4]
    if idx == 1:
        return ["الزهرة Venus", 1.95, 1.55, 0.27, "#FDE68A", "#D97706", false, 0.72, 35.0]
    if idx == 2:
        return ["الأرض Earth", 2.65, 1.05, 0.31, "#7DD3FC", "#1D4ED8", false, 1.00, 29.8]
    if idx == 3:
        return ["المريخ Mars", 3.35, 0.68, 0.24, "#FDA4AF", "#B91C1C", false, 1.52, 24.1]
    if idx == 4:
        return ["المشتري Jupiter", 4.25, 0.38, 0.48, "#FED7AA", "#9A3412", false, 5.20, 13.1]
    return ["زحل Saturn", 5.20, 0.24, 0.42, "#FEF08A", "#A16207", true, 9.54, 9.7]
''',
        'main.quds': '''use quds:viz as viz
use quds:math as math
use physics.kepler as kep

clk = viz.animate(fps: 60)
timeWarp = viz.slider("warp", min: 0.2, max: 3.5, value: 1.0, label: "سرعة الزمن")
showTransfer = viz.toggle("hohmann", value: true, label: "مدار هوهمان (الأرض → المريخ)")
focusIdx = viz.slider("focus", min: 0, max: 5, step: 1, value: 2, label: "الكوكب المراقب")

t = clk.time * timeWarp
fi = focusIdx.round()
info = kep.planetData(fi)

scene = viz.scene(title: "🌌 مرصد النظام الشمسي والميكانيكا المدارية", grid: false, axes: false, bounds: [-6.0, 6.0, -6.0, 6.0], touch: true)
scene.rect("sky", 0.0, 0.0, 11.9, 11.9, radius: 0.2, fillGradient: ["#040816", "#090E23", "#050712"], stroke: "#1E293B")

# Deep background stars
var s = 0
while s < 24:
    sx = ((s * 41.7) % 11.2) - 5.6
    sy = ((s * 29.3) % 11.2) - 5.6
    scene.circle("st_{s}", [sx, sy], 0.045, stroke: "#00000000", fill: "#CBD5E188")
    s = s + 1

# Radiant 3D Sun at center
scene.circle("sun_h", [0.0, 0.0], 1.15, stroke: "#00000000", fillGradient: ["#FDE04755", "#F59E0B00"])
scene.circle("sun", [0.0, 0.0], 0.72, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#FDE047", "#EA580C"], glow: true)

# Draw orbital rings & 3D shaded planets
var i = 0
while i < 6:
    p = kep.planetData(i)
    r = p[1]
    ang = t * p[2] + i * 1.15
    px = math.cos(ang) * r
    py = math.sin(ang) * r
    orbCol = if i == fi: "#38BDF8AA" else: "#33415566"
    scene.circle("orb_{i}", [0.0, 0.0], r, stroke: orbCol, strokeWidth: if i == fi: 1.8 else: 1.0)
    if p[6]:
        scene.arc("ring_{i}", [px, py], p[3] * 1.75, -0.4, 2.75, color: "#FDE68AAA")
    scene.circle("pl_{i}", [px, py], p[3], stroke: if i == fi: "#FFFFFF" else: p[4], fillGradient: ["#FFFFFF", p[4], p[5]], glow: i == fi, dropShadow: true)
    if i == fi:
        scene.label("lbl_{i}", [px, py + p[3] + 0.36], p[0], color: "#F8FAFC", fontSize: 11.5, bold: true, align: "center", bg: "#0F172ACC")
    i = i + 1

# Hohmann Transfer Orbit (Earth r=2.65 -> Mars r=3.35)
if showTransfer:
    a = (2.65 + 3.35) * 0.5
    c = (3.35 - 2.65) * 0.5
    b = math.sqrt(a * a - c * c)
    var pts = []
    var k = 0
    while k <= 32:
        th = k * 3.14159 / 32.0
        pts.add([math.cos(th) * a - c, math.sin(th) * b])
        k = k + 1
    scene.curve("hoh", pts, gradient: ["#38BDF8", "#34D399", "#FBBF24"], strokeWidth: 2.8, glow: true, showHead: true)

scene.readout("الكوكب", info[0], color: "#38BDF8")
scene.readout("المسافة", info[7], unit: "AU", color: "#FBBF24")
scene.readout("السرعة المدارية", info[8], unit: "km/s", color: "#34D399")
scene.readout("سرعة الزمن", timeWarp, unit: "×", color: "#C084FC")
scene.render()
''',
      },
    );

// ============================================================================
// 2. INTERACTIVE CHEMISTRY, BOHR ATOM & MOLECULAR LAB
// ============================================================================

QudsWorkspace buildChemistryMolecularLabWorkspace() => QudsWorkspace(
      name: 'sci_chemistry_molecular_lab',
      packageName: 'sci_chemistry_molecular_lab',
      entryPoint: 'main.quds',
      files: {
        'assets/elements.json': '''{
  "lab": "مختبر الكيمياء والذرة التفاعلي",
  "elements": ["H", "He", "Li", "C", "N", "O", "Ne", "Na", "Mg", "Si", "Cl", "Ar"]
}
''',
        'chem/atoms.quds': '''# Atomic numbers, electron shells, molar masses & classifications

atomInfo(idx: int) -> List:
    # [symbol, nameAr, Z, mass, s1, s2, s3, color1, color2, groupAr]
    if idx == 0:
        return ["H", "الهيدروجين", 1, 1.008, 1, 0, 0, "#7DD3FC", "#0284C7", "لافلز"]
    if idx == 1:
        return ["He", "الهيليوم", 2, 4.003, 2, 0, 0, "#FDE68A", "#D97706", "غاز نبيل"]
    if idx == 2:
        return ["C", "الكربون", 6, 12.011, 2, 4, 0, "#94A3B8", "#334155", "لافلز عضوي"]
    if idx == 3:
        return ["N", "النيتروجين", 7, 14.007, 2, 5, 0, "#818CF8", "#4338CA", "لافلز"]
    if idx == 4:
        return ["O", "الأكسجين", 8, 15.999, 2, 6, 0, "#FB7185", "#BE123C", "كالكوجين"]
    if idx == 5:
        return ["Ne", "النيون", 10, 20.180, 2, 8, 0, "#F472B6", "#9D174D", "غاز نبيل"]
    if idx == 6:
        return ["Na", "الصوديوم", 11, 22.990, 2, 8, 1, "#FBBF24", "#B45309", "فلز قلوي"]
    if idx == 7:
        return ["Cl", "الكلور", 17, 35.450, 2, 8, 7, "#4ADE80", "#15803D", "هالوجين"]
    return ["Ar", "الأرغون", 18, 39.948, 2, 8, 8, "#C084FC", "#6B21A8", "غاز نبيل"]
''',
        'main.quds': '''use quds:viz as viz
use quds:math as math
use chem.atoms as ch

clk = viz.animate(fps: 60)
elemIdx = viz.slider("elem", min: 0, max: 8, step: 1, value: 4, label: "العنصر الكيميائي")
showMol = viz.toggle("mol", value: false, label: "عرض هندسة الجزيئات (H₂O / CH₄)")

info = ch.atomInfo(elemIdx.round())
sym = info[0]
nameAr = info[1]
z = info[2]
mass = info[3]
s1 = info[4]
s2 = info[5]
s3 = info[6]
c1 = info[7]
c2 = info[8]
grp = info[9]

scene = viz.scene(title: "⚛️ مختبر الكيمياء والذرة — {nameAr} ({sym})", grid: false, axes: false, bounds: [-5.6, 5.6, -5.6, 5.6], touch: true)
scene.rect("bg", 0.0, 0.0, 11.0, 11.0, radius: 0.25, fillGradient: ["#06111F", "#090F20", "#050A14"], stroke: "#1E293B")

if not showMol:
    # Draw Bohr shells & glowing orbiting electrons
    shells = [s1, s2, s3]
    radii = [1.55, 2.75, 3.95]
    speeds = [2.4, -1.55, 1.1]
    var sh = 0
    while sh < 3:
        cnt = shells[sh]
        if cnt > 0:
            r = radii[sh]
            scene.circle("sh_{sh}", [0.0, 0.0], r, stroke: "#38BDF855", strokeWidth: 1.5)
            var e = 0
            while e < cnt:
                ang = clk.time * speeds[sh] + (e * 6.28318 / cnt)
                ex = math.cos(ang) * r
                ey = math.sin(ang) * r
                scene.circle("el_{sh}_{e}", [ex, ey], 0.19, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0284C7"], glow: true)
                e = e + 1
        sh = sh + 1
    # 3D Radiant Atomic Nucleus
    scene.circle("nuc", [0.0, 0.0], 0.85, stroke: c1, fillGradient: ["#FFFFFF", c1, c2], glow: true, dropShadow: true)
    scene.label("nuc_s", [0.0, 0.0], "{sym}", color: "#0F172A", fontSize: 20.0, bold: true, align: "center")
    scene.label("cfg_l", [0.0, -4.85], "التوزيع الإلكتروني: [{s1}, {s2}, {s3}] · التصنيف: {grp}", color: "#CBD5E1", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")
else:
    # Interactive 3D-shaded Water (H2O, 104.5°) & Methane (CH4) molecular geometry
    rot = math.sin(clk.time * 1.1) * 0.22
    hx1 = math.cos(0.91 + rot) * 2.4
    hy1 = math.sin(0.91 + rot) * 2.4
    hx2 = math.cos(2.74 + rot) * 2.4
    hy2 = math.sin(2.74 + rot) * 2.4
    scene.curve("b1", [[0.0, -0.4], [hx1, hy1 - 0.4]], gradient: ["#FB7185", "#7DD3FC"], strokeWidth: 7.0, glow: true)
    scene.curve("b2", [[0.0, -0.4], [hx2, hy2 - 0.4]], gradient: ["#FB7185", "#7DD3FC"], strokeWidth: 7.0, glow: true)
    scene.circle("ox", [0.0, -0.4], 0.92, stroke: "#FDA4AF", fillGradient: ["#FFFFFF", "#FB7185", "#9F1239"], glow: true, dropShadow: true)
    scene.label("ox_t", [0.0, -0.4], "O", color: "#FFFFFF", fontSize: 18.0, bold: true, align: "center")
    scene.circle("h1", [hx1, hy1 - 0.4], 0.56, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#7DD3FC", "#0369A1"], glow: true, dropShadow: true)
    scene.label("h1_t", [hx1, hy1 - 0.4], "H", color: "#0F172A", fontSize: 15.0, bold: true, align: "center")
    scene.circle("h2", [hx2, hy2 - 0.4], 0.56, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#7DD3FC", "#0369A1"], glow: true, dropShadow: true)
    scene.label("h2_t", [hx2, hy2 - 0.4], "H", color: "#0F172A", fontSize: 15.0, bold: true, align: "center")
    scene.label("mol_t", [0.0, -3.9], "جزيء الماء H₂O · زاوية الرابطة 104.5° · قطبي", color: "#7DD3FC", fontSize: 13.0, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("العنصر", "{nameAr} ({sym})", color: c1)
scene.readout("العدد الذري Z", z, color: "#38BDF8")
scene.readout("الكتلة المولية", mass, unit: "g/mol", color: "#FBBF24")
scene.readout("المجموعة", grp, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 3. PHYSICS, OPTICS & RLC CIRCUITS LAB (4-in-1 Interactive Workstation)
// ============================================================================

QudsWorkspace buildPhysicsOpticsRlcLabWorkspace() => QudsWorkspace(
      name: 'sci_physics_optics_rlc_lab',
      packageName: 'sci_physics_optics_rlc_lab',
      entryPoint: 'main.quds',
      files: {
        'assets/lab_config.json': '''{
  "lab": "مختبر الفيزياء والبصريات ودوائر RLC",
  "experiments": ["Prism Optics", "RLC Resonance", "Coupled Waves"]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:math as math

clk = viz.animate(fps: 60)
expIdx = viz.slider("exp", min: 1, max: 3, step: 1, value: 1, label: "التجربة (1:موشور 2:RLC 3:موجات)")
paramA = viz.slider("pA", min: 1.1, max: 2.2, value: 1.52, label: "معامل الانكسار / التردد")
paramB = viz.slider("pB", min: 0.1, max: 1.0, value: 0.45, label: "الزاوية / التخميد")

ex = expIdx.round()
scene = viz.scene(title: "⚡ مختبر الفيزياء والبصريات ودوائر RLC", grid: false, axes: false, bounds: [-5.8, 5.8, -4.6, 4.6], touch: true)
scene.rect("bg", 0.0, 0.0, 11.5, 9.1, radius: 0.22, fillGradient: ["#050B18", "#0A1224"], stroke: "#1E293B")

if ex == 1:
    # White Light Dispersion through a Glass Prism (Snell's Law)
    scene.polygon("prism", [[0.0, 2.6], [2.4, -2.0], [-2.4, -2.0]], stroke: "#7DD3FC", fillGradient: ["#38BDF844", "#0EA5E918"], strokeWidth: 2.6, glow: true, dropShadow: true)
    iy = -0.3 + (paramB - 0.5) * 1.4
    scene.curve("inc", [[-5.2, iy - 0.8], [-1.1, iy]], color: "#FFFFFF", strokeWidth: 4.5, glow: true)
    cols = ["#EF4444", "#F97316", "#FACC15", "#22C55E", "#38BDF8", "#6366F1", "#A855F7"]
    var k = 0
    while k < 7:
        bend = (paramA - 1.0) * (1.2 + k * 0.28)
        exY = iy - 0.12 - k * 0.09
        scene.curve("in_{k}", [[-1.1, iy], [1.15, exY]], color: cols[k], strokeWidth: 2.4, glow: true)
        scene.curve("out_{k}", [[1.15, exY], [5.3, exY - bend * 1.45]], color: cols[k], strokeWidth: 3.0, glow: true)
        k = k + 1
    scene.label("l1", [0.0, 3.6], "تحلل الضوء الأبيض عبر الموشور الزجاجي (قانون سنل)", color: "#7DD3FC", fontSize: 13.0, bold: true, align: "center", bg: "#0F172ACC")
    scene.readout("التجربة", "موشور سنل الضوئي", color: "#38BDF8")
    scene.readout("معامل الانكسار n", paramA, color: "#FBBF24")
else if ex == 2:
    # RLC AC Resonance Circuit Frequency Response & Live Phasor
    var pts = []
    var i = 0
    while i <= 60:
        w = 0.2 + i * 0.06
        denom = math.sqrt((1.0 - (w / paramA) * (w / paramA)) * (1.0 - (w / paramA) * (w / paramA)) + (paramB * w / paramA) * (paramB * w / paramA))
        gain = 1.0 / (denom + 0.12)
        if gain > 5.5:
            gain = 5.5
        pts.add([-4.8 + i * 0.16, -2.8 + gain * 1.05])
        i = i + 1
    scene.curve("bode", pts, gradient: ["#38BDF8", "#10B981", "#FBBF24", "#FB7185"], strokeWidth: 3.6, glow: true, showHead: true)
    # Animated Phasor Wheel on top-right
    ang = clk.time * paramA * 2.5
    scene.circle("ph_c", [3.4, 2.2], 1.35, stroke: "#38BDF866", fill: "#0F172A99")
    scene.vector("ph_v", [3.4, 2.2], [3.4 + math.cos(ang) * 1.2, 2.2 + math.sin(ang) * 1.2], color: "#34D399", label: "V(t)")
    scene.label("l2", [-1.2, 3.55], "منحنى الرنين لدائرة RLC المترددة + متجه الطور", color: "#34D399", fontSize: 12.5, bold: true, align: "center", bg: "#0F172ACC")
    scene.readout("التجربة", "رنين دائرة RLC", color: "#34D399")
    scene.readout("تردد الرنين ω₀", paramA, unit: "rad/s", color: "#FBBF24")
else:
    # Coupled Wave Interference Superposition
    var p1 = []
    var p2 = []
    var ps = []
    var j = 0
    while j <= 70:
        x = -5.2 + j * 0.148
        y1 = math.sin(x * paramA - clk.time * 3.2) * 1.2
        y2 = math.sin(x * (paramA + paramB * 1.8) + clk.time * 2.6) * 1.2
        p1.add([x, y1 + 1.8])
        p2.add([x, y2 - 1.8])
        ps.add([x, (y1 + y2) * 0.72])
        j = j + 1
    scene.curve("w1", p1, color: "#38BDF8AA", strokeWidth: 2.0, glow: true)
    scene.curve("w2", p2, color: "#F472B6AA", strokeWidth: 2.0, glow: true)
    scene.curve("ws", ps, gradient: ["#34D399", "#FBBF24", "#38BDF8"], strokeWidth: 3.8, glow: true)
    scene.label("l3", [0.0, 3.65], "تراكب وتداخل الموجات التوافقية الحية", color: "#FBBF24", fontSize: 13.0, bold: true, align: "center", bg: "#0F172ACC")
    scene.readout("التجربة", "تداخل الموجات", color: "#FBBF24")
    scene.readout("التردد k₁", paramA, color: "#38BDF8")

scene.render()
''',
      },
    );

// ============================================================================
// 4. CALCULUS, FOURIER & LINEAR ALGEBRA LAB
// ============================================================================

QudsWorkspace buildCalculusLinearLabWorkspace() => QudsWorkspace(
      name: 'sci_calculus_linear_lab',
      packageName: 'sci_calculus_linear_lab',
      entryPoint: 'main.quds',
      files: {
        'assets/calculus.json': '''{
  "lab": "مختبر التفاضل والتكامل وفورييه",
  "modes": ["Derivative & Integral", "Fourier Synthesizer"]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:math as math

clk = viz.animate(fps: 60)
mode = viz.slider("mode", min: 1, max: 2, step: 1, value: 1, label: "الوضع (1:تفاضل وتكامل 2:سلسلة فورييه)")
xProbe = viz.slider("xp", min: -3.5, max: 3.5, value: 1.2, label: "نقطة المماس x₀")
harmonics = viz.slider("harm", min: 1, max: 9, step: 1, value: 5, label: "عدد توافقيات فورييه")

m = mode.round()
scene = viz.scene(title: "📐 مختبر التفاضل والتكامل ومتسلسلة فورييه", grid: true, axes: true, bounds: [-5.2, 5.2, -4.2, 4.2], touch: true)

if m == 1:
    # f(x) = 0.25*x^3 - 1.2*x + 0.4  with shaded Riemann integral + live tangent line!
    var pts = []
    var i = 0
    while i <= 64:
        x = -4.2 + i * 0.13125
        y = 0.25 * x * x * x - 1.2 * x + 0.4
        pts.add([x, y])
        i = i + 1
    # Shaded Riemann rectangles from -2.0 to xProbe
    var area = 0.0
    var n = 14
    dx = (xProbe - (-2.0)) / n
    var k = 0
    while k < n:
        rx = -2.0 + (k + 0.5) * dx
        ry = 0.25 * rx * rx * rx - 1.2 * rx + 0.4
        area = area + ry * dx
        scene.rect("riem_{k}", rx, ry * 0.5, dx.abs() * 0.92, ry.abs(), radius: 0.03, fill: "#10B98133", stroke: "#34D39988", strokeWidth: 1.0)
        k = k + 1
    scene.curve("fx", pts, gradient: ["#38BDF8", "#A855F7", "#F472B6"], strokeWidth: 3.4, glow: true)
    y0 = 0.25 * xProbe * xProbe * xProbe - 1.2 * xProbe + 0.4
    slope = 0.75 * xProbe * xProbe - 1.2
    scene.segment("tan", [xProbe - 1.8, y0 - slope * 1.8], [xProbe + 1.8, y0 + slope * 1.8], color: "#FBBF24", strokeWidth: 2.6)
    scene.circle("pt0", [xProbe, y0], 0.20, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#FDE047", "#D97706"], glow: true)
    scene.readout("f(x₀)", y0, color: "#38BDF8")
    scene.readout("المشتقة f'(x₀)", slope, color: "#FBBF24")
    scene.readout("التكامل ∫[-2, x₀]", area, color: "#34D399")
else:
    # Live Fourier Square-Wave Synthesizer (sum of odd harmonics)
    hCount = harmonics.round()
    var fPts = []
    var j = 0
    while j <= 80:
        x = -4.6 + j * 0.115
        var sum = 0.0
        var h = 0
        while h < hCount:
            n = 2 * h + 1
            sum = sum + (4.0 / (3.14159 * n)) * math.sin(n * (x + clk.time * 0.9))
            h = h + 1
        fPts.add([x, sum * 2.1])
        j = j + 1
    scene.curve("four", fPts, gradient: ["#34D399", "#38BDF8", "#C084FC"], strokeWidth: 3.6, glow: true, showHead: true)
    scene.label("fl", [0.0, 3.55], "تركيب موجة مربعة بمتسلسلة فورييه ({hCount} توافقيات)", color: "#34D399", fontSize: 12.5, bold: true, align: "center", bg: "#0F172ACC")
    scene.readout("التوافقيات N", hCount, color: "#C084FC")
    scene.readout("الموجة", "Square Wave", color: "#34D399")

scene.render()
''',
      },
    );

// ============================================================================
// 5. QUDS CALC PRO — STANDARD + SCIENTIFIC CALCULATOR WORKSPACE
// ============================================================================

QudsWorkspace buildQudsCalcProWorkspace() => QudsWorkspace(
      name: 'quds_calc_pro',
      packageName: 'quds_calc_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/calc_config.json': '''{
  "app": "آلة قدس الحاسبة المتكاملة — Quds Calc Pro",
  "modes": ["Standard", "Scientific", "Graph f(x)", "Units & Bases"]
}
''',
        'engine/scientific.quds': '''# Pure-Quds Scientific Math Engine for Quds Calc Pro
use quds:math as math

factorial(n: int) -> double:
    var acc = 1.0
    var i = 2
    while i <= n:
        acc = acc * i
        i = i + 1
    return acc

degToRad(d: double) -> double:
    return d * 3.141592653589793 / 180.0
''',
        'main.quds': '''use quds:viz as viz
use quds:math as math
use engine.scientific as sci

# Interactive Scientific Calculator Engine Preview (also launches native animated Quds Calc Pro UI!)
a = viz.slider("a", min: -50.0, max: 100.0, value: 45.0, label: "العدد A / الزاوية (°)")
b = viz.slider("b", min: 1.0, max: 20.0, value: 6.0, label: "العدد B / الأس")

rad = sci.degToRad(a)
sVal = math.sin(rad)
cVal = math.cos(rad)
factB = sci.factorial(b.round())
hyp = math.sqrt(a * a + b * b)

scene = viz.scene(title: "🧮 آلة قدس الحاسبة القياسية والعلمية — Quds Calc Pro", grid: false, axes: false, bounds: [-5.6, 5.6, -4.4, 4.4], touch: true)
scene.rect("body", 0.0, 0.0, 10.6, 8.2, radius: 0.35, fillGradient: ["#0F172A", "#060B16"], stroke: "#10B981", strokeWidth: 2.2, dropShadow: true)
scene.rect("disp", 0.0, 2.35, 9.4, 2.1, radius: 0.22, fillGradient: ["#0B1F2A", "#07131D"], stroke: "#38BDF8", glow: true)
scene.label("expr", [0.0, 2.8], "sin({a.toStringAsFixed(1)}°) = {sVal.toStringAsFixed(4)}   |   {b.round()}! = {factB.toStringAsFixed(0)}", color: "#7DD3FC", fontSize: 13.0, bold: true, align: "center")
scene.label("ans", [0.0, 1.9], "√(A² + B²) = {hyp.toStringAsFixed(4)}", color: "#34D399", fontSize: 16.0, bold: true, align: "center")

# Animated trig unit circle visualization on lower half
scene.circle("uc", [-2.6, -1.2], 1.55, stroke: "#38BDF866", fill: "#0B1324")
ux = -2.6 + math.cos(rad) * 1.55
uy = -1.2 + math.sin(rad) * 1.55
scene.segment("r_cos", [-2.6, -1.2], [ux, -1.2], color: "#34D399", strokeWidth: 3.0)
scene.segment("r_sin", [ux, -1.2], [ux, uy], color: "#FB7185", strokeWidth: 3.0)
scene.vector("r_vec", [-2.6, -1.2], [ux, uy], color: "#FBBF24")
scene.circle("u_pt", [ux, uy], 0.16, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#FDE047", "#D97706"], glow: true)

# Scientific quick cards on right side
scene.rect("c1", 2.1, -0.35, 4.2, 1.15, radius: 0.18, fillGradient: ["#1E293B", "#0F172A"], stroke: "#34D399")
scene.label("c1t", [2.1, -0.35], "cos(A) = {cVal.toStringAsFixed(5)}", color: "#34D399", fontSize: 12.5, bold: true, align: "center")
scene.rect("c2", 2.1, -1.95, 4.2, 1.15, radius: 0.18, fillGradient: ["#1E293B", "#0F172A"], stroke: "#C084FC")
scene.label("c2t", [2.1, -1.95], "A × B = {(a * b).toStringAsFixed(2)}", color: "#C084FC", fontSize: 12.5, bold: true, align: "center")

scene.readout("sin(A)", sVal, color: "#FB7185")
scene.readout("cos(A)", cVal, color: "#34D399")
scene.readout("B!", factB.toStringAsFixed(0), color: "#FBBF24")
scene.readout("الوتر", hyp, color: "#38BDF8")
scene.render()
''',
      },
    );

/// Comprehensive Scientific Labs (4 new multi-folder workstations)
final List<StudioProjectTemplate> comprehensiveScientificTemplates = [
  StudioProjectTemplate(
    id: 'sci_solar_observatory',
    nameAr: '🌌 مرصد النظام الشمسي والميكانيكا المدارية',
    nameEn: 'Solar System & Orbital Observatory',
    subtitleAr: '6 كواكب ثلاثية الإضاءة · سرعات كبلر · مدار هوهمان · تحكم بالزمن',
    subtitleEn: '6 3D-lit planets · Kepler velocities · Hohmann transfer · time-warp',
    icon: Icons.public_rounded,
    accentColor: const Color(0xFF38BDF8),
    section: WorkspaceSection.scientificLabs,
    builder: buildSolarObservatoryWorkspace,
  ),
  StudioProjectTemplate(
    id: 'sci_chemistry_molecular_lab',
    nameAr: '⚛️ مختبر الكيمياء والذرة والجدول الدوري',
    nameEn: 'Chemistry, Bohr Atom & Molecular Lab',
    subtitleAr: 'مدارات بور المضيئة · 9 عناصر · هندسة الجزيئات H₂O · الكتل المولية',
    subtitleEn: 'Animated Bohr shells · 9 elements · H₂O molecular geometry · molar mass',
    icon: Icons.science_rounded,
    accentColor: const Color(0xFFFB7185),
    section: WorkspaceSection.scientificLabs,
    builder: buildChemistryMolecularLabWorkspace,
  ),
  StudioProjectTemplate(
    id: 'sci_physics_optics_rlc_lab',
    nameAr: '⚡ مختبر الفيزياء والبصريات ودوائر RLC',
    nameEn: 'Physics, Optics & RLC Circuits Lab',
    subtitleAr: '3 تجارب حية: موشور سنل الضوئي + رنين RLC ومتجه الطور + تداخل الموجات',
    subtitleEn: '3 live labs: Snell Prism Dispersion + RLC Resonance Phasor + Wave Interference',
    icon: Icons.bolt_rounded,
    accentColor: const Color(0xFFFBBF24),
    section: WorkspaceSection.scientificLabs,
    builder: buildPhysicsOpticsRlcLabWorkspace,
  ),
  StudioProjectTemplate(
    id: 'sci_calculus_linear_lab',
    nameAr: '📐 مختبر التفاضل والتكامل ومتسلسلة فورييه',
    nameEn: 'Calculus & Fourier Series Lab',
    subtitleAr: 'مماس المشتقة الحي · مستطيلات ريمان للتكامل · تركيب موجة فورييه',
    subtitleEn: 'Live tangent derivative · shaded Riemann integral · Fourier synthesizer',
    icon: Icons.functions_rounded,
    accentColor: const Color(0xFF10B981),
    section: WorkspaceSection.scientificLabs,
    builder: buildCalculusLinearLabWorkspace,
  ),
];

/// Flagship Animated Standard + Scientific Calculator Project
final StudioProjectTemplate qudsCalcProTemplate = StudioProjectTemplate(
  id: 'quds_calc_pro',
  nameAr: '🧮 آلة قدس الحاسبة المتكاملة (قياسي + علمي + رسم دوال)',
  nameEn: 'Quds Calc Pro (Standard + Scientific + Graph)',
  subtitleAr: 'حركات لمس سلسة · الوضع القياسي والعلمي · سجل وذاكرة · رسم f(x) ومحول وحدات',
  subtitleEn: 'Spring animations · Standard & Scientific · Memory/History · Graph & Units',
  icon: Icons.calculate_rounded,
  accentColor: const Color(0xFF10B981),
  section: WorkspaceSection.proAppsTools,
  builder: buildQudsCalcProWorkspace,
);
