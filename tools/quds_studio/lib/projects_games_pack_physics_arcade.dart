/// Seven Handcrafted, High-Craft, 5-Stage Touch-Playable Physics & Arcade Games
/// for Quds Studio's Games Hub:
///
/// Defense & Physics (`GameGenre.defensePhysics`):
/// 1. `game_mini_golf_oasis` — غولف الواحة الذهبية (5 Oasis Courses)
/// 2. `game_neon_pool_billiards` — البلياردو الفيزيائي النيون (5 Trick-Shot Tables)
/// 3. `game_orbital_lander_pro` — هبوط المركبة القمرية (5 Planetary Worlds)
/// 4. `game_bridge_pendulum_drop` — برج ناطحات السحاب (5 City Skylines)
///
/// Arcade & Mind (`GameGenre.arcadeMind`):
/// 5. `game_bubble_shooter_pro` — قاذف الفقاعات الكريستالية (5 Crystal Formations)
/// 6. `game_simon_melody_echo` — صدى الألحان والألوان (5 Musical Levels)
/// 7. `game_math_speed_blitz` — تحدي الرياضيات الخاطف (5 Escalating Math Stages)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ============================================================================
// 1. GOLDEN OASIS MINI GOLF — 5-Stage Physics Mini Golf
// ============================================================================

QudsWorkspace buildMiniGolfOasisWorkspace() => QudsWorkspace(
      name: 'game_mini_golf_oasis',
      packageName: 'game_mini_golf_oasis',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_mini_golf_oasis",
  "title": "غولف الواحة الذهبية — Golden Oasis Mini Golf",
  "genre": "defensePhysics",
  "stages": [
    {"id": 1, "name": "واحة النخيل", "par": 2, "windmill": false},
    {"id": 2, "name": "ممر الكثبان الذهبية", "par": 3, "windmill": false},
    {"id": 3, "name": "طاحونة النسيم", "par": 3, "windmill": true},
    {"id": 4, "name": "قلعة الزوايا الخشبية", "par": 4, "windmill": true},
    {"id": 5, "name": "تاج الواحة الملكية", "par": 4, "windmill": true}
  ]
}
''',
        'game/courses.quds':
            r'''# 5 handcrafted Golden Oasis Mini Golf courses
use quds:math as math

courseMeta(stage: int) -> List:
    # [titleAr, par, startX, startY, holeX, holeY, hasWindmill, wmX, wmY, wmLen, wmSpeed]
    if stage == 1:
        return ["الملعب 1 · واحة النخيل", 2, 0.0, -5.0, 0.0, 4.9, 0, 0.0, 0.0, 0.0, 0.0]
    if stage == 2:
        return ["الملعب 2 · ممر الكثبان الذهبية", 3, -2.8, -5.0, 2.8, 5.0, 0, 0.0, 0.0, 0.0, 0.0]
    if stage == 3:
        return ["الملعب 3 · طاحونة النسيم", 3, 0.0, -5.1, 0.0, 5.1, 1, 0.0, 0.3, 2.2, 1.55]
    if stage == 4:
        return ["الملعب 4 · قلعة الزوايا الخشبية", 4, -3.2, -5.2, 3.1, 5.1, 1, 0.0, 1.1, 1.9, -1.9]
    return ["الملعب 5 · تاج الواحة الملكية", 4, 0.0, -5.3, 0.0, 5.2, 1, 0.0, 1.9, 2.35, 2.15]

courseBumpers(stage: int) -> List:
    # Each bumper is [x1, y1, x2, y2] angled wooden rail inside outer walls
    if stage == 1:
        return [
            [-4.6, 3.6, -2.5, 5.8],
            [2.5, 5.8, 4.6, 3.6],
            [-2.4, -0.4, -0.9, 0.8],
            [2.4, -0.4, 0.9, 0.8]
        ]
    if stage == 2:
        return [
            [-4.6, 2.4, -1.8, 5.8],
            [4.6, -2.8, 1.8, -5.8],
            [-1.3, -1.2, 1.5, 1.4],
            [2.3, 2.0, 4.5, 0.6]
        ]
    if stage == 3:
        return [
            [-4.6, 3.8, -2.6, 5.8],
            [2.6, 5.8, 4.6, 3.8],
            [-4.5, -1.5, -1.7, -1.5],
            [1.7, -1.5, 4.5, -1.5],
            [-3.8, 2.8, -2.0, 2.0],
            [3.8, 2.8, 2.0, 2.0]
        ]
    if stage == 4:
        return [
            [-4.5, -1.8, 1.6, -1.8],
            [-1.6, 1.6, 4.5, 1.6],
            [-4.5, 3.8, -1.2, 5.8],
            [2.2, -4.2, 4.5, -2.0],
            [-1.8, 3.6, 0.8, 4.6]
        ]
    return [
        [-4.6, 3.9, -2.5, 5.8],
        [2.5, 5.8, 4.6, 3.9],
        [-2.2, -1.8, 0.0, -0.5],
        [2.2, -1.8, 0.0, -0.5],
        [-3.6, 1.6, -1.9, 3.2],
        [3.6, 1.6, 1.9, 3.2]
    ]

courseSands(stage: int) -> List:
    # Sand traps: [cx, cy, r]
    if stage == 1:
        return [[-2.7, 1.8, 1.05], [2.7, -1.9, 1.0]]
    if stage == 2:
        return [[0.0, 0.2, 1.35], [-2.5, 2.5, 0.95], [2.4, -2.1, 0.95]]
    if stage == 3:
        return [[-2.8, 0.3, 1.05], [2.8, 0.3, 1.05]]
    if stage == 4:
        return [[2.6, -0.3, 1.15], [-2.5, 2.8, 1.1], [0.2, -3.7, 0.95]]
    return [[-2.8, -2.6, 1.05], [2.8, -2.6, 1.05], [-2.7, 3.4, 0.95], [2.7, 3.4, 0.95]]

reflectSegment(bx: double, by: double, vx: double, vy: double, x1: double, y1: double, x2: double, y2: double, rad: double) -> List:
    # Returns [hitFlag, newBx, newBy, newVx, newVy]
    sx = x2 - x1
    sy = y2 - y1
    segLen2 = sx * sx + sy * sy
    if segLen2 < 0.0001:
        return [0, bx, by, vx, vy]
    tRaw = ((bx - x1) * sx + (by - y1) * sy) / segLen2
    t = if tRaw < 0.0: 0.0 else: (if tRaw > 1.0: 1.0 else: tRaw)
    cx = x1 + sx * t
    cy = y1 + sy * t
    dx = bx - cx
    dy = by - cy
    d2 = dx * dx + dy * dy
    if d2 >= rad * rad or d2 < 0.000001:
        return [0, bx, by, vx, vy]
    dist = math.sqrt(d2)
    nx = dx / dist
    ny = dy / dist
    nbx = cx + nx * (rad + 0.01)
    nby = cy + ny * (rad + 0.01)
    vn = vx * nx + vy * ny
    if vn < 0.0:
        nvx = (vx - 2.0 * vn * nx) * 0.86
        nvy = (vy - 2.0 * vn * ny) * 0.86
        return [1, nbx, nby, nvx, nvy]
    return [1, nbx, nby, vx, vy]
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.courses as crs

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next_stage_btn", label: "⏭️ الملعب التالي")
retryBtn = viz.button("retry_hole_btn", label: "⛳ إعادة الحفرة")
resetBtn = viz.button("reset_btn", label: "🔄 بداية جديدة")

