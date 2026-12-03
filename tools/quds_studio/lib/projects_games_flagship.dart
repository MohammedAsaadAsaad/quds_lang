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
    # [title, bg, accent, emitR, emitC, emitDir(0=R,1=D,2=L,3=U), story]
    if stage == 1:
        return ["الفصل 1 · بوابة مرصد النور", "#060D1E", "#38BDF8", 5, 0, 0, "«أيقظ بلورة المرصد الأولى بتدوير المرايا الكريستالية»"]
    if stage == 2:
        return ["الفصل 2 · ممر الموشور الثنائي", "#04161A", "#34D399", 3, 0, 0, "«الموشور يشطر الشعاع — غذِّ البلورتين التوأمتين معاً»"]
    if stage == 3:
        return ["الفصل 3 · بوابات الزمن الكمية", "#120720", "#E879F9", 5, 0, 0, "«جدار الأوبسيديان حصين — اعبره عبر البوابة الكمية»"]
    if stage == 4:
        return ["الفصل 4 · حصن المرايا الثلاثي", "#161006", "#FBBF24", 6, 1, 3, "«ثلاث بلورات نائمة تحرس خزائن المرصد — وجّه النور إليها»"]
    return ["الفصل 5 · قبة الكريستال الكبرى", "#0C061C", "#A78BFA", 6, 0, 0, "«اختبار الحكيم الأعظم: اجمع المرايا والموشور والبوابة لإضاءة القبة!»"]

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
use quds:assets as assets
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

hasEmitterSpr = assets.exists("assets/sprites/laser_emitter.png")
hasGemSpr = assets.exists("assets/sprites/crystal_gem.png")
hasPortalSpr = assets.exists("assets/sprites/arcane_portal.png")

scene = viz.scene(title: "ساحر المرايا — {meta[0]}", grid: false, axes: false, bounds: [-5.1, 5.1, -5.3, 5.3], touch: true, bgGradient: ["#040814", meta[1], "#090F22"])
# 1. Celestial Observatory backdrop + rotating golden astrolabe rings + drifting stardust
scene.circle("ast_1", [0.0, 0.0], 4.88, stroke: "#F59E0B33", fill: "#00000000")
scene.arc("ast_2", [0.0, 0.0], 4.65, clk.time * 0.28, clk.time * 0.28 + 2.4, color: meta[2])
scene.arc("ast_3", [0.0, 0.0], 4.65, clk.time * 0.28 + 3.14, clk.time * 0.28 + 5.54, color: "#FBBF2466")
var di = 0
while di < 8:
    dang = clk.time * 0.25 + di * 0.785
    scene.circle("dust_{di}", [math.cos(dang) * 4.78, math.sin(dang) * 4.78], 0.055, stroke: "#FFFFFF88", fill: meta[2])
    di = di + 1
scene.polygon("board_rim", [[-4.42, -4.42], [4.42, -4.42], [4.42, 4.42], [-4.42, 4.42]], stroke: "#F59E0B88", fill: "#070E1F", closed: true)
scene.polygon("board_bg", [[-4.26, -4.26], [4.26, -4.26], [4.26, 4.26], [-4.26, 4.26]], stroke: meta[2], fill: "#0B1326", closed: true)

# 2. Ornate sanctuary grid tiles, walls, emitters, mirrors, splitters & portals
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
            # Carved Obsidian Pillar with golden arabesque filigree
            scene.polygon("wl_{gr}_{gc}", [[cx - 0.55, cy - 0.55], [cx + 0.55, cy - 0.55], [cx + 0.55, cy + 0.55], [cx - 0.55, cy + 0.55]], stroke: "#64748B", fill: "#1E293B", closed: true)
            scene.polygon("wli_{gr}_{gc}", [[cx - 0.38, cy - 0.38], [cx + 0.38, cy - 0.38], [cx + 0.38, cy + 0.38], [cx - 0.38, cy + 0.38]], stroke: "#F59E0B88", fill: "#0F172A", closed: true)
            scene.polygon("wld_{gr}_{gc}", [[cx, cy + 0.24], [cx + 0.24, cy], [cx, cy - 0.24], [cx - 0.24, cy]], stroke: "#FBBF2466", fill: "#33415555", closed: true)
        else if cell == 2:
            # Celestial Astrolabe Laser Emitter (real PNG sprite when available)
            ep = 0.05 * math.sin(clk.time * 5.0)
            scene.circle("em_g", [cx, cy], 0.62 + ep, stroke: meta[2], fill: "#38BDF828")
            if hasEmitterSpr:
                scene.sprite("em_spr", [cx, cy], 1.24, 1.24, image: "assets/sprites/laser_emitter.png")
            else:
                scene.polygon("em_b", [[cx - 0.40, cy - 0.40], [cx + 0.40, cy - 0.40], [cx + 0.50, cy], [cx + 0.40, cy + 0.40], [cx - 0.40, cy + 0.40]], stroke: "#FBBF24", fill: "#1E3A5F", closed: true)
                scene.circle("em_r", [cx, cy], 0.28, stroke: "#FDE047", fill: "#0C4A6E")
                scene.circle("em_c", [cx, cy], 0.16, stroke: "#FFFFFF", fill: meta[2])
        else if cell == 3:
            # Radiant Energy Crystal Core (real PNG sprite, blooms emerald/gold when lit!)
            idx = gr * 7 + gc
            var isLit = false
            var hi = 0
            while hi < hitCores.length:
                if hitCores[hi] == idx:
                    isLit = true
                hi = hi + 1
            pulse = 0.07 * math.sin(clk.time * 6.0)
            if isLit:
                scene.circle("cg_{gr}_{gc}", [cx, cy], 0.62 + pulse, stroke: "#34D399AA", fill: "#10B98130")
                scene.arc("ca_{gr}_{gc}", [cx, cy], 0.52, clk.time * 4.0, clk.time * 4.0 + 3.8, color: "#FDE047")
            if hasGemSpr:
                gSz = if isLit: (1.14 + pulse * 0.4) else: 0.94
                gOp = if isLit: 1.0 else: 0.62
                scene.sprite("cr_{gr}_{gc}", [cx, cy], gSz, gSz, image: "assets/sprites/crystal_gem.png", opacity: gOp, rot: if isLit: math.sin(clk.time * 3.0) * 0.1 else: 0.0)
            else:
                cStroke = if isLit: "#34D399" else: "#475569"
                cFill = if isLit: "#10B98155" else: "#1E293B"
                scene.polygon("cr_{gr}_{gc}", [[cx, cy + 0.44], [cx + 0.44, cy], [cx, cy - 0.44], [cx - 0.44, cy]], stroke: cStroke, fill: cFill, closed: true)
                scene.circle("cc_{gr}_{gc}", [cx, cy], 0.17, stroke: "#FFFFFF", fill: if isLit: "#A7F3D0" else: "#64748B")
        else if cell == 4 or cell == 5:
            # Interactive faceted crystal mirror (tap to rotate!)
            scene.polygon("mb_{gr}_{gc}", [[cx - 0.54, cy - 0.54], [cx + 0.54, cy - 0.54], [cx + 0.54, cy + 0.54], [cx - 0.54, cy + 0.54]], stroke: "#38BDF866", fill: "#0F1E36CC", closed: true)
            scene.circle("mh_{gr}_{gc}", [cx, cy], 0.44, stroke: "#38BDF82A", fill: "#00000000")
            if cell == 4:
                scene.curve("mr_{gr}_{gc}", [[cx - 0.43, cy - 0.43], [cx + 0.43, cy + 0.43]], gradient: ["#FFFFFF", "#38BDF8", "#FFFFFF"], strokeWidth: 5.0, glow: true)
            else:
                scene.curve("mr_{gr}_{gc}", [[cx - 0.43, cy + 0.43], [cx + 0.43, cy - 0.43]], gradient: ["#FFFFFF", "#38BDF8", "#FFFFFF"], strokeWidth: 5.0, glow: true)
            scene.circle("mp_{gr}_{gc}", [cx, cy], 0.12, stroke: "#FBBF24", fill: "#FEF08A")
        else if cell == 6:
            # Faceted Triangular Prism Beam Splitter
            scene.circle("spg_{gr}_{gc}", [cx, cy], 0.52, stroke: "#A855F766", fill: "#A855F724")
            scene.polygon("sp_{gr}_{gc}", [[cx, cy + 0.46], [cx + 0.46, cy - 0.36], [cx - 0.46, cy - 0.36]], stroke: "#E879F9", fill: "#3B0764CC", closed: true)
            scene.polygon("spi_{gr}_{gc}", [[cx, cy + 0.22], [cx + 0.22, cy - 0.18], [cx - 0.22, cy - 0.18]], stroke: "#FFFFFF", fill: "#F0ABFC66", closed: true)
        else if cell == 7 or cell == 8:
            # Dual-Ring Swirling Quantum Portal (real PNG sprite when available)
            pCol = if cell == 7: "#E879F9" else: "#38BDF8"
            scene.circle("pt_{gr}_{gc}", [cx, cy], 0.54, stroke: pCol, fill: "#A855F728")
            if hasPortalSpr:
                pRot = if cell == 7: clk.time * 1.4 else: -clk.time * 1.4
                scene.sprite("pts_{gr}_{gc}", [cx, cy], 1.18, 1.18, image: "assets/sprites/arcane_portal.png", rot: pRot)
            else:
                scene.arc("pta_{gr}_{gc}", [cx, cy], 0.38, clk.time * 4.2, clk.time * 4.2 + 3.8, color: "#FDE047")
                scene.arc("ptb_{gr}_{gc}", [cx, cy], 0.24, -clk.time * 5.0, -clk.time * 5.0 + 3.2, color: pCol)
        gc = gc + 1
    gr = gr + 1

