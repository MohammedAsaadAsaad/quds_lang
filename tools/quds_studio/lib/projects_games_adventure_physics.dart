/// 5 Flagship Open-World, Side-Scrolling & Physics Showcase Games written 100%
/// in concise interpreted Quds (`.quds`) powered by `quds:engine3d`, `quds:viz`,
/// `quds:physics`, and `quds:audio`:
///
/// 1. `game_3d_sky_kingdom_adventure` — 🏃‍♂️ مغامرة المملكة الأفقية 3D (Horizontal 3D Adventure)
/// 2. `game_3d_open_rally_world`      — 🚙 عالم القيادة المفتوح 3D (Free-Roam Open-World Rally)
/// 3. `game_3d_fortress_siege`        — 🏰 حصار القلاع والفيزياء 3D (Chain-Reaction Blast Physics)
/// 4. `game_2d_hill_climb_physics`    — 🏎️ سباق التلال الفيزيائي 2D (Scrolling Terrain Physics)
/// 5. `game_2d_trick_hoops_physics`   — 🏀 كرة السلة الفيزيائية 2D (Wind & Parabolic Hoops)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

/// 7 showcase games (4 True-3D + 3 Advanced 2D Physics & Image Textures)
/// bringing total Games Hub games to 72 (14 True-3D!).
List<StudioProjectTemplate> get adventurePhysicsGameTemplates => [
      StudioProjectTemplate(
        id: 'game_3d_sky_kingdom_adventure',
        nameAr: '🏃‍♂️ مغامرة المملكة الأفقية 3D',
        nameEn: '🏃‍♂️ 3D Horizontal Kingdom Adventure',
        subtitleAr:
            'عالم أفقي ثلاثي الأبعاد متحرك · اركض واقفز فوق المنصات والأنابيب واضرب صناديق الكنز واسحق الأعداء!',
        subtitleEn:
            'Side-scrolling 3D physics platformer with animated 3D hero, mystery blocks, pipes, stomp enemies & 5 worlds',
        icon: Icons.landscape_rounded,
        accentColor: const Color(0xFFEF4444),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildSkyKingdomAdventure3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_open_rally_world',
        nameAr: '🚙 عالم القيادة المفتوح 3D',
        nameEn: '🚙 3D Open-World Physics Rally',
        subtitleAr:
            'خريطة 3D مفتوحة بالكامل بفيزياء quds:physics · غابات، بحيرة، منحدرات قفز هوائي وبوابات سباق!',
        subtitleEn:
            'Free-roaming 3D open valley with physics drifting, stunt jump ramps, central lake & 5 rally tours',
        icon: Icons.explore_rounded,
        accentColor: const Color(0xFF10B981),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildOpenRallyWorld3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_fortress_siege',
        nameAr: '🏰 حصار القلاع المتفجرة 3D',
        nameEn: '🏰 3D Explosive Fortress Siege',
        subtitleAr:
            'قلاع طوب وخشب فيزيائية مع براميل متفجرة بتأثير تسلسلي overlapSphere ومسار باليستي 3D!',
        subtitleEn:
            '3D rigid-body brick & timber castles with chain-reaction explosive barrels & live ballistic aim arc',
        icon: Icons.castle_rounded,
        accentColor: const Color(0xFFF97316),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildFortressSiege3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_textured_craft_arena',
        nameAr: '🧱 ساحة القلعة بالصور والخامات 3D',
        nameEn: '🧱 3D Real Image-Textured Arena',
        subtitleAr:
            'تطبيق صور حقيقية (assets/*.bmp/png) على أسطح 3D عبر quds:game · طوب، صناديق خشبية، عشب وأهداف مصورة!',
        subtitleEn:
            'Real image textures (assets/*.bmp) UV-mapped onto 3D planes, crates, brick towers & spheres via quds:game',
        icon: Icons.texture_rounded,
        accentColor: const Color(0xFF38BDF8),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildTexturedCraftArena3D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_hill_climb_physics',
        nameAr: '🏎️ سباق التلال الفيزيائي 2D',
        nameEn: '🏎️ 2D Physics Hill Climb',
        subtitleAr:
            'تضاريس أفقية متحركة بفيزياء الميل والقفز والشقلبة الهوائية + وقود وعملات عبر 5 بيئات!',
        subtitleEn:
            'Horizontal scrolling 2D physics hills with slope momentum, mid-air stunt flips, fuel & 5 biomes',
        icon: Icons.terrain_rounded,
        accentColor: const Color(0xFF22C55E),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.racingPlatformer,
        stagesCount: 5,
        builder: _buildHillClimbPhysics2D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_trick_hoops_physics',
        nameAr: '🏀 كرة السلة الفيزيائية 2D',
        nameEn: '🏀 2D Physics Trick-Shot Hoops',
        subtitleAr:
            'فيزياء ارتداد اللوحة والحلقة + رياح متغيرة + منصة قفز + مسار باليستي وسلاسل تصويب!',
        subtitleEn:
            'Real quds:physics backboard & rim bounces, dynamic crosswind, trampoline trick shots & 5 courts',
        icon: Icons.sports_basketball_rounded,
        accentColor: const Color(0xFFF59E0B),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.defensePhysics,
        stagesCount: 5,
        builder: _buildTrickHoopsPhysics2D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_sprite_quest',
        nameAr: '🖼️ مغامرة الصور والسبرايت 2D',
        nameEn: '🖼️ 2D Image Sprites & Tiles Quest',
        subtitleAr:
            'محرك quds:game الثنائي الأبعاد مع سبرايت صور حقيقية (assets/*.bmp) ومنصات مصورة بـ 70 سطراً فقط!',
        subtitleEn:
            'Ultra-concise quds:game 2D platformer using real assets/*.bmp sprites, textured tiles & physics in ~70 lines',
        icon: Icons.image_rounded,
        accentColor: const Color(0xFFA855F7),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.racingPlatformer,
        stagesCount: 5,
        builder: _buildSpriteQuest2D,
      ),
    ];

// ============================================================================
// 1. 3D HORIZONTAL KINGDOM ADVENTURE — Side-Scrolling 3D Open Platformer!
// ============================================================================
QudsWorkspace _buildSkyKingdomAdventure3D() {
  final ws = QudsWorkspace(name: '3D Horizontal Kingdom Adventure');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Horizontal Kingdom Adventure",
  "engine": "quds:engine3d + quds:physics",
  "worlds": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏃‍♂️ مغامرة المملكة الأفقية 3D — 5 عوالم قصصية، 3 كاميرات سينمائية، إضاءة ديناميكية!
use quds:engine3d as e3d
use quds:game as game
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  worldNum: 1, score: 0, coins: 0, lives: 3, jumpsLeft: 2, facing: 1.0, camMode: 0,
  dashT: 0.0, shake: 0.0, sparkPts: [], sparkT: 0.0,
  coinGot: [false, false, false, false, false, false, false, false, false, false],
  crateHit: [false, false, false, false],
  mobAlive: [true, true, true, true],
  mobX: [11.0, 24.5, 39.0, 52.0],
  mobDir: [1.0, -1.0, 1.0, -1.0],
  msg: "«الفصل 1 · مروج الصباح: اسحب للركض واقفز فوق الوحوش وصولاً لراية القلعة!»"
)

worldMeta(wn: int) -> List:
  # [title, preset, grassCol, story]
  if wn == 1:
    return ["العالم 1 · مروج الفجر الخضراء", "adventure", "#15803D", "«انطلق عبر الجسور المعلقة نحو القلعة الشرقية — اجمع العملات واسحق الحراس!»"]
  if wn == 2:
    return ["العالم 2 · جسور الغروب الذهبي", "sunset", "#3F6212", "«شمس الغروب تضيء القناطر — استخدم الاندفاع لعبور الأنهار الواسعة!»"]
  if wn == 3:
    return ["العالم 3 · وادي القلاع الحمراء", "canyon", "#854D0E", "«حراس الوادي أسرع هنا — القفز المزدوج يحميك من السقوط!»"]
  if wn == 4:
    return ["العالم 4 · مملكة الشفق الساحر", "twilight", "#1E3A5F", "«فانوسك الذهبي ينير طريق الشفق — القلعة الكبرى على مرمى البصر!»"]
  return ["العالم 5 · قصر النجوم السماوي", "space", "#312E81", "«الفصل الختامي فوق السحاب — ارفع راية النصر على القبة الذهبية!»"]

w = phys.world("kingdom_3d", gravity: [0.0, -30.0, 0.0], damping: 0.99, substeps: 5)

# Handcrafted horizontal 3D level layout (X from -6 to +66!)
cratePos = [[9.0, 4.2], [21.0, 5.2], [35.5, 5.8], [49.0, 5.0]]
coinPos = [
  [5.0, 2.2], [9.0, 5.6], [14.5, 3.8], [18.0, 4.6], [24.5, 2.2],
  [29.5, 5.2], [35.5, 7.2], [43.5, 4.6], [49.0, 6.4], [56.5, 3.0]
]
pipes = [[14.5, 1.3], [30.0, 1.7], [46.0, 1.5]]
goalX = 62.0

