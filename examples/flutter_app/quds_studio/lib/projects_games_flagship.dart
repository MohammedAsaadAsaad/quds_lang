/// Five Handcrafted, Visually Rich, Multi-Stage Flagship Games for Quds Studio:
/// 1. Star Vanguard Odyssey (5 Biomes + Multi-Phase Dreadnought Boss + Power-Ups)
/// 2. Prism Laser Citadel (5 Optical Ray-Tracing Puzzle Stages: Mirrors, Splitters & Portals)
/// 3. Quds Citadel Defense (5 Tower Defense Maps + 3 Upgradeable Towers + Siege Boss)
/// 4. Crystal Cavern Climber (5 Vertical Platformer Realms + Double-Jump + Moving Bridges)
/// 5. Golden Archer Siege (5 Ballistic Physics Fortresses + Wind + 3 Arrow Types + Barrels)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ============================================================================
// 1. STAR VANGUARD ODYSSEY — 5-Stage Sci-Fi Space Shooter + Boss Fight
// ============================================================================

QudsWorkspace buildStarVanguardOdysseyWorkspace() => QudsWorkspace(
      name: 'game_star_vanguard_odyssey',
      packageName: 'game_star_vanguard_odyssey',
      entryPoint: 'main.quds',
      files: {
        'assets/stages.json': '''{
  "title": "فرسان النجوم — Star Vanguard Odyssey",
  "stages": [
    {"id": 1, "name": "حزام الكويكبات الأزرق", "bg": "#060B1A", "nebula": "#1D4ED833", "accent": "#38BDF8", "boss": false, "target": 6},
    {"id": 2, "name": "سديم الزمرد", "bg": "#041414", "nebula": "#10B98133", "accent": "#34D399", "boss": false, "target": 8},
    {"id": 3, "name": "بوابة الشمس الذهبية", "bg": "#160D05", "nebula": "#F59E0B33", "accent": "#FBBF24", "boss": false, "target": 10},
    {"id": 4, "name": "العاصفة القرمزية", "bg": "#180612", "nebula": "#E11D4833", "accent": "#FB7185", "boss": false, "target": 12},
    {"id": 5, "name": "عرش الإمبراطور الآلي (الزعيم)", "bg": "#0E051E", "nebula": "#A855F738", "accent": "#C084FC", "boss": true, "target": 1}
  ]
}
''',
        'game/stages.quds':
            '''# Stage definitions, enemy formation spawners & biome palettes (5 stages)
use quds:math as math

stageInfo(stage: int) -> List:
    # [name, bgColor, nebulaColor, accentColor, ringColor, targetKills]
    if stage == 1:
        return ["المرحلة 1 · حزام الكويكبات الأزرق", "#050A18", "#2563EB2E", "#38BDF8", "#0EA5E955", 6]
    if stage == 2:
        return ["المرحلة 2 · سديم الزمرد", "#041412", "#10B9812E", "#34D399", "#05966955", 8]
    if stage == 3:
        return ["المرحلة 3 · بوابة الشمس الذهبية", "#160D04", "#F59E0B2E", "#FBBF24", "#D9770655", 10]
    if stage == 4:
        return ["المرحلة 4 · العاصفة القرمزية", "#180510", "#E11D482E", "#FB7185", "#BE123C55", 12]
    return ["المرحلة 5 · عرش الإمبراطور الآلي", "#0D041C", "#9333EA35", "#C084FC", "#A855F766", 1]

spawnWave(stage: int, seed: int) -> List:
    # Enemy record: [x, y, vx, vy, hp, maxHp, kind, phase]
    # kind: 0=asteroid, 1=scout, 2=interceptor, 3=cruiser, 9=dreadnought boss
    var out = []
    if stage == 5:
        out.add([0.0, 4.4, 1.8, 0.0, 48, 48, 9, 0.0])
        return out
    var count = 3 + stage
    if count > 6:
        count = 6
    var i = 0
    while i < count:
        frac = (i + 0.5) / count
        ex = -4.2 + frac * 8.4
        ey = 5.6 + (i % 2) * 1.45
        var kind = 1
        var hp = 2
        var vy = -1.15 - stage * 0.16
        var vx = math.sin(seed + i * 1.7) * (0.9 + stage * 0.22)
        if stage == 1 and i % 2 == 0:
            kind = 0
            hp = 2
        else if stage == 3 and i % 2 == 1:
            kind = 3
            hp = 4
            vy = -0.95
        else if stage >= 4:
            kind = if i % 2 == 0: 2 else: 3
            hp = if kind == 3: 5 else: 3
        out.add([ex, ey, vx, vy, hp, hp, kind, i * 1.1])
        i = i + 1
    return out
''',
        'game/art.quds':
            '''# Layered vector artwork renderer for Star Vanguard Odyssey
use quds:math as math

drawBackdrop(scene: Object, stage: int, t: double, info: List) -> void:
    bg = info[1]
    neb = info[2]
    acc = info[3]
    ring = info[4]
    # Deep space frame & atmospheric vignette
    scene.polygon("bg", [[-5.8, -6.8], [5.8, -6.8], [5.8, 7.2], [-5.8, 7.2]], stroke: "#1E293B", fill: bg, closed: true)
    # Drifting translucent nebula clouds
    nx1 = math.sin(t * 0.25 + stage) * 1.4 - 1.8
    ny1 = math.cos(t * 0.18 + stage) * 1.1 + 2.4
    scene.circle("neb1", [nx1, ny1], 3.3, stroke: "#00000000", fill: neb)
    scene.circle("neb2", [-nx1 + 1.2, ny1 - 4.2], 2.7, stroke: "#00000000", fill: neb)
    # Distant ringed planet silhouette unique per stage
    px = if stage % 2 == 0: 3.1 else: -3.2
    py = 4.6 - (stage % 3) * 0.6
    scene.circle("planet_glow", [px, py], 1.55, stroke: "#00000000", fill: neb)
    scene.circle("planet", [px, py], 0.95, stroke: acc, fill: "#0B1224")
    scene.arc("planet_ring", [px, py], 1.38, -0.35, 2.75, color: ring)
    # 3-layer parallax starfield
    var i = 0
    while i < 20:
        layer = (i % 3) + 1
        sx = ((i * 37.3 + stage * 19.0) % 10.6) - 5.3
        sy = 6.8 - (((t * (0.7 + layer * 0.85) + i * 1.73) % 13.4))
        col = if layer == 3: "#F8FAFC" else: (if layer == 2: acc else: "#64748B")
        rad = if layer == 3: 0.085 else: 0.055
        scene.circle("st_{i}", [sx, sy], rad, stroke: col, fill: col)
        i = i + 1

drawHeroShip(scene: Object, px: double, py: double, t: double, shield: int, powerLvl: int, hitFlash: double) -> void:
    # Glowing twin plasma thruster curves
    flick = 0.28 + 0.14 * math.sin(t * 36.0)
    scene.curve("thrL", [[px - 0.26, py - 0.52], [px - 0.28, py - 0.85 - flick], [px - 0.22, py - 1.25 - flick]], gradient: ["#F8FAFC", "#38BDF8", "#6366F1"], strokeWidth: 3.2, glow: true)
    scene.curve("thrR", [[px + 0.26, py - 0.52], [px + 0.28, py - 0.85 - flick], [px + 0.22, py - 1.25 - flick]], gradient: ["#F8FAFC", "#38BDF8", "#6366F1"], strokeWidth: 3.2, glow: true)
    # Outer wings with trim
    wingFill = if hitFlash > 0.0: "#FB7185" else: "#0F2942"
    wingStroke = if powerLvl >= 2: "#FBBF24" else: "#38BDF8"
    scene.polygon("hero_wings", [[px, py + 0.52], [px + 0.92, py - 0.36], [px + 0.72, py - 0.62], [px + 0.24, py - 0.34], [px - 0.24, py - 0.34], [px - 0.72, py - 0.62], [px - 0.92, py - 0.36]], stroke: wingStroke, fill: wingFill, closed: true)
    # Sleek center fuselage
    scene.polygon("hero_body", [[px, py + 0.88], [px + 0.30, py + 0.05], [px + 0.22, py - 0.56], [px - 0.22, py - 0.56], [px - 0.30, py + 0.05]], stroke: "#E2E8F0", fill: "#1E3A5F", closed: true)
    # Luminous glass cockpit canopy
    scene.polygon("hero_cockpit", [[px, py + 0.52], [px + 0.14, py + 0.12], [px, py - 0.08], [px - 0.14, py + 0.12]], stroke: "#7DD3FC", fill: "#38BDF8CC", closed: true)
    # Wingtip plasma emitters when upgraded
    if powerLvl >= 2:
        scene.circle("gunL", [px - 0.74, py - 0.26], 0.10, stroke: "#FDE047", fill: "#F59E0B")
        scene.circle("gunR", [px + 0.74, py - 0.26], 0.10, stroke: "#FDE047", fill: "#F59E0B")
    # Energy shield dome
    if shield > 0:
        shCol = if shield >= 2: "#34D399" else: "#38BDF8"
        scene.circle("hero_sh_fill", [px, py + 0.05], 1.12, stroke: shCol, fill: "#38BDF81C")
        scene.arc("hero_sh_arc", [px, py + 0.05], 1.18, t * 2.5, t * 2.5 + 2.2, color: shCol)

drawEnemy(scene: Object, idx: int, e: List, t: double) -> void:
    ex = e[0]
    ey = e[1]
    hp = e[4]
    maxHp = e[5]
    kind = e[6]
    if kind == 0:
        # Faceted rotating crystal asteroid
        ang = t * 1.4 + idx
        var pts = []
        var k = 0
        while k < 7:
            a = ang + k * 0.8976
            rr = if k % 2 == 0: 0.62 else: 0.44
            pts.add([ex + math.cos(a) * rr, ey + math.sin(a) * rr])
            k = k + 1
        scene.polygon("e_{idx}", pts, stroke: "#94A3B8", fill: "#334155", closed: true)
        scene.circle("ec_{idx}", [ex, ey], 0.18, stroke: "#38BDF8", fill: "#0EA5E955")
    else if kind == 1:
        # Agile scout drone
        scene.polygon("e_{idx}", [[ex, ey - 0.56], [ex + 0.56, ey + 0.28], [ex, ey + 0.12], [ex - 0.56, ey + 0.28]], stroke: "#34D399", fill: "#064E3B", closed: true)
        scene.circle("ec_{idx}", [ex, ey - 0.06], 0.15, stroke: "#A7F3D0", fill: "#10B981")
    else if kind == 2:
        # Crimson twin-blade interceptor
        scene.polygon("e_{idx}", [[ex, ey - 0.64], [ex + 0.68, ey + 0.14], [ex + 0.42, ey + 0.52], [ex, ey + 0.18], [ex - 0.42, ey + 0.52], [ex - 0.68, ey + 0.14]], stroke: "#FB7185", fill: "#4C0519", closed: true)
        scene.circle("ec_{idx}", [ex, ey - 0.05], 0.17, stroke: "#FDE047", fill: "#F43F5E")
    else if kind == 3:
        # Heavy solar cruiser
        scene.polygon("e_{idx}", [[ex - 0.78, ey + 0.35], [ex + 0.78, ey + 0.35], [ex + 0.55, ey - 0.52], [ex, ey - 0.72], [ex - 0.55, ey - 0.52]], stroke: "#FBBF24", fill: "#451A03", closed: true)
        scene.circle("ec_{idx}", [ex, ey - 0.10], 0.24, stroke: "#FEF08A", fill: "#F59E0B")
        # Mini HP bar for cruisers
        frac = hp / maxHp
        scene.segment("ehp_{idx}", [ex - 0.55, ey + 0.56], [ex - 0.55 + 1.10 * frac, ey + 0.56], color: "#FBBF24", strokeWidth: 3.0)
    else if kind == 9:
        # STAGE 5 COLOSSAL DREADNOUGHT BOSS
        pulse = 0.08 * math.sin(t * 7.0)
        scene.circle("boss_aura", [ex, ey], 2.35 + pulse, stroke: "#C084FC55", fill: "#9333EA22")
        # Armored battleship hull
        scene.polygon("boss_hull", [[ex - 2.25, ey + 0.65], [ex - 1.35, ey + 1.25], [ex + 1.35, ey + 1.25], [ex + 2.25, ey + 0.65], [ex + 1.85, ey - 0.75], [ex + 0.85, ey - 1.15], [ex, ey - 1.42], [ex - 0.85, ey - 1.15], [ex - 1.85, ey - 0.75]], stroke: "#E879F9", fill: "#2E1065", closed: true)
        # Twin heavy laser turrets
        scene.polygon("boss_tL", [[ex - 1.55, ey - 0.15], [ex - 1.15, ey - 0.15], [ex - 1.22, ey - 1.05], [ex - 1.48, ey - 1.05]], stroke: "#F43F5E", fill: "#881337", closed: true)
        scene.polygon("boss_tR", [[ex + 1.15, ey - 0.15], [ex + 1.55, ey - 0.15], [ex + 1.48, ey - 1.05], [ex + 1.22, ey - 1.05]], stroke: "#F43F5E", fill: "#881337", closed: true)
        # Orbiting shield nodes
        ox1 = ex + math.cos(t * 2.2) * 2.15
        oy1 = ey + math.sin(t * 2.2) * 0.95
        ox2 = ex - math.cos(t * 2.2) * 2.15
        oy2 = ey - math.sin(t * 2.2) * 0.95
        scene.circle("boss_orb1", [ox1, oy1], 0.24, stroke: "#38BDF8", fill: "#0EA5E9AA")
        scene.circle("boss_orb2", [ox2, oy2], 0.24, stroke: "#38BDF8", fill: "#0EA5E9AA")
        # Glowing reactor core
        scene.circle("boss_core_glow", [ex, ey - 0.15], 0.68 + pulse, stroke: "#F43F5E", fill: "#E11D4866")
        scene.circle("boss_core", [ex, ey - 0.15], 0.36, stroke: "#FEF08A", fill: "#FDE047")
        # Wide Boss HP bar across top
        bFrac = hp / maxHp
        scene.polygon("bhp_bg", [[-4.2, 6.15], [4.2, 6.15], [4.2, 6.45], [-4.2, 6.45]], stroke: "#6B21A8", fill: "#1E1B4B", closed: true)
        scene.polygon("bhp_fg", [[-4.16, 6.19], [-4.16 + 8.32 * bFrac, 6.19], [-4.16 + 8.32 * bFrac, 6.41], [-4.16, 6.41]], stroke: "#F43F5E", fill: "#E11D48", closed: true)
        scene.label("boss_lbl", [-1.65, 6.62], "⚡ الزعيم: الإمبراطور الآلي", color: "#F5D0FE")
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.stages as stg
use game.art as art

clk = viz.animate(fps: 60)
ptr = viz.pointer()
novaClicks = viz.button("nova_btn", label: "💥 النبضة الفائقة (Nova)")
nextStageClicks = viz.button("next_stage_btn", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("reset_sv", label: "🔄 بداية جديدة")

var lastNova = viz.state("lastNova", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var kills = viz.state("kills", 0)
var hp = viz.state("hp", 5)
var shield = viz.state("shield", 1)
var powerLvl = viz.state("powerLvl", 1)
var novaCharge = viz.state("novaCharge", 100)
var px = viz.state("px", 0.0)
var py = viz.state("py", -4.4)
var fireCd = viz.state("fireCd", 0.0)
var hitFlash = viz.state("hitFlash", 0.0)
var novaWave = viz.state("novaWave", 0.0)
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)
var bannerTimer = viz.state("bannerTimer", 2.2)
var waveSeed = viz.state("waveSeed", 1)
var enemies = viz.state("enemies", stg.spawnWave(1, 1))
var bullets = viz.state("bullets", [])
var eBullets = viz.state("eBullets", [])
var pickups = viz.state("pickups", [])
var fxRings = viz.state("fxRings", [])

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if resetClicks > lastReset:
    lastReset = resetClicks
    stage = 1
    score = 0
    kills = 0
    hp = 5
    shield = 1
    powerLvl = 1
    novaCharge = 100
    px = 0.0
    py = -4.4
    victory = false
    gameOver = false
    bannerTimer = 2.2
    waveSeed = 1
    enemies = stg.spawnWave(1, 1)
    bullets = []
    eBullets = []
    pickups = []
    fxRings = []
    audio.sfx("launch", volume: 0.7)

if nextStageClicks > lastNext:
    lastNext = nextStageClicks
    stage = if stage >= 5: 1 else: stage + 1
    kills = 0
    victory = false
    gameOver = false
    hp = 5
    shield = 1
    bannerTimer = 2.4
    waveSeed = waveSeed + 3
    enemies = stg.spawnWave(stage, waveSeed)
    bullets = []
    eBullets = []
    pickups = []
    audio.sfx("levelup", volume: 0.8)

# Nova shockwave bomb
if novaClicks > lastNova and novaCharge >= 100 and not gameOver and not victory:
    lastNova = novaClicks
    novaCharge = 0
    novaWave = 0.4
    eBullets = []
    var ni = 0
    while ni < enemies.length:
        enemies[ni][4] = enemies[ni][4] - 5
        ni = ni + 1
    audio.sfx("explosion", volume: 0.9)

if not gameOver and not victory:
    if bannerTimer > 0.0:
        bannerTimer = bannerTimer - dt
    if hitFlash > 0.0:
        hitFlash = hitFlash - dt
    if novaWave > 0.0:
        novaWave = novaWave + dt * 13.0
        if novaWave > 9.5:
            novaWave = 0.0
    if novaCharge < 100:
        novaCharge = novaCharge + 1
        if novaCharge > 100:
            novaCharge = 100

    # Smooth finger piloting
    if ptr.down or ptr.taps > 0:
        var tx = ptr.x
        var ty = ptr.y + 0.65
        if tx < -4.7:
            tx = -4.7
        if tx > 4.7:
            tx = 4.7
        if ty < -5.4:
            ty = -5.4
        if ty > 1.8:
            ty = 1.8
        px = px + (tx - px) * 0.28
        py = py + (ty - py) * 0.24

    # Auto-fire twin / triple plasma bolts
    fireCd = fireCd - dt
    if fireCd <= 0.0:
        fireCd = if powerLvl >= 3: 0.14 else: 0.18
        if powerLvl == 1:
            bullets.add([px - 0.22, py + 0.72, 0.0, 12.5, 1])
            bullets.add([px + 0.22, py + 0.72, 0.0, 12.5, 1])
        else:
            bullets.add([px, py + 0.92, 0.0, 13.5, 2])
            bullets.add([px - 0.65, py + 0.25, -1.7, 12.5, 1])
            bullets.add([px + 0.65, py + 0.25, 1.7, 12.5, 1])
        audio.sfx("laser", volume: 0.28, pitch: 1.0 + powerLvl * 0.12)

    # Update player bullets
    var nextBullets = []
    var bi = 0
    while bi < bullets.length:
        b = bullets[bi]
        bx = b[0] + b[2] * dt
        by = b[1] + b[3] * dt
        var alive = by < 7.2 and bx > -5.8 and bx < 5.8
        if alive:
            var ei = 0
            while ei < enemies.length:
                e = enemies[ei]
                hitR = if e[6] == 9: 1.95 else: 0.72
                dx = bx - e[0]
                dy = by - e[1]
                if dx * dx + dy * dy < hitR * hitR:
                    e[4] = e[4] - b[4]
                    alive = false
                    fxRings.add([bx, by, 0.18, "#38BDF8"])
                    break
                ei = ei + 1
        if alive:
            nextBullets.add([bx, by, b[2], b[3], b[4]])
        bi = bi + 1
    bullets = nextBullets

    # Update enemies & boss AI
    info = stg.stageInfo(stage)
    targetKills = info[5]
    var nextEnemies = []
    var ei = 0
    while ei < enemies.length:
        e = enemies[ei]
        if e[4] <= 0:
            pts = if e[6] == 9: 1500 else: (120 + e[6] * 60)
            score = score + pts
            kills = kills + 1
            fxRings.add([e[0], e[1], 0.35, "#F59E0B"])
            audio.sfx("explosion", volume: 0.65)
            # Drop glowing power-ups
            if (kills % 3 == 0) and e[6] != 9:
                pKind = (kills % 3)
                pickups.add([e[0], e[1], -1.8, (kills + stage) % 3])
        else:
            var ex = e[0]
            var ey = e[1]
            var vx = e[2]
            var vy = e[3]
            if e[6] == 9:
                # Boss sweeps & fires spread barrages in 3 phases!
                ex = ex + vx * dt
                if ex > 2.9 or ex < -2.9:
                    vx = -vx
                ey = 4.2 + math.sin(clk.time * 1.4) * 0.45
                bossRate = if e[4] < 18: 22 else: 34
                if clk.frame % bossRate == 0:
                    eBullets.add([ex - 1.35, ey - 1.05, -1.6, -5.2])
                    eBullets.add([ex, ey - 1.35, 0.0, -5.8])
                    eBullets.add([ex + 1.35, ey - 1.05, 1.6, -5.2])
                    audio.sfx("laser", volume: 0.35, pitch: 0.65)
            else:
                ex = ex + (vx + math.sin(clk.time * 2.4 + e[7]) * 0.75) * dt
                ey = ey + vy * dt
                if ex < -4.8:
                    ex = -4.8
                    vx = -vx
                if ex > 4.8:
                    ex = 4.8
                    vx = -vx
                if e[6] >= 2 and (clk.frame + ei * 17) % 62 == 0 and ey < 5.8 and ey > -2.0:
                    eBullets.add([ex, ey - 0.65, (px - ex) * 0.42, -4.6])
            if ey > -6.8:
                # Collision with hero ship
                cdx = ex - px
                cdy = ey - py
                if cdx * cdx + cdy * cdy < 1.05:
                    if shield > 0:
                        shield = shield - 1
                    else:
                        hp = hp - 1
                    hitFlash = 0.25
                    fxRings.add([px, py, 0.35, "#FB7185"])
                    audio.sfx("crash", volume: 0.75)
                    if e[6] != 9:
                        e[4] = 0
                if e[4] > 0:
                    nextEnemies.add([ex, ey, vx, vy, e[4], e[5], e[6], e[7]])
        ei = ei + 1
    enemies = nextEnemies

    # Update enemy projectiles
    var nextEB = []
    var ebi = 0
    while ebi < eBullets.length:
        eb = eBullets[ebi]
        ebx = eb[0] + eb[2] * dt
        eby = eb[1] + eb[3] * dt
        var keepEb = eby > -6.8 and ebx > -5.8 and ebx < 5.8
        if keepEb:
            ddx = ebx - px
            ddy = eby - py
            if ddx * ddx + ddy * ddy < 0.62:
                keepEb = false
                if shield > 0:
                    shield = shield - 1
                else:
                    hp = hp - 1
                hitFlash = 0.25
                fxRings.add([px, py, 0.28, "#FB7185"])
                audio.sfx("crash", volume: 0.7)
        if keepEb:
            nextEB.add([ebx, eby, eb[2], eb[3]])
        ebi = ebi + 1
    eBullets = nextEB

    # Update floating power-up orbs (0=Power, 1=Shield, 2=Gem)
    var nextPicks = []
    var pi = 0
    while pi < pickups.length:
        pk = pickups[pi]
        pkx = pk[0]
        pky = pk[1] + pk[2] * dt
        var keepPk = pky > -6.5
        if keepPk:
            pdx = pkx - px
            pdy = pky - py
            if pdx * pdx + pdy * pdy < 1.15:
                keepPk = false
                if pk[3] == 0:
                    powerLvl = if powerLvl < 3: powerLvl + 1 else: 3
                else if pk[3] == 1:
                    shield = if shield < 2: shield + 1 else: 2
                else:
                    score = score + 250
                audio.sfx("coin", volume: 0.75)
        if keepPk:
            nextPicks.add([pkx, pky, pk[2], pk[3]])
        pi = pi + 1
    pickups = nextPicks

    # Check Stage Clear or Respawn Wave
    if kills >= targetKills and enemies.length == 0:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.9)
        else:
            stage = stage + 1
            kills = 0
            hp = if hp < 5: hp + 1 else: 5
            bannerTimer = 2.6
            waveSeed = waveSeed + 5
            enemies = stg.spawnWave(stage, waveSeed)
            eBullets = []
            audio.sfx("levelup", volume: 0.85)
    else if enemies.length == 0:
        waveSeed = waveSeed + 2
        enemies = stg.spawnWave(stage, waveSeed)

    if hp <= 0:
        gameOver = true
        audio.sfx("crash", volume: 0.9)

# Update expanding shockwave FX rings
var nextFx = []
var fi = 0
while fi < fxRings.length:
    fx = fxRings[fi]
    nr = fx[2] + dt * 3.8
    if nr < 1.35:
        nextFx.add([fx[0], fx[1], nr, fx[3]])
    fi = fi + 1
fxRings = nextFx

viz.setState("lastNova", lastNova)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("kills", kills)
viz.setState("hp", hp)
viz.setState("shield", shield)
viz.setState("powerLvl", powerLvl)
viz.setState("novaCharge", novaCharge)
viz.setState("px", px)
viz.setState("py", py)
viz.setState("fireCd", fireCd)
viz.setState("hitFlash", hitFlash)
viz.setState("novaWave", novaWave)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)
viz.setState("bannerTimer", bannerTimer)
viz.setState("waveSeed", waveSeed)
viz.setState("enemies", enemies)
viz.setState("bullets", bullets)
viz.setState("eBullets", eBullets)
viz.setState("pickups", pickups)
viz.setState("fxRings", fxRings)

infoNow = stg.stageInfo(stage)
scene = viz.scene(title: "فرسان النجوم — {infoNow[0]}", grid: false, axes: false, bounds: [-5.8, 5.8, -6.8, 7.2], touch: true)
art.drawBackdrop(scene, stage, clk.time, infoNow)

# Render Nova shockwave
if novaWave > 0.0:
    scene.circle("nova_r1", [px, py], novaWave, stroke: "#FDE047", fill: "#38BDF818")
    scene.circle("nova_r2", [px, py], novaWave * 0.72, stroke: "#38BDF8", fill: "#00000000")

# Render player plasma bolts
var bi2 = 0
while bi2 < bullets.length:
    b = bullets[bi2]
    bCol = if b[4] >= 2: "#FBBF24" else: "#38BDF8"
    scene.curve("pb_{bi2}", [[b[0], b[1] - 0.36], [b[0], b[1] + 0.22]], color: bCol, strokeWidth: 3.2, glow: true)
    bi2 = bi2 + 1

# Render enemy plasma shots
var ebi2 = 0
while ebi2 < eBullets.length:
    eb = eBullets[ebi2]
    scene.circle("eb_{ebi2}", [eb[0], eb[1]], 0.16, stroke: "#FDE047", fill: "#F43F5E")
    ebi2 = ebi2 + 1

# Render floating power-up orbs
var pi2 = 0
while pi2 < pickups.length:
    pk = pickups[pi2]
    pCol = if pk[3] == 0: "#F59E0B" else: (if pk[3] == 1: "#10B981" else: "#38BDF8")
    scene.circle("pk_g_{pi2}", [pk[0], pk[1]], 0.42, stroke: pCol, fill: "#FFFFFF22")
    scene.circle("pk_{pi2}", [pk[0], pk[1]], 0.22, stroke: "#FFFFFF", fill: pCol)
    pi2 = pi2 + 1

# Render enemies & boss
var ei2 = 0
while ei2 < enemies.length:
    art.drawEnemy(scene, ei2, enemies[ei2], clk.time)
    ei2 = ei2 + 1

# Render shockwave explosion rings
var fi2 = 0
while fi2 < fxRings.length:
    fx = fxRings[fi2]
    scene.circle("fx_{fi2}", [fx[0], fx[1]], fx[2], stroke: fx[3], fill: "#00000000")
    fi2 = fi2 + 1

art.drawHeroShip(scene, px, py, clk.time, shield, powerLvl, hitFlash)

if bannerTimer > 0.0 and not gameOver and not victory:
    scene.polygon("ban_bg", [[-4.8, -0.55], [4.8, -0.55], [4.8, 0.65], [-4.8, 0.65]], stroke: infoNow[3], fill: "#050A18DD", closed: true)
    scene.label("ban_txt", [-3.6, 0.02], "✨ {infoNow[0]}", color: infoNow[3])

if victory:
    scene.polygon("win_bg", [[-4.8, -1.1], [4.8, -1.1], [4.8, 1.2], [-4.8, 1.2]], stroke: "#FBBF24", fill: "#090D1FEE", closed: true)
    scene.label("win_t1", [-3.4, 0.35], "🏆 نصر مجري ساحق! أتممت الـ 5 مراحل", color: "#FDE047")
    scene.label("win_t2", [-2.4, -0.45], "النقاط النهائية: {score}", color: "#34D399")
else if gameOver:
    scene.polygon("go_bg", [[-4.6, -1.0], [4.6, -1.0], [4.6, 1.1], [-4.6, 1.1]], stroke: "#FB7185", fill: "#180510EE", closed: true)
    scene.label("go_t1", [-3.0, 0.25], "💥 تحطمت المركبة — اضغط بداية جديدة", color: "#FB7185")
    scene.label("go_t2", [-2.1, -0.45], "المرحلة {stage} · النقاط: {score}", color: "#F8FAFC")

scene.readout("المرحلة", "{stage}/5", color: infoNow[3])
scene.readout("النقاط", score, color: "#FBBF24")
scene.readout("الطاقة", "{hp} ❤️", color: "#FB7185")
scene.readout("الدرع", "{shield} 🛡️", color: "#34D399")
scene.readout("النبضة", "{novaCharge}%", color: "#C084FC")
scene.render()
''',
      },
    );