# 3. Glowing ray-traced laser beams + luminous reflection node sparks
var si = 0
while si < segs.length:
    s = segs[si]
    x1 = -3.6 + s[1] * 1.2
    y1 = 3.6 - s[0] * 1.2
    x2 = -3.6 + s[3] * 1.2
    y2 = 3.6 - s[2] * 1.2
    grad = if s[4] == 0: ["#38BDF8", "#A855F7", "#34D399"] else: ["#F472B6", "#FBBF24", "#38BDF8"]
    scene.curve("ray_{si}", [[x1, y1], [(x1 + x2) * 0.5, (y1 + y2) * 0.5], [x2, y2]], gradient: grad, strokeWidth: 3.8, glow: true)
    scene.circle("rn_{si}", [x2, y2], 0.11, stroke: "#FFFFFF", fill: meta[2])
    si = si + 1

# 4. Clamped Screen-Space Observatory Story & Progress Overlay (never clipped!)
scene.overlay(
    title: meta[0],
    subtitle: meta[6],
    bar: ["شحن البلورات", hitCores.length, if totalCores > 0: totalCores else: 1, "#34D399"],
    hint: if solved: (if allCleared: "🏆 أبدعت! أنرت جميع غرف المرصد الـ 5" else: "✨ شُحنت البلورات! المس الشاشة للانتقال إلى الفصل {stage + 1}") else: "المس أي مرآة زرقاء لتدويرها وتوجيه الشعاع نحو البلورات",
    banner: if solved: (if allCleared: "🏆 حكيم المرصد! أنرت القبة الكبرى" else: "✨ أُنيرت الغرفة! المس للمرحلة {stage + 1}") else: null,
    bannerBg: "#065F46"
)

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
    # [title, bg, pathColor, accent, waveTotal, hillCol, story]
    if stage == 1:
        return ["الفصل 1 · طريق الواحة الشرقية", "#071318", "#1E3A5F", "#38BDF8", 7, "#0B242B", "«قوافل الغزاة تقترب من الواحة — شيّد أبراج الليزر لحماية الطريق»"]
    if stage == 2:
        return ["الفصل 2 · جسر الوادي الذهبي", "#130D08", "#451A03", "#F59E0B", 9, "#24170D", "«العدو يتدفق عبر الجسر — برج الصقيع يبطئ الفرسان السريعين»"]
    if stage == 3:
        return ["الفصل 3 · حدائق الزمرد المسوّرة", "#041612", "#064E3B", "#34D399", 11, "#082920", "«الحشود تطوّق الحدائق — مدفع البلازما يدمر المجموعات معاً»"]
    if stage == 4:
        return ["الفصل 4 · بوابات النار القرمزية", "#1A070D", "#4C0519", "#FB7185", 13, "#2A0B15", "«المعركة اشتدت عند البوابات — رقِّ أبراجك للمستوى الثالث!»"]
    return ["الفصل 5 · حصار القبة الذهبية (الزعيم)", "#110820", "#3B0764", "#FBBF24", 10, "#1E0F36", "«قائد الحصار المدرّع يزحف نحو القبة — استنفر كل الأبراج!»"]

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
use quds:assets as assets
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

hasCitadelSpr = assets.exists("assets/sprites/golden_citadel.png")
hasTowerSpr = assets.exists("assets/sprites/tower_defense.png")
hasRaiderSpr = assets.exists("assets/sprites/siege_raider.png")
hasWarlordSpr = assets.exists("assets/sprites/warlord_orc.png")
hasBossSpr = assets.exists("assets/sprites/shadow_emperor.png")
hasPortalSpr = assets.exists("assets/sprites/arcane_portal.png")

scene = viz.scene(title: "حارس قلعة قدس — {cfg[0]}", grid: false, axes: false, bounds: [-5.6, 5.6, -5.8, 5.8], touch: true, bgGradient: ["#050A12", cfg[1], cfg[5]])
# 1. Battlefield terrain + layered hills, oasis groves & warm drifting lantern motes
scene.polygon("hill_n", [[-5.6, 5.8], [5.6, 5.8], [5.6, 4.9], [1.8, 5.1], [-2.2, 4.8], [-5.6, 5.2]], stroke: "#00000000", fill: cfg[5], closed: true)
scene.polygon("hill_s", [[-5.6, -5.8], [5.6, -5.8], [5.6, -5.0], [1.2, -5.2], [-2.6, -4.9], [-5.6, -5.1]], stroke: "#00000000", fill: cfg[5], closed: true)
treePos = [[-4.8, 5.1], [4.9, 5.0], [-4.9, -4.8], [-4.8, 2.2], [4.9, 0.2]]
var tri = 0
while tri < treePos.length:
    tp = treePos[tri]
    scene.circle("tr_s_{tri}", [tp[0], tp[1]], 0.42, stroke: cfg[3], fill: cfg[5])
    scene.circle("tr_c_{tri}", [tp[0] - 0.08, tp[1] + 0.08], 0.22, stroke: "#00000000", fill: "#10B98144")
    tri = tri + 1
var lm = 0
while lm < 6:
    lx = -4.5 + lm * 1.8 + math.sin(clk.time * 1.1 + lm * 1.7) * 0.4
    ly = -4.8 + ((clk.time * 0.55 + lm * 1.9) % 9.6)
    scene.circle("lmt_{lm}", [lx, ly], 0.06, stroke: "#FDE04788", fill: "#F59E0B")
    lm = lm + 1