buildWorld(wn: int):
  w.reset()
  wm = worldMeta(wn)
  gCol = wm[2]
  # Solid ground islands separated by scenic water ravines!
  w.box("g_start", pos: [6.0, -0.5, 0.0], size: [26.0, 1.0, 6.0], fixed: true, friction: 0.65, tag: "ground", color: gCol, material: "grass")
  w.box("g_mid1", pos: [26.5, -0.5, 0.0], size: [12.0, 1.0, 6.0], fixed: true, friction: 0.65, tag: "ground", color: gCol, material: "grass")
  w.box("g_mid2", pos: [44.0, -0.5, 0.0], size: [14.0, 1.0, 6.0], fixed: true, friction: 0.65, tag: "ground", color: gCol, material: "grass")
  w.box("g_end", pos: [60.5, -0.5, 0.0], size: [15.0, 1.0, 6.0], fixed: true, friction: 0.65, tag: "ground", color: gCol, material: "grass")

  # Brick platforms & floating wooden bridges
  w.box("br_1", pos: [9.0, 3.6, 0.0], size: [4.2, 0.8, 2.6], fixed: true, tag: "brick", color: "#B45309", material: "brick")
  w.box("br_2", pos: [21.0, 4.4, 0.0], size: [4.6, 0.8, 2.6], fixed: true, tag: "brick", color: "#B45309", material: "brick")
  w.box("br_3", pos: [35.5, 4.8, 0.0], size: [4.2, 0.8, 2.6], fixed: true, tag: "brick", color: "#B45309", material: "brick")
  w.box("br_4", pos: [49.0, 4.0, 0.0], size: [4.8, 0.8, 2.6], fixed: true, tag: "brick", color: "#B45309", material: "brick")
  w.box("bridge_1", pos: [19.8, 1.4, 0.0], size: [3.2, 0.55, 2.8], fixed: true, tag: "bridge", color: "#92400E", material: "wood")
  w.box("bridge_2", pos: [34.8, 2.1, 0.0], size: [3.4, 0.55, 2.8], fixed: true, tag: "bridge", color: "#92400E", material: "wood")
  w.box("step_1", pos: [55.5, 0.75, 0.0], size: [2.2, 1.5, 3.2], fixed: true, tag: "brick", color: "#9A3412", material: "brick")
  w.box("step_2", pos: [57.7, 1.5, 0.0], size: [2.2, 3.0, 3.2], fixed: true, tag: "brick", color: "#9A3412", material: "brick")

  # Solid collision boxes for emerald warp pipes
  for i in 0..<pipes.length:
    pp = pipes[i]
    w.box("pipe_col_{i}", pos: [pp[0], pp[1] * 0.5, 0.0], size: [1.65, pp[1], 1.65], fixed: true, tag: "pipe", color: "#16A34A", material: "glossy")

  # Player physics body
  w.box("hero_body", pos: [-1.0, 1.6, 0.0], size: [0.92, 1.35, 0.92], mass: 1.0, restitution: 0.05, friction: 0.2, tag: "hero", color: "#EF4444")

  st.jumpsLeft = 2
  st.coinGot = [false, false, false, false, false, false, false, false, false, false]
  st.crateHit = [false, false, false, false]
  st.mobAlive = [true, true, true, true]
  st.mobX = [11.0, 24.5, 39.0, 52.0]
  st.mobDir = [1.0, -1.0, 1.0, -1.0]

@e3d.once
initAdventure():
  buildWorld(st.worldNum)

# Animate moving wooden bridges across the water ravines!
b1y = 1.4 + math.sin(clk.t * 2.1) * 0.9
b2x = 34.8 + math.sin(clk.t * 1.7) * 2.1
w.setPos("bridge_1", [19.8, b1y, 0.0])
w.setPos("bridge_2", [b2x, 2.2, 0.0])

var h = w.body("hero_body")
if h != null and h.grounded:
  st.jumpsLeft = 2

# Smooth horizontal side-scrolling run control via finger drag
var vx = 0.0
if ptr.down or ptr.active:
  spdMul = if st.dashT > 0.0: 14.5 else: 9.8
  vx = phys.clamp(ptr.x * spdMul * 1.45, -spdMul, spdMul)
  if vx.abs() > 0.6:
    st.facing = if vx > 0.0: 1.0 else: -1.0

if h != null:
  w.setVelocity("hero_body", [vx, h.vy, 0.0])

@e3d.on("jump", caption: "⬆️ قفز")
onJump():
  hb = w.body("hero_body")
  if hb != null and st.jumpsLeft > 0:
    w.setVelocity("hero_body", [vx, 14.8, 0.0])
    st.jumpsLeft -= 1
    audio.sfx("jump")

@e3d.on("dash", caption: "⚡ اندفاع")
onDash():
  hb = w.body("hero_body")
  if hb != null:
    st.dashT = 0.55
    w.setVelocity("hero_body", [st.facing * 15.0, math.max(hb.vy, 5.5), 0.0])
    audio.sfx("laser")

@e3d.on("cam", caption: "📷 كاميرا")
onCam():
  st.camMode = (st.camMode + 1) % 3
  st.msg = if st.camMode == 0: "📷 كاميرا جانبية احترافية" else if st.camMode == 1: "📷 كاميرا سينمائية بزاوية 3/4" else: "📷 كاميرا حماسية قريبة"
  audio.sfx("click")

@e3d.on("reset", caption: "🔄 إعادة العالم")
onReset():
  st.lives = 3
  buildWorld(st.worldNum)
  wmR = worldMeta(st.worldNum)
  st.msg = wmR[3]
  audio.sfx("powerup")

w.step(clk.dt)
h = w.body("hero_body")
if h != null and h.z != 0.0:
  w.setPos("hero_body", [h.x, h.y, 0.0])

st.dashT = math.max(0.0, st.dashT - clk.dt)
st.shake = math.max(0.0, st.shake - clk.dt * 2.5)
st.sparkT = math.max(0.0, st.sparkT - clk.dt)

hx = if h != null: h.x else: 0.0
hy = if h != null: h.y else: 1.5
hvy = if h != null: h.vy else: 0.0

# Fall into water ravine -> respawn cleanly
if hy < -4.2:
  st.lives -= 1
  st.shake = 0.45
  audio.sfx("hit")
  if st.lives <= 0:
    st.lives = 3
    st.score = math.max(0, st.score - 200)
  w.setPos("hero_body", [math.max(-1.0, hx - 6.0), 3.5, 0.0])
  w.setVelocity("hero_body", [0.0, 0.0, 0.0])
  st.msg = "🌊 سقطت في النهر! اقفز فوق الجسر المتحرك أو استخدم الاندفاع"

# Collect spinning 3D coins
for ci in 0..<coinPos.length:
  if not st.coinGot[ci]:
    cp = coinPos[ci]
    if (hx - cp[0]).abs() < 1.15 and (hy - cp[1]).abs() < 1.25:
      st.coinGot[ci] = true
      st.coins += 1
      st.score += 100
      st.sparkPts = [[cp[0], cp[1], 0.0], [cp[0] + 0.4, cp[1] + 0.5, 0.0], [cp[0] - 0.4, cp[1] + 0.4, 0.0]]
      st.sparkT = 0.28
      audio.sfx("coin")

# Hit floating golden mystery crates from below or touch!
for bi in 0..<cratePos.length:
  if not st.crateHit[bi]:
    bp = cratePos[bi]
    if (hx - bp[0]).abs() < 1.25 and (hy - bp[1]).abs() < 1.45:
      st.crateHit[bi] = true
      st.coins += 3
      st.score += 250
      st.shake = 0.22
      st.sparkPts = [[bp[0], bp[1] + 0.9, 0.0], [bp[0] + 0.5, bp[1] + 1.3, 0.2], [bp[0] - 0.5, bp[1] + 1.2, -0.2]]
      st.sparkT = 0.40
      st.msg = "✨ صندوق كنز ملكي! +3 عملات و +250 نقطة!"
      audio.sfx("powerup")

# Patrolling 3D creature enemies — STOMP from above to bounce & defeat!
mobBounds = [[6.5, 13.0], [21.5, 29.0], [37.5, 44.5], [48.5, 54.0]]
for mi in 0..<4:
  if st.mobAlive[mi]:
    var mx = st.mobX[mi] + st.mobDir[mi] * (2.2 + st.worldNum * 0.45) * clk.dt
    var md = st.mobDir[mi]
    if mx < mobBounds[mi][0]:
      mx = mobBounds[mi][0]
      md = 1.0
    if mx > mobBounds[mi][1]:
      mx = mobBounds[mi][1]
      md = -1.0
    st.mobX[mi] = mx
    st.mobDir[mi] = md
    if (hx - mx).abs() < 1.15 and (hy - 0.65).abs() < 1.25:
      if hy > 1.15 or hvy < -0.5:
        st.mobAlive[mi] = false
        w.setVelocity("hero_body", [vx, 12.2, 0.0])
        st.score += 200
        st.shake = 0.25
        st.sparkPts = [[mx, 1.0, 0.0], [mx + 0.5, 1.5, 0.2], [mx - 0.5, 1.4, -0.2]]
        st.sparkT = 0.35
        st.msg = "💥 سحقت الحارس بقفزة مثالية! +200"
        audio.sfx("coin")
      else:
        w.setVelocity("hero_body", [-st.facing * 8.0, 8.5, 0.0])
        st.shake = 0.35
        st.msg = "⚠️ اقفز فوق الحراس من الأعلى لسحقهم!"
        audio.sfx("hit")

# Reach the grand Fortress Flagpole to complete the World!
if hx >= goalX - 1.2:
  st.score += 600
  st.worldNum = if st.worldNum >= 5: 1 else: st.worldNum + 1
  buildWorld(st.worldNum)
  wmN = worldMeta(st.worldNum)
  st.msg = "🏆 فتحت القلعة! +600 · {wmN[3]}"
  audio.sfx("success")

# ============================================================================
# RENDER VIBRANT HORIZONTAL 3D KINGDOM — Dynamic Sky, Pro Cameras & Lighting
# ============================================================================
wm = worldMeta(st.worldNum)
s = e3d.scene("🏃‍♂️ مغامرة المملكة 3D — {wm[0]}", preset: wm[1])
if st.shake > 0.01:
  s.shake(st.shake)

