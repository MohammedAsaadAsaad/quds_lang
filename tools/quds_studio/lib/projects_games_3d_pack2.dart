/// 5 Additional Flagship Real-Time 3D Physics Games written 100% in interpreted
/// Quds (`.quds`) powered by `quds:engine3d`, `quds:physics` (body materials,
/// `onHit`, `inZones`, `sphereCast`, `allStopped`), declarative `@e3d`
/// decorators, `aimControl`/`moveControl`, environment presets, and `overlay`.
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

/// 5 True-3D physics games in `GameGenre.games3d` (bringing 3D to 10!).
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
// 1. PRO 8-BALL BILLIARDS 3D — Clean Declarative Quds + Realistic Surfaces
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
# 🎱 بلياردو 8-Ball ثلاثي الأبعاد 3D — بطولة الصالة الملكية بـ 5 جولات و3 كاميرات وإضاءة فاخرة
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  stage: 1, score: 0, shots: 0, combo: 0, camMode: 0,
  strikeAnim: 0.0, shake: 0.0, sparkPts: [], sparkT: 0.0,
  msg: "🏆 الجولة 1 · تصفيات النادي الملكي: اسحب للتصويب وللأسفل لشحن القوة ثم أفلت أو اضغط 🎱!"
)

roundMeta(tbl: int) -> List:
  if tbl == 1:
    return ["الجولة 1 · تصفيات النادي", "«ضربة الافتتاح في الصالة الملكية — صوّب بدقة وافتح المثلث!»"]
  if tbl == 2:
    return ["الجولة 2 · ربع النهائي", "«تشكيل ماسي متباعد — راقب مؤشر الارتداد الأخضر لزاوية الجيب!»"]
  if tbl == 3:
    return ["الجولة 3 · نصف النهائي", "«كرات موزعة قرب الجيوب الجانبية — فرصة لبناء سلسلة متتالية!»"]
  if tbl == 4:
    return ["الجولة 4 · تحدي الأساتذة", "«صفوف متوازية تتطلب دقة جراحية — جرّب الكاميرا التكتيكية العلوية!»"]
  return ["الجولة 5 · النهائي الكبير لكأس قدس", "«الجمهور يترقب! امسح الطاولة الذهبية لتتوّج بطلاً للبطولة!»"]

halfW = 4.5
halfL = 8.2
ballR = 0.36
ballY = 0.36
pockets = [
  [-4.45, -8.15], [4.45, -8.15],
  [-4.62, 0.0],   [4.62, 0.0],
  [-4.45, 8.15],  [4.45, 8.15]
]
ballColors = ["#FACC15", "#2563EB", "#EF4444", "#7C3AED", "#F97316", "#16A34A", "#111827"]

world = phys.world("billiards3d", gravity: [0.0, 0.0, 0.0], damping: 0.984, substeps: 8, bounds: [-halfW, halfW, 0.0, 2.5, -halfL, halfL])

setupRack(tbl: int):
  world.reset()
  world.sphere("cue", [0.0, ballY, -4.4], r: ballR, mass: 1.0, restitution: 0.94, friction: 0.04, tag: "cue", color: "#F8FAFC", material: "glossy", roughness: 0.10)
  racks = [
    [[0.0, 2.2], [-0.40, 2.92], [0.40, 2.92], [-0.80, 3.64], [0.0, 3.64], [0.80, 3.64], [0.0, 4.36]],
    [[0.0, 1.8], [-0.55, 2.55], [0.55, 2.55], [-1.10, 3.30], [0.0, 3.30], [1.10, 3.30], [0.0, 4.20]],
    [[-3.1, 6.4], [3.1, 6.4], [-3.2, 0.3], [3.2, 0.3], [0.0, 3.2], [-1.5, 4.6], [1.5, 4.6]],
    [[-1.8, 2.4], [-1.0, 2.4], [1.0, 2.4], [1.8, 2.4], [0.0, 3.6], [-0.9, 5.2], [0.9, 5.2]],
    [[0.0, 1.5], [-0.85, 2.25], [0.85, 2.25], [-1.65, 3.6], [0.0, 3.2], [1.65, 3.6], [0.0, 5.2]]
  ]
  coords = racks[(tbl - 1) % 5]
  for i in 0..<coords.length:
    bid = if i == 4: "b8" else: "b{i}"
    tag = if i == 4: "eight" else: "obj"
    col = if i == 4: "#111827" else: ballColors[i]
    world.sphere(bid, [coords[i][0], ballY, coords[i][1]], r: ballR, mass: 1.0, restitution: 0.94, friction: 0.04, tag: tag, color: col, material: "glossy", roughness: 0.10)

@e3d.once
initTable():
  setupRack(st.stage)

stopped = world.allStopped(threshold: 0.16, sleep: true)
aim = e3d.aimControl("cue", ptr, active: stopped, defaultPower: 72.0)

strikeCue():
  if stopped and world.body("cue") != null:
    spd = 7.5 + (aim.power / 100.0) * 16.5
    world.setVel("cue", aim.vector(spd))
    st.shots += 1
    st.strikeAnim = 0.24
    st.shake = (aim.power / 100.0) * 0.42
    st.msg = "💥 ضربة بقوة {aim.power.round()}%!"
    audio.tone(240.0 + aim.power * 2.4, ms: 55, wave: "triangle", volume: 0.55)

@e3d.on("shoot", caption: "🎱 اضرب الكرة")
onShoot():
  strikeCue()

@e3d.on("power", caption: "⚡ القوة")
onPower():
  aim.cyclePower([40.0, 72.0, 100.0])
  audio.sfx("click")

@e3d.on("cam", caption: "📷 كاميرا")
onCam():
  st.camMode = (st.camMode + 1) % 3
  st.msg = if st.camMode == 0: "📷 كاميرا احترافية خلف العصا" else if st.camMode == 1: "📷 كاميرا تكتيكية علوية" else: "📷 كاميرا سينمائية منخفضة بمستوى اللباد"
  audio.sfx("click")

@e3d.on("next", caption: "⏭️ التالية")
onNext():
  st.stage = if st.stage >= 5: 1 else: st.stage + 1
  st.shots = 0
  st.combo = 0
  aim.setAngle(0.0)
  setupRack(st.stage)
  rmN = roundMeta(st.stage)
  st.msg = "{rmN[0]} — {rmN[1]}"
  audio.sfx("levelup")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  aim.reset()
  setupRack(1)
  st.msg = "طاولة جديدة! صوّب الكرة البيضاء واسحق المثلث"
  audio.sfx("powerup")

if aim.fired:
  strikeCue()