# 2. Winding stone-bordered battlefield road with luminous center guide
scene.curve("road_rim", path, color: "#0F172A", strokeWidth: 20.0, glow: false)
scene.curve("road_outer", path, color: cfg[2], strokeWidth: 15.0, glow: false)
scene.curve("road_glow", path, color: cfg[3], strokeWidth: 2.2, glow: true)

# 3. Dark Enemy Spawn Portal at road entrance (real spinning PNG sprite when available)
spn = path[0]
scene.circle("spn_o", [spn[0] + 0.2, spn[1]], 0.72, stroke: "#FB718588", fill: "#88133744")
if hasPortalSpr:
    scene.sprite("spn_spr", [spn[0] + 0.22, spn[1]], 1.48, 1.48, image: "assets/sprites/arcane_portal.png", rot: clk.time * 1.6)
else:
    scene.arc("spn_a", [spn[0] + 0.2, spn[1]], 0.44, clk.time * 3.5, clk.time * 3.5 + 3.4, color: "#FDA4AF")

# 4. Majestic Golden Citadel of Quds (real hand-painted PNG sprite when available)
goal = path[path.length - 1]
gx = goal[0]
gy = goal[1]
flk = 0.05 * math.sin(clk.time * 12.0)
scene.circle("cit_glow", [gx, gy], 1.48 + flk, stroke: "#FBBF2466", fill: "#F59E0B22")
if hasCitadelSpr:
    scene.sprite("cit_spr", [gx, gy + 0.22], 2.48, 2.48, image: "assets/sprites/golden_citadel.png")
else:
    scene.polygon("cit_tl", [[gx - 0.96, gy - 0.56], [gx - 0.64, gy - 0.56], [gx - 0.64, gy + 0.44], [gx - 0.96, gy + 0.44]], stroke: "#F59E0B", fill: "#0F172A", closed: true)
    scene.polygon("cit_tr", [[gx + 0.64, gy - 0.56], [gx + 0.96, gy - 0.56], [gx + 0.96, gy + 0.44], [gx + 0.64, gy + 0.44]], stroke: "#F59E0B", fill: "#0F172A", closed: true)
    scene.circle("cit_bl", [gx - 0.80, gy + 0.52], 0.12 + flk, stroke: "#FEF08A", fill: "#F97316")
    scene.circle("cit_br", [gx + 0.80, gy + 0.52], 0.12 - flk, stroke: "#FEF08A", fill: "#F97316")
    scene.polygon("cit_base", [[gx - 0.68, gy - 0.56], [gx + 0.68, gy - 0.56], [gx + 0.68, gy + 0.26], [gx - 0.68, gy + 0.26]], stroke: "#FBBF24", fill: "#1E293B", closed: true)
    scene.polygon("cit_gate", [[gx - 0.22, gy - 0.56], [gx + 0.22, gy - 0.56], [gx + 0.22, gy - 0.08], [gx - 0.22, gy - 0.08]], stroke: "#FDE047", fill: "#F59E0B55", closed: true)
    scene.arc("cit_dome", [gx, gy + 0.24], 0.56, 0.0, 3.14159, color: "#FDE047")
    scene.circle("cit_spire", [gx, gy + 0.88], 0.12, stroke: "#FEF08A", fill: "#FBBF24")

# 5. Glowing carved stone build pads
var pdi = 0
while pdi < pads.length:
    pd = pads[pdi]
    scene.circle("pad_{pdi}", [pd[0], pd[1]], 0.52, stroke: "#94A3B877", fill: "#0F172ABB")
    scene.circle("padi_{pdi}", [pd[0], pd[1]], 0.18, stroke: cfg[3], fill: "#00000000")
    pdi = pdi + 1

# 6. Arcane Defense Towers (real hand-painted tower_defense.png + elemental aura & Level Crowns)
var twi = 0
while twi < towers.length:
    tw = towers[twi]
    tx = tw[0]
    ty = tw[1]
    tType = tw[2]
    lvl = tw[3]
    tCol = if tType == 1: "#38BDF8" else: (if tType == 2: "#67E8F9" else: "#FBBF24")
    tFill = if tType == 1: "#0C4A6E55" else: (if tType == 2: "#164E6366" else: "#78350F66")
    scene.circle("twr_{twi}", [tx, ty - 0.05], 0.62, stroke: tCol, fill: tFill)
    if lvl >= 2:
        scene.circle("twu_{twi}", [tx, ty - 0.05], 0.78, stroke: "#FDE047AA", fill: "#00000000")
    if lvl >= 3:
        scene.circle("twu3_{twi}", [tx, ty - 0.05], 0.92, stroke: "#F59E0B", fill: "#F59E0B1A")
    if hasTowerSpr:
        tScale = 1.38 + (lvl - 1) * 0.14
        scene.sprite("tws_{twi}", [tx, ty + 0.14], tScale, tScale, image: "assets/sprites/tower_defense.png")
        scene.circle("twc_{twi}", [tx, ty + 0.52], 0.14, stroke: "#FFFFFF", fill: tCol)
    else:
        if tType == 1:
            scene.polygon("twt_{twi}", [[tx, ty + 0.48], [tx + 0.28, ty - 0.28], [tx - 0.28, ty - 0.28]], stroke: "#E0F2FE", fill: "#0284C7", closed: true)
            scene.circle("twc_{twi}", [tx, ty + 0.18], 0.14, stroke: "#FFFFFF", fill: "#38BDF8")
        else if tType == 2:
            scene.polygon("twt_{twi}", [[tx, ty + 0.44], [tx + 0.36, ty], [tx, ty - 0.44], [tx - 0.36, ty]], stroke: "#E0F2FE", fill: "#06B6D4", closed: true)
            scene.circle("twc_{twi}", [tx, ty], 0.15, stroke: "#FFFFFF", fill: "#A5F3FC")
        else:
            scene.circle("twt_{twi}", [tx, ty], 0.34, stroke: "#FEF08A", fill: "#B45309")
            scene.circle("twc_{twi}", [tx, ty], 0.18, stroke: "#FFFFFF", fill: "#FDE047")
    twi = twi + 1