# 3 Pro Camera Modes with directional lead & dash FOV boost
camLead = st.facing * 2.2
camY = 4.6 + phys.clamp(hy * 0.30, 0.0, 3.2)
dashFov = if st.dashT > 0.0: 6.0 else: 0.0
if st.camMode == 0:
  s.camera(pos: [hx + camLead, camY, -13.4], target: [hx + camLead + st.facing * 1.4, 2.0 + hy * 0.22, 0.0], fov: 56.0 + dashFov)
else if st.camMode == 1:
  s.camera(pos: [hx - st.facing * 6.5, camY + 1.8, -12.6], target: [hx + st.facing * 4.2, 2.1 + hy * 0.20, 0.0], fov: 58.0 + dashFov)
else:
  s.camera(pos: [hx + camLead * 0.7, camY - 0.9, -9.6], target: [hx + camLead * 1.2, 1.8 + hy * 0.24, 0.0], fov: 62.0 + dashFov)

# Dynamic Point Lights: Hero Lantern/Dash Aura + Golden Castle Torchlight
s.light(pos: [hx, hy + 2.2, -1.8], color: if st.dashT > 0.0: "#38BDF8" else: "#FEF08A", intensity: 1.5, radius: 14.0)
if (goalX - hx).abs() < 32.0:
  s.light(pos: [goalX + 4.2, 7.2, -2.5], color: "#F59E0B", intensity: 2.0, radius: 22.0)

# Shimmering river below ravines + distant lush valley terrace
s.plane("river_water", pos: [30.0, -2.2, 0.0], size: [120.0, 26.0], color: "#0284C7", gridStep: 4.0, material: "water", roughness: 0.14)
s.plane("far_meadow", pos: [30.0, -0.6, 12.0], size: [125.0, 20.0], color: wm[2], gridStep: 4.5, material: "grass", roughness: 0.82)

# Distant royal stone aqueduct arches for cinematic depth parallax
archXs = [6.0, 22.0, 38.0, 54.0]
for ai in 0..<archXs.length:
  ax = archXs[ai]
  if (ax - hx).abs() < 34.0:
    s.box("aq_l_{ai}", pos: [ax - 2.6, 2.5, 8.8], size: [1.1, 6.2, 1.1], color: "#475569", material: "stone", castShadow: false)
    s.box("aq_r_{ai}", pos: [ax + 2.6, 2.5, 8.8], size: [1.1, 6.2, 1.1], color: "#475569", material: "stone", castShadow: false)
    s.box("aq_t_{ai}", pos: [ax, 5.4, 8.8], size: [6.4, 1.0, 1.2], color: "#64748B", material: "stone", castShadow: false)

# Sync solid grass islands, brick platforms & moving wooden bridges
for body in w.bodies():
  if body.id != "hero_body" and body.tag != "pipe":
    s.box(body.id, pos: [body.x, body.y, body.z], size: [body.w, body.h, body.d], color: body.color, material: body.material, castShadow: false)

# Lush 3D Pine Trees along the scenic backdrop
treeXs = [-3.0, 4.0, 12.5, 23.0, 33.0, 42.0, 51.0, 59.0, 66.0]
for ti in 0..<treeXs.length:
  tx = treeXs[ti]
  if (tx - hx).abs() < 26.0:
    sc = 1.05 + (ti % 3) * 0.22
    game.tree(s, "bg_tree_{ti}", pos: [tx, 0.0, 4.2 + (ti % 2) * 2.2], scale: [sc, sc, sc], color: if ti % 2 == 0: "#15803D" else: "#16A34A")

# Glossy Emerald Warp Pipes with flared top rims
for i in 0..<pipes.length:
  pp = pipes[i]
  if (pp[0] - hx).abs() < 24.0:
    s.cylinder("pipe_b_{i}", pos: [pp[0], pp[1] * 0.5, 0.0], radius: 0.72, height: pp[1], color: "#16A34A", accent: "#22C55E", material: "glossy", roughness: 0.16)
    s.cylinder("pipe_lip_{i}", pos: [pp[0], pp[1] + 0.12, 0.0], radius: 0.86, height: 0.28, color: "#22C55E", accent: "#4ADE80", material: "glossy", roughness: 0.14)

# Floating Golden Mystery Crates
for bi in 0..<cratePos.length:
  bp = cratePos[bi]
  if (bp[0] - hx).abs() < 24.0:
    hit = st.crateHit[bi]
    bob = if hit: 0.0 else: math.sin(clk.t * 4.0 + bi) * 0.10
    s.box("crate_{bi}", pos: [bp[0], bp[1] + bob, 0.0], size: [1.05, 1.05, 1.05], color: if hit: "#78716C" else: "#F59E0B", emissive: if hit: 0.0 else: 0.28, material: "crate")

# Spinning 3D Golden Coins!
for ci in 0..<coinPos.length:
  if not st.coinGot[ci]:
    cp = coinPos[ci]
    if (cp[0] - hx).abs() < 24.0:
      game.coin(s, "coin_{ci}", pos: [cp[0], cp[1] + math.sin(clk.t * 3.8 + ci) * 0.18, 0.0], rot: [0.0, clk.t * 3.4 + ci, 0.0], color: "#FACC15", accent: "#D97706")

# Articulated Patrolling 3D Guardian Enemies with glowing eyes & golden horns
for mi in 0..<4:
  if st.mobAlive[mi] and (st.mobX[mi] - hx).abs() < 24.0:
    mx = st.mobX[mi]
    md = st.mobDir[mi]
    hop = math.sin(clk.t * 8.0 + mi).abs() * 0.22
    s.sphere("mob_{mi}", pos: [mx, 0.55 + hop, 0.0], radius: 0.56, color: "#7E22CE", accent: "#C084FC", material: "glossy")
    s.box("mob_eye_{mi}", pos: [mx + md * 0.42, 0.68 + hop, -0.22], size: [0.22, 0.16, 0.36], color: "#FEF08A", emissive: 0.85, castShadow: false)
    s.box("mob_cr_{mi}", pos: [mx, 1.15 + hop, 0.0], size: [0.46, 0.20, 0.46], color: "#F59E0B", material: "metal", castShadow: false)

# Grand Summit Twin-Tower Fortress, Golden Dome & Flagpole!
if (goalX - hx).abs() < 30.0:
  s.cylinder("goal_pole", pos: [goalX, 3.6, 0.0], radius: 0.10, height: 7.2, color: "#E2E8F0", material: "metal", metallic: 0.9)
  s.box("goal_flag", pos: [goalX + 0.85, 6.4, math.sin(clk.t * 5.0) * 0.16], size: [1.65, 0.98, 0.10], color: "#EF4444", emissive: 0.38, material: "felt")
  s.box("castle_main", pos: [goalX + 4.4, 2.2, 0.0], size: [5.2, 4.4, 4.4], color: "#64748B", material: "brick")
  s.box("castle_tl", pos: [goalX + 2.0, 3.2, -1.8], size: [1.4, 6.4, 1.4], color: "#475569", material: "brick")
  s.box("castle_tr", pos: [goalX + 6.8, 3.2, -1.8], size: [1.4, 6.4, 1.4], color: "#475569", material: "brick")
  s.sphere("castle_dome", pos: [goalX + 4.4, 5.2, 0.0], radius: 1.75, color: "#F59E0B", accent: "#FDE047", emissive: 0.25, material: "metal", metallic: 0.88)
  s.box("castle_door", pos: [goalX + 4.4, 1.1, -2.24], size: [1.5, 2.2, 0.14], color: "#0F172A", material: "wood")
  s.particle(pos: [goalX + 2.0, 6.65, -1.8], size: 0.36, color: "#F97316", glow: true)
  s.particle(pos: [goalX + 6.8, 6.65, -1.8], size: 0.36, color: "#F97316", glow: true)

# Our Animated 3D Adventurer Hero + Dash Wind Trail!
heroYaw = if st.facing > 0.0: 1.45 else: -1.45
runTilt = if vx.abs() > 1.0: math.sin(clk.t * 14.0) * 0.12 else: 0.0
game.hero(s, "hero_3d", pos: [hx, hy, 0.0], rot: [runTilt, heroYaw, 0.0], scale: 1.05, color: "#EF4444", accent: "#DC2626")
if st.dashT > 0.0:
  s.particle(pos: [hx - st.facing * 0.85, hy + 0.4, 0.0], size: 0.36, color: "#38BDF8", glow: true)

if st.sparkT > 0.0 and st.sparkPts.length > 0:
  s.particles(st.sparkPts, size: 0.28, color: "#FDE047", glow: true)