// ============================================================================
// 2. PRISM LASER CITADEL — 5-Stage Optical Reflection & Portal Puzzle
// ============================================================================

QudsWorkspace buildPrismLaserCitadelWorkspace() => QudsWorkspace(
      name: 'game_prism_laser_citadel',
      packageName: 'game_prism_laser_citadel',
      entryPoint: 'main.quds',
      files: {
        'assets/levels.json': '''{
  "game": "ساحر المرايا والليزر — Prism Laser Citadel",
  "gridSize": 7,
  "stages": 5
}
''',
        'game/puzzles.quds':
            '''# 5 Handcrafted Solvable 7x7 Optical Laser Chambers
# Tile codes: 0=empty, 1=wall, 2=emitter, 3=target core, 4=mirror(/), 5=mirror(\\), 6=splitter(+), 7=portalA, 8=portalB

stageMeta(stage: int) -> List:
    # [title, bg, accent, emitR, emitC, emitDir(0=R,1=D,2=L,3=U)]
    if stage == 1:
        return ["المرحلة 1 · بوابة النور", "#060D1E", "#38BDF8", 5, 0, 0]
    if stage == 2:
        return ["المرحلة 2 · ممر الموشور الثنائي", "#04161A", "#34D399", 3, 0, 0]
    if stage == 3:
        return ["المرحلة 3 · بوابات الزمن الكمية", "#120720", "#E879F9", 5, 0, 0]
    if stage == 4:
        return ["المرحلة 4 · حصن المرايا الثلاثي", "#161006", "#FBBF24", 6, 1, 3]
    return ["المرحلة 5 · قبة الكريستال الكبرى", "#0C061C", "#A78BFA", 6, 0, 0]

buildGrid(stage: int) -> List:
    var g = []
    var i = 0
    while i < 49:
        g.add(0)
        i = i + 1
    if stage == 1:
        # Simple 2-mirror bounce around obsidian pillar to core at (1,6)
        g[5 * 7 + 0] = 2
        g[5 * 7 + 4] = 5   # tap to become / (4) -> shoots UP to (1,4)
        g[1 * 7 + 4] = 5   # tap to become / (4) -> shoots RIGHT to (1,6)
        g[1 * 7 + 6] = 3
        g[3 * 7 + 2] = 1
        g[3 * 7 + 3] = 1
        g[4 * 7 + 2] = 1
        g[2 * 7 + 5] = 1
        return g
    if stage == 2:
        # Prism Splitter splits horizontal ray UP and DOWN to hit 2 targets!
        g[3 * 7 + 0] = 2
        g[3 * 7 + 3] = 6   # splitter -> emits UP and DOWN
        g[1 * 7 + 3] = 5   # rotate to / (4) -> shoots RIGHT to (1,6)
        g[5 * 7 + 3] = 4   # rotate to \\ (5) -> shoots RIGHT to (5,6)
        g[1 * 7 + 6] = 3
        g[5 * 7 + 6] = 3
        g[3 * 7 + 5] = 1
        g[2 * 7 + 5] = 1
        g[4 * 7 + 5] = 1
        return g
    if stage == 3:
        # Quantum Portal teleports beam behind solid obsidian fortress wall!
        g[5 * 7 + 0] = 2
        g[5 * 7 + 2] = 5   # rotate to / -> UP to (1,2)
        g[1 * 7 + 2] = 7   # Portal A entrance
        g[0 * 7 + 3] = 1
        g[1 * 7 + 3] = 1
        g[2 * 7 + 3] = 1
        g[3 * 7 + 3] = 1
        g[4 * 7 + 3] = 1
        g[5 * 7 + 3] = 1
        g[6 * 7 + 3] = 1
        g[5 * 7 + 4] = 8   # Portal B exit (keeps heading UP to (2,4))
        g[2 * 7 + 4] = 5   # rotate to / -> shoots RIGHT to (2,6)
        g[2 * 7 + 6] = 3
        return g
    if stage == 4:
        # 3-Core Mirror Citadel (emitter at 6,1 shooting UP)
        g[6 * 7 + 1] = 2
        g[2 * 7 + 1] = 5   # rotate to / -> shoots RIGHT to (2,4)
        g[2 * 7 + 4] = 6   # splitter -> shoots UP to (0,4) and DOWN to (5,4)
        g[0 * 7 + 4] = 3   # Core 1
        g[5 * 7 + 4] = 4   # rotate to / -> shoots LEFT to (5,2)... or \\ -> RIGHT to (5,6)
        g[5 * 7 + 6] = 3   # Core 2
        g[2 * 7 + 6] = 3   # Core 3 (splitter also passes straight RIGHT!)
        g[4 * 7 + 2] = 1
        g[4 * 7 + 3] = 1
        g[1 * 7 + 3] = 1
        return g
    # Stage 5: Grand Crystal Dome (Mirrors + Splitter + Quantum Portal -> 3 Cores!)
    g[6 * 7 + 0] = 2
    g[6 * 7 + 2] = 5       # rotate to / -> UP to (3,2)
    g[3 * 7 + 2] = 6       # splitter: UP to (0,2) Core1 + RIGHT to (3,4) PortalA
    g[0 * 7 + 2] = 3       # Core 1
    g[3 * 7 + 4] = 7       # Portal A -> exits at Portal B (1,5) going RIGHT or UP
    g[1 * 7 + 4] = 1
    g[2 * 7 + 4] = 1
    g[4 * 7 + 4] = 1
    g[5 * 7 + 4] = 1
    g[1 * 7 + 5] = 8       # Portal B -> emerges heading RIGHT to (1,6) Core 2! Wait: let's add mirror at (1,6) -> DOWN to (5,6)
    g[1 * 7 + 6] = 4       # rotate to \\ (5) -> DOWN to (4,6) splitter
    g[4 * 7 + 6] = 6       # splitter -> DOWN to (6,6) Core 2 + LEFT to (4,5) Core 3
    g[6 * 7 + 6] = 3       # Core 2
    g[4 * 7 + 5] = 3       # Core 3
    return g

traceLasers(grid: List, meta: List) -> List:
    # Returns [segmentsList, hitCoresMapList, totalCores]
    var totalCores = 0
    var c = 0
    while c < 49:
        if grid[c] == 3:
            totalCores = totalCores + 1
        c = c + 1

    # Locate portal B
    var pbR = -1
    var pbC = -1
    var k = 0
    while k < 49:
        if grid[k] == 8:
            pbR = k ~/ 7
            pbC = k % 7
        k = k + 1

    # Queue of active rays: [r, c, dir]  dir: 0=R, 1=D, 2=L, 3=U
    var q = [[meta[3], meta[4], meta[5]]]
    var segs = []
    var hitCores = []
    var raysDone = 0
    while raysDone < q.length and raysDone < 18:
        ray = q[raysDone]
        var r = ray[0]
        var col = ray[1]
        var dir = ray[2]
        var steps = 0
        while steps < 28:
            var dr = 0
            var dc = 0
            if dir == 0:
                dc = 1
            else if dir == 1:
                dr = 1
            else if dir == 2:
                dc = -1
            else:
                dr = -1
            nr = r + dr
            nc = col + dc
            if nr < 0 or nr >= 7 or nc < 0 or nc >= 7:
                break
            segs.add([r, col, nr, nc, raysDone % 3])
            r = nr
            col = nc
            cell = grid[r * 7 + col]
            if cell == 1:
                break
            else if cell == 3:
                # Record lit core
                idx = r * 7 + col
                var found = false
                var hi = 0
                while hi < hitCores.length:
                    if hitCores[hi] == idx:
                        found = true
                    hi = hi + 1
                if not found:
                    hitCores.add(idx)
                break
            else if cell == 4:
                # Mirror `/` : R(0)->U(3), U(3)->R(0), D(1)->L(2), L(2)->D(1)
                if dir == 0:
                    dir = 3
                else if dir == 3:
                    dir = 0
                else if dir == 1:
                    dir = 2
                else:
                    dir = 1
            else if cell == 5:
                # Mirror `\\` : R(0)->D(1), D(1)->R(0), U(3)->L(2), L(2)->U(3)
                if dir == 0:
                    dir = 1
                else if dir == 1:
                    dir = 0
                else if dir == 3:
                    dir = 2
                else:
                    dir = 3
            else if cell == 6:
                # Prism Splitter: splits perpendicular + continues straight!
                if dir == 0 or dir == 2:
                    q.add([r, col, 3])
                    q.add([r, col, 1])
                else:
                    q.add([r, col, 0])
                    q.add([r, col, 2])
            else if cell == 7 and pbR >= 0:
                # Quantum Portal A -> teleports ray to Portal B keeping direction
                q.add([pbR, pbC, dir])
                break
            steps = steps + 1
        raysDone = raysDone + 1

    return [segs, hitCores, totalCores]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.puzzles as puz

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextBtn = viz.button("prism_next", label: "⏭️ المرحلة التالية")
resetBtn = viz.button("prism_reset", label: "🔄 إعادة المرحلة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var moves = viz.state("moves", 0)
var solved = viz.state("solved", false)
var allCleared = viz.state("allCleared", false)
var grid = viz.state("grid", puz.buildGrid(1))

if resetBtn > lastReset:
    lastReset = resetBtn
    grid = puz.buildGrid(stage)
    moves = 0
    solved = false
    audio.sfx("click", volume: 0.6)

if nextBtn > lastNext:
    lastNext = nextBtn
    stage = if stage >= 5: 1 else: stage + 1
    grid = puz.buildGrid(stage)
    moves = 0
    solved = false
    allCleared = false
    audio.sfx("levelup", volume: 0.75)

# Tap any mirror tile on the 7x7 board (spans [-4.2, 4.2] x [-4.2, 4.2], cell=1.2)
if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if solved:
        if stage < 5:
            stage = stage + 1
            grid = puz.buildGrid(stage)
            moves = 0
            solved = false
            audio.sfx("levelup", volume: 0.85)
        else:
            allCleared = true
    else:
        if ptr.x >= -4.2 and ptr.x <= 4.2 and ptr.y >= -4.2 and ptr.y <= 4.2:
            var col = ((ptr.x + 4.2) / 1.2).floor()
            var row = ((4.2 - ptr.y) / 1.2).floor()
            if col >= 0 and col < 7 and row >= 0 and row < 7:
                idx = row * 7 + col
                if grid[idx] == 4:
                    grid[idx] = 5
                    moves = moves + 1
                    audio.sfx("paddle", volume: 0.65, pitch: 1.15)
                else if grid[idx] == 5:
                    grid[idx] = 4
                    moves = moves + 1
                    audio.sfx("paddle", volume: 0.65, pitch: 0.92)

meta = puz.stageMeta(stage)
trace = puz.traceLasers(grid, meta)
segs = trace[0]
hitCores = trace[1]
totalCores = trace[2]

if hitCores.length >= totalCores and totalCores > 0 and not solved:
    solved = true
    if stage == 5:
        allCleared = true
    audio.sfx("levelup", volume: 0.9)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("moves", moves)
viz.setState("solved", solved)
viz.setState("allCleared", allCleared)
viz.setState("grid", grid)

scene = viz.scene(title: "ساحر المرايا — {meta[0]}", grid: false, axes: false, bounds: [-5.0, 5.0, -5.2, 5.2], touch: true)
scene.polygon("bg", [[-4.8, -5.0], [4.8, -5.0], [4.8, 5.0], [-4.8, 5.0]], stroke: "#1E293B", fill: meta[1], closed: true)
scene.polygon("board_bg", [[-4.28, -4.28], [4.28, -4.28], [4.28, 4.28], [-4.28, 4.28]], stroke: meta[2], fill: "#0B1326", closed: true)

# Subtle sanctuary grid tiles
var gr = 0
while gr < 7:
    var gc = 0
    while gc < 7:
        cx = -3.6 + gc * 1.2
        cy = 3.6 - gr * 1.2
        cell = grid[gr * 7 + gc]
        if cell == 0:
            scene.polygon("tl_{gr}_{gc}", [[cx - 0.56, cy - 0.56], [cx + 0.56, cy - 0.56], [cx + 0.56, cy + 0.56], [cx - 0.56, cy + 0.56]], stroke: "#1E293B88", fill: "#0F172A66", closed: true)
        else if cell == 1:
            # Obsidian fortress wall with golden corner trim
            scene.polygon("wl_{gr}_{gc}", [[cx - 0.55, cy - 0.55], [cx + 0.55, cy - 0.55], [cx + 0.55, cy + 0.55], [cx - 0.55, cy + 0.55]], stroke: "#64748B", fill: "#1E293B", closed: true)
            scene.polygon("wli_{gr}_{gc}", [[cx - 0.36, cy - 0.36], [cx + 0.36, cy - 0.36], [cx + 0.36, cy + 0.36], [cx - 0.36, cy + 0.36]], stroke: "#F59E0B66", fill: "#0F172A", closed: true)
        else if cell == 2:
            # Ornate octagonal laser emitter
            scene.circle("em_g", [cx, cy], 0.52, stroke: meta[2], fill: "#38BDF825")
            scene.polygon("em_b", [[cx - 0.38, cy - 0.38], [cx + 0.38, cy - 0.38], [cx + 0.48, cy], [cx + 0.38, cy + 0.38], [cx - 0.38, cy + 0.38]], stroke: "#FBBF24", fill: "#1E3A5F", closed: true)
            scene.circle("em_c", [cx, cy], 0.18, stroke: "#FFFFFF", fill: meta[2])
        else if cell == 3:
            # Radiant Energy Core (blooms emerald/gold when lit!)
            idx = gr * 7 + gc
            var isLit = false
            var hi = 0
            while hi < hitCores.length:
                if hitCores[hi] == idx:
                    isLit = true
                hi = hi + 1
            pulse = 0.06 * math.sin(clk.time * 6.0)
            cStroke = if isLit: "#34D399" else: "#475569"
            cFill = if isLit: "#10B98155" else: "#1E293B"
            if isLit:
                scene.circle("cg_{gr}_{gc}", [cx, cy], 0.56 + pulse, stroke: "#34D39966", fill: "#10B98126")
            scene.polygon("cr_{gr}_{gc}", [[cx, cy + 0.42], [cx + 0.42, cy], [cx, cy - 0.42], [cx - 0.42, cy]], stroke: cStroke, fill: cFill, closed: true)
            scene.circle("cc_{gr}_{gc}", [cx, cy], 0.16, stroke: "#FFFFFF", fill: if isLit: "#A7F3D0" else: "#64748B")
        else if cell == 4 or cell == 5:
            # Interactive rotatable crystal mirror (tap to rotate!)
            scene.polygon("mb_{gr}_{gc}", [[cx - 0.54, cy - 0.54], [cx + 0.54, cy - 0.54], [cx + 0.54, cy + 0.54], [cx - 0.54, cy + 0.54]], stroke: "#38BDF844", fill: "#0F1E36AA", closed: true)
            if cell == 4:
                scene.curve("mr_{gr}_{gc}", [[cx - 0.42, cy - 0.42], [cx + 0.42, cy + 0.42]], gradient: ["#E0F2FE", "#38BDF8", "#E0F2FE"], strokeWidth: 4.5, glow: true)
            else:
                scene.curve("mr_{gr}_{gc}", [[cx - 0.42, cy + 0.42], [cx + 0.42, cy - 0.42]], gradient: ["#E0F2FE", "#38BDF8", "#E0F2FE"], strokeWidth: 4.5, glow: true)
            scene.circle("mp_{gr}_{gc}", [cx, cy], 0.11, stroke: "#FBBF24", fill: "#FDE047")
        else if cell == 6:
            # Triangular Prism Beam Splitter
            scene.circle("spg_{gr}_{gc}", [cx, cy], 0.48, stroke: "#A855F755", fill: "#A855F720")
            scene.polygon("sp_{gr}_{gc}", [[cx, cy + 0.44], [cx + 0.44, cy - 0.34], [cx - 0.44, cy - 0.34]], stroke: "#E879F9", fill: "#3B0764AA", closed: true)
        else if cell == 7 or cell == 8:
            # Swirling Quantum Portal Ring
            pCol = if cell == 7: "#E879F9" else: "#38BDF8"
            scene.circle("pt_{gr}_{gc}", [cx, cy], 0.44, stroke: pCol, fill: "#A855F728")
            scene.arc("pta_{gr}_{gc}", [cx, cy], 0.32, clk.time * 4.0, clk.time * 4.0 + 4.2, color: "#FDE047")
        gc = gc + 1
    gr = gr + 1

# Draw glowing ray-traced laser beams on top!
var si = 0
while si < segs.length:
    s = segs[si]
    x1 = -3.6 + s[1] * 1.2
    y1 = 3.6 - s[0] * 1.2
    x2 = -3.6 + s[3] * 1.2
    y2 = 3.6 - s[2] * 1.2
    grad = if s[4] == 0: ["#38BDF8", "#A855F7", "#34D399"] else: ["#F472B6", "#FBBF24", "#38BDF8"]
    scene.curve("ray_{si}", [[x1, y1], [(x1 + x2) * 0.5, (y1 + y2) * 0.5], [x2, y2]], gradient: grad, strokeWidth: 3.6, glow: true)
    si = si + 1

if solved:
    scene.polygon("slv_bg", [[-4.4, -0.8], [4.4, -0.8], [4.4, 0.9], [-4.4, 0.9]], stroke: "#34D399", fill: "#041412EE", closed: true)
    if allCleared:
        scene.label("slv_t", [-3.3, 0.12], "🏆 أبدعت! أتممت الـ 5 غرف الضوئية بنجاح", color: "#FDE047")
    else:
        scene.label("slv_t", [-3.2, 0.15], "✨ شُحنت البلورات! المس الشاشة للمرحلة {stage + 1}", color: "#34D399")
else:
    scene.label("hint_l", [-3.7, -4.72], "المس أي مرآة زرقاء لتدويرها وتوجيه الليزر نحو البلورات", color: "#94A3B8")

scene.readout("المرحلة", "{stage}/5", color: meta[2])
scene.readout("البلورات", "{hitCores.length}/{totalCores} 💎", color: "#34D399")
scene.readout("الحركات", moves, color: "#FBBF24")
scene.render()
''',
      },
    );

