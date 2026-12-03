/// 13 Handcrafted, High-Craft, 5-Stage Touch-Playable Action, Space & Racing Games
/// for Quds Studio's Games Hub — powered by Quds 1.2 and the upgraded GPU 2D Engine.
///
/// Action & Space (8):
///  1. Nebula Boss Rush        (game_nebula_boss_rush)
///  2. Cyber Tank Arena        (game_cyber_tank_arena)
///  3. Asteroid Miner Pro      (game_asteroid_miner_pro)
///  4. Photon Invaders         (game_photon_invaders)
///  5. Missile Shield Command  (game_missile_shield_cmd)
///  6. Helicopter Rescue       (game_helicopter_rescue)
///  7. Sub Sonar Hunt          (game_sub_sonar_hunt)
///  8. Laser Turret 360        (game_laser_turret_360)
///
/// Racing & Platformer (5):
///  9. Cyber Runner Dash       (game_cyber_runner_dash)
/// 10. Drift Circuit Pro       (game_drift_circuit_pro)
/// 11. Gravity Flip Run        (game_gravity_flip_run)
/// 12. Fruit Blade Slash       (game_fruit_blade_slash)
/// 13. Rhythm Beat Tap         (game_rhythm_beat_tap)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ============================================================================
// 1. NEBULA BOSS RUSH — 5 Distinct Cosmic Bosses + Orbit Shields + Phase Lasers
// ============================================================================

QudsWorkspace buildNebulaBossRushWorkspace() => QudsWorkspace(
      name: 'game_nebula_boss_rush',
      packageName: 'game_nebula_boss_rush',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_nebula_boss_rush",
  "titleAr": "معركة زعماء السديم",
  "titleEn": "Nebula Boss Rush",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "boss": "الحارس البلوري", "hp": 36, "shields": 2, "accent": "#38BDF8"},
    {"id": 2, "boss": "تنين البلازما", "hp": 46, "shields": 3, "accent": "#F59E0B"},
    {"id": 3, "boss": "أرملة الزمرد", "hp": 56, "shields": 3, "accent": "#10B981"},
    {"id": 4, "boss": "قلب السوبرنوفا", "hp": 68, "shields": 4, "accent": "#FB7185"},
    {"id": 5, "boss": "إمبراطور السديم", "hp": 84, "shields": 4, "accent": "#C084FC"}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

bossMeta(s: int) -> List:
    # [title, bg1, bg2, accent, coreDark, maxHp, shieldCount, speed]
    if s == 1:
        return ["المرحلة 1 · الحارس البلوري", "#040B1A", "#0C1E3A", "#38BDF8", "#0369A1", 36, 2, 1.8]
    if s == 2:
        return ["المرحلة 2 · تنين البلازما", "#140A04", "#2E1508", "#FBBF24", "#B45309", 46, 3, 2.2]
    if s == 3:
        return ["المرحلة 3 · أرملة الزمرد", "#031411", "#072E26", "#34D399", "#047857", 56, 3, 2.5]
    if s == 4:
        return ["المرحلة 4 · قلب السوبرنوفا", "#18050E", "#380B1E", "#FB7185", "#BE123C", 68, 4, 2.8]
    return ["المرحلة 5 · إمبراطور السديم", "#0E051E", "#240C47", "#C084FC", "#6D28D9", 84, 4, 3.1]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
novaClicks = viz.button("nbr_nova", label: "💥 نبضة Nova")
nextClicks = viz.button("nbr_next", label: "⏭️ الزعيم التالي")
resetClicks = viz.button("nbr_reset", label: "🔄 بداية جديدة")

var lastNova = viz.state("lastNova", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 5)
var px = viz.state("px", 0.0)
var py = viz.state("py", -4.4)
var bx = viz.state("bx", 0.0)
var by = viz.state("by", 3.5)
var bvx = viz.state("bvx", 1.8)
var bossHp = viz.state("bossHp", 36)
var bossMaxHp = viz.state("bossMaxHp", 36)
var shieldAng = viz.state("shieldAng", 0.0)
var fireCd = viz.state("fireCd", 0.0)
var laserTimer = viz.state("laserTimer", 0.0)
var novaCharge = viz.state("novaCharge", 100)
var novaRing = viz.state("novaRing", 0.0)
var hitFlash = viz.state("hitFlash", 0.0)
var bullets = viz.state("bullets", [])
var eBullets = viz.state("eBullets", [])
var sparks = viz.state("sparks", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    m0 = bossMeta(1)
    score = 0
    hp = 5
    px = 0.0
    py = -4.4
    bx = 0.0
    by = 3.5
    bvx = m0[7]
    bossHp = m0[5]
    bossMaxHp = m0[5]
    novaCharge = 100
    novaRing = 0.0
    laserTimer = 0.0
    bullets = []
    eBullets = []
    sparks = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    mN = bossMeta(stage)
    hp = 5
    bx = 0.0
    by = 3.5
    bvx = mN[7]
    bossHp = mN[5]
    bossMaxHp = mN[5]
    laserTimer = 0.0
    bullets = []
    eBullets = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = bossMeta(stage)
bTitle = meta[0]
acc = meta[3]
coreDark = meta[4]
shCount = meta[6]

if novaClicks > lastNova and novaCharge >= 100 and not gameOver and not victory:
    lastNova = novaClicks
    novaCharge = 0
    novaRing = 0.5
    eBullets = []
    bossHp = bossHp - 8
    score = score + 200
    sparks.add([bx, by, 0.45, "#FDE047"])
    audio.sfx("explosion", volume: 0.85)

if not gameOver and not victory:
    if hitFlash > 0.0:
        hitFlash = hitFlash - dt
    if novaRing > 0.0:
        novaRing = novaRing + dt * 14.0
        if novaRing > 10.0:
            novaRing = 0.0
    if novaCharge < 100 and clk.frame % 3 == 0:
        novaCharge = novaCharge + 1
    shieldAng = shieldAng + dt * (1.35 + stage * 0.28)
    laserTimer = laserTimer + dt
    if laserTimer > 5.2:
        laserTimer = 0.0

    # Touch piloting
    if ptr.down or ptr.taps > 0:
        var tx = ptr.x
        var ty = ptr.y + 0.5
        if tx < -4.7:
            tx = -4.7
        if tx > 4.7:
            tx = 4.7
        if ty < -5.3:
            ty = -5.3
        if ty > 0.8:
            ty = 0.8
        px = px + (tx - px) * 0.28
        py = py + (ty - py) * 0.25

    # Boss movement
    bx = bx + bvx * dt
    if bx > 3.1:
        bx = 3.1
        bvx = -bvx
    if bx < -3.1:
        bx = -3.1
        bvx = -bvx
    by = 3.45 + math.sin(clk.time * 1.5 + stage) * 0.48

    # Player twin plasma bolts
    fireCd = fireCd - dt
    if fireCd <= 0.0:
        fireCd = 0.16
        bullets.add([px - 0.24, py + 0.65, 0.0, 13.5])
        bullets.add([px + 0.24, py + 0.65, 0.0, 13.5])
        audio.sfx("laser", volume: 0.22, pitch: 1.2)

    # Boss radial & aimed barrages
    phase2 = bossHp <= bossMaxHp ~/ 2
    fireRate = if phase2: 24 else: 34
    if clk.frame % fireRate == 0:
        var k = -1
        while k <= 1:
            eBullets.add([bx + k * 0.75, by - 1.05, k * (1.5 + stage * 0.22), -4.8 - stage * 0.35])
            k = k + 1
        if phase2:
            eBullets.add([bx, by - 1.1, (px - bx) * 0.55, -5.8])
        audio.sfx("laser", volume: 0.3, pitch: 0.68)

    # Phase Laser damage check when active (laserTimer between 3.6 and 4.6)
    laserActive = laserTimer >= 3.6 and laserTimer <= 4.6
    if laserActive and hitFlash <= 0.0:
        if (px - bx).abs() < 0.72 and py < by:
            hp = hp - 1
            hitFlash = 0.65
            sparks.add([px, py, 0.3, "#FB7185"])
            audio.sfx("crash", volume: 0.75)

    # Update player bullets & check orbiting shields + boss hull
    var nextB = []
    var bi = 0
    while bi < bullets.length:
        b = bullets[bi]
        nbx = b[0] + b[2] * dt
        nby = b[1] + b[3] * dt
        var alive = nby < 6.6
        if alive:
            # Check orbiting shields first
            var si = 0
            while si < shCount:
                sa = shieldAng + si * (6.28318 / shCount)
                sx = bx + math.cos(sa) * 1.95
                sy = by + math.sin(sa) * 1.35
                sdx = nbx - sx
                sdy = nby - sy
                if sdx * sdx + sdy * sdy < 0.32:
                    alive = false
                    sparks.add([nbx, nby, 0.16, "#7DD3FC"])
                    audio.sfx("brick", volume: 0.25, pitch: 1.5)
                    break
                si = si + 1
        if alive:
            bdx = nbx - bx
            bdy = nby - by
            if bdx * bdx + bdy * bdy < 1.75:
                alive = false
                bossHp = bossHp - 1
                score = score + 25
                sparks.add([nbx, nby, 0.2, acc])
        if alive:
            nextB.add([nbx, nby, b[2], b[3]])
        bi = bi + 1
    bullets = nextB

    # Update enemy bullets
    var nextEB = []
    var ebi = 0
    while ebi < eBullets.length:
        eb = eBullets[ebi]
        ex = eb[0] + eb[2] * dt
        ey = eb[1] + eb[3] * dt
        var keep = ey > -6.5 and ex > -5.7 and ex < 5.7
        if keep and hitFlash <= 0.0:
            pdx = ex - px
            pdy = ey - py
            if pdx * pdx + pdy * pdy < 0.56:
                keep = false
                hp = hp - 1
                hitFlash = 0.45
                sparks.add([px, py, 0.32, "#FB7185"])
                audio.sfx("crash", volume: 0.7)
        if keep:
            nextEB.add([ex, ey, eb[2], eb[3]])
        ebi = ebi + 1
    eBullets = nextEB

    # Boss defeated check
    if bossHp <= 0:
        score = score + 1000 * stage
        sparks.add([bx, by, 0.6, "#FDE047"])
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            mNext = bossMeta(stage)
            bossHp = mNext[5]
            bossMaxHp = mNext[5]
            bvx = mNext[7]
            bx = 0.0
            hp = if hp < 5: hp + 1 else: 5
            eBullets = []
            laserTimer = 0.0
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.85)

# Update sparks
var nextSp = []
var spi = 0
while spi < sparks.length:
    sp = sparks[spi]
    nr = sp[2] + dt * 3.8
    if nr < 1.35:
        nextSp.add([sp[0], sp[1], nr, sp[3]])
    spi = spi + 1
sparks = nextSp

viz.setState("lastNova", lastNova)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("px", px)
viz.setState("py", py)
viz.setState("bx", bx)
viz.setState("by", by)
viz.setState("bvx", bvx)
viz.setState("bossHp", bossHp)
viz.setState("bossMaxHp", bossMaxHp)
viz.setState("shieldAng", shieldAng)
viz.setState("fireCd", fireCd)
viz.setState("laserTimer", laserTimer)
viz.setState("novaCharge", novaCharge)
viz.setState("novaRing", novaRing)
viz.setState("hitFlash", hitFlash)
viz.setState("bullets", bullets)
viz.setState("eBullets", eBullets)
viz.setState("sparks", sparks)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

# Render GPU Scene
scene = viz.scene(title: "👑 معركة زعماء السديم — {bTitle}", grid: false, axes: false, bounds: [-5.8, 5.8, -6.5, 6.8], touch: true)
scene.rect("bg", 0.0, 0.15, 11.5, 13.2, radius: 0.2, fillGradient: [meta[1], meta[2], "#020617"], stroke: "#1E293B", strokeWidth: 1.5)

# Nebula glow clouds & stars
scene.circle("neb_a", [-2.4 + math.sin(clk.time * 0.4) * 0.8, 2.5], 3.2, stroke: "#00000000", fillGradient: [acc + "30", "#00000000"])
scene.circle("neb_b", [2.6 - math.cos(clk.time * 0.35) * 0.8, -2.0], 2.8, stroke: "#00000000", fillGradient: [coreDark + "35", "#00000000"])
var st = 0
while st < 18:
    sx = ((st * 37.9 + stage * 13.0) % 10.6) - 5.3
    sy = 6.4 - (((clk.time * (1.2 + (st % 3) * 0.8) + st * 1.9) % 12.8))
    scene.circle("star_{st}", [sx, sy], 0.055, stroke: "#00000000", fill: "#E2E8F0AA")
    st = st + 1

# Phase Laser Telegraph & Active Beam
if laserTimer >= 2.8 and laserTimer < 3.6:
    scene.curve("las_warn", [[bx, by - 1.1], [bx, -6.3]], gradient: ["#FDE04788", "#FB718566"], strokeWidth: 2.0, glow: true)
else if laserTimer >= 3.6 and laserTimer <= 4.6:
    scene.curve("las_beam", [[bx, by - 1.0], [bx, -6.4]], gradient: ["#FFFFFF", acc, "#FB7185"], strokeWidth: 11.0, glow: true, showHead: true)