s.overlay(
  title: "🏃‍♂️ {wm[0]}  |  النقاط: {st.score}  |  العملات: {st.coins}  |  ❤️ {st.lives}",
  subtitle: st.msg,
  subtitleColor: "#FEF08A",
  stats: [["العالم", "{st.worldNum} / 5", "#EF4444"], ["العملات", st.coins, "#FACC15"], ["النقاط", st.score, "#22C55E"]]
)
s.render()
''');
  return ws;
}

// ============================================================================
// 2. 3D OPEN-WORLD PHYSICS RALLY — Free-Roam 84x84 Valley + Jump Ramps + Lake
// ============================================================================
QudsWorkspace _buildOpenRallyWorld3D() {
  final ws = QudsWorkspace(name: '3D Open-World Physics Rally');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Open-World Physics Rally",
  "engine": "quds:engine3d + quds:physics",
  "tours": 5
}''');
  ws.writeFile('main.quds', r'''
# 🚙 عالم القيادة المفتوح 3D — 5 جولات زمنية، 3 كاميرات احترافية، إضاءة ديناميكية!
use quds:engine3d as e3d
use quds:game as game
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  tour: 1, score: 0, gates: 0, yaw: 0.0, nitro: 100.0, boostT: 0.0, camMode: 0,
  targetIdx: 0, sparkPts: [], sparkT: 0.0,
  msg: "🎙️ الملاح: أهلاً بك في رالي الوادي! اسحب للتوجيه واعبر البوابات الذهبية"
)

tourMeta(t: int) -> List:
  # [name, preset, groundCol, story]
  if t == 1:
    return ["جولة 1 · وادي الصباح الأخضر", "meadow", "#1B8A43", "🎙️ الملاح: انطلق في وادي الصباح — استخدم المنحدرات للقفزات الهوائية!"]
  if t == 2:
    return ["جولة 2 · أخدود الرمال الحمراء", "canyon", "#854D0E", "🎙️ الملاح: طريق الأخدود وعر — شغّل التيربو عند الخطوط المستقيمة!"]
  if t == 3:
    return ["جولة 3 · سباق الغروب الذهبي", "sunset", "#3F6212", "🎙️ الملاح: الشمس تغيب خلف الأقواس — حافظ على اندفاعك عبر البوابات!"]
  if t == 4:
    return ["جولة 4 · سباق الشفق الأزرق", "twilight", "#1E3A5F", "🎙️ الملاح: المصابيح الأمامية مشتعلة — اتبع منارة البوابة الذهبية!"]
  return ["جولة 5 · بطولة النيون الليلية", "cyber", "#0F172A", "🎙️ الملاح: الجولة الختامية! أطلق العنان للنيترو نحو كأس الرالي!"]

world = phys.world("open_rally_3d", gravity: [0.0, -24.0, 0.0], damping: 0.96, substeps: 5, bounds: [-40.0, 40.0, 0.0, 22.0, -40.0, 40.0])

checkpoints = [
  [0.0, 18.0], [22.0, 20.0], [26.0, -8.0], [8.0, -26.0], [-22.0, -18.0], [-24.0, 14.0]
]
ramps = [[0.0, 8.0], [18.0, 4.0], [-16.0, -4.0], [0.0, -16.0]]
trees = [
  [-12.0, 12.0], [14.0, 15.0], [-28.0, 24.0], [30.0, 26.0], [32.0, -18.0],
  [-30.0, -22.0], [12.0, -32.0], [-14.0, 30.0], [20.0, 32.0], [-32.0, 4.0],
  [34.0, 8.0], [-8.0, -30.0]
]

setupValley():
  world.reset()
  world.plane("valley", normal: [0.0, 1.0, 0.0], offset: 0.0, restitution: 0.2, friction: 0.25)
  world.sphere("rally_car", [0.0, 0.85, -10.0], r: 0.85, mass: 1.8, restitution: 0.35, friction: 0.12, tag: "car", color: "#38BDF8")
  # Solid boulders scattered in the valley
  world.box("rock_1", [-15.0, 1.1, 10.0], size: [2.8, 2.2, 2.6], fixed: true, tag: "rock", color: "#64748B", material: "stone")
  world.box("rock_2", [16.0, 1.2, -14.0], size: [3.2, 2.4, 2.8], fixed: true, tag: "rock", color: "#64748B", material: "stone")
  world.box("rock_3", [-18.0, 1.0, -18.0], size: [2.6, 2.0, 3.0], fixed: true, tag: "rock", color: "#64748B", material: "stone")

@e3d.once
initValley():
  setupValley()

@e3d.on("nitro", caption: "⚡ تيربو نيترو")
onNitro():
  if st.nitro >= 30.0:
    st.boostT = 1.4
    st.nitro -= 30.0
    world.applyImpulse("rally_car", [math.sin(st.yaw) * 28.0, 0.0, math.cos(st.yaw) * 28.0])
    st.msg = "🔥 انطلاق التيربو الأقصى!"
    audio.sfx("laser")

@e3d.on("hop", caption: "⬆️ قفزة هوائية")
onHop():
  cb = world.body("rally_car")
  if cb != null and (cb.grounded or cb.y < 1.3):
    world.applyImpulse("rally_car", [0.0, 21.0, 0.0])
    audio.sfx("jump")

@e3d.on("cam", caption: "📷 كاميرا")
onCam():
  st.camMode = (st.camMode + 1) % 3
  st.msg = if st.camMode == 0: "📷 كاميرا مطاردة ديناميكية" else if st.camMode == 1: "📷 كاميرا منخفضة سريعة" else: "📷 كاميرا سينمائية بانورامية"
  audio.sfx("click")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  setupValley()
  audio.sfx("powerup")

st.boostT = math.max(0.0, st.boostT - clk.dt)
st.sparkT = math.max(0.0, st.sparkT - clk.dt)
st.nitro = math.min(100.0, st.nitro + clk.dt * 12.0)

var car = world.body("rally_car")
if car != null:
  if ptr.down or ptr.active:
    st.yaw = st.yaw + ptr.x * 2.5 * clk.dt
    throttle = phys.clamp(0.65 + ptr.y * 0.9, -0.5, 1.35)
    driveF = (if st.boostT > 0.0: 54.0 else: 36.0) * throttle
    world.applyForce("rally_car", [math.sin(st.yaw) * driveF, 0.0, math.cos(st.yaw) * driveF])
  # Launch car upward when driving over wooden jump ramps!
  for rp in ramps:
    if (car.x - rp[0]).abs() < 2.2 and (car.z - rp[1]).abs() < 2.2 and car.speed > 5.0 and car.y < 1.6:
      world.applyImpulse("rally_car", [0.0, 16.5, 0.0])
      st.score += 75
      st.msg = "🚀 قفزة هوائية مذهلة فوق المنحدر! +75"
      audio.sfx("jump")

world.step(clk.dt)
car = world.body("rally_car")
cx = if car != null: car.x else: 0.0
cy = if car != null: car.y else: 0.85
cz = if car != null: car.z else: -10.0
cspd = if car != null: car.speed else: 0.0

# Check passing through active golden open-world checkpoint gate!
cp = checkpoints[st.targetIdx % checkpoints.length]
if (cx - cp[0]).abs() < 3.0 and (cz - cp[1]).abs() < 3.0:
  st.gates += 1
  st.score += 250
  st.nitro = math.min(100.0, st.nitro + 35.0)
  st.targetIdx = (st.targetIdx + 1) % checkpoints.length
  st.sparkPts = [[cp[0], 2.2, cp[1]], [cp[0] + 0.8, 3.0, cp[1]], [cp[0] - 0.8, 2.8, cp[1]]]
  st.sparkT = 0.45
  if st.gates % 6 == 0:
    st.tour = if st.tour >= 5: 1 else: st.tour + 1
    st.score += 500
    nextMeta = tourMeta(st.tour)
    st.msg = "🏆 أكملت الجولة! +500 · {nextMeta[3]}"
    audio.sfx("success")
  else:
    st.msg = "✨ عبرت البوابة #{st.gates}! (+250 · شحن نيترو +35%)"
    audio.sfx("coin")

# ============================================================================
# RENDER 3D OPEN VALLEY WORLD — Dynamic Sky, Pro Cameras & Point Lighting
# ============================================================================
tm = tourMeta(st.tour)
s = e3d.scene("🚙 رالي الوادي 3D — {tm[0]}", preset: tm[1])
dirX = math.sin(st.yaw)
dirZ = math.cos(st.yaw)
dynFov = 60.0 + phys.clamp(cspd * 0.45, 0.0, 9.0) + (if st.boostT > 0.0: 5.0 else: 0.0)
if st.camMode == 0:
  s.camera(pos: [cx - dirX * 10.6, cy + 4.9, cz - dirZ * 10.6], target: [cx + dirX * 6.5, cy + 1.1, cz + dirZ * 6.5], fov: dynFov)
else if st.camMode == 1:
  s.camera(pos: [cx - dirX * 6.6, cy + 2.35, cz - dirZ * 6.6], target: [cx + dirX * 10.0, cy + 0.9, cz + dirZ * 10.0], fov: dynFov + 4.0)
else:
  s.camera(pos: [cx - dirX * 16.5, cy + 12.2, cz - dirZ * 16.5], target: [cx + dirX * 4.0, cy + 0.5, cz + dirZ * 4.0], fov: 56.0)

# Dynamic car headlights & checkpoint beacon point lights
s.light(pos: [cx + dirX * 4.2, cy + 1.6, cz + dirZ * 4.2], color: if st.boostT > 0.0: "#FDE047" else: "#E0F2FE", intensity: 1.6, radius: 18.0)
nextCp = checkpoints[st.targetIdx % checkpoints.length]
s.light(pos: [nextCp[0], 3.8, nextCp[1]], color: "#FACC15", intensity: 1.9, radius: 22.0)

# Vast valley floor + shimmering central lake + lakeside pier + cross asphalt roads
s.plane("valley_grass", pos: [0.0, 0.0, 0.0], size: [94.0, 94.0], color: tm[2], gridStep: 6.0, material: "grass", roughness: 0.82)
s.plane("valley_lake", pos: [0.0, 0.04, 0.0], size: [11.5, 11.5], color: "#0284C7", gridStep: 3.0, material: "water", roughness: 0.14)
s.box("lake_pier", pos: [0.0, 0.22, -6.4], size: [2.6, 0.25, 3.6], color: "#92400E", material: "wood")
s.plane("road_ns", pos: [0.0, 0.02, 0.0], size: [5.4, 82.0], color: "#1E293B", gridStep: 6.0, material: "asphalt", roughness: 0.80)
s.plane("road_ew", pos: [0.0, 0.02, 0.0], size: [82.0, 5.4], color: "#1E293B", gridStep: 6.0, material: "asphalt", roughness: 0.80)

# Monumental Stone Canyon Arches spanning the main avenue
for az in [-24.0, 24.0]:
  s.box("arch_l_{az}", pos: [-3.8, 3.2, az], size: [1.2, 6.4, 1.4], color: "#78716C", material: "stone")
  s.box("arch_r_{az}", pos: [3.8, 3.2, az], size: [1.2, 6.4, 1.4], color: "#78716C", material: "stone")
  s.box("arch_t_{az}", pos: [0.0, 6.2, az], size: [9.0, 1.1, 1.5], color: "#B45309", accent: "#F59E0B", material: "brick")

# Wooden stunt jump ramps with glowing chevron stripes
for ri in 0..<ramps.length:
  rp = ramps[ri]
  s.box("ramp_{ri}", pos: [rp[0], 0.35, rp[1]], rot: [-0.22, 0.0, 0.0], size: [3.6, 0.45, 4.2], color: "#B45309", accent: "#F59E0B", material: "wood", roughness: 0.32)

# Scattered 3D pine trees & boulders across the open valley
for ti in 0..<trees.length:
  tr = trees[ti]
  if (tr[0] - cx).abs() < 46.0 and (tr[1] - cz).abs() < 46.0:
    sc = 1.2 + (ti % 3) * 0.35
    game.tree(s, "pine_{ti}", pos: [tr[0], 0.0, tr[1]], scale: [sc, sc, sc], color: if ti % 2 == 0: "#15803D" else: "#166534")

for rk in world.bodies(tag: "rock"):
  s.box(rk.id, pos: [rk.x, rk.y, rk.z], size: [rk.w, rk.h, rk.d], color: rk.color, material: "stone")

# Active Checkpoint Golden Ring + Twin Light Pylons + Sky Beacon
s.cylinder("cp_pl", pos: [nextCp[0] - 2.6, 2.2, nextCp[1]], radius: 0.18, height: 4.4, color: "#F59E0B", emissive: 0.35, material: "metal")
s.cylinder("cp_pr", pos: [nextCp[0] + 2.6, 2.2, nextCp[1]], radius: 0.18, height: 4.4, color: "#F59E0B", emissive: 0.35, material: "metal")
s.ring("cp_ring", pos: [nextCp[0], 2.2, nextCp[1]], radius: 2.3, thickness: 0.28, rot: [0.0, clk.t * 2.2, 0.0], color: "#FACC15", accent: "#F59E0B", emissive: 0.85, glow: true, material: "metal", metallic: 0.92)
s.billboard("🏁 البوابة الذهبية", pos: [nextCp[0], 5.4, nextCp[1]], color: "#FEF08A", size: 13.0)

# Hero 3D Rally Car + Nitro Flame Exhaust / Dust + Waypoint Guide Dot
game.car(s, "hero_rally", pos: [cx, math.max(0.05, cy - 0.80), cz], rot: [0.0, st.yaw, -(ptr.x * 0.14)], scale: 1.15, color: if st.boostT > 0.0: "#FACC15" else: "#EF4444", accent: "#F8FAFC", glow: st.boostT > 0.0)
if st.boostT > 0.0 or cspd > 6.5:
  exCol = if st.boostT > 0.0: "#F97316" else: "#CBD5E1"
  s.particle(pos: [cx - dirX * 2.1, cy - 0.35, cz - dirZ * 2.1], size: if st.boostT > 0.0: 0.42 else: 0.24, color: exCol, glow: st.boostT > 0.0)
gdx = nextCp[0] - cx
gdz = nextCp[1] - cz
gLen = math.sqrt(gdx * gdx + gdz * gdz) + 0.001
s.particle(pos: [cx + (gdx / gLen) * 3.8, cy + 1.4, cz + (gdz / gLen) * 3.8], size: 0.26, color: "#FACC15", glow: true)

if st.sparkT > 0.0 and st.sparkPts.length > 0:
  s.particles(st.sparkPts, size: 0.35, color: "#FDE047", glow: true)

s.overlay(
  title: "🚙 {tm[0]}  |  البوابات: {st.gates}  |  النقاط: {st.score}",
  subtitle: st.msg,
  subtitleColor: "#FEF08A",
  bar: ["⚡ نيترو", st.nitro, 100.0, "#38BDF8"],
  stats: [["السرعة", "{(cspd * 6).toInt()} km/h", "#38BDF8"], ["البوابات", st.gates, "#FACC15"], ["النقاط", st.score, "#10B981"]]
)
s.render()
''');
  return ws;
}