# 7. Hand-painted enemy classes (Siege Raider / Armored Warlord / Shadow Emperor Siege Boss)
var eni = 0
while eni < enemies.length:
    e = enemies[eni]
    ex = e[0]
    ey = e[1]
    kind = e[6]
    rad = if kind == 3: 0.72 else: (if kind == 2: 0.48 else: 0.38)
    eCol = if e[7] > 0.0: "#67E8F9" else: (if kind == 3: "#C026D3" else: (if kind == 2: "#EA580C" else: (if kind == 1: "#F43F5E" else: "#E11D48")))
    if e[7] > 0.0:
        scene.circle("enfr_{eni}", [ex, ey], rad + 0.22, stroke: "#67E8F9AA", fill: "#06B6D424")
    if kind == 3 and hasBossSpr:
        scene.circle("enb_{eni}", [ex, ey], 0.96 + flk, stroke: "#E879F988", fill: "#A21CAF28")
        scene.sprite("ens_{eni}", [ex, ey + 0.14], 2.08, 2.08, image: "assets/sprites/shadow_emperor.png")
    else if kind == 2 and hasWarlordSpr:
        scene.circle("enSh_{eni}", [ex, ey - 0.36], 0.42, stroke: "#00000000", fill: "#00000055")
        scene.sprite("ens_{eni}", [ex, ey + 0.08], 1.38, 1.38, image: "assets/sprites/warlord_orc.png")
    else if kind <= 1 and hasRaiderSpr:
        scene.circle("enSh_{eni}", [ex, ey - 0.30], 0.34, stroke: "#00000000", fill: "#00000055")
        rSz = if kind == 1: 1.05 else: 1.22
        scene.sprite("ens_{eni}", [ex, ey + 0.06], rSz, rSz, image: "assets/sprites/siege_raider.png")
    else:
        if kind == 3:
            scene.circle("enb_{eni}", [ex, ey], 0.86 + flk, stroke: "#E879F977", fill: "#A21CAF26")
            scene.polygon("enw_{eni}", [[ex - 0.80, ey + 0.12], [ex + 0.80, ey + 0.12], [ex + 0.42, ey - 0.38], [ex - 0.42, ey - 0.38]], stroke: "#F0ABFC", fill: "#701A75", closed: true)
            scene.circle("en_{eni}", [ex, ey], rad, stroke: "#FEF08A", fill: eCol)
            scene.polygon("encr_{eni}", [[ex - 0.34, ey + 0.48], [ex - 0.18, ey + 0.76], [ex, ey + 0.56], [ex + 0.18, ey + 0.76], [ex + 0.34, ey + 0.48]], stroke: "#FEF08A", fill: "#F59E0B", closed: true)
        else if kind == 2:
            scene.polygon("en_{eni}", [[ex - 0.38, ey - 0.28], [ex + 0.38, ey - 0.28], [ex + 0.44, ey + 0.08], [ex, ey + 0.42], [ex - 0.44, ey + 0.08]], stroke: "#FDE047", fill: eCol, closed: true)
        else:
            scene.circle("en_{eni}", [ex, ey], rad, stroke: "#F8FAFC", fill: eCol)
    hf = e[3] / e[4]
    bw = rad * 2.1
    hpCol = if hf > 0.55: "#34D399" else: (if hf > 0.28: "#FBBF24" else: "#FB7185")
    scene.segment("ehpbg_{eni}", [ex - bw * 0.5, ey + rad + 0.28], [ex + bw * 0.5, ey + rad + 0.28], color: "#0F172A", strokeWidth: 4.0)
    scene.segment("ehp_{eni}", [ex - bw * 0.5, ey + rad + 0.28], [ex - bw * 0.5 + bw * hf, ey + rad + 0.28], color: hpCol, strokeWidth: 3.0)
    eni = eni + 1

# 8. Glowing attack beams + impact flares
var bmi = 0
while bmi < beams.length:
    bm = beams[bmi]
    scene.curve("bm_{bmi}", [[bm[0], bm[1]], [bm[2], bm[3]]], color: bm[4], strokeWidth: 3.8, glow: true, showHead: true)
    scene.circle("bmi_{bmi}", [bm[2], bm[3]], 0.26, stroke: "#FFFFFF", fill: bm[4])
    bmi = bmi + 1

# 9. Clamped Screen-Space Story & Siege Overlay (never clipped!)
scene.overlay(
    title: cfg[0],
    subtitle: cfg[6],
    bar: ["سلامة القبة", lives, 10, "#34D399"],
    hint: if victory: "🏆 دافعت عن القبة الذهبية عبر 5 فصول بنقاط {score}" else if gameOver: "🛡️ سقطت القلعة — اضغط إعادة للمحاولة" else: "المس دائرة لبناء برج · المس برجاً قائماً لترقيته (65g)",
    banner: if victory: "🏆 نصر القلعة! صمدت القبة الذهبية ({score})" else if gameOver: "🛡️ سقطت القلعة — أعد التشكيل" else: null,
    bannerBg: if victory: "#065F46" else: "#881337"
)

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
    # [title, bg, archColor, platFill, accent, hazardColor, bgTop, story]
    if stage == 1:
        return ["الفصل 1 · كهف الزمرد المنسي", "#041315", "#064E3B55", "#0F3D3E", "#34D399", "#0EA5E9", "#020A0E", "«بلورة الفجر سقطت في الهاوية — تسلّق الكهف لاستعادة النور»"]
    if stage == 2:
        return ["الفصل 2 · أطلال السماء الذهبية", "#0B1124", "#1E3A8A55", "#3B2F1E", "#FBBF24", "#38BDF8", "#050918", "«أعمدة السماء تتأرجح فوق الغيوم — استغل النوابض الذهبية»"]
    if stage == 3:
        return ["الفصل 3 · قلب البركان المستعر", "#1A0805", "#7C2D1255", "#451A03", "#F97316", "#EF4444", "#0C0302", "«جمر الأرض يصعد تحت قدميك — لا تتوقف عند الجسور المتحركة»"]
    if stage == 4:
        return ["الفصل 4 · قصر الجليد المتلألئ", "#061523", "#0369A155", "#0C4A6E", "#67E8F9", "#38BDF8", "#020B16", "«حراس الصقيع يطوفون القاعات — القفز المزدوج طوق نجاتك»"]
    return ["الفصل 5 · برج النجوم الأسمى", "#0E0520", "#581C8755", "#2E1065", "#E879F9", "#F43F5E", "#060212", "«بوابة التاج السماوي تنتظرك في القمة — اختم رحلة الفارس!»"]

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
use quds:assets as assets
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

hasKnightSpr = assets.exists("assets/sprites/crystal_knight.png")
hasSentinelSpr = assets.exists("assets/sprites/blade_sentinel.png")
hasGemSpr = assets.exists("assets/sprites/crystal_gem.png")
hasPortalSpr = assets.exists("assets/sprites/arcane_portal.png")

scene = viz.scene(title: "فارس الأعماق — {meta[0]}", grid: false, axes: false, bounds: [-5.5, 5.5, -6.2, 6.6], touch: true, bgGradient: [meta[6], meta[1], "#140814"])
# 1. Layered cavern atmosphere + carved stone walls
scene.arc("arch1", [0.0, -5.8], 6.4, 0.2, 2.94, color: meta[2])
scene.arc("arch2", [0.0, -5.8], 9.2, 0.35, 2.79, color: meta[2])
scene.arc("arch3", [0.0, -5.8], 11.4, 0.55, 2.59, color: meta[2])

# 2. Hanging crystal stalactites & rising background spires
stalXs = [-4.6, -3.1, -1.5, 0.4, 2.1, 3.8, 4.9]
var stIdx = 0
while stIdx < stalXs.length:
    stx = stalXs[stIdx]
    stLen = 0.85 + (stIdx % 3) * 0.42
    scene.polygon("st_{stIdx}", [[stx - 0.36, 6.55], [stx + 0.36, 6.55], [stx, 6.55 - stLen]], stroke: meta[4], fill: meta[3], closed: true)
    stIdx = stIdx + 1
scene.polygon("sp_l", [[-5.4, -5.5], [-4.2, -5.5], [-4.65, -2.8], [-5.4, -3.4]], stroke: "#334155", fill: "#0F172A99", closed: true)
scene.polygon("sp_r", [[4.1, -5.5], [5.4, -5.5], [5.4, -2.9], [4.55, -2.5]], stroke: "#334155", fill: "#0F172A99", closed: true)

# 3. Drifting ambient fireflies / cavern embers
var fi = 0
while fi < 10:
    fx = -4.5 + fi * 1.0 + math.sin(clk.time * 1.3 + fi * 1.7) * 0.35
    fy = -5.0 + ((clk.time * (0.65 + (fi % 3) * 0.25) + fi * 1.35) % 10.6)
    fRad = 0.055 + 0.025 * math.sin(clk.time * 5.0 + fi)
    scene.circle("ff_{fi}", [fx, fy], fRad, stroke: "#FFFFFF88", fill: meta[4])
    fi = fi + 1

