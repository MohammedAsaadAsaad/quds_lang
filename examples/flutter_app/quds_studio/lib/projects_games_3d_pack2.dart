/// 5 Additional Flagship Real-Time 3D Physics Games written 100% in interpreted
/// Quds (`.quds`) powered by `quds:engine3d`, `quds:physics` (including
/// `world.sphereCast` & `world.allStopped`), and `quds:audio`:
///
/// 1. `game_3d_pro_billiards` — 🎱 بلياردو 8-Ball ثلاثي الأبعاد 3D
/// 2. `game_3d_bowling_pro`   — 🎳 البولينغ الاحترافي ثلاثي الأبعاد 3D
/// 3. `game_3d_pinball_cyber` — 🪩 بنبول النيون ثلاثي الأبعاد 3D
/// 4. `game_3d_canyon_golf`   — ⛳ غولف الوادي ثلاثي الأبعاد 3D
/// 5. `game_3d_arena_sumo`    — 🤖 مصارعة الكرات الفيزيائية 3D
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

/// 5 new True-3D physics games added to `GameGenre.games3d` (bringing 3D to 10!).
List<StudioProjectTemplate> get flagship3dPack2Templates => [
      StudioProjectTemplate(
        id: 'game_3d_pro_billiards',
        nameAr: '🎱 بلياردو 8-Ball ثلاثي الأبعاد 3D',
        nameEn: '🎱 Pro 8-Ball Billiards 3D',
        subtitleAr:
            'فيزياء quds:physics + شعاع تصويب Ghost-Ball + عصا 3D متحركة + كاميرا خلف الكرة أو علوية',
        subtitleEn:
            'quds:physics elastic collisions, Ghost-Ball sphereCast aim preview, animated 3D cue & dual cameras',
        icon: Icons.sports_baseball_rounded,
        accentColor: const Color(0xFF10B981),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildProBilliards3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_bowling_pro',
        nameAr: '🎳 البولينغ الاحترافي ثلاثي الأبعاد 3D',
        nameEn: '🎳 Pro 3D Physics Bowling',
        subtitleAr:
            '10 قوارير فيزيائية متفاعلة بـ quds:physics · وجّه الكرة وأضف الدوران الجانبي لتحقيق Strike!',
        subtitleEn:
            '10 rigid-body 3D bowling pins with chain-reaction physics, curve spin & 5 tournament frames',
        icon: Icons.sports_rounded,
        accentColor: const Color(0xFFF59E0B),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildBowlingPro3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_pinball_cyber',
        nameAr: '🪩 بنبول النيون ثلاثي الأبعاد 3D',
        nameEn: '🪩 Cyber Neon 3D Pinball',
        subtitleAr:
            'طاولة مائلة بفيزياء quds:physics · مضارب متحركة، مصدّات متوهجة ارتدادية ومضاعف نقاط',
        subtitleEn:
            'Inclined 3D physics pinball table with active flippers, bouncy neon pop-bumpers & combos',
        icon: Icons.blur_circular_rounded,
        accentColor: const Color(0xFFEC4899),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildPinballCyber3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_canyon_golf',
        nameAr: '⛳ غولف الوادي ثلاثي الأبعاد 3D',
        nameEn: '⛳ Canyon Sky Golf 3D',
        subtitleAr:
            'ملاعب معلّقة فوق الوادي بفيزياء quds:physics · حواجز متحركة، راية خفّاقة ومسار تصويب 3D',
        subtitleEn:
            '5 scenic 3D sky-canyon golf holes with quds:physics bounces, moving gates & aiming guides',
        icon: Icons.golf_course_rounded,
        accentColor: const Color(0xFF22C55E),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildCanyonGolf3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_arena_sumo',
        nameAr: '🤖 مصارعة الكرات الفيزيائية 3D',
        nameEn: '🤖 3D Physics Sumo Arena',
        subtitleAr:
            'ساحة عائمة بفيزياء التصادم الزخمي quds:physics · ادفع الخصوم خارج الحلبة مع اندفاع تيربو!',
        subtitleEn:
            'Floating neon 3D sumo ring · Ram AI physics orbs off the edge with turbo dash & momentum',
        icon: Icons.shield_rounded,
        accentColor: const Color(0xFF38BDF8),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildArenaSumo3D,
      ),
    ];