// ============================================================================
// 3. 3D EXPLOSIVE FORTRESS SIEGE — Chain-Reaction Blast Physics + Ballistic Arc
// ============================================================================
QudsWorkspace _buildFortressSiege3D() {
  final ws = QudsWorkspace(name: '3D Explosive Fortress Siege');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Explosive Fortress Siege",
  "engine": "quds:engine3d + quds:game + quds:physics",
  "castles": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏰 حصار القلاع المتفجرة 3D — تفجيرات فيزيائية متسلسلة عبر quds:physics!
use quds:engine3d as e3d
use quds:game as game
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  castle: 1, score: 0, shots: 0, ammo: 0, ballSeq: 0, shake: 0.0,
  blastPts: [], blastT: 0.0, cleared: false,
  msg: "اسحب لتوجيه المنجنيق واستهدف البراميل الحمراء المتفجرة لهدم القلعة بالكامل!"
)

w = phys.world("fortress_siege3d", gravity: [0.0, -19.0, 0.0], damping: 0.992, substeps: 5)

buildCastle(c: int):
  w.reset()
  w.plane("ground", normal: [0.0, 1.0, 0.0], offset: 0.0, restitution: 0.30, friction: 0.55)
  zBase = 15.5 + (c % 2) * 1.4
  # Twin stone/brick watchtowers + timber bridge + explosive red powder barrels!
  for ly in 0..2:
    by = 0.8 + ly * 1.62
    w.box("lt_{ly}", pos: [-2.6, by, zBase], size: [1.55, 1.55, 1.55], mass: 1.5, friction: 0.55, tag: "brick", color: "#9A3412", material: "brick")
    w.box("rt_{ly}", pos: [2.6, by, zBase], size: [1.55, 1.55, 1.55], mass: 1.5, friction: 0.55, tag: "brick", color: "#9A3412", material: "brick")
  w.box("beam", pos: [0.0, 4.9, zBase], size: [6.4, 0.72, 1.5], mass: 1.6, friction: 0.55, tag: "wood", color: "#92400E", material: "wood")
  w.box("tnt_l", pos: [-1.1, 0.75, zBase], size: [1.15, 1.45, 1.15], mass: 1.0, tag: "tnt", color: "#EF4444", material: "crate", emissive: 0.35, glow: true)
  w.box("tnt_r", pos: [1.1, 0.75, zBase], size: [1.15, 1.45, 1.15], mass: 1.0, tag: "tnt", color: "#EF4444", material: "crate", emissive: 0.35, glow: true)
  if c >= 2:
    w.box("mid_blk", pos: [0.0, 2.3, zBase], size: [1.6, 1.5, 1.5], mass: 1.4, tag: "brick", color: "#78716C", material: "stone")
  w.box("banner_king", pos: [0.0, 6.0, zBase], size: [1.35, 1.35, 1.35], mass: 1.0, tag: "king", color: "#FACC15", material: "metal", metallic: 0.92, glow: true, emissive: 0.45)
  st.shots = 0
  st.cleared = false

@e3d.once
initSiege():
  buildCastle(st.castle)

aimYaw = phys.clamp(ptr.x * 0.48, -0.48, 0.48)
aimPitch = phys.clamp(0.35 + ptr.y * 0.28, 0.14, 0.68)
spd = if st.ammo == 0: 25.0 else: 27.5
vx = math.sin(aimYaw) * math.cos(aimPitch) * spd
vy = math.sin(aimPitch) * spd
vz = math.cos(aimYaw) * math.cos(aimPitch) * spd
muzzle = [math.sin(aimYaw) * 1.4, 1.6, -2.5]

@e3d.on("fire", caption: "🔥 أطلق القذيفة!")
onFire():
  st.ballSeq += 1
  st.shots += 1
  isFire = st.ammo == 1
  w.sphere(
    "proj_{st.ballSeq}",
    pos: muzzle,
    r: if isFire: 0.56 else: 0.68,
    vel: [vx, vy, vz],
    mass: if isFire: 3.4 else: 6.2,
    restitution: 0.42,
    tag: if isFire: "fireball" else: "boulder",
    color: if isFire: "#F97316" else: "#475569",
    material: if isFire: "neon" else: "metal",
    metallic: 0.85,
    glow: isFire
  )
  st.shake = 0.25
  audio.sfx("explosion")

@e3d.on("ammo", caption: "💣 تبديل الذخيرة")
onAmmo():
  st.ammo = (st.ammo + 1) % 2
  st.msg = if st.ammo == 0: "⚫ صخرة حديدية ثقيلة (اختراق)" else: "🔥 قذيفة نارية (تُفجّر البراميل فوراً!)"
  audio.sfx("click")

@e3d.on("next", caption: "⏭️ القلعة التالية")
onNext():
  st.castle = (st.castle % 5) + 1
  buildCastle(st.castle)
  audio.sfx("levelup")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  buildCastle(st.castle)
  audio.sfx("powerup")

detonateAt(bx: double, by: double, bz: double):
  # Radial physics shockwave impulse via quds:physics overlapSphere!
  nearby = w.overlapSphere([bx, by, bz], 6.2)
  for nid in nearby:
    nb = w.body(nid)
    if nb != null and not nb.fixed:
      dx = nb.x - bx
      dy = (nb.y - by) + 1.6
      dz = nb.z - bz
      d = math.sqrt(dx * dx + dy * dy + dz * dz) + 0.4
      f = 34.0 / d
      w.applyImpulse(nid, [(dx / d) * f, (dy / d) * f, (dz / d) * f])
  st.blastPts = [
    [bx, by + 0.5, bz], [bx + 1.2, by + 1.6, bz + 0.8], [bx - 1.2, by + 1.8, bz - 0.7],
    [bx, by + 2.4, bz + 0.5], [bx + 0.8, by + 1.2, bz - 1.0], [bx - 0.9, by + 1.0, bz + 1.1]
  ]
  st.blastT = 0.48
  st.shake = 0.75
  st.score += 300
  st.msg = "💥 انفجار متسلسل هائل! +300"
  audio.sfx("explosion")