# 4. Glowing abyss / magma floor with animated crest waves
scene.polygon("haz", [[-5.5, -6.2], [5.5, -6.2], [5.5, -5.52], [-5.5, -5.52]], stroke: meta[5], fill: "#EF444444", closed: true)
wShift = math.sin(clk.time * 3.2) * 0.14
scene.curve("haz_w", [[-5.4, -5.52 + wShift], [-2.7, -5.42 - wShift], [0.0, -5.52 + wShift], [2.7, -5.42 - wShift], [5.4, -5.52 + wShift]], color: meta[5], strokeWidth: 2.6, glow: true)

# 5. Carved stone platforms with glowing rune trim & coiled golden spring pads
var pi2 = 0
while pi2 < plats.length:
    p = plats[pi2]
    px = p[0] + math.sin(clk.time * p[4]) * p[3]
    py = p[1]
    hw = p[2]
    scene.polygon("pld_{pi2}", [[px - hw + 0.14, py - 0.30], [px + hw - 0.14, py - 0.30], [px + hw, py - 0.16], [px - hw, py - 0.16]], stroke: "#0F172A", fill: "#090E1A", closed: true)
    scene.polygon("pl_{pi2}", [[px - hw, py - 0.18], [px + hw, py - 0.18], [px + hw, py + 0.14], [px - hw, py + 0.14]], stroke: meta[4], fill: meta[3], closed: true)
    scene.segment("plr_{pi2}", [px - hw + 0.12, py + 0.11], [px + hw - 0.12, py + 0.11], color: "#F8FAFC99", strokeWidth: 2.0)
    if p[5]:
        scene.curve("spc_{pi2}", [[px - 0.24, py + 0.14], [px + 0.22, py + 0.21], [px - 0.22, py + 0.28], [px + 0.24, py + 0.34]], color: "#FBBF24", strokeWidth: 2.4)
        scene.polygon("sp_{pi2}", [[px - 0.44, py + 0.30], [px + 0.44, py + 0.30], [px + 0.34, py + 0.44], [px - 0.34, py + 0.44]], stroke: "#FEF08A", fill: "#F59E0B", closed: true)
    pi2 = pi2 + 1

# 6. Swirling Golden Summit Portal (real hand-painted arcane_portal.png when available)
topPl = plats[plats.length - 1]
ptx = topPl[0]
pty = topPl[1] + 1.02
pPulse = 0.08 * math.sin(clk.time * 4.5)
scene.circle("prt_o", [ptx, pty], 0.96 + pPulse, stroke: "#FDE04755", fill: "#F59E0B1A")
if hasPortalSpr:
    scene.sprite("prt_spr", [ptx, pty], 1.88 + pPulse, 1.88 + pPulse, image: "assets/sprites/arcane_portal.png", rot: clk.time * 1.25)
else:
    scene.circle("prt_g", [ptx, pty], 0.66, stroke: "#FDE047AA", fill: "#F59E0B28")
    scene.circle("prt_i", [ptx, pty], 0.42, stroke: "#38BDF8", fill: "#A855F766")
    scene.arc("prt_s1", [ptx, pty], 0.56, clk.time * 4.5, clk.time * 4.5 + 3.6, color: "#FDE047")
    scene.arc("prt_s2", [ptx, pty], 0.74, -clk.time * 3.0, -clk.time * 3.0 + 2.8, color: meta[4])

# 7. Faceted floating diamond crystal gems (real crystal_gem.png when available)
var gi2 = 0
while gi2 < gems.length:
    g = gems[gi2]
    if g[2] == 0:
        bob = math.sin(clk.time * 4.5 + gi2) * 0.12
        gx = g[0]
        gy = g[1] + bob
        scene.circle("gmg_{gi2}", [gx, gy], 0.45, stroke: "#38BDF844", fill: "#0EA5E922")
        if hasGemSpr:
            scene.sprite("gms_{gi2}", [gx, gy], 0.92, 0.92, image: "assets/sprites/crystal_gem.png", rot: math.sin(clk.time * 2.6 + gi2) * 0.14)
        else:
            scene.polygon("gm_{gi2}", [[gx, gy + 0.32], [gx + 0.25, gy], [gx, gy - 0.32], [gx - 0.25, gy]], stroke: "#E0F2FE", fill: "#0284C7DD", closed: true)
            scene.polygon("gmi_{gi2}", [[gx, gy + 0.16], [gx + 0.12, gy], [gx, gy - 0.16], [gx - 0.12, gy]], stroke: "#FFFFFF", fill: "#BAE6FD", closed: true)
    gi2 = gi2 + 1

# 8. Patrolling spinning blade sentinel drones (real blade_sentinel.png when available)
var si2 = 0
while si2 < sentinels.length:
    sn = sentinels[si2]
    sx = sn[0] + math.sin(clk.time * sn[3] + si2) * sn[2]
    sy = sn[1]
    ang = clk.time * 4.6 + si2
    scene.circle("sng_{si2}", [sx, sy], 0.56, stroke: "#FB718555", fill: "#E11D4822")
    if hasSentinelSpr:
        scene.sprite("sns_{si2}", [sx, sy], 1.24, 1.24, image: "assets/sprites/blade_sentinel.png", rot: ang)
    else:
        bx = math.cos(ang) * 0.42
        by = math.sin(ang) * 0.42
        scene.segment("snb1_{si2}", [sx - bx, sy - by], [sx + bx, sy + by], color: "#FDA4AF", strokeWidth: 3.0)
        scene.segment("snb2_{si2}", [sx + by, sy - bx], [sx - by, sy + bx], color: "#FDA4AF", strokeWidth: 3.0)
        scene.circle("sn_{si2}", [sx, sy], 0.24, stroke: "#FDE047", fill: "#E11D48")
        scene.circle("snc_{si2}", [sx, sy], 0.09, stroke: "#FFFFFF", fill: "#FEF08A")
    si2 = si2 + 1

# 9. Flowing cape trail + Armored Crystal Knight (real crystal_knight.png when available)
if capeTrail.length >= 2:
    scene.trail("cape", capeTrail, gradient: [meta[4], "#38BDF8", "#A855F7"], strokeWidth: 4.5, glow: true)
faceDir = if hvx < -0.2: -1.0 else: 1.0
if jumpsLeft == 1:
    scene.circle("hero_aura", [hx, hy], 0.68, stroke: "#38BDF866", fill: "#0EA5E91E")
if hasKnightSpr:
    kTilt = (hvx * -0.025) + (if hvy > 1.5: 0.08 else: 0.0)
    kOp = if invuln > 0.0: (0.45 + 0.5 * math.sin(clk.time * 24.0).abs()) else: 1.0
    scene.sprite("hero_spr", [hx, hy + 0.24], 1.48, 1.48, image: "assets/sprites/crystal_knight.png", flipX: hvx < -0.2, rot: kTilt, opacity: kOp)