// ============================================================================
// 1. PRO 8-BALL BILLIARDS 3D — quds:engine3d + quds:physics + sphereCast
// ============================================================================
QudsWorkspace _buildProBilliards3D() {
  final ws = QudsWorkspace(name: 'Pro 8-Ball Billiards 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro 8-Ball Billiards 3D",
  "engine": "quds:engine3d + quds:physics",
  "stages": 5,
  "pockets": 6
}''');
  ws.writeFile('main.quds', r'''
# 🎱 بلياردو 8-Ball ثلاثي الأبعاد 3D (Pro 8-Ball Billiards 3D)
# فيزياء quds:physics حقيقية + شعاع تصويب Ghost-Ball + عصا خشبية 3D متحركة
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()

st = e3d.store(
  stage: 1,
  score: 0,
  shots: 0,
  combo: 0,
  aimAng: 0.0,
  powerPct: 72.0,
  camMode: 0,
  strikeAnim: 0.0,
  shake: 0.0,
  wasDown: false,
  startPtrY: 0.0,
  lastPtrX: 0.0,
  lastPtrY: 0.0,
  sparkPts: [],
  sparkT: 0.0,
  msg: "اسحب يمين/يسار للتصويب وللأسفل لشحن القوة ثم أفلت أو اضغط 🎱!",
  init: false
)

# Table interior bounds: X in [-4.5, 4.5], Z in [-8.2, 8.2], Ball radius = 0.36
halfW = 4.5
halfL = 8.2
ballR = 0.36
ballY = 0.36

pockets = [
  [-4.45, -8.15], [4.45, -8.15],
  [-4.62, 0.0],   [4.62, 0.0],
  [-4.45, 8.15],  [4.45, 8.15]
]

ballColors = [
  "#FACC15", "#2563EB", "#EF4444", "#7C3AED",
  "#F97316", "#16A34A", "#111827"
]

world = phys.world(
  "billiards3d",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.984,
  substeps: 8,
  bounds: [-halfW, halfW, 0.0, 2.5, -halfL, halfL]
)

setupRack(tbl: int):
  world.reset()
  world.sphere("cue", [0.0, ballY, -4.4], radius: ballR, mass: 1.0, restitution: 0.94, friction: 0.04, tag: "cue", color: "#F8FAFC")
  coords = if tbl == 1: [
    [0.0, 2.2], [-0.40, 2.92], [0.40, 2.92],
    [-0.80, 3.64], [0.0, 3.64], [0.80, 3.64], [0.0, 4.36]
  ] else if tbl == 2: [
    [0.0, 1.8], [-0.55, 2.55], [0.55, 2.55],
    [-1.10, 3.30], [0.0, 3.30], [1.10, 3.30], [0.0, 4.20]
  ] else if tbl == 3: [
    [-3.1, 6.4], [3.1, 6.4], [-3.2, 0.3], [3.2, 0.3],
    [0.0, 3.2], [-1.5, 4.6], [1.5, 4.6]
  ] else if tbl == 4: [
    [-1.8, 2.4], [-1.0, 2.4], [1.0, 2.4], [1.8, 2.4],
    [0.0, 3.6], [-0.9, 5.2], [0.9, 5.2]
  ] else: [
    [0.0, 1.5], [-0.85, 2.25], [0.85, 2.25],
    [-1.65, 3.6], [0.0, 3.2], [1.65, 3.6], [0.0, 5.2]
  ]
  for i in 0..<coords.length:
    bid = if i == 4: "b8" else: "b{i}"
    tag = if i == 4: "eight" else: "obj"
    col = if i == 4: "#111827" else: ballColors[i]
    world.sphere(bid, [coords[i][0], ballY, coords[i][1]], radius: ballR, mass: 1.0, restitution: 0.94, friction: 0.04, tag: tag, color: col)

if not st.init:
  setupRack(st.stage)
  st.init = true

shootPressed = e3d.pressed("shoot", caption: "🎱 اضرب الكرة")
powPressed = e3d.pressed("power", caption: "⚡ تبديل القوة")
camPressed = e3d.pressed("cam", caption: "📷 تبديل الكاميرا")
nextPressed = e3d.pressed("next", caption: "⏭️ الطاولة التالية")
resetPressed = e3d.pressed("reset", caption: "🔄 إعادة")

if resetPressed:
  st.stage = 1
  st.score = 0
  st.shots = 0
  st.combo = 0
  st.aimAng = 0.0
  st.powerPct = 72.0
  setupRack(1)
  st.msg = "طاولة جديدة! صوّب الكرة البيضاء واسحق المثلث"
  audio.sfx("powerup")

if nextPressed:
  st.stage = if st.stage >= 5: 1 else: st.stage + 1
  st.shots = 0
  st.combo = 0
  st.aimAng = 0.0
  setupRack(st.stage)
  st.msg = "الطاولة {st.stage}/5 جاهزة — حظاً موفقاً!"
  audio.sfx("levelup")

if camPressed:
  st.camMode = (st.camMode + 1) % 2
  st.msg = if st.camMode == 0: "📷 كاميرا احترافية خلف العصا" else: "📷 كاميرا تكتيكية علوية"
  audio.sfx("click")

if powPressed:
  st.powerPct = if st.powerPct < 55.0: 72.0 else: (if st.powerPct < 88.0: 100.0 else: 40.0)
  audio.sfx("click")

stopped = world.allStopped(threshold: 0.16, sleep: true)
var fireNow = shootPressed

# Smooth drag-to-aim & pull-down-to-shoot on the 3D table!
if stopped:
  if ptr.down:
    if st.wasDown:
      dxP = ptr.x - st.lastPtrX
      dyP = ptr.y - st.lastPtrY
      st.aimAng = st.aimAng + dxP * 2.55
      st.powerPct = phys.clamp(st.powerPct - dyP * 75.0, 22.0, 100.0)
    else:
      st.startPtrY = ptr.y
    st.wasDown = true
    st.lastPtrX = ptr.x
    st.lastPtrY = ptr.y
  else if st.wasDown:
    st.wasDown = false
    if st.startPtrY - st.lastPtrY > 0.28:
      fireNow = true

if fireNow and stopped:
  cueNow = world.body("cue")
  if cueNow != null:
    spd = 7.5 + (st.powerPct / 100.0) * 16.5
    world.setVel("cue", [math.sin(st.aimAng) * spd, 0.0, math.cos(st.aimAng) * spd])
    st.shots = st.shots + 1
    st.strikeAnim = 0.24
    st.shake = (st.powerPct / 100.0) * 0.42
    st.msg = "💥 ضربة بقوة {st.powerPct.round()}%!"
    audio.tone(240.0 + st.powerPct * 2.4, ms: 55, wave: "triangle", volume: 0.55)

if st.strikeAnim > 0.0:
  st.strikeAnim = math.max(0.0, st.strikeAnim - clk.dt)
if st.shake > 0.0:
  st.shake = math.max(0.0, st.shake - clk.dt * 2.4)

events = world.step(clk.dt)
for ev in events:
  if ev.impact > 0.7:
    if ev.tagB == "cushion":
      audio.tone(160.0, ms: 32, wave: "sine", volume: 0.3)
    else:
      audio.tone(520.0 + phys.clamp(ev.impact * 28.0, 0.0, 320.0), ms: 28, wave: "triangle", volume: 0.42)
      if ev.impact > 5.0:
        st.shake = math.max(st.shake, phys.clamp(ev.impact * 0.045, 0.15, 0.65))
      st.sparkPts = [
        [ev.x, ballY + 0.15, ev.z],
        [ev.x + 0.18, ballY + 0.35, ev.z + 0.12],
        [ev.x - 0.16, ballY + 0.32, ev.z - 0.14]
      ]
      st.sparkT = 0.22

if st.sparkT > 0.0:
  st.sparkT = math.max(0.0, st.sparkT - clk.dt)

allB = world.bodies()
var remainingObjs = 0
var cueScratched = false

for b in allB:
  if b.y != ballY:
    world.setPos(b.id, [b.x, ballY, b.z])
  var inPocket = false
  for pk in pockets:
    pdx = b.x - pk[0]
    pdz = b.z - pk[1]
    if pdx * pdx + pdz * pdz < 0.72 * 0.72:
      inPocket = true
      st.sparkPts = [
        [pk[0], 0.45, pk[1]],
        [pk[0] + 0.28, 0.78, pk[1] - 0.2],
        [pk[0] - 0.28, 0.72, pk[1] + 0.2],
        [pk[0], 0.95, pk[1]]
      ]
      st.sparkT = 0.45
  if inPocket:
    if b.id == "cue":
      cueScratched = true
    else:
      world.remove(b.id)
      st.combo = st.combo + 1
      pts = if b.tag == "eight": 300 else: (120 + st.combo * 35)
      st.score = st.score + pts
      st.shake = math.max(st.shake, 0.28)
      st.msg = "✨ كرة في الجيب! +{pts} (سلسلة x{st.combo})"
      audio.sfx("coin")
  else if b.id != "cue":
    remainingObjs = remainingObjs + 1

if cueScratched:
  world.setPos("cue", [0.0, ballY, -4.4])
  world.setVel("cue", [0.0, 0.0, 0.0])
  st.combo = 0
  st.score = math.max(0, st.score - 50)
  st.shake = 0.45
  st.msg = "⚠️ سقطت الكرة البيضاء! أُعيدت لنقطة البداية (-50)"
  audio.sfx("hit")

if remainingObjs == 0:
  st.score = st.score + 500
  st.stage = if st.stage >= 5: 1 else: st.stage + 1
  st.shots = 0
  setupRack(st.stage)
  st.msg = "🏆 مسحت الطاولة بالكامل! +500 — انتقال للطاولة {st.stage}/5"
  audio.sfx("success")

# ============================================================================
# RENDER 3D CHAMPIONSHIP BILLIARDS HALL
# ============================================================================
cue = world.body("cue")
cx = if cue != null: cue.x else: 0.0
cz = if cue != null: cue.z else: -4.4
dirX = math.sin(st.aimAng)
dirZ = math.cos(st.aimAng)

scene = e3d.scene(
  title: "🎱 بلياردو 8-Ball ثلاثي الأبعاد — طاولة {st.stage}/5",
  sky: ["#060913", "#0F172A", "#1E293B"],
  fogColor: "#0F172A",
  fogNear: 26.0,
  fogFar: 90.0,
  ambient: 0.56,
  sun: [0.22, 0.92, -0.32],
  sunColor: "#FFFBEB"
)
if st.shake > 0.01:
  scene.shake(st.shake)

# Dual 3D Cameras: Behind-the-Cue Pro Cam vs Elevated Tactical Overview
if st.camMode == 0:
  camDist = 7.4
  camX = phys.clamp(cx - dirX * camDist, -9.5, 9.5)
  camZ = phys.clamp(cz - dirZ * camDist, -14.5, 14.5)
  scene.camera(pos: [camX, 5.2, camZ], target: [cx + dirX * 3.8, 0.35, cz + dirZ * 3.8], fov: 56.0)
else:
  scene.camera(pos: [0.0, 16.5, -10.8], target: [0.0, 0.2, 0.4], fov: 54.0)

# Championship overhead dual warm + cool lights
scene.light(pos: [0.0, 9.5, -3.5], color: "#FEF3C7", intensity: 1.55, radius: 26.0)
scene.light(pos: [0.0, 9.5, 3.5], color: "#E0F2FE", intensity: 1.45, radius: 26.0)

# Hall floor & plush emerald tournament felt (elevation-layered so lower grid never bleeds!)
scene.plane("hall_floor", pos: [0.0, -0.55, 0.0], size: [38.0, 44.0], color: "#0B1120", gridColor: "#1E293B", gridStep: 3.0, material: "stone", roughness: 0.78)
scene.plane("felt_surface", pos: [0.0, 0.0, 0.0], size: [9.0, 16.4], color: "#0C6F47", gridStep: 1.8, material: "felt", roughness: 0.88)

# Baulk line & head spot
scene.box("baulk_line", pos: [0.0, 0.02, -4.4], size: [8.8, 0.02, 0.05], color: "#A7F3D0", emissive: 0.22, castShadow: false, material: "matte")
scene.cylinder("foot_spot", pos: [0.0, 0.02, 2.2], radius: 0.14, height: 0.02, color: "#FDE047", emissive: 0.35, castShadow: false, material: "matte")

# Varnished Mahogany Wooden Rails & Inner Emerald Rubber Cushions
scene.box("rail_l", pos: [-4.95, 0.34, 0.0], size: [0.90, 0.72, 18.0], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
scene.box("rail_r", pos: [4.95, 0.34, 0.0], size: [0.90, 0.72, 18.0], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
scene.box("rail_b", pos: [0.0, 0.34, -8.65], size: [10.8, 0.72, 0.90], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
scene.box("rail_t", pos: [0.0, 0.34, 8.65], size: [10.8, 0.72, 0.90], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)

# Cushion inner lips (plush emerald felt rubber)
scene.box("cush_l", pos: [-4.58, 0.28, 0.0], size: [0.16, 0.40, 14.8], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_r", pos: [4.58, 0.28, 0.0], size: [0.16, 0.40, 14.8], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_b", pos: [0.0, 0.28, -8.28], size: [7.6, 0.40, 0.16], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_t", pos: [0.0, 0.28, 8.28], size: [7.6, 0.40, 0.16], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)

# Brass diamond sights inlaid along the wooden rails
for d in -2..2:
  dz = d * 3.1
  scene.box("sight_l_{d}", pos: [-4.95, 0.72, dz], size: [0.12, 0.04, 0.18], color: "#EAB308", emissive: 0.18, castShadow: false, material: "metal", metallic: 0.9, roughness: 0.18)
  scene.box("sight_r_{d}", pos: [4.95, 0.72, dz], size: [0.12, 0.04, 0.18], color: "#EAB308", emissive: 0.18, castShadow: false, material: "metal", metallic: 0.9, roughness: 0.18)

# 6 Recessed Pockets with Flat Golden Brass Rings
for pi in 0..<pockets.length:
  pk = pockets[pi]
  scene.cylinder("pk_hole_{pi}", pos: [pk[0], 0.03, pk[1]], radius: 0.60, height: 0.06, color: "#020617", castShadow: false, material: "matte")
  scene.ring("pk_rim_{pi}", pos: [pk[0], 0.08, pk[1]], rot: [1.5708, 0.0, 0.0], radius: 0.64, thickness: 0.09, color: "#D97706", emissive: 0.18, material: "metal", metallic: 0.88, roughness: 0.20)

# Sync all live glossy physics balls (Cue + Colored Object Balls + 8-Ball)
scene.syncPhysics(world, glowTags: ["cue"], material: "glossy", roughness: 0.10)

# Ghost-Ball SphereCast Aiming Guide + Animated 3D Wooden Cue Stick when ready!
if stopped or st.strikeAnim > 0.0:
  cast = world.sphereCast([cx, ballY, cz], [dirX, 0.0, dirZ], ballR, maxDist: 22.0, excludeId: "cue")
  if stopped:
    # Laser aim dots from cue ball to Ghost-Ball impact point
    steps = 10
    for s in 1..steps:
      f = s / steps
      px = cx + (cast.x - cx) * f
      pz = cz + (cast.z - cz) * f
      scene.particle(pos: [px, ballY + 0.05, pz], size: 0.11, color: "#FDE047", glow: true)
    # Flat Ghost-Ball Contact Ring on the felt
    scene.ring("ghost_ball", pos: [cast.x, 0.06, cast.z], rot: [1.5708, 0.0, 0.0], radius: ballR, thickness: 0.06, color: "#38BDF8", emissive: 0.85, material: "neon")
    # Predicted Target Ball trajectory (or cushion bank reflection!)
    guideCol = if cast.kind == "body": "#34D399" else: "#F472B6"
    for t in 1..5:
      td = t * 0.68
      scene.particle(pos: [cast.x + cast.targetDx * td, ballY + 0.05, cast.z + cast.targetDz * td], size: 0.10, color: guideCol, glow: true)

  # Animated 3D Polished Maple Cue Stick (pulls back with power, snaps forward on strike!)
  pull = if st.strikeAnim > 0.0: (0.15 - st.strikeAnim * 4.5) else: (0.55 + (st.powerPct / 100.0) * 1.45)
  cueLen = 6.2
  cueMid = pull + cueLen * 0.5
  scene.cylinder(
    "cue_stick",
    pos: [cx - dirX * cueMid, ballY + 0.32, cz - dirZ * cueMid],
    rot: [-1.47, st.aimAng, 0.0],
    radius: 0.075,
    height: cueLen,
    color: "#C68642",
    accent: "#6F3818",
    material: "wood",
    roughness: 0.24
  )
  # Blue chalk tip right at the front of the cue stick
  tipDist = pull + 0.08
  scene.sphere(
    "cue_tip",
    pos: [cx - dirX * tipDist, ballY + 0.05, cz - dirZ * tipDist],
    radius: 0.08,
    color: "#38BDF8",
    emissive: 0.45,
    castShadow: false,
    material: "matte"
  )

# Impact & pocket celebration sparks
if st.sparkT > 0.0 and st.sparkPts.length > 0:
  scene.particles(st.sparkPts, size: 0.24, color: "#FDE047", glow: true)

# Crisp HUD & Telemetry
scene.hud("🎱 طاولة {st.stage}/5  |  النقاط: {st.score}  |  المتبقية: {remainingObjs}", x: 0.5, y: 0.04, size: 13.5, color: "#F8FAFC", bg: "#0F172ACC")
scene.hud(st.msg, x: 0.5, y: 0.11, size: 11.5, color: "#A7F3D0", bg: "#020617AA")
scene.hudBar("⚡ القوة", st.powerPct, 100.0, x: 0.04, y: 0.18, width: 0.34, color: "#F59E0B")
scene.readout("النقاط", st.score, color: "#10B981")
scene.readout("الضربات", st.shots, color: "#38BDF8")
scene.readout("الكرات المتبقية", remainingObjs, color: "#FACC15")
scene.render()
''');
  return ws;
}

// ============================================================================
// 2. PRO 3D PHYSICS BOWLING — 10 Rigid-Body Pins + Spin Curve + Strike FX
// ============================================================================
QudsWorkspace _buildBowlingPro3D() {
  final ws = QudsWorkspace(name: 'Pro 3D Physics Bowling');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro 3D Physics Bowling",
  "engine": "quds:engine3d + quds:physics",
  "pins": 10,
  "frames": 5
}''');
  ws.writeFile('main.quds', r'''
# 🎳 البولينغ الاحترافي ثلاثي الأبعاد 3D (Pro 3D Physics Bowling)
# 10 قوارير فيزيائية حقيقية بـ quds:physics مع دوران جانبي وتفاعل تصادمي متسلسل
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
throwBtn = e3d.button("throw", caption: "🎳 ارمِ الكرة!")
spinBtn = e3d.button("spin", caption: "🌀 تبديل الدوران")
resetBtn = e3d.button("reset", caption: "🔄 جولة جديدة")

var lastThrow = e3d.state("lastThrow", 0)
var lastSpin = e3d.state("lastSpin", 0)
var lastReset = e3d.state("lastReset", 0)
var frameNum = e3d.state("frameNum", 1)
var score = e3d.state("score", 0)
var strikes = e3d.state("strikes", 0)
var aimX = e3d.state("aimX", 0.0)
var curveSpin = e3d.state("curveSpin", 0.0)
var phase = e3d.state("phase", "aim")
var rollTimer = e3d.state("rollTimer", 0.0)
var burstPts = e3d.state("burstPts", [])
var burstT = e3d.state("burstT", 0.0)
var msg = e3d.state("msg", "حرّك بإصبعك لتحديد المسار ثم اضغط 🎳 ارمِ الكرة!")
var initDone = e3d.state("init", false)

world = phys.world(
  "bowling3d",
  gravity: [0.0, -14.0, 0.0],
  damping: 0.996,
  substeps: 6,
  bounds: [-4.6, 4.6, 0.0, 12.0, -2.5, 27.5]
)

setupAlley():
  world.reset()
  world.plane("lane", normal: [0.0, 1.0, 0.0], offset: 0.0, restitution: 0.25, friction: 0.08)
  # Bowling ball (heavy glossy sphere!)
  world.sphere("ball", [aimX, 0.48, 0.0], radius: 0.48, mass: 5.8, restitution: 0.55, friction: 0.06, tag: "ball", color: "#EC4899")
  # 10 pins in classic 1-2-3-4 triangle at Z = 18.5..21.5
  var idx = 0
  for row in 0..<4:
    rz = 18.5 + row * 0.92
    for col in 0..row:
      rx = (col - row * 0.5) * 0.98
      world.box("pin_{idx}", [rx, 0.72, rz], size: [0.42, 1.44, 0.42], mass: 0.85, restitution: 0.62, friction: 0.28, tag: "pin", color: "#F8FAFC")
      idx = idx + 1

if not initDone:
  setupAlley()
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  frameNum = 1
  score = 0
  strikes = 0
  aimX = 0.0
  phase = "aim"
  rollTimer = 0.0
  setupAlley()
  msg = "مباراة بولينغ جديدة — استهدف القارورة الأولى!"
  audio.sfx("powerup")

if spinBtn > lastSpin:
  lastSpin = spinBtn
  if curveSpin < -0.5:
    curveSpin = 0.0
    msg = "➡️ رمية مستقيمة بدون دوران"
  else if curveSpin < 0.5:
    curveSpin = 4.2
    msg = "↪️ دوران يميني Hook Spin"
  else:
    curveSpin = -4.2
    msg = "↩️ دوران يساري Hook Spin"
  audio.sfx("click")

if phase == "aim":
  targetX = phys.clamp(ptr.x * 2.5, -2.2, 2.2)
  aimX = phys.lerp(aimX, targetX, phys.clamp(clk.dt * 10.0, 0.0, 1.0))
  world.setPos("ball", [aimX, 0.48, 0.0])
  world.setVel("ball", [0.0, 0.0, 0.0])

if throwBtn > lastThrow:
  lastThrow = throwBtn
  if phase == "aim":
    phase = "rolling"
    rollTimer = 0.0
    world.setVel("ball", [-curveSpin * 0.35, 0.0, 21.5])
    msg = "🎳 انطلقت الكرة نحو القوارير!"
    audio.sfx("launch")

if phase == "rolling":
  rollTimer = rollTimer + clk.dt
  bNow = world.body("ball")
  if bNow != null and bNow.z < 19.0:
    world.applyForce("ball", [curveSpin * 2.4, 0.0, 0.0])
  evs = world.step(clk.dt)
  for ev in evs:
    if ev.tagA == "ball" and ev.tagB == "pin" or ev.tagA == "pin" and ev.tagB == "ball":
      audio.tone(420.0, ms: 45, wave: "triangle", volume: 0.55)
      burstPts = [
        [ev.x, 1.1, ev.z],
        [ev.x + 0.5, 1.8, ev.z + 0.4],
        [ev.x - 0.5, 1.7, ev.z - 0.3],
        [ev.x, 2.2, ev.z + 0.6]
      ]
      burstT = 0.45

  if rollTimer > 2.55:
    # Count knocked pins (moved > 0.45 from original row or tilted/displaced!)
    var knocked = 0
    var idx = 0
    for row in 0..<4:
      rz = 18.5 + row * 0.92
      for col in 0..row:
        rx = (col - row * 0.5) * 0.98
        pb = world.body("pin_{idx}")
        if pb != null:
          d2 = (pb.x - rx) * (pb.x - rx) + (pb.z - rz) * (pb.z - rz)
          if d2 > 0.28 or pb.speed > 1.2:
            knocked = knocked + 1
        idx = idx + 1
    if knocked >= 10:
      strikes = strikes + 1
      score = score + 300
      msg = "🔥 STRIKE مثالي! أسقطت كل القوارير العشرة! (+300)"
      audio.sfx("success")
    else:
      pts = knocked * 22
      score = score + pts
      msg = "🎳 أسقطت {knocked}/10 قوارير (+{pts})"
      audio.sfx("coin")
    frameNum = if frameNum >= 5: 1 else: frameNum + 1
    phase = "aim"
    rollTimer = 0.0
    setupAlley()

if burstT > 0.0:
  burstT = math.max(0.0, burstT - clk.dt)

e3d.setState("lastThrow", lastThrow)
e3d.setState("lastSpin", lastSpin)
e3d.setState("lastReset", lastReset)
e3d.setState("frameNum", frameNum)
e3d.setState("score", score)
e3d.setState("strikes", strikes)
e3d.setState("aimX", aimX)
e3d.setState("curveSpin", curveSpin)
e3d.setState("phase", phase)
e3d.setState("rollTimer", rollTimer)
e3d.setState("burstPts", burstPts)
e3d.setState("burstT", burstT)
e3d.setState("msg", msg)
e3d.setState("init", initDone)

# RENDER 3D NEON BOWLING ALLEY
ball = world.body("ball")
bz = if ball != null: ball.z else: 0.0
bx = if ball != null: ball.x else: aimX

scene = e3d.scene(
  title: "🎳 البولينغ 3D — جولة {frameNum}/5",
  sky: ["#050712", "#0F172A", "#1E1B4B"],
  fogColor: "#0F172A",
  fogNear: 28.0,
  fogFar: 95.0,
  ambient: 0.52
)

camZ = if phase == "rolling": phys.clamp(bz - 6.8, -5.5, 11.5) else: -5.4
scene.camera(pos: [bx * 0.35, 3.6, camZ], target: [0.0, 0.9, 17.5], fov: 56.0)
scene.light(pos: [0.0, 8.0, 8.0], color: "#FEF08A", intensity: 1.5, radius: 24.0)
scene.light(pos: [0.0, 6.0, 20.0], color: "#38BDF8", intensity: 1.6, radius: 18.0)

# Polished oiled maple lane + dark stone hall floor
scene.plane("alley_floor", pos: [0.0, -0.18, 12.0], size: [18.0, 36.0], color: "#0B1120", gridColor: "#1E293B", gridStep: 3.0, material: "stone", roughness: 0.78)
scene.plane("wood_lane", pos: [0.0, 0.0, 11.5], size: [5.4, 26.5], color: "#C2782E", gridStep: 2.2, material: "wood", roughness: 0.20)

# Glowing chrome-trimmed lane gutters & back deck
scene.box("gutter_l", pos: [-3.1, 0.25, 11.5], size: [0.45, 0.5, 26.5], color: "#06B6D4", emissive: 0.45, material: "metal", metallic: 0.85, roughness: 0.22)
scene.box("gutter_r", pos: [3.1, 0.25, 11.5], size: [0.45, 0.5, 26.5], color: "#EC4899", emissive: 0.45, material: "metal", metallic: 0.85, roughness: 0.22)
scene.box("back_wall", pos: [0.0, 2.2, 24.5], size: [7.2, 4.4, 0.8], color: "#1E1B4B", accent: "#6366F1", material: "metal", roughness: 0.35)

# Aim guide arrows along the lane when aiming
if phase == "aim":
  for k in 1..8:
    az = k * 2.1
    ax = aimX + curveSpin * 0.015 * az * az * 0.14
    scene.particle(pos: [ax, 0.28, az], size: 0.16, color: "#38BDF8", glow: true)

# Render glossy bowling ball & 10 lacquered physics pins with horizontal red neck stripes!
if ball != null:
  scene.sphere("ball_mesh", pos: [ball.x, ball.y, ball.z], radius: 0.48, color: "#EC4899", accent: "#F472B6", glow: true, material: "glossy", roughness: 0.08)

pins = world.bodies(tag: "pin")
for p in pins:
  scene.cylinder("pm_{p.id}", pos: [p.x, p.y, p.z], radius: 0.21, height: 1.38, color: "#F8FAFC", accent: "#E2E8F0", material: "glossy", roughness: 0.14)
  scene.ring("ps_{p.id}", pos: [p.x, p.y + 0.34, p.z], rot: [1.5708, 0.0, 0.0], radius: 0.22, thickness: 0.07, color: "#EF4444", emissive: 0.35, material: "glossy")

if burstT > 0.0 and burstPts.length > 0:
  scene.particles(burstPts, size: 0.34, color: "#FDE047", glow: true)

scene.hud("🎳 جولة {frameNum}/5  |  النقاط: {score}  |  Strikes: {strikes}", x: 0.5, y: 0.04, size: 13.5, color: "#F8FAFC", bg: "#0F172ACC")
scene.hud(msg, x: 0.5, y: 0.11, size: 11.5, color: "#FDE047", bg: "#020617AA")
scene.readout("النقاط", score, color: "#F59E0B")
scene.readout("Strikes", strikes, color: "#EC4899")
scene.readout("الدوران", curveSpin, color: "#38BDF8")
scene.render()
''');
  return ws;
}

// ============================================================================
// 3. CYBER NEON 3D PINBALL — Inclined Table + Active Flippers + Pop Bumpers
// ============================================================================
QudsWorkspace _buildPinballCyber3D() {
  final ws = QudsWorkspace(name: 'Cyber Neon 3D Pinball');
  ws.writeFile('assets/config.json', '''{
  "game": "Cyber Neon 3D Pinball",
  "engine": "quds:engine3d + quds:physics",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 🪩 بنبول النيون ثلاثي الأبعاد 3D (Cyber Neon 3D Pinball)
# طاولة مائلة بفيزياء quds:physics + مضارب نشطة + مصدّات متوهجة ارتدادية
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
flipLBtn = e3d.button("flipL", caption: "⬅️ مضرب يسار")
flipRBtn = e3d.button("flipR", caption: "➡️ مضرب يمين")
launchBtn = e3d.button("launch", caption: "🚀 إطلاق الكرة")
resetBtn = e3d.button("reset", caption: "🔄 إعادة")

var lastL = e3d.state("lastL", 0)
var lastR = e3d.state("lastR", 0)
var lastLaunch = e3d.state("lastLaunch", 0)
var lastReset = e3d.state("lastReset", 0)
var score = e3d.state("score", 0)
var ballsLeft = e3d.state("ballsLeft", 3)
var mult = e3d.state("mult", 1)
var flipLT = e3d.state("flipLT", 0.0)
var flipRT = e3d.state("flipRT", 0.0)
var hitIdx = e3d.state("hitIdx", -1)
var hitFlash = e3d.state("hitFlash", 0.0)
var sparkPts = e3d.state("sparkPts", [])
var initDone = e3d.state("init", false)

bumpers = [
  [-2.2, 5.2, "#EC4899"],
  [2.2, 5.2, "#38BDF8"],
  [0.0, 7.6, "#FACC15"],
  [-2.4, 1.5, "#A855F7"],
  [2.4, 1.5, "#10B981"]
]

# Inclined plane gravity along -Z!
world = phys.world(
  "pinball3d",
  gravity: [0.0, 0.0, -10.5],
  damping: 0.996,
  substeps: 6,
  bounds: [-5.2, 5.2, 0.0, 3.0, -9.2, 10.2]
)

resetBall():
  world.remove("chrome_ball")
  world.sphere("chrome_ball", [4.3, 0.42, -5.5], radius: 0.42, mass: 1.0, restitution: 0.88, friction: 0.02, tag: "ball", color: "#E2E8F0")
  world.setVel("chrome_ball", [-2.4, 0.0, 21.0])

setupTable():
  world.reset()
  for i in 0..<bumpers.length:
    bm = bumpers[i]
    world.sphere("bmp_{i}", [bm[0], 0.48, bm[1]], radius: 0.82, mass: 0.0, fixed: true, restitution: 1.25, tag: "bumper", color: bm[2])
  resetBall()

if not initDone:
  setupTable()
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  score = 0
  ballsLeft = 3
  mult = 1
  setupTable()
  audio.sfx("powerup")

if launchBtn > lastLaunch:
  lastLaunch = launchBtn
  resetBall()
  audio.sfx("launch")

if flipLBtn > lastL or (ptr.down and ptr.x < -0.05):
  lastL = flipLBtn
  flipLT = 0.16

if flipRBtn > lastR or (ptr.down and ptr.x > 0.05):
  lastR = flipRBtn
  flipRT = 0.16

# Active flipper impulse zone!
b = world.body("chrome_ball")
if b != null:
  if flipLT > 0.0 and b.x > -3.8 and b.x < 0.2 and b.z < -4.2 and b.z > -7.2:
    world.setVel("chrome_ball", [b.vx + 4.8, 0.0, 19.5])
    score = score + 25 * mult
    audio.tone(640.0, ms: 40, wave: "square", volume: 0.45)
  if flipRT > 0.0 and b.x < 3.8 and b.x > -0.2 and b.z < -4.2 and b.z > -7.2:
    world.setVel("chrome_ball", [b.vx - 4.8, 0.0, 19.5])
    score = score + 25 * mult
    audio.tone(680.0, ms: 40, wave: "square", volume: 0.45)

if flipLT > 0.0:
  flipLT = math.max(0.0, flipLT - clk.dt)
if flipRT > 0.0:
  flipRT = math.max(0.0, flipRT - clk.dt)
if hitFlash > 0.0:
  hitFlash = math.max(0.0, hitFlash - clk.dt)

evs = world.step(clk.dt)
for ev in evs:
  if ev.tagA == "bumper" or ev.tagB == "bumper":
    score = score + 100 * mult
    mult = phys.clamp(mult + 1, 1, 8).toInt()
    hitFlash = 0.22
    sparkPts = [
      [ev.x, 0.9, ev.z],
      [ev.x + 0.5, 1.3, ev.z + 0.4],
      [ev.x - 0.5, 1.2, ev.z - 0.4]
    ]
    audio.sfx("coin")

bAfter = world.body("chrome_ball")
if bAfter != null:
  if bAfter.y != 0.42:
    world.setPos("chrome_ball", [bAfter.x, 0.42, bAfter.z])
  # Drain check at bottom center gap
  if bAfter.z < -8.2 and bAfter.x.abs() < 2.2:
    ballsLeft = ballsLeft - 1
    mult = 1
    audio.sfx("hit")
    if ballsLeft <= 0:
      ballsLeft = 3
      score = 0
    resetBall()

stage = phys.clamp((score / 1500.0).floor() + 1.0, 1.0, 5.0).toInt()

e3d.setState("lastL", lastL)
e3d.setState("lastR", lastR)
e3d.setState("lastLaunch", lastLaunch)
e3d.setState("lastReset", lastReset)
e3d.setState("score", score)
e3d.setState("ballsLeft", ballsLeft)
e3d.setState("mult", mult)
e3d.setState("flipLT", flipLT)
e3d.setState("flipRT", flipRT)
e3d.setState("hitIdx", hitIdx)
e3d.setState("hitFlash", hitFlash)
e3d.setState("sparkPts", sparkPts)
e3d.setState("init", initDone)

scene = e3d.scene(
  title: "🪩 بنبول النيون 3D — مستوى {stage}/5",
  sky: ["#040610", "#0F172A", "#1E1B4B"],
  fogColor: "#090D1F",
  fogNear: 28.0,
  fogFar: 95.0,
  ambient: 0.54
)
if hitFlash > 0.0:
  scene.shake(hitFlash * 2.2)
scene.camera(pos: [0.0, 15.8, -14.2], target: [0.0, 0.0, 0.8], fov: 54.0)
scene.light(pos: [0.0, 10.0, 4.0], color: "#EC4899", intensity: 1.6, radius: 26.0)
scene.light(pos: [0.0, 9.0, -5.0], color: "#38BDF8", intensity: 1.5, radius: 22.0)

scene.plane("playfield", pos: [0.0, 0.0, 0.5], size: [10.6, 20.0], color: "#0B1120", gridColor: "#312E81", gridStep: 2.0, material: "glass", roughness: 0.14)
scene.box("wall_l", pos: [-5.5, 0.55, 0.5], size: [0.6, 1.1, 20.6], color: "#38BDF8", emissive: 0.42, material: "metal", metallic: 0.85, roughness: 0.20)
scene.box("wall_r", pos: [5.5, 0.55, 0.5], size: [0.6, 1.1, 20.6], color: "#EC4899", emissive: 0.42, material: "metal", metallic: 0.85, roughness: 0.20)
scene.box("wall_t", pos: [0.0, 0.55, 10.5], size: [11.6, 1.1, 0.6], color: "#A855F7", emissive: 0.42, material: "metal", metallic: 0.85, roughness: 0.20)

# Glowing Pop Bumpers with Flat Golden Crown Rings
for i in 0..<bumpers.length:
  bm = bumpers[i]
  em = if hitFlash > 0.0: 0.90 else: 0.35
  scene.cylinder("bm_c_{i}", pos: [bm[0], 0.45, bm[1]], radius: 0.82, height: 0.72, color: bm[2], emissive: em, material: "glossy", roughness: 0.14)
  scene.ring("bm_r_{i}", pos: [bm[0], 0.86, bm[1]], rot: [1.5708, 0.0, 0.0], radius: 0.84, thickness: 0.09, color: "#FDE047", emissive: 0.65, material: "metal", metallic: 0.9)

# Active 3D Metallic Flippers!
lAng = if flipLT > 0.0: -0.45 else: 0.38
rAng = if flipRT > 0.0: 0.45 else: -0.38
scene.box("flip_l", pos: [-2.1, 0.42, -5.8], rot: [0.0, lAng, 0.0], size: [3.2, 0.52, 0.46], color: "#38BDF8", emissive: 0.45, material: "metal", metallic: 0.78, roughness: 0.18)
scene.box("flip_r", pos: [2.1, 0.42, -5.8], rot: [0.0, rAng, 0.0], size: [3.2, 0.52, 0.46], color: "#EC4899", emissive: 0.45, material: "metal", metallic: 0.78, roughness: 0.18)

if bAfter != null:
  scene.sphere("ball_3d", pos: [bAfter.x, 0.44, bAfter.z], radius: 0.42, color: "#E2E8F0", accent: "#FFFFFF", glow: true, material: "metal", metallic: 0.95, roughness: 0.06)

if hitFlash > 0.0 and sparkPts.length > 0:
  scene.particles(sparkPts, size: 0.30, color: "#FDE047", glow: true)

scene.hud("🪩 النقاط: {score}  |  المضاعف: x{mult}  |  الكرات: {ballsLeft}", x: 0.5, y: 0.04, size: 13.5, color: "#F8FAFC", bg: "#0F172ACC")
scene.hud("المس يسار/يمين الشاشة أو الأزرار لتفعيل المضارب!", x: 0.5, y: 0.11, size: 11.2, color: "#38BDF8", bg: "#020617AA")
scene.readout("النقاط", score, color: "#EC4899")
scene.readout("المضاعف", "x{mult}", color: "#FACC15")
scene.readout("الكرات", ballsLeft, color: "#38BDF8")
scene.render()
''');
  return ws;
}

// ============================================================================
// 4. CANYON SKY GOLF 3D — 5 Scenic Courses + Moving Gate + Physics Bounce
// ============================================================================
QudsWorkspace _buildCanyonGolf3D() {
  final ws = QudsWorkspace(name: 'Canyon Sky Golf 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Canyon Sky Golf 3D",
  "engine": "quds:engine3d + quds:physics",
  "holes": 5
}''');
  ws.writeFile('main.quds', r'''
# ⛳ غولف الوادي ثلاثي الأبعاد 3D (Canyon Sky Golf 3D)
# 5 ملاعب معلّقة فوق الوادي بفيزياء quds:physics وبوابات متحركة ومسار تصويب 3D
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
puttBtn = e3d.button("putt", caption: "⛳ اضرب الكرة")
powBtn = e3d.button("pow", caption: "⚡ تغيير القوة")
nextBtn = e3d.button("next", caption: "⏭️ الحفرة التالية")
resetBtn = e3d.button("reset", caption: "🔄 إعادة")

var lastPutt = e3d.state("lastPutt", 0)
var lastPow = e3d.state("lastPow", 0)
var lastNext = e3d.state("lastNext", 0)
var lastReset = e3d.state("lastReset", 0)
var hole = e3d.state("hole", 1)
var strokes = e3d.state("strokes", 0)
var score = e3d.state("score", 0)
var aimAng = e3d.state("aimAng", 0.0)
var power = e3d.state("power", 68.0)
var wasDown = e3d.state("wasDown", false)
var lastPx = e3d.state("lastPx", 0.0)
var msg = e3d.state("msg", "اسحب للتصويب واضغط ⛳ اضرب الكرة نحو الراية الحمراء!")
var initDone = e3d.state("init", false)

world = phys.world(
  "canyon_golf3d",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.978,
  substeps: 6,
  bounds: [-4.6, 4.6, 0.0, 4.0, -7.8, 8.2]
)

holePos(h: int) -> List:
  if h == 1:
    return [0.0, 6.4]
  if h == 2:
    return [2.4, 6.6]
  if h == 3:
    return [-2.2, 6.8]
  if h == 4:
    return [0.0, 7.0]
  return [2.5, 7.1]

setupHole(h: int):
  world.reset()
  world.sphere("gball", [0.0, 0.30, -6.0], radius: 0.30, mass: 1.0, restitution: 0.84, friction: 0.05, tag: "ball", color: "#F8FAFC")
  if h >= 2:
    world.box("blk_1", [-1.6, 0.45, 0.5], size: [2.4, 0.9, 0.8], mass: 0.0, fixed: true, restitution: 0.88, tag: "wall", color: "#B45309")
  if h >= 3:
    world.box("blk_2", [1.8, 0.45, 3.2], size: [2.4, 0.9, 0.8], mass: 0.0, fixed: true, restitution: 0.88, tag: "wall", color: "#B45309")
  if h >= 4:
    world.box("gate", [0.0, 0.45, -1.6], size: [2.8, 0.9, 0.65], mass: 0.0, fixed: true, restitution: 0.92, tag: "gate", color: "#F59E0B")
  if h == 5:
    world.sphere("bumper_c", [0.0, 0.45, 3.8], radius: 0.95, mass: 0.0, fixed: true, restitution: 1.15, tag: "wall", color: "#EF4444")

if not initDone:
  setupHole(hole)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  hole = 1
  strokes = 0
  score = 0
  aimAng = 0.0
  setupHole(1)
  audio.sfx("powerup")

if nextBtn > lastNext:
  lastNext = nextBtn
  hole = if hole >= 5: 1 else: hole + 1
  strokes = 0
  aimAng = 0.0
  setupHole(hole)
  msg = "⛳ انتقلت إلى الحفرة {hole}/5"
  audio.sfx("levelup")

if powBtn > lastPow:
  lastPow = powBtn
  power = if power < 50.0: 70.0 else: (if power < 85.0: 100.0 else: 38.0)
  audio.sfx("click")

# Animate moving canyon gate on stages 4-5!
if hole >= 4:
  gx = math.sin(clk.t * 1.9) * 2.5
  world.setPos("gate", [gx, 0.45, -1.6])

stopped = world.allStopped(threshold: 0.14, sleep: true)
if stopped:
  if ptr.down:
    if wasDown:
      aimAng = aimAng + (ptr.x - lastPx) * 2.3
    wasDown = true
    lastPx = ptr.x
  else:
    wasDown = false

if puttBtn > lastPutt:
  lastPutt = puttBtn
  if stopped:
    spd = 5.5 + (power / 100.0) * 14.5
    world.setVel("gball", [math.sin(aimAng) * spd, 0.0, math.cos(aimAng) * spd])
    strokes = strokes + 1
    msg = "⛳ ضربة #{strokes} بقوة {power.round()}%"
    audio.tone(360.0, ms: 40, wave: "triangle", volume: 0.5)

evs = world.step(clk.dt)
for ev in evs:
  if ev.impact > 0.6:
    audio.tone(220.0, ms: 30, wave: "sine", volume: 0.35)

hp = holePos(hole)
gb = world.body("gball")
if gb != null:
  if gb.y != 0.30:
    world.setPos("gball", [gb.x, 0.30, gb.z])
  dxH = gb.x - hp[0]
  dzH = gb.z - hp[1]
  if dxH * dxH + dzH * dzH < 0.68 * 0.68 and gb.speed < 8.5:
    bonus = math.max(100, 450 - strokes * 65)
    score = score + bonus
    hole = if hole >= 5: 1 else: hole + 1
    strokes = 0
    aimAng = 0.0
    setupHole(hole)
    msg = "🏆 في الحفرة! +{bonus} — الحفرة {hole}/5"
    audio.sfx("success")

e3d.setState("lastPutt", lastPutt)
e3d.setState("lastPow", lastPow)
e3d.setState("lastNext", lastNext)
e3d.setState("lastReset", lastReset)
e3d.setState("hole", hole)
e3d.setState("strokes", strokes)
e3d.setState("score", score)
e3d.setState("aimAng", aimAng)
e3d.setState("power", power)
e3d.setState("wasDown", wasDown)
e3d.setState("lastPx", lastPx)
e3d.setState("msg", msg)
e3d.setState("init", initDone)

bx = if gb != null: gb.x else: 0.0
bz = if gb != null: gb.z else: -6.0

scene = e3d.scene(
  title: "⛳ غولف الوادي 3D — الحفرة {hole}/5",
  sky: ["#0C4A6E", "#0369A1", "#F59E0B"],
  fogColor: "#92400E",
  fogNear: 30.0,
  fogFar: 105.0,
  ambient: 0.62
)
scene.camera(pos: [bx * 0.55 - math.sin(aimAng) * 5.2, 6.2, bz - math.cos(aimAng) * 6.8], target: [bx + math.sin(aimAng) * 3.5, 0.5, bz + math.cos(aimAng) * 3.5], fov: 56.0)
scene.light(pos: [6.0, 14.0, -4.0], color: "#FEF3C7", intensity: 1.6, radius: 34.0)

scene.plane("canyon_abyss", pos: [0.0, -3.5, 0.0], size: [60.0, 60.0], color: "#451A03", gridColor: "#78350F", gridStep: 5.0, material: "stone", roughness: 0.88)
scene.plane("fairway", pos: [0.0, 0.0, 0.2], size: [9.4, 16.2], color: "#1B8A43", gridStep: 2.0, material: "grass", roughness: 0.82)

# Sandstone canyon border walls
scene.box("edge_l", pos: [-4.85, 0.35, 0.2], size: [0.45, 0.7, 16.6], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)
scene.box("edge_r", pos: [4.85, 0.35, 0.2], size: [0.45, 0.7, 16.6], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)
scene.box("edge_b", pos: [0.0, 0.35, -8.05], size: [10.1, 0.7, 0.45], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)
scene.box("edge_t", pos: [0.0, 0.35, 8.45], size: [10.1, 0.7, 0.45], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)

# Cup + Flat Gold Rim + Metallic Flag Pole + Fabric Flag
scene.cylinder("cup", pos: [hp[0], 0.03, hp[1]], radius: 0.54, height: 0.06, color: "#020617", castShadow: false, material: "matte")
scene.ring("cup_rim", pos: [hp[0], 0.07, hp[1]], rot: [1.5708, 0.0, 0.0], radius: 0.56, thickness: 0.07, color: "#FACC15", emissive: 0.35, material: "metal", metallic: 0.88)
scene.cylinder("pole", pos: [hp[0], 1.75, hp[1]], radius: 0.06, height: 3.5, color: "#E2E8F0", material: "metal", metallic: 0.85, roughness: 0.20)
flagWave = math.sin(clk.t * 6.0) * 0.14
scene.box("flag", pos: [hp[0] + 0.55, 3.05, hp[1] + flagWave], size: [1.05, 0.65, 0.08], color: "#EF4444", emissive: 0.25, material: "felt", roughness: 0.78)

if stopped:
  for i in 1..7:
    d = i * 0.78
    scene.particle(pos: [bx + math.sin(aimAng) * d, 0.35, bz + math.cos(aimAng) * d], size: 0.14, color: "#FDE047", glow: true)

scene.syncPhysics(world, glowTags: ["ball"])

scene.hud("⛳ حفرة {hole}/5  |  الضربات: {strokes}  |  النقاط: {score}", x: 0.5, y: 0.04, size: 13.5, color: "#F8FAFC", bg: "#0F172ACC")
scene.hud(msg, x: 0.5, y: 0.11, size: 11.2, color: "#FDE047", bg: "#020617AA")
scene.hudBar("⚡ القوة", power, 100.0, x: 0.04, y: 0.18, width: 0.34, color: "#22C55E")
scene.readout("النقاط", score, color: "#22C55E")
scene.readout("الضربات", strokes, color: "#FACC15")
scene.render()
''');
  return ws;
}

// ============================================================================
// 5. 3D PHYSICS SUMO ARENA — Momentum Knock-Off Battles + Turbo Dash
// ============================================================================
QudsWorkspace _buildArenaSumo3D() {
  final ws = QudsWorkspace(name: '3D Physics Sumo Arena');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Physics Sumo Arena",
  "engine": "quds:engine3d + quds:physics",
  "rounds": 5
}''');
  ws.writeFile('main.quds', r'''
# 🤖 مصارعة الكرات الفيزيائية 3D (3D Physics Sumo Arena)
# ادفع الخصوم خارج الحلبة العائمة باستخدام زخم quds:physics واندفاع التيربو!
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
dashBtn = e3d.button("dash", caption: "⚡ اندفاع تيربو!")
resetBtn = e3d.button("reset", caption: "🔄 إعادة الحلبة")

var lastDash = e3d.state("lastDash", 0)
var lastReset = e3d.state("lastReset", 0)
var round = e3d.state("round", 1)
var score = e3d.state("score", 0)
var kos = e3d.state("kos", 0)
var dashEnergy = e3d.state("dashEnergy", 100.0)
var shockPts = e3d.state("shockPts", [])
var shockT = e3d.state("shockT", 0.0)
var msg = e3d.state("msg", "وجّه كرتك بإصبعك وادفع الخصوم خارج الحلبة!")
var initDone = e3d.state("init", false)

arenaR = 7.4 - (round - 1) * 0.35

world = phys.world(
  "sumo3d",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.972,
  substeps: 6
)

spawnRound(r: int):
  world.reset()
  world.sphere("hero", [0.0, 0.65, -3.4], radius: 0.65, mass: 1.5, restitution: 1.12, friction: 0.04, tag: "hero", color: "#38BDF8")
  count = 2 + r
  enemyCols = ["#F43F5E", "#F59E0B", "#A855F7", "#EC4899", "#EF4444", "#FB7185", "#F97316"]
  for i in 0..<count:
    ang = (i / count) * 6.28318 + 0.4
    ex = math.cos(ang) * 3.8
    ez = math.sin(ang) * 3.8 + 1.0
    m = if i == 0 and r >= 3: 2.2 else: 1.15
    rad = if i == 0 and r >= 3: 0.80 else: 0.60
    world.sphere("bot_{i}", [ex, rad, ez], radius: rad, mass: m, restitution: 1.12, friction: 0.04, tag: "bot", color: enemyCols[i % enemyCols.length])

if not initDone:
  spawnRound(round)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  round = 1
  score = 0
  kos = 0
  dashEnergy = 100.0
  spawnRound(1)
  audio.sfx("powerup")

dashEnergy = math.min(100.0, dashEnergy + clk.dt * 24.0)

hero = world.body("hero")
if hero != null:
  if ptr.down:
    world.applyForce("hero", [ptr.x * 32.0, 0.0, ptr.y * 32.0])
  if dashBtn > lastDash:
    lastDash = dashBtn
    if dashEnergy >= 35.0:
      dx = if ptr.x.abs() + ptr.y.abs() > 0.08: ptr.x else: 0.0
      dz = if ptr.x.abs() + ptr.y.abs() > 0.08: ptr.y else: 1.0
      dl = math.sqrt(dx * dx + dz * dz)
      world.applyImpulse("hero", [(dx / dl) * 24.0, 0.0, (dz / dl) * 24.0])
      dashEnergy = dashEnergy - 35.0
      audio.sfx("laser")

# AI bots seek the hero aggressively while trying to stay inside the ring!
bots = world.bodies(tag: "bot")
for bt in bots:
  if hero != null:
    dx = hero.x - bt.x
    dz = hero.z - bt.z
    dist = math.sqrt(dx * dx + dz * dz) + 0.001
    pull = 11.5 + round * 2.1
    world.applyForce(bt.id, [(dx / dist) * pull, 0.0, (dz / dist) * pull])
  # Edge survival pull
  radPos = math.sqrt(bt.x * bt.x + bt.z * bt.z)
  if radPos > arenaR * 0.72:
    world.applyForce(bt.id, [-bt.x * 2.2, 0.0, -bt.z * 2.2])

evs = world.step(clk.dt)
for ev in evs:
  if ev.impact > 1.8:
    shockPts = [
      [ev.x, 0.9, ev.z],
      [ev.x + 0.45, 1.3, ev.z + 0.3],
      [ev.x - 0.45, 1.2, ev.z - 0.3]
    ]
    shockT = 0.25
    audio.tone(310.0, ms: 40, wave: "sawtooth", volume: 0.45)

if shockT > 0.0:
  shockT = math.max(0.0, shockT - clk.dt)

# Check ring-outs!
var aliveBots = 0
for bt in world.bodies(tag: "bot"):
  if bt.x * bt.x + bt.z * bt.z > arenaR * arenaR:
    world.remove(bt.id)
    kos = kos + 1
    score = score + 200
    msg = "💥 إقصاء خصم خارج الحلبة! +200"
    audio.sfx("coin")
  else:
    aliveBots = aliveBots + 1

hNow = world.body("hero")
if hNow != null and hNow.x * hNow.x + hNow.z * hNow.z > arenaR * arenaR:
  score = math.max(0, score - 100)
  msg = "⚠️ سقطت من الحلبة! أُعيدت الجولة"
  spawnRound(round)
  audio.sfx("hit")
else if aliveBots == 0:
  score = score + 400
  round = if round >= 5: 1 else: round + 1
  spawnRound(round)
  msg = "🏆 فوز ساحق! الجولة {round}/5"
  audio.sfx("success")

e3d.setState("lastDash", lastDash)
e3d.setState("lastReset", lastReset)
e3d.setState("round", round)
e3d.setState("score", score)
e3d.setState("kos", kos)
e3d.setState("dashEnergy", dashEnergy)
e3d.setState("shockPts", shockPts)
e3d.setState("shockT", shockT)
e3d.setState("msg", msg)
e3d.setState("init", initDone)

scene = e3d.scene(
  title: "🤖 مصارعة الكرات 3D — جولة {round}/5",
  sky: ["#040610", "#0F172A", "#1E1B4B"],
  fogColor: "#0B1120",
  fogNear: 28.0,
  fogFar: 95.0,
  ambient: 0.54
)
if shockT > 0.0:
  scene.shake(shockT * 2.4)
scene.camera(pos: [0.0, 12.8, -12.6], target: [0.0, 0.3, 0.2], fov: 54.0)
scene.light(pos: [0.0, 10.0, 0.0], color: "#38BDF8", intensity: 1.7, radius: 26.0)

scene.plane("void_grid", pos: [0.0, -3.2, 0.0], size: [55.0, 55.0], color: "#030712", gridColor: "#1E293B", gridStep: 4.0, material: "matte")
scene.cylinder("sumo_platform", pos: [0.0, -0.35, 0.0], radius: arenaR, height: 0.70, color: "#1E293B", accent: "#334155", segments: 18, material: "marble", roughness: 0.24)
scene.ring("outer_ring", pos: [0.0, 0.06, 0.0], rot: [1.5708, 0.0, 0.0], radius: arenaR, thickness: 0.20, color: "#F43F5E", emissive: 0.85, segments: 20, material: "neon")
scene.ring("inner_ring", pos: [0.0, 0.05, 0.0], rot: [1.5708, 0.0, 0.0], radius: arenaR * 0.48, thickness: 0.12, color: "#38BDF8", emissive: 0.55, segments: 18, material: "neon")

scene.syncPhysics(world, glowTags: ["hero"], material: "glossy", roughness: 0.12)

if shockT > 0.0 and shockPts.length > 0:
  scene.particles(shockPts, size: 0.32, color: "#FDE047", glow: true)

scene.hud("🤖 جولة {round}/5  |  النقاط: {score}  |  الإقصاءات: {kos}", x: 0.5, y: 0.04, size: 13.5, color: "#F8FAFC", bg: "#0F172ACC")
scene.hud(msg, x: 0.5, y: 0.11, size: 11.2, color: "#38BDF8", bg: "#020617AA")
scene.hudBar("⚡ طاقة التيربو", dashEnergy, 100.0, x: 0.04, y: 0.18, width: 0.34, color: "#38BDF8")
scene.readout("النقاط", score, color: "#38BDF8")
scene.readout("الإقصاءات", kos, color: "#F43F5E")
scene.readout("الخصوم المتبقون", aliveBots, color: "#FACC15")
scene.render()
''');
  return ws;
}