onTntHit(ev: Object):
  tntId = if ev.tagA == "tnt": ev.a else: ev.b
  tb = w.body(tntId)
  if tb != null:
    w.remove(tntId)
    detonateAt(tb.x, tb.y, tb.z)

onImpact(ev: Object):
  st.score += (ev.impact * 3).toInt()
  audio.sfx("hit")

w.onHit("tnt", onTntHit, minImpact: 1.2)
w.onHit(onImpact, minImpact: 3.5)
w.step(clk.dt)

st.shake = math.max(0.0, st.shake - clk.dt * 2.2)
st.blastT = math.max(0.0, st.blastT - clk.dt)

king = w.body("banner_king")
if not st.cleared and king != null and king.y < 1.5:
  st.cleared = true
  st.score += 500
  st.msg = "🏆 سقطت القلعة بالكامل! +500 — اضغط ⏭️ القلعة التالية"
  audio.sfx("success")

s = e3d.scene("🏰 حصار القلاع 3D — قلعة {st.castle}/5", preset: "sunset")
if st.shake > 0.01:
  s.shake(st.shake)
s.camera(pos: [aimYaw * 4.2, 6.8, -11.2], target: [0.0, 3.4, 14.5], fov: 58.0)

s.plane("courtyard", pos: [0.0, 0.0, 14.0], size: [42.0, 62.0], color: "#3A2D23", gridStep: 3.2, material: "stone", roughness: 0.86)
game.tree(s, "side_t1", pos: [-10.0, 0.0, 12.0], scale: 1.35, color: "#15803D")
game.tree(s, "side_t2", pos: [10.5, 0.0, 14.0], scale: 1.45, color: "#166534")
s.box("catapult_base", pos: [0.0, 0.55, -3.0], size: [2.4, 1.1, 2.4], color: "#6B3A1E", material: "wood", roughness: 0.35)
s.cylinder("catapult_arm", pos: [muzzle[0] * 0.5, 1.4, -2.6], radius: 0.36, height: 2.3, rot: [1.57 - aimPitch, aimYaw, 0.0], color: "#1E293B", material: "metal", metallic: 0.9)
s.particles(points: phys.ballisticArc(muzzle, [vx, vy, vz], gravity: [0.0, -19.0, 0.0], steps: 14, dt: 0.065), size: 0.22, color: if st.ammo == 1: "#F97316" else: "#FDE047", glow: true)
s.attach(w)

if st.blastT > 0.0 and st.blastPts.length > 0:
  s.particles(st.blastPts, size: 0.55, color: "#F97316", glow: true)

s.overlay(
  title: "🏰 قلعة {st.castle}/5  |  النقاط: {st.score}  |  القذائف: {st.shots}",
  subtitle: st.msg,
  subtitleColor: "#FEF08A",
  banner: if st.cleared: "🏆 انهارت القلعة! اضغط ⏭️ القلعة التالية" else: null,
  stats: [["القلعة", "{st.castle} / 5", "#F97316"], ["النقاط", st.score, "#FDE047"], ["الذخيرة", if st.ammo == 0: "حديدية" else: "نارية", "#EF4444"]]
)
s.render()
''');
  return ws;
}

// ============================================================================
// 4. 3D REAL IMAGE-TEXTURED CRAFT ARENA (`quds:game` + real assets/*.bmp!)
// ============================================================================
QudsWorkspace _buildTexturedCraftArena3D() {
  final ws = QudsWorkspace(name: '3D Real Image-Textured Arena');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Real Image-Textured Arena",
  "engine": "quds:game (3D + Real Image Textures)",
  "stages": 5,
  "textures": ["assets/grass.bmp", "assets/brick.bmp", "assets/crate.bmp", "assets/wood.bmp", "assets/target.bmp"]
}''');
  // Pre-seed real binary BMP image files inside assets/ — developers can also
  // drop any .png / .jpg / .bmp image into assets/ and reference it by path!
  ws.writeAssetBytes(
      'assets/grass.bmp', generateQudsProceduralTextureBmp('grass', size: 64));
  ws.writeAssetBytes(
      'assets/brick.bmp', generateQudsProceduralTextureBmp('brick', size: 64));
  ws.writeAssetBytes(
      'assets/crate.bmp', generateQudsProceduralTextureBmp('crate', size: 64));
  ws.writeAssetBytes(
      'assets/wood.bmp', generateQudsProceduralTextureBmp('wood', size: 64));
  ws.writeAssetBytes('assets/target.bmp',
      generateQudsProceduralTextureBmp('target', size: 64));

  ws.writeFile('main.quds', r'''
# 🧱 ساحة القلعة بالصور والخامات الحقيقية 3D — عبر حزمة quds:game المستقلة!
# يمكنك استبدال أي ملف في مجلد assets/ بصورة PNG/JPG/BMP خاصة بك وتطبيقها عبر texture: "assets/..."
use quds:game as game
use quds:physics as phys
use dart:math as math

g = game.create("🧱 ساحة الخامات والصور 3D", mode: "3d", preset: "meadow", gravity: [0.0, -18.0, 0.0], damping: 0.992)
st = game.store(stage: 1, score: 0, shots: 0, seq: 0, cleared: false, msg: "اسحب للتصويب واضغط 🔥 إطلاق لهدم برج الصناديق والطوب المُكسى بالصور!")

buildArena(lv: int):
  g.world.reset()
  g.world.plane("floor", normal: [0.0, 1.0, 0.0], offset: 0.0, restitution: 0.35, friction: 0.52)
  z = 13.0 + (lv % 2) * 1.5
  for row in 0..2:
    y = 0.8 + row * 1.55
    g.world.box("brick_l_{row}", [-2.2, y, z], size: [1.5, 1.5, 1.5], mass: 1.4, tag: "brick", color: "#B94A34", texture: "assets/brick.bmp")
    g.world.box("brick_r_{row}", [2.2, y, z], size: [1.5, 1.5, 1.5], mass: 1.4, tag: "brick", color: "#B94A34", texture: "assets/brick.bmp")
  g.world.box("plank_top", [0.0, 4.75, z], size: [6.0, 0.6, 1.5], mass: 1.5, tag: "wood", color: "#A86C38", texture: "assets/wood.bmp")
  g.world.box("crate_mid", [0.0, 0.8, z], size: [1.5, 1.5, 1.5], mass: 1.1, tag: "crate", color: "#C28442", texture: "assets/crate.bmp")
  g.world.sphere("bull_orb", [0.0, 5.75, z], r: 0.72, mass: 0.9, tag: "target", color: "#EF4444", texture: "assets/target.bmp")
  st.shots = 0
  st.cleared = false

@game.once
initArena():
  buildArena(st.stage)

yaw = phys.clamp(g.ptr.x * 0.45, -0.45, 0.45)
pitch = phys.clamp(0.32 + g.ptr.y * 0.25, 0.14, 0.62)
spd = 25.0
vel = [math.sin(yaw) * math.cos(pitch) * spd, math.sin(pitch) * spd, math.cos(yaw) * math.cos(pitch) * spd]
muzzle = [math.sin(yaw) * 1.2, 1.5, -2.5]

@game.on("fire", caption: "🔥 إطلاق")
onFire():
  st.seq += 1
  st.shots += 1
  g.world.sphere("shot_{st.seq}", muzzle, r: 0.58, vel: vel, mass: 5.0, restitution: 0.45, tag: "shot", color: "#38BDF8", texture: "assets/target.bmp")
  g.sfx("explosion")

@game.on("next", caption: "⏭️ التالي")
onNext():
  st.stage = (st.stage % 5) + 1
  buildArena(st.stage)
  g.sfx("levelup")

@game.on("reset", caption: "🔄 إعادة")
onReset():
  buildArena(st.stage)
  g.sfx("powerup")

onHit(ev: Object):
  st.score += (ev.impact * 4).toInt()
  g.sfx("hit")

g.world.onHit(onHit, minImpact: 2.8)
g.world.step(g.clk.dt)

orb = g.world.body("bull_orb")
if not st.cleared and orb != null and orb.y < 1.2:
  st.cleared = true
  st.score += 500
  st.msg = "🏆 أصبت الهدف المُصوّر وهدمت القلعة! +500"
  g.sfx("success")

g.camera(pos: [yaw * 3.8, 6.2, -10.5], target: [0.0, 2.8, 12.5], fov: 58.0)
g.plane("ground_tex", pos: [0.0, 0.0, 12.0], size: [38.0, 52.0], color: "#2EA043", texture: "assets/grass.bmp", uvScale: 2.0)
g.box("cannon_base", pos: [0.0, 0.5, -3.0], size: [2.2, 1.0, 2.2], color: "#A86C38", texture: "assets/wood.bmp")
g.tree("t_left", pos: [-8.5, 0.0, 11.0], scale: 1.25)
g.tree("t_right", pos: [8.5, 0.0, 13.0], scale: 1.35)
g.particles(points: phys.ballisticArc(muzzle, vel, gravity: [0.0, -18.0, 0.0], steps: 12, dt: 0.065), size: 0.2, color: "#FDE047")
g.attach()
g.overlay(
  title: "🧱 مرحلة {st.stage}/5  |  النقاط: {st.score}  |  الطلقات: {st.shots}",
  subtitle: st.msg,
  banner: if st.cleared: "🏆 فوز! اضغط ⏭️ التالي" else: null,
  stats: [["المرحلة", "{st.stage} / 5", "#38BDF8"], ["النقاط", st.score, "#FACC15"], ["الخامات", "5 صور BMP", "#22C55E"]]
)
g.render()
''');
  return ws;
}