else:
    kFill = if invuln > 0.0: "#FB7185" else: "#1E3A5F"
    scene.polygon("hero_lg", [[hx - 0.22, hy - 0.42], [hx - 0.04, hy - 0.42], [hx - 0.06, hy - 0.24], [hx - 0.20, hy - 0.24]], stroke: "#94A3B8", fill: "#0F172A", closed: true)
    scene.polygon("hero_rg", [[hx + 0.04, hy - 0.42], [hx + 0.22, hy - 0.42], [hx + 0.20, hy - 0.24], [hx + 0.06, hy - 0.24]], stroke: "#94A3B8", fill: "#0F172A", closed: true)
    scene.polygon("hero_b", [[hx - 0.26, hy - 0.26], [hx + 0.26, hy - 0.26], [hx + 0.30, hy + 0.18], [hx - 0.30, hy + 0.18]], stroke: meta[4], fill: kFill, closed: true)
    scene.circle("hero_pl", [hx - 0.28, hy + 0.14], 0.12, stroke: "#FDE047", fill: "#F59E0B")
    scene.circle("hero_pr", [hx + 0.28, hy + 0.14], 0.12, stroke: "#FDE047", fill: "#F59E0B")
    scene.polygon("hero_sh", [[hx + faceDir * 0.24, hy + 0.12], [hx + faceDir * 0.42, hy + 0.02], [hx + faceDir * 0.34, hy - 0.22], [hx + faceDir * 0.20, hy - 0.12]], stroke: "#FDE047", fill: "#0369A1", closed: true)
    scene.polygon("hero_plume", [[hx - faceDir * 0.06, hy + 0.54], [hx - faceDir * 0.38, hy + 0.62], [hx - faceDir * 0.24, hy + 0.44]], stroke: "#FDA4AF", fill: "#E11D48", closed: true)
    scene.circle("hero_h", [hx, hy + 0.36], 0.24, stroke: "#E2E8F0", fill: "#0F172A")
    scene.segment("hero_v", [hx + faceDir * 0.02, hy + 0.38], [hx + faceDir * 0.20, hy + 0.38], color: "#38BDF8", strokeWidth: 3.2)

# 10. Crisp Clamped Screen-Space Story & Status Overlay (never clipped!)
scene.overlay(
    title: meta[0],
    subtitle: meta[7],
    bar: ["القلوب", hearts, 3, "#FB7185"],
    hint: if victory: "🏆 بطل القمة! أتممت العوالم الخمسة بنقاط {score}" else if gameOver: "💥 سقط الفارس — اضغط بداية جديدة" else: "اسحب يميناً/يساراً للحركة · المس فوقك أو زر القفز للقفز المزدوج",
    banner: if victory: "🏆 بطل القمة! فتحت بوابة التاج السماوي ({score})" else if gameOver: "💥 سقط الفارس — اضغط بداية جديدة" else: null,
    bannerBg: if victory: "#4C1D95" else: "#881337"
)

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
    # [title, skyTop, skyHorizon, mountainCol, accent, windAccel, arrowsQuota, storyLine, sunCol]
    if stage == 1:
        return ["فصل 1 · برج حراسة الفجر", "#091326", "#1E3A5F66", "#0D1A2F", "#38BDF8", 0.35, 7, "القائد سيف: دمّر بلورات الإنذار في برج الفجر قبل طلوع الشمس!", "#FDE68A"]
    if stage == 2:
        return ["فصل 2 · قلاع الوادي الأحمر", "#1C0E1E", "#9A341255", "#1C1414", "#F59E0B", -0.95, 7, "القائد سيف: احذر الدرع الحديدي المتحرّك واستغل براميل البارود!", "#FDBA74"]
    if stage == 3:
        return ["فصل 3 · جسر العاصفة العاتية", "#05191F", "#0F766E55", "#091C22", "#34D399", -1.95, 8, "الحكيم زيد: الرياح عاتية! ارفع قوسك عالياً لتعويض الانحراف!", "#99F6E4"]
    if stage == 4:
        return ["فصل 4 · حصن الدرع الحديدي", "#1E0914", "#9F123955", "#190B13", "#FB7185", 1.55, 8, "القائد سيف: درعان يحميان الحصن — توقيتك وسهامك المتفجرة مفتاح النصر!", "#FDA4AF"]
    return ["فصل 5 · القلعة الملكية الكبرى", "#100826", "#6B21A855", "#130D28", "#FBBF24", -1.45, 9, "المعركة الأخيرة: أسقط بلورات القلعة الملكية وحرّر المملكة!", "#FEF08A"]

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
use quds:assets as assets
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
bowX = -4.55
bowY = -1.65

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
        if trail.length > 12:
            var trimmed = []
            var ti = trail.length - 12
            while ti < trail.length:
                trimmed.add(trail[ti])
                ti = ti + 1
            trail = trimmed

        var alive = ax < 6.0 and ay > -3.5 and ax > -6.0
        # Shield deflect check
        if alive:
            var shi = 0
            while shi < shields.length:
                sh = shields[shi]
                sy = sh[1] + math.sin(clk.time * sh[3] + shi) * sh[2]
                if (ax - sh[0]).abs() < 0.28 and (ay - sy).abs() < sh[4]:
                    alive = false
                    blasts.add([ax, ay, 0.22, "#CBD5E1"])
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

# Animate expanding blast shockwaves
var nextBlasts = []
var bli = 0
while bli < blasts.length:
    bl = blasts[bli]
    nr = bl[2] + dt * 4.4
    if nr < 1.85:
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

hasArcherSpr = assets.exists("assets/sprites/golden_archer.png")
hasKeepSpr = assets.exists("assets/sprites/fortress_keep.png")
hasCitadelSpr = assets.exists("assets/sprites/golden_citadel.png")
hasGemSpr = assets.exists("assets/sprites/crystal_gem.png")
hasBarrelSpr = assets.exists("assets/sprites/powder_barrel.png")

scene = viz.scene(title: "سهام الرياح — {meta[0]}", grid: false, axes: false, bounds: [-6.0, 6.0, -4.3, 4.5], touch: true, bgGradient: [meta[1], meta[3], "#090E17"])

# 1. Atmospheric Layered Sky + Sun/Moon Halo + Twinkling Stars
scene.polygon("sky_mid", [[-6.0, -3.4], [6.0, -3.4], [6.0, 1.3], [-6.0, 1.3]], stroke: "#00000000", fill: meta[2], closed: true)
scene.circle("celest_h1", [0.4, 2.3], 2.2, stroke: "#00000000", fill: "{meta[8]}14")
scene.circle("celest_h2", [0.4, 2.3], 1.25, stroke: "#00000000", fill: "{meta[8]}26")
scene.circle("celest_d", [0.4, 2.3], 0.56, stroke: "#FFFFFF55", fill: meta[8])
starXs = [-5.1, -3.9, -2.4, -0.9, 1.9, 3.3, 4.8, -1.6, 2.7]
starYs = [3.6, 3.1, 3.8, 3.4, 3.7, 3.2, 3.5, 2.6, 2.8]
var stIdx = 0
while stIdx < starXs.length:
    tw = 0.03 + 0.025 * math.sin(clk.time * 3.1 + stIdx * 1.4).abs()
    scene.circle("st_{stIdx}", [starXs[stIdx], starYs[stIdx]], tw, stroke: "#00000000", fill: "#F8FAFCAA")
    stIdx = stIdx + 1

# 2. Dual Parallax Mountain Ridges + Valley Mist
scene.polygon("mtn_far", [[-6.0, -3.3], [-4.4, 0.9], [-2.5, -0.8], [-0.4, 1.5], [1.8, -0.4], [3.9, 1.2], [6.0, -0.5], [6.0, -3.3]], stroke: "#47556933", fill: "#1E293B66", closed: true)
scene.polygon("mtn_near", [[-6.0, -3.3], [-4.1, -0.2], [-2.0, -1.9], [0.5, 0.4], [2.7, -1.4], [4.9, 0.3], [6.0, -1.2], [6.0, -3.3]], stroke: "#33415555", fill: meta[3], closed: true)
scene.polygon("mist", [[-6.0, -3.3], [6.0, -3.3], [6.0, -2.2], [-6.0, -2.2]], stroke: "#00000000", fill: "{meta[4]}14", closed: true)