// ============================================================================
// 3. QUDS CITADEL DEFENSE — 5-Stage Tactical Tower Defense + Siege Boss
// ============================================================================

QudsWorkspace buildQudsCitadelDefenseWorkspace() => QudsWorkspace(
      name: 'game_quds_citadel_defense',
      packageName: 'game_quds_citadel_defense',
      entryPoint: 'main.quds',
      files: {
        'assets/maps.json': '''{
  "game": "حارس قلعة قدس — Quds Citadel Defense",
  "stages": 5,
  "towers": [
    {"id": 1, "name": "برج الليزر", "cost": 50},
    {"id": 2, "name": "برج الصقيع", "cost": 75},
    {"id": 3, "name": "مدفع البلازما", "cost": 100}
  ]
}
''',
        'game/maps.quds':
            '''# 5 Winding Tower Defense Maps, Build Pads & Wave Configurations

stageConfig(stage: int) -> List:
    # [title, bg, pathColor, accent, waveTotal]
    if stage == 1:
        return ["المرحلة 1 · طريق الواحة", "#071318", "#1E3A5F", "#38BDF8", 7]
    if stage == 2:
        return ["المرحلة 2 · جسر الوادي", "#130D08", "#451A03", "#F59E0B", 9]
    if stage == 3:
        return ["المرحلة 3 · حدائق الزمرد", "#041612", "#064E3B", "#34D399", 11]
    if stage == 4:
        return ["المرحلة 4 · بوابات النار", "#1A070D", "#4C0519", "#FB7185", 13]
    return ["المرحلة 5 · حصار القبة الذهبية (زعيم)", "#110820", "#3B0764", "#FBBF24", 10]

stagePath(stage: int) -> List:
    if stage == 1:
        return [[-5.2, 4.2], [2.4, 4.2], [2.4, 0.8], [-2.6, 0.8], [-2.6, -2.6], [3.8, -2.6], [3.8, -4.6]]
    if stage == 2:
        return [[-5.2, 4.6], [3.6, 4.6], [3.6, 2.0], [-3.4, 2.0], [-3.4, -0.8], [3.4, -0.8], [3.4, -4.4]]
    if stage == 3:
        return [[-5.2, 0.2], [-2.4, 4.2], [2.4, 4.2], [3.4, 0.2], [1.4, -3.4], [-2.8, -3.4], [3.8, -4.6]]
    if stage == 4:
        return [[-5.2, 4.4], [-1.6, 4.4], [-1.6, -3.2], [1.6, -3.2], [1.6, 3.6], [4.0, 3.6], [4.0, -4.5]]
    return [[-5.2, 4.5], [3.6, 4.5], [-3.6, 1.4], [3.6, -1.6], [-2.4, -4.2], [3.8, -4.2]]

buildPads(stage: int) -> List:
    if stage == 1:
        return [[-0.8, 2.6], [0.4, -0.9], [-0.4, -4.2], [4.1, 2.5], [-4.2, -1.0], [1.8, -0.9]]
    if stage == 2:
        return [[0.0, 3.3], [0.0, 0.6], [0.0, -2.3], [-4.3, 0.6], [4.4, 0.6], [1.6, -3.2]]
    if stage == 3:
        return [[0.0, 2.2], [0.0, -0.8], [-3.2, -1.4], [3.6, 2.6], [1.4, -1.6], [-0.4, -4.6]]
    if stage == 4:
        return [[-3.4, 1.2], [0.0, 1.6], [0.0, -1.2], [2.9, 1.2], [2.9, -1.8], [-3.4, -2.0]]
    return [[-1.6, 3.0], [1.6, 3.0], [0.0, 0.0], [-2.2, -2.2], [2.2, -2.6], [0.2, -2.8]]

spawnEnemy(stage: int, idx: int) -> List:
    # [x, y, wpIdx, hp, maxHp, speed, kind(0=raider,1=runner,2=knight,3=boss), slowTimer]
    path = stagePath(stage)
    sx = path[0][0]
    sy = path[0][1]
    if stage == 5 and idx == 9:
        return [sx, sy, 1, 260, 260, 0.92, 3, 0.0]
    var kind = idx % 3
    if stage == 1:
        kind = if idx % 3 == 2: 2 else: 0
    var hp = 32 + stage * 14 + kind * 22
    var spd = if kind == 1: (2.35 + stage * 0.12) else: (if kind == 2: 1.15 else: 1.65)
    return [sx, sy, 1, hp, hp, spd, kind, 0.0]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.maps as maps

clk = viz.animate(fps: 60)
ptr = viz.pointer()
btnLaser = viz.button("td_t1", label: "⚡ ليزر (50g)")
btnFrost = viz.button("td_t2", label: "❄️ صقيع (75g)")
btnSolar = viz.button("td_t3", label: "🔥 بلازما (100g)")
btnNext = viz.button("td_next", label: "⏭️ المرحلة التالية")
btnReset = viz.button("td_reset", label: "🔄 إعادة")

var lastT1 = viz.state("lastT1", 0)
var lastT2 = viz.state("lastT2", 0)
var lastT3 = viz.state("lastT3", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var selTower = viz.state("selTower", 1)
var gold = viz.state("gold", 150)
var lives = viz.state("lives", 10)
var score = viz.state("score", 0)
var spawned = viz.state("spawned", 0)
var spawnCd = viz.state("spawnCd", 0.6)
var towers = viz.state("towers", [[-0.8, 2.6, 1, 1, 0.0]])
var enemies = viz.state("enemies", [])
var beams = viz.state("beams", [])
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if btnLaser > lastT1:
    lastT1 = btnLaser
    selTower = 1
    audio.sfx("click", volume: 0.5)
if btnFrost > lastT2:
    lastT2 = btnFrost
    selTower = 2
    audio.sfx("click", volume: 0.5)
if btnSolar > lastT3:
    lastT3 = btnSolar
    selTower = 3
    audio.sfx("click", volume: 0.5)

if btnReset > lastReset:
    lastReset = btnReset
    stage = 1
    gold = 150
    lives = 10
    score = 0
    spawned = 0
    spawnCd = 0.6
    pads0 = maps.buildPads(1)
    towers = [[pads0[0][0], pads0[0][1], 1, 1, 0.0]]
    enemies = []
    beams = []
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if btnNext > lastNext:
    lastNext = btnNext
    stage = if stage >= 5: 1 else: stage + 1
    gold = 160 + stage * 25
    lives = 10
    spawned = 0
    spawnCd = 0.7
    padsN = maps.buildPads(stage)
    towers = [[padsN[0][0], padsN[0][1], 1, 1, 0.0]]
    enemies = []
    beams = []
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

cfg = maps.stageConfig(stage)
path = maps.stagePath(stage)
pads = maps.buildPads(stage)
waveTotal = cfg[4]

# Tap a glowing pad to build or upgrade a tower!
if ptr.taps > lastTaps and not gameOver and not victory:
    lastTaps = ptr.taps
    var pi = 0
    while pi < pads.length:
        pd = pads[pi]
        dx = ptr.x - pd[0]
        dy = ptr.y - pd[1]
        if dx * dx + dy * dy < 0.85:
            # Check if tower already exists on pad -> Upgrade (cost 65g)
            var foundIdx = -1
            var ti = 0
            while ti < towers.length:
                tdx = towers[ti][0] - pd[0]
                tdy = towers[ti][1] - pd[1]
                if tdx * tdx + tdy * tdy < 0.15:
                    foundIdx = ti
                ti = ti + 1
            if foundIdx >= 0:
                if towers[foundIdx][3] < 3 and gold >= 65:
                    gold = gold - 65
                    towers[foundIdx][3] = towers[foundIdx][3] + 1
                    audio.sfx("levelup", volume: 0.7)
            else:
                cost = if selTower == 1: 50 else: (if selTower == 2: 75 else: 100)
                if gold >= cost:
                    gold = gold - cost
                    towers.add([pd[0], pd[1], selTower, 1, 0.0])
                    audio.sfx("coin", volume: 0.7)
            break
        pi = pi + 1

if not gameOver and not victory:
    # Spawn enemies along stage path
    if spawned < waveTotal:
        spawnCd = spawnCd - dt
        if spawnCd <= 0.0:
            enemies.add(maps.spawnEnemy(stage, spawned))
            spawned = spawned + 1
            spawnCd = if stage == 5: 1.55 else: (1.75 - stage * 0.14)

    # Move enemies along waypoints
    var nextEnemies = []
    var ei = 0
    while ei < enemies.length:
        e = enemies[ei]
        if e[3] <= 0:
            reward = if e[6] == 3: 200 else: (22 + e[6] * 10)
            gold = gold + reward
            score = score + reward * 5
            audio.sfx("explosion", volume: 0.5)
        else:
            var wp = e[2]
            if wp >= path.length:
                dmg = if e[6] == 3: 5 else: 1
                lives = lives - dmg
                audio.sfx("crash", volume: 0.75)
            else:
                tx = path[wp][0]
                ty = path[wp][1]
                dx = tx - e[0]
                dy = ty - e[1]
                dist = math.sqrt(dx * dx + dy * dy)
                var slow = e[7]
                spdMul = if slow > 0.0: 0.48 else: 1.0
                if slow > 0.0:
                    slow = slow - dt
                step = e[5] * spdMul * dt
                if dist <= step + 0.05:
                    e[0] = tx
                    e[1] = ty
                    e[2] = wp + 1
                else:
                    e[0] = e[0] + (dx / dist) * step
                    e[1] = e[1] + (dy / dist) * step
                e[7] = slow
                nextEnemies.add(e)
        ei = ei + 1
    enemies = nextEnemies

    # Towers aim & fire!
    var nextBeams = []
    var ti = 0
    while ti < towers.length:
        tw = towers[ti]
        tw[4] = tw[4] - dt
        if tw[4] <= 0.0 and enemies.length > 0:
            tType = tw[2]
            lvl = tw[3]
            rng = (if tType == 1: 3.1 else: (if tType == 2: 2.7 else: 3.4)) + (lvl - 1) * 0.35
            var bestIdx = -1
            var bestD2 = rng * rng
            var ei2 = 0
            while ei2 < enemies.length:
                dx = enemies[ei2][0] - tw[0]
                dy = enemies[ei2][1] - tw[1]
                d2 = dx * dx + dy * dy
                if d2 < bestD2:
                    bestD2 = d2
                    bestIdx = ei2
                ei2 = ei2 + 1
            if bestIdx >= 0:
                target = enemies[bestIdx]
                if tType == 1:
                    target[3] = target[3] - (11 + lvl * 5)
                    tw[4] = 0.42
                    nextBeams.add([tw[0], tw[1], target[0], target[1], "#38BDF8", 0.16])
                    audio.sfx("laser", volume: 0.25, pitch: 1.3)
                else if tType == 2:
                    target[3] = target[3] - (8 + lvl * 4)
                    target[7] = 2.2
                    tw[4] = 0.72
                    nextBeams.add([tw[0], tw[1], target[0], target[1], "#67E8F9", 0.22])
                    audio.sfx("paddle", volume: 0.3, pitch: 1.5)
                else:
                    # Solar Cannon AoE splash!
                    var sj = 0
                    while sj < enemies.length:
                        sdx = enemies[sj][0] - target[0]
                        sdy = enemies[sj][1] - target[1]
                        if sdx * sdx + sdy * sdy < 2.2:
                            enemies[sj][3] = enemies[sj][3] - (22 + lvl * 10)
                        sj = sj + 1
                    tw[4] = 1.05
                    nextBeams.add([tw[0], tw[1], target[0], target[1], "#FBBF24", 0.26])
                    audio.sfx("explosion", volume: 0.38)
        ti = ti + 1

    # Decay existing beams
    var bki = 0
    while bki < beams.length:
        bm = beams[bki]
        if bm[5] - dt > 0.0:
            nextBeams.add([bm[0], bm[1], bm[2], bm[3], bm[4], bm[5] - dt])
        bki = bki + 1
    beams = nextBeams

    if lives <= 0:
        gameOver = true
        audio.sfx("crash", volume: 0.9)
    else if spawned >= waveTotal and enemies.length == 0:
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            gold = gold + 100
            spawned = 0
            spawnCd = 1.4
            padsNx = maps.buildPads(stage)
            towers = [[padsNx[0][0], padsNx[0][1], 1, 1, 0.0]]
            beams = []
            audio.sfx("levelup", volume: 0.85)

viz.setState("lastT1", lastT1)
viz.setState("lastT2", lastT2)
viz.setState("lastT3", lastT3)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("selTower", selTower)
viz.setState("gold", gold)
viz.setState("lives", lives)
viz.setState("score", score)
viz.setState("spawned", spawned)
viz.setState("spawnCd", spawnCd)
viz.setState("towers", towers)
viz.setState("enemies", enemies)
viz.setState("beams", beams)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "حارس قلعة قدس — {cfg[0]}", grid: false, axes: false, bounds: [-5.6, 5.6, -5.8, 5.8], touch: true)
scene.polygon("bg", [[-5.5, -5.6], [5.5, -5.6], [5.5, 5.6], [-5.5, 5.6]], stroke: "#1E293B", fill: cfg[1], closed: true)

# Winding illuminated battlefield road
scene.curve("road_outer", path, color: cfg[2], strokeWidth: 16.0, glow: false)
scene.curve("road_glow", path, color: cfg[3], strokeWidth: 2.2, glow: true)

# Ornate Golden-Domed Citadel at the end of the path!
goal = path[path.length - 1]
gx = goal[0]
gy = goal[1]
scene.circle("cit_glow", [gx, gy], 1.15, stroke: "#FBBF2455", fill: "#F59E0B22")
scene.polygon("cit_base", [[gx - 0.72, gy - 0.55], [gx + 0.72, gy - 0.55], [gx + 0.72, gy + 0.25], [gx - 0.72, gy + 0.25]], stroke: "#F59E0B", fill: "#1E293B", closed: true)
scene.arc("cit_dome", [gx, gy + 0.22], 0.55, 0.0, 3.14159, color: "#FDE047")
scene.circle("cit_spire", [gx, gy + 0.85], 0.11, stroke: "#FEF08A", fill: "#FBBF24")

# Render glowing build pads
var pdi = 0
while pdi < pads.length:
    pd = pads[pdi]
    scene.circle("pad_{pdi}", [pd[0], pd[1]], 0.48, stroke: "#94A3B866", fill: "#0F172AAA")
    scene.circle("padi_{pdi}", [pd[0], pd[1]], 0.14, stroke: cfg[3], fill: "#00000000")
    pdi = pdi + 1

# Render constructed towers (with level crowns & range halos)
var twi = 0
while twi < towers.length:
    tw = towers[twi]
    tx = tw[0]
    ty = tw[1]
    tType = tw[2]
    lvl = tw[3]
    tCol = if tType == 1: "#38BDF8" else: (if tType == 2: "#67E8F9" else: "#FBBF24")
    tFill = if tType == 1: "#0C4A6E" else: (if tType == 2: "#164E63" else: "#78350F")
    scene.circle("twr_{twi}", [tx, ty], 0.55, stroke: tCol, fill: tFill)
    scene.polygon("twt_{twi}", [[tx, ty + 0.44], [tx + 0.36, ty - 0.26], [tx - 0.36, ty - 0.26]], stroke: "#F8FAFC", fill: tCol, closed: true)
    if lvl >= 2:
        scene.circle("twu_{twi}", [tx, ty], 0.72, stroke: "#FDE04788", fill: "#00000000")
    if lvl >= 3:
        scene.circle("twu3_{twi}", [tx, ty], 0.84, stroke: "#F59E0B", fill: "#F59E0B18")
    twi = twi + 1

# Render enemies with health bars
var eni = 0
while eni < enemies.length:
    e = enemies[eni]
    ex = e[0]
    ey = e[1]
    rad = if e[6] == 3: 0.62 else: (if e[6] == 2: 0.38 else: 0.30)
    eCol = if e[7] > 0.0: "#67E8F9" else: (if e[6] == 3: "#E879F9" else: (if e[6] == 2: "#F97316" else: "#FB7185"))
    scene.circle("en_{eni}", [ex, ey], rad, stroke: "#F8FAFC", fill: eCol)
    hf = e[3] / e[4]
    bw = rad * 2.2
    scene.segment("ehp_{eni}", [ex - bw * 0.5, ey + rad + 0.16], [ex - bw * 0.5 + bw * hf, ey + rad + 0.16], color: "#34D399", strokeWidth: 3.0)
    eni = eni + 1

# Render glowing attack beams
var bmi = 0
while bmi < beams.length:
    bm = beams[bmi]
    scene.curve("bm_{bmi}", [[bm[0], bm[1]], [bm[2], bm[3]]], color: bm[4], strokeWidth: 3.6, glow: true, showHead: true)
    bmi = bmi + 1

if victory:
    scene.polygon("v_bg", [[-4.6, -1.0], [4.6, -1.0], [4.6, 1.0], [-4.6, 1.0]], stroke: "#FBBF24", fill: "#090D1FEE", closed: true)
    scene.label("v_t", [-3.3, 0.05], "🏆 دافعت عن القبة الذهبية عبر 5 مراحل!", color: "#FDE047")
else if gameOver:
    scene.polygon("g_bg", [[-4.4, -0.9], [4.4, -0.9], [4.4, 0.9], [-4.4, 0.9]], stroke: "#FB7185", fill: "#1A070DEE", closed: true)
    scene.label("g_t", [-2.9, 0.05], "🛡️ سقطت القلعة — اضغط إعادة للمحاولة", color: "#FB7185")
else:
    scene.label("td_h", [-4.6, -5.32], "المس أي دائرة فارغة لبناء برج، أو المس برجاً قائماً لترقيته (65g)", color: "#94A3B8")

tName = if selTower == 1: "ليزر" else: (if selTower == 2: "صقيع" else: "بلازما")
scene.readout("المرحلة", "{stage}/5", color: cfg[3])
scene.readout("الذهب", "{gold}g", color: "#FBBF24")
scene.readout("القلعة", "{lives} 🏰", color: "#FB7185")
scene.readout("البرج المختار", tName, color: "#38BDF8")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 4. CRYSTAL CAVERN CLIMBER — 5-Stage Vertical Platformer + Double-Jump
// ============================================================================

QudsWorkspace buildCrystalCavernClimberWorkspace() => QudsWorkspace(
      name: 'game_crystal_cavern_climber',
      packageName: 'game_crystal_cavern_climber',
      entryPoint: 'main.quds',
      files: {
        'assets/realms.json': '''{
  "game": "فارس الأعماق — Crystal Cavern Climber",
  "realms": 5,
  "mechanics": ["Touch Steer", "Double Jump", "Spring Pads", "Moving Bridges", "Summit Portals"]
}
''',
        'game/realms.quds':
            '''# 5 Handcrafted Vertical Platformer Realms with Moving Bridges, Springs & Sentinels

realmMeta(stage: int) -> List:
    # [title, bg, archColor, platFill, accent, hazardColor]
    if stage == 1:
        return ["المرحلة 1 · كهف الزمرد", "#041315", "#064E3B44", "#0F3D3E", "#34D399", "#0EA5E9"]
    if stage == 2:
        return ["المرحلة 2 · أطلال السماء الذهبية", "#0B1124", "#1E3A8A44", "#3B2F1E", "#FBBF24", "#38BDF8"]
    if stage == 3:
        return ["المرحلة 3 · قلب البركان", "#1A0805", "#7C2D1244", "#451A03", "#F97316", "#EF4444"]
    if stage == 4:
        return ["المرحلة 4 · قصر الجليد المتلألئ", "#061523", "#0369A144", "#0C4A6E", "#67E8F9", "#38BDF8"]
    return ["المرحلة 5 · برج النجوم الأسمى", "#0E0520", "#581C8744", "#2E1065", "#E879F9", "#F43F5E"]

buildPlatforms(stage: int) -> List:
    # [x, y, halfWidth, moveAmp, moveSpd, hasSpring]
    if stage == 1:
        return [
            [0.0, -5.0, 4.6, 0.0, 0.0, false],
            [-2.4, -3.0, 1.5, 0.0, 0.0, false],
            [2.1, -1.3, 1.5, 0.0, 0.0, true],
            [-1.8, 1.1, 1.4, 0.9, 1.2, false],
            [2.0, 2.9, 1.4, 0.0, 0.0, false],
            [0.0, 4.7, 1.8, 0.0, 0.0, false],
        ]
    if stage == 2:
        return [
            [0.0, -5.0, 4.2, 0.0, 0.0, false],
            [2.4, -3.1, 1.3, 1.1, 1.5, false],
            [-2.2, -1.2, 1.3, 0.0, 0.0, true],
            [0.2, 1.3, 1.2, 1.8, 1.6, false],
            [-2.4, 3.1, 1.2, 0.0, 0.0, false],
            [1.6, 4.7, 1.6, 0.0, 0.0, false],
        ]
    if stage == 3:
        return [
            [0.0, -5.0, 3.8, 0.0, 0.0, true],
            [-2.6, -2.5, 1.2, 1.2, 1.9, false],
            [2.2, -0.5, 1.2, 1.2, -1.7, true],
            [-1.8, 2.0, 1.15, 1.4, 2.0, false],
            [2.0, 3.6, 1.15, 0.0, 0.0, false],
            [-0.4, 5.0, 1.5, 0.0, 0.0, false],
        ]
    if stage == 4:
        return [
            [0.0, -5.0, 3.6, 0.0, 0.0, false],
            [-2.8, -3.2, 1.1, 1.5, 2.1, false],
            [2.6, -1.4, 1.1, 1.5, -2.2, true],
            [0.0, 1.2, 1.1, 2.1, 2.3, false],
            [-2.4, 3.1, 1.1, 1.1, 2.0, false],
            [1.8, 4.9, 1.45, 0.0, 0.0, false],
        ]
    return [
        [0.0, -5.0, 3.4, 0.0, 0.0, true],
        [2.6, -2.4, 1.05, 1.6, 2.3, false],
        [-2.6, -0.4, 1.05, 1.6, -2.4, true],
        [1.8, 2.1, 1.0, 1.9, 2.6, false],
        [-2.0, 3.8, 1.0, 1.2, -2.2, false],
        [0.0, 5.1, 1.4, 0.0, 0.0, false],
    ]

buildGems(stage: int) -> List:
    # [x, y, collected(0/1)]
    plats = buildPlatforms(stage)
    var out = []
    var i = 1
    while i < plats.length - 1:
        p = plats[i]
        out.add([p[0], p[1] + 0.85, 0])
        i = i + 1
    return out

buildSentinels(stage: int) -> List:
    # [cx, cy, amp, spd]
    if stage == 1:
        return [[0.0, 0.0, 2.4, 1.4]]
    if stage == 2:
        return [[0.0, -2.0, 2.8, 1.8], [0.0, 2.2, 2.5, -1.7]]
    if stage == 3:
        return [[0.0, -1.4, 3.1, 2.1], [0.0, 2.8, 2.8, -2.1]]
    if stage == 4:
        return [[0.0, -2.2, 3.2, 2.4], [0.0, 0.3, 3.0, -2.3], [0.0, 3.6, 2.6, 2.2]]
    return [[0.0, -1.5, 3.4, 2.6], [0.0, 1.0, 3.4, -2.6], [0.0, 3.2, 3.0, 2.5]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.realms as rlm

clk = viz.animate(fps: 60)
ptr = viz.pointer()
btnJump = viz.button("cc_jump", label: "⬆️ قفزة / قفزة مزدوجة")
btnNext = viz.button("cc_next", label: "⏭️ العالم التالي")
btnReset = viz.button("cc_reset", label: "🔄 بداية جديدة")

var lastJump = viz.state("lastJump", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var hearts = viz.state("hearts", 3)
var hx = viz.state("hx", 0.0)
var hy = viz.state("hy", -4.4)
var hvx = viz.state("hvx", 0.0)
var hvy = viz.state("hvy", 0.0)
var jumpsLeft = viz.state("jumpsLeft", 2)
var invuln = viz.state("invuln", 0.0)
var capeTrail = viz.state("capeTrail", [[0.0, -4.4], [0.0, -4.5]])
var gems = viz.state("gems", rlm.buildGems(1))
var victory = viz.state("victory", false)
var gameOver = viz.state("gameOver", false)

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)

if btnReset > lastReset:
    lastReset = btnReset
    stage = 1
    score = 0
    hearts = 3
    hx = 0.0
    hy = -4.4
    hvx = 0.0
    hvy = 0.0
    jumpsLeft = 2
    invuln = 0.0
    gems = rlm.buildGems(1)
    victory = false
    gameOver = false
    audio.sfx("launch", volume: 0.7)

if btnNext > lastNext:
    lastNext = btnNext
    stage = if stage >= 5: 1 else: stage + 1
    hx = 0.0
    hy = -4.4
    hvx = 0.0
    hvy = 0.0
    jumpsLeft = 2
    hearts = 3
    gems = rlm.buildGems(stage)
    victory = false
    gameOver = false
    audio.sfx("levelup", volume: 0.8)

var wantJump = false
if btnJump > lastJump:
    lastJump = btnJump
    wantJump = true
if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if ptr.y > hy + 0.5:
        wantJump = true

plats = rlm.buildPlatforms(stage)
sentinels = rlm.buildSentinels(stage)
meta = rlm.realmMeta(stage)

if not gameOver and not victory:
    if invuln > 0.0:
        invuln = invuln - dt

    # Touch steer horizontally toward finger
    if ptr.down:
        diff = ptr.x - hx
        if diff > 0.25:
            hvx = 4.6
        else if diff < -0.25:
            hvx = -4.6
        else:
            hvx = diff * 5.0
    else:
        hvx = hvx * 0.84

    if wantJump and jumpsLeft > 0:
        hvy = if jumpsLeft == 2: 8.6 else: 7.9
        jumpsLeft = jumpsLeft - 1
        audio.sfx("jump", volume: 0.65, pitch: if jumpsLeft == 0: 1.28 else: 1.0)

    # Gravity & integrate
    prevY = hy
    hvy = hvy - 18.5 * dt
    if hvy < -12.0:
        hvy = -12.0
    hx = hx + hvx * dt
    hy = hy + hvy * dt

    if hx < -4.8:
        hx = -4.8
    if hx > 4.8:
        hx = 4.8

    # Platform landing & spring bounce pads
    var pi = 0
    while pi < plats.length:
        p = plats[pi]
        px = p[0] + math.sin(clk.time * p[4]) * p[3]
        py = p[1]
        hw = p[2]
        if hvy <= 0.0 and prevY >= py + 0.25 and hy <= py + 0.42:
            if hx >= px - hw - 0.28 and hx <= px + hw + 0.28:
                hy = py + 0.42
                if p[5]:
                    hvy = 12.2
                    jumpsLeft = 1
                    audio.sfx("boost", volume: 0.75)
                else:
                    hvy = 0.0
                    jumpsLeft = 2
        pi = pi + 1

    # Fall into magma/abyss hazard
    if hy < -5.8:
        hearts = hearts - 1
        hx = 0.0
        hy = -4.3
        hvy = 0.0
        invuln = 1.4
        audio.sfx("crash", volume: 0.75)

    # Collect floating crystal gems
    var gi = 0
    while gi < gems.length:
        g = gems[gi]
        if g[2] == 0:
            dx = hx - g[0]
            dy = hy - g[1]
            if dx * dx + dy * dy < 0.72:
                g[2] = 1
                score = score + 150
                audio.sfx("coin", volume: 0.75)
        gi = gi + 1

    # Patrolling sentinel hazard orbs
    if invuln <= 0.0:
        var si = 0
        while si < sentinels.length:
            sn = sentinels[si]
            sx = sn[0] + math.sin(clk.time * sn[3] + si) * sn[2]
            sy = sn[1]
            dx = hx - sx
            dy = hy - sy
            if dx * dx + dy * dy < 0.62:
                hearts = hearts - 1
                invuln = 1.4
                hvy = 5.5
                audio.sfx("crash", volume: 0.75)
                break
            si = si + 1

    # Check Golden Summit Portal at top platform!
    topP = plats[plats.length - 1]
    portX = topP[0]
    portY = topP[1] + 0.95
    pdx = hx - portX
    pdy = hy - portY
    if pdx * pdx + pdy * pdy < 0.92:
        score = score + 400
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            hx = 0.0
            hy = -4.4
            hvx = 0.0
            hvy = 0.0
            jumpsLeft = 2
            gems = rlm.buildGems(stage)
            audio.sfx("levelup", volume: 0.85)

    if hearts <= 0:
        gameOver = true
        audio.sfx("crash", volume: 0.9)

    # Update flowing glowing cape trail
    var nextCape = [[hx, hy - 0.05]]
    var ci = 0
    while ci < capeTrail.length and ci < 6:
        nextCape.add(capeTrail[ci])
        ci = ci + 1
    capeTrail = nextCape

viz.setState("lastJump", lastJump)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("hearts", hearts)
viz.setState("hx", hx)
viz.setState("hy", hy)
viz.setState("hvx", hvx)
viz.setState("hvy", hvy)
viz.setState("jumpsLeft", jumpsLeft)
viz.setState("invuln", invuln)
viz.setState("capeTrail", capeTrail)
viz.setState("gems", gems)
viz.setState("victory", victory)
viz.setState("gameOver", gameOver)

scene = viz.scene(title: "فارس الأعماق — {meta[0]}", grid: false, axes: false, bounds: [-5.5, 5.5, -6.2, 6.6], touch: true)
scene.polygon("bg", [[-5.4, -6.0], [5.4, -6.0], [5.4, 6.4], [-5.4, 6.4]], stroke: "#1E293B", fill: meta[1], closed: true)
# Atmospheric cavern arches
scene.arc("arch1", [0.0, -5.8], 6.4, 0.2, 2.94, color: meta[2])
scene.arc("arch2", [0.0, -5.8], 9.2, 0.35, 2.79, color: meta[2])
# Glowing hazard floor
scene.polygon("haz", [[-5.4, -6.0], [5.4, -6.0], [5.4, -5.55], [-5.4, -5.55]], stroke: meta[5], fill: "#EF444438", closed: true)

# Render platforms & spring bounce pads
var pi2 = 0
while pi2 < plats.length:
    p = plats[pi2]
    px = p[0] + math.sin(clk.time * p[4]) * p[3]
    py = p[1]
    hw = p[2]
    scene.polygon("pl_{pi2}", [[px - hw, py - 0.18], [px + hw, py - 0.18], [px + hw, py + 0.14], [px - hw, py + 0.14]], stroke: meta[4], fill: meta[3], closed: true)
    if p[5]:
        # Golden spring bounce pad
        scene.polygon("sp_{pi2}", [[px - 0.42, py + 0.14], [px + 0.42, py + 0.14], [px + 0.32, py + 0.34], [px - 0.32, py + 0.34]], stroke: "#FDE047", fill: "#F59E0B", closed: true)
    pi2 = pi2 + 1

# Render swirling Golden Summit Portal
topPl = plats[plats.length - 1]
ptx = topPl[0]
pty = topPl[1] + 0.95
scene.circle("prt_g", [ptx, pty], 0.72, stroke: "#FDE04788", fill: "#F59E0B28")
scene.circle("prt_i", [ptx, pty], 0.44, stroke: "#38BDF8", fill: "#A855F755")
scene.arc("prt_s", [ptx, pty], 0.58, clk.time * 4.5, clk.time * 4.5 + 3.8, color: "#FDE047")

# Render rotating diamond crystal gems
var gi2 = 0
while gi2 < gems.length:
    g = gems[gi2]
    if g[2] == 0:
        bob = math.sin(clk.time * 4.5 + gi2) * 0.12
        gx = g[0]
        gy = g[1] + bob
        scene.polygon("gm_{gi2}", [[gx, gy + 0.30], [gx + 0.24, gy], [gx, gy - 0.30], [gx - 0.24, gy]], stroke: "#E0F2FE", fill: "#38BDF8CC", closed: true)
    gi2 = gi2 + 1

# Render patrolling sentinel orbs
var si2 = 0
while si2 < sentinels.length:
    sn = sentinels[si2]
    sx = sn[0] + math.sin(clk.time * sn[3] + si2) * sn[2]
    sy = sn[1]
    scene.circle("sng_{si2}", [sx, sy], 0.44, stroke: "#FB718566", fill: "#E11D4826")
    scene.circle("sn_{si2}", [sx, sy], 0.25, stroke: "#FDE047", fill: "#F43F5E")
    si2 = si2 + 1

# Render flowing cape trail + armored Crystal Knight hero
if capeTrail.length >= 2:
    scene.trail("cape", capeTrail, gradient: [meta[4], "#38BDF8", "#A855F7"], strokeWidth: 4.0, glow: true)
kFill = if invuln > 0.0: "#FB7185" else: "#1E3A5F"
scene.polygon("hero_b", [[hx - 0.26, hy - 0.32], [hx + 0.26, hy - 0.32], [hx + 0.30, hy + 0.16], [hx - 0.30, hy + 0.16]], stroke: meta[4], fill: kFill, closed: true)
scene.circle("hero_h", [hx, hy + 0.36], 0.24, stroke: "#E2E8F0", fill: "#0F172A")
scene.segment("hero_v", [hx - 0.12, hy + 0.38], [hx + 0.14, hy + 0.38], color: "#38BDF8", strokeWidth: 3.0)

if victory:
    scene.polygon("vw", [[-4.6, -0.95], [4.6, -0.95], [4.6, 1.05], [-4.6, 1.05]], stroke: "#FBBF24", fill: "#0E0520EE", closed: true)
    scene.label("vw_t", [-3.3, 0.08], "🏆 بطل القمة! أتممت العوالم الخمسة · {score}", color: "#FDE047")
else if gameOver:
    scene.polygon("gw", [[-4.4, -0.9], [4.4, -0.9], [4.4, 0.9], [-4.4, 0.9]], stroke: "#FB7185", fill: "#1A0805EE", closed: true)
    scene.label("gw_t", [-2.9, 0.05], "💥 سقط الفارس — اضغط بداية جديدة", color: "#FB7185")
else:
    scene.label("cc_h", [-4.4, -5.85], "اسحب إصبعك يميناً/يساراً للحركة والمس فوقك أو زر القفز للقفز المزدوج", color: "#94A3B8")

scene.readout("العالم", "{stage}/5", color: meta[4])
scene.readout("النقاط", score, color: "#FBBF24")
scene.readout("القلوب", "{hearts} ❤️", color: "#FB7185")
scene.readout("القفزات", "{jumpsLeft}/2", color: "#38BDF8")
scene.render()
''',
      },
    );

// ============================================================================
// 5. GOLDEN ARCHER SIEGE — 5-Stage Ballistic Physics Archery & Fortress Siege
// ============================================================================

QudsWorkspace buildGoldenArcherSiegeWorkspace() => QudsWorkspace(
      name: 'game_golden_archer_siege',
      packageName: 'game_golden_archer_siege',
      entryPoint: 'main.quds',
      files: {
        'assets/fortresses.json': '''{
  "game": "سهام الرياح — Golden Archer Siege",
  "stages": 5,
  "arrows": ["Precision Arrow", "Explosive Fire Arrow", "Triple Volley"]
}
''',
        'game/fortress.quds':
            '''# 5 Scenic Fortress Siege Stages with Targets, Barrels, Shields & Dynamic Wind

fortMeta(stage: int) -> List:
    # [title, skyTop, skyHorizon, mountainCol, accent, windAccel, arrowsQuota]
    if stage == 1:
        return ["المرحلة 1 · برج الحراسة", "#0A1428", "#1E3A5F55", "#0F172A", "#38BDF8", 0.35, 7]
    if stage == 2:
        return ["المرحلة 2 · قلاع الوادي", "#1A1025", "#7C2D1244", "#1C1917", "#F59E0B", -0.95, 7]
    if stage == 3:
        return ["المرحلة 3 · جسر العاصفة", "#06191D", "#0F766E44", "#0B1F22", "#34D399", -1.95, 8]
    if stage == 4:
        return ["المرحلة 4 · حصن الدرع الحديدي", "#1F0A14", "#9F123944", "#180A12", "#FB7185", 1.55, 8]
    return ["المرحلة 5 · القلعة الملكية الكبرى", "#100724", "#6B21A844", "#140D26", "#FBBF24", -1.45, 9]

buildTargets(stage: int) -> List:
    # [x, y, kind(0=crystal target, 1=explosive barrel), alive(1/0)]
    if stage == 1:
        return [
            [2.4, -2.0, 0, 1],
            [4.1, -0.6, 0, 1],
            [3.2, -2.5, 1, 1],
            [4.5, -2.5, 0, 1],
        ]
    if stage == 2:
        return [
            [1.9, -1.6, 0, 1],
            [3.6, 0.4, 0, 1],
            [4.6, -2.4, 0, 1],
            [3.2, -2.4, 1, 1],
        ]
    if stage == 3:
        return [
            [1.6, -0.8, 0, 1],
            [2.8, -2.4, 1, 1],
            [3.8, -2.4, 0, 1],
            [4.7, 0.8, 0, 1],
            [4.2, -0.5, 1, 1],
        ]
    if stage == 4:
        return [
            [2.5, 1.2, 0, 1],
            [4.4, 1.4, 0, 1],
            [3.8, -1.2, 1, 1],
            [4.6, -2.5, 0, 1],
            [2.4, -2.5, 0, 1],
        ]
    return [
        [2.0, -2.4, 0, 1],
        [3.4, -2.4, 1, 1],
        [4.7, -2.4, 0, 1],
        [3.3, -0.2, 0, 1],
        [3.4, 1.8, 0, 1],
        [4.6, 0.2, 1, 1],
    ]

buildShields(stage: int) -> List:
    # Moving iron shields blocking direct shots: [x, cy, amp, spd, halfH]
    if stage == 1:
        return []
    if stage == 2:
        return [[1.0, -1.0, 1.4, 1.6, 0.85]]
    if stage == 3:
        return [[0.8, 0.2, 1.6, 1.9, 0.9]]
    if stage == 4:
        return [[0.9, -0.4, 1.8, 2.1, 0.95], [3.2, 0.4, 1.3, -1.8, 0.8]]
    return [[0.7, 0.0, 1.9, 2.2, 0.95], [2.4, 0.6, 1.6, -2.1, 0.85]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:math as math
use game.fortress as fort

clk = viz.animate(fps: 60)
ptr = viz.pointer()
btnPrec = viz.button("ar_t1", label: "🏹 سهم دقيق")
btnFire = viz.button("ar_t2", label: "🔥 سهم متفجر")
btnVolley = viz.button("ar_t3", label: "✨ وابل ثلاثي")
btnNext = viz.button("ar_next", label: "⏭️ القلعة التالية")
btnReset = viz.button("ar_reset", label: "🔄 إعادة")

var lastT1 = viz.state("lastT1", 0)
var lastT2 = viz.state("lastT2", 0)
var lastT3 = viz.state("lastT3", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var wasDown = viz.state("wasDown", false)
var stage = viz.state("stage", 1)
var arrowKind = viz.state("arrowKind", 1)
var score = viz.state("score", 0)
var arrowsLeft = viz.state("arrowsLeft", 7)
var aimX = viz.state("aimX", -2.2)
var aimY = viz.state("aimY", -1.2)
var targets = viz.state("targets", fort.buildTargets(1))
var arrows = viz.state("arrows", [])
var blasts = viz.state("blasts", [])
var victory = viz.state("victory", false)
var stageFailed = viz.state("stageFailed", false)

dt = if clk.dt > 0.045: 0.045 else: (if clk.dt < 0.005: 0.016 else: clk.dt)
bowX = -4.6
bowY = -1.7

if btnPrec > lastT1:
    lastT1 = btnPrec
    arrowKind = 1
    audio.sfx("click", volume: 0.5)
if btnFire > lastT2:
    lastT2 = btnFire
    arrowKind = 2
    audio.sfx("click", volume: 0.5)
if btnVolley > lastT3:
    lastT3 = btnVolley
    arrowKind = 3
    audio.sfx("click", volume: 0.5)

if btnReset > lastReset:
    lastReset = btnReset
    stage = 1
    score = 0
    meta0 = fort.fortMeta(1)
    arrowsLeft = meta0[6]
    targets = fort.buildTargets(1)
    arrows = []
    blasts = []
    victory = false
    stageFailed = false
    audio.sfx("launch", volume: 0.7)

if btnNext > lastNext:
    lastNext = btnNext
    stage = if stage >= 5: 1 else: stage + 1
    metaN = fort.fortMeta(stage)
    arrowsLeft = metaN[6]
    targets = fort.buildTargets(stage)
    arrows = []
    blasts = []
    victory = false
    stageFailed = false
    audio.sfx("levelup", volume: 0.8)

meta = fort.fortMeta(stage)
wind = meta[5]
shields = fort.buildShields(stage)

# Aim while dragging; fire arrow(s) on finger release!
if not victory and not stageFailed:
    if ptr.down:
        aimX = ptr.x
        aimY = ptr.y
        wasDown = true
    else if wasDown:
        wasDown = false
        if arrowsLeft > 0:
            var vx = (aimX - bowX) * 2.55
            var vy = (aimY - bowY) * 2.55
            if vx < 2.2:
                vx = 2.2
            if vx > 13.5:
                vx = 13.5
            if vy < -2.0:
                vy = -2.0
            if vy > 11.5:
                vy = 11.5
            arrowsLeft = arrowsLeft - 1
            if arrowKind == 3:
                arrows.add([bowX, bowY, vx, vy + 1.15, 1, [[bowX, bowY]]])
                arrows.add([bowX, bowY, vx, vy, 1, [[bowX, bowY]]])
                arrows.add([bowX, bowY, vx, vy - 1.15, 1, [[bowX, bowY]]])
                audio.sfx("launch", volume: 0.75, pitch: 1.2)
            else:
                arrows.add([bowX, bowY, vx, vy, arrowKind, [[bowX, bowY]]])
                audio.sfx("launch", volume: 0.7)

    # Simulate flying arrows with gravity + live wind + shields + barrel chain blasts!
    var nextArrows = []
    var ai = 0
    while ai < arrows.length:
        ar = arrows[ai]
        ax = ar[0] + ar[2] * dt
        ay = ar[1] + ar[3] * dt
        avx = ar[2] + wind * dt
        avy = ar[3] - 9.4 * dt
        ak = ar[4]
        var trail = ar[5]
        trail.add([ax, ay])
        if trail.length > 10:
            var trimmed = []
            var ti = trail.length - 10
            while ti < trail.length:
                trimmed.add(trail[ti])
                ti = ti + 1
            trail = trimmed

        var alive = ax < 6.0 and ay > -3.6 and ax > -6.0
        # Shield deflect check
        if alive:
            var shi = 0
            while shi < shields.length:
                sh = shields[shi]
                sy = sh[1] + math.sin(clk.time * sh[3] + shi) * sh[2]
                if (ax - sh[0]).abs() < 0.28 and (ay - sy).abs() < sh[4]:
                    alive = false
                    blasts.add([ax, ay, 0.25, "#94A3B8"])
                    audio.sfx("paddle", volume: 0.6, pitch: 0.7)
                    break
                shi = shi + 1

        # Target & barrel hit check
        if alive:
            var tgi = 0
            while tgi < targets.length:
                tg = targets[tgi]
                if tg[3] == 1:
                    dx = ax - tg[0]
                    dy = ay - tg[1]
                    if dx * dx + dy * dy < 0.56:
                        tg[3] = 0
                        alive = false
                        score = score + 200
                        isExpl = (ak == 2) or (tg[2] == 1)
                        blasts.add([tg[0], tg[1], 0.35, if isExpl: "#F97316" else: "#38BDF8"])
                        audio.sfx(if isExpl: "explosion" else: "brick", volume: 0.78)
                        if isExpl:
                            # Splash damage radius destroys nearby crystals/barrels!
                            var sj = 0
                            while sj < targets.length:
                                if targets[sj][3] == 1:
                                    sdx = targets[sj][0] - tg[0]
                                    sdy = targets[sj][1] - tg[1]
                                    if sdx * sdx + sdy * sdy < 3.6:
                                        targets[sj][3] = 0
                                        score = score + 180
                                        blasts.add([targets[sj][0], targets[sj][1], 0.30, "#FBBF24"])
                                sj = sj + 1
                        break
                tgi = tgi + 1

        if alive:
            nextArrows.add([ax, ay, avx, avy, ak, trail])
        ai = ai + 1
    arrows = nextArrows

    # Count remaining crystal targets (kind == 0)
    var crystalsLeft = 0
    var ci = 0
    while ci < targets.length:
        if targets[ci][2] == 0 and targets[ci][3] == 1:
            crystalsLeft = crystalsLeft + 1
        ci = ci + 1

    if crystalsLeft == 0:
        score = score + arrowsLeft * 100
        if stage >= 5:
            victory = true
            audio.sfx("levelup", volume: 0.95)
        else:
            stage = stage + 1
            metaNext = fort.fortMeta(stage)
            arrowsLeft = metaNext[6]
            targets = fort.buildTargets(stage)
            arrows = []
            audio.sfx("levelup", volume: 0.85)
    else if arrowsLeft == 0 and arrows.length == 0:
        stageFailed = true
        audio.sfx("crash", volume: 0.75)

# Animate expanding blast rings
var nextBlasts = []
var bli = 0
while bli < blasts.length:
    bl = blasts[bli]
    nr = bl[2] + dt * 4.2
    if nr < 1.65:
        nextBlasts.add([bl[0], bl[1], nr, bl[3]])
    bli = bli + 1
blasts = nextBlasts

viz.setState("lastT1", lastT1)
viz.setState("lastT2", lastT2)
viz.setState("lastT3", lastT3)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("wasDown", wasDown)
viz.setState("stage", stage)
viz.setState("arrowKind", arrowKind)
viz.setState("score", score)
viz.setState("arrowsLeft", arrowsLeft)
viz.setState("aimX", aimX)
viz.setState("aimY", aimY)
viz.setState("targets", targets)
viz.setState("arrows", arrows)
viz.setState("blasts", blasts)
viz.setState("victory", victory)
viz.setState("stageFailed", stageFailed)

scene = viz.scene(title: "سهام الرياح — {meta[0]}", grid: false, axes: false, bounds: [-6.0, 6.0, -4.2, 4.4], touch: true)
# Scenic sky + horizon glow + distant layered mountains
scene.polygon("sky", [[-5.9, -4.0], [5.9, -4.0], [5.9, 4.2], [-5.9, 4.2]], stroke: "#1E293B", fill: meta[1], closed: true)
scene.polygon("hor", [[-5.9, -3.4], [5.9, -3.4], [5.9, 0.4], [-5.9, 0.4]], stroke: "#00000000", fill: meta[2], closed: true)
scene.polygon("mtn", [[-5.9, -3.4], [-3.8, 0.2], [-1.5, -1.6], [0.8, 0.9], [3.0, -1.2], [5.9, 0.6], [5.9, -3.4]], stroke: "#33415555", fill: meta[3], closed: true)
scene.polygon("gnd", [[-5.9, -4.0], [5.9, -4.0], [5.9, -3.15], [-5.9, -3.15]], stroke: meta[4], fill: "#0F172A", closed: true)

# Animated wind ribbons across the upper sky
wShift = (clk.time * wind * 1.4) % 4.0
scene.curve("w1", [[-2.5 + wShift, 3.2], [-0.5 + wShift, 3.45], [1.4 + wShift, 3.2]], color: meta[4], strokeWidth: 2.0, glow: true)
scene.curve("w2", [[-1.2 + wShift, 2.55], [0.6 + wShift, 2.75], [2.4 + wShift, 2.55]], color: "#94A3B888", strokeWidth: 1.5, glow: false)

# Ornate Archer Bastion & Hero with live rotating Recurve Bow!
scene.polygon("bast", [[-5.5, -3.15], [-3.9, -3.15], [-4.05, -2.05], [-5.35, -2.05]], stroke: "#F59E0B", fill: "#1E293B", closed: true)
scene.circle("arch_h", [bowX - 0.12, bowY + 0.34], 0.22, stroke: "#FDE047", fill: "#0F172A")
scene.polygon("arch_b", [[bowX - 0.30, bowY - 0.35], [bowX + 0.06, bowY - 0.35], [bowX + 0.04, bowY + 0.14], [bowX - 0.28, bowY + 0.14]], stroke: "#38BDF8", fill: "#1E3A5F", closed: true)
aimAng = math.atan2(aimY - bowY, aimX - bowX)
scene.arc("bow_arc", [bowX, bowY], 0.56, aimAng - 1.15, aimAng + 1.15, color: "#FBBF24")

# Dotted trajectory preview while aiming
if ptr.down:
    var pvx = (aimX - bowX) * 2.55
    pvy = (aimY - bowY) * 2.55
    if pvx < 2.2:
        pvx = 2.2
    if pvx > 13.5:
        pvx = 13.5
    var step = 1
    while step <= 8:
        tt = step * 0.11
        px = bowX + pvx * tt + 0.5 * wind * tt * tt
        py = bowY + pvy * tt - 4.7 * tt * tt
        scene.circle("pr_{step}", [px, py], 0.075, stroke: "#FDE047", fill: "#FDE047")
        step = step + 1

# Fortress masonry platforms on the right
scene.polygon("f_twr1", [[1.4, -3.15], [5.3, -3.15], [5.3, -2.85], [1.4, -2.85]], stroke: "#64748B", fill: "#1E293B", closed: true)
scene.polygon("f_twr2", [[2.8, -2.85], [5.1, -2.85], [5.1, -0.9], [2.8, -0.9]], stroke: "#47556988", fill: "#0F172A99", closed: true)
if stage >= 4:
    scene.arc("f_dome", [3.4, 2.2], 0.72, 0.0, 3.14159, color: "#FBBF24")

# Moving Iron Shields
var shi2 = 0
while shi2 < shields.length:
    sh = shields[shi2]
    sy = sh[1] + math.sin(clk.time * sh[3] + shi2) * sh[2]
    scene.polygon("sh_{shi2}", [[sh[0] - 0.16, sy - sh[4]], [sh[0] + 0.16, sy - sh[4]], [sh[0] + 0.16, sy + sh[4]], [sh[0] - 0.16, sy + sh[4]]], stroke: "#CBD5E1", fill: "#475569", closed: true)
    shi2 = shi2 + 1

# Targets (Crystals & Explosive Oil Barrels)
var tgi2 = 0
while tgi2 < targets.length:
    tg = targets[tgi2]
    if tg[3] == 1:
        tx = tg[0]
        ty = tg[1]
        if tg[2] == 0:
            scene.circle("tgg_{tgi2}", [tx, ty], 0.48, stroke: "#38BDF855", fill: "#0EA5E922")
            scene.polygon("tg_{tgi2}", [[tx, ty + 0.36], [tx + 0.30, ty], [tx, ty - 0.36], [tx - 0.30, ty]], stroke: "#E0F2FE", fill: "#38BDF8", closed: true)
        else:
            scene.polygon("br_{tgi2}", [[tx - 0.28, ty - 0.34], [tx + 0.28, ty - 0.34], [tx + 0.28, ty + 0.34], [tx - 0.28, ty + 0.34]], stroke: "#FDE047", fill: "#DC2626", closed: true)
            scene.circle("brf_{tgi2}", [tx, ty], 0.12, stroke: "#FEF08A", fill: "#F97316")
    tgi2 = tgi2 + 1

# Flying arrows with glowing trails
var ai2 = 0
while ai2 < arrows.length:
    ar = arrows[ai2]
    tr = ar[5]
    aCol = if ar[4] == 2: "#F97316" else: "#FDE047"
    if tr.length >= 2:
        scene.trail("atr_{ai2}", tr, gradient: ["#FFFFFF", aCol, "#38BDF8"], strokeWidth: 3.0, glow: true, showHead: true)
    ai2 = ai2 + 1

# Explosion blasts
var bli2 = 0
while bli2 < blasts.length:
    bl = blasts[bli2]
    scene.circle("bl_{bli2}", [bl[0], bl[1]], bl[2], stroke: bl[3], fill: "#F9731628")
    bli2 = bli2 + 1

if victory:
    scene.polygon("aw", [[-4.8, -0.9], [4.8, -0.9], [4.8, 1.0], [-4.8, 1.0]], stroke: "#FBBF24", fill: "#100724EE", closed: true)
    scene.label("aw_t", [-3.5, 0.08], "🏆 أسطورة الرماية! فتحت الـ 5 قلاع · {score}", color: "#FDE047")
else if stageFailed:
    scene.polygon("af", [[-4.6, -0.9], [4.6, -0.9], [4.6, 0.9], [-4.6, 0.9]], stroke: "#FB7185", fill: "#1F0A14EE", closed: true)
    scene.label("af_t", [-3.1, 0.05], "🏹 نفدت السهام — اضغط إعادة للمحاولة", color: "#FB7185")
else:
    scene.label("ar_h", [-5.0, -3.72], "اسحب للتصويب نحو القلعة ثم ارفع إصبعك لإطلاق السهم (راقب اتجاه الرياح!)", color: "#94A3B8")

kLbl = if arrowKind == 1: "دقيق" else: (if arrowKind == 2: "متفجر 🔥" else: "ثلاثي ✨")
scene.readout("القلعة", "{stage}/5", color: meta[4])
scene.readout("السهام", "{arrowsLeft} 🏹", color: "#FBBF24")
scene.readout("الرياح", wind, unit: "m/s", color: "#38BDF8")
scene.readout("النوع", kLbl, color: "#FB7185")
scene.readout("النقاط", score, color: "#34D399")
scene.render()
''',
      },
    );

/// The 5 flagship multi-stage handcrafted games ready to launch in 1 tap.
final List<StudioProjectTemplate> flagshipMultiStageGameTemplates = [
  StudioProjectTemplate(
    id: 'game_star_vanguard_odyssey',
    nameAr: '🚀 فرسان النجوم: رحلة المجرات (5 مراحل + زعيم)',
    nameEn: 'Star Vanguard Odyssey (5 Biomes + Boss)',
    subtitleAr:
        '5 عوالم فضائية · ترقيات أسلحة ودرع · نبضة Nova · زعيم آلي عملاق',
    subtitleEn:
        '5 space biomes · power-ups & shield · Nova bomb · Dreadnought Boss',
    icon: Icons.rocket_launch_rounded,
    accentColor: const Color(0xFF38BDF8),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.actionSpace,
    stagesCount: 5,
    builder: buildStarVanguardOdysseyWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_prism_laser_citadel',
    nameAr: '💎 ساحر المرايا والليزر (5 مراحل ألغاز ضوئية)',
    nameEn: 'Prism Laser Citadel (5 Optical Stages)',
    subtitleAr:
        'مرايا دوارة · موشور شطر الليزر · بوابات انتقال كمية · بلورات مضيئة',
    subtitleEn:
        'Rotatable mirrors · prism splitters · quantum portals · glowing rays',
    icon: Icons.auto_awesome_rounded,
    accentColor: const Color(0xFFA855F7),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.puzzlesLogic,
    stagesCount: 5,
    builder: buildPrismLaserCitadelWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_quds_citadel_defense',
    nameAr: '🏰 حارس قلعة قدس: دفاع الأبراج (5 خرائط + زعيم)',
    nameEn: 'Quds Citadel Defense (5 Maps + Siege Boss)',
    subtitleAr:
        '3 أبراج قابلة للترقية (ليزر/صقيع/بلازما) · اقتصاد ذهب · زعيم الحصار',
    subtitleEn:
        '3 upgradeable towers (Laser/Frost/Solar) · gold economy · Siege Boss',
    icon: Icons.castle_rounded,
    accentColor: const Color(0xFFF59E0B),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.defensePhysics,
    stagesCount: 5,
    builder: buildQudsCitadelDefenseWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_crystal_cavern_climber',
    nameAr: '⚔️ فارس الأعماق: تسلق العوالم الخمسة (5 مراحل)',
    nameEn: 'Crystal Cavern Climber (5 Vertical Realms)',
    subtitleAr: '5 عوالم منصات · قفز مزدوج · جسور متحركة · نوابض وبوابات قمة',
    subtitleEn:
        '5 platformer realms · double-jump · moving bridges · spring pads',
    icon: Icons.landscape_rounded,
    accentColor: const Color(0xFF10B981),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.racingPlatformer,
    stagesCount: 5,
    builder: buildCrystalCavernClimberWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_golden_archer_siege',
    nameAr: '🏹 سهام الرياح: حصار القلاع الملكية (5 قلاع فيزيائية)',
    nameEn: 'Golden Archer Siege (5 Physics Fortresses)',
    subtitleAr:
        'رماية بالجاذبية والرياح · 3 أنواع سهام · براميل متفجرة ودروع متحركة',
    subtitleEn:
        'Gravity & wind ballistics · 3 arrow modes · explosive barrels & shields',
    icon: Icons.gps_fixed_rounded,
    accentColor: const Color(0xFFFB7185),
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.defensePhysics,
    stagesCount: 5,
    builder: buildGoldenArcherSiegeWorkspace,
  ),
];