// ============================================================================
// 5. 2D PHYSICS HILL CLIMB — Concise quds:viz (6 Features + Game Car Prefab!)
// ============================================================================
QudsWorkspace _buildHillClimbPhysics2D() {
  final ws = QudsWorkspace(name: '2D Physics Hill Climb');
  ws.writeFile('assets/config.json', '''{
  "game": "2D Physics Hill Climb",
  "engine": "quds:viz + quds:game + quds:physics",
  "biomes": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏎️ سباق التلال الفيزيائي 2D — مختصر عبر ميزات quds:viz الست!
use quds:viz as viz
use quds:game as game
use quds:physics as phys
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(
  x: 0.0, y: 2.2, vx: 0.0, vy: 0.0, ang: 0.0, vang: 0.0,
  fuel: 100.0, score: 0, coins: 0, flips: 0, airSpin: 0.0, over: false,
  biome: 1, nextCoinX: 12.0, nextFuelX: 38.0,
  msg: "المس يمين الشاشة للانطلاق ويسارها للفرملة والشقلبة الهوائية!"
)

terrainY(wx: double, b: int) -> double:
  amp = 1.6 + b * 0.35
  return -2.2 + math.sin(wx * 0.14) * amp + math.cos(wx * 0.31) * (amp * 0.42)

@viz.on("boost", caption: "⚡ تيربو")
onBoost():
  if not st.over and st.fuel >= 15.0:
    st.vx += 10.5
    st.vy += 4.2
    st.fuel -= 12.0
    game.sfx("laser")

@viz.on("flip", caption: "🔄 شقلبة")
onFlip():
  if not st.over:
    st.vy = math.max(st.vy, 7.5)
    st.vang += 6.2
    game.sfx("jump")

@viz.on("reset", caption: "🔁 إعادة")
onReset():
  st.reset()
  game.sfx("powerup")

if not st.over:
  st.biome = phys.clamp((st.x / 95.0).floor() + 1.0, 1.0, 5.0).toInt()
  gas = ptr.down and ptr.x >= 0.0
  brake = ptr.down and ptr.x < 0.0
  gY = terrainY(st.x, st.biome)
  slope = (terrainY(st.x + 0.3, st.biome) - terrainY(st.x - 0.3, st.biome)) / 0.6

  if st.y <= gY + 0.92:
    if st.airSpin.abs() > 5.0:
      st.flips += 1
      st.score += 350
      st.msg = "🔥 شقلبة هوائية مثالية! +350"
      game.sfx("success")
    st.airSpin = 0.0
    st.ang = phys.lerp(st.ang, math.atan(slope), phys.clamp(clk.dt * 12.0, 0.0, 1.0))
    st.vang = 0.0
    st.y = gY + 0.85
    if st.vy < 0.0:
      st.vy = 0.0
    st.vx -= slope * 13.5 * clk.dt
    if gas and st.fuel > 0.0:
      st.vx = math.min(20.0, st.vx + 22.0 * clk.dt)
      st.fuel = math.max(0.0, st.fuel - 4.2 * clk.dt)
    else if brake:
      st.vx = math.max(-8.0, st.vx - 18.0 * clk.dt)
    else:
      st.vx = st.vx * 0.985
  else:
    st.vy -= 21.0 * clk.dt
    st.vang = (st.vang + (if gas: -4.2 else: (if brake: 4.6 else: 0.0)) * clk.dt) * 0.96
    st.ang += st.vang * clk.dt
    st.airSpin += st.vang * clk.dt

  st.x += st.vx * clk.dt
  st.y += st.vy * clk.dt
  st.fuel = math.max(0.0, st.fuel - 1.4 * clk.dt)
  if st.x > 0.0:
    st.score = math.max(st.score, (st.x * 4.0).toInt() + st.coins * 50 + st.flips * 350)
  if (st.x - st.nextCoinX).abs() < 1.8:
    st.coins += 1
    st.score += 80
    st.nextCoinX = st.x + 11.0 + ((clk.frame % 5) * 2.0)
    game.sfx("coin")
  else if st.nextCoinX < st.x - 10.0:
    st.nextCoinX = st.x + 12.0
  if (st.x - st.nextFuelX).abs() < 2.0:
    st.fuel = 100.0
    st.nextFuelX = st.x + 36.0
    st.msg = "⛽ تم تعبئة الوقود 100%!"
    game.sfx("powerup")
  else if st.nextFuelX < st.x - 10.0:
    st.nextFuelX = st.x + 28.0
  if st.fuel <= 0.0 and st.vx.abs() < 0.35:
    st.over = true
    st.msg = "⛽ نفد الوقود! اضغط 🔁 إعادة للبدء من جديد"
    game.sfx("gameover")

camX = st.x + 4.0
presets = ["meadow", "canyon", "ocean", "space", "arcade"]
groundCols = ["#15803D", "#D97706", "#0284C7", "#7C3AED", "#475569"]
bIdx = (st.biome - 1) % 5

sc = viz.scene(preset: presets[bIdx], bounds: [camX - 12.0, camX + 12.0, -7.5, 8.5])
sc.circle("sun", [camX + 7.5, 5.8], 1.5, fill: "#FEF08A", glow: true)
var polyPts = [[camX - 13.0, -8.5]]
for i in 0..26:
  tx = camX - 13.0 + i * 1.0
  polyPts.add([tx, terrainY(tx, st.biome)])
polyPts.add([camX + 13.0, -8.5])
sc.polygon("hills", polyPts, fill: groundCols[bIdx], stroke: "#FEF3C7", strokeWidth: 2.6)
game.coin(sc, "coin", pos: [st.nextCoinX, terrainY(st.nextCoinX, st.biome) + 1.55], scale: 1.3)
sc.rect("fuel", [st.nextFuelX, terrainY(st.nextFuelX, st.biome) + 1.0], 1.1, 1.3, radius: 0.2, fill: "#EF4444", stroke: "#FEE2E2", glow: true)
game.car(sc, "buggy", pos: [st.x, st.y + 0.15], scale: 1.15, color: "#EF4444")
sc.overlay(
  title: "🏎️ بيئة {st.biome}/5 • مسافة {math.max(0, st.x).toInt()}m • شقلبات {st.flips}",
  subtitle: st.msg,
  bar: ["⛽ الوقود", st.fuel, 100.0, "#EF4444"],
  stats: [["النقاط", st.score, "#22C55E"], ["الوقود", "{st.fuel.toInt()}%", "#EF4444"], ["الشقلبات", st.flips, "#FACC15"]]
)
sc.render()
''');
  return ws;
}