st.strikeAnim = math.max(0.0, st.strikeAnim - clk.dt)
st.shake = math.max(0.0, st.shake - clk.dt * 2.4)
st.sparkT = math.max(0.0, st.sparkT - clk.dt)

onImpact(ev: Object):
  if ev.tagB == "cushion":
    audio.tone(160.0, ms: 32, wave: "sine", volume: 0.3)
  else:
    audio.tone(520.0 + phys.clamp(ev.impact * 28.0, 0.0, 320.0), ms: 28, wave: "triangle", volume: 0.42)
    if ev.impact > 5.0:
      st.shake = math.max(st.shake, phys.clamp(ev.impact * 0.045, 0.15, 0.65))
    st.sparkPts = [[ev.x, ballY + 0.15, ev.z], [ev.x + 0.18, ballY + 0.35, ev.z + 0.12], [ev.x - 0.16, ballY + 0.32, ev.z - 0.14]]
    st.sparkT = 0.22

world.onHit(onImpact, minImpact: 0.7)
world.step(clk.dt)
world.keepY(ballY)

for hit in world.inZones(pockets, r: 0.72):
  st.sparkPts = [[hit.x, 0.45, hit.z], [hit.x + 0.28, 0.78, hit.z - 0.2], [hit.x - 0.28, 0.72, hit.z + 0.2], [hit.x, 0.95, hit.z]]
  st.sparkT = 0.45
  if hit.id == "cue":
    world.setPos("cue", [0.0, ballY, -4.4])
    world.setVel("cue", [0.0, 0.0, 0.0])
    st.combo = 0
    st.score = math.max(0, st.score - 50)
    st.shake = 0.45
    st.msg = "⚠️ سقطت الكرة البيضاء! أُعيدت لنقطة البداية (-50)"
    audio.sfx("hit")
  else:
    world.remove(hit.id)
    st.combo += 1
    pts = if hit.tag == "eight": 300 else: (120 + st.combo * 35)
    st.score += pts
    st.shake = math.max(st.shake, 0.28)
    st.msg = "✨ كرة في الجيب! +{pts} (سلسلة x{st.combo})"
    audio.sfx("coin")

remainingObjs = world.count() - (if world.body("cue") != null: 1 else: 0)
if remainingObjs <= 0:
  st.score += 500
  st.stage = if st.stage >= 5: 1 else: st.stage + 1
  st.shots = 0
  setupRack(st.stage)
  rmW = roundMeta(st.stage)
  st.msg = "🏆 مسحت الطاولة بالكامل! +500 · {rmW[0]}"
  audio.sfx("success")

# RENDER 3D ROYAL CHAMPIONSHIP HALL — Warm Overhead Spotlights & Pro Cameras
cue = world.body("cue")
cx = if cue != null: cue.x else: 0.0
cz = if cue != null: cue.z else: -4.4
rm = roundMeta(st.stage)

scene = e3d.scene("🎱 بلياردو 8-Ball — {rm[0]}", preset: "hall")
if st.shake > 0.01:
  scene.shake(st.shake)

if st.camMode == 0:
  scene.camera(pos: [phys.clamp(cx - aim.dirX * 7.4, -9.5, 9.5), 5.2, phys.clamp(cz - aim.dirZ * 7.4, -14.5, 14.5)], target: [cx + aim.dirX * 3.8, 0.35, cz + aim.dirZ * 3.8], fov: 56.0)
else if st.camMode == 1:
  scene.camera(pos: [0.0, 16.8, -10.4], target: [0.0, 0.2, 0.4], fov: 54.0)
else:
  scene.camera(pos: [phys.clamp(cx - aim.dirX * 4.6, -8.5, 8.5), 1.85, phys.clamp(cz - aim.dirZ * 4.6, -12.5, 12.5)], target: [cx + aim.dirX * 6.0, 0.40, cz + aim.dirZ * 6.0], fov: 58.0)

# Twin Warm Overhead Championship Spotlights illuminating the emerald felt
scene.light(pos: [0.0, 5.8, -3.5], color: "#FEF3C7", intensity: 1.85, radius: 18.0)
scene.light(pos: [0.0, 5.8, 3.5], color: "#FEF3C7", intensity: 1.85, radius: 18.0)
# Overhead 3D Brass & Emerald Pendant Lamps (visible in low/side views!)
for lz in [-3.5, 3.5]:
  scene.cylinder("lamp_sh_{lz}", pos: [0.0, 7.6, lz], radius: 1.15, height: 0.48, color: "#065F46", accent: "#F59E0B", material: "metal", castShadow: false)
  scene.sphere("lamp_blb_{lz}", pos: [0.0, 7.3, lz], radius: 0.28, color: "#FEF08A", emissive: 0.95, castShadow: false)

# Royal Hall Marble Floor + Flanking Columns + Table Pedestal
scene.plane("hall_floor", pos: [0.0, -0.55, 0.0], size: [40.0, 46.0], color: "#0B1120", gridColor: "#1E293B", gridStep: 3.0, material: "stone", roughness: 0.78)
for colPos in [[-13.0, -11.0], [13.0, -11.0], [-13.0, 11.0], [13.0, 11.0]]:
  scene.cylinder("col_{colPos[0]}_{colPos[1]}", pos: [colPos[0], 4.0, colPos[1]], radius: 0.85, height: 9.2, color: "#1E293B", accent: "#D97706", material: "stone", castShadow: false)

scene.plane("felt_surface", pos: [0.0, 0.0, 0.0], size: [9.2, 16.6], color: "#0C6F47", gridStep: 1.4, material: "felt", roughness: 0.88)
scene.box("baulk_line", pos: [0.0, 0.015, -4.4], size: [8.8, 0.02, 0.05], color: "#A7F3D0", emissive: 0.22, castShadow: false, material: "matte")
scene.cylinder("foot_spot", pos: [0.0, 0.015, 2.2], radius: 0.14, height: 0.02, color: "#FDE047", accent: "#FDE047", emissive: 0.35, castShadow: false, material: "matte")