# 3. Sculpted Battlefield Terrain with Stone Trim
scene.polygon("gnd_deep", [[-6.0, -4.3], [6.0, -4.3], [6.0, -3.15], [-6.0, -3.15]], stroke: "#00000000", fill: "#090E17", closed: true)
scene.polygon("gnd_top", [[-6.0, -3.28], [6.0, -3.28], [6.0, -3.08], [-6.0, -3.08]], stroke: "{meta[4]}88", fill: "#17202C", closed: true)

# 4. Animated Wind Ribbons + Bastion Wind-Vane Banner
wShift = (clk.time * wind * 1.45) % 4.5
scene.curve("w1", [[-2.6 + wShift, 3.15], [-0.6 + wShift, 3.42], [1.4 + wShift, 3.15]], color: meta[4], strokeWidth: 2.2, glow: true)
scene.curve("w2", [[-1.3 + wShift, 2.55], [0.5 + wShift, 2.74], [2.3 + wShift, 2.55]], color: "#CBD5E177", strokeWidth: 1.4, glow: false)
wSign = if wind >= 0.0: 1.0 else: -1.0
flWave = math.sin(clk.time * 7.5) * 0.14
scene.segment("pole_b", [-5.42, -2.05], [-5.42, -0.85], color: "#CBD5E1", strokeWidth: 2.4)
scene.polygon("flag_b", [[-5.42, -0.88], [-5.42 + wSign * 0.72, -1.04 + flWave], [-5.42, -1.30]], stroke: "#FDE047", fill: meta[4], closed: true)

# 5. Detailed Stone Archer Bastion + Flickering Torch Brazier + Hand-Painted Golden Archer
scene.polygon("bast_base", [[-5.65, -3.10], [-3.75, -3.10], [-3.92, -2.02], [-5.48, -2.02]], stroke: "#D4A853", fill: "#1E293B", closed: true)
scene.polygon("bast_trim", [[-5.55, -2.18], [-3.85, -2.18], [-3.85, -1.96], [-5.55, -1.96]], stroke: "#F59E0B", fill: "#334155", closed: true)
scene.polygon("bast_m1", [[-5.50, -1.96], [-5.22, -1.96], [-5.22, -1.78], [-5.50, -1.78]], stroke: "#94A3B8", fill: "#1E293B", closed: true)
scene.polygon("bast_m2", [[-4.18, -1.96], [-3.90, -1.96], [-3.90, -1.78], [-4.18, -1.78]], stroke: "#94A3B8", fill: "#1E293B", closed: true)
flick = 0.06 * math.sin(clk.time * 16.0)
scene.circle("tr_gl", [-3.95, -1.62], 0.42 + flick, stroke: "#00000000", fill: "#F9731630")
scene.polygon("tr_fl", [[-4.06, -1.78], [-3.84, -1.78], [-3.95, -1.42 + flick]], stroke: "#FEF08A", fill: "#F97316", closed: true)

aimAng = math.atan2(aimY - bowY, aimX - bowX)
nCol = if arrowKind == 2: "#F97316" else: (if arrowKind == 3: "#A78BFA" else: "#38BDF8")
if hasArcherSpr:
    aTilt = if ptr.down: (aimAng * 0.14) else: 0.0
    scene.sprite("arch_spr", [bowX - 0.12, bowY + 0.44], 2.02, 2.02, image: "assets/sprites/golden_archer.png", rot: aTilt)
    tipX = bowX + math.cos(aimAng) * 0.92
    tipY = bowY + math.sin(aimAng) * 0.92
    scene.segment("nock_arr", [bowX + 0.12, bowY + 0.10], [tipX, tipY], color: nCol, strokeWidth: 3.0)
else:
    capeFl = math.sin(clk.time * 5.2) * 0.12
    scene.polygon("arch_cape", [[bowX - 0.24, bowY + 0.16], [bowX - 0.72 + capeFl, bowY - 0.36], [bowX - 0.16, bowY - 0.36]], stroke: "#F43F5E88", fill: "#9F1239", closed: true)
    scene.polygon("arch_quiv", [[bowX - 0.36, bowY - 0.08], [bowX - 0.24, bowY - 0.08], [bowX - 0.30, bowY + 0.34], [bowX - 0.42, bowY + 0.34]], stroke: "#F59E0B", fill: "#78350F", closed: true)
    scene.polygon("arch_torso", [[bowX - 0.28, bowY - 0.35], [bowX + 0.08, bowY - 0.35], [bowX + 0.10, bowY + 0.18], [bowX - 0.26, bowY + 0.18]], stroke: "#38BDF8", fill: "#1E3A5F", closed: true)
    scene.polygon("arch_pauld", [[bowX - 0.30, bowY + 0.08], [bowX + 0.12, bowY + 0.08], [bowX + 0.08, bowY + 0.22], [bowX - 0.26, bowY + 0.22]], stroke: "#FDE047", fill: "#D97706", closed: true)
    scene.circle("arch_helm", [bowX - 0.08, bowY + 0.40], 0.23, stroke: "#FDE047", fill: "#0F172A")
    scene.segment("arch_vis", [bowX - 0.04, bowY + 0.42], [bowX + 0.14, bowY + 0.42], color: "#38BDF8", strokeWidth: 2.6)
    bowTopX = bowX + math.cos(aimAng + 1.05) * 0.62
    bowTopY = bowY + math.sin(aimAng + 1.05) * 0.62
    bowBotX = bowX + math.cos(aimAng - 1.05) * 0.62
    bowBotY = bowY + math.sin(aimAng - 1.05) * 0.62
    pullD = if ptr.down: 0.32 else: 0.12
    nockX = bowX - math.cos(aimAng) * pullD
    nockY = bowY - math.sin(aimAng) * pullD
    tipX = bowX + math.cos(aimAng) * 0.72
    tipY = bowY + math.sin(aimAng) * 0.72
    scene.arc("bow_arc", [bowX, bowY], 0.62, aimAng - 1.05, aimAng + 1.05, color: "#FBBF24")
    scene.curve("bow_str", [[bowTopX, bowTopY], [nockX, nockY], [bowBotX, bowBotY]], color: "#E2E8F0AA", strokeWidth: 1.4, glow: false)
    scene.segment("nock_arr", [nockX, nockY], [tipX, tipY], color: nCol, strokeWidth: 2.8)

# Dotted wind-compensated ballistic aim arc while dragging
if ptr.down:
    var pvx = (aimX - bowX) * 2.55
    var pvy = (aimY - bowY) * 2.55
    if pvx < 2.2:
        pvx = 2.2
    if pvx > 13.5:
        pvx = 13.5
    if pvy < -2.0:
        pvy = -2.0
    if pvy > 11.5:
        pvy = 11.5
    var step = 1
    while step <= 10:
        tt = step * 0.095
        px = bowX + pvx * tt + 0.5 * wind * tt * tt
        py = bowY + pvy * tt - 4.7 * tt * tt
        prad = 0.09 - step * 0.005
        scene.circle("pr_{step}", [px, py], prad, stroke: "#FDE047", fill: nCol)
        step = step + 1

# 6. Hand-Painted Stone Fortress Keep / Royal Golden Citadel
scene.polygon("f_plinth", [[1.25, -3.10], [5.45, -3.10], [5.45, -2.75], [1.25, -2.75]], stroke: "#94A3B8", fill: "#1E293B", closed: true)
if stage >= 4 and hasCitadelSpr:
    scene.sprite("f_cit_spr", [3.85, -0.78], 4.25, 4.25, image: "assets/sprites/golden_citadel.png", opacity: 0.92)