// ============================================================================
// 6. 2D PHYSICS TRICK-SHOT HOOPS — Concise quds:viz (6 Features + Attach!)
// ============================================================================
QudsWorkspace _buildTrickHoopsPhysics2D() {
  final ws = QudsWorkspace(name: '2D Physics Trick-Shot Hoops');
  ws.writeFile('assets/config.json', '''{
  "game": "2D Physics Trick-Shot Hoops",
  "engine": "quds:viz + quds:physics",
  "courts": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏀 كرة السلة الفيزيائية 2D — مختصرة بـ @viz.once / @viz.on / sc.attach / sc.overlay!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(court: 1, score: 0, streak: 0, shots: 0, flying: false, flyT: 0.0, scored: false, windX: 0.0, msg: "اسحب لتوجيه القوس الذهبي واضغط 🏀 ارمِ الكرة!")

w = phys.world("hoops_2d", gravity: [0.0, -18.5, 0.0], damping: 0.996, substeps: 6, bounds: [-9.5, 9.5, -5.8, 9.0, -2.0, 2.0])
hoopX = 5.4
hoopY = 1.6 + math.sin(clk.t * (0.8 + st.court * 0.4)) * (if st.court >= 3: 1.4 else: 0.0)
launch = [-6.2, -2.6]

setupCourt(c: int):
  w.reset()
  w.plane("floor", normal: [0.0, 1.0, 0.0], offset: -5.5, restitution: 0.78, friction: 0.25)
  w.sphere("bball", [launch[0], launch[1], 0.0], r: 0.56, mass: 1.0, restitution: 0.78, friction: 0.15, tag: "ball", color: "#F97316")
  w.box("board", [hoopX + 1.45, hoopY + 1.15, 0.0], size: [0.32, 2.8, 1.0], fixed: true, restitution: 0.75, tag: "board", color: "#F8FAFC")
  w.sphere("rim_l", [hoopX - 0.95, hoopY, 0.0], r: 0.16, fixed: true, restitution: 0.72, tag: "rim", color: "#EF4444")
  w.sphere("rim_r", [hoopX + 1.05, hoopY, 0.0], r: 0.16, fixed: true, restitution: 0.72, tag: "rim", color: "#EF4444")
  w.box("tramp", [-0.5, -5.2, 0.0], size: [3.2, 0.45, 1.0], fixed: true, restitution: 1.28, tag: "tramp", color: "#0EA5E9", glow: true)
  st.windX = if c >= 2: ((c % 2) * 2 - 1) * (1.2 + c * 0.65) else: 0.0
  st.flying = false
  st.flyT = 0.0
  st.scored = false

@viz.once
initHoops():
  setupCourt(st.court)

w.setPos("board", [hoopX + 1.45, hoopY + 1.15, 0.0])
w.setPos("rim_l", [hoopX - 0.95, hoopY, 0.0])
w.setPos("rim_r", [hoopX + 1.05, hoopY, 0.0])
w.setGravity(st.windX, -18.5, 0.0)

ang = phys.clamp(0.78 + ptr.y * 0.42, 0.35, 1.28)
spd = phys.clamp(16.5 + ptr.x * 5.5, 11.0, 23.0)
vel = [math.cos(ang) * spd, math.sin(ang) * spd, 0.0]

@viz.on("shoot", caption: "🏀 ارمِ الكرة!")
onShoot():
  if not st.flying:
    w.setPos("bball", [launch[0], launch[1], 0.0])
    w.setVel("bball", vel)
    st.flying = true
    st.flyT = 0.0
    st.scored = false
    st.shots += 1
    audio.sfx("launch")

@viz.on("next", caption: "⏭️ الملعب التالي")
onNext():
  st.court = (st.court % 5) + 1
  setupCourt(st.court)
  audio.sfx("levelup")

@viz.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  setupCourt(1)
  audio.sfx("powerup")

onBounce(ev: Object):
  if ev.tagA == "tramp" or ev.tagB == "tramp":
    audio.sfx("jump")
  else:
    audio.tone(320.0, ms: 35, wave: "triangle", volume: 0.45)

if st.flying:
  st.flyT += clk.dt
  w.onHit(onBounce, minImpact: 1.2)
  w.step(clk.dt)
  b = w.body("bball")
  if b != null and not st.scored and (b.x - hoopX).abs() < 0.82 and (b.y - (hoopY - 0.35)).abs() < 0.62 and b.vy < 0.0:
    st.scored = true
    st.streak += 1
    pts = 150 + st.streak * 50
    st.score += pts
    st.msg = "🔥 سلة مثالية SWISH! +{pts} (سلسلة x{st.streak})"
    audio.sfx("success")
    if st.streak % 3 == 0:
      st.court = (st.court % 5) + 1
      setupCourt(st.court)
  if st.flyT > 3.6 or (b != null and b.speed < 0.45 and st.flyT > 0.8):
    if not st.scored:
      st.streak = 0
      st.msg = "حاول مجدداً — راقب الرياح أو ارتد على المنصة الزرقاء!"
    st.flying = false
    w.setPos("bball", [launch[0], launch[1], 0.0])
    w.setVel("bball", [0.0, 0.0, 0.0])

sc = viz.scene(preset: "court", bounds: [-9.5, 9.5, -6.2, 8.2])
sc.rect("floor", [0.0, -5.85], 19.0, 0.7, fill: "#78350F", stroke: "#F59E0B")
sc.rect("pole", [hoopX + 1.85, -1.6], 0.32, 7.6, fill: "#475569")
sc.segment("net_l", [hoopX - 0.9, hoopY], [hoopX - 0.55, hoopY - 1.35], color: "#E2E8F0", strokeWidth: 1.8)
sc.segment("net_r", [hoopX + 1.0, hoopY], [hoopX + 0.65, hoopY - 1.35], color: "#E2E8F0", strokeWidth: 1.8)
sc.segment("rim_bar", [hoopX - 0.95, hoopY], [hoopX + 1.05, hoopY], color: "#EF4444", strokeWidth: 4.5)
if not st.flying:
  arc = phys.ballisticArc([launch[0], launch[1], 0.0], vel, gravity: [st.windX, -18.5, 0.0], steps: 14, dt: 0.08)
  for ai in 1..<arc.length:
    sc.circle("arc_{ai}", [arc[ai][0], arc[ai][1]], 0.14, fill: "#FDE047", glow: true)
sc.attach(w, glowTags: ["tramp"])
windTxt = if st.windX.abs() < 0.2: "هادئة" else: (if st.windX > 0.0: "➡️ +{st.windX.toStringAsFixed(1)}" else: "⬅️ {st.windX.toStringAsFixed(1)}")
sc.overlay(
  title: "🏀 ملعب {st.court}/5  |  النقاط: {st.score}  |  سلسلة: x{st.streak}  |  الرياح: {windTxt}",
  subtitle: st.msg,
  stats: [["النقاط", st.score, "#F59E0B"], ["السلسلة", "x{st.streak}", "#22C55E"], ["الرياح", windTxt, "#38BDF8"]]
)
sc.render()
''');
  return ws;
}

// ============================================================================
// 7. 2D REAL IMAGE SPRITES & TILES QUEST (`quds:game` 2D Mode in ~70 lines!)
// ============================================================================
QudsWorkspace _buildSpriteQuest2D() {
  final ws = QudsWorkspace(name: '2D Image Sprites & Tiles Quest');
  ws.writeFile('assets/config.json', '''{
  "game": "2D Image Sprites & Tiles Quest",
  "engine": "quds:game (2D Sprites + Textured Tiles)",
  "stages": 5,
  "sprites": ["assets/hero.bmp", "assets/coin.bmp", "assets/brick.bmp", "assets/crate.bmp", "assets/grass.bmp"]
}''');
  ws.writeAssetBytes(
      'assets/hero.bmp', generateQudsProceduralTextureBmp('hero', size: 48));
  ws.writeAssetBytes(
      'assets/coin.bmp', generateQudsProceduralTextureBmp('coin', size: 48));
  ws.writeAssetBytes(
      'assets/brick.bmp', generateQudsProceduralTextureBmp('brick', size: 48));
  ws.writeAssetBytes(
      'assets/crate.bmp', generateQudsProceduralTextureBmp('crate', size: 48));
  ws.writeAssetBytes(
      'assets/grass.bmp', generateQudsProceduralTextureBmp('grass', size: 48));

  ws.writeFile('main.quds', r'''
# 🖼️ مغامرة الصور والسبرايت 2D — عبر quds:game مع صور assets/*.bmp حقيقية!
use quds:game as game
use quds:physics as phys
use dart:math as math

st = game.store(
  stage: 1, score: 0, coins: 0, facing: 1.0, jumps: 2,
  got: [false, false, false, false, false, false],
  msg: "المس يميناً/يساراً لتحريك البطل المُصوّر واضغط ⬆️ قفز لجمع العملات!"
)

g = game.create("🖼️ مغامرة السبرايت 2D", mode: "2d", preset: "meadow", gravity: [0.0, -24.0, 0.0], bounds: [-11.0, 11.0, -6.5, 7.5])
coinPts = [[-5.5, -1.2], [-1.0, 0.8], [3.5, 2.4], [7.2, 0.6], [0.5, -3.5], [6.5, -3.5]]

setupLevel(lv: int):
  g.world.reset()
  g.world.box("ground", [0.0, -5.4, 0.0], size: [22.0, 1.8, 1.0], fixed: true, tag: "ground", color: "#2EA043", texture: "assets/grass.bmp")
  g.world.box("plat1", [-5.5, -2.5, 0.0], size: [4.2, 0.9, 1.0], fixed: true, tag: "brick", color: "#B94A34", texture: "assets/brick.bmp")
  g.world.box("plat2", [-0.8, -0.5, 0.0], size: [4.0, 0.9, 1.0], fixed: true, tag: "brick", color: "#B94A34", texture: "assets/brick.bmp")
  g.world.box("plat3", [4.2, 1.2, 0.0], size: [4.4, 0.9, 1.0], fixed: true, tag: "crate", color: "#C28442", texture: "assets/crate.bmp")
  g.world.box("crate_b", [7.2, -1.0, 0.0], size: [2.2, 0.9, 1.0], fixed: true, tag: "crate", color: "#C28442", texture: "assets/crate.bmp")
  g.world.box("hero", [-8.2, -3.2, 0.0], size: [1.1, 1.35, 1.0], mass: 1.0, restitution: 0.05, friction: 0.1, tag: "hero", color: "#EF4444")
  st.got = [false, false, false, false, false, false]

@game.once
initQuest():
  setupLevel(st.stage)

var h = g.world.body("hero")
var vx = 0.0
if h != null:
  if h.grounded or h.vy.abs() < 0.08:
    st.jumps = 2
  if g.ptr.down:
    dir = if g.ptr.x > h.x + 0.4: 1.0 else: (if g.ptr.x < h.x - 0.4: -1.0 else: 0.0)
    if dir != 0.0:
      st.facing = dir
      vx = dir * (7.5 + st.stage * 0.4)
  g.world.setVelocity("hero", [vx, h.vy, 0.0])

@game.on("jump", caption: "⬆️ قفز")
onJump():
  hb = g.world.body("hero")
  if hb != null and st.jumps > 0:
    g.world.setVelocity("hero", [vx, 12.8, 0.0])
    st.jumps -= 1
    g.sfx("jump")

@game.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  setupLevel(1)
  g.sfx("powerup")

g.world.step(g.clk.dt)
h = g.world.body("hero")
hx = if h != null: phys.clamp(h.x, -10.2, 10.2) else: -8.0
hy = if h != null: h.y else: -3.2
if h != null and (h.x != hx or hy < -6.5):
  g.world.setPos("hero", [hx, if hy < -6.5: -2.0 else: hy, 0.0])

var rem = 0
for i in 0..<coinPts.length:
  if not st.got[i]:
    cp = coinPts[i]
    if (hx - cp[0]).abs() < 1.15 and (hy - cp[1]).abs() < 1.25:
      st.got[i] = true
      st.coins += 1
      st.score += 120
      g.sfx("coin")
    else:
      rem += 1
      g.sprite("coin_{i}", [cp[0], cp[1] + math.sin(g.clk.t * 4.2 + i) * 0.18], 1.15, 1.15, image: "assets/coin.bmp", radius: 0.55)

if rem == 0:
  st.stage = (st.stage % 5) + 1
  st.score += 400
  st.msg = "🏆 جمعت كل العملات! +400 — انتقال للمرحلة {st.stage}/5"
  setupLevel(st.stage)
  g.sfx("success")

g.attach(excludeIds: ["hero"])
g.sprite("hero_spr", [hx, hy], 1.45, 1.65, image: "assets/hero.bmp", flipX: st.facing < 0.0, radius: 0.18)
g.overlay(
  title: "🖼️ مرحلة {st.stage}/5  |  النقاط: {st.score}  |  العملات: {st.coins}",
  subtitle: st.msg,
  stats: [["المرحلة", "{st.stage} / 5", "#A855F7"], ["العملات", st.coins, "#FACC15"], ["النقاط", st.score, "#22C55E"]]
)
g.render()
''');
  return ws;
}