var lastNext = viz.state("lastNext", 0)
var lastRetry = viz.state("lastRetry", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var strokes = viz.state("strokes", 0)
var totalStrokes = viz.state("totalStrokes", 0)
var bx = viz.state("bx", 0.0)
var by = viz.state("by", -5.0)
var vx = viz.state("vx", 0.0)
var vy = viz.state("vy", 0.0)
var aiming = viz.state("aiming", false)
var aimStartX = viz.state("aimStartX", 0.0)
var aimStartY = viz.state("aimStartY", 0.0)
var aimCurX = viz.state("aimCurX", 0.0)
var aimCurY = viz.state("aimCurY", 0.0)
var holeTimer = viz.state("holeTimer", 0.0)
var sunk = viz.state("sunk", false)
var victory = viz.state("victory", false)
var msg = viz.state("msg", "اسحب للخلف للتصويب ثم ارفع إصبعك للضرب!")
var trail = viz.state("trail", [])
var hitRings = viz.state("hitRings", [])

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetBtn > lastReset:
    lastReset = resetBtn
    stage = 1
    score = 0
    strokes = 0
    totalStrokes = 0
    m0 = crs.courseMeta(1)
    bx = m0[2]
    by = m0[3]
    vx = 0.0
    vy = 0.0
    aiming = false
    sunk = false
    holeTimer = 0.0
    victory = false
    trail = []
    hitRings = []
    msg = "واحة جديدة! اسحب للخلف واضرب الكرة نحو الحفرة"
    audio.sfx("launch", volume: 0.65)

if retryBtn > lastRetry:
    lastRetry = retryBtn
    mr = crs.courseMeta(stage)
    bx = mr[2]
    by = mr[3]
    vx = 0.0
    vy = 0.0
    strokes = 0
    aiming = false
    sunk = false
    holeTimer = 0.0
    victory = false
    trail = []
    msg = "تمت إعادة الكرة لنقطة البداية"
    audio.sfx("click", volume: 0.5)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    mn = crs.courseMeta(stage)
    bx = mn[2]
    by = mn[3]
    vx = 0.0
    vy = 0.0
    strokes = 0
    aiming = false
    sunk = false
    holeTimer = 0.0
    victory = false
    trail = []
    hitRings = []
    msg = "انطلقت في {mn[0]}!"
    audio.sfx("levelup", volume: 0.7)

meta = crs.courseMeta(stage)
par = meta[1]
holeX = meta[4]
holeY = meta[5]
hasWm = meta[6] == 1
wmX = meta[7]
wmY = meta[8]
wmLen = meta[9]
wmAng = clk.time * meta[10]
bumpers = crs.courseBumpers(stage)
sands = crs.courseSands(stage)

speed = math.sqrt(vx * vx + vy * vy)
ballRad = 0.25

if not victory:
    if sunk:
        holeTimer = holeTimer - dt
        bx = bx + (holeX - bx) * 0.24
        by = by + (holeY - by) * 0.24
        if holeTimer <= 0.0:
            if stage >= 5:
                victory = true
                msg = "🏆 بطل غولف الواحة الذهبية! أكملت الملاعب الخمسة"
                audio.sfx("success", volume: 0.9)
            else:
                stage = stage + 1
                mNext = crs.courseMeta(stage)
                bx = mNext[2]
                by = mNext[3]
                vx = 0.0
                vy = 0.0
                strokes = 0
                sunk = false
                trail = []
                msg = "مرحباً بك في {mNext[0]} (Par {mNext[1]})"
                audio.sfx("levelup", volume: 0.75)
    else:
        # Drag-to-putt controls when ball is at rest
        if speed < 0.09:
            vx = 0.0
            vy = 0.0
            if ptr.down:
                if not aiming:
                    aiming = true
                    aimStartX = ptr.x
                    aimStartY = ptr.y
                aimCurX = ptr.x
                aimCurY = ptr.y
            else if aiming:
                aiming = false
                pdx = aimStartX - aimCurX
                pdy = aimStartY - aimCurY
                plen = math.sqrt(pdx * pdx + pdy * pdy)
                if plen > 0.22:
                    var power = plen * 3.35
                    if power > 13.8:
                        power = 13.8
                    vx = (pdx / plen) * power
                    vy = (pdy / plen) * power
                    strokes = strokes + 1
                    totalStrokes = totalStrokes + 1
                    trail = [[bx, by]]
                    msg = "ضربة رائعة! (الضربة #{strokes})"
                    audio.sfx("paddle", volume: 0.65, pitch: 0.95 + power * 0.03)
        else:
            aiming = false
            # 4 physics sub-steps for crisp angled wall & windmill collisions
            subDt = dt * 0.25
            var sub = 0
            while sub < 4:
                bx = bx + vx * subDt
                by = by + vy * subDt
                # Outer wooden arena rails
                if bx < -4.6 + ballRad:
                    bx = -4.6 + ballRad
                    vx = vx.abs() * 0.86
                    hitRings.add([bx, by, 0.14, "#FBBF24"])
                    audio.sfx("brick", volume: 0.35, pitch: 1.1)
                if bx > 4.6 - ballRad:
                    bx = 4.6 - ballRad
                    vx = -vx.abs() * 0.86
                    hitRings.add([bx, by, 0.14, "#FBBF24"])
                    audio.sfx("brick", volume: 0.35, pitch: 1.1)
                if by < -5.8 + ballRad:
                    by = -5.8 + ballRad
                    vy = vy.abs() * 0.86
                    hitRings.add([bx, by, 0.14, "#FBBF24"])
                    audio.sfx("brick", volume: 0.35, pitch: 1.1)
                if by > 5.8 - ballRad:
                    by = 5.8 - ballRad
                    vy = -vy.abs() * 0.86
                    hitRings.add([bx, by, 0.14, "#FBBF24"])
                    audio.sfx("brick", volume: 0.35, pitch: 1.1)

                # Angled wooden bumpers
                var bi = 0
                while bi < bumpers.length:
                    bp = bumpers[bi]
                    res = crs.reflectSegment(bx, by, vx, vy, bp[0], bp[1], bp[2], bp[3], ballRad + 0.14)
                    if res[0] == 1:
                        bx = res[1]
                        by = res[2]
                        vx = res[3]
                        vy = res[4]
                        hitRings.add([bx, by, 0.16, "#FDE047"])
                        audio.sfx("brick", volume: 0.42, pitch: 1.25)
                    bi = bi + 1

                # Spinning windmill blade blocker
                if hasWm:
                    wx1 = wmX - math.cos(wmAng) * wmLen
                    wy1 = wmY - math.sin(wmAng) * wmLen
                    wx2 = wmX + math.cos(wmAng) * wmLen
                    wy2 = wmY + math.sin(wmAng) * wmLen
                    wRes = crs.reflectSegment(bx, by, vx, vy, wx1, wy1, wx2, wy2, ballRad + 0.16)
                    if wRes[0] == 1:
                        bx = wRes[1]
                        by = wRes[2]
                        vx = wRes[3]
                        vy = wRes[4]
                        hitRings.add([bx, by, 0.22, "#38BDF8"])
                        audio.sfx("paddle", volume: 0.5, pitch: 0.8)
                sub = sub + 1

            # Check sand trap friction vs emerald turf friction
            var inSand = false
            var si = 0
            while si < sands.length:
                sd = sands[si]
                sdx = bx - sd[0]
                sdy = by - sd[1]
                if sdx * sdx + sdy * sdy < sd[2] * sd[2]:
                    inSand = true
                si = si + 1
            damp = if inSand: 0.84 else: 0.974
            vx = vx * damp
            vy = vy * damp

            # Record smooth motion trail
            if clk.frame % 2 == 0:
                trail.add([bx, by])
                if trail.length > 18:
                    var trimmed = []
                    var ti = 1
                    while ti < trail.length:
                        trimmed.add(trail[ti])
                        ti = ti + 1
                    trail = trimmed

            # Check glowing hole capture
            hdx = bx - holeX
            hdy = by - holeY
            hDist2 = hdx * hdx + hdy * hdy
            curSpd = math.sqrt(vx * vx + vy * vy)
            if hDist2 < 0.44 * 0.44 and curSpd < 8.8:
                sunk = true
                holeTimer = 1.45
                vx = 0.0
                vy = 0.0
                var bonus = 200
                if strokes == 1:
                    bonus = 500
                    msg = "✨ ضربة في الحفرة (Hole-in-One)! +500"
                else if strokes < par:
                    bonus = 350
                    msg = "🦅 بيردي رائع (Birdie)! +350"
                else if strokes == par:
                    bonus = 250
                    msg = "⛳ بار مثالي (Par)! +250"
                else:
                    bonus = 140
                    msg = "✓ في الحفرة! +140"
                score = score + bonus
                hitRings.add([holeX, holeY, 0.30, "#34D399"])
                audio.sfx("coin", volume: 0.8)
                audio.tone(784.0, ms: 160, wave: "sine", volume: 0.55)

# Update hit FX rings
var nextRings = []
var ri = 0
while ri < hitRings.length:
    rg = hitRings[ri]
    nr = rg[2] + dt * 2.9
    if nr < 1.15:
        nextRings.add([rg[0], rg[1], nr, rg[3]])
    ri = ri + 1
hitRings = nextRings

viz.setState("lastNext", lastNext)
viz.setState("lastRetry", lastRetry)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("strokes", strokes)
viz.setState("totalStrokes", totalStrokes)
viz.setState("bx", bx)
viz.setState("by", by)
viz.setState("vx", vx)
viz.setState("vy", vy)
viz.setState("aiming", aiming)
viz.setState("aimStartX", aimStartX)
viz.setState("aimStartY", aimStartY)
viz.setState("aimCurX", aimCurX)
viz.setState("aimCurY", aimCurY)
viz.setState("holeTimer", holeTimer)
viz.setState("sunk", sunk)
viz.setState("victory", victory)
viz.setState("msg", msg)
viz.setState("trail", trail)
viz.setState("hitRings", hitRings)

metaNow = crs.courseMeta(stage)
scene = viz.scene(title: "⛳ غولف الواحة الذهبية — {metaNow[0]}", grid: false, axes: false, bounds: [-6.0, 6.0, -7.0, 7.0], touch: true)

# Desert oasis background & golden frame
scene.rect("desert_bg", 0.0, 0.0, 11.9, 13.9, radius: 0.35, fillGradient: ["#2D1A0B", "#451A03", "#1C1208"], stroke: "#B45309", strokeWidth: 2.0)
# Wooden rail outer border
scene.rect("wood_frame", 0.0, 0.0, 9.7, 12.1, radius: 0.36, fillGradient: ["#92400E", "#78350F", "#451A03"], stroke: "#F59E0B", strokeWidth: 2.2, dropShadow: true)
# Lush emerald gradient fairway turf
scene.rect("turf", 0.0, 0.0, 9.2, 11.6, radius: 0.26, fillGradient: ["#166534", "#15803D", "#14532D"], stroke: "#34D399", strokeWidth: 1.6)

# Mowed emerald fairway stripes
var stIdx = 0
while stIdx < 6:
    sy = -4.8 + stIdx * 1.92
    scene.rect("stripe_{stIdx}", 0.0, sy, 9.0, 0.92, radius: 0.05, fill: "#22C55E1A", stroke: "#00000000")
    stIdx = stIdx + 1

# Decorative oasis palms along outer desert rim
scene.circle("palm1", [-5.3, 4.9], 0.55, stroke: "#10B981", fillGradient: ["#34D399", "#047857"], dropShadow: true)
scene.circle("palm2", [5.3, -4.8], 0.58, stroke: "#10B981", fillGradient: ["#34D399", "#047857"], dropShadow: true)
scene.circle("palm3", [5.3, 4.6], 0.48, stroke: "#10B981", fillGradient: ["#6EE7B7", "#065F46"], dropShadow: true)

# Golden sand traps
var sdi = 0
while sdi < sands.length:
    sd = sands[sdi]
    scene.circle("sand_rim_{sdi}", [sd[0], sd[1]], sd[2] + 0.08, stroke: "#FDE68A55", fill: "#92400E44")
    scene.circle("sand_{sdi}", [sd[0], sd[1]], sd[2], stroke: "#F59E0B", fillGradient: ["#FEF3C7", "#FCD34D", "#D97706"], dropShadow: true)
    sdi = sdi + 1

# Angled wooden bumpers with glowing golden trim
var bpi = 0
while bpi < bumpers.length:
    bp = bumpers[bpi]
    scene.curve("bmp_sh_{bpi}", [[bp[0], bp[1] - 0.08], [bp[2], bp[3] - 0.08]], color: "#00000066", strokeWidth: 7.5)
    scene.curve("bmp_{bpi}", [[bp[0], bp[1]], [bp[2], bp[3]]], gradient: ["#F59E0B", "#B45309", "#FDE047"], strokeWidth: 5.2, glow: true)
    scene.circle("bmp_e1_{bpi}", [bp[0], bp[1]], 0.16, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#F59E0B", "#92400E"])
    scene.circle("bmp_e2_{bpi}", [bp[2], bp[3]], 0.16, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#F59E0B", "#92400E"])
    bpi = bpi + 1

# Animated spinning windmill obstacle
if hasWm:
    wx1 = wmX - math.cos(wmAng) * wmLen
    wy1 = wmY - math.sin(wmAng) * wmLen
    wx2 = wmX + math.cos(wmAng) * wmLen
    wy2 = wmY + math.sin(wmAng) * wmLen
    scene.circle("wm_zone", [wmX, wmY], wmLen, stroke: "#38BDF82A", fill: "#0EA5E90D", dashed: true)
    scene.curve("wm_blade", [[wx1, wy1], [wx2, wy2]], gradient: ["#38BDF8", "#FDE047", "#38BDF8"], strokeWidth: 6.2, glow: true)
    scene.circle("wm_hub", [wmX, wmY], 0.36, stroke: "#FDE047", fillGradient: ["#FFFFFF", "#F59E0B", "#78350F"], glow: true, dropShadow: true)

# Glowing golf hole cup & animated pennant flag
hPulse = 0.06 * math.sin(clk.time * 5.0)
scene.circle("hole_glow", [holeX, holeY], 0.62 + hPulse, stroke: "#34D39988", fillGradient: ["#34D39955", "#10B98100"], glow: true)
scene.circle("hole_cup", [holeX, holeY], 0.36, stroke: "#FDE047", fillGradient: ["#1E293B", "#020617"], strokeWidth: 2.2)
flagWave = 0.12 * math.sin(clk.time * 6.5)
scene.segment("flag_pole", [holeX + 0.08, holeY], [holeX + 0.08, holeY + 1.25], color: "#F8FAFC", strokeWidth: 2.2)
scene.polygon("flag_cloth", [[holeX + 0.08, holeY + 1.25], [holeX + 0.92, holeY + 1.0 + flagWave], [holeX + 0.08, holeY + 0.78]], stroke: "#FEF08A", fillGradient: ["#F43F5E", "#F59E0B"], glow: true, closed: true)

# Ball motion trail
if trail.length >= 2:
    scene.curve("b_trail", trail, gradient: ["#34D39933", "#FDE047AA", "#FFFFFF"], strokeWidth: 2.6, glow: true)

# Drag-to-putt dotted aim preview
if aiming and not sunk:
    adx = aimStartX - aimCurX
    ady = aimStartY - aimCurY
    alen = math.sqrt(adx * adx + ady * ady)
    if alen > 0.15:
        clampedLen = if alen > 4.2: 4.2 else: alen
        ux = adx / alen
        uy = ady / alen
        pRatio = clampedLen / 4.2
        aimCol = if pRatio > 0.75: "#FB7185" else: (if pRatio > 0.42: "#FBBF24" else: "#34D399")
        scene.curve("aim_vec", [[bx, by], [bx + ux * clampedLen * 1.15, by + uy * clampedLen * 1.15]], gradient: ["#FFFFFF", aimCol], strokeWidth: 3.4, glow: true, showHead: true)
        var dIdx = 1
        while dIdx <= 5:
            frac = dIdx * 0.22 * clampedLen
            scene.circle("dot_{dIdx}", [bx + ux * frac, by + uy * frac], 0.08, stroke: "#FFFFFF", fill: aimCol, glow: true)
            dIdx = dIdx + 1
        scene.circle("pwr_ring", [bx, by], 0.42 + pRatio * 0.45, stroke: aimCol, fill: "#00000000", dashed: true)

# 3D shaded golf ball
bScale = if sunk: 0.14 else: ballRad
scene.circle("golf_ball", [bx, by], bScale, stroke: "#E2E8F0", fillGradient: ["#FFFFFF", "#F1F5F9", "#94A3B8"], glow: not sunk, dropShadow: true)

# Expanding impact FX rings
var r2 = 0
while r2 < hitRings.length:
    rg2 = hitRings[r2]
    scene.circle("fx_{r2}", [rg2[0], rg2[1]], rg2[2], stroke: rg2[3], fill: "#00000000", glow: true)
    r2 = r2 + 1

# Top & bottom HUD labels
scene.label("top_hdr", [0.0, 6.45], "{metaNow[0]}  ·  Par {metaNow[1]}", color: "#FEF08A", fontSize: 13.5, bold: true, align: "center", bg: "#0F172ACC")
scene.label("bot_msg", [0.0, -6.42], msg, color: "#E2E8F0", fontSize: 11.5, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("win_card", 0.0, 0.0, 9.2, 2.7, radius: 0.32, fillGradient: ["#0F172AEE", "#064E3BEE"], stroke: "#FDE047", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("win_t1", [0.0, 0.45], "🏆 بطل الواحة الذهبية!", color: "#FDE047", fontSize: 17.0, bold: true, align: "center")
    scene.label("win_t2", [0.0, -0.45], "النقاط: {score}  ·  مجموع الضربات: {totalStrokes}", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")

scene.readout("الملعب", "{stage}/5", color: "#34D399")
scene.readout("الضربات", "{strokes} (Par {par})", color: "#FBBF24")
scene.readout("النقاط", score, color: "#38BDF8")
scene.render()
''',
      },
    );

// ============================================================================
// 2. NEON POOL BILLIARDS — 5-Stage 2D Elastic Physics Trick-Shot Billiards
// ============================================================================

QudsWorkspace buildNeonPoolBilliardsWorkspace() => QudsWorkspace(
      name: 'game_neon_pool_billiards',
      packageName: 'game_neon_pool_billiards',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_neon_pool_billiards",
  "title": "البلياردو الفيزيائي النيون — Neon Pool Billiards",
  "genre": "defensePhysics",
  "stages": [
    {"id": 1, "name": "الضربة الافتتاحية", "balls": 3},
    {"id": 2, "name": "مثلث الزمرد", "balls": 5},
    {"id": 3, "name": "الممر النيوني", "balls": 6},
    {"id": 4, "name": "نجمة المحترفين", "balls": 7},
    {"id": 5, "name": "بطولة الماستر الكبرى", "balls": 8}
  ]
}
''',
        'game/tables.quds':
            r'''# 5 Neon Pool Billiards trick-shot racks & palettes

tableMeta(stage: int) -> List:
    # [titleAr, felt1, felt2, neonRim]
    if stage == 1:
        return ["الطاولة 1 · الضربة الافتتاحية", "#065F46", "#064E3B", "#34D399"]
    if stage == 2:
        return ["الطاولة 2 · مثلث الزمرد", "#0F4C5C", "#083344", "#38BDF8"]
    if stage == 3:
        return ["الطاولة 3 · الممر النيوني", "#1E3A8A", "#172554", "#818CF8"]
    if stage == 4:
        return ["الطاولة 4 · نجمة المحترفين", "#4C1D95", "#2E1065", "#E879F9"]
    return ["الطاولة 5 · بطولة الماستر الكبرى", "#7F1D1D", "#450A0A", "#FBBF24"]

spawnBalls(stage: int) -> List:
    # Ball record: [x, y, vx, vy, active(1/0), isCue(1/0), lightCol, darkCol, num]
    var b = []
    # Cue ball at index 0
    b.add([0.0, -3.55, 0.0, 0.0, 1, 1, "#F8FAFC", "#94A3B8", 0])
    if stage == 1:
        b.add([0.0, 1.3, 0.0, 0.0, 1, 0, "#FACC15", "#B45309", 1])
        b.add([-1.35, 3.0, 0.0, 0.0, 1, 0, "#38BDF8", "#0369A1", 2])
        b.add([1.35, 3.0, 0.0, 0.0, 1, 0, "#FB7185", "#BE123C", 3])
        return b
    if stage == 2:
        b.add([0.0, 1.4, 0.0, 0.0, 1, 0, "#FACC15", "#B45309", 1])
        b.add([-0.42, 2.15, 0.0, 0.0, 1, 0, "#38BDF8", "#0369A1", 2])
        b.add([0.42, 2.15, 0.0, 0.0, 1, 0, "#FB7185", "#BE123C", 3])
        b.add([-0.84, 2.9, 0.0, 0.0, 1, 0, "#C084FC", "#7E22CE", 4])
        b.add([0.84, 2.9, 0.0, 0.0, 1, 0, "#34D399", "#047857", 5])
        return b
    if stage == 3:
        b.add([-2.3, 0.2, 0.0, 0.0, 1, 0, "#FACC15", "#B45309", 1])
        b.add([2.3, 0.2, 0.0, 0.0, 1, 0, "#38BDF8", "#0369A1", 2])
        b.add([-1.5, 2.5, 0.0, 0.0, 1, 0, "#FB7185", "#BE123C", 3])
        b.add([1.5, 2.5, 0.0, 0.0, 1, 0, "#C084FC", "#7E22CE", 4])
        b.add([-2.8, 4.2, 0.0, 0.0, 1, 0, "#FB923C", "#C2410C", 5])
        b.add([2.8, 4.2, 0.0, 0.0, 1, 0, "#34D399", "#047857", 6])
        return b
    if stage == 4:
        b.add([0.0, 2.1, 0.0, 0.0, 1, 0, "#334155", "#020617", 8])
        b.add([0.0, 0.85, 0.0, 0.0, 1, 0, "#FACC15", "#B45309", 1])
        b.add([0.0, 3.35, 0.0, 0.0, 1, 0, "#38BDF8", "#0369A1", 2])
        b.add([-1.1, 1.48, 0.0, 0.0, 1, 0, "#FB7185", "#BE123C", 3])
        b.add([1.1, 1.48, 0.0, 0.0, 1, 0, "#C084FC", "#7E22CE", 4])
        b.add([-1.1, 2.72, 0.0, 0.0, 1, 0, "#FB923C", "#C2410C", 5])
        b.add([1.1, 2.72, 0.0, 0.0, 1, 0, "#34D399", "#047857", 6])
        return b
    b.add([0.0, 1.0, 0.0, 0.0, 1, 0, "#FACC15", "#B45309", 1])
    b.add([-0.42, 1.75, 0.0, 0.0, 1, 0, "#38BDF8", "#0369A1", 2])
    b.add([0.42, 1.75, 0.0, 0.0, 1, 0, "#FB7185", "#BE123C", 3])
    b.add([-0.84, 2.5, 0.0, 0.0, 1, 0, "#C084FC", "#7E22CE", 4])
    b.add([0.0, 2.5, 0.0, 0.0, 1, 0, "#334155", "#020617", 8])
    b.add([0.84, 2.5, 0.0, 0.0, 1, 0, "#FB923C", "#C2410C", 5])
    b.add([-0.42, 3.25, 0.0, 0.0, 1, 0, "#34D399", "#047857", 6])
    b.add([0.42, 3.25, 0.0, 0.0, 1, 0, "#F472B6", "#9D174D", 7])
    return b

pocketsList() -> List:
    return [
        [-4.45, -5.75], [4.45, -5.75],
        [-4.55, 0.0], [4.55, 0.0],
        [-4.45, 5.75], [4.45, 5.75]
    ]
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.tables as tbl

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next_stage_btn", label: "⏭️ الطاولة التالية")
resetBtn = viz.button("reset_btn", label: "🔄 إعادة الطاولة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var shots = viz.state("shots", 0)
var balls = viz.state("balls", tbl.spawnBalls(1))
var aiming = viz.state("aiming", false)
var aimX = viz.state("aimX", 0.0)
var aimY = viz.state("aimY", -3.55)
var clearTimer = viz.state("clearTimer", 0.0)
var victory = viz.state("victory", false)
var msg = viz.state("msg", "اسحب العصا للخلف للتصويب ثم أطلق الضربة!")
var pocketFx = viz.state("pocketFx", [])

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetBtn > lastReset:
    lastReset = resetBtn
    shots = 0
    balls = tbl.spawnBalls(stage)
    aiming = false
    clearTimer = 0.0
    victory = false
    pocketFx = []
    msg = "تمت إعادة ترتيب الكرات!"
    audio.sfx("launch", volume: 0.6)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    shots = 0
    balls = tbl.spawnBalls(stage)
    aiming = false
    clearTimer = 0.0
    victory = false
    pocketFx = []
    mN = tbl.tableMeta(stage)
    msg = "انتقلت إلى {mN[0]}"
    audio.sfx("levelup", volume: 0.75)

pockets = tbl.pocketsList()
ballR = 0.34
minDist = ballR * 2.0

# Check if any ball is moving
var anyMoving = false
var mi = 0
while mi < balls.length:
    bm = balls[mi]
    if bm[4] == 1:
        sp2 = bm[2] * bm[2] + bm[3] * bm[3]
        if sp2 > 0.012:
            anyMoving = true
    mi = mi + 1

if not victory:
    if clearTimer > 0.0:
        clearTimer = clearTimer - dt
        if clearTimer <= 0.0:
            if stage >= 5:
                victory = true
                msg = "🏆 بطل البلياردو النيون! أنهيت جميع الطاولات الخمس"
                audio.sfx("success", volume: 0.9)
            else:
                stage = stage + 1
                balls = tbl.spawnBalls(stage)
                shots = 0
                mn2 = tbl.tableMeta(stage)
                msg = "طاولة جديدة: {mn2[0]}"
                audio.sfx("levelup", volume: 0.8)
    else if not anyMoving:
        # Respawn cue ball if scratched
        if balls[0][4] == 0:
            balls[0][0] = 0.0
            balls[0][1] = -3.55
            balls[0][2] = 0.0
            balls[0][3] = 0.0
            balls[0][4] = 1
            msg = "عودة الكرة البيضاء للمكان — صوب بحذر!"

        cue = balls[0]
        if ptr.down:
            aiming = true
            aimX = ptr.x
            aimY = ptr.y
        else if aiming:
            aiming = false
            dx = cue[0] - aimX
            dy = cue[1] - aimY
            dlen = math.sqrt(dx * dx + dy * dy)
            if dlen > 0.25:
                var pwr = dlen * 4.4
                if pwr > 17.5:
                    pwr = 17.5
                cue[2] = (dx / dlen) * pwr
                cue[3] = (dy / dlen) * pwr
                shots = shots + 1
                msg = "ضربة قوية! (الضربة #{shots})"
                audio.sfx("paddle", volume: 0.7, pitch: 0.95 + pwr * 0.025)
    else:
        aiming = false
        # 4 physics substeps: cushion bounces + 2D elastic ball-ball collisions + pockets
        subDt = dt * 0.25
        var sub = 0
        while sub < 4:
            # Integrate positions & cushion bounces
            var i = 0
            while i < balls.length:
                b = balls[i]
                if b[4] == 1:
                    var nx = b[0] + b[2] * subDt
                    var ny = b[1] + b[3] * subDt
                    var nvx = b[2]
                    var nvy = b[3]

                    # Check 6 glowing pockets first
                    var inPocket = false
                    var pk = 0
                    while pk < 6:
                        p = pockets[pk]
                        pdx = nx - p[0]
                        pdy = ny - p[1]
                        if pdx * pdx + pdy * pdy < 0.56 * 0.56:
                            inPocket = true
                            pocketFx.add([p[0], p[1], 0.25, b[6]])
                            break
                        pk = pk + 1

                    if inPocket:
                        b[4] = 0
                        b[2] = 0.0
                        b[3] = 0.0
                        if b[5] == 1:
                            score = if score >= 50: score - 50 else: 0
                            msg = "⚠️ خطأ! سقطت الكرة البيضاء (-50)"
                            audio.sfx("crash", volume: 0.65)
                        else:
                            score = score + 150
                            msg = "🎯 كرة في الجيب! +150 نقطة"
                            audio.sfx("coin", volume: 0.78, pitch: 1.05)
                    else:
                        if nx < -4.5 + ballR:
                            nx = -4.5 + ballR
                            nvx = nvx.abs() * 0.88
                            audio.sfx("brick", volume: 0.25, pitch: 0.9)
                        if nx > 4.5 - ballR:
                            nx = 4.5 - ballR
                            nvx = -nvx.abs() * 0.88
                            audio.sfx("brick", volume: 0.25, pitch: 0.9)
                        if ny < -5.8 + ballR:
                            ny = -5.8 + ballR
                            nvy = nvy.abs() * 0.88
                            audio.sfx("brick", volume: 0.25, pitch: 0.9)
                        if ny > 5.8 - ballR:
                            ny = 5.8 - ballR
                            nvy = -nvy.abs() * 0.88
                            audio.sfx("brick", volume: 0.25, pitch: 0.9)
                        b[0] = nx
                        b[1] = ny
                        b[2] = nvx
                        b[3] = nvy
                i = i + 1

            # Elastic pairwise ball-ball collisions
            var a = 0
            while a < balls.length:
                ba = balls[a]
                if ba[4] == 1:
                    var c = a + 1
                    while c < balls.length:
                        bc = balls[c]
                        if bc[4] == 1:
                            cdx = bc[0] - ba[0]
                            cdy = bc[1] - ba[1]
                            d2 = cdx * cdx + cdy * cdy
                            if d2 < minDist * minDist and d2 > 0.00001:
                                dist = math.sqrt(d2)
                                nx = cdx / dist
                                ny = cdy / dist
                                overlap = (minDist - dist) * 0.51
                                ba[0] = ba[0] - nx * overlap
                                ba[1] = ba[1] - ny * overlap
                                bc[0] = bc[0] + nx * overlap
                                bc[1] = bc[1] + ny * overlap
                                rvx = bc[2] - ba[2]
                                rvy = bc[3] - ba[3]
                                vn = rvx * nx + rvy * ny
                                if vn < 0.0:
                                    imp = -0.95 * vn
                                    ba[2] = ba[2] - imp * nx
                                    ba[3] = ba[3] - imp * ny
                                    bc[2] = bc[2] + imp * nx
                                    bc[3] = bc[3] + imp * ny
                                    audio.sfx("brick", volume: 0.45, pitch: 1.35)
                        c = c + 1
                a = a + 1
            sub = sub + 1

        # Smooth felt rolling friction
        var fi = 0
        while fi < balls.length:
            bf = balls[fi]
            if bf[4] == 1:
                bf[2] = bf[2] * 0.985
                bf[3] = bf[3] * 0.985
                if bf[2] * bf[2] + bf[3] * bf[3] < 0.012:
                    bf[2] = 0.0
                    bf[3] = 0.0
            fi = fi + 1

    # Count remaining colored balls
    var rem = 0
    var ri = 1
    while ri < balls.length:
        if balls[ri][4] == 1:
            rem = rem + 1
        ri = ri + 1
    if rem == 0 and clearTimer <= 0.0:
        clearTimer = 1.4
        score = score + 300
        msg = "✨ طاولة نظيفة! +300 مكافأة إتقان"
        audio.sfx("levelup", volume: 0.85)

# Update pocket glow rings
var nextFx = []
var fxi = 0
while fxi < pocketFx.length:
    fx = pocketFx[fxi]
    nr = fx[2] + dt * 2.8
    if nr < 1.3:
        nextFx.add([fx[0], fx[1], nr, fx[3]])
    fxi = fxi + 1
pocketFx = nextFx

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("shots", shots)
viz.setState("balls", balls)
viz.setState("aiming", aiming)
viz.setState("aimX", aimX)
viz.setState("aimY", aimY)
viz.setState("clearTimer", clearTimer)
viz.setState("victory", victory)
viz.setState("msg", msg)
viz.setState("pocketFx", pocketFx)

meta = tbl.tableMeta(stage)
scene = viz.scene(title: "🎱 البلياردو النيون — {meta[0]}", grid: false, axes: false, bounds: [-6.0, 6.0, -7.2, 7.2], touch: true)

# Neon lounge backdrop + outer sleek rails + luminous felt
scene.rect("room_bg", 0.0, 0.0, 11.9, 14.3, radius: 0.3, fillGradient: ["#050816", "#0F172A", "#030712"], stroke: "#1E293B")
scene.rect("rail_out", 0.0, 0.0, 9.95, 12.55, radius: 0.45, fillGradient: ["#1E293B", "#0F172A", "#020617"], stroke: meta[3], strokeWidth: 2.6, glow: true, dropShadow: true)
scene.rect("felt", 0.0, 0.0, 9.0, 11.6, radius: 0.25, fillGradient: [meta[1], meta[2], "#041614"], stroke: "#FFFFFF22", strokeWidth: 1.4)

# Table markings: baulk line & head spot
scene.segment("baulk_ln", [-4.35, -3.55], [4.35, -3.55], color: "#FFFFFF22", dashed: true, strokeWidth: 1.4)
scene.circle("head_spot", [0.0, 2.0], 0.10, stroke: "#FFFFFF33", fill: "#FFFFFF22")
scene.circle("foot_spot", [0.0, -3.55], 0.10, stroke: "#FFFFFF33", fill: "#FFFFFF22")

# 6 Glowing corner & side pockets
var pki = 0
while pki < 6:
    pk = pockets[pki]
    scene.circle("pk_g_{pki}", [pk[0], pk[1]], 0.62, stroke: meta[3], fillGradient: [meta[3], "#00000000"], glow: true)
    scene.circle("pk_{pki}", [pk[0], pk[1]], 0.44, stroke: "#F8FAFC55", fillGradient: ["#0F172A", "#000000"], strokeWidth: 1.6)
    pki = pki + 1

# Aiming cue stick & glowing dotted trajectory line
if aiming and balls[0][4] == 1 and not victory:
    cb = balls[0]
    adx = cb[0] - aimX
    ady = cb[1] - aimY
    alen = math.sqrt(adx * adx + ady * ady)
    if alen > 0.22:
        ux = adx / alen
        uy = ady / alen
        pull = if alen > 3.6: 3.6 else: alen
        # Glowing forward aim guide
        scene.curve("aim_ray", [[cb[0] + ux * 0.4, cb[1] + uy * 0.4], [cb[0] + ux * 5.2, cb[1] + uy * 5.2]], gradient: ["#FFFFFF", meta[3], "#38BDF822"], strokeWidth: 2.6, glow: true, showHead: true)
        # Sleek wooden-neon cue stick behind the cue ball
        tipX = cb[0] - ux * (0.55 + pull * 0.48)
        tipY = cb[1] - uy * (0.55 + pull * 0.48)
        buttX = tipX - ux * 3.8
        buttY = tipY - uy * 3.8
        scene.curve("cue_stick", [[buttX, buttY], [tipX, tipY]], gradient: ["#78350F", "#F59E0B", "#E0F2FE"], strokeWidth: 4.8, glow: true)

# Render 3D shaded billiard balls
var remCount = 0
var bi2 = 0
while bi2 < balls.length:
    b2 = balls[bi2]
    if b2[4] == 1:
        if b2[5] == 0:
            remCount = remCount + 1
        strokeCol = if b2[5] == 1: "#38BDF8" else: "#F8FAFC"
        scene.circle("ball_{bi2}", [b2[0], b2[1]], ballR, stroke: strokeCol, fillGradient: ["#FFFFFF", b2[6], b2[7]], glow: true, dropShadow: true)
        if b2[5] == 0:
            scene.label("bn_{bi2}", [b2[0], b2[1] - 0.04], "{b2[8]}", color: "#FFFFFF", fontSize: 9.5, bold: true, align: "center")
    bi2 = bi2 + 1

# Pocket celebration FX rings
var fx2 = 0
while fx2 < pocketFx.length:
    rf = pocketFx[fx2]
    scene.circle("pfx_{fx2}", [rf[0], rf[1]], rf[2], stroke: rf[3], fill: "#00000000", glow: true)
    fx2 = fx2 + 1

scene.label("t_hdr", [0.0, 6.72], "{meta[0]}", color: meta[3], fontSize: 13.5, bold: true, align: "center", bg: "#0F172ACC")
scene.label("t_msg", [0.0, -6.72], msg, color: "#E2E8F0", fontSize: 11.5, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("p_win", 0.0, 0.0, 9.2, 2.7, radius: 0.34, fillGradient: ["#0F172AEE", "#1E1B4BEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("pw1", [0.0, 0.42], "🏆 أستاذ البلياردو النيون!", color: "#FDE047", fontSize: 17.0, bold: true, align: "center")
    scene.label("pw2", [0.0, -0.42], "النقاط النهائية: {score}", color: "#38BDF8", fontSize: 13.5, bold: true, align: "center")

scene.readout("الطاولة", "{stage}/5", color: meta[3])
scene.readout("المتبقي", "{remCount} 🎱", color: "#FB7185")
scene.readout("الضربات", shots, color: "#FBBF24")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 3. ORBITAL LANDER PRO — 5 Planetary Worlds Lunar/Planetary Descent Physics
// ============================================================================

QudsWorkspace buildOrbitalLanderProWorkspace() => QudsWorkspace(
      name: 'game_orbital_lander_pro',
      packageName: 'game_orbital_lander_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_orbital_lander_pro",
  "title": "هبوط المركبة القمرية — Orbital Lander Pro",
  "genre": "defensePhysics",
  "worlds": [
    {"id": 1, "name": "القمر (Moon)", "gravity": 1.35},
    {"id": 2, "name": "المريخ (Mars)", "gravity": 2.05},
    {"id": 3, "name": "تيتان (Titan)", "gravity": 1.65},
    {"id": 4, "name": "أوروبا (Europa)", "gravity": 1.55},
    {"id": 5, "name": "سيريس (Ceres)", "gravity": 2.35}
  ]
}
''',
        'game/worlds.quds':
            r'''# 5 Planetary Worlds: unique gravity, crosswind, atmosphere, terrain & landing pads

worldMeta(stage: int) -> List:
    # [nameAr, grav, wind, skyTop, skyBot, rockTop, rockBot, accent, padX, padY, padHalfW]
    if stage == 1:
        return ["العالم 1 · القمر (Moon)", 1.35, 0.0, "#020617", "#0F172A", "#94A3B8", "#334155", "#38BDF8", 0.0, -2.55, 1.35]
    if stage == 2:
        return ["العالم 2 · المريخ (Mars)", 2.05, 0.24, "#1C0A09", "#451A03", "#EA580C", "#7C2D12", "#FB923C", 2.1, -2.45, 1.18]
    if stage == 3:
        return ["العالم 3 · تيتان (Titan)", 1.65, -0.35, "#171204", "#422006", "#D97706", "#713F12", "#FDE047", -2.2, -2.65, 1.12]
    if stage == 4:
        return ["العالم 4 · أوروبا (Europa)", 1.55, 0.18, "#041629", "#0C4A6E", "#7DD3FC", "#0369A1", "#38BDF8", 0.3, -2.75, 1.02]
    return ["العالم 5 · سيريس (Ceres)", 2.35, -0.28, "#0D061A", "#2E1065", "#A855F7", "#3B0764", "#E879F9", -1.4, -2.55, 0.96]

terrainPoints(stage: int) -> List:
    # Piecewise ridge profile across x = -6..6 with flat plateau around landing pad
    if stage == 1:
        return [[-6.0, -0.8], [-4.5, -1.6], [-3.0, -1.0], [-1.5, -2.55], [1.5, -2.55], [3.0, -1.2], [4.5, -1.8], [6.0, -0.7]]
    if stage == 2:
        return [[-6.0, -0.2], [-4.4, -1.4], [-2.5, -0.6], [-0.4, -2.0], [0.8, -2.45], [3.4, -2.45], [4.7, -0.9], [6.0, -0.3]]
    if stage == 3:
        return [[-6.0, -0.5], [-3.5, -2.65], [-0.9, -2.65], [0.6, -0.9], [2.4, -1.7], [4.2, -0.5], [6.0, -1.1]]
    if stage == 4:
        return [[-6.0, 0.1], [-4.2, -1.1], [-2.4, -0.3], [-0.9, -2.75], [1.5, -2.75], [2.9, -0.4], [4.5, -1.3], [6.0, 0.2]]
    return [[-6.0, 0.3], [-4.4, -0.8], [-2.5, -2.55], [-0.3, -2.55], [1.4, -0.4], [3.2, -1.5], [4.8, -0.2], [6.0, 0.4]]

sampleTerrainY(pts: List, x: double) -> double:
    var i = 0
    while i < pts.length - 1:
        p1 = pts[i]
        p2 = pts[i + 1]
        if x >= p1[0] and x <= p2[0]:
            span = p2[0] - p1[0]
            if span < 0.0001:
                return p1[1]
            t = (x - p1[0]) / span
            return p1[1] + (p2[1] - p1[1]) * t
        i = i + 1
    return -2.6
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.worlds as wrd

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next_stage_btn", label: "⏭️ الكوكب التالي")
resetBtn = viz.button("reset_btn", label: "🔄 إعادة الإقلاع")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var lx = viz.state("lx", -2.6)
var ly = viz.state("ly", 4.3)
var vx = viz.state("vx", 0.45)
var vy = viz.state("vy", -0.15)
var angle = viz.state("angle", 0.0)
var fuel = viz.state("fuel", 100.0)
var thrusting = viz.state("thrusting", false)
var sideJet = viz.state("sideJet", 0)
var status = viz.state("status", 0)
var statusTimer = viz.state("statusTimer", 0.0)
var victory = viz.state("victory", false)
var msg = viz.state("msg", "اضغط أزرار الدفع بالأسفل للهبوط الآمن على المنصة!")
var smoke = viz.state("smoke", [])

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetBtn > lastReset:
    lastReset = resetBtn
    lx = -2.4
    ly = 4.35
    vx = 0.4
    vy = -0.1
    angle = 0.0
    fuel = 100.0
    status = 0
    statusTimer = 0.0
    victory = false
    smoke = []
    msg = "جاهز للهبوط — حافظ على سرعة هبوط أقل من 2.4!"
    audio.sfx("launch", volume: 0.65)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    lx = if stage % 2 == 0: -2.6 else: 2.2
    ly = 4.35
    vx = if stage % 2 == 0: 0.5 else: -0.45
    vy = -0.1
    angle = 0.0
    fuel = 100.0
    status = 0
    statusTimer = 0.0
    victory = false
    smoke = []
    mw = wrd.worldMeta(stage)
    msg = "دخول مدار {mw[0]}"
    audio.sfx("levelup", volume: 0.75)

wMeta = wrd.worldMeta(stage)
grav = wMeta[1]
wind = wMeta[2]
padX = wMeta[8]
padY = wMeta[9]
padHW = wMeta[10]
tPts = wrd.terrainPoints(stage)

thrusting = false
sideJet = 0

if not victory:
    if status == 1:
        # Safe landing celebration countdown
        statusTimer = statusTimer - dt
        if statusTimer <= 0.0:
            if stage >= 5:
                victory = true
                msg = "🏆 رائد فضاء أسطوري! هبطت بنجاح على العوالم الخمسة"
                audio.sfx("success", volume: 0.9)
            else:
                stage = stage + 1
                lx = if stage % 2 == 0: -2.5 else: 2.3
                ly = 4.35
                vx = if stage % 2 == 0: 0.45 else: -0.4
                vy = -0.1
                angle = 0.0
                fuel = 100.0
                status = 0
                smoke = []
                mw2 = wrd.worldMeta(stage)
                msg = "مهمة جديدة: الهبوط على {mw2[0]}"
                audio.sfx("levelup", volume: 0.8)
    else if status == 0:
        # Touch controls: bottom 3 glowing cockpit pads + intuitive upper-screen steer
        if ptr.down and fuel > 0.0:
            if ptr.y < -3.85:
                if ptr.x < -1.85:
                    sideJet = -1
                    angle = angle + 1.45 * dt
                    vx = vx - 1.9 * dt
                    fuel = fuel - 7.5 * dt
                else if ptr.x > 1.85:
                    sideJet = 1
                    angle = angle - 1.45 * dt
                    vx = vx + 1.9 * dt
                    fuel = fuel - 7.5 * dt
                else:
                    thrusting = true
            else:
                thrusting = true
                if ptr.x < lx - 0.5:
                    sideJet = -1
                    angle = angle + 1.2 * dt
                    vx = vx - 1.3 * dt
                else if ptr.x > lx + 0.5:
                    sideJet = 1
                    angle = angle - 1.2 * dt
                    vx = vx + 1.3 * dt

        # Gentle aerodynamic/gyro stabilizer when not rotating
        if sideJet == 0:
            angle = angle * 0.96
        if angle > 0.72:
            angle = 0.72
        if angle < -0.72:
            angle = -0.72

        if thrusting and fuel > 0.0:
            thrustAcc = 5.4
            vx = vx - math.sin(angle) * thrustAcc * dt
            vy = vy + math.cos(angle) * thrustAcc * dt
            fuel = fuel - 16.5 * dt
            if clk.frame % 4 == 0:
                audio.sfx("boost", volume: 0.28, pitch: 0.85)
                smoke.add([lx + math.sin(angle) * 0.65, ly - math.cos(angle) * 0.65, 0.16, "#38BDF8"])

        if fuel < 0.0:
            fuel = 0.0

        # Gravity & planetary wind
        vx = vx + wind * dt
        vy = vy - grav * dt
        lx = lx + vx * dt
        ly = ly + vy * dt

        # Soft atmospheric walls
        if lx < -5.3:
            lx = -5.3
            vx = vx.abs() * 0.4
        if lx > 5.3:
            lx = 5.3
            vx = -vx.abs() * 0.4
        if ly > 5.4:
            ly = 5.4
            vy = -0.2

        # Terrain & landing pad collision check
        groundY = wrd.sampleTerrainY(tPts, lx)
        footY = ly - 0.52
        if footY <= groundY:
            ly = groundY + 0.52
            onPad = (lx - padX).abs() <= (padHW - 0.12)
            safeV = vy.abs() <= 2.45 and vx.abs() <= 1.75 and angle.abs() <= 0.45
            if onPad and safeV:
                status = 1
                statusTimer = 1.65
                vx = 0.0
                vy = 0.0
                angle = 0.0
                fBonus = (fuel * 4.0).round()
                score = score + 300 + fBonus
                msg = "✅ هبوط مثالي! مكافأة الوقود +{fBonus}"
                smoke.add([lx, groundY, 0.32, "#34D399"])
                audio.sfx("levelup", volume: 0.85)
            else:
                status = 2
                vx = 0.0
                vy = 0.0
                msg = if not onPad: "💥 تحطم خارج منصة الهبوط! اضغط إعادة الإقلاع" else: "💥 سرعة الهبوط عالية جداً! اضغط إعادة الإقلاع"
                smoke.add([lx, ly, 0.35, "#FB7185"])
                smoke.add([lx + 0.3, ly + 0.2, 0.25, "#FBBF24"])
                audio.sfx("explosion", volume: 0.88)

# Update exhaust / explosion rings
var nextSmoke = []
var smi = 0
while smi < smoke.length:
    sm = smoke[smi]
    nr = sm[2] + dt * 2.2
    if nr < 1.35:
        nextSmoke.add([sm[0], sm[1] - dt * 0.4, nr, sm[3]])
    smi = smi + 1
smoke = nextSmoke

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("lx", lx)
viz.setState("ly", ly)
viz.setState("vx", vx)
viz.setState("vy", vy)
viz.setState("angle", angle)
viz.setState("fuel", fuel)
viz.setState("thrusting", thrusting)
viz.setState("sideJet", sideJet)
viz.setState("status", status)
viz.setState("statusTimer", statusTimer)
viz.setState("victory", victory)
viz.setState("msg", msg)
viz.setState("smoke", smoke)

metaNow = wrd.worldMeta(stage)
ptsNow = wrd.terrainPoints(stage)
scene = viz.scene(title: "🚀 هبوط المركبة القمرية — {metaNow[0]}", grid: false, axes: false, bounds: [-6.0, 6.0, -6.5, 6.5], touch: true)

# Atmospheric space gradient sky
scene.rect("sky_bg", 0.0, 0.0, 11.9, 12.9, radius: 0.25, fillGradient: [metaNow[3], metaNow[4], "#020617"], stroke: "#1E293B")

# Starfield + distant glowing planet
var st = 0
while st < 20:
    sx = ((st * 43.1 + stage * 17.0) % 11.0) - 5.5
    sy = 0.8 + ((st * 23.7 + stage * 9.0) % 4.9)
    scene.circle("star_{st}", [sx, sy], 0.045, stroke: "#00000000", fill: "#F8FAFCAA")
    st = st + 1

pxOrb = if stage % 2 == 0: 3.7 else: -3.7
scene.circle("orb_h", [pxOrb, 4.1], 1.15, stroke: "#00000000", fillGradient: [metaNow[7], "#00000000"])
scene.circle("orb_b", [pxOrb, 4.1], 0.68, stroke: metaNow[7], fillGradient: ["#FFFFFF", metaNow[7], metaNow[4]], glow: true)

# Build closed planetary terrain polygon
var poly = []
var ti = 0
while ti < ptsNow.length:
    poly.add(ptsNow[ti])
    ti = ti + 1
poly.add([6.0, -6.4])
poly.add([-6.0, -6.4])
scene.polygon("terrain", poly, stroke: metaNow[7], fillGradient: [metaNow[5], metaNow[6], "#090D16"], strokeWidth: 2.2, dropShadow: true, closed: true)

# Glowing landing pad & twin pulsing beacons
padCol = if status == 1: "#34D399" else: "#38BDF8"
bPulse = 0.08 * math.sin(clk.time * 7.0)
scene.rect("pad_base", padX, padY - 0.10, padHW * 2.0, 0.22, radius: 0.08, fillGradient: ["#F8FAFC", padCol, "#0F172A"], stroke: "#FEF08A", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.circle("bcnL", [padX - padHW + 0.06, padY + 0.14], 0.14 + bPulse, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#34D399", "#059669"], glow: true)
scene.circle("bcnR", [padX + padHW - 0.06, padY + 0.14], 0.14 + bPulse, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#34D399", "#059669"], glow: true)

# Plasma exhaust & impact smoke rings
var sm2 = 0
while sm2 < smoke.length:
    sr = smoke[sm2]
    scene.circle("smk_{sm2}", [sr[0], sr[1]], sr[2], stroke: sr[3], fill: "#00000000", glow: true)
    sm2 = sm2 + 1

# Detailed Orbital Lander Spacecraft (rotated by angle)
ca = math.cos(angle)
sa = math.sin(angle)
if status != 2:
    # Main glowing plasma exhaust plume when thrusting
    if thrusting and fuel > 0.0:
        flick = 0.35 + 0.22 * math.sin(clk.time * 42.0)
        ex0 = lx + sa * 0.42
        ey0 = ly - ca * 0.42
        ex1 = lx + sa * (1.15 + flick)
        ey1 = ly - ca * (1.15 + flick)
        scene.curve("plume_outer", [[ex0, ey0], [ex1, ey1]], gradient: ["#FFFFFF", "#38BDF8", "#F97316"], strokeWidth: 7.2, glow: true)
        scene.curve("plume_core", [[ex0, ey0], [lx + sa * (0.85 + flick * 0.6), ly - ca * (0.85 + flick * 0.6)]], gradient: ["#FFFFFF", "#FEF08A"], strokeWidth: 3.4, glow: true)

    # Side RCS thruster jets
    if sideJet == -1:
        scene.curve("rcs_r", [[lx + 0.42 * ca, ly + 0.42 * sa], [lx + 1.05 * ca, ly + 1.05 * sa]], gradient: ["#FFFFFF", "#38BDF8"], strokeWidth: 3.2, glow: true)
    if sideJet == 1:
        scene.curve("rcs_l", [[lx - 0.42 * ca, ly - 0.42 * sa], [lx - 1.05 * ca, ly - 1.05 * sa]], gradient: ["#FFFFFF", "#38BDF8"], strokeWidth: 3.2, glow: true)

    # Landing struts
    scene.segment("legL", [lx - 0.25 * ca - 0.15 * sa, ly - 0.25 * sa + 0.15 * ca], [lx - 0.56 * ca + 0.50 * sa, ly - 0.56 * sa - 0.50 * ca], color: "#CBD5E1", strokeWidth: 2.6)
    scene.segment("legR", [lx + 0.25 * ca - 0.15 * sa, ly + 0.25 * sa + 0.15 * ca], [lx + 0.56 * ca + 0.50 * sa, ly + 0.56 * sa - 0.50 * ca], color: "#CBD5E1", strokeWidth: 2.6)
    # Golden foil descent hull
    scene.polygon("l_base", [
        [lx - 0.42 * ca + 0.25 * sa, ly - 0.42 * sa - 0.25 * ca],
        [lx + 0.42 * ca + 0.25 * sa, ly + 0.42 * sa - 0.25 * ca],
        [lx + 0.34 * ca - 0.15 * sa, ly + 0.34 * sa + 0.15 * ca],
        [lx - 0.34 * ca - 0.15 * sa, ly - 0.34 * sa + 0.15 * ca]
    ], stroke: "#FEF08A", fillGradient: ["#FDE047", "#D97706", "#78350F"], glow: true, dropShadow: true, closed: true)
    # Ascent cabin & glowing cockpit dome
    scene.circle("l_pod", [lx - 0.22 * sa, ly + 0.22 * ca], 0.34, stroke: "#E2E8F0", fillGradient: ["#FFFFFF", "#94A3B8", "#334155"], dropShadow: true)
    scene.circle("l_win", [lx - 0.26 * sa, ly + 0.26 * ca], 0.15, stroke: "#7DD3FC", fillGradient: ["#E0F2FE", "#0284C7"], glow: true)

# Fuel gauge bar (top-left)
fFrac = fuel / 100.0
fCol = if fuel > 40.0: "#34D399" else: (if fuel > 18.0: "#FBBF24" else: "#FB7185")
scene.rect("fuel_bg", -3.85, 5.58, 3.3, 0.36, radius: 0.12, fillGradient: ["#0F172A", "#1E293B"], stroke: "#475569", strokeWidth: 1.5)
if fFrac > 0.02:
    fw = 3.16 * fFrac
    scene.rect("fuel_fg", -5.43 + fw * 0.5, 5.58, fw, 0.24, radius: 0.09, fillGradient: ["#FFFFFF", fCol], stroke: fCol, glow: true)
scene.label("fuel_lbl", [-3.85, 5.98], "الوقود {fuel.round()}%", color: fCol, fontSize: 10.5, bold: true, align: "center")

# Safe vertical speed badge (top-right)
vSafe = vy.abs() <= 2.45
vCol = if vSafe: "#34D399" else: "#FB7185"
scene.label("vel_lbl", [3.65, 5.72], "سرعة الهبوط: {vy.abs().round()} m/s", color: vCol, fontSize: 11.0, bold: true, align: "center", bg: "#0F172ACC")

# 3 Glowing Touch Control Pads at Bottom
lCol = if sideJet == -1: "#38BDF8" else: "#334155"
cCol = if thrusting: "#F97316" else: "#334155"
rCol = if sideJet == 1: "#38BDF8" else: "#334155"
scene.rect("pad_L", -3.85, -5.25, 3.2, 1.45, radius: 0.26, fillGradient: ["#1E293BEE", "#0F172AEE"], stroke: lCol, strokeWidth: 2.2, glow: sideJet == -1, dropShadow: true)
scene.rect("pad_C", 0.0, -5.25, 3.4, 1.45, radius: 0.26, fillGradient: ["#3B1D0AEE", "#1E1B4BEE"], stroke: cCol, strokeWidth: 2.4, glow: thrusting, dropShadow: true)
scene.rect("pad_R", 3.85, -5.25, 3.2, 1.45, radius: 0.26, fillGradient: ["#1E293BEE", "#0F172AEE"], stroke: rCol, strokeWidth: 2.2, glow: sideJet == 1, dropShadow: true)
scene.label("lbl_L", [-3.85, -5.25], "◀ يسار", color: "#E0F2FE", fontSize: 13.0, bold: true, align: "center")
scene.label("lbl_C", [0.0, -5.25], "🔥 دفع رئيسي", color: "#FEF08A", fontSize: 13.5, bold: true, align: "center")
scene.label("lbl_R", [3.85, -5.25], "يمين ▶", color: "#E0F2FE", fontSize: 13.0, bold: true, align: "center")

scene.label("top_t", [0.0, 6.12], "{metaNow[0]}", color: metaNow[7], fontSize: 12.5, bold: true, align: "center", bg: "#0F172ACC")
scene.label("stat_t", [0.0, -4.08], msg, color: "#F8FAFC", fontSize: 11.0, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("l_win", 0.0, 0.8, 9.4, 2.7, radius: 0.34, fillGradient: ["#0F172AEE", "#064E3BEE"], stroke: "#FDE047", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("lw1", [0.0, 1.25], "🏆 إنجاز فضائي تاريخي!", color: "#FDE047", fontSize: 17.0, bold: true, align: "center")
    scene.label("lw2", [0.0, 0.38], "مجموع النقاط: {score}", color: "#A7F3D0", fontSize: 13.5, bold: true, align: "center")

scene.readout("العالم", "{stage}/5", color: metaNow[7])
scene.readout("الوقود", fuel, unit: "%", color: fCol)
scene.readout("السرعة Y", vy, unit: "m/s", color: vCol)
scene.readout("النقاط", score, color: "#FBBF24")
scene.render()
''',
      },
    );

// ============================================================================
// 4. SKYSCRAPER PENDULUM DROP — 5 City Skylines Precision Tower Builder
// ============================================================================

QudsWorkspace buildBridgePendulumDropWorkspace() => QudsWorkspace(
      name: 'game_bridge_pendulum_drop',
      packageName: 'game_bridge_pendulum_drop',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_bridge_pendulum_drop",
  "title": "برج ناطحات السحاب — Skyscraper Pendulum Drop",
  "genre": "defensePhysics",
  "skylines": [
    {"id": 1, "name": "دبي الذهبية", "targetFloors": 6},
    {"id": 2, "name": "طوكيو النيون", "targetFloors": 8},
    {"id": 3, "name": "مانهاتن الزرقاء", "targetFloors": 10},
    {"id": 4, "name": "الأندلس الفجرية", "targetFloors": 12},
    {"id": 5, "name": "برج المستقبل السماوي", "targetFloors": 14}
  ]
}
''',
        'game/skylines.quds':
            r'''# 5 City Skylines metadata & color palettes

skylineMeta(stage: int) -> List:
    # [titleAr, targetFloors, swingSpeed, skyTop, skyBot, block1, block2, accent]
    if stage == 1:
        return ["المدينة 1 · دبي الذهبية", 6, 2.05, "#0F172A", "#451A03", "#38BDF8", "#0369A1", "#FBBF24"]
    if stage == 2:
        return ["المدينة 2 · طوكيو النيون", 8, 2.45, "#09051A", "#3B0764", "#F472B6", "#9D174D", "#38BDF8"]
    if stage == 3:
        return ["المدينة 3 · مانهاتن الزرقاء", 10, 2.8, "#020617", "#1E3A8A", "#34D399", "#065F46", "#7DD3FC"]
    if stage == 4:
        return ["المدينة 4 · الأندلس الفجرية", 12, 3.15, "#1E1B4B", "#7C2D12", "#FB923C", "#B45309", "#FDE047"]
    return ["المدينة 5 · برج المستقبل السماوي", 14, 3.55, "#04121D", "#1E1B4B", "#A78BFA", "#4C1D95", "#22D3EE"]

initialTower() -> List:
    # Each floor: [cx, y, width, isGolden(1/0)]
    return [[0.0, -4.8, 3.8, 0]]
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.skylines as sky

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next_stage_btn", label: "⏭️ المدينة التالية")
resetBtn = viz.button("reset_btn", label: "🔄 برج جديد")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var combo = viz.state("combo", 0)
var lives = viz.state("lives", 3)
var tower = viz.state("tower", sky.initialTower())
var curW = viz.state("curW", 3.8)
var phase = viz.state("phase", 0.0)
var dropping = viz.state("dropping", false)
var dropX = viz.state("dropX", 0.0)
var dropY = viz.state("dropY", 2.0)
var dropVy = viz.state("dropVy", 0.0)
var camY = viz.state("camY", 0.0)
var slices = viz.state("slices", [])
var clearTimer = viz.state("clearTimer", 0.0)
var gameOver = viz.state("gameOver", false)
var victory = viz.state("victory", false)
var msg = viz.state("msg", "المس الشاشة في اللحظة المثالية لإسقاط الطابق!")

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)
floorH = 0.86

if resetBtn > lastReset:
    lastReset = resetBtn
    stage = 1
    score = 0
    combo = 0
    lives = 3
    tower = sky.initialTower()
    curW = 3.8
    phase = 0.0
    dropping = false
    camY = 0.0
    slices = []
    clearTimer = 0.0
    gameOver = false
    victory = false
    msg = "ابدأ بناء ناطحة السحاب!"
    audio.sfx("launch", volume: 0.65)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    combo = 0
    lives = 3
    tower = sky.initialTower()
    curW = 3.8
    phase = 0.0
    dropping = false
    camY = 0.0
    slices = []
    clearTimer = 0.0
    gameOver = false
    victory = false
    ms = sky.skylineMeta(stage)
    msg = "تشييد جديد في {ms[0]}!"
    audio.sfx("levelup", volume: 0.75)

meta = sky.skylineMeta(stage)
targetFloors = meta[1]
swingSpd = meta[2]
topFloor = tower[tower.length - 1]
topY = topFloor[1]
craneY = topY + 4.9

# Smooth rising camera tracks tower height
targetCam = if topY > -2.4: topY + 2.4 else: 0.0
camY = camY + (targetCam - camY) * 0.10

# Pendulum swing position
phase = phase + dt * swingSpd
swingAmp = 3.35
pendX = math.sin(phase) * swingAmp
pendY = craneY - 1.55 + (1.0 - math.cos(phase * 0.5)) * 0.35

if not gameOver and not victory:
    if clearTimer > 0.0:
        clearTimer = clearTimer - dt
        if clearTimer <= 0.0:
            if stage >= 5:
                victory = true
                msg = "🏆 معماري المستقبل! شيدت جميع الأبراج الخمسة"
                audio.sfx("success", volume: 0.9)
            else:
                stage = stage + 1
                tower = sky.initialTower()
                curW = 3.8
                combo = 0
                lives = 3
                dropping = false
                camY = 0.0
                slices = []
                ms2 = sky.skylineMeta(stage)
                msg = "مرحباً بك في {ms2[0]} (الهدف: {ms2[1]} طوابق)"
                audio.sfx("levelup", volume: 0.8)
    else:
        # 1-tap release
        if ptr.taps > lastTaps:
            lastTaps = ptr.taps
            if not dropping:
                dropping = true
                dropX = pendX
                dropY = pendY
                dropVy = -2.2
                audio.sfx("jump", volume: 0.45, pitch: 1.15)

        if dropping:
            dropVy = dropVy - 22.0 * dt
            dropY = dropY + dropVy * dt
            landY = topY + floorH
            if dropY <= landY:
                dropping = false
                topCx = topFloor[0]
                topW = topFloor[2]
                diff = dropX - topCx
                absDiff = diff.abs()
                # Perfect snap zone
                if absDiff <= 0.26:
                    combo = combo + 1
                    newW = if curW + 0.14 > 3.9: 3.9 else: curW + 0.14
                    curW = newW
                    tower.add([topCx, landY, curW, 1])
                    pts = 150 + combo * 50
                    score = score + pts
                    msg = "✨ تطابق ذهبي مثالي! كومبو x{combo} (+{pts})"
                    audio.sfx("coin", volume: 0.78)
                    audio.tone(440.0 + combo * 75.0, ms: 140, wave: "sine", volume: 0.55)
                else:
                    leftEdge = if dropX - curW * 0.5 > topCx - topW * 0.5: dropX - curW * 0.5 else: topCx - topW * 0.5
                    rightEdge = if dropX + curW * 0.5 < topCx + topW * 0.5: dropX + curW * 0.5 else: topCx + topW * 0.5
                    ovW = rightEdge - leftEdge
                    if ovW <= 0.25:
                        # Missed tower completely
                        combo = 0
                        lives = lives - 1
                        slices.add([dropX, landY, curW, if diff >= 0.0: 2.2 else: -2.2, -1.5])
                        audio.sfx("crash", volume: 0.78)
                        if lives <= 0:
                            gameOver = true
                            msg = "💥 سقط الطابق! اضغط برج جديد للمحاولة"
                        else:
                            msg = "⚠️ طابق ضائع! تبقى {lives} محاولات"
                    else:
                        combo = 0
                        newCx = (leftEdge + rightEdge) * 0.5
                        # Spawn sheared overhang slice
                        cutW = curW - ovW
                        cutX = if diff > 0.0: rightEdge + cutW * 0.5 else: leftEdge - cutW * 0.5
                        slices.add([cutX, landY, cutW, if diff > 0.0: 1.8 else: -1.8, -0.8])
                        curW = ovW
                        tower.add([newCx, landY, curW, 0])
                        score = score + 90
                        msg = "تم تثبيت الطابق #{tower.length - 1}! (+90)"
                        audio.sfx("brick", volume: 0.65, pitch: 1.05)

                # Check stage target completion
                builtNow = tower.length - 1
                if builtNow >= targetFloors and not gameOver:
                    clearTimer = 1.45
                    score = score + 400
                    msg = "🌆 اكتمل برج {meta[0]}! +400 مكافأة"
                    audio.sfx("levelup", volume: 0.85)
else:
    lastTaps = ptr.taps

# Update falling sheared slices
var nextSlices = []
var sli = 0
while sli < slices.length:
    sl = slices[sli]
    nvy = sl[4] - 16.0 * dt
    ny = sl[1] + nvy * dt
    nx = sl[0] + sl[3] * dt
    if ny > camY - 8.5:
        nextSlices.add([nx, ny, sl[2], sl[3], nvy])
    sli = sli + 1
slices = nextSlices

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("combo", combo)
viz.setState("lives", lives)
viz.setState("tower", tower)
viz.setState("curW", curW)
viz.setState("phase", phase)
viz.setState("dropping", dropping)
viz.setState("dropX", dropX)
viz.setState("dropY", dropY)
viz.setState("dropVy", dropVy)
viz.setState("camY", camY)
viz.setState("slices", slices)
viz.setState("clearTimer", clearTimer)
viz.setState("gameOver", gameOver)
viz.setState("victory", victory)
viz.setState("msg", msg)

metaNow = sky.skylineMeta(stage)
scene = viz.scene(title: "🏗️ برج ناطحات السحاب — {metaNow[0]}", grid: false, axes: false, bounds: [-6.0, 6.0, -6.5, 6.5], touch: true)

# Gradient twilight/cyber skyline sky
scene.rect("sky_bg", 0.0, 0.0, 11.9, 12.9, radius: 0.25, fillGradient: [metaNow[3], metaNow[4], "#090D18"], stroke: "#1E293B")

# Twinkling stars
var sIdx = 0
while sIdx < 16:
    sx = ((sIdx * 39.7 + stage * 13.0) % 11.2) - 5.6
    sy = 0.2 + ((sIdx * 19.3) % 5.6)
    scene.circle("st_{sIdx}", [sx, sy], 0.045, stroke: "#00000000", fill: "#F8FAFC99")
    sIdx = sIdx + 1

# Parallax city skyline silhouettes
parY = -4.8 - camY * 0.22
scene.rect("bg_b1", -4.7, parY + 1.8, 1.9, 4.4, radius: 0.08, fill: "#0F172A99", stroke: "#33415555")
scene.rect("bg_b2", -2.5, parY + 1.1, 1.6, 3.1, radius: 0.08, fill: "#0F172A88", stroke: "#33415544")
scene.rect("bg_b3", 2.8, parY + 1.5, 1.8, 3.8, radius: 0.08, fill: "#0F172A88", stroke: "#33415544")
scene.rect("bg_b4", 4.8, parY + 2.2, 1.9, 5.2, radius: 0.08, fill: "#0F172A99", stroke: "#33415555")

# Ground foundation plaza
gScreenY = -5.65 - camY
if gScreenY > -7.2:
    scene.rect("ground", 0.0, gScreenY, 11.8, 0.9, radius: 0.1, fillGradient: ["#334155", "#0F172A"], stroke: metaNow[7], strokeWidth: 1.8)

# Render stacked skyscraper floors with illuminated windows
var fi = 0
while fi < tower.length:
    fl = tower[fi]
    sy = fl[1] - camY
    if sy > -7.2 and sy < 6.8:
        isGold = fl[3] == 1
        c1 = if isGold: "#FEF08A" else: metaNow[5]
        c2 = if isGold: "#D97706" else: metaNow[6]
        strk = if isGold: "#FFFFFF" else: metaNow[7]
        scene.rect("fl_{fi}", fl[0], sy, fl[2], floorH - 0.04, radius: 0.10, fillGradient: [c1, c2], stroke: strk, strokeWidth: 1.8, glow: isGold, dropShadow: true)
        # Glowing glass window strip
        if fl[2] > 0.7:
            scene.rect("win_{fi}", fl[0], sy + 0.04, fl[2] * 0.76, 0.24, radius: 0.05, fill: "#FFFFFF38", stroke: "#00000000")
    fi = fi + 1

# Falling sheared pieces
var sl2 = 0
while sl2 < slices.length:
    sp = slices[sl2]
    scene.rect("sl_{sl2}", sp[0], sp[1] - camY, sp[2], floorH - 0.06, radius: 0.08, fillGradient: ["#FB7185", "#9F1239"], stroke: "#FECDD3", strokeWidth: 1.4)
    sl2 = sl2 + 1

# Overhead crane arm, cable & active swinging/dropping block
craneScreenY = craneY - camY
if not gameOver and not victory and clearTimer <= 0.0:
    scene.rect("crane_bar", 0.0, craneScreenY + 0.32, 9.6, 0.26, radius: 0.08, fillGradient: ["#F59E0B", "#B45309"], stroke: "#FEF08A", strokeWidth: 1.6, glow: true)
    if not dropping:
        pyScr = pendY - camY
        scene.curve("cable", [[0.0, craneScreenY + 0.2], [pendX, pyScr + floorH * 0.5]], gradient: ["#FEF08A", "#94A3B8"], strokeWidth: 2.6, glow: true)
        scene.rect("active_blk", pendX, pyScr, curW, floorH - 0.04, radius: 0.10, fillGradient: ["#FFFFFF", metaNow[5], metaNow[6]], stroke: "#FEF08A", strokeWidth: 2.2, glow: true, dropShadow: true)
    else:
        dyScr = dropY - camY
        scene.rect("drop_blk", dropX, dyScr, curW, floorH - 0.04, radius: 0.10, fillGradient: ["#FFFFFF", metaNow[5], metaNow[6]], stroke: "#38BDF8", strokeWidth: 2.2, glow: true, dropShadow: true)

builtCnt = tower.length - 1
scene.label("sky_hdr", [0.0, 6.02], "{metaNow[0]}  ·  الطوابق {builtCnt}/{metaNow[1]}", color: "#FEF08A", fontSize: 13.0, bold: true, align: "center", bg: "#0F172ACC")
scene.label("sky_msg", [0.0, -5.98], msg, color: "#E2E8F0", fontSize: 11.2, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("s_win", 0.0, 0.0, 9.2, 2.7, radius: 0.34, fillGradient: ["#0F172AEE", "#064E3BEE"], stroke: "#FDE047", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("sw1", [0.0, 0.42], "🏆 معماري ناطحات السحاب!", color: "#FDE047", fontSize: 17.0, bold: true, align: "center")
    scene.label("sw2", [0.0, -0.42], "النقاط: {score}", color: "#A7F3D0", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("s_go", 0.0, 0.0, 9.0, 2.4, radius: 0.32, fillGradient: ["#1F0A14EE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.4, glow: true, dropShadow: true)
    scene.label("sg1", [0.0, 0.36], "💥 انتهت المحاولات!", color: "#FB7185", fontSize: 16.0, bold: true, align: "center")
    scene.label("sg2", [0.0, -0.42], "النقاط: {score} — اضغط برج جديد", color: "#E2E8F0", fontSize: 12.5, bold: true, align: "center")

scene.readout("المدينة", "{stage}/5", color: metaNow[7])
scene.readout("الطوابق", "{builtCnt}/{targetFloors}", color: "#38BDF8")
scene.readout("الكومبو", "x{combo}", color: "#FBBF24")
scene.readout("المحاولات", "{lives} ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 5. CRYSTAL BUBBLE SHOOTER PRO — 5-Stage Match-3+ Radial Bubble Shooter
// ============================================================================

QudsWorkspace buildBubbleShooterProWorkspace() => QudsWorkspace(
      name: 'game_bubble_shooter_pro',
      packageName: 'game_bubble_shooter_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_bubble_shooter_pro",
  "title": "قاذف الفقاعات الكريستالية — Crystal Bubble Shooter Pro",
  "genre": "arcadeMind",
  "stages": [
    {"id": 1, "name": "قوس الكريستال", "colors": 4},
    {"id": 2, "name": "هرم الزمرد", "colors": 4},
    {"id": 3, "name": "خزينة الماس", "colors": 4},
    {"id": 4, "name": "الأبراج التوأم", "colors": 5},
    {"id": 5, "name": "تاج الطيف الملكي", "colors": 5}
  ]
}
''',
        'game/formations.quds':
            r'''# 5 Crystal Bubble Shooter formations, hex grid helpers & cluster BFS
use quds:math as math

stageTitle(stage: int) -> String:
    if stage == 1:
        return "المرحلة 1 · قوس الكريستال"
    if stage == 2:
        return "المرحلة 2 · هرم الزمرد"
    if stage == 3:
        return "المرحلة 3 · خزينة الماس"
    if stage == 4:
        return "المرحلة 4 · الأبراج التوأم"
    return "المرحلة 5 · تاج الطيف الملكي"

bubbleColors(kind: int) -> List:
    # [bright, deep]
    if kind == 1:
        return ["#38BDF8", "#0369A1"]
    if kind == 2:
        return ["#FB7185", "#BE123C"]
    if kind == 3:
        return ["#FACC15", "#B45309"]
    if kind == 4:
        return ["#34D399", "#047857"]
    return ["#C084FC", "#7E22CE"]

cellX(row: int, col: int) -> double:
    offset = if row % 2 == 1: 0.52 else: 0.0
    return -4.16 + col * 1.04 + offset

cellY(row: int) -> double:
    return 5.25 - row * 0.90

makeGrid(stage: int) -> List:
    # 9 rows x 9 cols flat array (81 cells), 0 = empty, 1..5 = crystal colors
    var g = []
    var r = 0
    while r < 9:
        var c = 0
        while c < 9:
            var v = 0
            if stage == 1 and r < 3:
                if c >= 1 and c <= 7:
                    v = ((c ~/ 2) + r) % 4 + 1
            else if stage == 2 and r < 4:
                if c >= r and c <= 8 - r:
                    v = ((r + c) % 4) + 1
            else if stage == 3 and r < 4:
                if c != 4 or r < 2:
                    v = ((c % 2) * 2 + (r % 2)) + 1
            else if stage == 4 and r < 5:
                if c <= 3 or c >= 5:
                    v = ((r + c * 2) % 5) + 1
            else if stage == 5 and r < 5:
                if r < 3 or (c % 2 == 0):
                    v = ((r * 2 + c) % 5) + 1
            if r % 2 == 1 and c == 8:
                v = 0
            g.add(v)
            c = c + 1
        r = r + 1
    return g

neighbors(row: int, col: int) -> List:
    var out = []
    var dirs = if row % 2 == 1: [[-1, 0], [-1, 1], [0, -1], [0, 1], [1, 0], [1, 1]] else: [[-1, -1], [-1, 0], [0, -1], [0, 1], [1, -1], [1, 0]]
    var i = 0
    while i < 6:
        nr = row + dirs[i][0]
        nc = col + dirs[i][1]
        maxC = if nr % 2 == 1: 7 else: 8
        if nr >= 0 and nr < 9 and nc >= 0 and nc <= maxC:
            out.add([nr, nc])
        i = i + 1
    return out

findCluster(grid: List, startR: int, startC: int, color: int) -> List:
    var vis = []
    var k = 0
    while k < 81:
        vis.add(0)
        k = k + 1
    var queue = [[startR, startC]]
    var cluster = []
    vis[startR * 9 + startC] = 1
    var head = 0
    while head < queue.length:
        cur = queue[head]
        head = head + 1
        cluster.add(cur)
        nb = neighbors(cur[0], cur[1])
        var ni = 0
        while ni < nb.length:
            nr = nb[ni][0]
            nc = nb[ni][1]
            idx = nr * 9 + nc
            if vis[idx] == 0 and grid[idx] == color:
                vis[idx] = 1
                queue.add([nr, nc])
            ni = ni + 1
    return cluster

dropFloating(grid: List) -> int:
    var anchored = []
    var k = 0
    while k < 81:
        anchored.add(0)
        k = k + 1
    var q = []
    var c0 = 0
    while c0 < 9:
        if grid[c0] > 0:
            anchored[c0] = 1
            q.add([0, c0])
        c0 = c0 + 1
    var head = 0
    while head < q.length:
        cur = q[head]
        head = head + 1
        nb = neighbors(cur[0], cur[1])
        var ni = 0
        while ni < nb.length:
            nr = nb[ni][0]
            nc = nb[ni][1]
            idx = nr * 9 + nc
            if anchored[idx] == 0 and grid[idx] > 0:
                anchored[idx] = 1
                q.add([nr, nc])
            ni = ni + 1
    var dropped = 0
    var i = 0
    while i < 81:
        if grid[i] > 0 and anchored[i] == 0:
            grid[i] = 0
            dropped = dropped + 1
        i = i + 1
    return dropped

pickNextColor(grid: List, seed: int, stage: int) -> int:
    # Prefer a color that still exists on the board so every shot is useful
    var maxCol = if stage >= 4: 5 else: 4
    var present = []
    var c = 1
    while c <= maxCol:
        var found = false
        var i = 0
        while i < 81:
            if grid[i] == c:
                found = true
                break
            i = i + 1
        if found:
            present.add(c)
        c = c + 1
    if present.length == 0:
        return 1
    return present[seed % present.length]
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.formations as frm

clk = viz.animate(fps: 60)
ptr = viz.pointer()
swapBtn = viz.button("swap_btn", label: "🔄 تبديل الفقاعة")
nextBtn = viz.button("next_stage_btn", label: "⏭️ المرحلة التالية")
resetBtn = viz.button("reset_btn", label: "🔁 إعادة المرحلة")

var lastSwap = viz.state("lastSwap", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var seed = viz.state("seed", 7)
var grid = viz.state("grid", frm.makeGrid(1))
var curColor = viz.state("curColor", 1)
var nextColor = viz.state("nextColor", 2)
var aimAng = viz.state("aimAng", 1.5708)
var wasDown = viz.state("wasDown", false)
var shotActive = viz.state("shotActive", false)
var shotX = viz.state("shotX", 0.0)
var shotY = viz.state("shotY", -5.2)
var shotVx = viz.state("shotVx", 0.0)
var shotVy = viz.state("shotVy", 0.0)
var shotCol = viz.state("shotCol", 1)
var pops = viz.state("pops", [])
var clearTimer = viz.state("clearTimer", 0.0)
var failed = viz.state("failed", false)
var victory = viz.state("victory", false)
var msg = viz.state("msg", "صوّب باللمس وأطلق الفقاعة لمطابقة 3 أو أكثر!")

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)
cannonX = 0.0
cannonY = -5.25

if resetBtn > lastReset:
    lastReset = resetBtn
    grid = frm.makeGrid(stage)
    seed = seed + 3
    curColor = frm.pickNextColor(grid, seed, stage)
    nextColor = frm.pickNextColor(grid, seed + 1, stage)
    shotActive = false
    failed = false
    victory = false
    clearTimer = 0.0
    pops = []
    msg = "تمت إعادة المرحلة — استهدف التجمعات!"
    audio.sfx("launch", volume: 0.65)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    grid = frm.makeGrid(stage)
    seed = seed + 5
    curColor = frm.pickNextColor(grid, seed, stage)
    nextColor = frm.pickNextColor(grid, seed + 1, stage)
    shotActive = false
    failed = false
    victory = false
    clearTimer = 0.0
    pops = []
    msg = "مرحباً بك في {frm.stageTitle(stage)}"
    audio.sfx("levelup", volume: 0.75)

if swapBtn > lastSwap and not shotActive and not failed and not victory:
    lastSwap = swapBtn
    tmp = curColor
    curColor = nextColor
    nextColor = tmp
    audio.sfx("click", volume: 0.5, pitch: 1.2)

if not failed and not victory:
    if clearTimer > 0.0:
        clearTimer = clearTimer - dt
        if clearTimer <= 0.0:
            if stage >= 5:
                victory = true
                msg = "🏆 سيد الفقاعات الكريستالية! أتممت الـ 5 مراحل"
                audio.sfx("success", volume: 0.9)
            else:
                stage = stage + 1
                grid = frm.makeGrid(stage)
                seed = seed + 4
                curColor = frm.pickNextColor(grid, seed, stage)
                nextColor = frm.pickNextColor(grid, seed + 1, stage)
                msg = "انتقلت إلى {frm.stageTitle(stage)}!"
                audio.sfx("levelup", volume: 0.8)
    else:
        # Aim & fire on touch release
        if ptr.down:
            dx = ptr.x - cannonX
            var dy = ptr.y - cannonY
            if dy < 0.35:
                dy = 0.35
            ang = math.atan2(dy, dx)
            aimAng = if ang < 0.24: 0.24 else: (if ang > 2.90: 2.90 else: ang)
            wasDown = true
        else if wasDown:
            wasDown = false
            if not shotActive:
                shotActive = true
                shotX = cannonX
                shotY = cannonY + 0.45
                shotVx = math.cos(aimAng) * 16.5
                shotVy = math.sin(aimAng) * 16.5
                shotCol = curColor
                seed = seed + 1
                curColor = nextColor
                nextColor = frm.pickNextColor(grid, seed + 2, stage)
                audio.sfx("laser", volume: 0.4, pitch: 1.35)

        # Update flying bubble
        if shotActive:
            subDt = dt * 0.25
            var sub = 0
            while sub < 4 and shotActive:
                shotX = shotX + shotVx * subDt
                shotY = shotY + shotVy * subDt
                if shotX < -4.55:
                    shotX = -4.55
                    shotVx = shotVx.abs()
                    audio.sfx("paddle", volume: 0.35, pitch: 1.3)
                if shotX > 4.55:
                    shotX = 4.55
                    shotVx = -shotVx.abs()
                    audio.sfx("paddle", volume: 0.35, pitch: 1.3)

                var hit = shotY >= 5.20
                if not hit:
                    var rr = 0
                    while rr < 9 and not hit:
                        maxC = if rr % 2 == 1: 8 else: 9
                        var cc = 0
                        while cc < maxC:
                            if grid[rr * 9 + cc] > 0:
                                bx = frm.cellX(rr, cc)
                                by = frm.cellY(rr)
                                ddx = shotX - bx
                                ddy = shotY - by
                                if ddx * ddx + ddy * ddy < 0.92 * 0.92:
                                    hit = true
                                    break
                            cc = cc + 1
                        rr = rr + 1

                if hit:
                    shotActive = false
                    # Snap to nearest open hex slot
                    var bestR = 0
                    var bestC = 0
                    var bestD2 = 999.0
                    var sr = 0
                    while sr < 9:
                        maxC2 = if sr % 2 == 1: 8 else: 9
                        var sc = 0
                        while sc < maxC2:
                            if grid[sr * 9 + sc] == 0:
                                cx = frm.cellX(sr, sc)
                                cy = frm.cellY(sr)
                                dd2 = (shotX - cx) * (shotX - cx) + (shotY - cy) * (shotY - cy)
                                if dd2 < bestD2:
                                    bestD2 = dd2
                                    bestR = sr
                                    bestC = sc
                            sc = sc + 1
                        sr = sr + 1

                    grid[bestR * 9 + bestC] = shotCol
                    cl = frm.findCluster(grid, bestR, bestC, shotCol)
                    if cl.length >= 3:
                        bPalette = frm.bubbleColors(shotCol)
                        var ci = 0
                        while ci < cl.length:
                            pt = cl[ci]
                            grid[pt[0] * 9 + pt[1]] = 0
                            pops.add([frm.cellX(pt[0], pt[1]), frm.cellY(pt[0]), 0.25, bPalette[0]])
                            ci = ci + 1
                        dropped = frm.dropFloating(grid)
                        pts = cl.length * 60 + dropped * 110
                        score = score + pts
                        msg = if dropped > 0: "💥 انفجار متسلسل! {cl.length} + {dropped} ساقطة (+{pts})" else: "✨ فرقعة رائعة! {cl.length} فقاعات (+{pts})"
                        audio.sfx("coin", volume: 0.78)
                        audio.tone(540.0 + cl.length * 65.0, ms: 130, wave: "sine", volume: 0.5)
                    else:
                        audio.sfx("brick", volume: 0.45, pitch: 0.95)
                        if bestR >= 8:
                            failed = true
                            msg = "⚠️ وصلت الفقاعات لخط الخطر! اضغط إعادة المرحلة"
                            audio.sfx("crash", volume: 0.8)

                    # Refresh ammo color if current color cleared
                    curColor = frm.pickNextColor(grid, seed + 3, stage)
                    nextColor = frm.pickNextColor(grid, seed + 5, stage)
                sub = sub + 1

    # Count remaining bubbles
    var remB = 0
    var gi = 0
    while gi < 81:
        if grid[gi] > 0:
            remB = remB + 1
        gi = gi + 1
    if remB == 0 and clearTimer <= 0.0 and not failed:
        clearTimer = 1.35
        score = score + 350
        msg = "💎 نظفت السقف الكريستالي بالكامل! +350"
        audio.sfx("levelup", volume: 0.85)

# Update burst rings
var nextPops = []
var pi = 0
while pi < pops.length:
    po = pops[pi]
    nr = po[2] + dt * 3.4
    if nr < 1.25:
        nextPops.add([po[0], po[1], nr, po[3]])
    pi = pi + 1
pops = nextPops

viz.setState("lastSwap", lastSwap)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("seed", seed)
viz.setState("grid", grid)
viz.setState("curColor", curColor)
viz.setState("nextColor", nextColor)
viz.setState("aimAng", aimAng)
viz.setState("wasDown", wasDown)
viz.setState("shotActive", shotActive)
viz.setState("shotX", shotX)
viz.setState("shotY", shotY)
viz.setState("shotVx", shotVx)
viz.setState("shotVy", shotVy)
viz.setState("shotCol", shotCol)
viz.setState("pops", pops)
viz.setState("clearTimer", clearTimer)
viz.setState("failed", failed)
viz.setState("victory", victory)
viz.setState("msg", msg)

scene = viz.scene(title: "🫧 قاذف الفقاعات — {frm.stageTitle(stage)}", grid: false, axes: false, bounds: [-5.5, 5.5, -6.8, 6.8], touch: true)

# Crystal vault backdrop & neon reflector walls
scene.rect("arena_bg", 0.0, 0.0, 10.9, 13.5, radius: 0.3, fillGradient: ["#070B1E", "#121735", "#050712"], stroke: "#38BDF8", strokeWidth: 2.0)
scene.rect("play_box", 0.0, 0.2, 9.8, 11.4, radius: 0.24, fillGradient: ["#0A1026", "#050918"], stroke: "#6366F188", strokeWidth: 1.8)
# Danger line
scene.segment("danger_ln", [-4.8, -2.45], [4.8, -2.45], color: "#FB718566", dashed: true, strokeWidth: 1.8)

# Dotted wall-bouncing aim guide
if not failed and not victory and not shotActive:
    ux = math.cos(aimAng)
    uy = math.sin(aimAng)
    var gx = cannonX
    var gy = cannonY + 0.45
    var gvx = ux
    var aimPts = [[gx, gy]]
    var step = 0
    while step < 12:
        gx = gx + gvx * 0.65
        gy = gy + uy * 0.65
        if gx < -4.55:
            gx = -4.55 + (-4.55 - gx)
            gvx = gvx.abs()
        if gx > 4.55:
            gx = 4.55 - (gx - 4.55)
            gvx = -gvx.abs()
        aimPts.add([gx, gy])
        if gy > 5.0:
            break
        step = step + 1
    cPal = frm.bubbleColors(curColor)
    scene.curve("aim_line", aimPts, gradient: ["#FFFFFF", cPal[0], "#38BDF822"], strokeWidth: 2.6, glow: true, showHead: true)

# Render 3D radial crystal bubbles on grid
var remHud = 0
var r2 = 0
while r2 < 9:
    maxC3 = if r2 % 2 == 1: 8 else: 9
    var c2 = 0
    while c2 < maxC3:
        val = grid[r2 * 9 + c2]
        if val > 0:
            remHud = remHud + 1
            pal = frm.bubbleColors(val)
            bx = frm.cellX(r2, c2)
            by = frm.cellY(r2)
            scene.circle("b_{r2}_{c2}", [bx, by], 0.47, stroke: pal[0], fillGradient: ["#FFFFFF", pal[0], pal[1]], glow: true, dropShadow: true)
        c2 = c2 + 1
    r2 = r2 + 1

# Active projectile bubble
if shotActive:
    sPal = frm.bubbleColors(shotCol)
    scene.circle("shot_b", [shotX, shotY], 0.47, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", sPal[0], sPal[1]], glow: true, dropShadow: true)

# Pop burst rings
var p2 = 0
while p2 < pops.length:
    pp = pops[p2]
    scene.circle("pop_{p2}", [pp[0], pp[1]], pp[2], stroke: pp[3], fill: "#00000000", glow: true)
    p2 = p2 + 1

# Glowing Crystal Cannon Turret + Current & Next Bubble Orbs
curPal = frm.bubbleColors(curColor)
nxtPal = frm.bubbleColors(nextColor)
barX = cannonX + math.cos(aimAng) * 1.15
barY = cannonY + math.sin(aimAng) * 1.15
scene.curve("barrel", [[cannonX, cannonY], [barX, barY]], gradient: ["#E2E8F0", curPal[0]], strokeWidth: 7.0, glow: true)
scene.circle("turret_base", [cannonX, cannonY], 0.72, stroke: "#38BDF8", fillGradient: ["#334155", "#0F172A"], strokeWidth: 2.2, dropShadow: true)
scene.circle("cur_orb", [cannonX, cannonY], 0.44, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", curPal[0], curPal[1]], glow: true)
scene.circle("nxt_orb", [cannonX + 1.55, cannonY - 0.12], 0.30, stroke: nxtPal[0], fillGradient: ["#FFFFFF", nxtPal[0], nxtPal[1]], dropShadow: true)
scene.label("nxt_lbl", [cannonX + 1.55, cannonY - 0.62], "التالي", color: "#94A3B8", fontSize: 9.5, bold: true, align: "center")

scene.label("b_hdr", [0.0, 6.32], "{frm.stageTitle(stage)}", color: "#7DD3FC", fontSize: 13.0, bold: true, align: "center", bg: "#0F172ACC")
scene.label("b_msg", [0.0, -6.32], msg, color: "#E2E8F0", fontSize: 11.0, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("b_win", 0.0, 0.2, 8.8, 2.7, radius: 0.34, fillGradient: ["#0F172AEE", "#064E3BEE"], stroke: "#FDE047", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("bw1", [0.0, 0.65], "🏆 بطل الفقاعات الكريستالية!", color: "#FDE047", fontSize: 16.5, bold: true, align: "center")
    scene.label("bw2", [0.0, -0.25], "النقاط النهائية: {score}", color: "#A7F3D0", fontSize: 13.5, bold: true, align: "center")
else if failed:
    scene.rect("b_fl", 0.0, 0.2, 8.6, 2.3, radius: 0.32, fillGradient: ["#1F0A14EE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.4, glow: true, dropShadow: true)
    scene.label("bf1", [0.0, 0.55], "⚠️ امتلأ السقف!", color: "#FB7185", fontSize: 16.0, bold: true, align: "center")
    scene.label("bf2", [0.0, -0.25], "اضغط إعادة المرحلة للمحاولة مجدداً", color: "#E2E8F0", fontSize: 12.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#38BDF8")
scene.readout("المتبقي", "{remHud} 🫧", color: "#F472B6")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 6. SIMON MELODY ECHO — 5-Stage Musical Synth Crystal Memory Game
// ============================================================================

QudsWorkspace buildSimonMelodyEchoWorkspace() => QudsWorkspace(
      name: 'game_simon_melody_echo',
      packageName: 'game_simon_melody_echo',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_simon_melody_echo",
  "title": "صدى الألحان والألوان — Simon Melody Echo",
  "genre": "arcadeMind",
  "stages": [
    {"id": 1, "name": "مقام النور", "targetLength": 4},
    {"id": 2, "name": "أصداء الكريستال", "targetLength": 5},
    {"id": 3, "name": "سيمفونية الألوان", "targetLength": 6},
    {"id": 4, "name": "إيقاع النجوم", "targetLength": 7},
    {"id": 5, "name": "مايسترو الألحان", "targetLength": 8}
  ]
}
''',
        'game/melodies.quds':
            r'''# 5 Musical Stages: synth pitches, crystal palettes & deterministic melody generator

stageMeta(stage: int) -> List:
    # [titleAr, targetLen, stepDelay, pitchShift]
    if stage == 1:
        return ["المستوى 1 · مقام النور", 4, 0.62, 1.0]
    if stage == 2:
        return ["المستوى 2 · أصداء الكريستال", 5, 0.54, 1.06]
    if stage == 3:
        return ["المستوى 3 · سيمفونية الألوان", 6, 0.47, 1.12]
    if stage == 4:
        return ["المستوى 4 · إيقاع النجوم", 7, 0.41, 1.19]
    return ["المستوى 5 · مايسترو الألحان", 8, 0.36, 1.26]

padFreq(padIdx: int, shift: double) -> double:
    # Radiant major-chord pentatonic synth notes (C5, E5, G5, C6)
    if padIdx == 0:
        return 523.25 * shift
    if padIdx == 1:
        return 659.25 * shift
    if padIdx == 2:
        return 783.99 * shift
    return 1046.50 * shift

padInfo(padIdx: int) -> List:
    # [cx, cy, idleC1, idleC2, litC1, litC2, stroke, noteLabel]
    if padIdx == 0:
        return [-2.35, 2.15, "#065F46", "#022C22", "#A7F3D0", "#10B981", "#34D399", "دو · Do"]
    if padIdx == 1:
        return [2.35, 2.15, "#075985", "#082F49", "#BAE6FD", "#0EA5E9", "#38BDF8", "مي · Mi"]
    if padIdx == 2:
        return [-2.35, -2.15, "#92400E", "#451A03", "#FEF08A", "#F59E0B", "#FBBF24", "صول · Sol"]
    return [2.35, -2.15, "#9F1239", "#4C0519", "#FECDD3", "#F43F5E", "#FB7185", "دو⁺ · Do+"]

buildSequence(stage: int, len: int, seed: int) -> List:
    var seq = []
    var i = 0
    var s = seed + stage * 13
    while i < len:
        s = (s * 17 + 11 + i * 7) % 97
        seq.add(s % 4)
        i = i + 1
    return seq
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.melodies as mel

clk = viz.animate(fps: 60)
ptr = viz.pointer()
replayBtn = viz.button("replay_btn", label: "🔊 إعادة عزف اللحن")
nextBtn = viz.button("next_stage_btn", label: "⏭️ المستوى التالي")
resetBtn = viz.button("reset_btn", label: "🔄 بداية جديدة")

var lastReplay = viz.state("lastReplay", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var lives = viz.state("lives", 3)
var roundLen = viz.state("roundLen", 2)
var seed = viz.state("seed", 5)
var seq = viz.state("seq", mel.buildSequence(1, 2, 5))
# phase: 0 = playing demo, 1 = waiting for player, 2 = stage clear pause
var phase = viz.state("phase", 0)
var playIdx = viz.state("playIdx", 0)
var playTimer = viz.state("playTimer", 0.55)
var inputIdx = viz.state("inputIdx", 0)
var litPad = viz.state("litPad", -1)
var litTimer = viz.state("litTimer", 0.0)
var waves = viz.state("waves", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)
var msg = viz.state("msg", "استمع وشاهد تسلسل الألوان ثم كرره بالترتيب!")

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetBtn > lastReset:
    lastReset = resetBtn
    stage = 1
    score = 0
    lives = 3
    roundLen = 2
    seed = seed + 3
    seq = mel.buildSequence(1, 2, seed)
    phase = 0
    playIdx = 0
    playTimer = 0.55
    inputIdx = 0
    litPad = -1
    litTimer = 0.0
    victory = false
    gameOver = false
    waves = []
    msg = "انصت للنغمة الأولى واستعد للتكرار!"
    audio.sfx("launch", volume: 0.6)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    lives = 3
    roundLen = 2
    seed = seed + 7
    seq = mel.buildSequence(stage, 2, seed)
    phase = 0
    playIdx = 0
    playTimer = 0.55
    inputIdx = 0
    litPad = -1
    litTimer = 0.0
    victory = false
    gameOver = false
    mm = mel.stageMeta(stage)
    msg = "بدأت {mm[0]} — احفظ اللحن!"
    audio.sfx("levelup", volume: 0.75)

if replayBtn > lastReplay and not victory and not gameOver:
    lastReplay = replayBtn
    phase = 0
    playIdx = 0
    playTimer = 0.35
    inputIdx = 0
    msg = "🔊 إعادة عزف التسلسل الموسيقي..."

meta = mel.stageMeta(stage)
targetLen = meta[1]
stepDelay = meta[2]
pitchShift = meta[3]

if litTimer > 0.0:
    litTimer = litTimer - dt
    if litTimer <= 0.0:
        litPad = -1

if not victory and not gameOver:
    if phase == 0:
        # Automated demo playback of crystal sequence
        playTimer = playTimer - dt
        if playTimer <= 0.0:
            if playIdx < seq.length:
                pNow = seq[playIdx]
                litPad = pNow
                litTimer = stepDelay * 0.68
                pInfo = mel.padInfo(pNow)
                waves.add([pInfo[0], pInfo[1], 0.45, pInfo[6]])
                audio.tone(mel.padFreq(pNow, pitchShift), ms: 240, wave: "sine", volume: 0.62)
                playIdx = playIdx + 1
                playTimer = stepDelay
            else:
                phase = 1
                inputIdx = 0
                msg = "🎵 دورك الآن! المس الكريستالات بالترتيب ({seq.length} نغمات)"
        lastTaps = ptr.taps
    else if phase == 2:
        # Brief celebration before advancing
        playTimer = playTimer - dt
        if playTimer <= 0.0:
            if stage >= 5:
                victory = true
                msg = "🏆 مايسترو الألحان! أتقنت جميع المستويات الخمسة"
                audio.sfx("success", volume: 0.9)
            else:
                stage = stage + 1
                roundLen = 2
                lives = 3
                seed = seed + 9
                seq = mel.buildSequence(stage, 2, seed)
                phase = 0
                playIdx = 0
                playTimer = 0.65
                inputIdx = 0
                mNext = mel.stageMeta(stage)
                msg = "ممتاز! انتقلت إلى {mNext[0]}"
                audio.sfx("levelup", volume: 0.8)
        lastTaps = ptr.taps
    else:
        # Player replay input phase
        if ptr.taps > lastTaps:
            lastTaps = ptr.taps
            tx = ptr.tapX
            ty = ptr.tapY
            # Determine tapped quadrant (ignore central core circle radius 0.9)
            if tx * tx + ty * ty > 0.85 * 0.85:
                var chosen = 3
                if tx < 0.0 and ty >= 0.0:
                    chosen = 0
                else if tx >= 0.0 and ty >= 0.0:
                    chosen = 1
                else if tx < 0.0 and ty < 0.0:
                    chosen = 2
                litPad = chosen
                litTimer = 0.28
                cInfo = mel.padInfo(chosen)
                waves.add([cInfo[0], cInfo[1], 0.45, cInfo[6]])
                if chosen == seq[inputIdx]:
                    audio.tone(mel.padFreq(chosen, pitchShift), ms: 210, wave: "sine", volume: 0.65)
                    score = score + 40
                    inputIdx = inputIdx + 1
                    if inputIdx >= seq.length:
                        score = score + seq.length * 35
                        if roundLen >= targetLen:
                            phase = 2
                            playTimer = 1.35
                            score = score + 250
                            msg = "✨ سيمفونية مكتملة! +250 مكافأة المستوى"
                            audio.sfx("levelup", volume: 0.85)
                        else:
                            roundLen = roundLen + 1
                            seed = seed + 2
                            seq = mel.buildSequence(stage, roundLen, seed)
                            phase = 0
                            playIdx = 0
                            playTimer = 0.72
                            inputIdx = 0
                            msg = "🌟 رائع! الآن استمع لتسلسل من {roundLen} نغمات"
                            audio.sfx("coin", volume: 0.72)
                else:
                    lives = lives - 1
                    audio.sfx("crash", volume: 0.78)
                    if lives <= 0:
                        gameOver = true
                        msg = "💥 نفدت المحاولات! اضغط بداية جديدة"
                    else:
                        phase = 0
                        playIdx = 0
                        playTimer = 0.75
                        inputIdx = 0
                        msg = "⚠️ نغمة خاطئة! استمع مجدداً ({lives} محاولات متبقية)"
else:
    lastTaps = ptr.taps

# Update expanding soundwave ripples
var nextWaves = []
var wi = 0
while wi < waves.length:
    wv = waves[wi]
    nr = wv[2] + dt * 4.5
    if nr < 2.8:
        nextWaves.add([wv[0], wv[1], nr, wv[3]])
    wi = wi + 1
waves = nextWaves

viz.setState("lastReplay", lastReplay)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("lives", lives)
viz.setState("roundLen", roundLen)
viz.setState("seed", seed)
viz.setState("seq", seq)
viz.setState("phase", phase)
viz.setState("playIdx", playIdx)
viz.setState("playTimer", playTimer)
viz.setState("inputIdx", inputIdx)
viz.setState("litPad", litPad)
viz.setState("litTimer", litTimer)
viz.setState("waves", waves)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)
viz.setState("msg", msg)

metaNow = mel.stageMeta(stage)
scene = viz.scene(title: "🎵 صدى الألحان والألوان — {metaNow[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -6.5, 6.5], touch: true)

# Concert hall dark studio backdrop
scene.rect("hall_bg", 0.0, 0.0, 11.5, 12.9, radius: 0.3, fillGradient: ["#07091A", "#111633", "#040610"], stroke: "#312E81", strokeWidth: 2.0)

# Sequence progress pills at top
var dp = 0
while dp < targetLen:
    dx = -((targetLen - 1) * 0.45) + dp * 0.90
    done = dp < inputIdx or (phase == 2)
    inCur = dp < seq.length
    pCol = if done: "#34D399" else: (if inCur: "#38BDF8" else: "#334155")
    scene.circle("prog_{dp}", [dx, 5.02], 0.16, stroke: "#F8FAFC66", fillGradient: ["#FFFFFF", pCol], glow: done)
    dp = dp + 1

# 4 Radiant Beveled Musical Crystal Quadrants
var qi = 0
while qi < 4:
    pd = mel.padInfo(qi)
    isLit = litPad == qi
    grad = if isLit: [pd[4], pd[5]] else: [pd[2], pd[3]]
    strk = if isLit: "#FFFFFF" else: pd[6]
    sw = if isLit: 3.4 else: 2.0
    scene.rect("qpad_{qi}", pd[0], pd[1], 4.25, 3.85, radius: 0.48, fillGradient: grad, stroke: strk, strokeWidth: sw, glow: isLit, dropShadow: true)
    # Inner crystal highlight bevel
    scene.rect("qbev_{qi}", pd[0], pd[1] + 0.55, 3.4, 1.35, radius: 0.30, fill: if isLit: "#FFFFFF44" else: "#FFFFFF12", stroke: "#00000000")
    scene.label("qlbl_{qi}", [pd[0], pd[1]], pd[7], color: if isLit: "#020617" else: "#F8FAFC", fontSize: 15.0, bold: true, align: "center")
    qi = qi + 1

# Expanding musical soundwave ripples
var w2 = 0
while w2 < waves.length:
    ww = waves[w2]
    scene.circle("wv_{w2}", [ww[0], ww[1]], ww[2], stroke: ww[3], fill: "#00000000", glow: true)
    w2 = w2 + 1

# Central Harmonic Orb Hub
hubPulse = 0.06 * math.sin(clk.time * 5.0)
hubCol = if phase == 0: "#FBBF24" else: "#38BDF8"
scene.circle("hub_ring", [0.0, 0.0], 1.25 + hubPulse, stroke: hubCol, fillGradient: ["#1E1B4B", "#090D1F"], strokeWidth: 2.6, glow: true, dropShadow: true)
hubTxt = if phase == 0: "استمع 🔊" else: "{inputIdx}/{seq.length}"
scene.label("hub_lbl", [0.0, 0.0], hubTxt, color: "#FEF08A", fontSize: 13.5, bold: true, align: "center")

scene.label("m_hdr", [0.0, 5.88], "{metaNow[0]}", color: "#E0F2FE", fontSize: 13.5, bold: true, align: "center", bg: "#0F172ACC")
scene.label("m_msg", [0.0, -5.82], msg, color: "#E2E8F0", fontSize: 11.2, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("m_win", 0.0, 0.0, 9.0, 2.7, radius: 0.34, fillGradient: ["#0F172AEE", "#064E3BEE"], stroke: "#FDE047", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("mw1", [0.0, 0.42], "🏆 مايسترو الألحان والألوان!", color: "#FDE047", fontSize: 16.5, bold: true, align: "center")
    scene.label("mw2", [0.0, -0.42], "النقاط النهائية: {score}", color: "#A7F3D0", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("m_go", 0.0, 0.0, 8.8, 2.4, radius: 0.32, fillGradient: ["#1F0A14EE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.4, glow: true, dropShadow: true)
    scene.label("mg1", [0.0, 0.38], "🎵 انتهت الجولة!", color: "#FB7185", fontSize: 16.0, bold: true, align: "center")
    scene.label("mg2", [0.0, -0.40], "النقاط: {score} — اضغط بداية جديدة", color: "#E2E8F0", fontSize: 12.5, bold: true, align: "center")

scene.readout("المستوى", "{stage}/5", color: "#38BDF8")
scene.readout("طول اللحن", "{roundLen}/{targetLen}", color: "#FBBF24")
scene.readout("المحاولات", "{lives} ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 7. MATH SPEED BLITZ — 5-Stage Rapid Arithmetic, Powers & Algebra Challenge
// ============================================================================

QudsWorkspace buildMathSpeedBlitzWorkspace() => QudsWorkspace(
      name: 'game_math_speed_blitz',
      packageName: 'game_math_speed_blitz',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_math_speed_blitz",
  "title": "تحدي الرياضيات الخاطف — Math Speed Blitz",
  "genre": "arcadeMind",
  "stages": [
    {"id": 1, "name": "الجمع والطرح الخاطف", "timerSec": 10.0, "quota": 6},
    {"id": 2, "name": "عاصفة الضرب السريع", "timerSec": 9.0, "quota": 6},
    {"id": 3, "name": "القوى والجذور الذهنية", "timerSec": 8.5, "quota": 6},
    {"id": 4, "name": "سباق المعادلات الجبرية", "timerSec": 8.5, "quota": 6},
    {"id": 5, "name": "تحدي العباقرة المختلط", "timerSec": 7.5, "quota": 6}
  ]
}
''',
        'game/questions.quds':
            r'''# 5-Stage Procedural Math Question Generator (Guaranteed 4 Distinct Options)

stageMeta(stage: int) -> List:
    # [titleAr, timerSec, quota, accent]
    if stage == 1:
        return ["المرحلة 1 · الجمع والطرح الخاطف", 10.0, 6, "#34D399"]
    if stage == 2:
        return ["المرحلة 2 · عاصفة الضرب السريع", 9.0, 6, "#38BDF8"]
    if stage == 3:
        return ["المرحلة 3 · القوى والجذور الذهنية", 8.5, 6, "#FBBF24"]
    if stage == 4:
        return ["المرحلة 4 · سباق المعادلات الجبرية", 8.5, 6, "#C084FC"]
    return ["المرحلة 5 · تحدي العباقرة المختلط", 7.5, 6, "#FB7185"]

genQuestion(stage: int, seed: int) -> List:
    # Returns [promptStr, opt0, opt1, opt2, opt3, correctIdx]
    r1 = (seed * 37 + 19) % 89
    r2 = (seed * 53 + 29) % 83
    var prompt = ""
    var ans = 0
    var d1 = 2
    var d2 = -3
    var d3 = 5

    var mode = stage
    if stage == 5:
        mode = (seed % 4) + 1

    if mode == 1:
        a = 12 + (r1 % 38)
        b = 7 + (r2 % 29)
        if seed % 2 == 0:
            ans = a + b
            prompt = "{a} + {b} = ?"
            d1 = 10
            d2 = -2
            d3 = 3
        else:
            big = a + b
            ans = a
            prompt = "{big} − {b} = ?"
            d1 = -10
            d2 = 2
            d3 = -4
    else if mode == 2:
        a = 4 + (r1 % 11)
        b = 3 + (r2 % 10)
        ans = a * b
        prompt = "{a} × {b} = ?"
        d1 = a
        d2 = -b
        d3 = 4
    else if mode == 3:
        if seed % 2 == 0:
            n = 3 + (r1 % 12)
            ans = n * n
            prompt = "{n}² = ?"
            d1 = n * 2
            d2 = -n
            d3 = 6
        else:
            n = 4 + (r2 % 13)
            sq = n * n
            ans = n
            prompt = "√{sq} = ?"
            d1 = 2
            d2 = -1
            d3 = 3
    else:
        a = 2 + (r1 % 6)
        x = 2 + (r2 % 11)
        b = 3 + ((r1 + r2) % 15)
        c = a * x + b
        ans = x
        prompt = "{a}x + {b} = {c}  →  x = ?"
        d1 = 2
        d2 = -1
        d3 = 3

    # Build 3 guaranteed-distinct distractors
    var w1 = ans + d1
    var w2 = ans + d2
    var w3 = ans + d3
    if w1 == ans:
        w1 = ans + 4
    if w2 == ans or w2 == w1:
        w2 = ans - 5
    if w3 == ans or w3 == w1 or w3 == w2:
        w3 = ans + 7

    correctIdx = (seed * 13 + r1) % 4
    var opts = [w1, w2, w3, w1 + 3]
    if correctIdx == 0:
        opts = [ans, w1, w2, w3]
    else if correctIdx == 1:
        opts = [w1, ans, w2, w3]
    else if correctIdx == 2:
        opts = [w1, w2, ans, w3]
    else:
        opts = [w1, w2, w3, ans]
    return [prompt, opts[0], opts[1], opts[2], opts[3], correctIdx]

cardPos(idx: int) -> List:
    # [cx, cy]
    if idx == 0:
        return [-2.55, -0.75]
    if idx == 1:
        return [2.55, -0.75]
    if idx == 2:
        return [-2.55, -3.45]
    return [2.55, -3.45]
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.questions as qst

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next_stage_btn", label: "⏭️ المرحلة التالية")
resetBtn = viz.button("reset_btn", label: "🔄 تحدي جديد")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var streak = viz.state("streak", 0)
var solved = viz.state("solved", 0)
var lives = viz.state("lives", 3)
var seed = viz.state("seed", 11)
var curQ = viz.state("curQ", qst.genQuestion(1, 11))
var timeLeft = viz.state("timeLeft", 10.0)
var flashCard = viz.state("flashCard", -1)
var flashGood = viz.state("flashGood", true)
var flashTimer = viz.state("flashTimer", 0.0)
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)
var msg = viz.state("msg", "اختر البطاقة الصحيحة قبل نفاد طاقة الوقت!")

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetBtn > lastReset:
    lastReset = resetBtn
    stage = 1
    score = 0
    streak = 0
    solved = 0
    lives = 3
    seed = seed + 5
    curQ = qst.genQuestion(1, seed)
    timeLeft = 10.0
    flashCard = -1
    flashTimer = 0.0
    victory = false
    gameOver = false
    msg = "انطلق! سرعة + دقة = مضاعف نقاط ضخم!"
    audio.sfx("launch", volume: 0.65)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    solved = 0
    lives = 3
    seed = seed + 7
    mN = qst.stageMeta(stage)
    curQ = qst.genQuestion(stage, seed)
    timeLeft = mN[1]
    flashCard = -1
    flashTimer = 0.0
    victory = false
    gameOver = false
    msg = "انتقلت إلى {mN[0]}"
    audio.sfx("levelup", volume: 0.75)

meta = qst.stageMeta(stage)
maxTime = meta[1]
quota = meta[2]

if flashTimer > 0.0:
    flashTimer = flashTimer - dt
    if flashTimer <= 0.0:
        flashCard = -1

if not victory and not gameOver:
    # Drain energy timer
    timeLeft = timeLeft - dt
    if timeLeft <= 0.0:
        streak = 0
        lives = lives - 1
        flashCard = curQ[5]
        flashGood = false
        flashTimer = 0.45
        audio.sfx("alarm", volume: 0.7)
        if lives <= 0:
            gameOver = true
            msg = "⏱️ انتهى الوقت ونفدت القلوب! اضغط تحدي جديد"
        else:
            seed = seed + 3
            curQ = qst.genQuestion(stage, seed)
            timeLeft = maxTime
            msg = "⏱️ انتهى الوقت! سؤال جديد بسرعة!"

    # Check 2x2 glossy crystal answer cards tap
    if ptr.taps > lastTaps and not gameOver:
        lastTaps = ptr.taps
        tx = ptr.tapX
        ty = ptr.tapY
        var hitIdx = -1
        var ci = 0
        while ci < 4:
            cp = qst.cardPos(ci)
            if (tx - cp[0]).abs() <= 2.35 and (ty - cp[1]).abs() <= 1.12:
                hitIdx = ci
                break
            ci = ci + 1

        if hitIdx >= 0:
            correctIdx = curQ[5]
            flashCard = hitIdx
            flashTimer = 0.34
            if hitIdx == correctIdx:
                flashGood = true
                streak = streak + 1
                solved = solved + 1
                mult = if streak >= 5: 5 else: streak
                tBonus = (timeLeft * 12.0).round()
                gain = 100 * mult + tBonus
                score = score + gain
                audio.sfx("coin", volume: 0.72)
                audio.tone(520.0 + mult * 70.0, ms: 130, wave: "triangle", volume: 0.5)
                if solved >= quota:
                    if stage >= 5:
                        victory = true
                        msg = "🏆 عبقري الرياضيات الخاطف! أتممت الـ 5 مراحل"
                        audio.sfx("success", volume: 0.9)
                    else:
                        stage = stage + 1
                        solved = 0
                        lives = if lives < 3: lives + 1 else: 3
                        mNext = qst.stageMeta(stage)
                        seed = seed + 4
                        curQ = qst.genQuestion(stage, seed)
                        timeLeft = mNext[1]
                        msg = "🚀 ترقية! دخلت {mNext[0]} (+{gain})"
                        audio.sfx("levelup", volume: 0.85)
                else:
                    seed = seed + 3
                    curQ = qst.genQuestion(stage, seed)
                    timeLeft = maxTime
                    msg = "✅ إجابة خاطفة! سلسلة x{mult} (+{gain})"
            else:
                flashGood = false
                streak = 0
                lives = lives - 1
                audio.sfx("crash", volume: 0.78)
                if lives <= 0:
                    gameOver = true
                    msg = "💥 إجابة خاطئة ونفدت القلوب! اضغط تحدي جديد"
                else:
                    seed = seed + 3
                    curQ = qst.genQuestion(stage, seed)
                    timeLeft = maxTime
                    msg = "❌ حاول التركيز! تبقى {lives} قلوب"
else:
    lastTaps = ptr.taps

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("streak", streak)
viz.setState("solved", solved)
viz.setState("lives", lives)
viz.setState("seed", seed)
viz.setState("curQ", curQ)
viz.setState("timeLeft", timeLeft)
viz.setState("flashCard", flashCard)
viz.setState("flashGood", flashGood)
viz.setState("flashTimer", flashTimer)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)
viz.setState("msg", msg)

metaNow = qst.stageMeta(stage)
accent = metaNow[3]
scene = viz.scene(title: "⚡ تحدي الرياضيات — {metaNow[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -6.5, 6.5], touch: true)

# Studio deep electric indigo backdrop
scene.rect("math_bg", 0.0, 0.0, 11.5, 12.9, radius: 0.3, fillGradient: ["#070A1D", "#121336", "#050712"], stroke: "#312E81", strokeWidth: 2.0)

# Stage progress dots
var qi = 0
while qi < quota:
    qx = -2.25 + qi * 0.90
    qDone = qi < solved
    scene.circle("qd_{qi}", [qx, 5.10], 0.16, stroke: "#FFFFFF55", fillGradient: ["#FFFFFF", if qDone: accent else: "#334155"], glow: qDone)
    qi = qi + 1

# Glowing Question Banner
scene.rect("q_banner", 0.0, 3.15, 10.1, 2.35, radius: 0.36, fillGradient: ["#1E1B4B", "#0F172A"], stroke: accent, strokeWidth: 2.6, glow: true, dropShadow: true)
scene.label("q_text", [0.0, 3.22], "{curQ[0]}", color: "#FFFFFF", fontSize: 21.0, bold: true, align: "center")

# Animated Energy Timer Bar
tFrac = if timeLeft < 0.0: 0.0 else: (if timeLeft / maxTime > 1.0: 1.0 else: timeLeft / maxTime)
tCol = if tFrac > 0.50: "#34D399" else: (if tFrac > 0.25: "#FBBF24" else: "#FB7185")
scene.rect("tmr_bg", 0.0, 1.32, 9.8, 0.44, radius: 0.16, fillGradient: ["#0F172A", "#1E293B"], stroke: "#475569", strokeWidth: 1.6)
if tFrac > 0.015:
    tw = 9.56 * tFrac
    scene.rect("tmr_fg", -4.78 + tw * 0.5, 1.32, tw, 0.30, radius: 0.12, fillGradient: ["#FFFFFF", tCol], stroke: tCol, glow: true)

# 4 Glossy 3D Answer Crystal Cards
var ci2 = 0
while ci2 < 4:
    cp = qst.cardPos(ci2)
    isFl = flashCard == ci2
    cGrad = if isFl and flashGood: ["#6EE7B7", "#059669"] else: (if isFl and not flashGood: ["#FDA4AF", "#BE123C"] else: ["#1E293B", "#0F172A"])
    cStrk = if isFl and flashGood: "#34D399" else: (if isFl and not flashGood: "#FB7185" else: accent)
    scene.rect("card_{ci2}", cp[0], cp[1], 4.65, 2.15, radius: 0.34, fillGradient: cGrad, stroke: cStrk, strokeWidth: if isFl: 3.2 else: 2.2, glow: isFl, dropShadow: true)
    # Glossy top crystal sheen
    scene.rect("sheen_{ci2}", cp[0], cp[1] + 0.48, 3.85, 0.65, radius: 0.20, fill: "#FFFFFF18", stroke: "#00000000")
    ansVal = curQ[ci2 + 1]
    scene.label("ans_{ci2}", [cp[0], cp[1]], "{ansVal}", color: "#F8FAFC", fontSize: 19.5, bold: true, align: "center")
    ci2 = ci2 + 1

# Streak multiplier badge
multShow = if streak >= 5: 5 else: (if streak < 1: 1 else: streak)
if streak >= 2:
    scene.rect("stk_pill", 3.9, 5.10, 2.4, 0.62, radius: 0.24, fillGradient: ["#F59E0B", "#B45309"], stroke: "#FEF08A", strokeWidth: 1.8, glow: true)
    scene.label("stk_lbl", [3.9, 5.10], "🔥 x{multShow}", color: "#FFFFFF", fontSize: 12.5, bold: true, align: "center")

scene.label("m_top", [0.0, 5.92], "{metaNow[0]}", color: accent, fontSize: 13.0, bold: true, align: "center", bg: "#0F172ACC")
scene.label("m_bot", [0.0, -5.65], msg, color: "#E2E8F0", fontSize: 11.2, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("mb_win", 0.0, -0.3, 9.2, 2.7, radius: 0.34, fillGradient: ["#0F172AEE", "#064E3BEE"], stroke: "#FDE047", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("mbw1", [0.0, 0.15], "🏆 عبقري الرياضيات الخاطف!", color: "#FDE047", fontSize: 16.5, bold: true, align: "center")
    scene.label("mbw2", [0.0, -0.72], "النقاط النهائية: {score}", color: "#A7F3D0", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("mb_go", 0.0, -0.3, 8.8, 2.4, radius: 0.32, fillGradient: ["#1F0A14EE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.4, glow: true, dropShadow: true)
    scene.label("mbg1", [0.0, 0.10], "⚡ انتهى التحدي!", color: "#FB7185", fontSize: 16.0, bold: true, align: "center")
    scene.label("mbg2", [0.0, -0.70], "النقاط: {score} — اضغط تحدي جديد", color: "#E2E8F0", fontSize: 12.5, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: accent)
scene.readout("السلسلة", "x{multShow} 🔥", color: "#FBBF24")
scene.readout("القلوب", "{lives} ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

/// The 7 handcrafted 5-stage Physics & Arcade games for Quds Studio's Games Hub.
final List<StudioProjectTemplate> physicsAndArcadeGamePackTemplates = [
  StudioProjectTemplate(
    id: 'game_mini_golf_oasis',
    nameAr: '⛳ غولف الواحة الذهبية (5 ملاعب فيزيائية)',
    nameEn: 'Golden Oasis Mini Golf (5 Courses)',
    subtitleAr:
        'ملاعب عشبية متدرجة · حواجز خشبية مائلة · فخاخ رمل · طاحونة دوارة',
    subtitleEn:
        'Emerald turf · angled wooden bumpers · sand traps · spinning windmill',
    icon: Icons.golf_course_rounded,
    accentColor: const Color(0xFF10B981),
    builder: buildMiniGolfOasisWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.defensePhysics,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_neon_pool_billiards',
    nameAr: '🎱 البلياردو الفيزيائي النيون (5 طاولات احترافية)',
    nameEn: 'Neon Pool Billiards (5 Trick-Shot Tables)',
    subtitleAr:
        'تصادم كرات مرن ثنائي الأبعاد · 6 جيوب مضيئة · عصا سحب وتصويب نيون',
    subtitleEn:
        'Real 2D elastic ball collisions · 6 glowing pockets · drag cue stick',
    icon: Icons.sports_baseball_rounded,
    accentColor: const Color(0xFF38BDF8),
    builder: buildNeonPoolBilliardsWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.defensePhysics,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_orbital_lander_pro',
    nameAr: '🚀 هبوط المركبة القمرية (5 عوالم كوكبية)',
    nameEn: 'Orbital Lander Pro (5 Planetary Worlds)',
    subtitleAr:
        'القمر والمريخ وتيتان وأوروبا وسيريس · دفع بلازما ووقود وهبوط دقيق',
    subtitleEn:
        'Moon, Mars, Titan, Europa & Ceres · plasma thrusters & safe landing',
    icon: Icons.rocket_rounded,
    accentColor: const Color(0xFFFB923C),
    builder: buildOrbitalLanderProWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.defensePhysics,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_bridge_pendulum_drop',
    nameAr: '🏗️ برج ناطحات السحاب (5 أفق مدن عالمية)',
    nameEn: 'Skyscraper Pendulum Drop (5 City Skylines)',
    subtitleAr:
        'إسقاط بلمسة واحدة · قص دقيق للحواف · طوابق ذهبية متتالية وكاميرا صاعدة',
    subtitleEn:
        '1-tap pendulum drop · precision slicing · golden combo floors & rising cam',
    icon: Icons.location_city_rounded,
    accentColor: const Color(0xFFFBBF24),
    builder: buildBridgePendulumDropWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.defensePhysics,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_bubble_shooter_pro',
    nameAr: '🫧 قاذف الفقاعات الكريستالية (5 تشكيلات)',
    nameEn: 'Crystal Bubble Shooter Pro (5 Stages)',
    subtitleAr:
        'تصويب مرتد عن الجدران · فقاعات ثلاثية الأبعاد · تفجير متسلسل لـ 3+ ألوان',
    subtitleEn:
        'Wall-bounce aiming · 3D radial bubbles · 3+ cluster pop & cascades',
    icon: Icons.bubble_chart_rounded,
    accentColor: const Color(0xFFA855F7),
    builder: buildBubbleShooterProWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.arcadeMind,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_simon_melody_echo',
    nameAr: '🎵 صدى الألحان والألوان (5 مستويات موسيقية)',
    nameEn: 'Simon Melody Echo (5 Musical Levels)',
    subtitleAr:
        '4 كريستالات موسيقية مضيئة · نغمات سينث نقية · تحدي ذاكرة سمعية متصاعد',
    subtitleEn:
        '4 radiant synth crystal pads · distinct pitches · expanding sequences',
    icon: Icons.music_note_rounded,
    accentColor: const Color(0xFFF472B6),
    builder: buildSimonMelodyEchoWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.arcadeMind,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_math_speed_blitz',
    nameAr: '⚡ تحدي الرياضيات الخاطف (5 مراحل ذهنية)',
    nameEn: 'Math Speed Blitz (5 Escalating Stages)',
    subtitleAr:
        'جمع وضرب وقوى وجذور ومعادلات جبرية · 4 بطاقات كريستال ومضاعف سلسلة',
    subtitleEn:
        'Arithmetic, powers, roots & algebra · 4 crystal cards & streak multiplier',
    icon: Icons.calculate_rounded,
    accentColor: const Color(0xFFFB7185),
    builder: buildMathSpeedBlitzWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.arcadeMind,
    stagesCount: 5,
  ),
];