# Boss Hull, Wings & Radiant 3D Core
scene.polygon("boss_wings", [[bx - 2.1, by + 0.5], [bx - 1.1, by + 1.15], [bx + 1.1, by + 1.15], [bx + 2.1, by + 0.5], [bx + 1.55, by - 0.85], [bx, by - 1.25], [bx - 1.55, by - 0.85]], stroke: acc, fillGradient: [coreDark, "#0F172A"], strokeWidth: 2.2, glow: true, dropShadow: true, closed: true)
scene.circle("boss_core", [bx, by - 0.08], 0.62, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", acc, coreDark], glow: true, dropShadow: true)

# Orbiting Energy Shields
var shIdx = 0
while shIdx < shCount:
    sa = shieldAng + shIdx * (6.28318 / shCount)
    sx = bx + math.cos(sa) * 1.95
    sy = by + math.sin(sa) * 1.35
    scene.circle("bsh_{shIdx}", [sx, sy], 0.34, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0284C7"], glow: true, dropShadow: true)
    shIdx = shIdx + 1

# Boss HP Bar at top
hpFrac = if bossHp > 0: (bossHp * 1.0) / bossMaxHp else: 0.0
scene.rect("bhp_bg", 0.0, 5.95, 8.6, 0.42, radius: 0.16, fillGradient: ["#1E1B4B", "#0F172A"], stroke: acc, strokeWidth: 1.5)
if hpFrac > 0.02:
    bw = 8.4 * hpFrac
    scene.rect("bhp_fg", -4.2 + bw * 0.5, 5.95, bw, 0.28, radius: 0.12, fillGradient: ["#FFFFFF", acc, "#F43F5E"], stroke: "#00000000", glow: true)
scene.label("bhp_lbl", [0.0, 6.42], "{bTitle}  ({bossHp}/{bossMaxHp})", color: "#F8FAFC", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

# Nova Shockwave
if novaRing > 0.0:
    scene.circle("nova_w", [px, py], novaRing, stroke: "#FDE047", strokeWidth: 3.5, glow: true)

# Hero Fighter with Twin Thruster Curves
flick = 0.25 + 0.12 * math.sin(clk.time * 34.0)
scene.curve("thL", [[px - 0.24, py - 0.45], [px - 0.26, py - 1.1 - flick]], gradient: ["#FFFFFF", "#38BDF8", "#6366F1"], strokeWidth: 3.5, glow: true)
scene.curve("thR", [[px + 0.24, py - 0.45], [px + 0.26, py - 1.1 - flick]], gradient: ["#FFFFFF", "#38BDF8", "#6366F1"], strokeWidth: 3.5, glow: true)
shipCol = if hitFlash > 0.0: "#FB7185" else: "#38BDF8"
scene.polygon("hero", [[px, py + 0.85], [px + 0.85, py - 0.35], [px + 0.35, py - 0.55], [px, py - 0.28], [px - 0.35, py - 0.55], [px - 0.85, py - 0.35]], stroke: shipCol, fillGradient: ["#1E3A5F", "#0F172A"], strokeWidth: 2.0, glow: true, dropShadow: true, closed: true)
scene.circle("hero_ck", [px, py + 0.18], 0.19, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0369A1"], glow: true)

# Bullets & Sparks
var bi2 = 0
while bi2 < bullets.length:
    b = bullets[bi2]
    scene.curve("pb_{bi2}", [[b[0], b[1] - 0.35], [b[0], b[1] + 0.25]], gradient: ["#38BDF8", "#FFFFFF"], strokeWidth: 3.2, glow: true, showHead: true)
    bi2 = bi2 + 1

var ebi2 = 0
while ebi2 < eBullets.length:
    eb = eBullets[ebi2]
    scene.circle("eb_{ebi2}", [eb[0], eb[1]], 0.2, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#FB7185", "#9F1239"], glow: true)
    ebi2 = ebi2 + 1

var spi2 = 0
while spi2 < sparks.length:
    sp = sparks[spi2]
    scene.circle("sp_{spi2}", [sp[0], sp[1]], sp[2], stroke: sp[3], strokeWidth: 2.2, glow: true)
    spi2 = spi2 + 1

if victory:
    scene.rect("win_b", 0.0, 0.0, 9.6, 2.2, radius: 0.3, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("win_t", [0.0, 0.25], "🏆 هزمت جميع زعماء السديم الخمسة! النقاط: {score}", color: "#FDE047", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("lose_b", 0.0, 0.0, 9.2, 2.0, radius: 0.3, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("lose_t", [0.0, 0.1], "💥 تحطمت المركبة — اضغط بداية جديدة للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("hint", [0.0, -6.05], "اسحب لتحريك المركبة وتفادي أشعة الزعيم والدروع المدارية · أطلق Nova عند 100%", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الزعيم", "{stage}/5", color: acc)
scene.readout("الصحة", "{hp}/5 ❤️", color: "#FB7185")
scene.readout("Nova", "{novaCharge}%", color: "#FDE047")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 2. CYBER TANK ARENA — 5 Neon Arenas + Ricocheting Plasma Shells vs AI Tanks
// ============================================================================

QudsWorkspace buildCyberTankArenaWorkspace() => QudsWorkspace(
      name: 'game_cyber_tank_arena',
      packageName: 'game_cyber_tank_arena',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_cyber_tank_arena",
  "titleAr": "دبابات الساحة الليزرية",
  "titleEn": "Cyber Tank Arena",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "arena": "ساحة البوابات الزرقاء", "enemies": 2},
    {"id": 2, "arena": "متاهة الصدى الذهبي", "enemies": 3},
    {"id": 3, "arena": "حصن الزمرد المزدوج", "enemies": 3},
    {"id": 4, "arena": "ساحة الليزر القرمزي", "enemies": 4},
    {"id": 5, "arena": "قلعة النبض الأعلى", "enemies": 5}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

arenaMeta(s: int) -> List:
    # [title, bg1, bg2, accent, wallStroke]
    if s == 1:
        return ["الساحة 1 · البوابات الزرقاء", "#050C1B", "#0B1B36", "#38BDF8", "#0EA5E9"]
    if s == 2:
        return ["الساحة 2 · متاهة الصدى الذهبي", "#140E05", "#291B07", "#FBBF24", "#D97706"]
    if s == 3:
        return ["الساحة 3 · حصن الزمرد المزدوج", "#041512", "#082C25", "#34D399", "#059669"]
    if s == 4:
        return ["الساحة 4 · الليزر القرمزي", "#190610", "#330B1E", "#FB7185", "#E11D48"]
    return ["الساحة 5 · قلعة النبض الأعلى", "#100622", "#240D48", "#C084FC", "#9333EA"]

arenaWalls(s: int) -> List:
    # [cx, cy, w, h]
    if s == 1:
        return [[-2.4, 0.0, 1.4, 2.6], [2.4, 0.0, 1.4, 2.6]]
    if s == 2:
        return [[0.0, 0.4, 3.2, 0.9], [-3.0, -2.0, 1.2, 2.2], [3.0, 2.0, 1.2, 2.2]]
    if s == 3:
        return [[-2.5, 1.8, 1.8, 1.1], [2.5, 1.8, 1.8, 1.1], [-2.5, -1.8, 1.8, 1.1], [2.5, -1.8, 1.8, 1.1]]
    if s == 4:
        return [[0.0, 0.0, 1.4, 3.8], [-3.2, 0.0, 1.2, 2.2], [3.2, 0.0, 1.2, 2.2]]
    return [[0.0, 1.8, 3.6, 0.85], [0.0, -1.8, 3.6, 0.85], [-3.4, 0.0, 1.0, 2.4], [3.4, 0.0, 1.0, 2.4]]

spawnTanks(s: int) -> List:
    # [x, y, vx, vy, hp, ang, cd]
    if s == 1:
        return [[-3.4, 4.1, 1.2, 0.0, 2, -1.57, 1.4], [3.4, 4.1, -1.2, 0.0, 2, -1.57, 2.0]]
    if s == 2:
        return [[-3.6, 4.2, 1.4, -0.3, 2, -1.57, 1.2], [0.0, 4.3, 1.1, 0.0, 3, -1.57, 1.8], [3.6, 4.2, -1.4, 0.3, 2, -1.57, 2.3]]
    if s == 3:
        return [[-3.8, 4.2, 1.3, 0.4, 3, -1.57, 1.2], [0.0, 4.3, -1.5, 0.0, 3, -1.57, 1.7], [3.8, 4.2, -1.3, -0.4, 3, -1.57, 2.1]]
    if s == 4:
        return [[-4.0, 4.2, 1.5, 0.0, 3, -1.57, 1.1], [-1.6, 4.3, 0.0, -1.0, 3, -1.57, 1.6], [1.6, 4.3, 0.0, -1.0, 3, -1.57, 1.9], [4.0, 4.2, -1.5, 0.0, 3, -1.57, 2.4]]
    return [[-4.1, 4.3, 1.6, 0.0, 3, -1.57, 1.0], [-2.0, 4.4, 1.2, -0.6, 4, -1.57, 1.5], [0.0, 4.4, -1.5, 0.0, 5, -1.57, 1.8], [2.0, 4.4, -1.2, -0.6, 4, -1.57, 2.1], [4.1, 4.3, -1.6, 0.0, 3, -1.57, 2.5]]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
fireClicks = viz.button("tk_fire", label: "🔥 إطلاق قذيفة مرتدة")
nextClicks = viz.button("tk_next", label: "⏭️ الساحة التالية")
resetClicks = viz.button("tk_reset", label: "🔄 إعادة اللعب")

var lastFire = viz.state("lastFire", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 5)
var px = viz.state("px", 0.0)
var py = viz.state("py", -4.2)
var pAng = viz.state("pAng", 1.57)
var fireCd = viz.state("fireCd", 0.0)
var tanks = viz.state("tanks", spawnTanks(1))
var shells = viz.state("shells", [])
var blasts = viz.state("blasts", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    hp = 5
    px = 0.0
    py = -4.2
    pAng = 1.57
    tanks = spawnTanks(1)
    shells = []
    blasts = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hp = 5
    px = 0.0
    py = -4.2
    pAng = 1.57
    tanks = spawnTanks(stage)
    shells = []
    blasts = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = arenaMeta(stage)
walls = arenaWalls(stage)
acc = meta[3]

if not gameOver and not victory:
    if fireCd > 0.0:
        fireCd = fireCd - dt

    # Touch steer & aim
    if ptr.down:
        dxp = ptr.x - px
        dyp = ptr.y - py
        dist = math.sqrt(dxp * dxp + dyp * dyp)
        if dist > 0.15:
            pAng = math.atan2(dyp, dxp)
        if dist > 0.45:
            var nx = px + (dxp / dist) * 4.2 * dt
            var ny = py + (dyp / dist) * 4.2 * dt
            if nx < -4.9:
                nx = -4.9
            if nx > 4.9:
                nx = 4.9
            if ny < -5.1:
                ny = -5.1
            if ny > 5.1:
                ny = 5.1
            var blocked = false
            var wi = 0
            while wi < walls.length:
                w = walls[wi]
                if (nx - w[0]).abs() < w[2] * 0.5 + 0.52 and (ny - w[1]).abs() < w[3] * 0.5 + 0.52:
                    blocked = true
                wi = wi + 1
            if not blocked:
                px = nx
                py = ny

    # Tap or button fires ricocheting plasma shell (max 3 bounces!)
    var wantFire = false
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
        dxT = ptr.tapX - px
        dyT = ptr.tapY - py
        if dxT * dxT + dyT * dyT > 0.04:
            pAng = math.atan2(dyT, dxT)
        wantFire = true
    if fireClicks > lastFire:
        lastFire = fireClicks
        wantFire = true
    if wantFire and fireCd <= 0.0:
        fireCd = 0.28
        # shell: [x, y, vx, vy, bouncesLeft, owner(0=player,1=enemy), px0, py0]
        sx = px + math.cos(pAng) * 0.68
        sy = py + math.sin(pAng) * 0.68
        shells.add([sx, sy, math.cos(pAng) * 8.6, math.sin(pAng) * 8.6, 3, 0, sx, sy])
        audio.sfx("laser", volume: 0.55, pitch: 1.1)

    # Update enemy AI tanks
    var nextTanks = []
    var ti = 0
    while ti < tanks.length:
        tk = tanks[ti]
        if tk[4] <= 0:
            score = score + 250
            blasts.add([tk[0], tk[1], 0.35, "#F59E0B"])
            audio.sfx("explosion", volume: 0.7)
        else:
            var tx = tk[0] + tk[2] * dt
            var ty = tk[1] + tk[3] * dt
            var tvx = tk[2]
            var tvy = tk[3]
            if tx < -4.7 or tx > 4.7:
                tvx = -tvx
                tx = tk[0]
            if ty < -1.0 or ty > 4.8:
                tvy = -tvy
                ty = tk[1]
            var wj = 0
            while wj < walls.length:
                w = walls[wj]
                if (tx - w[0]).abs() < w[2] * 0.5 + 0.55 and (ty - w[1]).abs() < w[3] * 0.5 + 0.55:
                    tvx = -tvx
                    tvy = -tvy
                    tx = tk[0]
                    ty = tk[1]
                wj = wj + 1
            eAng = math.atan2(py - ty, px - tx)
            var ecd = tk[6] - dt
            if ecd <= 0.0:
                ecd = 2.0 - stage * 0.16
                if ecd < 1.1:
                    ecd = 1.1
                ex0 = tx + math.cos(eAng) * 0.65
                ey0 = ty + math.sin(eAng) * 0.65
                shells.add([ex0, ey0, math.cos(eAng) * 5.8, math.sin(eAng) * 5.8, 1, 1, ex0, ey0])
                audio.sfx("laser", volume: 0.3, pitch: 0.65)
            nextTanks.add([tx, ty, tvx, tvy, tk[4], eAng, ecd])
        ti = ti + 1
    tanks = nextTanks

    # Update ricocheting shells
    var nextSh = []
    var si = 0
    while si < shells.length:
        sh = shells[si]
        var ox = sh[0]
        var oy = sh[1]
        var nx = ox + sh[2] * dt
        var ny = oy + sh[3] * dt
        var svx = sh[2]
        var svy = sh[3]
        var bLeft = sh[4]
        var alive = true
        if nx < -5.3 or nx > 5.3:
            svx = -svx
            nx = if nx < -5.3: -5.28 else: 5.28
            bLeft = bLeft - 1
            audio.sfx("paddle", volume: 0.3, pitch: 1.4)
        if ny < -5.5 or ny > 5.5:
            svy = -svy
            ny = if ny < -5.5: -5.48 else: 5.48
            bLeft = bLeft - 1
            audio.sfx("paddle", volume: 0.3, pitch: 1.4)
        # Wall ricochet
        var wk = 0
        while wk < walls.length:
            w = walls[wk]
            hw = w[2] * 0.5 + 0.16
            hh = w[3] * 0.5 + 0.16
            if (nx - w[0]).abs() < hw and (ny - w[1]).abs() < hh:
                if (ox - w[0]).abs() >= hw:
                    svx = -svx
                else:
                    svy = -svy
                nx = ox
                ny = oy
                bLeft = bLeft - 1
                blasts.add([nx, ny, 0.14, acc])
                audio.sfx("brick", volume: 0.35, pitch: 1.5)
            wk = wk + 1
        if bLeft < 0:
            alive = false

        # Hit detection
        if alive and sh[5] == 0:
            var ei = 0
            while ei < tanks.length:
                et = tanks[ei]
                dx = nx - et[0]
                dy = ny - et[1]
                if dx * dx + dy * dy < 0.48:
                    et[4] = et[4] - 1
                    alive = false
                    blasts.add([nx, ny, 0.25, "#FDE047"])
                    audio.sfx("brick", volume: 0.55)
                    break
                ei = ei + 1
        else if alive and sh[5] == 1:
            dxp = nx - px
            dyp = ny - py
            if dxp * dxp + dyp * dyp < 0.45:
                hp = hp - 1
                alive = false
                blasts.add([px, py, 0.35, "#FB7185"])
                audio.sfx("crash", volume: 0.75)

        if alive:
            nextSh.add([nx, ny, svx, svy, bLeft, sh[5], ox, oy])
        si = si + 1
    shells = nextSh

    if tanks.length == 0:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            hp = if hp < 5: hp + 1 else: 5
            px = 0.0
            py = -4.2
            tanks = spawnTanks(stage)
            shells = []
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.9)

# Update blasts
var nextBl = []
var bi = 0
while bi < blasts.length:
    bl = blasts[bi]
    nr = bl[2] + dt * 3.6
    if nr < 1.2:
        nextBl.add([bl[0], bl[1], nr, bl[3]])
    bi = bi + 1
blasts = nextBl

viz.setState("lastFire", lastFire)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("px", px)
viz.setState("py", py)
viz.setState("pAng", pAng)
viz.setState("fireCd", fireCd)
viz.setState("tanks", tanks)
viz.setState("shells", shells)
viz.setState("blasts", blasts)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🛡️ دبابات الساحة الليزرية — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -6.2, 6.2], touch: true)
scene.rect("floor", 0.0, 0.0, 11.1, 11.5, radius: 0.25, fillGradient: [meta[1], meta[2], "#020617"], stroke: acc, strokeWidth: 2.2, glow: true)

# Cyber floor grid lines
var gx = -4.0
while gx <= 4.0:
    scene.segment("gv_{gx}", [gx, -5.5], [gx, 5.5], color: acc + "1E", strokeWidth: 1.0)
    gx = gx + 2.0
var gy = -4.0
while gy <= 4.0:
    scene.segment("gh_{gy}", [-5.4, gy], [5.4, gy], color: acc + "1E", strokeWidth: 1.0)
    gy = gy + 2.0

# Glowing arena walls
var wi2 = 0
while wi2 < walls.length:
    w = walls[wi2]
    scene.rect("wl_{wi2}", w[0], w[1], w[2], w[3], radius: 0.16, fillGradient: ["#1E293B", "#0F172A"], stroke: meta[4], strokeWidth: 2.2, glow: true, dropShadow: true)
    wi2 = wi2 + 1

# Player cyber tank
scene.rect("pt_hull", px, py, 0.96, 0.86, radius: 0.16, fillGradient: ["#0284C7", "#0F172A"], stroke: "#38BDF8", strokeWidth: 2.2, glow: true, dropShadow: true)
scene.curve("pt_gun", [[px, py], [px + math.cos(pAng) * 0.82, py + math.sin(pAng) * 0.82]], gradient: ["#38BDF8", "#FFFFFF"], strokeWidth: 4.5, glow: true, showHead: true)
scene.circle("pt_dome", [px, py], 0.30, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0369A1"], glow: true)

# Enemy AI tanks
var ti2 = 0
while ti2 < tanks.length:
    et = tanks[ti2]
    ex = et[0]
    ey = et[1]
    ea = et[5]
    scene.rect("et_h_{ti2}", ex, ey, 0.94, 0.84, radius: 0.16, fillGradient: ["#9F1239", "#2E0B1A"], stroke: "#FB7185", strokeWidth: 2.0, glow: true, dropShadow: true)
    scene.curve("et_g_{ti2}", [[ex, ey], [ex + math.cos(ea) * 0.78, ey + math.sin(ea) * 0.78]], gradient: ["#FB7185", "#FDE047"], strokeWidth: 4.0, glow: true)
    scene.circle("et_d_{ti2}", [ex, ey], 0.28, stroke: "#FDA4AF", fillGradient: ["#FFFFFF", "#FB7185", "#881337"], glow: true)
    ti2 = ti2 + 1

# Ricocheting plasma shells
var si2 = 0
while si2 < shells.length:
    sh = shells[si2]
    gCols = if sh[5] == 0: ["#38BDF8", "#FFFFFF"] else: ["#FB7185", "#FDE047"]
    scene.curve("sh_{si2}", [[sh[6], sh[7]], [sh[0], sh[1]]], gradient: gCols, strokeWidth: 3.8, glow: true, showHead: true)
    si2 = si2 + 1

# Blasts
var bi2 = 0
while bi2 < blasts.length:
    bl = blasts[bi2]
    scene.circle("bl_{bi2}", [bl[0], bl[1]], bl[2], stroke: bl[3], strokeWidth: 2.4, glow: true)
    bi2 = bi2 + 1

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 بطل الساحات الليزرية الخمس! النقاط: {score}", color: "#FDE047", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "💥 تدمّرت الدبابة — اضغط إعادة اللعب للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("thint", [0.0, -5.85], "اسحب لتوجيه الدبابة وانقر على الساحة لإطلاق قذائف بلازما مرتدة عن الجدران!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الساحة", "{stage}/5", color: acc)
scene.readout("الأعداء", tanks.length, color: "#FB7185")
scene.readout("الدرع", "{hp}/5 🛡️", color: "#38BDF8")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 3. ASTEROID MINER PRO — 360° Thruster Ship, Giant Crystal Splitting & Gems
// ============================================================================

QudsWorkspace buildAsteroidMinerProWorkspace() => QudsWorkspace(
      name: 'game_asteroid_miner_pro',
      packageName: 'game_asteroid_miner_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_asteroid_miner_pro",
  "titleAr": "صائد الكويكبات العملاقة",
  "titleEn": "Asteroid Miner Pro",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "belt": "حزام الجليد الكريستالي", "targetGems": 6},
    {"id": 2, "belt": "حزام الذهب الكوني", "targetGems": 8},
    {"id": 3, "belt": "حزام الزمرد المداري", "targetGems": 10},
    {"id": 4, "belt": "حزام الياقوت المشتعل", "targetGems": 12},
    {"id": 5, "belt": "حزام الألماس السديمي", "targetGems": 14}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

beltMeta(s: int) -> List:
    # [title, bg1, bg2, gemLight, gemDark, targetGems, rockCount]
    if s == 1:
        return ["الحزام 1 · الجليد الكريستالي", "#040A18", "#0A1B36", "#7DD3FC", "#0284C7", 6, 4]
    if s == 2:
        return ["الحزام 2 · الذهب الكوني", "#140D04", "#2A1A06", "#FDE047", "#B45309", 8, 5]
    if s == 3:
        return ["الحزام 3 · الزمرد المداري", "#031410", "#082B22", "#34D399", "#047857", 10, 5]
    if s == 4:
        return ["الحزام 4 · الياقوت المشتعل", "#19050F", "#330B1D", "#FB7185", "#BE123C", 12, 6]
    return ["الحزام 5 · الألماس السديمي", "#0F0520", "#220B44", "#E879F9", "#7E22CE", 14, 7]

spawnRocks(s: int, seed: int) -> List:
    # [x, y, vx, vy, radius, sizeTier(2=giant, 1=medium), rot]
    meta = beltMeta(s)
    cnt = meta[6]
    var out = []
    var i = 0
    while i < cnt:
        ang = (i * 6.28318 / cnt) + seed * 0.4
        rx = math.cos(ang) * 4.1
        ry = math.sin(ang) * 4.1
        spd = 0.85 + s * 0.16 + (i % 2) * 0.25
        out.add([rx, ry, math.cos(ang + 1.9) * spd, math.sin(ang + 1.9) * spd, 0.95, 2, i * 0.8])
        i = i + 1
    return out

clk = viz.animate(fps: 60)
ptr = viz.pointer()
pulseClicks = viz.button("am_pulse", label: "⚡ موجة التعدين المغناطيسية")
nextClicks = viz.button("am_next", label: "⏭️ الحزام التالي")
resetClicks = viz.button("am_reset", label: "🔄 رحلة جديدة")

var lastPulse = viz.state("lastPulse", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var gemsGot = viz.state("gemsGot", 0)
var hp = viz.state("hp", 5)
var px = viz.state("px", 0.0)
var py = viz.state("py", 0.0)
var pvx = viz.state("pvx", 0.0)
var pvy = viz.state("pvy", 0.0)
var ang = viz.state("ang", 1.57)
var fireCd = viz.state("fireCd", 0.0)
var invul = viz.state("invul", 0.0)
var rocks = viz.state("rocks", spawnRocks(1, 1))
var bolts = viz.state("bolts", [])
var gems = viz.state("gems", [])
var rings = viz.state("rings", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    gemsGot = 0
    hp = 5
    px = 0.0
    py = 0.0
    pvx = 0.0
    pvy = 0.0
    ang = 1.57
    invul = 1.0
    rocks = spawnRocks(1, 1)
    bolts = []
    gems = []
    rings = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    gemsGot = 0
    hp = 5
    px = 0.0
    py = 0.0
    pvx = 0.0
    pvy = 0.0
    invul = 1.2
    rocks = spawnRocks(stage, stage + 2)
    bolts = []
    gems = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = beltMeta(stage)
gemLight = meta[3]
gemDark = meta[4]
targetGems = meta[5]

# Magnetic Mining Pulse pulls all gems + blasts nearby rocks
if pulseClicks > lastPulse and not gameOver and not victory:
    lastPulse = pulseClicks
    rings.add([px, py, 0.5, gemLight])
    var gi = 0
    while gi < gems.length:
        g = gems[gi]
        g[2] = (px - g[0]) * 2.8
        g[3] = (py - g[1]) * 2.8
        gi = gi + 1
    audio.sfx("boost", volume: 0.75)

if not gameOver and not victory:
    if invul > 0.0:
        invul = invul - dt

    # 360° thruster flight toward finger
    if ptr.down or ptr.taps > 0:
        dx = ptr.x - px
        dy = ptr.y - py
        d = math.sqrt(dx * dx + dy * dy)
        if d > 0.2:
            ang = math.atan2(dy, dx)
            if ptr.down and d > 0.55:
                pvx = pvx + (dx / d) * 8.5 * dt
                pvy = pvy + (dy / d) * 8.5 * dt
    # Damping & wrap-around
    pvx = pvx * 0.94
    pvy = pvy * 0.94
    px = px + pvx * dt
    py = py + pvy * dt
    if px > 5.7:
        px = -5.6
    if px < -5.7:
        px = 5.6
    if py > 5.7:
        py = -5.6
    if py < -5.7:
        py = 5.6

    # Auto-fire mining laser along 360° heading
    fireCd = fireCd - dt
    if fireCd <= 0.0:
        fireCd = 0.20
        bx0 = px + math.cos(ang) * 0.65
        by0 = py + math.sin(ang) * 0.65
        bolts.add([bx0, by0, math.cos(ang) * 12.0, math.sin(ang) * 12.0, 0.75])
        audio.sfx("laser", volume: 0.24, pitch: 1.35)

    # Update bolts & split asteroids
    var nextBolts = []
    var newRocks = []
    var bi = 0
    while bi < bolts.length:
        b = bolts[bi]
        bx = b[0] + b[2] * dt
        by = b[1] + b[3] * dt
        life = b[4] - dt
        var alive = life > 0.0
        if alive:
            var ri = 0
            while ri < rocks.length:
                rk = rocks[ri]
                if rk[5] > 0:
                    rdx = bx - rk[0]
                    rdy = by - rk[1]
                    rr = rk[4] + 0.15
                    if rdx * rdx + rdy * rdy < rr * rr:
                        alive = false
                        score = score + 100
                        rings.add([rk[0], rk[1], 0.28, gemLight])
                        audio.sfx("explosion", volume: 0.5, pitch: 1.2)
                        if rk[5] == 2:
                            # Split giant asteroid into 2 medium asteroids!
                            newRocks.add([rk[0] + 0.3, rk[1] + 0.2, rk[2] + 0.8, rk[3] - 0.6, 0.56, 1, rk[6]])
                            newRocks.add([rk[0] - 0.3, rk[1] - 0.2, -rk[2] - 0.7, rk[3] + 0.7, 0.56, 1, rk[6] + 1.0])
                        else:
                            # Drop 2 radiant crystal gems!
                            gems.add([rk[0] + 0.2, rk[1], 0.5, 0.4])
                            gems.add([rk[0] - 0.2, rk[1], -0.5, -0.4])
                        rk[5] = 0
                        break
                ri = ri + 1
        if alive:
            nextBolts.add([bx, by, b[2], b[3], life])
        bi = bi + 1
    bolts = nextBolts

    # Update asteroids
    var nextRocks = []
    var ri2 = 0
    while ri2 < rocks.length:
        rk = rocks[ri2]
        if rk[5] > 0:
            var rx = rk[0] + rk[2] * dt
            var ry = rk[1] + rk[3] * dt
            if rx > 5.9:
                rx = -5.8
            if rx < -5.9:
                rx = 5.8
            if ry > 5.9:
                ry = -5.8
            if ry < -5.9:
                ry = 5.8
            if invul <= 0.0:
                cdx = rx - px
                cdy = ry - py
                hitD = rk[4] + 0.42
                if cdx * cdx + cdy * cdy < hitD * hitD:
                    hp = hp - 1
                    invul = 1.2
                    rings.add([px, py, 0.4, "#FB7185"])
                    audio.sfx("crash", volume: 0.75)
            nextRocks.add([rx, ry, rk[2], rk[3], rk[4], rk[5], rk[6] + dt * 1.1])
        ri2 = ri2 + 1
    var ni = 0
    while ni < newRocks.length:
        nextRocks.add(newRocks[ni])
        ni = ni + 1
    rocks = nextRocks

    # Update crystal gems with magnetic pickup
    var nextGems = []
    var gi2 = 0
    while gi2 < gems.length:
        g = gems[gi2]
        var gx = g[0] + g[2] * dt
        var gy = g[1] + g[3] * dt
        var gvx = g[2] * 0.96
        var gvy = g[3] * 0.96
        mdx = px - gx
        mdy = py - gy
        md2 = mdx * mdx + mdy * mdy
        if md2 < 4.5 and md2 > 0.01:
            md = math.sqrt(md2)
            gvx = gvx + (mdx / md) * 6.5 * dt
            gvy = gvy + (mdy / md) * 6.5 * dt
        if md2 < 0.75:
            gemsGot = gemsGot + 1
            score = score + 180
            rings.add([gx, gy, 0.2, "#FDE047"])
            audio.sfx("coin", volume: 0.7, pitch: 1.15)
        else:
            nextGems.add([gx, gy, gvx, gvy])
        gi2 = gi2 + 1
    gems = nextGems

    # Respawn belt rocks if running low before gem quota met
    if rocks.length == 0 and gems.length == 0 and gemsGot < targetGems:
        rocks = spawnRocks(stage, clk.frame)

    # Stage clear check
    if gemsGot >= targetGems:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            gemsGot = 0
            hp = if hp < 5: hp + 1 else: 5
            invul = 1.4
            rocks = spawnRocks(stage, stage * 3)
            gems = []
            bolts = []
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.9)

# Update FX rings
var nextRg = []
var rgi = 0
while rgi < rings.length:
    rg = rings[rgi]
    nr = rg[2] + dt * 4.5
    if nr < 1.8:
        nextRg.add([rg[0], rg[1], nr, rg[3]])
    rgi = rgi + 1
rings = nextRg

viz.setState("lastPulse", lastPulse)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("gemsGot", gemsGot)
viz.setState("hp", hp)
viz.setState("px", px)
viz.setState("py", py)
viz.setState("pvx", pvx)
viz.setState("pvy", pvy)
viz.setState("ang", ang)
viz.setState("fireCd", fireCd)
viz.setState("invul", invul)
viz.setState("rocks", rocks)
viz.setState("bolts", bolts)
viz.setState("gems", gems)
viz.setState("rings", rings)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "☄️ صائد الكويكبات العملاقة — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.8, 5.8], touch: true)
scene.rect("sky", 0.0, 0.0, 11.5, 11.5, radius: 0.25, fillGradient: [meta[1], meta[2], "#020617"], stroke: gemLight + "66", strokeWidth: 1.6)

# Starfield
var st = 0
while st < 20:
    sx = ((st * 43.1 + stage * 17.0) % 10.8) - 5.4
    sy = ((st * 29.7 + stage * 11.0) % 10.8) - 5.4
    scene.circle("st_{st}", [sx, sy], 0.05, stroke: "#00000000", fill: "#CBD5E199")
    st = st + 1

# Faceted crystal asteroids
var ri3 = 0
while ri3 < rocks.length:
    rk = rocks[ri3]
    rx = rk[0]
    ry = rk[1]
    rr = rk[4]
    rot = rk[6]
    var pts = []
    var k = 0
    while k < 7:
        ka = rot + k * 0.8976
        kr = if k % 2 == 0: rr else: rr * 0.74
        pts.add([rx + math.cos(ka) * kr, ry + math.sin(ka) * kr])
        k = k + 1
    scene.polygon("rk_{ri3}", pts, stroke: "#94A3B8", fillGradient: ["#475569", "#1E293B"], strokeWidth: 2.0, dropShadow: true, closed: true)
    scene.circle("rkc_{ri3}", [rx, ry], rr * 0.34, stroke: gemLight, fillGradient: ["#FFFFFF", gemLight, gemDark], glow: true)
    ri3 = ri3 + 1

# Radiant collectible crystal gems
var gi3 = 0
while gi3 < gems.length:
    g = gems[gi3]
    scene.circle("gm_{gi3}", [g[0], g[1]], 0.24, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", gemLight, gemDark], glow: true, dropShadow: true)
    gi3 = gi3 + 1

# 360° rotated thruster mining ship
ca = math.cos(ang)
sa = math.sin(ang)
noseX = px + ca * 0.68
noseY = py + sa * 0.68
leftX = px - ca * 0.48 - sa * 0.44
leftY = py - sa * 0.48 + ca * 0.44
rightX = px - ca * 0.48 + sa * 0.44
rightY = py - sa * 0.48 - ca * 0.44
tailX = px - ca * 0.28
tailY = py - sa * 0.28
if ptr.down:
    flLen = 0.85 + 0.25 * math.sin(clk.time * 36.0)
    scene.curve("thr", [[tailX, tailY], [px - ca * flLen, py - sa * flLen]], gradient: ["#FFFFFF", "#FBBF24", "#F97316"], strokeWidth: 4.5, glow: true)
shipStroke = if invul > 0.0: "#FDE047" else: "#38BDF8"
scene.polygon("ship", [[noseX, noseY], [leftX, leftY], [tailX, tailY], [rightX, rightY]], stroke: shipStroke, fillGradient: ["#1E3A5F", "#0F172A"], strokeWidth: 2.2, glow: true, dropShadow: true, closed: true)
scene.circle("ship_c", [px + ca * 0.1, py + sa * 0.1], 0.16, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0284C7"], glow: true)

# Mining laser bolts
var bi3 = 0
while bi3 < bolts.length:
    b = bolts[bi3]
    scene.curve("blt_{bi3}", [[b[0] - b[2] * 0.03, b[1] - b[3] * 0.03], [b[0], b[1]]], gradient: [gemLight, "#FFFFFF"], strokeWidth: 3.0, glow: true, showHead: true)
    bi3 = bi3 + 1

# Rings
var rgi2 = 0
while rgi2 < rings.length:
    rg = rings[rgi2]
    scene.circle("rg_{rgi2}", [rg[0], rg[1]], rg[2], stroke: rg[3], strokeWidth: 2.4, glow: true)
    rgi2 = rgi2 + 1

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.2, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 أتممت تعدين جميع الأحزمة الخمسة! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "💥 تحطمت سفينة التعدين — اضغط رحلة جديدة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("am_h", [0.0, -5.35], "اسحب في أي اتجاه 360° للتحليق وتفتيت الكويكبات العملاقة وجمع البلورات المضيئة!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الحزام", "{stage}/5", color: gemLight)
scene.readout("البلورات", "{gemsGot}/{targetGems} 💎", color: "#FDE047")
scene.readout("الدرع", "{hp}/5 🛡️", color: "#38BDF8")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 4. PHOTON INVADERS — 5 Formation Stages, Plasma Shields & Diving UFOs
// ============================================================================

QudsWorkspace buildPhotonInvadersWorkspace() => QudsWorkspace(
      name: 'game_photon_invaders',
      packageName: 'game_photon_invaders',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_photon_invaders",
  "titleAr": "غزاة الفوتون",
  "titleEn": "Photon Invaders",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "wave": "أسطول الطليعة الأزرق", "rows": 3, "cols": 5},
    {"id": 2, "wave": "تشكيل الماس الذهبي", "rows": 3, "cols": 6},
    {"id": 3, "wave": "جناح الصقر الزمردي", "rows": 4, "cols": 5},
    {"id": 4, "wave": "الحصار القرمزي", "rows": 4, "cols": 6},
    {"id": 5, "wave": "أسطول الإمبراطور الفوتوني", "rows": 4, "cols": 6}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

waveMeta(s: int) -> List:
    # [title, bg1, bg2, accent, invDark, speed]
    if s == 1:
        return ["المرحلة 1 · أسطول الطليعة الأزرق", "#040A1A", "#0C1D3A", "#38BDF8", "#0369A1", 1.1]
    if s == 2:
        return ["المرحلة 2 · تشكيل الماس الذهبي", "#150D04", "#2B1907", "#FBBF24", "#B45309", 1.35]
    if s == 3:
        return ["المرحلة 3 · جناح الصقر الزمردي", "#031411", "#072D24", "#34D399", "#047857", 1.55]
    if s == 4:
        return ["المرحلة 4 · الحصار القرمزي", "#180510", "#330B20", "#FB7185", "#BE123C", 1.8]
    return ["المرحلة 5 · أسطول الإمبراطور الفوتوني", "#0E0520", "#220A48", "#C084FC", "#6D28D9", 2.05]

spawnInvaders(s: int) -> List:
    # [x, y, hp, tier]
    rows = if s >= 3: 4 else: 3
    cols = if s == 1 or s == 3: 5 else: 6
    var out = []
    var r = 0
    while r < rows:
        var c = 0
        while c < cols:
            ix = -((cols - 1) * 0.72) + c * 1.44
            iy = 4.6 - r * 1.02
            tier = rows - r
            ihp = if s == 5 and r == 0: 2 else: 1
            out.add([ix, iy, ihp, tier])
            c = c + 1
        r = r + 1
    return out

spawnShields() -> List:
    # [cx, cy, hp, maxHp]
    return [[-3.1, -3.15, 6, 6], [0.0, -3.15, 6, 6], [3.1, -3.15, 6, 6]]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
overClicks = viz.button("pi_over", label: "⚡ شعاع الليزر الثلاثي")
nextClicks = viz.button("pi_next", label: "⏭️ الموجة التالية")
resetClicks = viz.button("pi_reset", label: "🔄 بداية جديدة")

var lastOver = viz.state("lastOver", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 4)
var px = viz.state("px", 0.0)
var dir = viz.state("dir", 1.0)
var fireCd = viz.state("fireCd", 0.0)
var overTimer = viz.state("overTimer", 0.0)
var ufoX = viz.state("ufoX", -7.5)
var ufoY = viz.state("ufoY", 5.55)
var ufoActive = viz.state("ufoActive", false)
var invs = viz.state("invs", spawnInvaders(1))
var shields = viz.state("shields", spawnShields())
var pShots = viz.state("pShots", [])
var eShots = viz.state("eShots", [])
var fx = viz.state("fx", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    hp = 4
    px = 0.0
    dir = 1.0
    overTimer = 0.0
    ufoActive = false
    invs = spawnInvaders(1)
    shields = spawnShields()
    pShots = []
    eShots = []
    fx = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hp = 4
    dir = 1.0
    ufoActive = false
    invs = spawnInvaders(stage)
    shields = spawnShields()
    pShots = []
    eShots = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

if overClicks > lastOver and not gameOver and not victory:
    lastOver = overClicks
    overTimer = 3.2
    audio.sfx("boost", volume: 0.75)

meta = waveMeta(stage)
acc = meta[3]
invDark = meta[4]

if not gameOver and not victory:
    if overTimer > 0.0:
        overTimer = overTimer - dt

    # Touch horizontal glide
    if ptr.down or ptr.taps > 0:
        var tx = ptr.x
        if tx < -4.8:
            tx = -4.8
        if tx > 4.8:
            tx = 4.8
        px = px + (tx - px) * 0.30

    # Auto-fire photon cannon
    fireCd = fireCd - dt
    if fireCd <= 0.0:
        fireCd = if overTimer > 0.0: 0.16 else: 0.24
        pShots.add([px, -4.35, 0.0, 13.5])
        if overTimer > 0.0:
            pShots.add([px - 0.35, -4.5, -1.8, 12.8])
            pShots.add([px + 0.35, -4.5, 1.8, 12.8])
        audio.sfx("laser", volume: 0.24, pitch: 1.25)

    # Diving golden UFO periodically
    if not ufoActive and clk.frame % 260 == 120:
        ufoActive = true
        ufoX = -6.0
        ufoY = 5.45
    if ufoActive:
        ufoX = ufoX + (2.8 + stage * 0.3) * dt
        ufoY = 5.2 + math.sin(clk.time * 4.0) * 0.42
        if clk.frame % 48 == 0:
            eShots.add([ufoX, ufoY - 0.35, (px - ufoX) * 0.35, -5.2])
        if ufoX > 6.2:
            ufoActive = false

    # Move invader formation
    var hitEdge = false
    spd = meta[5] + (24 - invs.length) * 0.055
    var ii = 0
    while ii < invs.length:
        inv = invs[ii]
        inv[0] = inv[0] + dir * spd * dt
        if inv[0] > 4.95 or inv[0] < -4.95:
            hitEdge = true
        ii = ii + 1
    if hitEdge:
        dir = -dir
        var ij = 0
        while ij < invs.length:
            invs[ij][1] = invs[ij][1] - 0.36
            if invs[ij][1] < -3.7:
                gameOver = true
                audio.sfx("crash", volume: 0.85)
            ij = ij + 1

    # Enemy laser barrage
    eRate = if 44 - stage * 5 > 18: 44 - stage * 5 else: 18
    if invs.length > 0 and clk.frame % eRate == 0:
        shooter = invs[clk.frame % invs.length]
        eShots.add([shooter[0], shooter[1] - 0.45, 0.0, -4.8 - stage * 0.35])
        audio.sfx("laser", volume: 0.28, pitch: 0.72)

    # Update player shots
    var nextP = []
    var pi = 0
    while pi < pShots.length:
        ps = pShots[pi]
        sx = ps[0] + ps[2] * dt
        sy = ps[1] + ps[3] * dt
        var alive = sy < 6.4 and sx > -5.7 and sx < 5.7
        # Check UFO hit
        if alive and ufoActive:
            if (sx - ufoX).abs() < 0.85 and (sy - ufoY).abs() < 0.48:
                ufoActive = false
                alive = false
                score = score + 500
                fx.add([ufoX, ufoY, 0.42, "#FDE047"])
                audio.sfx("levelup", volume: 0.7)
        # Check invaders
        if alive:
            var ik = 0
            while ik < invs.length:
                inv = invs[ik]
                if inv[2] > 0:
                    if (sx - inv[0]).abs() < 0.52 and (sy - inv[1]).abs() < 0.42:
                        inv[2] = inv[2] - 1
                        alive = false
                        score = score + 110
                        fx.add([inv[0], inv[1], 0.25, acc])
                        audio.sfx("explosion", volume: 0.45, pitch: 1.3)
                        break
                ik = ik + 1
        if alive:
            nextP.add([sx, sy, ps[2], ps[3]])
        pi = pi + 1
    pShots = nextP

    # Filter living invaders
    var nextInv = []
    var il = 0
    while il < invs.length:
        if invs[il][2] > 0:
            nextInv.add(invs[il])
        il = il + 1
    invs = nextInv

    # Update enemy shots vs plasma shields & player
    var nextE = []
    var ei = 0
    while ei < eShots.length:
        es = eShots[ei]
        ex = es[0] + es[2] * dt
        ey = es[1] + es[3] * dt
        var keep = ey > -6.1
        if keep:
            var shi = 0
            while shi < shields.length:
                sh = shields[shi]
                if sh[2] > 0 and (ex - sh[0]).abs() < 0.92 and (ey - sh[1]).abs() < 0.34:
                    sh[2] = sh[2] - 1
                    keep = false
                    fx.add([ex, ey, 0.22, "#38BDF8"])
                    audio.sfx("brick", volume: 0.4)
                    break
                shi = shi + 1
        if keep:
            if (ex - px).abs() < 0.65 and (ey - (-4.85)).abs() < 0.45:
                hp = hp - 1
                keep = false
                fx.add([px, -4.85, 0.36, "#FB7185"])
                audio.sfx("crash", volume: 0.75)
        if keep:
            nextE.add([ex, ey, es[2], es[3]])
        ei = ei + 1
    eShots = nextE

    if invs.length == 0:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            hp = if hp < 4: hp + 1 else: 4
            dir = 1.0
            invs = spawnInvaders(stage)
            shields = spawnShields()
            eShots = []
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.9)

# Update explosion FX
var nextFx = []
var fi = 0
while fi < fx.length:
    f = fx[fi]
    nr = f[2] + dt * 3.8
    if nr < 1.25:
        nextFx.add([f[0], f[1], nr, f[3]])
    fi = fi + 1
fx = nextFx

viz.setState("lastOver", lastOver)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("px", px)
viz.setState("dir", dir)
viz.setState("fireCd", fireCd)
viz.setState("overTimer", overTimer)
viz.setState("ufoX", ufoX)
viz.setState("ufoY", ufoY)
viz.setState("ufoActive", ufoActive)
viz.setState("invs", invs)
viz.setState("shields", shields)
viz.setState("pShots", pShots)
viz.setState("eShots", eShots)
viz.setState("fx", fx)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "👾 غزاة الفوتون — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -6.2, 6.4], touch: true)
scene.rect("sky", 0.0, 0.1, 11.5, 12.4, radius: 0.24, fillGradient: [meta[1], meta[2], "#020617"], stroke: acc + "55", strokeWidth: 1.6)

# Horizon synthwave rail & stars
scene.segment("rail", [-5.4, -4.95], [5.4, -4.95], color: acc + "55", strokeWidth: 2.0)
var st = 0
while st < 16:
    sx = ((st * 39.7 + stage * 11.0) % 10.6) - 5.3
    sy = ((st * 27.1 + stage * 7.0) % 11.2) - 5.2
    scene.circle("st_{st}", [sx, sy], 0.05, stroke: "#00000000", fill: "#CBD5E188")
    st = st + 1

# Diving golden UFO
if ufoActive:
    scene.polygon("ufo_b", [[ufoX - 0.85, ufoY], [ufoX - 0.4, ufoY + 0.34], [ufoX + 0.4, ufoY + 0.34], [ufoX + 0.85, ufoY], [ufoX + 0.45, ufoY - 0.24], [ufoX - 0.45, ufoY - 0.24]], stroke: "#FDE047", fillGradient: ["#F59E0B", "#78350F"], strokeWidth: 2.0, glow: true, dropShadow: true, closed: true)
    scene.circle("ufo_d", [ufoX, ufoY + 0.14], 0.24, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#38BDF8", "#0369A1"], glow: true)

# Glowing Plasma Shields
var shi2 = 0
while shi2 < shields.length:
    sh = shields[shi2]
    if sh[2] > 0:
        wSh = 0.6 + (sh[2] * 1.15 / sh[3])
        scene.rect("sh_{shi2}", sh[0], sh[1], wSh, 0.52, radius: 0.18, fillGradient: ["#38BDF888", "#0284C755"], stroke: "#7DD3FC", strokeWidth: 2.0, glow: true, dropShadow: true)
    shi2 = shi2 + 1

# Photon Invaders Formation
var ii2 = 0
while ii2 < invs.length:
    inv = invs[ii2]
    ix = inv[0]
    iy = inv[1]
    bob = math.sin(clk.time * 5.0 + ii2 * 0.7) * 0.08
    iStroke = if inv[3] >= 3: "#FDE047" else: acc
    scene.polygon("in_{ii2}", [[ix, iy + 0.36 + bob], [ix + 0.48, iy + 0.08 + bob], [ix + 0.34, iy - 0.32 + bob], [ix, iy - 0.14 + bob], [ix - 0.34, iy - 0.32 + bob], [ix - 0.48, iy + 0.08 + bob]], stroke: iStroke, fillGradient: [acc, invDark], strokeWidth: 1.8, glow: true, dropShadow: true, closed: true)
    scene.circle("inc_{ii2}", [ix, iy + 0.04 + bob], 0.15, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", iStroke, invDark], glow: true)
    ii2 = ii2 + 1

# Player Photon Cannon
pCol = if overTimer > 0.0: "#FDE047" else: "#38BDF8"
scene.polygon("cannon", [[px, -4.25], [px + 0.22, -4.65], [px + 0.78, -4.85], [px + 0.65, -5.22], [px - 0.65, -5.22], [px - 0.78, -4.85], [px - 0.22, -4.65]], stroke: pCol, fillGradient: ["#1E3A5F", "#0F172A"], strokeWidth: 2.2, glow: true, dropShadow: true, closed: true)
scene.circle("cannon_c", [px, -4.85], 0.2, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", pCol, "#0284C7"], glow: true)

# Shots & Explosions
var pi2 = 0
while pi2 < pShots.length:
    ps = pShots[pi2]
    scene.curve("ps_{pi2}", [[ps[0], ps[1] - 0.38], [ps[0], ps[1] + 0.2]], gradient: [pCol, "#FFFFFF"], strokeWidth: 3.2, glow: true, showHead: true)
    pi2 = pi2 + 1

var ei2 = 0
while ei2 < eShots.length:
    es = eShots[ei2]
    scene.curve("es_{ei2}", [[es[0], es[1] + 0.34], [es[0], es[1] - 0.18]], gradient: ["#FB7185", "#FDE047"], strokeWidth: 3.2, glow: true, showHead: true)
    ei2 = ei2 + 1

var fi2 = 0
while fi2 < fx.length:
    f = fx[fi2]
    scene.circle("fx_{fi2}", [f[0], f[1]], f[2], stroke: f[3], strokeWidth: 2.2, glow: true)
    fi2 = fi2 + 1

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 صددت غزو الفوتون بالكامل! النقاط: {score}", color: "#FDE047", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "💥 اخترق الغزاة الدفاعات — اضغط بداية جديدة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("pi_h", [0.0, -5.78], "اسحب يميناً ويساراً لتحريك المدفع الفوتوني واحتمِ خلف دروع البلازما!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الموجة", "{stage}/5", color: acc)
scene.readout("الغزاة", invs.length, color: "#FDE047")
scene.readout("الأرواح", "{hp}/4 ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 5. MISSILE SHIELD COMMAND — Tap Sky to Detonate EMP Domes Protecting 4 Cities
// ============================================================================

QudsWorkspace buildMissileShieldCmdWorkspace() => QudsWorkspace(
      name: 'game_missile_shield_cmd',
      packageName: 'game_missile_shield_cmd',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_missile_shield_cmd",
  "titleAr": "درع الدفاع الجوي",
  "titleEn": "Missile Shield Command",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "wave": "الموجة 1 · إنذار الشفق", "quota": 8},
    {"id": 2, "wave": "الموجة 2 · وابل الشهب", "quota": 11},
    {"id": 3, "wave": "الموجة 3 · عاصفة البلازما", "quota": 14},
    {"id": 4, "wave": "الموجة 4 · الصواريخ السريعة", "quota": 17},
    {"id": 5, "wave": "الموجة 5 · الدفاع الأسطوري", "quota": 20}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

defMeta(s: int) -> List:
    # [title, skyTop, skyBot, accent, quota, spawnMod, mSpeed]
    if s == 1:
        return ["الموجة 1 · إنذار الشفق", "#040A1E", "#12224A", "#38BDF8", 8, 56, 1.55]
    if s == 2:
        return ["الموجة 2 · وابل الشهب", "#12081E", "#2C1242", "#C084FC", 11, 48, 1.85]
    if s == 3:
        return ["الموجة 3 · عاصفة البلازما", "#041614", "#0C342C", "#34D399", 14, 42, 2.1]
    if s == 4:
        return ["الموجة 4 · الصواريخ السريعة", "#1B0907", "#3A150E", "#FB923C", 17, 36, 2.38]
    return ["الموجة 5 · الدفاع الأسطوري", "#1B0410", "#3D0A24", "#FB7185", 20, 31, 2.65]

initCities() -> List:
    # [cx, alive(1/0)]
    return [[-3.9, 1], [-1.5, 1], [1.5, 1], [3.9, 1]]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
empClicks = viz.button("ms_emp", label: "🛡️ قبة EMP شاملة")
nextClicks = viz.button("ms_next", label: "⏭️ الموجة التالية")
resetClicks = viz.button("ms_reset", label: "🔄 دفاع جديد")

var lastEmp = viz.state("lastEmp", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var wasDown = viz.state("wasDown", false)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var intercepted = viz.state("intercepted", 0)
var spawned = viz.state("spawned", 0)
var empCooldown = viz.state("empCooldown", 0.0)
var cities = viz.state("cities", initCities())
var missiles = viz.state("missiles", [])
var domes = viz.state("domes", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    intercepted = 0
    spawned = 0
    empCooldown = 0.0
    cities = initCities()
    missiles = []
    domes = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    intercepted = 0
    spawned = 0
    cities = initCities()
    missiles = []
    domes = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = defMeta(stage)
acc = meta[3]
quota = meta[4]

if empClicks > lastEmp and empCooldown <= 0.0 and not gameOver and not victory:
    lastEmp = empClicks
    empCooldown = 6.0
    domes.add([0.0, 0.5, 0.5, 4.6, 1])
    audio.sfx("boost", volume: 0.85)

if not gameOver and not victory:
    if empCooldown > 0.0:
        empCooldown = empCooldown - dt

    # Tap anywhere in sky to detonate glowing EMP dome!
    var fired = false
    var fx = 0.0
    var fy = 0.0
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
        fx = ptr.tapX
        fy = ptr.tapY
        fired = true
    else if ptr.down and not wasDown:
        fx = ptr.x
        fy = ptr.y
        fired = true
    wasDown = ptr.down

    if fired:
        if fy < -3.6:
            fy = -3.6
        # dome: [cx, cy, radius, maxRadius, growing(1/0)]
        domes.add([fx, fy, 0.25, 1.85, 1])
        audio.sfx("laser", volume: 0.5, pitch: 1.3)

    # Spawn incoming ballistic missiles toward standing cities
    if spawned < quota and clk.frame % meta[5] == 10:
        spawned = spawned + 1
        sx = -4.8 + ((spawned * 37 + stage * 19) % 96) * 0.1
        sy = 5.9
        # Pick a living city target
        var tCity = cities[spawned % 4]
        var ci = 0
        while ci < 4:
            if cities[(spawned + ci) % 4][1] == 1:
                tCity = cities[(spawned + ci) % 4]
                break
            ci = ci + 1
        tx = tCity[0]
        ty = -4.6
        dx = tx - sx
        dy = ty - sy
        dist = math.sqrt(dx * dx + dy * dy)
        spd = meta[6]
        # missile: [x, y, vx, vy, startX, startY]
        missiles.add([sx, sy, (dx / dist) * spd, (dy / dist) * spd, sx, sy])

    # Update expanding & fading EMP domes
    var nextDomes = []
    var di = 0
    while di < domes.length:
        dm = domes[di]
        var r = dm[2]
        var grow = dm[4]
        if grow == 1:
            r = r + dt * 4.2
            if r >= dm[3]:
                grow = 0
        else:
            r = r - dt * 2.6
        if r > 0.12:
            nextDomes.add([dm[0], dm[1], r, dm[3], grow])
        di = di + 1
    domes = nextDomes

    # Update incoming missiles
    var nextM = []
    var mi = 0
    while mi < missiles.length:
        ms = missiles[mi]
        mx = ms[0] + ms[2] * dt
        my = ms[1] + ms[3] * dt
        var alive = true
        # Check EMP dome interception
        var dk = 0
        while dk < domes.length:
            dm = domes[dk]
            ddx = mx - dm[0]
            ddy = my - dm[1]
            if ddx * ddx + ddy * ddy <= dm[2] * dm[2]:
                alive = false
                intercepted = intercepted + 1
                score = score + 150
                domes.add([mx, my, 0.25, 1.15, 1])
                audio.sfx("explosion", volume: 0.55, pitch: 1.25)
                break
            dk = dk + 1
        # Check city impact
        if alive and my <= -4.45:
            alive = false
            var ck = 0
            while ck < 4:
                if cities[ck][1] == 1 and (mx - cities[ck][0]).abs() < 1.15:
                    cities[ck][1] = 0
                    audio.sfx("crash", volume: 0.85)
                ck = ck + 1
            domes.add([mx, -4.45, 0.3, 1.2, 1])
        if alive:
            nextM.add([mx, my, ms[2], ms[3], ms[4], ms[5]])
        mi = mi + 1
    missiles = nextM

    # Count standing cities
    var standing = 0
    var cl = 0
    while cl < 4:
        standing = standing + cities[cl][1]
        cl = cl + 1

    if standing <= 0:
        gameOver = true
        audio.sfx("alarm", volume: 0.85)
    else if spawned >= quota and missiles.length == 0:
        score = score + standing * 200
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            intercepted = 0
            spawned = 0
            missiles = []
            audio.sfx("levelup", volume: 0.85)

var standingNow = 0
var cm = 0
while cm < 4:
    standingNow = standingNow + cities[cm][1]
    cm = cm + 1

viz.setState("lastEmp", lastEmp)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("wasDown", wasDown)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("intercepted", intercepted)
viz.setState("spawned", spawned)
viz.setState("empCooldown", empCooldown)
viz.setState("cities", cities)
viz.setState("missiles", missiles)
viz.setState("domes", domes)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🛡️ درع الدفاع الجوي — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.8, 6.2], touch: true)
scene.rect("sky", 0.0, 0.2, 11.5, 11.8, radius: 0.22, fillGradient: [meta[1], meta[2], "#071326"], stroke: acc + "55", strokeWidth: 1.6)

# Radar sweep arcs & stars
scene.arc("rad1", [0.0, -4.8], 3.8, 0.2, 2.94, color: acc + "2A")
scene.arc("rad2", [0.0, -4.8], 6.4, 0.2, 2.94, color: acc + "1E")
var st = 0
while st < 16:
    sx = ((st * 41.3 + stage * 13.0) % 10.6) - 5.3
    sy = ((st * 19.7) % 7.8) - 1.8
    scene.circle("st_{st}", [sx, sy], 0.05, stroke: "#00000000", fill: "#F8FAFC99")
    st = st + 1

# Glowing ground ridge
scene.rect("ground", 0.0, -5.1, 11.5, 1.3, radius: 0.12, fillGradient: ["#1E293B", "#0F172A"], stroke: acc, strokeWidth: 1.8, glow: true)

# Central EMP Launcher Turret
scene.polygon("base", [[-0.55, -4.5], [0.55, -4.5], [0.32, -3.95], [-0.32, -3.95]], stroke: "#38BDF8", fillGradient: ["#0284C7", "#0F172A"], strokeWidth: 2.0, glow: true, dropShadow: true, closed: true)
scene.circle("base_core", [0.0, -4.18], 0.18, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#38BDF8", "#0369A1"], glow: true)

# 4 Golden-Domed Futuristic Cities
var ci2 = 0
while ci2 < 4:
    ct = cities[ci2]
    cx = ct[0]
    if ct[1] == 1:
        scene.rect("ctL_{ci2}", cx - 0.42, -4.15, 0.34, 0.72, radius: 0.06, fillGradient: ["#334155", "#0F172A"], stroke: "#FBBF24", strokeWidth: 1.4, dropShadow: true)
        scene.rect("ctR_{ci2}", cx + 0.42, -4.22, 0.34, 0.58, radius: 0.06, fillGradient: ["#334155", "#0F172A"], stroke: "#FBBF24", strokeWidth: 1.4, dropShadow: true)
        scene.circle("ctD_{ci2}", [cx, -4.12], 0.44, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#FDE047", "#B45309"], glow: true, dropShadow: true)
    else:
        scene.polygon("ctX_{ci2}", [[cx - 0.5, -4.5], [cx - 0.15, -4.2], [cx + 0.2, -4.4], [cx + 0.5, -4.5]], stroke: "#FB7185", fill: "#450A0A", closed: true)
    ci2 = ci2 + 1

# Incoming ballistic missiles with glowing fiery trails
var mi2 = 0
while mi2 < missiles.length:
    ms = missiles[mi2]
    scene.curve("mt_{mi2}", [[ms[4], ms[5]], [ms[0], ms[1]]], gradient: ["#FB718544", "#F97316", "#FEF08A"], strokeWidth: 3.4, glow: true, showHead: true)
    scene.circle("mh_{mi2}", [ms[0], ms[1]], 0.18, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#FDE047", "#E11D48"], glow: true)
    mi2 = mi2 + 1

# Expanding glowing EMP Domes
var di2 = 0
while di2 < domes.length:
    dm = domes[di2]
    scene.circle("emp_{di2}", [dm[0], dm[1]], dm[2], stroke: "#7DD3FC", fillGradient: ["#FFFFFFCC", acc + "88", "#0284C722"], strokeWidth: 2.5, glow: true)
    di2 = di2 + 1

if victory:
    scene.rect("wbox", 0.0, 0.4, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.5], "🏆 أنقذت المدن الذهبية عبر الموجات الخمس! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.4, 9.2, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.5], "💥 سقطت المدن الأربع — اضغط دفاع جديد للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("ms_h", [0.0, -5.45], "انقر في أي نقطة في السماء لتفجير قبة EMP واعتراض الصواريخ قبل وصولها للمدن!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الموجة", "{stage}/5", color: acc)
scene.readout("المدن", "{standingNow}/4 🏛️", color: "#FDE047")
scene.readout("المعترضة", "{intercepted}/{quota}", color: "#38BDF8")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 6. HELICOPTER RESCUE — 5 Canyon/Storm Stages, Pick Up Astronauts & Helipad
// ============================================================================

QudsWorkspace buildHelicopterRescueWorkspace() => QudsWorkspace(
      name: 'game_helicopter_rescue',
      packageName: 'game_helicopter_rescue',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_helicopter_rescue",
  "titleAr": "مهمة الإنقاذ الجوي",
  "titleEn": "Helicopter Rescue",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "zone": "وادي الشفق", "astronauts": 2, "wind": 0.4},
    {"id": 2, "zone": "عاصفة الرمال الذهبية", "astronauts": 3, "wind": 0.8},
    {"id": 3, "zone": "أخدود الجليد", "astronauts": 3, "wind": -1.1},
    {"id": 4, "zone": "بركان الرماد", "astronauts": 4, "wind": 1.35},
    {"id": 5, "zone": "إعصار النجوم", "astronauts": 4, "wind": -1.6}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

canyonMeta(s: int) -> List:
    # [title, sky1, sky2, rock1, rock2, accent, wind]
    if s == 1:
        return ["المرحلة 1 · وادي الشفق", "#071426", "#162C4E", "#475569", "#1E293B", "#38BDF8", 0.35]
    if s == 2:
        return ["المرحلة 2 · عاصفة الرمال الذهبية", "#1F1206", "#42240A", "#92400E", "#451A03", "#FBBF24", 0.8]
    if s == 3:
        return ["المرحلة 3 · أخدود الجليد", "#041922", "#0E384A", "#0EA5E9", "#082F49", "#7DD3FC", -1.05]
    if s == 4:
        return ["المرحلة 4 · بركان الرماد", "#1C080A", "#3E1115", "#7F1D1D", "#2E090B", "#FB7185", 1.3]
    return ["المرحلة 5 · إعصار النجوم", "#100724", "#281154", "#6D28D9", "#1E1B4B", "#C084FC", -1.55]

canyonSpires(s: int) -> List:
    # [cx, cy, w, h]
    if s == 1:
        return [[-0.5, -1.6, 1.3, 3.6], [2.4, 2.2, 1.2, 3.2]]
    if s == 2:
        return [[-1.4, -1.4, 1.3, 3.8], [1.4, 1.8, 1.3, 3.6]]
    if s == 3:
        return [[-1.6, 2.0, 1.2, 3.6], [0.4, -1.5, 1.3, 3.9], [2.8, 1.8, 1.2, 3.4]]
    if s == 4:
        return [[-1.8, -1.3, 1.25, 4.0], [0.6, 2.1, 1.25, 3.8], [2.7, -1.6, 1.2, 3.6]]
    return [[-2.0, 2.2, 1.2, 3.6], [-0.2, -1.5, 1.25, 4.1], [1.9, 2.0, 1.2, 3.7], [3.5, -1.8, 1.1, 3.2]]

spawnAstronauts(s: int) -> List:
    # [x, y, state(0=waiting, 1=onboard, 2=rescued)]
    if s == 1:
        return [[1.4, -4.35, 0], [4.1, -4.35, 0]]
    if s == 2:
        return [[0.5, -4.35, 0], [2.6, -4.35, 0], [4.3, -4.35, 0]]
    if s == 3:
        return [[-0.8, -4.35, 0], [2.2, -4.35, 0], [4.2, -4.35, 0]]
    if s == 4:
        return [[-0.2, -4.35, 0], [1.5, -4.35, 0], [3.8, -4.35, 0], [4.6, -4.35, 0]]
    return [[-1.2, -4.35, 0], [1.1, -4.35, 0], [2.6, -4.35, 0], [4.4, -4.35, 0]]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
hoverClicks = viz.button("hr_boost", label: "💨 دفعة توازن المروحة")
nextClicks = viz.button("hr_next", label: "⏭️ الوادي التالي")
resetClicks = viz.button("hr_reset", label: "🔄 مهمة جديدة")

var lastHover = viz.state("lastHover", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 5)
var hx = viz.state("hx", -4.0)
var hy = viz.state("hy", -3.2)
var hvx = viz.state("hvx", 0.0)
var hvy = viz.state("hvy", 0.0)
var carrying = viz.state("carrying", 0)
var hitCd = viz.state("hitCd", 0.0)
var astros = viz.state("astros", spawnAstronauts(1))
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    hp = 5
    hx = -4.0
    hy = -3.2
    hvx = 0.0
    hvy = 0.0
    carrying = 0
    hitCd = 0.0
    astros = spawnAstronauts(1)
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hp = 5
    hx = -4.0
    hy = -3.2
    hvx = 0.0
    hvy = 0.0
    carrying = 0
    astros = spawnAstronauts(stage)
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = canyonMeta(stage)
spires = canyonSpires(stage)
acc = meta[5]
wind = meta[6]

if hoverClicks > lastHover and not gameOver and not victory:
    lastHover = hoverClicks
    hvy = hvy + 2.8
    hvx = hvx * 0.4
    audio.sfx("boost", volume: 0.65)

if not gameOver and not victory:
    if hitCd > 0.0:
        hitCd = hitCd - dt

    # Helicopter flight physics with touch piloting + gentle gravity + storm wind
    if ptr.down or ptr.taps > 0:
        dx = ptr.x - hx
        dy = ptr.y - hy
        hvx = hvx + dx * 4.8 * dt
        hvy = hvy + dy * 5.2 * dt
    hvx = (hvx + wind * 0.55 * dt) * 0.90
    hvy = (hvy - 1.15 * dt) * 0.90
    hx = hx + hvx * dt
    hy = hy + hvy * dt

    if hx < -5.0:
        hx = -5.0
        hvx = 0.0
    if hx > 5.0:
        hx = 5.0
        hvx = 0.0
    if hy > 4.9:
        hy = 4.9
        hvy = 0.0
    if hy < -4.2:
        hy = -4.2
        hvy = 0.0

    # Check canyon spire collision
    var si = 0
    while si < spires.length:
        sp = spires[si]
        if (hx - sp[0]).abs() < sp[2] * 0.5 + 0.55 and (hy - sp[1]).abs() < sp[3] * 0.5 + 0.36:
            if hitCd <= 0.0:
                hp = hp - 1
                hitCd = 0.85
                audio.sfx("crash", volume: 0.75)
            if hx < sp[0]:
                hx = sp[0] - sp[2] * 0.5 - 0.6
                hvx = -1.6
            else:
                hx = sp[0] + sp[2] * 0.5 + 0.6
                hvx = 1.6
        si = si + 1

    # Pick up stranded astronauts by hovering close (can carry up to 2 at a time!)
    var ai = 0
    while ai < astros.length:
        a = astros[ai]
        if a[2] == 0 and carrying < 2:
            adx = hx - a[0]
            ady = hy - a[1]
            if adx * adx + ady * ady < 1.35:
                a[2] = 1
                carrying = carrying + 1
                score = score + 150
                audio.sfx("coin", volume: 0.75, pitch: 1.2)
        ai = ai + 1

    # Drop off onboard astronauts at glowing green Helipad (-4.0, -4.4)
    if carrying > 0 and (hx - (-4.0)).abs() < 1.25 and hy < -3.1:
        var dj = 0
        while dj < astros.length:
            if astros[dj][2] == 1:
                astros[dj][2] = 2
                score = score + 300
            dj = dj + 1
        carrying = 0
        audio.sfx("success", volume: 0.85)

    # Check if all astronauts rescued
    var rescuedCount = 0
    var ck = 0
    while ck < astros.length:
        if astros[ck][2] == 2:
            rescuedCount = rescuedCount + 1
        ck = ck + 1

    if rescuedCount >= astros.length:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            hp = if hp < 5: hp + 1 else: 5
            hx = -4.0
            hy = -3.2
            hvx = 0.0
            hvy = 0.0
            carrying = 0
            astros = spawnAstronauts(stage)
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.85)

var rescuedNow = 0
var cm = 0
while cm < astros.length:
    if astros[cm][2] == 2:
        rescuedNow = rescuedNow + 1
    cm = cm + 1

viz.setState("lastHover", lastHover)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("hx", hx)
viz.setState("hy", hy)
viz.setState("hvx", hvx)
viz.setState("hvy", hvy)
viz.setState("carrying", carrying)
viz.setState("hitCd", hitCd)
viz.setState("astros", astros)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🚁 مهمة الإنقاذ الجوي — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.6, 5.8], touch: true)
scene.rect("sky", 0.0, 0.1, 11.5, 11.3, radius: 0.22, fillGradient: [meta[1], meta[2], "#020617"], stroke: acc + "55", strokeWidth: 1.5)

# Storm wind streaks
var wi = 0
while wi < 7:
    wx = (((clk.time * wind * 3.2 + wi * 2.1) % 10.8) + 10.8) % 10.8 - 5.4
    wy = -2.2 + wi * 1.15
    scene.curve("wnd_{wi}", [[wx - 0.7, wy], [wx + 0.7, wy]], gradient: ["#00000000", acc + "66", "#00000000"], strokeWidth: 2.0)
    wi = wi + 1

# Canyon floor
scene.rect("floor", 0.0, -5.0, 11.5, 1.1, radius: 0.12, fillGradient: [meta[3], meta[4]], stroke: acc + "77", strokeWidth: 1.6)

# Glowing Helipad on the left
scene.rect("pad", -4.0, -4.42, 2.2, 0.36, radius: 0.12, fillGradient: ["#10B981", "#065F46"], stroke: "#6EE7B7", strokeWidth: 2.2, glow: true, dropShadow: true)
scene.label("pad_h", [-4.0, -4.42], "H", color: "#FFFFFF", fontSize: 13.0, bold: true, align: "center")

# Canyon spires
var si2 = 0
while si2 < spires.length:
    sp = spires[si2]
    scene.rect("sp_{si2}", sp[0], sp[1], sp[2], sp[3], radius: 0.22, fillGradient: [meta[3], meta[4]], stroke: acc, strokeWidth: 1.8, dropShadow: true)
    si2 = si2 + 1

# Stranded Astronauts with glowing rescue beacons
var ai2 = 0
while ai2 < astros.length:
    a = astros[ai2]
    if a[2] == 0:
        pulse = 0.45 + 0.2 * math.sin(clk.time * 6.0 + ai2)
        scene.circle("ab_{ai2}", [a[0], a[1] + 0.15], pulse, stroke: "#FDE04788", strokeWidth: 1.6, glow: true)
        scene.rect("as_{ai2}", a[0], a[1] + 0.08, 0.34, 0.48, radius: 0.12, fillGradient: ["#F8FAFC", "#94A3B8"], stroke: "#38BDF8", strokeWidth: 1.4, dropShadow: true)
        scene.circle("ah_{ai2}", [a[0], a[1] + 0.44], 0.18, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#38BDF8", "#0369A1"], glow: true)
    ai2 = ai2 + 1

# Magnetic rescue beam when hovering over a waiting astronaut
var bi = 0
while bi < astros.length:
    a = astros[bi]
    if a[2] == 0 and carrying < 2 and (hx - a[0]).abs() < 1.7 and hy > a[1]:
        scene.curve("beam_{bi}", [[hx, hy - 0.3], [a[0], a[1] + 0.35]], gradient: ["#38BDF8", "#6EE7B7"], strokeWidth: 3.5, glow: true)
    bi = bi + 1

# Rescue Helicopter with spinning rotor & 3D glowing cockpit
rotorW = 0.85 + 0.38 * math.sin(clk.time * 42.0)
scene.curve("rotor", [[hx - rotorW, hy + 0.56], [hx + rotorW, hy + 0.56]], gradient: ["#38BDF8", "#FFFFFF", "#38BDF8"], strokeWidth: 3.5, glow: true)
scene.curve("tail", [[hx - 0.55, hy + 0.05], [hx - 1.15, hy + 0.22]], gradient: ["#F59E0B", "#FDE047"], strokeWidth: 4.0)
bodyCol = if hitCd > 0.0: "#FB7185" else: "#F59E0B"
scene.rect("heli_b", hx, hy, 1.25, 0.64, radius: 0.26, fillGradient: [bodyCol, "#92400E"], stroke: "#FEF08A", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.circle("heli_g", [hx + 0.32, hy + 0.06], 0.24, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0369A1"], glow: true)
if carrying > 0:
    scene.label("carry_t", [hx, hy + 0.92], "👨‍🚀 ×{carrying} → H", color: "#6EE7B7", fontSize: 11.0, bold: true, align: "center", bg: "#0F172ACC")

if victory:
    scene.rect("wbox", 0.0, 0.3, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.4], "🏆 أنقذت جميع رواد الفضاء في الوديان الخمسة! النقاط: {score}", color: "#FDE047", fontSize: 12.5, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.3, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.4], "💥 تعطّلت المروحية — اضغط مهمة جديدة للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("hr_h", [0.0, -5.22], "اسحب لتوجيه المروحية، التقط رواد الفضاء العالقين ثم اهبط فوق مهبط H الأخضر!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الوادي", "{stage}/5", color: acc)
scene.readout("الإنقاذ", "{rescuedNow}/{astros.length} 👨‍🚀", color: "#6EE7B7")
scene.readout("الهيكل", "{hp}/5 🛡️", color: "#FB7185")
scene.readout("النقاط", score, color: "#FDE047")
scene.render()
''',
      },
    );

// ============================================================================
// 7. SUB SONAR HUNT — 5 Ocean Trenches, Sweeping Sonar Ring, Torpedoes & Kraken
// ============================================================================

QudsWorkspace buildSubSonarHuntWorkspace() => QudsWorkspace(
      name: 'game_sub_sonar_hunt',
      packageName: 'game_sub_sonar_hunt',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_sub_sonar_hunt",
  "titleAr": "غواصة الأعماق السونارية",
  "titleEn": "Sub Sonar Hunt",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "trench": "منطقة الشفق البحري", "krakens": 3, "mines": 4},
    {"id": 2, "trench": "شعاب المرجان المضيئة", "krakens": 4, "mines": 5},
    {"id": 3, "trench": "خندق الياقوت الأزرق", "krakens": 5, "mines": 5},
    {"id": 4, "trench": "الهاوية البركانية", "krakens": 6, "mines": 6},
    {"id": 5, "trench": "خندق الكراكن العظيم", "krakens": 7, "mines": 7}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

trenchMeta(s: int) -> List:
    # [title, topCol, botCol, sonarCol, krakenCol, kCount, mCount]
    if s == 1:
        return ["الخندق 1 · منطقة الشفق البحري", "#031426", "#010812", "#38BDF8", "#FB7185", 3, 4]
    if s == 2:
        return ["الخندق 2 · شعاب المرجان المضيئة", "#041A1C", "#010B0F", "#2DD4BF", "#F472B6", 4, 5]
    if s == 3:
        return ["الخندق 3 · خندق الياقوت الأزرق", "#07102E", "#020514", "#60A5FA", "#FBBF24", 5, 5]
    if s == 4:
        return ["الخندق 4 · الهاوية البركانية", "#1A0A0D", "#080205", "#FB923C", "#F43F5E", 6, 6]
    return ["الخندق 5 · خندق الكراكن العظيم", "#110626", "#04020D", "#C084FC", "#E879F9", 7, 7]

spawnKrakens(s: int) -> List:
    # [x, y, vx, vy, hp, pingVis]
    meta = trenchMeta(s)
    cnt = meta[5]
    var out = []
    var i = 0
    while i < cnt:
        kx = 1.6 + (i % 3) * 1.45
        ky = -3.8 + (i * 1.45) % 7.6
        out.add([kx, ky, -0.55 - s * 0.12, math.sin(i * 1.7) * 0.9, if s >= 4: 2 else: 1, 1.0])
        i = i + 1
    return out

spawnMines(s: int) -> List:
    # [x, y, phase, pingVis]
    meta = trenchMeta(s)
    cnt = meta[6]
    var out = []
    var i = 0
    while i < cnt:
        mx = -1.8 + ((i * 23 + s * 11) % 68) * 0.1
        my = -3.9 + ((i * 31 + s * 17) % 78) * 0.1
        out.add([mx, my, i * 1.3, 1.0])
        i = i + 1
    return out

clk = viz.animate(fps: 60)
ptr = viz.pointer()
torpClicks = viz.button("sub_torp", label: "🚀 إطلاق طوربيد سوناري")
nextClicks = viz.button("sub_next", label: "⏭️ الخندق التالي")
resetClicks = viz.button("sub_reset", label: "🔄 غوص جديد")

var lastTorp = viz.state("lastTorp", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 5)
var sx = viz.state("sx", -3.8)
var sy = viz.state("sy", 0.0)
var facing = viz.state("facing", 0.0)
var sonarR = viz.state("sonarR", 0.4)
var hitCd = viz.state("hitCd", 0.0)
var torpCd = viz.state("torpCd", 0.0)
var krakens = viz.state("krakens", spawnKrakens(1))
var mines = viz.state("mines", spawnMines(1))
var torps = viz.state("torps", [])
var bubbles = viz.state("bubbles", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    hp = 5
    sx = -3.8
    sy = 0.0
    facing = 0.0
    sonarR = 0.4
    krakens = spawnKrakens(1)
    mines = spawnMines(1)
    torps = []
    bubbles = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hp = 5
    sx = -3.8
    sy = 0.0
    krakens = spawnKrakens(stage)
    mines = spawnMines(stage)
    torps = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = trenchMeta(stage)
sCol = meta[3]
kCol = meta[4]

if not gameOver and not victory:
    if hitCd > 0.0:
        hitCd = hitCd - dt
    if torpCd > 0.0:
        torpCd = torpCd - dt

    # Sweeping expanding sonar pulse ring
    sonarR = sonarR + dt * 5.2
    if sonarR > 9.5:
        sonarR = 0.35
        audio.sfx("click", volume: 0.25, pitch: 1.8)

    # Touch submarine steering
    if ptr.down:
        dx = ptr.x - sx
        dy = ptr.y - sy
        dist = math.sqrt(dx * dx + dy * dy)
        if dist > 0.2:
            facing = math.atan2(dy, dx)
        if dist > 0.35:
            sx = sx + (dx / dist) * 4.0 * dt
            sy = sy + (dy / dist) * 4.0 * dt
            if sx < -5.0:
                sx = -5.0
            if sx > 5.0:
                sx = 5.0
            if sy < -4.7:
                sy = -4.7
            if sy > 4.7:
                sy = 4.7

    # Launch hydro-torpedo on tap or button
    var fireTorp = false
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
        tdx = ptr.tapX - sx
        tdy = ptr.tapY - sy
        if tdx * tdx + tdy * tdy > 0.04:
            facing = math.atan2(tdy, tdx)
        fireTorp = true
    if torpClicks > lastTorp:
        lastTorp = torpClicks
        fireTorp = true
    if fireTorp and torpCd <= 0.0:
        torpCd = 0.28
        tx0 = sx + math.cos(facing) * 0.72
        ty0 = sy + math.sin(facing) * 0.72
        torps.add([tx0, ty0, math.cos(facing) * 9.0, math.sin(facing) * 9.0, tx0, ty0])
        audio.sfx("laser", volume: 0.48, pitch: 0.85)

    # Update torpedoes vs krakens & mines
    var nextTorps = []
    var ti = 0
    while ti < torps.length:
        tp = torps[ti]
        ox = tp[0]
        oy = tp[1]
        nx = ox + tp[2] * dt
        ny = oy + tp[3] * dt
        var alive = nx > -5.8 and nx < 5.8 and ny > -5.6 and ny < 5.6
        if alive:
            var ki = 0
            while ki < krakens.length:
                kr = krakens[ki]
                if kr[4] > 0:
                    kdx = nx - kr[0]
                    kdy = ny - kr[1]
                    if kdx * kdx + kdy * kdy < 0.62:
                        kr[4] = kr[4] - 1
                        alive = false
                        score = score + 200
                        bubbles.add([kr[0], kr[1], 0.35, kCol])
                        audio.sfx("explosion", volume: 0.6, pitch: 1.1)
                        break
                ki = ki + 1
        if alive:
            nextTorps.add([nx, ny, tp[2], tp[3], ox, oy])
        ti = ti + 1
    torps = nextTorps

    # Update Kraken drones (stalk player slowly & illuminated by sonar ring!)
    var nextK = []
    var kj = 0
    while kj < krakens.length:
        kr = krakens[kj]
        if kr[4] > 0:
            dxk = sx - kr[0]
            dyk = sy - kr[1]
            dk = math.sqrt(dxk * dxk + dyk * dyk)
            var vis = kr[5] - dt * 0.32
            if (dk - sonarR).abs() < 0.65:
                vis = 1.0
            if vis < 0.28:
                vis = 0.28
            spd = 0.85 + stage * 0.16
            var kx = kr[0] + (if dk > 0.1: (dxk / dk) * spd else: 0.0) * dt
            var ky = kr[1] + (if dk > 0.1: (dyk / dk) * spd else: 0.0) * dt
            if dk < 0.82 and hitCd <= 0.0:
                hp = hp - 1
                hitCd = 0.9
                bubbles.add([sx, sy, 0.4, "#FB7185"])
                audio.sfx("crash", volume: 0.75)
            nextK.add([kx, ky, kr[2], kr[3], kr[4], vis])
        kj = kj + 1
    krakens = nextK

    # Update sea mines (bob gently, pinged by sonar)
    var mi = 0
    while mi < mines.length:
        mn = mines[mi]
        my = mn[1] + math.sin(clk.time * 2.0 + mn[2]) * 0.18 * dt
        mdx = sx - mn[0]
        mdy = sy - my
        md = math.sqrt(mdx * mdx + mdy * mdy)
        if (md - sonarR).abs() < 0.65:
            mn[3] = 1.0
        else if mn[3] > 0.25:
            mn[3] = mn[3] - dt * 0.25
        if md < 0.78 and hitCd <= 0.0:
            hp = hp - 1
            hitCd = 0.9
            bubbles.add([mn[0], my, 0.45, "#FB7185"])
            audio.sfx("explosion", volume: 0.8)
        mn[1] = my
        mi = mi + 1

    if krakens.length == 0:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            hp = if hp < 5: hp + 1 else: 5
            sx = -3.8
            sy = 0.0
            krakens = spawnKrakens(stage)
            mines = spawnMines(stage)
            torps = []
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.9)

# Update bubble shockwaves
var nextB = []
var bi = 0
while bi < bubbles.length:
    bb = bubbles[bi]
    nr = bb[2] + dt * 3.4
    if nr < 1.5:
        nextB.add([bb[0], bb[1], nr, bb[3]])
    bi = bi + 1
bubbles = nextB

viz.setState("lastTorp", lastTorp)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("sx", sx)
viz.setState("sy", sy)
viz.setState("facing", facing)
viz.setState("sonarR", sonarR)
viz.setState("hitCd", hitCd)
viz.setState("torpCd", torpCd)
viz.setState("krakens", krakens)
viz.setState("mines", mines)
viz.setState("torps", torps)
viz.setState("bubbles", bubbles)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🌊 غواصة الأعماق السونارية — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.6, 5.6], touch: true)
scene.rect("ocean", 0.0, 0.0, 11.5, 11.1, radius: 0.24, fillGradient: [meta[1], meta[2]], stroke: sCol + "66", strokeWidth: 1.8)

# Rising deep-sea bioluminescent bubbles
var bp = 0
while bp < 14:
    bx = ((bp * 37.3 + stage * 13.0) % 10.6) - 5.3
    by = (((clk.time * (0.6 + (bp % 3) * 0.35) + bp * 1.4) % 10.6) - 5.3)
    scene.circle("amb_{bp}", [bx, by], 0.07, stroke: sCol + "55", fill: sCol + "22")
    bp = bp + 1

# Sweeping Glowing Sonar Ring + Radar Arc
scene.circle("sonar_ring", [sx, sy], sonarR, stroke: sCol, strokeWidth: 2.4, glow: true)
scene.arc("sonar_arc", [sx, sy], 2.2, clk.time * 2.4, clk.time * 2.4 + 1.4, color: sCol + "77")

# Spiked Sea Mines
var mi2 = 0
while mi2 < mines.length:
    mn = mines[mi2]
    mCol = if mn[3] > 0.65: "#FB7185" else: "#64748B"
    scene.circle("mn_{mi2}", [mn[0], mn[1]], 0.34, stroke: mCol, fillGradient: ["#FFFFFF", mCol, "#1E293B"], glow: mn[3] > 0.65, dropShadow: true)
    scene.segment("ms1_{mi2}", [mn[0] - 0.48, mn[1]], [mn[0] + 0.48, mn[1]], color: mCol, strokeWidth: 2.0)
    scene.segment("ms2_{mi2}", [mn[0], mn[1] - 0.48], [mn[0], mn[1] + 0.48], color: mCol, strokeWidth: 2.0)
    mi2 = mi2 + 1

# Tentacled Kraken Drones
var ki2 = 0
while ki2 < krakens.length:
    kr = krakens[ki2]
    kx = kr[0]
    ky = kr[1]
    wiggle = math.sin(clk.time * 7.0 + ki2) * 0.25
    scene.curve("kt1_{ki2}", [[kx - 0.15, ky - 0.2], [kx - 0.35 + wiggle, ky - 0.85]], gradient: [kCol, "#38BDF8"], strokeWidth: 3.0, glow: true)
    scene.curve("kt2_{ki2}", [[kx + 0.15, ky - 0.2], [kx + 0.35 - wiggle, ky - 0.85]], gradient: [kCol, "#38BDF8"], strokeWidth: 3.0, glow: true)
    scene.circle("kh_{ki2}", [kx, ky], 0.42, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", kCol, "#3B0764"], glow: true, dropShadow: true)
    ki2 = ki2 + 1

# Deep-Sea Submarine
subCol = if hitCd > 0.0: "#FB7185" else: "#FBBF24"
scene.rect("sub_hull", sx, sy, 1.32, 0.64, radius: 0.30, fillGradient: [subCol, "#92400E"], stroke: "#FEF08A", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.rect("sub_twr", sx - 0.05, sy + 0.38, 0.46, 0.30, radius: 0.10, fillGradient: [subCol, "#78350F"], stroke: "#FEF08A", strokeWidth: 1.6)
scene.circle("sub_eye", [sx + 0.32, sy], 0.18, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#38BDF8", "#0284C7"], glow: true)

# Hydro-Torpedoes
var ti2 = 0
while ti2 < torps.length:
    tp = torps[ti2]
    scene.curve("tp_{ti2}", [[tp[4], tp[5]], [tp[0], tp[1]]], gradient: ["#38BDF8", "#FFFFFF"], strokeWidth: 4.0, glow: true, showHead: true)
    ti2 = ti2 + 1

# Bubble Explosions
var bi2 = 0
while bi2 < bubbles.length:
    bb = bubbles[bi2]
    scene.circle("bb_{bi2}", [bb[0], bb[1]], bb[2], stroke: bb[3], strokeWidth: 2.4, glow: true)
    bi2 = bi2 + 1

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 طهّرت جميع الخنادق الخمسة من وحوش الكراكن! النقاط: {score}", color: "#FDE047", fontSize: 12.5, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "💥 تضرّرت الغواصة في الأعماق — اضغط غوص جديد", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("sub_h", [0.0, -5.18], "اسحب لتحريك الغواصة وتفادي الألغام · انقر لإطلاق طوربيدات سونارية نحو الكراكن!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الخندق", "{stage}/5", color: sCol)
scene.readout("الكراكن", krakens.length, color: kCol)
scene.readout("الهيكل", "{hp}/5 🛡️", color: "#38BDF8")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 8. LASER TURRET 360° — Protect Central Star Core from Geometric Swarm Drones
// ============================================================================

QudsWorkspace buildLaserTurret360Workspace() => QudsWorkspace(
      name: 'game_laser_turret_360',
      packageName: 'game_laser_turret_360',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_laser_turret_360",
  "titleAr": "البرج الدوار 360°",
  "titleEn": "Laser Turret 360",
  "genre": "actionSpace",
  "stages": [
    {"id": 1, "wave": "الموجة 1 · سرب المثلثات", "quota": 10},
    {"id": 2, "wave": "الموجة 2 · هجوم المعينات", "quota": 14},
    {"id": 3, "wave": "الموجة 3 · دوامة السداسيات", "quota": 18},
    {"id": 4, "wave": "الموجة 4 · السرب البلازمي", "quota": 22},
    {"id": 5, "wave": "الموجة 5 · حصار النجم الأعلى", "quota": 26}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

turretMeta(s: int) -> List:
    # [title, bg1, bg2, coreCol, swarmCol, quota, spawnMod, spd]
    if s == 1:
        return ["الموجة 1 · سرب المثلثات", "#040A18", "#0D1E3C", "#38BDF8", "#FB7185", 10, 44, 1.35]
    if s == 2:
        return ["الموجة 2 · هجوم المعينات", "#140D04", "#2B1A07", "#FDE047", "#F97316", 14, 38, 1.55]
    if s == 3:
        return ["الموجة 3 · دوامة السداسيات", "#031512", "#073028", "#34D399", "#38BDF8", 18, 33, 1.75]
    if s == 4:
        return ["الموجة 4 · السرب البلازمي", "#190612", "#350C24", "#F472B6", "#FDE047", 22, 28, 1.95]
    return ["الموجة 5 · حصار النجم الأعلى", "#0E0520", "#250C4B", "#C084FC", "#FB7185", 26, 24, 2.15]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
ringClicks = viz.button("lt_ring", label: "💫 موجة دفاعية 360°")
nextClicks = viz.button("lt_next", label: "⏭️ الموجة التالية")
resetClicks = viz.button("lt_reset", label: "🔄 بداية جديدة")

var lastRing = viz.state("lastRing", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var kills = viz.state("kills", 0)
var coreHp = viz.state("coreHp", 8)
var aimAng = viz.state("aimAng", 1.57)
var fireCd = viz.state("fireCd", 0.0)
var pulseR = viz.state("pulseR", 0.0)
var pulseCharge = viz.state("pulseCharge", 100)
var drones = viz.state("drones", [])
var lasers = viz.state("lasers", [])
var sparks = viz.state("sparks", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    kills = 0
    coreHp = 8
    aimAng = 1.57
    pulseR = 0.0
    pulseCharge = 100
    drones = []
    lasers = []
    sparks = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    kills = 0
    coreHp = 8
    pulseCharge = 100
    drones = []
    lasers = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = turretMeta(stage)
coreCol = meta[3]
swarmCol = meta[4]
quota = meta[5]

if ringClicks > lastRing and pulseCharge >= 100 and not gameOver and not victory:
    lastRing = ringClicks
    pulseCharge = 0
    pulseR = 0.6
    var ki = 0
    while ki < drones.length:
        drones[ki][3] = 0
        kills = kills + 1
        score = score + 100
        sparks.add([drones[ki][0], drones[ki][1], 0.3, "#FDE047"])
        ki = ki + 1
    drones = []
    audio.sfx("explosion", volume: 0.85)

if not gameOver and not victory:
    if pulseR > 0.0:
        pulseR = pulseR + dt * 13.0
        if pulseR > 6.5:
            pulseR = 0.0
    if pulseCharge < 100 and clk.frame % 3 == 0:
        pulseCharge = pulseCharge + 1

    # 360° touch aim
    if ptr.down or ptr.taps > 0:
        if ptr.x * ptr.x + ptr.y * ptr.y > 0.04:
            aimAng = math.atan2(ptr.y, ptr.x)
    else:
        aimAng = aimAng + dt * 1.1

    # Rapid plasma fire along turret angle
    fireCd = fireCd - dt
    if fireCd <= 0.0:
        fireCd = 0.14
        lx0 = math.cos(aimAng) * 1.05
        ly0 = math.sin(aimAng) * 1.05
        lasers.add([lx0, ly0, math.cos(aimAng) * 13.0, math.sin(aimAng) * 13.0])
        audio.sfx("laser", volume: 0.22, pitch: 1.35)

    # Spawn geometric swarm drones from 360° perimeter
    if clk.frame % meta[6] == 6:
        sAng = ((clk.frame * 1.618 + stage * 0.9) % 6.28318)
        dx0 = math.cos(sAng) * 5.6
        dy0 = math.sin(sAng) * 5.6
        sides = 3 + ((clk.frame + stage) % 4)
        dhp = if sides >= 6: 2 else: 1
        # drone: [x, y, sides, hp, rot]
        drones.add([dx0, dy0, sides, dhp, sAng])

    # Update lasers & collisions
    var nextL = []
    var li = 0
    while li < lasers.length:
        ls = lasers[li]
        nx = ls[0] + ls[2] * dt
        ny = ls[1] + ls[3] * dt
        var alive = nx * nx + ny * ny < 36.0
        if alive:
            var di = 0
            while di < drones.length:
                dr = drones[di]
                if dr[3] > 0:
                    ddx = nx - dr[0]
                    ddy = ny - dr[1]
                    if ddx * ddx + ddy * ddy < 0.45:
                        dr[3] = dr[3] - 1
                        alive = false
                        if dr[3] <= 0:
                            kills = kills + 1
                            score = score + 120
                            sparks.add([dr[0], dr[1], 0.28, swarmCol])
                            audio.sfx("explosion", volume: 0.45, pitch: 1.35)
                        else:
                            sparks.add([nx, ny, 0.16, "#FFFFFF"])
                            audio.sfx("brick", volume: 0.35)
                        break
                di = di + 1
        if alive:
            nextL.add([nx, ny, ls[2], ls[3]])
        li = li + 1
    lasers = nextL

    # Update geometric drones converging toward (0,0) star core
    var nextD = []
    var dj = 0
    while dj < drones.length:
        dr = drones[dj]
        if dr[3] > 0:
            dist = math.sqrt(dr[0] * dr[0] + dr[1] * dr[1])
            if dist < 1.02:
                coreHp = coreHp - 1
                sparks.add([dr[0], dr[1], 0.4, "#FB7185"])
                audio.sfx("crash", volume: 0.75)
            else:
                spd = meta[7]
                nx = dr[0] - (dr[0] / dist) * spd * dt
                ny = dr[1] - (dr[1] / dist) * spd * dt
                nextD.add([nx, ny, dr[2], dr[3], dr[4] + dt * 2.5])
        dj = dj + 1
    drones = nextD

    if kills >= quota:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            kills = 0
            coreHp = if coreHp < 8: coreHp + 2 else: 8
            drones = []
            audio.sfx("levelup", volume: 0.85)

    if coreHp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.9)

# Sparks
var nextSp = []
var si = 0
while si < sparks.length:
    sp = sparks[si]
    nr = sp[2] + dt * 4.0
    if nr < 1.3:
        nextSp.add([sp[0], sp[1], nr, sp[3]])
    si = si + 1
sparks = nextSp

viz.setState("lastRing", lastRing)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("kills", kills)
viz.setState("coreHp", coreHp)
viz.setState("aimAng", aimAng)
viz.setState("fireCd", fireCd)
viz.setState("pulseR", pulseR)
viz.setState("pulseCharge", pulseCharge)
viz.setState("drones", drones)
viz.setState("lasers", lasers)
viz.setState("sparks", sparks)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🎯 البرج الدوار 360° — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.8, 5.8], touch: true)
scene.rect("bg", 0.0, 0.0, 11.5, 11.5, radius: 0.26, fillGradient: [meta[1], meta[2], "#020617"], stroke: coreCol + "55", strokeWidth: 1.8)

# Cosmic starfield & concentric radar rings
var st = 0
while st < 12:
    sx = ((st * 41.3 + stage * 13.0) % 10.6) - 5.3
    sy = ((st * 29.1 + stage * 7.0) % 10.6) - 5.3
    scene.circle("st_{st}", [sx, sy], 0.055, stroke: "#00000000", fill: "#E2E8F088")
    st = st + 1
scene.circle("rad1", [0.0, 0.0], 2.2, stroke: coreCol + "28", strokeWidth: 1.2)
scene.circle("rad2", [0.0, 0.0], 3.8, stroke: coreCol + "22", strokeWidth: 1.2)
scene.circle("rad3", [0.0, 0.0], 5.2, stroke: coreCol + "1C", strokeWidth: 1.2)
scene.segment("rad_h", [-5.2, 0.0], [5.2, 0.0], color: coreCol + "1A", strokeWidth: 1.0)
scene.segment("rad_v", [0.0, -5.2], [0.0, 5.2], color: coreCol + "1A", strokeWidth: 1.0)

# 360° Shockwave Pulse
if pulseR > 0.0:
    scene.circle("pr", [0.0, 0.0], pulseR, stroke: "#FDE047", strokeWidth: 3.5, glow: true)

# Central Radiant 3D Star Core + Rotating 360° Plasma Turret
ca = math.cos(aimAng)
sa = math.sin(aimAng)
scene.circle("core_glow", [0.0, 0.0], 1.15 + math.sin(clk.time * 5.0) * 0.08, stroke: "#00000000", fillGradient: [coreCol + "55", "#00000000"])
scene.curve("barrel", [[ca * 0.45, sa * 0.45], [ca * 1.28, sa * 1.28]], gradient: [coreCol, "#FFFFFF"], strokeWidth: 6.0, glow: true, showHead: true)
scene.circle("core", [0.0, 0.0], 0.72, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", coreCol, "#0F172A"], glow: true, dropShadow: true)

# Geometric Swarm Drones (triangles, diamonds, pentagons, hexagons)
var di2 = 0
while di2 < drones.length:
    dr = drones[di2]
    dx = dr[0]
    dy = dr[1]
    sides = dr[2]
    rot = dr[4]
    var pts = []
    var k = 0
    while k < sides:
        ka = rot + k * (6.28318 / sides)
        pts.add([dx + math.cos(ka) * 0.42, dy + math.sin(ka) * 0.42])
        k = k + 1
    dCol = if dr[3] >= 2: "#FDE047" else: swarmCol
    scene.polygon("dr_{di2}", pts, stroke: "#FFFFFF", fillGradient: [dCol, "#1E1B4B"], strokeWidth: 1.8, glow: true, dropShadow: true, closed: true)
    di2 = di2 + 1

# Lasers & Sparks
var li2 = 0
while li2 < lasers.length:
    ls = lasers[li2]
    scene.curve("ls_{li2}", [[ls[0] - ls[2] * 0.035, ls[1] - ls[3] * 0.035], [ls[0], ls[1]]], gradient: [coreCol, "#FFFFFF"], strokeWidth: 3.4, glow: true, showHead: true)
    li2 = li2 + 1

var si2 = 0
while si2 < sparks.length:
    sp = sparks[si2]
    scene.circle("sp_{si2}", [sp[0], sp[1]], sp[2], stroke: sp[3], strokeWidth: 2.2, glow: true)
    si2 = si2 + 1

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.2, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 حميت قلب النجم عبر الموجات الخمس! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "💥 انهار قلب النجم — اضغط بداية جديدة للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("lt_h", [0.0, -5.32], "اسحب حول المركز للتصويب 360° وتدمير الأسراب الهندسية قبل وصولها لقلب النجم!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الموجة", "{stage}/5", color: coreCol)
scene.readout("الهدف", "{kills}/{quota}", color: "#FDE047")
scene.readout("النجم", "{coreHp}/8 ⭐", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 9. CYBER RUNNER DASH — 5 Speed Zones, Double-Jump, Laser Spikes & Energy Rings
// ============================================================================

QudsWorkspace buildCyberRunnerDashWorkspace() => QudsWorkspace(
      name: 'game_cyber_runner_dash',
      packageName: 'game_cyber_runner_dash',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_cyber_runner_dash",
  "titleAr": "عدّاء السايبر",
  "titleEn": "Cyber Runner Dash",
  "genre": "racingPlatformer",
  "stages": [
    {"id": 1, "zone": "حي النيون الأزرق", "speed": 5.4, "goal": 120},
    {"id": 2, "zone": "الجسر السماوي الذهبي", "speed": 6.2, "goal": 150},
    {"id": 3, "zone": "نفق الزمرد الكهربائي", "speed": 7.0, "goal": 180},
    {"id": 4, "zone": "برج الشفق القرمزي", "speed": 7.8, "goal": 210},
    {"id": 5, "zone": "الطريق الفائق السديمي", "speed": 8.6, "goal": 240}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

zoneMeta(s: int) -> List:
    # [title, sky1, sky2, accent, neon2, speed, goalDist]
    if s == 1:
        return ["المنطقة 1 · حي النيون الأزرق", "#060B1E", "#121F44", "#38BDF8", "#818CF8", 5.4, 120.0]
    if s == 2:
        return ["المنطقة 2 · الجسر السماوي الذهبي", "#180D06", "#361C0A", "#FBBF24", "#FB923C", 6.2, 150.0]
    if s == 3:
        return ["المنطقة 3 · نفق الزمرد الكهربائي", "#041614", "#0A332A", "#34D399", "#2DD4BF", 7.0, 180.0]
    if s == 4:
        return ["المنطقة 4 · برج الشفق القرمزي", "#1A0612", "#3A0D28", "#FB7185", "#F472B6", 7.8, 210.0]
    return ["المنطقة 5 · الطريق الفائق السديمي", "#100624", "#271054", "#C084FC", "#38BDF8", 8.6, 240.0]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
jumpClicks = viz.button("cr_jump", label: "⬆️ قفز / قفز مزدوج")
nextClicks = viz.button("cr_next", label: "⏭️ المنطقة التالية")
resetClicks = viz.button("cr_reset", label: "🔄 جولة جديدة")

var lastJump = viz.state("lastJump", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var wasDown = viz.state("wasDown", false)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 4)
var distRun = viz.state("distRun", 0.0)
var py = viz.state("py", -2.55)
var pvy = viz.state("pvy", 0.0)
var jumpsLeft = viz.state("jumpsLeft", 2)
var hitCd = viz.state("hitCd", 0.0)
var spikes = viz.state("spikes", [[4.5, 0], [8.5, 1], [12.5, 0]])
var rings = viz.state("rings", [[3.2, -1.3], [7.2, -0.5], [11.0, -1.4]])
var trail = viz.state("trail", [[-3.4, -2.55], [-3.0, -2.55]])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    hp = 4
    distRun = 0.0
    py = -2.55
    pvy = 0.0
    jumpsLeft = 2
    hitCd = 0.0
    spikes = [[4.5, 0], [8.5, 1], [12.5, 0]]
    rings = [[3.2, -1.3], [7.2, -0.5], [11.0, -1.4]]
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hp = 4
    distRun = 0.0
    py = -2.55
    pvy = 0.0
    jumpsLeft = 2
    spikes = [[5.0, 0], [9.0, 1], [13.0, 0]]
    rings = [[3.5, -1.2], [7.5, -0.4], [11.5, -1.3]]
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = zoneMeta(stage)
acc = meta[3]
spd = meta[5]
goalDist = meta[6]

if not gameOver and not victory:
    if hitCd > 0.0:
        hitCd = hitCd - dt

    # Detect tap / click / button for Jump & Double-Jump!
    var wantJump = false
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
        wantJump = true
    if ptr.down and not wasDown:
        wantJump = true
    wasDown = ptr.down
    if jumpClicks > lastJump:
        lastJump = jumpClicks
        wantJump = true

    if wantJump and jumpsLeft > 0:
        pvy = if jumpsLeft == 2: 9.2 else: 8.4
        jumpsLeft = jumpsLeft - 1
        audio.sfx("jump", volume: 0.65, pitch: if jumpsLeft == 1: 1.0 else: 1.35)

    # Runner vertical physics
    pvy = pvy - 24.5 * dt
    py = py + pvy * dt
    if py <= -2.55:
        py = -2.55
        pvy = 0.0
        jumpsLeft = 2

    # Advance neon highway distance
    distRun = distRun + spd * dt
    score = score + 1

    # Update cyber scarf trail
    var nextTr = []
    var ti = 0
    while ti < trail.length:
        pt = trail[ti]
        nx = pt[0] - spd * dt
        if nx > -5.7:
            nextTr.add([nx, pt[1]])
        ti = ti + 1
    nextTr.add([-3.0, py + 0.12])
    if nextTr.length > 10:
        var trimmed = []
        var tj = nextTr.length - 10
        while tj < nextTr.length:
            trimmed.add(nextTr[tj])
            tj = tj + 1
        nextTr = trimmed
    trail = nextTr

    # Update laser spikes & hover gaps (kind 0=laser spike, 1=hover gap)
    var nextSp = []
    var si = 0
    while si < spikes.length:
        sp = spikes[si]
        var sx = sp[0] - spd * dt
        var skind = sp[1]
        if hitCd <= 0.0:
            if skind == 0 and (sx - (-3.0)).abs() < 0.56 and py < -1.75:
                hp = hp - 1
                hitCd = 0.9
                audio.sfx("crash", volume: 0.75)
            else if skind == 1 and (sx - (-3.0)).abs() < 0.72 and py <= -2.5:
                hp = hp - 1
                hitCd = 0.9
                pvy = 6.5
                audio.sfx("crash", volume: 0.75)
        if sx < -6.4:
            sx = 6.8 + ((clk.frame + si * 19) % 35) * 0.1
            skind = (clk.frame + si + stage) % 2
        nextSp.add([sx, skind])
        si = si + 1
    spikes = nextSp

    # Update floating golden energy rings
    var nextRg = []
    var ri = 0
    while ri < rings.length:
        rg = rings[ri]
        var rx = rg[0] - spd * dt
        var ry = rg[1]
        dx = rx - (-3.0)
        dy = ry - py
        if dx * dx + dy * dy < 0.75:
            score = score + 150
            rx = 6.6 + ((clk.frame + ri * 23) % 32) * 0.1
            ry = -1.6 + ((clk.frame + ri) % 3) * 0.85
            audio.sfx("coin", volume: 0.7, pitch: 1.25)
        else if rx < -6.2:
            rx = 6.6 + ((clk.frame + ri * 17) % 30) * 0.1
            ry = -1.5 + ((clk.frame + ri) % 3) * 0.85
        nextRg.add([rx, ry])
        ri = ri + 1
    rings = nextRg

    if distRun >= goalDist:
        score = score + 500
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            distRun = 0.0
            hp = if hp < 4: hp + 1 else: 4
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.85)

viz.setState("lastJump", lastJump)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("wasDown", wasDown)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("distRun", distRun)
viz.setState("py", py)
viz.setState("pvy", pvy)
viz.setState("jumpsLeft", jumpsLeft)
viz.setState("hitCd", hitCd)
viz.setState("spikes", spikes)
viz.setState("rings", rings)
viz.setState("trail", trail)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "⚡ عدّاء السايبر — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -4.8, 5.2], touch: true)
scene.rect("sky", 0.0, 0.2, 11.5, 9.8, radius: 0.22, fillGradient: [meta[1], meta[2], "#020617"], stroke: acc + "55", strokeWidth: 1.5)

# Glowing cyber moon / sun
scene.circle("sun", [3.4, 3.0], 1.15, stroke: "#FFFFFF55", fillGradient: ["#FFFFFF", acc, meta[4]], glow: true)

# Parallax neon skyline buildings
var bi = 0
while bi < 8:
    bx = 6.2 - (((distRun * 0.35 + bi * 1.75) % 13.0))
    bh = 1.8 + (bi % 4) * 0.95
    scene.rect("bld_{bi}", bx, -3.1 + bh * 0.5, 1.15, bh, radius: 0.08, fillGradient: ["#1E293B", "#0B1120"], stroke: acc + "44", strokeWidth: 1.2)
    bi = bi + 1

# Neon highway track deck
scene.rect("deck", 0.0, -3.65, 11.5, 1.2, radius: 0.1, fillGradient: ["#1E293B", "#0F172A"], stroke: acc, strokeWidth: 2.2, glow: true)

# Laser Spikes & Hover Gaps
var si2 = 0
while si2 < spikes.length:
    sp = spikes[si2]
    sx = sp[0]
    if sp[1] == 0:
        scene.polygon("spk_{si2}", [[sx - 0.42, -3.05], [sx, -2.02], [sx + 0.42, -3.05]], stroke: "#FEF08A", fillGradient: ["#FB7185", "#9F1239"], strokeWidth: 2.0, glow: true, dropShadow: true, closed: true)
    else:
        scene.rect("gap_{si2}", sx, -3.62, 1.45, 1.25, radius: 0.06, fillGradient: ["#020617", "#000000"], stroke: "#FB7185", strokeWidth: 1.8, glow: true)
    si2 = si2 + 1

# Floating Golden Energy Rings
var ri2 = 0
while ri2 < rings.length:
    rg = rings[ri2]
    scene.circle("rg_{ri2}", [rg[0], rg[1]], 0.34, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#FDE047", "#D97706"], strokeWidth: 2.2, glow: true, dropShadow: true)
    ri2 = ri2 + 1

# Runner Energy Trail & Sleek Cyber Runner
if trail.length >= 2:
    scene.curve("tr", trail, gradient: [meta[4] + "22", acc, "#FFFFFF"], strokeWidth: 4.0, glow: true)
rCol = if hitCd > 0.0: "#FB7185" else: acc
scene.rect("run_b", -3.0, py, 0.58, 0.86, radius: 0.18, fillGradient: [rCol, "#0F172A"], stroke: "#FFFFFF", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.circle("run_h", [-2.95, py + 0.62], 0.24, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", rCol, "#1E1B4B"], glow: true)

# Stage Progress Bar at top
pFrac = if distRun / goalDist > 1.0: 1.0 else: distRun / goalDist
scene.rect("pb_bg", 0.0, 4.55, 8.6, 0.34, radius: 0.14, fillGradient: ["#1E293B", "#0F172A"], stroke: acc, strokeWidth: 1.4)
if pFrac > 0.02:
    pw = 8.4 * pFrac
    scene.rect("pb_fg", -4.2 + pw * 0.5, 4.55, pw, 0.22, radius: 0.1, fillGradient: ["#FFFFFF", acc, "#34D399"], stroke: "#00000000", glow: true)

if victory:
    scene.rect("wbox", 0.0, 0.4, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.5], "🏆 أنهيت جميع مناطق السايبر الخمس! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.4, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.5], "💥 تعثّر عدّاء السايبر — اضغط جولة جديدة للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("cr_h", [0.0, -4.42], "انقر في أي مكان للقفز أو القفز المزدوج فوق أشواك الليزر والفجوات واجمع حلقات الطاقة!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("المنطقة", "{stage}/5", color: acc)
scene.readout("المسافة", "{distRun.round()}/{goalDist.round()}m", color: "#38BDF8")
scene.readout("الطاقة", "{hp}/4 ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 10. DRIFT CIRCUIT PRO — 5 Glowing Racing Circuits, Checkpoints & Turbo Drift
// ============================================================================

QudsWorkspace buildDriftCircuitProWorkspace() => QudsWorkspace(
      name: 'game_drift_circuit_pro',
      packageName: 'game_drift_circuit_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_drift_circuit_pro",
  "titleAr": "سباق الحلبة والانجراف",
  "titleEn": "Drift Circuit Pro",
  "genre": "racingPlatformer",
  "stages": [
    {"id": 1, "track": "حلبة النيون البيضاوية", "laps": 2},
    {"id": 2, "track": "حلبة الماس المزدوجة", "laps": 2},
    {"id": 3, "track": "حلبة الزمرد السريعة", "laps": 3},
    {"id": 4, "track": "حلبة العاصفة القرمزية", "laps": 3},
    {"id": 5, "track": "حلبة البطولة الكبرى", "laps": 3}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

trackMeta(s: int) -> List:
    # [title, bg1, bg2, trackCol, accent, targetLaps, timeLimit]
    if s == 1:
        return ["الحلبة 1 · النيون البيضاوية", "#050B18", "#0E1C36", "#38BDF8", "#FDE047", 2, 45.0]
    if s == 2:
        return ["الحلبة 2 · الماس المزدوجة", "#140D05", "#2B1908", "#FBBF24", "#38BDF8", 2, 48.0]
    if s == 3:
        return ["الحلبة 3 · الزمرد السريعة", "#041411", "#092D25", "#34D399", "#FDE047", 3, 55.0]
    if s == 4:
        return ["الحلبة 4 · العاصفة القرمزية", "#180610", "#350C22", "#FB7185", "#38BDF8", 3, 58.0]
    return ["الحلبة 5 · البطولة الكبرى", "#0E0622", "#240D4C", "#C084FC", "#FDE047", 3, 62.0]

trackCheckpoints(s: int) -> List:
    # 6 ordered glowing checkpoints forming a closed racing circuit
    if s == 1:
        return [[0.0, -3.6], [3.8, -2.0], [3.8, 2.0], [0.0, 3.6], [-3.8, 2.0], [-3.8, -2.0]]
    if s == 2:
        return [[0.0, -4.1], [4.2, -1.2], [2.4, 3.6], [0.0, 1.4], [-2.4, 3.6], [-4.2, -1.2]]
    if s == 3:
        return [[-3.5, -3.5], [3.5, -3.5], [4.3, 0.4], [2.2, 3.9], [-2.2, 3.9], [-4.3, 0.4]]
    if s == 4:
        return [[0.0, -4.0], [4.1, -2.6], [2.0, 0.5], [4.1, 3.4], [-3.6, 3.4], [-3.9, -1.6]]
    return [[0.0, -4.2], [4.3, -2.2], [2.8, 1.2], [4.2, 3.9], [-3.8, 3.9], [-4.3, -0.8]]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
turboClicks = viz.button("dc_turbo", label: "⚡ دفعة التيربو والانجراف")
nextClicks = viz.button("dc_next", label: "⏭️ الحلبة التالية")
resetClicks = viz.button("dc_reset", label: "🔄 سباق جديد")

var lastTurbo = viz.state("lastTurbo", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var lap = viz.state("lap", 1)
var nextCp = viz.state("nextCp", 1)
var timeLeft = viz.state("timeLeft", 45.0)
var cx = viz.state("cx", 0.0)
var cy = viz.state("cy", -3.6)
var cvx = viz.state("cvx", 2.0)
var cvy = viz.state("cvy", 0.0)
var cAng = viz.state("cAng", 0.0)
var turboT = viz.state("turboT", 0.0)
var driftTrail = viz.state("driftTrail", [[0.0, -3.6], [0.2, -3.6]])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    m0 = trackMeta(1)
    cps0 = trackCheckpoints(1)
    score = 0
    lap = 1
    nextCp = 1
    timeLeft = m0[6]
    cx = cps0[0][0]
    cy = cps0[0][1]
    cvx = 2.0
    cvy = 0.0
    cAng = 0.0
    turboT = 0.0
    driftTrail = [[cx, cy], [cx + 0.1, cy]]
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.75)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    mN = trackMeta(stage)
    cpsN = trackCheckpoints(stage)
    lap = 1
    nextCp = 1
    timeLeft = mN[6]
    cx = cpsN[0][0]
    cy = cpsN[0][1]
    cvx = 2.0
    cvy = 0.0
    cAng = 0.0
    turboT = 0.0
    driftTrail = [[cx, cy], [cx + 0.1, cy]]
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = trackMeta(stage)
cps = trackCheckpoints(stage)
tCol = meta[3]
acc = meta[4]
targetLaps = meta[5]

if turboClicks > lastTurbo and not gameOver and not victory:
    lastTurbo = turboClicks
    turboT = 1.6
    audio.sfx("boost", volume: 0.8, pitch: 1.2)

if not gameOver and not victory:
    timeLeft = timeLeft - dt
    if turboT > 0.0:
        turboT = turboT - dt

    # Target direction: finger pointer if touching, else auto-assist slightly toward next checkpoint
    var targetX = cps[nextCp][0]
    var targetY = cps[nextCp][1]
    if ptr.down or ptr.taps > 0:
        targetX = ptr.x
        targetY = ptr.y
    dx = targetX - cx
    dy = targetY - cy
    dist = math.sqrt(dx * dx + dy * dy)
    if dist > 0.12:
        desiredAng = math.atan2(dy, dx)
        # Smooth angular interpolation for arcade drift feel
        var diff = desiredAng - cAng
        while diff > 3.14159:
            diff = diff - 6.28318
        while diff < -3.14159:
            diff = diff + 6.28318
        cAng = cAng + diff * (if ptr.down: 0.22 else: 0.09)

    # Arcade drift physics (inertia + forward thrust)
    thrust = if turboT > 0.0: 15.5 else: (9.2 + stage * 0.65)
    cvx = (cvx + math.cos(cAng) * thrust * dt) * 0.90
    cvy = (cvy + math.sin(cAng) * thrust * dt) * 0.90
    cx = cx + cvx * dt
    cy = cy + cvy * dt
    if cx < -5.2:
        cx = -5.2
        cvx = -cvx * 0.4
    if cx > 5.2:
        cx = 5.2
        cvx = -cvx * 0.4
    if cy < -5.0:
        cy = -5.0
        cvy = -cvy * 0.4
    if cy > 5.0:
        cy = 5.0
        cvy = -cvy * 0.4

    # Drift skid trail
    driftTrail.add([cx, cy])
    if driftTrail.length > 16:
        var trimmed = []
        var ti = driftTrail.length - 16
        while ti < driftTrail.length:
            trimmed.add(driftTrail[ti])
            ti = ti + 1
        driftTrail = trimmed

    # Check checkpoint crossing
    cp = cps[nextCp]
    cdx = cx - cp[0]
    cdy = cy - cp[1]
    if cdx * cdx + cdy * cdy < 1.35:
        score = score + 150
        audio.sfx("coin", volume: 0.6, pitch: 1.0 + nextCp * 0.08)
        nextCp = nextCp + 1
        if nextCp >= cps.length:
            nextCp = 0
            lap = lap + 1
            score = score + 400
            audio.sfx("success", volume: 0.8)
            if lap > targetLaps:
                if stage >= 5:
                    victory = true
                    audio.sfx("levelup", volume: 0.95)
                else:
                    stage = stage + 1
                    mNext = trackMeta(stage)
                    cpsNext = trackCheckpoints(stage)
                    lap = 1
                    nextCp = 1
                    timeLeft = mNext[6]
                    cx = cpsNext[0][0]
                    cy = cpsNext[0][1]
                    driftTrail = [[cx, cy], [cx + 0.1, cy]]
                    audio.sfx("levelup", volume: 0.85)

    if timeLeft <= 0.0:
        timeLeft = 0.0
        gameOver = true
        audio.sfx("alarm", volume: 0.8)

viz.setState("lastTurbo", lastTurbo)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("lap", lap)
viz.setState("nextCp", nextCp)
viz.setState("timeLeft", timeLeft)
viz.setState("cx", cx)
viz.setState("cy", cy)
viz.setState("cvx", cvx)
viz.setState("cvy", cvy)
viz.setState("cAng", cAng)
viz.setState("turboT", turboT)
viz.setState("driftTrail", driftTrail)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🏎️ سباق الحلبة والانجراف — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.6, 5.6], touch: true)
scene.rect("asphalt", 0.0, 0.0, 11.5, 11.1, radius: 0.25, fillGradient: [meta[1], meta[2], "#020617"], stroke: tCol + "66", strokeWidth: 1.8)

# Build closed glowing racing circuit curve
var loopPts = []
var ci = 0
while ci < cps.length:
    loopPts.add(cps[ci])
    ci = ci + 1
loopPts.add(cps[0])
scene.curve("road_outer", loopPts, color: "#1E293B", strokeWidth: 28.0)
scene.curve("road_neon", loopPts, gradient: [tCol, acc, tCol], strokeWidth: 3.0, glow: true)

# Checkpoint beacons around the track
var ck = 0
while ck < cps.length:
    pt = cps[ck]
    isNext = ck == nextCp
    rad = if isNext: 0.52 + 0.12 * math.sin(clk.time * 9.0) else: 0.26
    cCol = if isNext: "#FDE047" else: tCol
    scene.circle("cp_{ck}", [pt[0], pt[1]], rad, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", cCol, "#0F172A"], glow: isNext, dropShadow: true)
    if isNext:
        scene.label("cp_lbl", [pt[0], pt[1] + 0.78], "▼ بوابة العبور", color: "#FDE047", fontSize: 11.0, bold: true, align: "center", bg: "#0F172ACC")
    ck = ck + 1

# Glowing neon tire drift trail
if driftTrail.length >= 2:
    trCols = if turboT > 0.0: ["#F97316", "#FDE047", "#FFFFFF"] else: [tCol + "33", tCol, "#FFFFFF"]
    scene.curve("drift", driftTrail, gradient: trCols, strokeWidth: 5.0, glow: true)

# Oriented Turbo Sports Car
ca = math.cos(cAng)
sa = math.sin(cAng)
fl = 0.62
rl = 0.52
hw = 0.30
p1 = [cx + ca * fl - sa * hw * 0.7, cy + sa * fl + ca * hw * 0.7]
p2 = [cx + ca * fl + sa * hw * 0.7, cy + sa * fl - ca * hw * 0.7]
p3 = [cx - ca * rl + sa * hw, cy - sa * rl - ca * hw]
p4 = [cx - ca * rl - sa * hw, cy - sa * rl + ca * hw]
carStroke = if turboT > 0.0: "#FDE047" else: "#FFFFFF"
scene.polygon("car", [p1, p2, p3, p4], stroke: carStroke, fillGradient: ["#38BDF8", "#1D4ED8"], strokeWidth: 2.0, glow: true, dropShadow: true, closed: true)
scene.circle("car_top", [cx - ca * 0.05, cy - sa * 0.05], 0.16, stroke: "#E0F2FE", fillGradient: ["#FFFFFF", "#38BDF8", "#0F172A"], glow: true)

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 بطل جميع الحلبات الخمس! النقاط: {score}", color: "#FDE047", fontSize: 13.5, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "⏱️ انتهى وقت الحلبة — اضغط سباق جديد للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("dc_h", [0.0, -5.18], "اسحب على الحلبة لتوجيه سيارة التيربو والانجراف عبر بوابات العبور الذهبية!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

lapShow = if lap > targetLaps: targetLaps else: lap
scene.readout("الحلبة", "{stage}/5", color: tCol)
scene.readout("اللفة", "{lapShow}/{targetLaps} 🏁", color: "#FDE047")
scene.readout("الوقت", timeLeft, unit: "s", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 11. GRAVITY FLIP RUN — 5 Sci-Fi Tunnel Stages, Flip Floor<->Ceiling vs Saws
// ============================================================================

QudsWorkspace buildGravityFlipRunWorkspace() => QudsWorkspace(
      name: 'game_gravity_flip_run',
      packageName: 'game_gravity_flip_run',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_gravity_flip_run",
  "titleAr": "عدّاء انقلاب الجاذبية",
  "titleEn": "Gravity Flip Run",
  "genre": "racingPlatformer",
  "stages": [
    {"id": 1, "tunnel": "نفق البداية المغناطيسي", "goal": 120},
    {"id": 2, "tunnel": "ممر الصواعق الذهبي", "goal": 150},
    {"id": 3, "tunnel": "المفاعل الزمردي", "goal": 180},
    {"id": 4, "tunnel": "نفق الأبعاد القرمزي", "goal": 210},
    {"id": 5, "tunnel": "القلب الكمومي الأعلى", "goal": 250}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

tunnelMeta(s: int) -> List:
    # [title, bg1, bg2, railFloor, railCeil, speed, goal]
    if s == 1:
        return ["النفق 1 · البداية المغناطيسي", "#050B1C", "#0F1E3E", "#38BDF8", "#E879F9", 5.5, 120.0]
    if s == 2:
        return ["النفق 2 · ممر الصواعق الذهبي", "#170D04", "#321A08", "#FBBF24", "#38BDF8", 6.3, 150.0]
    if s == 3:
        return ["النفق 3 · المفاعل الزمردي", "#031612", "#093026", "#34D399", "#FDE047", 7.1, 180.0]
    if s == 4:
        return ["النفق 4 · نفق الأبعاد القرمزي", "#1B0511", "#380B22", "#FB7185", "#38BDF8", 7.9, 210.0]
    return ["النفق 5 · القلب الكمومي الأعلى", "#0F0624", "#261052", "#C084FC", "#34D399", 8.8, 250.0]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
flipClicks = viz.button("gf_flip", label: "🔄 قلب الجاذبية (أرض ↔ سقف)")
nextClicks = viz.button("gf_next", label: "⏭️ النفق التالي")
resetClicks = viz.button("gf_reset", label: "🔄 رحلة جديدة")

var lastFlip = viz.state("lastFlip", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var wasDown = viz.state("wasDown", false)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hp = viz.state("hp", 4)
var distRun = viz.state("distRun", 0.0)
var gravDir = viz.state("gravDir", -1.0)
var py = viz.state("py", -2.5)
var pvy = viz.state("pvy", 0.0)
var hitCd = viz.state("hitCd", 0.0)
# saws: [x, lane(-1=floor, 1=ceil, 0=mid), radius]
var saws = viz.state("saws", [[4.2, -1, 0.72], [8.0, 1, 0.72], [11.8, -1, 0.72]])
var orbs = viz.state("orbs", [[3.0, 2.2], [6.8, -2.2], [10.4, 0.0]])
var trail = viz.state("trail", [[-3.4, -2.5], [-2.9, -2.5]])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    hp = 4
    distRun = 0.0
    gravDir = -1.0
    py = -2.5
    pvy = 0.0
    hitCd = 0.0
    saws = [[4.2, -1, 0.72], [8.0, 1, 0.72], [11.8, -1, 0.72]]
    orbs = [[3.0, 2.2], [6.8, -2.2], [10.4, 0.0]]
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hp = 4
    distRun = 0.0
    gravDir = -1.0
    py = -2.5
    pvy = 0.0
    saws = [[4.5, -1, 0.72], [8.3, 1, 0.72], [12.0, -1, 0.72]]
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = tunnelMeta(stage)
fCol = meta[3]
cCol = meta[4]
spd = meta[5]
goal = meta[6]

if not gameOver and not victory:
    if hitCd > 0.0:
        hitCd = hitCd - dt

    # Tap anywhere or button to flip gravity!
    var doFlip = false
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
        doFlip = true
    if ptr.down and not wasDown:
        doFlip = true
    wasDown = ptr.down
    if flipClicks > lastFlip:
        lastFlip = flipClicks
        doFlip = true

    if doFlip:
        gravDir = -gravDir
        pvy = gravDir * 2.5
        audio.sfx("jump", volume: 0.65, pitch: if gravDir > 0.0: 1.4 else: 0.9)

    # Magnetic tunnel gravity physics (floor y = -2.55, ceiling y = 2.55)
    pvy = pvy + gravDir * 28.0 * dt
    py = py + pvy * dt
    if py < -2.55:
        py = -2.55
        pvy = 0.0
    if py > 2.55:
        py = 2.55
        pvy = 0.0

    distRun = distRun + spd * dt
    score = score + 1

    # Update polarity trail
    var nextTr = []
    var ti = 0
    while ti < trail.length:
        pt = trail[ti]
        nx = pt[0] - spd * dt
        if nx > -5.6:
            nextTr.add([nx, pt[1]])
        ti = ti + 1
    nextTr.add([-2.9, py])
    if nextTr.length > 12:
        var trimmed = []
        var tj = nextTr.length - 12
        while tj < nextTr.length:
            trimmed.add(nextTr[tj])
            tj = tj + 1
        nextTr = trimmed
    trail = nextTr

    # Update spinning plasma saws
    var nextSaws = []
    var si = 0
    while si < saws.length:
        sw = saws[si]
        var sx = sw[0] - spd * dt
        var lane = sw[1]
        sy = if lane == -1: -2.65 else: (if lane == 1: 2.65 else: 0.0)
        if hitCd <= 0.0:
            dx = sx - (-2.9)
            dy = sy - py
            rr = sw[2] + 0.36
            if dx * dx + dy * dy < rr * rr:
                hp = hp - 1
                hitCd = 0.9
                audio.sfx("crash", volume: 0.78)
        if sx < -6.3:
            sx = 6.6 + ((clk.frame + si * 17) % 28) * 0.1
            mPick = (clk.frame + si + stage) % (if stage >= 3: 3 else: 2)
            lane = if mPick == 0: -1 else: (if mPick == 1: 1 else: 0)
        nextSaws.add([sx, lane, sw[2]])
        si = si + 1
    saws = nextSaws

    # Update quantum orbs
    var nextOrbs = []
    var oi = 0
    while oi < orbs.length:
        ob = orbs[oi]
        var ox = ob[0] - spd * dt
        var oy = ob[1]
        dxo = ox - (-2.9)
        dyo = oy - py
        if dxo * dxo + dyo * dyo < 0.72:
            score = score + 160
            ox = 6.5 + ((clk.frame + oi * 19) % 30) * 0.1
            oy = if (clk.frame + oi) % 2 == 0: 2.35 else: -2.35
            audio.sfx("coin", volume: 0.7, pitch: 1.3)
        else if ox < -6.1:
            ox = 6.5 + ((clk.frame + oi * 13) % 28) * 0.1
            oy = if (clk.frame + oi) % 2 == 0: 2.35 else: -2.35
        nextOrbs.add([ox, oy])
        oi = oi + 1
    orbs = nextOrbs

    if distRun >= goal:
        score = score + 500
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            distRun = 0.0
            hp = if hp < 4: hp + 1 else: 4
            audio.sfx("levelup", volume: 0.85)

    if hp <= 0:
        gameOver = true
        audio.sfx("explosion", volume: 0.85)

viz.setState("lastFlip", lastFlip)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("wasDown", wasDown)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hp", hp)
viz.setState("distRun", distRun)
viz.setState("gravDir", gravDir)
viz.setState("py", py)
viz.setState("pvy", pvy)
viz.setState("hitCd", hitCd)
viz.setState("saws", saws)
viz.setState("orbs", orbs)
viz.setState("trail", trail)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "🌀 عدّاء انقلاب الجاذبية — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -4.8, 4.8], touch: true)
scene.rect("tunnel", 0.0, 0.0, 11.5, 9.5, radius: 0.24, fillGradient: [meta[1], meta[2], meta[1]], stroke: fCol + "55", strokeWidth: 1.5)

# Scrolling sci-fi tunnel rib arches
var ar = 0
while ar < 6:
    ax = 5.8 - (((distRun * 0.85 + ar * 2.1) % 12.2))
    scene.segment("rib_{ar}", [ax, -3.1], [ax, 3.1], color: fCol + "28", strokeWidth: 2.2)
    ar = ar + 1

# Glowing Magnetic Floor & Ceiling Rails
scene.rect("ceil", 0.0, 3.65, 11.5, 1.15, radius: 0.14, fillGradient: ["#1E293B", "#0F172A"], stroke: cCol, strokeWidth: 2.4, glow: true)
scene.rect("floor", 0.0, -3.65, 11.5, 1.15, radius: 0.14, fillGradient: ["#1E293B", "#0F172A"], stroke: fCol, strokeWidth: 2.4, glow: true)

# Spinning Plasma Saws
var si2 = 0
while si2 < saws.length:
    sw = saws[si2]
    sx = sw[0]
    sy = if sw[1] == -1: -2.65 else: (if sw[1] == 1: 2.65 else: 0.0)
    rr = sw[2]
    var pts = []
    var k = 0
    while k < 12:
        ka = clk.time * 7.5 + k * 0.5236
        kr = if k % 2 == 0: rr else: rr * 0.62
        pts.add([sx + math.cos(ka) * kr, sy + math.sin(ka) * kr])
        k = k + 1
    scene.polygon("saw_{si2}", pts, stroke: "#FEF08A", fillGradient: ["#FB7185", "#9F1239"], strokeWidth: 1.8, glow: true, dropShadow: true, closed: true)
    scene.circle("sawc_{si2}", [sx, sy], 0.22, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#FDE047", "#E11D48"], glow: true)
    si2 = si2 + 1

# Quantum Orbs
var oi2 = 0
while oi2 < orbs.length:
    ob = orbs[oi2]
    scene.circle("ob_{oi2}", [ob[0], ob[1]], 0.28, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#34D399", "#047857"], glow: true, dropShadow: true)
    oi2 = oi2 + 1

# Polarity Trail & Gravity-Flipping Cyber Bot
botCol = if hitCd > 0.0: "#FB7185" else: (if gravDir < 0.0: fCol else: cCol)
if trail.length >= 2:
    scene.curve("tr", trail, gradient: [botCol + "22", botCol, "#FFFFFF"], strokeWidth: 4.5, glow: true)
scene.circle("bot", [-2.9, py], 0.44, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", botCol, "#0F172A"], glow: true, dropShadow: true)

# Progress Bar
pFrac = if distRun / goal > 1.0: 1.0 else: distRun / goal
scene.rect("pg_bg", 0.0, 4.42, 8.2, 0.28, radius: 0.12, fillGradient: ["#1E293B", "#0F172A"], stroke: fCol, strokeWidth: 1.2)
if pFrac > 0.02:
    pw = 8.0 * pFrac
    scene.rect("pg_fg", -4.0 + pw * 0.5, 4.42, pw, 0.18, radius: 0.08, fillGradient: ["#FFFFFF", fCol, cCol], stroke: "#00000000", glow: true)

if victory:
    scene.rect("wbox", 0.0, 0.0, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.1], "🏆 عبرت جميع الأنفاق الكمومية الخمسة! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.0, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.1], "💥 اصطدمت بمناشير البلازما — اضغط رحلة جديدة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("gf_h", [0.0, -4.42], "انقر في أي مكان لقلب الجاذبية فوراً بين الأرضية والسقف وتفادي مناشير البلازما!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("النفق", "{stage}/5", color: fCol)
scene.readout("المسافة", "{distRun.round()}/{goal.round()}m", color: cCol)
scene.readout("الطاقة", "{hp}/4 ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 12. FRUIT BLADE SLASH — Drag Glowing Katana Trail to Slice 3D Fruits vs Bombs
// ============================================================================

QudsWorkspace buildFruitBladeSlashWorkspace() => QudsWorkspace(
      name: 'game_fruit_blade_slash',
      packageName: 'game_fruit_blade_slash',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_fruit_blade_slash",
  "titleAr": "سيف الفواكه المتوهجة",
  "titleEn": "Fruit Blade Slash",
  "genre": "racingPlatformer",
  "stages": [
    {"id": 1, "wave": "موجة الصيف الذهبي", "target": 8},
    {"id": 2, "wave": "بستان النيون", "target": 12},
    {"id": 3, "wave": "عاصفة الحمضيات", "target": 15},
    {"id": 4, "wave": "مهرجان الساموراي", "target": 18},
    {"id": 5, "wave": "التحدي الأسطوري", "target": 22}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

dojoMeta(s: int) -> List:
    # [title, bg1, bg2, bladeCol, targetSlices, spawnMod]
    if s == 1:
        return ["الموجة 1 · صيف الساموراي", "#0D0B21", "#1E1642", "#38BDF8", 8, 44]
    if s == 2:
        return ["الموجة 2 · بستان النيون", "#06181A", "#0D3538", "#34D399", 12, 38]
    if s == 3:
        return ["الموجة 3 · عاصفة الحمضيات", "#1C0E06", "#3A1C0A", "#FDE047", 15, 33]
    if s == 4:
        return ["الموجة 4 · مهرجان الشفق", "#1E0714", "#400D2B", "#F472B6", 18, 28]
    return ["الموجة 5 · التحدي الأسطوري", "#120626", "#2B0D54", "#C084FC", 22, 24]

fruitColors(kind: int) -> List:
    # [light, dark, stroke]
    if kind == 0:
        return ["#FB7185", "#9F1239", "#FDA4AF"]
    if kind == 1:
        return ["#FB923C", "#C2410C", "#FED7AA"]
    if kind == 2:
        return ["#4ADE80", "#15803D", "#BBF7D0"]
    if kind == 3:
        return ["#FDE047", "#B45309", "#FEF08A"]
    return ["#C084FC", "#6B21A8", "#E9D5FF"]

clk = viz.animate(fps: 60)
ptr = viz.pointer()
slashClicks = viz.button("fb_slash", label: "⚔️ ضربة الساموراي الخاطفة")
nextClicks = viz.button("fb_next", label: "⏭️ الموجة التالية")
resetClicks = viz.button("fb_reset", label: "🔄 جولة جديدة")

var lastSlash = viz.state("lastSlash", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var sliced = viz.state("sliced", 0)
var combo = viz.state("combo", 0)
var lives = viz.state("lives", 4)
# items: [x, y, vx, vy, radius, kind(0..4 fruit, 9=bomb)]
var items = viz.state("items", [[-2.4, -3.6, 1.3, 9.8, 0.62, 0], [0.2, -4.4, -0.4, 10.4, 0.62, 2], [2.5, -3.9, -1.2, 9.6, 0.62, 3]])
var halves = viz.state("halves", [])
var splashes = viz.state("splashes", [])
var bladePts = viz.state("bladePts", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    sliced = 0
    combo = 0
    lives = 4
    items = []
    halves = []
    splashes = []
    bladePts = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    sliced = 0
    combo = 0
    lives = 4
    items = []
    halves = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

meta = dojoMeta(stage)
bladeCol = meta[3]
targetSlices = meta[4]

# Samurai Sweep Button slices all safe fruits currently on screen (never hits bombs!)
if slashClicks > lastSlash and not gameOver and not victory:
    lastSlash = slashClicks
    bladePts = [[-5.0, -1.2], [-1.8, 1.4], [1.8, -0.4], [5.0, 2.2]]
    var kept = []
    var si = 0
    var hitsNow = 0
    while si < items.length:
        it = items[si]
        if it[5] != 9:
            hitsNow = hitsNow + 1
            sliced = sliced + 1
            score = score + 140
            fc = fruitColors(it[5])
            splashes.add([it[0], it[1], 0.35, fc[0]])
            halves.add([it[0] - 0.2, it[1], it[2] - 1.8, it[3] + 1.2, fc[0], fc[1]])
            halves.add([it[0] + 0.2, it[1], it[2] + 1.8, it[3] + 1.2, fc[0], fc[1]])
        else:
            kept.add(it)
        si = si + 1
    items = kept
    if hitsNow > 0:
        combo = combo + hitsNow
    audio.sfx("laser", volume: 0.75, pitch: 1.5)

if not gameOver and not victory:
    # Track glowing katana blade trail while dragging
    if ptr.down or ptr.taps > 0:
        bladePts.add([ptr.x, ptr.y])
        if bladePts.length > 9:
            var tr = []
            var bi = bladePts.length - 9
            while bi < bladePts.length:
                tr.add(bladePts[bi])
                bi = bi + 1
            bladePts = tr
    else if bladePts.length > 0:
        var tr2 = []
        var bi2 = 1
        while bi2 < bladePts.length:
            tr2.add(bladePts[bi2])
            bi2 = bi2 + 1
        bladePts = tr2

    # Launch glowing 3D fruits & occasional black bombs from bottom
    if clk.frame % meta[5] == 8:
        lx = -3.8 + ((clk.frame * 29 + stage * 13) % 76) * 0.1
        vx = -lx * 0.42 + (((clk.frame % 5) - 2) * 0.4)
        vy = 9.4 + (clk.frame % 4) * 0.6
        isBomb = (clk.frame + stage) % 6 == 0
        kind = if isBomb: 9 else: ((clk.frame + stage) % 5)
        rad = if isBomb: 0.56 else: 0.62
        items.add([lx, -5.6, vx, vy, rad, kind])

    # Update launched fruits & bombs + Katana slash detection
    var nextItems = []
    var ii = 0
    while ii < items.length:
        it = items[ii]
        nx = it[0] + it[2] * dt
        ny = it[1] + it[3] * dt
        nvy = it[3] - 9.8 * dt
        var alive = ny > -6.2
        if alive and ptr.down:
            dx = nx - ptr.x
            dy = ny - ptr.y
            hitR = it[4] + 0.45
            if dx * dx + dy * dy < hitR * hitR:
                alive = false
                if it[5] == 9:
                    lives = lives - 1
                    combo = 0
                    splashes.add([nx, ny, 0.5, "#FB7185"])
                    audio.sfx("explosion", volume: 0.85)
                else:
                    sliced = sliced + 1
                    combo = combo + 1
                    score = score + 100 + combo * 15
                    fc = fruitColors(it[5])
                    splashes.add([nx, ny, 0.35, fc[0]])
                    halves.add([nx - 0.25, ny, it[2] - 2.0, nvy + 1.5, fc[0], fc[1]])
                    halves.add([nx + 0.25, ny, it[2] + 2.0, nvy + 1.5, fc[0], fc[1]])
                    audio.sfx("coin", volume: 0.65, pitch: 1.05 + (combo % 6) * 0.08)
        if alive:
            nextItems.add([nx, ny, it[2], nvy, it[4], it[5]])
        ii = ii + 1
    items = nextItems

    # Update sliced tumbling fruit halves
    var nextHalves = []
    var hi = 0
    while hi < halves.length:
        hf = halves[hi]
        hx = hf[0] + hf[2] * dt
        hy = hf[1] + hf[3] * dt
        hvy = hf[3] - 11.5 * dt
        if hy > -6.0:
            nextHalves.add([hx, hy, hf[2], hvy, hf[4], hf[5]])
        hi = hi + 1
    halves = nextHalves

    if sliced >= targetSlices:
        score = score + 500
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            sliced = 0
            lives = if lives < 4: lives + 1 else: 4
            items = []
            audio.sfx("levelup", volume: 0.85)

    if lives <= 0:
        gameOver = true
        audio.sfx("crash", volume: 0.9)

# Update juicy splash rings
var nextSpl = []
var spi = 0
while spi < splashes.length:
    sp = splashes[spi]
    nr = sp[2] + dt * 4.2
    if nr < 1.6:
        nextSpl.add([sp[0], sp[1], nr, sp[3]])
    spi = spi + 1
splashes = nextSpl

viz.setState("lastSlash", lastSlash)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("sliced", sliced)
viz.setState("combo", combo)
viz.setState("lives", lives)
viz.setState("items", items)
viz.setState("halves", halves)
viz.setState("splashes", splashes)
viz.setState("bladePts", bladePts)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "⚔️ سيف الفواكه المتوهجة — {meta[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -5.6, 5.8], touch: true)
scene.rect("dojo", 0.0, 0.1, 11.5, 11.3, radius: 0.24, fillGradient: [meta[1], meta[2], "#050712"], stroke: bladeCol + "55", strokeWidth: 1.6)

# Radiant Moon, Dojo Roof Beam, Lanterns & Drifting Sakura Petals
scene.circle("moon", [3.2, 3.6], 1.1, stroke: "#FEF08A44", fillGradient: ["#FFFFFF", "#FEF08A", "#D9770644"], glow: true)
scene.rect("beam", 0.0, 5.25, 11.2, 0.36, radius: 0.1, fillGradient: ["#3B1D14", "#1C0D08"], stroke: "#F59E0B66", strokeWidth: 1.4)
scene.circle("lanL", [-3.9, 4.45], 0.36, stroke: "#FDE047", fillGradient: ["#FFFFFF", "#FB7185", "#9F1239"], glow: true)
scene.circle("lanR", [3.9, 4.45], 0.36, stroke: "#FDE047", fillGradient: ["#FFFFFF", "#FB7185", "#9F1239"], glow: true)
var pk = 0
while pk < 10:
    pxp = (((clk.time * 0.9 + pk * 1.4) % 10.8) - 5.4)
    pyp = 5.0 - (((clk.time * 0.65 + pk * 1.15) % 10.2))
    scene.circle("sak_{pk}", [pxp, pyp], 0.08, stroke: "#00000000", fill: "#F9A8D488")
    pk = pk + 1

# Sliced Fruit Halves
var hi2 = 0
while hi2 < halves.length:
    hf = halves[hi2]
    scene.circle("hf_{hi2}", [hf[0], hf[1]], 0.34, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", hf[4], hf[5]], glow: true)
    hi2 = hi2 + 1

# Flying 3D Gradient Fruits & Spiked Black Bombs
var ii2 = 0
while ii2 < items.length:
    it = items[ii2]
    if it[5] == 9:
        scene.circle("bm_{ii2}", [it[0], it[1]], it[4], stroke: "#FB7185", fillGradient: ["#475569", "#0F172A", "#000000"], strokeWidth: 2.2, glow: true, dropShadow: true)
        scene.curve("bf_{ii2}", [[it[0], it[1] + it[4]], [it[0] + 0.25, it[1] + it[4] + 0.45]], gradient: ["#F97316", "#FDE047"], strokeWidth: 3.2, glow: true, showHead: true)
        scene.label("bl_{ii2}", [it[0], it[1]], "💣", color: "#FB7185", fontSize: 13.0, bold: true, align: "center")
    else:
        fc = fruitColors(it[5])
        scene.circle("fr_{ii2}", [it[0], it[1]], it[4], stroke: fc[2], fillGradient: ["#FFFFFF", fc[0], fc[1]], strokeWidth: 2.0, glow: true, dropShadow: true)
        scene.polygon("lf_{ii2}", [[it[0], it[1] + it[4] - 0.05], [it[0] + 0.26, it[1] + it[4] + 0.26], [it[0] + 0.05, it[1] + it[4] + 0.34]], stroke: "#86EFAC", fillGradient: ["#4ADE80", "#15803D"], closed: true)
    ii2 = ii2 + 1

# Juicy Splash Rings
var spi2 = 0
while spi2 < splashes.length:
    sp = splashes[spi2]
    scene.circle("spl_{spi2}", [sp[0], sp[1]], sp[2], stroke: sp[3], strokeWidth: 2.8, glow: true)
    spi2 = spi2 + 1

# Glowing Katana Blade Trail
if bladePts.length >= 2:
    scene.curve("katana", bladePts, gradient: [bladeCol + "22", bladeCol, "#FFFFFF"], strokeWidth: 5.5, glow: true, showHead: true)

if victory:
    scene.rect("wbox", 0.0, 0.2, 9.4, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.3], "🏆 أستاذ سيف الفواكه عبر الموجات الخمس! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else if gameOver:
    scene.rect("lbox", 0.0, 0.2, 9.0, 2.0, radius: 0.28, fillGradient: ["#2E0B1AEE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("ltxt", [0.0, 0.3], "💣 انفجرت القنابل — اضغط جولة جديدة للمحاولة", color: "#FDA4AF", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("fb_h", [0.0, -5.18], "اسحب إصبعك كالسيف لقطع الفواكه المتوهجة وتجنّب القنابل السوداء!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الموجة", "{stage}/5", color: bladeCol)
scene.readout("القطع", "{sliced}/{targetSlices} 🍉", color: "#34D399")
scene.readout("الكومبو", "x{combo}", color: "#FDE047")
scene.readout("الأرواح", "{lives}/4 ❤️", color: "#FB7185")
scene.readout("النقاط", score, color: "#38BDF8")
scene.render()
''',
      },
    );

// ============================================================================
// 13. RHYTHM BEAT TAP — 5 Tempos, 4-Lane Glowing Notes, Perfect/Combo & Audio
// ============================================================================

QudsWorkspace buildRhythmBeatTapWorkspace() => QudsWorkspace(
      name: 'game_rhythm_beat_tap',
      packageName: 'game_rhythm_beat_tap',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "id": "game_rhythm_beat_tap",
  "titleAr": "إيقاع الأضواء",
  "titleEn": "Rhythm Beat Tap",
  "genre": "racingPlatformer",
  "stages": [
    {"id": 1, "tempo": "نبض الشفق 96 BPM", "target": 10},
    {"id": 2, "tempo": "إيقاع النيون 112 BPM", "target": 14},
    {"id": 3, "tempo": "موجة السايبر 128 BPM", "target": 18},
    {"id": 4, "tempo": "برق الإيقاع 144 BPM", "target": 22},
    {"id": 5, "tempo": "سيمفونية الأسطورة 160 BPM", "target": 26}
  ]
}
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math

tempoMeta(s: int) -> List:
    # [title, bg1, bg2, accent, fallSpd, spawnMod, targetHits]
    if s == 1:
        return ["الإيقاع 1 · نبض الشفق (96 BPM)", "#06091A", "#121B3D", "#38BDF8", 4.0, 38, 10]
    if s == 2:
        return ["الإيقاع 2 · موجة النيون (112 BPM)", "#140A1E", "#2C1442", "#E879F9", 4.7, 33, 14]
    if s == 3:
        return ["الإيقاع 3 · نبض الزمرد (128 BPM)", "#041614", "#0A332D", "#34D399", 5.4, 28, 18]
    if s == 4:
        return ["الإيقاع 4 · برق الإيقاع (144 BPM)", "#1C0D06", "#3B1B0A", "#FBBF24", 6.1, 24, 22]
    return ["الإيقاع 5 · سيمفونية الأسطورة (160 BPM)", "#1A0512", "#3B0B2A", "#FB7185", 6.9, 20, 26]

laneX(lane: int) -> double:
    return -3.15 + lane * 2.1

laneColor(lane: int) -> String:
    if lane == 0:
        return "#38BDF8"
    if lane == 1:
        return "#E879F9"
    if lane == 2:
        return "#FDE047"
    return "#34D399"

lanePitch(lane: int) -> double:
    if lane == 0:
        return 0.85
    if lane == 1:
        return 1.05
    if lane == 2:
        return 1.25
    return 1.50

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextClicks = viz.button("rb_next", label: "⏭️ الإيقاع التالي")
resetClicks = viz.button("rb_reset", label: "🔄 معزوفة جديدة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var wasDown = viz.state("wasDown", false)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var combo = viz.state("combo", 0)
var hits = viz.state("hits", 0)
var judgeTxt = viz.state("judgeTxt", "🎵 اضغط المسار عند وصول النغمة!")
var judgeCol = viz.state("judgeCol", "#38BDF8")
var judgeTimer = viz.state("judgeTimer", 0.0)
var laneFlash = viz.state("laneFlash", [0.0, 0.0, 0.0, 0.0])
# notes: [lane(0..3), y]
var notes = viz.state("notes", [[0, 4.2], [1, 2.0], [2, -0.2]])
var victory = viz.state("victory", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    combo = 0
    hits = 0
    judgeTxt = "🎵 اضغط المسار عند وصول النغمة!"
    judgeCol = "#38BDF8"
    judgeTimer = 0.0
    laneFlash = [0.0, 0.0, 0.0, 0.0]
    notes = [[0, 4.2], [1, 2.0], [2, -0.2]]
    victory = false
    audio.sfx("launch", volume: 0.7)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hits = 0
    combo = 0
    notes = [[0, 4.4], [2, 2.2], [3, 0.2]]
    victory = false
    audio.sfx("levelup", volume: 0.8)

meta = tempoMeta(stage)
acc = meta[3]
fallSpd = meta[4]
spawnMod = meta[5]
targetHits = meta[6]
hitLineY = -3.65

if not victory:
    if judgeTimer > 0.0:
        judgeTimer = judgeTimer - dt
    var fl = 0
    while fl < 4:
        if laneFlash[fl] > 0.0:
            laneFlash[fl] = laneFlash[fl] - dt * 3.5
            if laneFlash[fl] < 0.0:
                laneFlash[fl] = 0.0
        fl = fl + 1

    # Spawn musical beat notes on tempo rhythm
    if clk.frame % spawnMod == 6:
        newLane = ((clk.frame ~/ spawnMod) * 3 + stage) % 4
        notes.add([newLane, 5.5])

    # Detect lane tap (maps pointer X across the 4 neon lanes)
    var tappedLane = -1
    var tapX = 0.0
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
        tapX = ptr.tapX
        tappedLane = if tapX < -2.1: 0 else: (if tapX < 0.0: 1 else: (if tapX < 2.1: 2 else: 3))
    else if ptr.down and not wasDown:
        tapX = ptr.x
        tappedLane = if tapX < -2.1: 0 else: (if tapX < 0.0: 1 else: (if tapX < 2.1: 2 else: 3))
    wasDown = ptr.down

    # Evaluate hit timing against closest note in tapped lane
    if tappedLane >= 0:
        laneFlash[tappedLane] = 1.0
        var bestIdx = -1
        var bestDist = 99.0
        var ni = 0
        while ni < notes.length:
            nt = notes[ni]
            if nt[0] == tappedLane:
                d = (nt[1] - hitLineY).abs()
                if d < bestDist:
                    bestDist = d
                    bestIdx = ni
            ni = ni + 1
        if bestIdx >= 0 and bestDist < 1.35:
            var remaining = []
            var nj = 0
            while nj < notes.length:
                if nj != bestIdx:
                    remaining.add(notes[nj])
                nj = nj + 1
            notes = remaining
            hits = hits + 1
            combo = combo + 1
            if bestDist < 0.48:
                score = score + 150 + combo * 10
                judgeTxt = "✨ PERFECT! x{combo}"
                judgeCol = "#FDE047"
                audio.sfx("success", volume: 0.72, pitch: lanePitch(tappedLane))
            else if bestDist < 0.92:
                score = score + 100 + combo * 5
                judgeTxt = "⚡ GREAT! x{combo}"
                judgeCol = "#34D399"
                audio.sfx("coin", volume: 0.65, pitch: lanePitch(tappedLane))
            else:
                score = score + 60
                judgeTxt = "👍 GOOD!"
                judgeCol = "#38BDF8"
                audio.sfx("click", volume: 0.55, pitch: lanePitch(tappedLane))
            judgeTimer = 0.85
        else:
            combo = 0
            judgeTxt = "✖ أخطأت التوقيت"
            judgeCol = "#FB7185"
            judgeTimer = 0.6
            audio.sfx("paddle", volume: 0.35, pitch: 0.6)

    # Advance falling notes
    var nextNotes = []
    var nk = 0
    while nk < notes.length:
        nt = notes[nk]
        ny = nt[1] - fallSpd * dt
        if ny < -5.2:
            combo = 0
        else:
            nextNotes.add([nt[0], ny])
        nk = nk + 1
    notes = nextNotes

    if hits >= targetHits:
        score = score + 600
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            hits = 0
            notes = [[0, 4.4], [2, 2.2]]
            judgeTxt = "🎶 ترقية للإيقاع التالي!"
            judgeCol = "#FDE047"
            judgeTimer = 1.4
            audio.sfx("levelup", volume: 0.85)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("wasDown", wasDown)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("combo", combo)
viz.setState("hits", hits)
viz.setState("judgeTxt", judgeTxt)
viz.setState("judgeCol", judgeCol)
viz.setState("judgeTimer", judgeTimer)
viz.setState("laneFlash", laneFlash)
viz.setState("notes", notes)
viz.setState("victory", victory)

scene = viz.scene(title: "🎵 إيقاع الأضواء — {meta[0]}", grid: false, axes: false, bounds: [-5.4, 5.4, -5.6, 5.8], touch: true)
scene.rect("stage_bg", 0.0, 0.1, 10.7, 11.3, radius: 0.26, fillGradient: [meta[1], meta[2], "#020617"], stroke: acc + "55", strokeWidth: 1.8)

# Pulsing neon music equalizer bars at top
var eq = 0
while eq < 8:
    ex = -3.85 + eq * 1.1
    eh = 0.45 + 0.48 * (math.sin(clk.time * (5.0 + stage) + eq * 0.9) + 1.0) * 0.5
    scene.rect("eq_{eq}", ex, 4.95, 0.65, eh, radius: 0.10, fillGradient: [laneColor(eq % 4), "#0F172A"], stroke: "#FFFFFF33", glow: true)
    eq = eq + 1

# 4 Glowing Neon Music Lanes + Hit Receptors
var ln = 0
while ln < 4:
    lx = laneX(ln)
    lc = laneColor(ln)
    flVal = laneFlash[ln]
    scene.rect("ln_{ln}", lx, -0.1, 1.82, 8.9, radius: 0.16, fillGradient: [if flVal > 0.2: lc + "44" else: "#0F172ACC", "#020617CC"], stroke: lc + "66", strokeWidth: 1.6)
    scene.circle("rec_{ln}", [lx, hitLineY], if flVal > 0.2: 0.68 else: 0.56, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", lc, "#0F172A"], strokeWidth: 2.2, glow: true, dropShadow: true)
    if flVal > 0.2:
        scene.curve("beam_{ln}", [[lx, hitLineY], [lx, 4.2]], gradient: [lc, "#FFFFFF00"], strokeWidth: 8.0, glow: true)
    ln = ln + 1

# Glowing Horizontal Hit Receptor Line
scene.curve("hit_bar", [[-4.3, hitLineY], [4.3, hitLineY]], gradient: ["#38BDF8", "#E879F9", "#FDE047", "#34D399"], strokeWidth: 3.4, glow: true)

# Falling Glowing Beat Notes
var ni2 = 0
while ni2 < notes.length:
    nt = notes[ni2]
    nx = laneX(nt[0])
    ny = nt[1]
    nc = laneColor(nt[0])
    scene.rect("nt_{ni2}", nx, ny, 1.48, 0.54, radius: 0.22, fillGradient: ["#FFFFFF", nc, "#0F172A"], stroke: "#FFFFFF", strokeWidth: 1.8, glow: true, dropShadow: true)
    ni2 = ni2 + 1

# Judgment Banner
if victory:
    scene.rect("wbox", 0.0, 0.4, 9.2, 2.0, radius: 0.28, fillGradient: ["#1E1B4BEE", "#0F172AEE"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)
    scene.label("wtxt", [0.0, 0.5], "🏆 أبدعت في جميع الإيقاعات الخمسة! النقاط: {score}", color: "#FDE047", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("jdg", [0.0, 3.85], judgeTxt, color: judgeCol, fontSize: 13.5, bold: true, align: "center", bg: "#0F172ACC")
    scene.label("rb_h", [0.0, -5.05], "انقر على أحد المسارات الأربعة لحظة مرور النغمة المضيئة فوق الدائرة!", color: "#CBD5E1", fontSize: 10.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("الإيقاع", "{stage}/5", color: acc)
scene.readout("النغمات", "{hits}/{targetHits} 🎵", color: "#34D399")
scene.readout("الكومبو", "x{combo}", color: "#FDE047")
scene.readout("النقاط", score, color: "#38BDF8")
scene.render()
''',
      },
    );

// ============================================================================
// EXPORTED PACK LIST (13 GAMES: 8 Action/Space + 5 Racing/Platformer)
// ============================================================================

final List<StudioProjectTemplate> actionAndRacingGamePackTemplates = [
  // ---- Action & Space (8) ----
  StudioProjectTemplate(
    id: 'game_nebula_boss_rush',
    nameAr: '👑 معركة زعماء السديم (5 زعماء كونيين)',
    nameEn: 'Nebula Boss Rush (5 Cosmic Bosses)',
    subtitleAr:
        '5 زعماء فضائيين بشريط صحة ودروع مدارية وأشعة ليزر مرحلية ونبضة Nova',
    subtitleEn:
        '5 cosmic bosses with HP bar, orbit shields, phase lasers & Nova bomb',
    icon: Icons.whatshot_rounded,
    accentColor: const Color(0xFFC084FC),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildNebulaBossRushWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_cyber_tank_arena',
    nameAr: '🛡️ دبابات الساحة الليزرية (5 ساحات)',
    nameEn: 'Cyber Tank Arena (5 Neon Arenas)',
    subtitleAr:
        'توجيه باللمس + قذائف بلازما مرتدة عن الجدران ضد دبابات ذكاء اصطناعي',
    subtitleEn:
        'Touch steer + tap to fire ricocheting plasma shells vs AI enemy tanks',
    icon: Icons.security_rounded,
    accentColor: const Color(0xFF38BDF8),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildCyberTankArenaWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_asteroid_miner_pro',
    nameAr: '☄️ صائد الكويكبات العملاقة (5 أحزمة)',
    nameEn: 'Asteroid Miner Pro (5 Asteroid Belts)',
    subtitleAr:
        'مركبة دفع 360° · شطر الكويكبات البلورية العملاقة وجمع الجواهر المتوهجة',
    subtitleEn:
        '360° thruster ship · split giant crystal asteroids & collect glowing gems',
    icon: Icons.diamond_rounded,
    accentColor: const Color(0xFF7DD3FC),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildAsteroidMinerProWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_photon_invaders',
    nameAr: '👾 غزاة الفوتون (5 تشكيلات فضائية)',
    nameEn: 'Photon Invaders (5 Formation Stages)',
    subtitleAr:
        '5 موجات غزاة بتشكيلات متصاعدة · دروع بلازما مضيئة · أطباق طائرة وليزر ثلاثي',
    subtitleEn:
        '5 formation stages · glowing plasma shields · diving UFOs & laser barrages',
    icon: Icons.rocket_rounded,
    accentColor: const Color(0xFF818CF8),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildPhotonInvadersWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_missile_shield_cmd',
    nameAr: '🛡️ درع الدفاع الجوي (5 موجات)',
    nameEn: 'Missile Shield Command (5 Waves)',
    subtitleAr:
        'انقر السماء لتفجير قباب EMP المتوهجة وحماية 4 مدن ذات قباب ذهبية',
    subtitleEn:
        'Tap sky to detonate glowing EMP domes protecting 4 golden-domed cities',
    icon: Icons.shield_rounded,
    accentColor: const Color(0xFFFBBF24),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildMissileShieldCmdWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_helicopter_rescue',
    nameAr: '🚁 مهمة الإنقاذ الجوي (5 وديان وعواصف)',
    nameEn: 'Helicopter Rescue (5 Canyon/Storm Stages)',
    subtitleAr:
        'قُد مروحية الإنقاذ وسط الرياح والقمم · التقط رواد الفضاء واهبط على مهبط H',
    subtitleEn:
        'Pilot glowing rescue chopper · pick up stranded astronauts & land at helipad',
    icon: Icons.flight_rounded,
    accentColor: const Color(0xFFF59E0B),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildHelicopterRescueWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_sub_sonar_hunt',
    nameAr: '🌊 غواصة الأعماق السونارية (5 خنادق بحرية)',
    nameEn: 'Sub Sonar Hunt (5 Ocean Trenches)',
    subtitleAr:
        'حلقات سونار كاشفة متوهجة · إطلاق طوربيدات · تفادي ألغام بحرية ووحوش الكراكن',
    subtitleEn:
        'Sweeping glowing sonar ring · torpedoes · sea mines & kraken drones',
    icon: Icons.radar_rounded,
    accentColor: const Color(0xFF2DD4BF),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildSubSonarHuntWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_laser_turret_360',
    nameAr: '🎯 البرج الدوار 360° (5 موجات أسراب)',
    nameEn: 'Laser Turret 360° (5 Swarm Waves)',
    subtitleAr:
        'صوّب برج البلازما 360° لحماية قلب النجم المتوهج من أسراب الدرون الهندسية',
    subtitleEn:
        'Aim 360° plasma turret protecting central glowing star core from geometric drones',
    icon: Icons.track_changes_rounded,
    accentColor: const Color(0xFFFB7185),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildLaserTurret360Workspace,
  ),

  // ---- Racing & Platformer (5) ----
  StudioProjectTemplate(
    id: 'game_cyber_runner_dash',
    nameAr: '⚡ عدّاء السايبر (5 مناطق سرعة)',
    nameEn: 'Cyber Runner Dash (5 Speed Zones)',
    subtitleAr:
        'قفز وقفز مزدوج فوق أشواك الليزر والفجوات وجمع حلقات الطاقة وسط أفق النيون',
    subtitleEn:
        'Double-jump over laser spikes & hover gaps collecting energy rings on neon skyline',
    icon: Icons.directions_run_rounded,
    accentColor: const Color(0xFF38BDF8),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.racingPlatformer,
    stagesCount: 5,
    builder: buildCyberRunnerDashWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_drift_circuit_pro',
    nameAr: '🏎️ سباق الحلبة والانجراف (5 حلبات نيون)',
    nameEn: 'Drift Circuit Pro (5 Glowing Circuits)',
    subtitleAr:
        'وجّه سيارة التيربو باللمس وانجرف حول بوابات العبور لإتمام اللفات قبل انتهاء الوقت',
    subtitleEn:
        'Steer turbo car around glowing checkpoints & beat lap targets across 5 circuits',
    icon: Icons.sports_motorsports_rounded,
    accentColor: const Color(0xFF10B981),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.racingPlatformer,
    stagesCount: 5,
    builder: buildDriftCircuitProWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_gravity_flip_run',
    nameAr: '🌀 عدّاء انقلاب الجاذبية (5 أنفاق كمومية)',
    nameEn: 'Gravity Flip Run (5 Sci-Fi Tunnels)',
    subtitleAr:
        'انقر لعكس الجاذبية فوراً بين الأرضية والسقف وتفادي مناشير البلازما الدوارة',
    subtitleEn:
        'Tap to flip floor<->ceiling gravity dodging spinning plasma saws across 5 tunnels',
    icon: Icons.swap_vert_rounded,
    accentColor: const Color(0xFFE879F9),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.racingPlatformer,
    stagesCount: 5,
    builder: buildGravityFlipRunWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_fruit_blade_slash',
    nameAr: '⚔️ سيف الفواكه المتوهجة (5 موجات)',
    nameEn: 'Fruit Blade Slash (5 Waves)',
    subtitleAr:
        'اسحب أثر السيف المتوهج لقطع الفواكه ثلاثية الأبعاد وتفادي القنابل السوداء',
    subtitleEn:
        'Drag glowing katana trail to slice flying 3D gradient fruits & dodge black bombs',
    icon: Icons.content_cut_rounded,
    accentColor: const Color(0xFFFB923C),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.racingPlatformer,
    stagesCount: 5,
    builder: buildFruitBladeSlashWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_rhythm_beat_tap',
    nameAr: '🎵 إيقاع الأضواء (5 إيقاعات موسيقية)',
    nameEn: 'Rhythm Beat Tap (5 Musical Tempos)',
    subtitleAr:
        '4 مسارات نيون ونغمات متساقطة · تقييم Perfect/Great وكومبو ومؤثرات صوتية',
    subtitleEn:
        '4-lane falling glowing music notes · Perfect/Combo scoring & pitched audio SFX',
    icon: Icons.music_note_rounded,
    accentColor: const Color(0xFF34D399),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.racingPlatformer,
    stagesCount: 5,
    builder: buildRhythmBeatTapWorkspace,
  ),
];