else if hasKeepSpr:
    scene.sprite("f_keep_spr", [3.95, -0.95], 3.85, 3.85, image: "assets/sprites/fortress_keep.png", opacity: 0.90)
else:
    scene.polygon("f_keep", [[2.65, -2.75], [5.25, -2.75], [5.25, -0.75], [2.65, -0.75]], stroke: "#64748B", fill: "#141D2B", closed: true)
    scene.polygon("f_parapet", [[2.55, -0.82], [5.35, -0.82], [5.35, -0.58], [2.55, -0.58]], stroke: "#94A3B8", fill: "#1E293B", closed: true)
    merXs = [2.65, 3.25, 3.85, 4.45, 5.00]
    var mi = 0
    while mi < merXs.length:
        mx = merXs[mi]
        scene.polygon("mer_{mi}", [[mx, -0.58], [mx + 0.30, -0.58], [mx + 0.30, -0.36], [mx, -0.36]], stroke: "#64748B", fill: "#334155", closed: true)
        mi = mi + 1
    scene.polygon("win_1", [[3.05, -2.20], [3.35, -2.20], [3.35, -1.65], [3.05, -1.65]], stroke: "#F59E0B", fill: "#F59E0B55", closed: true)
    scene.polygon("win_2", [[4.55, -2.20], [4.85, -2.20], [4.85, -1.65], [4.55, -1.65]], stroke: "#F59E0B", fill: "#F59E0B55", closed: true)
    if stage >= 3:
        scene.polygon("f_upper", [[3.05, -0.58], [4.75, -0.58], [4.75, 1.55], [3.05, 1.55]], stroke: "#64748B", fill: "#172030", closed: true)
        scene.polygon("win_3", [[3.75, 0.25], [4.05, 0.25], [4.05, 0.85], [3.75, 0.85]], stroke: "#FDE047", fill: "#F59E0B66", closed: true)
    if stage >= 4:
        scene.arc("f_dome", [3.90, 1.55], 0.85, 0.0, 3.14159, color: "#FBBF24")
        scene.circle("f_finial", [3.90, 2.52], 0.12, stroke: "#FEF08A", fill: "#F59E0B")
scene.segment("f_pole", [5.25, -0.58], [5.25, 0.65], color: "#CBD5E1", strokeWidth: 2.0)
scene.polygon("f_flag", [[5.25, 0.62], [5.25 + wSign * 0.68, 0.44 - flWave], [5.25, 0.22]], stroke: "#FDA4AF", fill: "#BE123C", closed: true)

# 7. Articulated Riveted Iron Shields
var shi2 = 0
while shi2 < shields.length:
    sh = shields[shi2]
    sy = sh[1] + math.sin(clk.time * sh[3] + shi2) * sh[2]
    scene.polygon("sh_{shi2}", [[sh[0] - 0.18, sy - sh[4]], [sh[0] + 0.18, sy - sh[4]], [sh[0] + 0.18, sy + sh[4]], [sh[0] - 0.18, sy + sh[4]]], stroke: "#E2E8F0", fill: "#334155", closed: true)
    scene.segment("sh_g_{shi2}", [sh[0], sy - sh[4] + 0.12], [sh[0], sy + sh[4] - 0.12], color: "#F59E0B", strokeWidth: 2.5)
    shi2 = shi2 + 1

# 8. Hand-Painted Crystal Targets & Explosive Powder Barrels with Live Fuse Sparks
var tgi2 = 0
while tgi2 < targets.length:
    tg = targets[tgi2]
    if tg[3] == 1:
        tx = tg[0]
        ty = tg[1]
        if tg[2] == 0:
            tpulse = 0.06 * math.sin(clk.time * 5.0 + tgi2)
            scene.circle("tgg_{tgi2}", [tx, ty], 0.54 + tpulse, stroke: "#38BDF866", fill: "#0EA5E928")
            if hasGemSpr:
                scene.sprite("tgs_{tgi2}", [tx, ty], 0.96, 0.96, image: "assets/sprites/crystal_gem.png", rot: math.sin(clk.time * 2.5 + tgi2) * 0.12)
            else:
                scene.polygon("tg_{tgi2}", [[tx, ty + 0.38], [tx + 0.30, ty], [tx, ty - 0.38], [tx - 0.30, ty]], stroke: "#E0F2FE", fill: "#0284C7", closed: true)
                scene.polygon("tgi_{tgi2}", [[tx, ty + 0.20], [tx + 0.15, ty], [tx, ty - 0.20], [tx - 0.15, ty]], stroke: "#FFFFFF", fill: "#7DD3FC", closed: true)
        else:
            if hasBarrelSpr:
                scene.circle("brg_{tgi2}", [tx, ty], 0.52, stroke: "#F9731655", fill: "#991B1B22")
                scene.sprite("brs_{tgi2}", [tx, ty], 1.02, 1.02, image: "assets/sprites/powder_barrel.png")
                scene.circle("brf_{tgi2}", [tx + 0.14, ty + 0.44], 0.11 + flick * 0.5, stroke: "#FEF08A", fill: "#F97316")
            else:
                scene.polygon("br_{tgi2}", [[tx - 0.28, ty - 0.34], [tx + 0.28, ty - 0.34], [tx + 0.28, ty + 0.34], [tx - 0.28, ty + 0.34]], stroke: "#F59E0B", fill: "#991B1B", closed: true)
                scene.segment("br_b1_{tgi2}", [tx - 0.28, ty - 0.14], [tx + 0.28, ty - 0.14], color: "#FDE047", strokeWidth: 2.2)
                scene.segment("br_b2_{tgi2}", [tx - 0.28, ty + 0.14], [tx + 0.28, ty + 0.14], color: "#FDE047", strokeWidth: 2.2)
                scene.circle("brf_{tgi2}", [tx, ty + 0.44], 0.10 + flick * 0.5, stroke: "#FEF08A", fill: "#F97316")
    tgi2 = tgi2 + 1

# 9. Flying Arrows with Radiant Trails
var ai2 = 0
while ai2 < arrows.length:
    ar = arrows[ai2]
    tr = ar[5]
    aCol = if ar[4] == 2: "#F97316" else: "#FDE047"
    if tr.length >= 2:
        scene.trail("atr_{ai2}", tr, gradient: ["#FFFFFF", aCol, "#38BDF8"], strokeWidth: 3.4, glow: true, showHead: true)
    ai2 = ai2 + 1

# 10. Multi-Ring Fiery Blasts
var bli2 = 0
while bli2 < blasts.length:
    bl = blasts[bli2]
    scene.circle("bl_{bli2}", [bl[0], bl[1]], bl[2], stroke: bl[3], fill: "#F973162A")
    scene.circle("bli_{bli2}", [bl[0], bl[1]], bl[2] * 0.52, stroke: "#FEF08A", fill: "#FDE04744")
    bli2 = bli2 + 1

# 11. Crisp Clamped Screen-Space Story & Status HUD (never clipped!)
scene.overlay(
    title: meta[0],
    subtitle: meta[7],
    hint: if victory: "🏆 أسطورة الرماية! فتحت الـ 5 قلاع بنقاط {score}" else if stageFailed: "🏹 نفدت السهام — اضغط إعادة للمحاولة" else: "اسحب للتصويب وأفلت للإطلاق · انتبه لسرعة الرياح",
    banner: if victory: "🏆 انتصار ملكي! أتممت حصار القلاع الـ 5" else if stageFailed: "🏹 نفدت السهام — حاول مجدداً" else: null,
    bannerBg: if victory: "#065F46" else: "#881337"
)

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