# Seamless Mahogany Wooden Rails, Brass Corner Plates & Split Emerald Cushions
scene.box("rail_l", pos: [-5.06, 0.34, 0.0], size: [0.84, 0.72, 18.2], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
scene.box("rail_r", pos: [5.06, 0.34, 0.0], size: [0.84, 0.72, 18.2], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
scene.box("rail_b", pos: [0.0, 0.34, -8.78], size: [10.96, 0.72, 0.84], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
scene.box("rail_t", pos: [0.0, 0.34, 8.78], size: [10.96, 0.72, 0.84], color: "#5A2A14", accent: "#7C3F1E", material: "wood", roughness: 0.26)
for cc in [[-5.18, -8.88], [5.18, -8.88], [-5.18, 8.88], [5.18, 8.88]]:
  scene.box("cap_{cc[0]}_{cc[1]}", pos: [cc[0], 0.40, cc[1]], size: [0.92, 0.76, 0.92], color: "#D97706", accent: "#FDE047", material: "metal", metallic: 0.9, roughness: 0.18, castShadow: false)
scene.box("cush_l1", pos: [-4.56, 0.26, -4.15], size: [0.16, 0.42, 6.7], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_l2", pos: [-4.56, 0.26, 4.15], size: [0.16, 0.42, 6.7], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_r1", pos: [4.56, 0.26, -4.15], size: [0.16, 0.42, 6.7], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_r2", pos: [4.56, 0.26, 4.15], size: [0.16, 0.42, 6.7], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_b", pos: [0.0, 0.26, -8.28], size: [7.4, 0.42, 0.16], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)
scene.box("cush_t", pos: [0.0, 0.26, 8.28], size: [7.4, 0.42, 0.16], color: "#085E3B", castShadow: false, material: "felt", roughness: 0.86)

for d in [-2, -1, 1, 2]:
  dz = d * 3.1
  scene.box("sight_l_{d}", pos: [-5.06, 0.72, dz], size: [0.12, 0.04, 0.18], color: "#EAB308", emissive: 0.18, castShadow: false, material: "metal", metallic: 0.9, roughness: 0.18)
  scene.box("sight_r_{d}", pos: [5.06, 0.72, dz], size: [0.12, 0.04, 0.18], color: "#EAB308", emissive: 0.18, castShadow: false, material: "metal", metallic: 0.9, roughness: 0.18)

for pi in 0..<pockets.length:
  pk = pockets[pi]
  scene.cylinder("pk_hole_{pi}", pos: [pk[0], 0.02, pk[1]], radius: 0.58, height: 0.04, color: "#020617", accent: "#020617", castShadow: false, material: "matte")
  scene.ring("pk_rim_{pi}", pos: [pk[0], 0.05, pk[1]], rot: [1.5708, 0.0, 0.0], radius: 0.62, thickness: 0.09, color: "#D97706", emissive: 0.22, castShadow: false, material: "metal", metallic: 0.88, roughness: 0.20)

scene.attach(world, glowTags: ["cue"])

if stopped or st.strikeAnim > 0.0:
  cast = world.sphereCast([cx, ballY, cz], [aim.dirX, 0.0, aim.dirZ], ballR, maxDist: 22.0, excludeId: "cue")
  if stopped:
    for s in 1..10:
      f = s / 10.0
      scene.particle(pos: [cx + (cast.x - cx) * f, ballY + 0.05, cz + (cast.z - cz) * f], size: 0.11, color: "#FDE047", glow: true)
    scene.ring("ghost_ball", pos: [cast.x, 0.05, cast.z], rot: [1.5708, 0.0, 0.0], radius: ballR, thickness: 0.06, color: "#38BDF8", emissive: 0.85, castShadow: false, material: "neon")
    guideCol = if cast.kind == "body": "#34D399" else: "#F472B6"
    for t in 1..5:
      td = t * 0.68
      scene.particle(pos: [cast.x + cast.targetDx * td, ballY + 0.05, cast.z + cast.targetDz * td], size: 0.10, color: guideCol, glow: true)

  pull = if st.strikeAnim > 0.0: (0.15 - st.strikeAnim * 4.5) else: (0.55 + (aim.power / 100.0) * 1.45)
  cueMid = pull + 3.1
  scene.cylinder("cue_stick", pos: [cx - aim.dirX * cueMid, ballY + 0.32, cz - aim.dirZ * cueMid], rot: [-1.47, aim.angle, 0.0], radius: 0.075, height: 6.2, color: "#C68642", accent: "#6F3818", castShadow: false, material: "wood", roughness: 0.24)
  scene.sphere("cue_tip", pos: [cx - aim.dirX * (pull + 0.08), ballY + 0.05, cz - aim.dirZ * (pull + 0.08)], radius: 0.08, color: "#38BDF8", emissive: 0.45, castShadow: false, material: "matte")

if st.sparkT > 0.0 and st.sparkPts.length > 0:
  scene.particles(st.sparkPts, size: 0.24, color: "#FDE047", glow: true)

scene.overlay(
  title: "🎱 {rm[0]}  |  النقاط: {st.score}  |  المتبقية: {remainingObjs}",
  subtitle: st.msg,
  bar: ["⚡ القوة", aim.power, 100.0, "#F59E0B"],
  stats: [["النقاط", st.score, "#10B981"], ["الضربات", st.shots, "#38BDF8"], ["الكرات المتبقية", remainingObjs, "#FACC15"]]
)
scene.render()
''');
  return ws;
}

// ============================================================================
// 2. PRO 3D PHYSICS BOWLING — Declarative Store + MoveControl + Preset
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
# 🎳 البولينغ الاحترافي ثلاثي الأبعاد 3D
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  frameNum: 1, score: 0, strikes: 0, curveSpin: 0.0, phase: "aim",
  rollTimer: 0.0, burstPts: [], burstT: 0.0,
  msg: "حرّك بإصبعك لتحديد المسار ثم اضغط 🎳 ارمِ الكرة!"
)

world = phys.world("bowling3d", gravity: [0.0, -14.0, 0.0], damping: 0.996, substeps: 6, bounds: [-4.6, 4.6, 0.0, 12.0, -2.5, 27.5])
mv = e3d.moveControl("bowl", ptr, active: st.phase == "aim", scaleX: 2.5, clampX: 2.2, smooth: 10.0)

setupAlley():
  world.reset()
  world.plane("lane", normal: [0.0, 1.0, 0.0], offset: 0.0, restitution: 0.25, friction: 0.08)
  world.sphere("ball", [mv.x, 0.48, 0.0], r: 0.48, mass: 5.8, restitution: 0.55, friction: 0.06, tag: "ball", color: "#EC4899", material: "glossy", roughness: 0.08)
  var idx = 0
  for row in 0..<4:
    rz = 18.5 + row * 0.92
    for col in 0..row:
      world.box("pin_{idx}", [(col - row * 0.5) * 0.98, 0.72, rz], size: [0.42, 1.44, 0.42], mass: 0.85, restitution: 0.62, friction: 0.28, tag: "pin", color: "#F8FAFC", material: "glossy")
      idx += 1

@e3d.once
initAlley():
  setupAlley()

@e3d.on("throw", caption: "🎳 ارمِ الكرة!")
onThrow():
  if st.phase == "aim":
    st.phase = "rolling"
    st.rollTimer = 0.0
    world.setVel("ball", [-st.curveSpin * 0.35, 0.0, 21.5])
    st.msg = "🎳 انطلقت الكرة نحو القوارير!"
    audio.sfx("launch")

@e3d.on("spin", caption: "🌀 تبديل الدوران")
onSpin():
  if st.curveSpin < -0.5:
    st.curveSpin = 0.0
    st.msg = "➡️ رمية مستقيمة بدون دوران"
  else if st.curveSpin < 0.5:
    st.curveSpin = 4.2
    st.msg = "↪️ دوران يميني Hook Spin"
  else:
    st.curveSpin = -4.2
    st.msg = "↩️ دوران يساري Hook Spin"
  audio.sfx("click")

@e3d.on("reset", caption: "🔄 جولة جديدة")
onReset():
  st.reset()
  mv.reset()
  setupAlley()
  st.msg = "مباراة بولينغ جديدة — استهدف القارورة الأولى!"
  audio.sfx("powerup")

if st.phase == "aim":
  world.setPos("ball", [mv.x, 0.48, 0.0])
  world.setVel("ball", [0.0, 0.0, 0.0])

onPinHit(ev: Object):
  audio.tone(420.0, ms: 45, wave: "triangle", volume: 0.55)
  st.burstPts = [[ev.x, 1.1, ev.z], [ev.x + 0.5, 1.8, ev.z + 0.4], [ev.x - 0.5, 1.7, ev.z - 0.3], [ev.x, 2.2, ev.z + 0.6]]
  st.burstT = 0.45

if st.phase == "rolling":
  st.rollTimer += clk.dt
  bNow = world.body("ball")
  if bNow != null and bNow.z < 19.0:
    world.applyForce("ball", [st.curveSpin * 2.4, 0.0, 0.0])
  world.onHit("ball", "pin", onPinHit)
  world.step(clk.dt)
  if st.rollTimer > 2.55:
    var knocked = 0
    var idx = 0
    for row in 0..<4:
      rz = 18.5 + row * 0.92
      for col in 0..row:
        rx = (col - row * 0.5) * 0.98
        pb = world.body("pin_{idx}")
        if pb != null and ((pb.x - rx) * (pb.x - rx) + (pb.z - rz) * (pb.z - rz) > 0.28 or pb.speed > 1.2):
          knocked += 1
        idx += 1
    if knocked >= 10:
      st.strikes += 1
      st.score += 300
      st.msg = "🔥 STRIKE مثالي! أسقطت كل القوارير العشرة! (+300)"
      audio.sfx("success")
    else:
      pts = knocked * 22
      st.score += pts
      st.msg = "🎳 أسقطت {knocked}/10 قوارير (+{pts})"
      audio.sfx("coin")
    st.frameNum = if st.frameNum >= 5: 1 else: st.frameNum + 1
    st.phase = "aim"
    st.rollTimer = 0.0
    setupAlley()

st.burstT = math.max(0.0, st.burstT - clk.dt)

ball = world.body("ball")
bz = if ball != null: ball.z else: 0.0
bx = if ball != null: ball.x else: mv.x

scene = e3d.scene("🎳 البولينغ 3D — جولة {st.frameNum}/5", preset: "alley")
scene.camera(pos: [bx * 0.35, 3.6, if st.phase == "rolling": phys.clamp(bz - 6.8, -5.5, 11.5) else: -5.4], target: [0.0, 0.9, 17.5], fov: 56.0)

scene.plane("alley_floor", pos: [0.0, -0.18, 12.0], size: [18.0, 36.0], color: "#0B1120", gridColor: "#1E293B", gridStep: 3.0, material: "stone", roughness: 0.78)
scene.plane("wood_lane", pos: [0.0, 0.0, 11.5], size: [5.4, 26.5], color: "#C2782E", gridStep: 2.2, material: "wood", roughness: 0.20)
scene.box("gutter_l", pos: [-3.1, 0.25, 11.5], size: [0.45, 0.5, 26.5], color: "#06B6D4", emissive: 0.45, material: "metal", metallic: 0.85, roughness: 0.22)
scene.box("gutter_r", pos: [3.1, 0.25, 11.5], size: [0.45, 0.5, 26.5], color: "#EC4899", emissive: 0.45, material: "metal", metallic: 0.85, roughness: 0.22)
scene.box("back_wall", pos: [0.0, 2.2, 24.5], size: [7.2, 4.4, 0.8], color: "#1E1B4B", accent: "#6366F1", material: "metal", roughness: 0.35)

if st.phase == "aim":
  for k in 1..8:
    az = k * 2.1
    scene.particle(pos: [mv.x + st.curveSpin * 0.015 * az * az * 0.14, 0.28, az], size: 0.16, color: "#38BDF8", glow: true)

if ball != null:
  scene.sphere("ball_mesh", pos: [ball.x, ball.y, ball.z], radius: 0.48, color: "#EC4899", accent: "#F472B6", glow: true, material: "glossy", roughness: 0.08)

for p in world.bodies(tag: "pin"):
  scene.cylinder("pm_{p.id}", pos: [p.x, p.y, p.z], radius: 0.21, height: 1.38, color: "#F8FAFC", accent: "#E2E8F0", material: "glossy", roughness: 0.14)
  scene.ring("ps_{p.id}", pos: [p.x, p.y + 0.34, p.z], rot: [1.5708, 0.0, 0.0], radius: 0.22, thickness: 0.07, color: "#EF4444", emissive: 0.35, material: "glossy")

if st.burstT > 0.0 and st.burstPts.length > 0:
  scene.particles(st.burstPts, size: 0.34, color: "#FDE047", glow: true)

scene.overlay(
  title: "🎳 جولة {st.frameNum}/5  |  النقاط: {st.score}  |  Strikes: {st.strikes}",
  subtitle: st.msg,
  subtitleColor: "#FDE047",
  stats: [["النقاط", st.score, "#F59E0B"], ["Strikes", st.strikes, "#EC4899"], ["الدوران", st.curveSpin, "#38BDF8"]]
)
scene.render()
''');
  return ws;
}

// ============================================================================
// 3. CYBER NEON 3D PINBALL — Declarative Store + onHit + Preset + Overlay
// ============================================================================
QudsWorkspace _buildPinballCyber3D() {
  final ws = QudsWorkspace(name: 'Cyber Neon 3D Pinball');
  ws.writeFile('assets/config.json', '''{
  "game": "Cyber Neon 3D Pinball",
  "engine": "quds:engine3d + quds:physics",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 🪩 بنبول النيون ثلاثي الأبعاد 3D
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(score: 0, ballsLeft: 3, mult: 1, flipLT: 0.0, flipRT: 0.0, hitFlash: 0.0, sparkPts: [])

bumpers = [[-2.2, 5.2, "#EC4899"], [2.2, 5.2, "#38BDF8"], [0.0, 7.6, "#FACC15"], [-2.4, 1.5, "#A855F7"], [2.4, 1.5, "#10B981"]]
world = phys.world("pinball3d", gravity: [0.0, 0.0, -10.5], damping: 0.996, substeps: 6, bounds: [-5.2, 5.2, 0.0, 3.0, -9.2, 10.2])

resetBall():
  world.remove("chrome_ball")
  world.sphere("chrome_ball", [4.3, 0.42, -5.5], r: 0.42, mass: 1.0, restitution: 0.88, friction: 0.02, tag: "ball", color: "#E2E8F0", material: "metal", metallic: 0.95)
  world.setVel("chrome_ball", [-2.4, 0.0, 21.0])

setupTable():
  world.reset()
  for i in 0..<bumpers.length:
    bm = bumpers[i]
    world.sphere("bmp_{i}", [bm[0], 0.48, bm[1]], r: 0.82, mass: 0.0, fixed: true, restitution: 1.25, tag: "bumper", color: bm[2])
  resetBall()

@e3d.once
initTable():
  setupTable()

if e3d.pressed("flipL", caption: "⬅️ مضرب يسار") or (ptr.down and ptr.x < -0.05):
  st.flipLT = 0.16
if e3d.pressed("flipR", caption: "➡️ مضرب يمين") or (ptr.down and ptr.x > 0.05):
  st.flipRT = 0.16

@e3d.on("launch", caption: "🚀 إطلاق الكرة")
onLaunch():
  resetBall()
  audio.sfx("launch")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  setupTable()
  audio.sfx("powerup")

b = world.body("chrome_ball")
if b != null:
  if st.flipLT > 0.0 and b.x > -3.8 and b.x < 0.2 and b.z < -4.2 and b.z > -7.2:
    world.setVel("chrome_ball", [b.vx + 4.8, 0.0, 19.5])
    st.score += 25 * st.mult
    audio.tone(640.0, ms: 40, wave: "square", volume: 0.45)
  if st.flipRT > 0.0 and b.x < 3.8 and b.x > -0.2 and b.z < -4.2 and b.z > -7.2:
    world.setVel("chrome_ball", [b.vx - 4.8, 0.0, 19.5])
    st.score += 25 * st.mult
    audio.tone(680.0, ms: 40, wave: "square", volume: 0.45)

st.flipLT = math.max(0.0, st.flipLT - clk.dt)
st.flipRT = math.max(0.0, st.flipRT - clk.dt)
st.hitFlash = math.max(0.0, st.hitFlash - clk.dt)

onBumper(ev: Object):
  st.score += 100 * st.mult
  st.mult = phys.clamp(st.mult + 1, 1, 8).toInt()
  st.hitFlash = 0.22
  st.sparkPts = [[ev.x, 0.9, ev.z], [ev.x + 0.5, 1.3, ev.z + 0.4], [ev.x - 0.5, 1.2, ev.z - 0.4]]
  audio.sfx("coin")

world.onHit("bumper", onBumper)
world.step(clk.dt)
world.keepY(0.42)

bAfter = world.body("chrome_ball")
if bAfter != null and bAfter.z < -8.2 and bAfter.x.abs() < 2.2:
  st.ballsLeft -= 1
  st.mult = 1
  audio.sfx("hit")
  if st.ballsLeft <= 0:
    st.ballsLeft = 3
    st.score = 0
  resetBall()

stage = phys.clamp((st.score / 1500.0).floor() + 1.0, 1.0, 5.0).toInt()

scene = e3d.scene("🪩 بنبول النيون 3D — مستوى {stage}/5", preset: "pinball")
if st.hitFlash > 0.0:
  scene.shake(st.hitFlash * 2.2)
scene.camera(pos: [0.0, 15.8, -14.2], target: [0.0, 0.0, 0.8], fov: 54.0)

scene.plane("playfield", pos: [0.0, 0.0, 0.5], size: [10.6, 20.0], color: "#0B1120", gridColor: "#312E81", gridStep: 2.0, material: "glass", roughness: 0.14)
scene.box("wall_l", pos: [-5.5, 0.55, 0.5], size: [0.6, 1.1, 20.6], color: "#38BDF8", emissive: 0.42, material: "metal", metallic: 0.85, roughness: 0.20)
scene.box("wall_r", pos: [5.5, 0.55, 0.5], size: [0.6, 1.1, 20.6], color: "#EC4899", emissive: 0.42, material: "metal", metallic: 0.85, roughness: 0.20)
scene.box("wall_t", pos: [0.0, 0.55, 10.5], size: [11.6, 1.1, 0.6], color: "#A855F7", emissive: 0.42, material: "metal", metallic: 0.85, roughness: 0.20)

for i in 0..<bumpers.length:
  bm = bumpers[i]
  em = if st.hitFlash > 0.0: 0.90 else: 0.35
  scene.cylinder("bm_c_{i}", pos: [bm[0], 0.45, bm[1]], radius: 0.82, height: 0.72, color: bm[2], emissive: em, material: "glossy", roughness: 0.14)
  scene.ring("bm_r_{i}", pos: [bm[0], 0.86, bm[1]], rot: [1.5708, 0.0, 0.0], radius: 0.84, thickness: 0.09, color: "#FDE047", emissive: 0.65, material: "metal", metallic: 0.9)

scene.box("flip_l", pos: [-2.1, 0.42, -5.8], rot: [0.0, if st.flipLT > 0.0: -0.45 else: 0.38, 0.0], size: [3.2, 0.52, 0.46], color: "#38BDF8", emissive: 0.45, material: "metal", metallic: 0.78, roughness: 0.18)
scene.box("flip_r", pos: [2.1, 0.42, -5.8], rot: [0.0, if st.flipRT > 0.0: 0.45 else: -0.38, 0.0], size: [3.2, 0.52, 0.46], color: "#EC4899", emissive: 0.45, material: "metal", metallic: 0.78, roughness: 0.18)

if bAfter != null:
  scene.sphere("ball_3d", pos: [bAfter.x, 0.44, bAfter.z], radius: 0.42, color: "#E2E8F0", accent: "#FFFFFF", glow: true, material: "metal", metallic: 0.95, roughness: 0.06)

if st.hitFlash > 0.0 and st.sparkPts.length > 0:
  scene.particles(st.sparkPts, size: 0.30, color: "#FDE047", glow: true)

scene.overlay(
  title: "🪩 النقاط: {st.score}  |  المضاعف: x{st.mult}  |  الكرات: {st.ballsLeft}",
  subtitle: "المس يسار/يمين الشاشة أو الأزرار لتفعيل المضارب!",
  subtitleColor: "#38BDF8",
  stats: [["النقاط", st.score, "#EC4899"], ["المضاعف", "x{st.mult}", "#FACC15"], ["الكرات", st.ballsLeft, "#38BDF8"]]
)
scene.render()
''');
  return ws;
}

// ============================================================================
// 4. CANYON SKY GOLF 3D — AimControl + Body Materials + Canyon Preset
// ============================================================================
QudsWorkspace _buildCanyonGolf3D() {
  final ws = QudsWorkspace(name: 'Canyon Sky Golf 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Canyon Sky Golf 3D",
  "engine": "quds:engine3d + quds:physics",
  "holes": 5
}''');
  ws.writeFile('main.quds', r'''
# ⛳ غولف الوادي ثلاثي الأبعاد 3D — 5 حفر بسموات متغيرة، فيزياء رياح، و3 كاميرات احترافية!
use quds:engine3d as e3d
use quds:game as game
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  hole: 1, strokes: 0, score: 0, camMode: 0,
  msg: "⛳ الحفرة 1 · هضبة الفجر (Par 2): اسحب للتصويب واضغط ⛳ للضرب نحو الراية!"
)
world = phys.world("canyon_golf3d", gravity: [0.0, 0.0, 0.0], damping: 0.978, substeps: 6, bounds: [-4.6, 4.6, 0.0, 4.0, -7.8, 8.2])

holeMeta(h: int) -> List:
  # [title, preset, par, windX, story]
  if h == 1:
    return ["الحفرة 1 · هضبة الفجر", "meadow", 2, 0.0, "«صباح هادئ بلا رياح — فرصة ذهبية لضربة Hole-in-One!»"]
  if h == 2:
    return ["الحفرة 2 · صخور الأخدود", "canyon", 3, 0.55, "«رياح شرقية خفيفة — استغل الجدار الصخري للارتداد نحو الحفرة!»"]
  if h == 3:
    return ["الحفرة 3 · ممر الغروب", "sunset", 3, -0.75, "«غروب ساحر مع نسيم غربي — صوّب يمين الراية قليلاً لتعويض الرياح!»"]
  if h == 4:
    return ["الحفرة 4 · البوابة المتحركة", "twilight", 4, 0.65, "«شفق أرجواني — راقب توقيت البوابة الخشبية قبل إطلاق ضربتك!»"]
  return ["الحفرة 5 · قمة السحاب الملكية", "adventure", 4, -0.95, "«الحفرة الختامية! احذر المصد المعدني المرتد في منتصف المسار!»"]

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
  world.sphere("gball", [0.0, 0.30, -6.0], r: 0.30, mass: 1.0, restitution: 0.84, friction: 0.05, tag: "ball", color: "#F8FAFC", material: "glossy", roughness: 0.12)
  if h >= 2:
    world.box("blk_1", [-1.6, 0.45, 0.5], size: [2.4, 0.9, 0.8], mass: 0.0, fixed: true, restitution: 0.88, tag: "wall", color: "#B45309", material: "stone", roughness: 0.78)
  if h >= 3:
    world.box("blk_2", [1.8, 0.45, 3.2], size: [2.4, 0.9, 0.8], mass: 0.0, fixed: true, restitution: 0.88, tag: "wall", color: "#B45309", material: "stone", roughness: 0.78)
  if h >= 4:
    world.box("gate", [0.0, 0.45, -1.6], size: [2.8, 0.9, 0.65], mass: 0.0, fixed: true, restitution: 0.92, tag: "gate", color: "#D97706", material: "wood", roughness: 0.32)
  if h == 5:
    world.sphere("bumper_c", [0.0, 0.45, 3.8], r: 0.95, mass: 0.0, fixed: true, restitution: 1.15, tag: "wall", color: "#EF4444", material: "metal", metallic: 0.85)

@e3d.once
initCourse():
  setupHole(st.hole)

stopped = world.allStopped(threshold: 0.14, sleep: true)
aim = e3d.aimControl("golf", ptr, active: stopped, sensitivity: 2.3, defaultPower: 68.0, powerDrag: false, pullToShoot: 0.0)

@e3d.on("putt", caption: "⛳ اضرب الكرة")
onPutt():
  if stopped:
    spd = 5.5 + (aim.power / 100.0) * 14.5
    world.setVel("gball", aim.vector(spd))
    st.strokes += 1
    st.msg = "⛳ ضربة #{st.strokes} بقوة {aim.power.round()}%"
    audio.tone(360.0, ms: 40, wave: "triangle", volume: 0.5)

@e3d.on("pow", caption: "⚡ القوة")
onPow():
  aim.cyclePower([38.0, 70.0, 100.0])
  audio.sfx("click")

@e3d.on("cam", caption: "📷 كاميرا")
onCam():
  st.camMode = (st.camMode + 1) % 3
  st.msg = if st.camMode == 0: "📷 كاميرا احترافية خلف الكرة" else if st.camMode == 1: "📷 استعراض جوي شامل للحفرة" else: "📷 كاميرا منخفضة دقيقة للتصويب"
  audio.sfx("click")

@e3d.on("next", caption: "⏭️ التالية")
onNext():
  st.hole = if st.hole >= 5: 1 else: st.hole + 1
  st.strokes = 0
  aim.setAngle(0.0)
  setupHole(st.hole)
  hmN = holeMeta(st.hole)
  st.msg = "{hmN[0]} — {hmN[4]}"
  audio.sfx("levelup")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  aim.reset()
  setupHole(1)
  audio.sfx("powerup")

hm = holeMeta(st.hole)
windX = hm[3]

if st.hole >= 4:
  world.setPos("gate", [math.sin(clk.t * 1.9) * 2.5, 0.45, -1.6])

# Subtle real crosswind force while ball is rolling!
if not stopped and windX != 0.0:
  world.applyForce("gball", [windX * 1.35, 0.0, 0.0])

onBounce(ev: Object):
  audio.tone(220.0, ms: 30, wave: "sine", volume: 0.35)

world.onHit(onBounce, minImpact: 0.6)
world.step(clk.dt)
world.keepY(0.30)

hp = holePos(st.hole)
gb = world.body("gball")
if gb != null and gb.speed < 8.5 and world.inZones([hp], r: 0.68, tag: "ball").length > 0:
  par = hm[2]
  rank = if st.strokes == 1: "🏆 ضربة أسطورية (Hole-in-One)!" else if st.strokes < par: "🦅 إيغل / بيردي رائع!" else if st.strokes == par: "✨ بار مثالي (Par)!" else: "✅ في الحفرة!"
  bonus = math.max(120, 520 - st.strokes * 65)
  st.score += bonus
  st.hole = if st.hole >= 5: 1 else: st.hole + 1
  st.strokes = 0
  aim.setAngle(0.0)
  setupHole(st.hole)
  st.msg = "{rank} +{bonus} — الحفرة {st.hole}/5"
  audio.sfx("success")

bx = if gb != null: gb.x else: 0.0
bz = if gb != null: gb.z else: -6.0

scene = e3d.scene("⛳ غولف الوادي 3D — {hm[0]}", preset: hm[1])
if st.camMode == 0:
  scene.camera(pos: [bx * 0.55 - aim.dirX * 5.2, 6.0, bz - aim.dirZ * 6.8], target: [bx + aim.dirX * 3.5, 0.5, bz + aim.dirZ * 3.5], fov: 56.0)
else if st.camMode == 1:
  scene.camera(pos: [math.sin(clk.t * 0.35) * 3.2, 16.2, -12.4], target: [0.0, 0.4, 1.2], fov: 54.0)
else:
  scene.camera(pos: [bx - aim.dirX * 3.4, 2.35, bz - aim.dirZ * 3.8], target: [bx + aim.dirX * 5.0, 0.55, bz + aim.dirZ * 5.0], fov: 60.0)

# Dynamic golden sun highlight over fairway & glowing hole beacon light
scene.light(pos: [hp[0], 4.2, hp[1]], color: "#FDE047", intensity: 1.7, radius: 16.0)
scene.light(pos: [bx, 3.2, bz - 1.5], color: "#FEF9C3", intensity: 1.2, radius: 12.0)

# Scenic canyon abyss + sculpted sandstone rock pillars + cliffside pine trees
scene.plane("canyon_abyss", pos: [0.0, -3.8, 0.0], size: [66.0, 66.0], color: "#451A03", gridColor: "#78350F", gridStep: 5.0, material: "stone", roughness: 0.88)
scene.box("mesa_l1", pos: [-11.5, -1.0, 4.0], size: [4.8, 7.6, 5.2], color: "#9A3412", material: "stone", castShadow: false)
scene.box("mesa_r1", pos: [11.8, -0.4, 7.0], size: [5.2, 8.8, 5.0], color: "#7C2D12", material: "stone", castShadow: false)
scene.box("mesa_b1", pos: [-6.5, -0.8, 16.5], size: [6.4, 9.2, 4.6], color: "#92400E", material: "stone", castShadow: false)
scene.box("mesa_b2", pos: [7.5, -0.2, 17.5], size: [6.8, 10.4, 4.8], color: "#78350F", material: "stone", castShadow: false)
game.tree(scene, "c_tree_1", pos: [-6.6, -0.2, -3.5], scale: [1.1, 1.1, 1.1], color: "#15803D")
game.tree(scene, "c_tree_2", pos: [6.8, -0.2, 2.2], scale: [1.25, 1.25, 1.25], color: "#166534")
game.tree(scene, "c_tree_3", pos: [-6.4, -0.2, 7.4], scale: [1.0, 1.0, 1.0], color: "#15803D")

# Lush putting green fairway & carved sandstone canyon borders
scene.plane("fairway", pos: [0.0, 0.0, 0.2], size: [9.4, 16.2], color: "#1B8A43", gridStep: 2.0, material: "grass", roughness: 0.82)
scene.box("tee_pad", pos: [0.0, 0.02, -6.0], size: [2.2, 0.04, 1.2], color: "#166534", castShadow: false, material: "felt")
scene.box("edge_l", pos: [-4.85, 0.35, 0.2], size: [0.45, 0.7, 16.6], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)
scene.box("edge_r", pos: [4.85, 0.35, 0.2], size: [0.45, 0.7, 16.6], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)
scene.box("edge_b", pos: [0.0, 0.35, -8.05], size: [10.1, 0.7, 0.45], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)
scene.box("edge_t", pos: [0.0, 0.35, 8.45], size: [10.1, 0.7, 0.45], color: "#C26D27", accent: "#8A4614", material: "stone", roughness: 0.78)

# Cup, Brass Rim, Flagpole & Wind-Reactive Pennant
wSign = if windX < 0.0: -1.0 else: 1.0
scene.cylinder("cup", pos: [hp[0], 0.02, hp[1]], radius: 0.54, height: 0.04, color: "#020617", accent: "#020617", castShadow: false, material: "matte")
scene.ring("cup_rim", pos: [hp[0], 0.05, hp[1]], rot: [1.5708, 0.0, 0.0], radius: 0.56, thickness: 0.07, color: "#FACC15", emissive: 0.45, castShadow: false, material: "metal", metallic: 0.88)
scene.cylinder("pole", pos: [hp[0], 1.80, hp[1]], radius: 0.06, height: 3.6, color: "#E2E8F0", material: "metal", metallic: 0.85, roughness: 0.20)
scene.box("flag", pos: [hp[0] + wSign * 0.56, 3.10, hp[1] + math.sin(clk.t * 7.0) * 0.16], size: [1.08, 0.66, 0.08], color: "#EF4444", emissive: 0.28, material: "felt", roughness: 0.78)

# Drifting wind particles across the canyon when crosswind is active
if windX != 0.0:
  for wi in 0..<4:
    wx = ((clk.t * windX * 4.5 + wi * 2.4) % 9.0) - 4.5
    scene.particle(pos: [wx, 1.4 + (wi % 2) * 0.8, -3.5 + wi * 3.2], size: 0.12, color: "#E0F2FE", glow: false)

if stopped:
  for i in 1..8:
    d = i * 0.78
    scene.particle(pos: [bx + aim.dirX * d, 0.35, bz + aim.dirZ * d], size: 0.14, color: "#FDE047", glow: true)

scene.attach(world, glowTags: ["ball"])
wTxt = if windX == 0.0: "هادئة" else if windX > 0.0: "شرقية ➔" else: "غربية ⬅"
scene.overlay(
  title: "⛳ {hm[0]} (Par {hm[2]})  |  الضربات: {st.strokes}  |  النقاط: {st.score}",
  subtitle: st.msg,
  subtitleColor: "#FDE047",
  bar: ["⚡ القوة", aim.power, 100.0, "#22C55E"],
  stats: [["الرياح", wTxt, "#38BDF8"], ["الضربات", "{st.strokes} / Par {hm[2]}", "#FACC15"], ["النقاط", st.score, "#22C55E"]]
)
scene.render()
''');
  return ws;
}

// ============================================================================
// 5. 3D PHYSICS SUMO ARENA — Declarative Store + onHit + Arena Preset
// ============================================================================
QudsWorkspace _buildArenaSumo3D() {
  final ws = QudsWorkspace(name: '3D Physics Sumo Arena');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Physics Sumo Arena",
  "engine": "quds:engine3d + quds:physics",
  "rounds": 5
}''');
  ws.writeFile('main.quds', r'''
# 🤖 مصارعة الكرات الفيزيائية 3D
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(round: 1, score: 0, kos: 0, dashEnergy: 100.0, shockPts: [], shockT: 0.0, msg: "وجّه كرتك بإصبعك وادفع الخصوم خارج الحلبة!")

arenaR = 7.4 - (st.round - 1) * 0.35
world = phys.world("sumo3d", gravity: [0.0, 0.0, 0.0], damping: 0.972, substeps: 6)

spawnRound(r: int):
  world.reset()
  world.sphere("hero", [0.0, 0.65, -3.4], r: 0.65, mass: 1.5, restitution: 1.12, friction: 0.04, tag: "hero", color: "#38BDF8", material: "glossy", roughness: 0.10)
  count = 2 + r
  enemyCols = ["#F43F5E", "#F59E0B", "#A855F7", "#EC4899", "#EF4444", "#FB7185", "#F97316"]
  for i in 0..<count:
    ang = (i / count) * 6.28318 + 0.4
    m = if i == 0 and r >= 3: 2.2 else: 1.15
    rad = if i == 0 and r >= 3: 0.80 else: 0.60
    world.sphere("bot_{i}", [math.cos(ang) * 3.8, rad, math.sin(ang) * 3.8 + 1.0], r: rad, mass: m, restitution: 1.12, friction: 0.04, tag: "bot", color: enemyCols[i % enemyCols.length], material: "glossy", roughness: 0.12)

@e3d.once
initArena():
  spawnRound(st.round)

@e3d.on("dash", caption: "⚡ اندفاع تيربو!")
onDash():
  if world.body("hero") != null and st.dashEnergy >= 35.0:
    dx = if ptr.x.abs() + ptr.y.abs() > 0.08: ptr.x else: 0.0
    dz = if ptr.x.abs() + ptr.y.abs() > 0.08: ptr.y else: 1.0
    dl = math.sqrt(dx * dx + dz * dz)
    world.applyImpulse("hero", [(dx / dl) * 24.0, 0.0, (dz / dl) * 24.0])
    st.dashEnergy -= 35.0
    audio.sfx("laser")

@e3d.on("reset", caption: "🔄 إعادة الحلبة")
onReset():
  st.reset()
  spawnRound(1)
  audio.sfx("powerup")

st.dashEnergy = math.min(100.0, st.dashEnergy + clk.dt * 24.0)

hero = world.body("hero")
if hero != null and ptr.down:
  world.applyForce("hero", [ptr.x * 32.0, 0.0, ptr.y * 32.0])

for bt in world.bodies(tag: "bot"):
  if hero != null:
    dx = hero.x - bt.x
    dz = hero.z - bt.z
    dist = math.sqrt(dx * dx + dz * dz) + 0.001
    pull = 11.5 + st.round * 2.1
    world.applyForce(bt.id, [(dx / dist) * pull, 0.0, (dz / dist) * pull])
  if math.sqrt(bt.x * bt.x + bt.z * bt.z) > arenaR * 0.72:
    world.applyForce(bt.id, [-bt.x * 2.2, 0.0, -bt.z * 2.2])

onClash(ev: Object):
  st.shockPts = [[ev.x, 0.9, ev.z], [ev.x + 0.45, 1.3, ev.z + 0.3], [ev.x - 0.45, 1.2, ev.z - 0.3]]
  st.shockT = 0.25
  audio.tone(310.0, ms: 40, wave: "sawtooth", volume: 0.45)

world.onHit(onClash, minImpact: 1.8)
world.step(clk.dt)
st.shockT = math.max(0.0, st.shockT - clk.dt)

var aliveBots = 0
for bt in world.bodies(tag: "bot"):
  if bt.x * bt.x + bt.z * bt.z > arenaR * arenaR:
    world.remove(bt.id)
    st.kos += 1
    st.score += 200
    st.msg = "💥 إقصاء خصم خارج الحلبة! +200"
    audio.sfx("coin")
  else:
    aliveBots += 1

hNow = world.body("hero")
if hNow != null and hNow.x * hNow.x + hNow.z * hNow.z > arenaR * arenaR:
  st.score = math.max(0, st.score - 100)
  st.msg = "⚠️ سقطت من الحلبة! أُعيدت الجولة"
  spawnRound(st.round)
  audio.sfx("hit")
else if aliveBots == 0:
  st.score += 400
  st.round = if st.round >= 5: 1 else: st.round + 1
  spawnRound(st.round)
  st.msg = "🏆 فوز ساحق! الجولة {st.round}/5"
  audio.sfx("success")

scene = e3d.scene("🤖 مصارعة الكرات 3D — جولة {st.round}/5", preset: "arena")
if st.shockT > 0.0:
  scene.shake(st.shockT * 2.4)
scene.camera(pos: [0.0, 12.8, -12.6], target: [0.0, 0.3, 0.2], fov: 54.0)

scene.plane("void_grid", pos: [0.0, -3.2, 0.0], size: [55.0, 55.0], color: "#030712", gridColor: "#1E293B", gridStep: 4.0, material: "matte")
scene.cylinder("sumo_platform", pos: [0.0, -0.35, 0.0], radius: arenaR, height: 0.70, color: "#1E293B", accent: "#334155", segments: 18, material: "marble", roughness: 0.24)
scene.ring("outer_ring", pos: [0.0, 0.06, 0.0], rot: [1.5708, 0.0, 0.0], radius: arenaR, thickness: 0.20, color: "#F43F5E", emissive: 0.85, segments: 20, castShadow: false, material: "neon")
scene.ring("inner_ring", pos: [0.0, 0.05, 0.0], rot: [1.5708, 0.0, 0.0], radius: arenaR * 0.48, thickness: 0.12, color: "#38BDF8", emissive: 0.55, segments: 18, castShadow: false, material: "neon")

scene.attach(world, glowTags: ["hero"])
if st.shockT > 0.0 and st.shockPts.length > 0:
  scene.particles(st.shockPts, size: 0.32, color: "#FDE047", glow: true)

scene.overlay(
  title: "🤖 جولة {st.round}/5  |  النقاط: {st.score}  |  الإقصاءات: {st.kos}",
  subtitle: st.msg,
  subtitleColor: "#38BDF8",
  bar: ["⚡ طاقة التيربو", st.dashEnergy, 100.0, "#38BDF8"],
  stats: [["النقاط", st.score, "#38BDF8"], ["الإقصاءات", st.kos, "#F43F5E"], ["الخصوم المتبقون", aliveBots, "#FACC15"]]
)
scene.render()
''');
  return ws;
}
