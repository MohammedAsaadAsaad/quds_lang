/// Five Brand-New Flagship 2D Physics Games written 100% in interpreted Quds
/// powered by `quds:physics` (rigid-body collisions, `world.sphereCast`,
/// `world.allStopped`, `phys.ballisticArc`), `quds:viz` GPU primitives, and
/// `quds:audio`:
///
/// 1. `game_2d_pro_billiards_8ball` — 🎱 بلياردو 8-Ball الاحترافي 2D (فيزياء)
/// 2. `game_2d_air_hockey_pro`      — 🏒 هوكي الهواء الفيزيائي 2D
/// 3. `game_2d_angry_catapult`      — 🏹 المنجنيق وهدم القلاع الفيزيائي 2D
/// 4. `game_2d_ragdoll_basket`      — 🏀 كرة السلة الفيزيائية الاحترافية 2D
/// 5. `game_2d_carrom_masters`      — 🪙 كيرم الفيزياء الملكي 2D
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

/// All 5 new 2D `quds:physics` flagship games registered in Games Hub.
List<StudioProjectTemplate> get physicsPro2dGameTemplates => [
      StudioProjectTemplate(
        id: 'game_2d_pro_billiards_8ball',
        nameAr: '🎱 بلياردو 8-Ball الاحترافي 2D (فيزياء)',
        nameEn: '🎱 Pro 8-Ball Physics Billiards 2D',
        subtitleAr:
            'طاولة بطولة خشبية بفيزياء quds:physics · شعاع Ghost-Ball، ارتداد الحواف، وعصا سحب متحركة',
        subtitleEn:
            'Championship 2D billiards powered by quds:physics · Ghost-Ball sphereCast, bank preview & animated cue',
        icon: Icons.sports_baseball_rounded,
        accentColor: const Color(0xFF10B981),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.defensePhysics,
        stagesCount: 5,
        builder: _buildProBilliards2D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_air_hockey_pro',
        nameAr: '🏒 هوكي الهواء الفيزيائي 2D',
        nameEn: '🏒 Pro Physics Air Hockey 2D',
        subtitleAr:
            'فيزياء تصادم فائقة السرعة بـ quds:physics · خصم ذكي متدرج، ذيل نيون وشرر التصادم',
        subtitleEn:
            '60fps quds:physics elastic puck collisions, adaptive AI striker, neon trails & 5 league tiers',
        icon: Icons.sports_hockey_rounded,
        accentColor: const Color(0xFF38BDF8),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.arcadeMind,
        stagesCount: 5,
        builder: _buildAirHockeyPro2D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_angry_catapult',
        nameAr: '🏹 المنجنيق وهدم القلاع الفيزيائي 2D',
        nameEn: '🏹 Physics Fortress Catapult 2D',
        subtitleAr:
            'اسحب وأطلق الصخور والقنابل بمسار ballisticArc لتهدم قلاعاً فيزيائية متكاملة في 5 مراحل',
        subtitleEn:
            'Slingshot rigid-body fortress destruction powered by quds:physics & live ballisticArc preview',
        icon: Icons.castle_rounded,
        accentColor: const Color(0xFFF97316),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.defensePhysics,
        stagesCount: 5,
        builder: _buildAngryCatapult2D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_ragdoll_basket',
        nameAr: '🏀 كرة السلة الفيزيائية الاحترافية 2D',
        nameEn: '🏀 Pro Physics Trick-Shot Basketball 2D',
        subtitleAr:
            'ارتداد واقعي عن اللوح والحلقة بفيزياء quds:physics · مسار قطع مكافئ، رياح وسلاسل Swish',
        subtitleEn:
            'Realistic rim & backboard bounce physics, parabolic aim guide, wind & 5 arena challenges',
        icon: Icons.sports_basketball_rounded,
        accentColor: const Color(0xFFF59E0B),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.arcadeMind,
        stagesCount: 5,
        builder: _buildBasketballPro2D,
      ),
      StudioProjectTemplate(
        id: 'game_2d_carrom_masters',
        nameAr: '🪙 كيرم الفيزياء الملكي 2D',
        nameEn: '🪙 Royal Physics Carrom Board 2D',
        subtitleAr:
            'لوح كيرم خشبي فاخر بفيزياء quds:physics · حجر الضرب، الأقراص والملكة الحمراء بـ 5 طاولات',
        subtitleEn:
            'Authentic wooden Carrom board with quds:physics multi-coin collisions, Red Queen & 5 tables',
        icon: Icons.toll_rounded,
        accentColor: const Color(0xFFD97706),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.boardStrategy,
        stagesCount: 5,
        builder: _buildCarromMasters2D,
      ),
    ];

// ============================================================================
// 1. PRO 8-BALL PHYSICS BILLIARDS 2D — Championship Wood & Emerald Felt
// ============================================================================
QudsWorkspace _buildProBilliards2D() {
  final ws = QudsWorkspace(name: 'Pro 8-Ball Physics Billiards 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro 8-Ball Physics Billiards 2D",
  "engine": "quds:physics + quds:viz",
  "stages": 5,
  "pockets": 6
}''');
  ws.writeFile('main.quds', r'''
# 🎱 بلياردو 8-Ball الاحترافي 2D (Pro 8-Ball Physics Billiards)
# محرك فيزياء quds:physics حقيقي + شعاع Ghost-Ball + عصا سحب متحركة وتأثيرات بصرية
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next", label: "⏭️ الطاولة التالية")
resetBtn = viz.button("reset", label: "🔄 إعادة الطاولة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var shots = viz.state("shots", 0)
var combo = viz.state("combo", 0)
var aiming = viz.state("aiming", false)
var aimAng = viz.state("aimAng", 1.570796)
var aimPow = viz.state("aimPow", 0.0)
var strikeT = viz.state("strikeT", 0.0)
var trail = viz.state("trail", [])
var rings = viz.state("rings", [])
var msg = viz.state("msg", "اسحب للخلف من أي مكان للتصويب وأفلت لضرب الكرة البيضاء!")
var initDone = viz.state("init", false)

# Championship table interior bounds: X in [-4.4, 4.4], Y in [-6.8, 6.8]
halfW = 4.4
halfH = 6.8
ballR = 0.34

pockets = [
  [-4.35, -6.75], [4.35, -6.75],
  [-4.50, 0.0],   [4.50, 0.0],
  [-4.35, 6.75],  [4.35, 6.75]
]

ballPalette = [
  "#FACC15", "#2563EB", "#EF4444", "#7C3AED",
  "#F97316", "#16A34A", "#991B1B", "#111827", "#0EA5E9"
]

world = phys.world(
  "billiards2d_pro",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.984,
  substeps: 8,
  bounds: [-halfW, halfW, -halfH, halfH, -1.0, 1.0]
)

setupTable(st: int):
  world.reset()
  world.sphere("cue", [0.0, -3.6, 0.0], radius: ballR, mass: 1.0, restitution: 0.95, friction: 0.04, tag: "cue", color: "#F8FAFC")
  if st == 1:
    # Classic Pro 6-ball + 8-ball rack
    pts = [
      [0.0, 1.8],
      [-0.38, 2.48], [0.38, 2.48],
      [-0.76, 3.16], [0.0, 3.16], [0.76, 3.16],
      [0.0, 3.84]
    ]
    for i in 0..<pts.length:
      col = if i == 4: "#111827" else: ballPalette[i]
      tag = if i == 4: "eight" else: "obj"
      world.sphere("b{i}", [pts[i][0], pts[i][1], 0.0], radius: ballR, mass: 1.0, restitution: 0.95, friction: 0.04, tag: tag, color: col)
  else if st == 2:
    # Full 9-Ball Diamond Rack!
    pts = [
      [0.0, 1.3],
      [-0.38, 1.98], [0.38, 1.98],
      [-0.76, 2.66], [0.0, 2.66], [0.76, 2.66],
      [-0.38, 3.34], [0.38, 3.34],
      [0.0, 4.02]
    ]
    for i in 0..<pts.length:
      col = if i == 4: "#111827" else: ballPalette[i % ballPalette.length]
      tag = if i == 4: "eight" else: "obj"
      world.sphere("b{i}", [pts[i][0], pts[i][1], 0.0], radius: ballR, mass: 1.0, restitution: 0.95, friction: 0.04, tag: tag, color: col)
  else if st == 3:
    # Corner Pocket Lineup
    pts = [
      [-3.1, 5.2], [3.1, 5.2], [-3.2, 0.2], [3.2, 0.2],
      [0.0, 2.6], [-1.5, 3.9], [1.5, 3.9]
    ]
    for i in 0..<pts.length:
      col = if i == 4: "#111827" else: ballPalette[i]
      tag = if i == 4: "eight" else: "obj"
      world.sphere("b{i}", [pts[i][0], pts[i][1], 0.0], radius: ballR, mass: 1.0, restitution: 0.95, friction: 0.04, tag: tag, color: col)
  else if st == 4:
    # Bank-Shot Twins
    pts = [
      [-2.2, 1.8], [-1.4, 1.8], [1.4, 1.8], [2.2, 1.8],
      [0.0, 3.4], [-1.6, 5.0], [1.6, 5.0]
    ]
    for i in 0..<pts.length:
      col = if i == 4: "#111827" else: ballPalette[i]
      tag = if i == 4: "eight" else: "obj"
      world.sphere("b{i}", [pts[i][0], pts[i][1], 0.0], radius: ballR, mass: 1.0, restitution: 0.95, friction: 0.04, tag: tag, color: col)
  else:
    # Grand Championship Star
    pts = [
      [0.0, 1.2], [-0.9, 2.0], [0.9, 2.0],
      [-1.8, 3.2], [0.0, 2.9], [1.8, 3.2],
      [-0.9, 4.4], [0.9, 4.4]
    ]
    for i in 0..<pts.length:
      col = if i == 4: "#111827" else: ballPalette[i]
      tag = if i == 4: "eight" else: "obj"
      world.sphere("b{i}", [pts[i][0], pts[i][1], 0.0], radius: ballR, mass: 1.0, restitution: 0.95, friction: 0.04, tag: tag, color: col)

if not initDone:
  setupTable(stage)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  shots = 0
  combo = 0
  aiming = false
  trail = []
  rings = []
  setupTable(stage)
  msg = "تمت إعادة ترتيب الكرات — صوّب واسحب للخلف!"
  audio.sfx("powerup")

if nextBtn > lastNext:
  lastNext = nextBtn
  stage = if stage >= 5: 1 else: stage + 1
  shots = 0
  combo = 0
  aiming = false
  trail = []
  rings = []
  setupTable(stage)
  msg = "🎱 الطاولة {stage}/5 جاهزة!"
  audio.sfx("levelup")

dt = phys.clamp(clk.dt, 0.005, 0.04)
stopped = world.allStopped(threshold: 0.14, sleep: true)
cue = world.body("cue")

if stopped and cue != null:
  if ptr.down:
    aiming = true
    # Pull back away from cue ball to aim forward (slingshot feel!)
    dx = cue.x - ptr.x
    dy = cue.y - ptr.y
    dist = math.sqrt(dx * dx + dy * dy)
    if dist > 0.15:
      aimAng = math.atan2(dy, dx)
      aimPow = phys.clamp((dist - 0.25) / 3.8, 0.12, 1.0)
  else if aiming:
    aiming = false
    if aimPow > 0.14:
      spd = 5.0 + aimPow * 17.5
      world.setVel("cue", [math.cos(aimAng) * spd, math.sin(aimAng) * spd, 0.0])
      shots = shots + 1
      strikeT = 0.22
      trail = []
      msg = "💥 ضربة بقوة {(aimPow * 100.0).round()}%!"
      audio.tone(240.0 + aimPow * 260.0, ms: 50, wave: "triangle", volume: 0.55)

if strikeT > 0.0:
  strikeT = math.max(0.0, strikeT - dt)

evs = world.step(dt)
for ev in evs:
  if ev.impact > 0.65:
    if ev.tagB == "cushion":
      audio.tone(170.0, ms: 28, wave: "sine", volume: 0.3)
      rings.add([ev.x, ev.y, 0.18, "#34D399"])
    else:
      audio.tone(540.0 + phys.clamp(ev.impact * 30.0, 0.0, 320.0), ms: 25, wave: "triangle", volume: 0.45)
      rings.add([ev.x, ev.y, 0.16, "#FDE047"])

# Update cue motion trail
cueNow = world.body("cue")
if cueNow != null and cueNow.speed > 1.5:
  trail.add([cueNow.x, cueNow.y])
  if trail.length > 14:
    var nt = []
    for ti in 1..<trail.length:
      nt.add(trail[ti])
    trail = nt

# Check all 6 pockets
var remObj = 0
var scratched = false
for b in world.bodies():
  var sunk = false
  for pk in pockets:
    pdx = b.x - pk[0]
    pdy = b.y - pk[1]
    if pdx * pdx + pdy * pdy < 0.68 * 0.68:
      sunk = true
      rings.add([pk[0], pk[1], 0.25, "#FACC15"])
  if sunk:
    if b.id == "cue":
      scratched = true
    else:
      world.remove(b.id)
      combo = combo + 1
      pts = if b.tag == "eight": 300 else: (120 + combo * 35)
      score = score + pts
      msg = "✨ كرة في الجيب! +{pts} (سلسلة x{combo})"
      audio.sfx("coin")
  else if b.id != "cue":
    remObj = remObj + 1

if scratched:
  world.setPos("cue", [0.0, -3.6, 0.0])
  world.setVel("cue", [0.0, 0.0, 0.0])
  combo = 0
  score = math.max(0, score - 50)
  msg = "⚠️ خطأ: سقطت الكرة البيضاء! أُعيدت لنقطة البداية (-50)"
  audio.sfx("hit")

if remObj == 0:
  score = score + 500
  stage = if stage >= 5: 1 else: stage + 1
  shots = 0
  setupTable(stage)
  msg = "🏆 مسحت الطاولة بالكامل! +500 — طاولة {stage}/5"
  audio.sfx("success")

# Animate spark rings
var nextRings = []
for rg in rings:
  nr = rg[2] + dt * 3.4
  if nr < 1.15:
    nextRings.add([rg[0], rg[1], nr, rg[3]])
rings = nextRings

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("shots", shots)
viz.setState("combo", combo)
viz.setState("aiming", aiming)
viz.setState("aimAng", aimAng)
viz.setState("aimPow", aimPow)
viz.setState("strikeT", strikeT)
viz.setState("trail", trail)
viz.setState("rings", rings)
viz.setState("msg", msg)
viz.setState("init", initDone)

# RENDER CHAMPIONSHIP 2D BILLIARDS TABLE
scene = viz.scene(
  title: "🎱 بلياردو 8-Ball الاحترافي — طاولة {stage}/5",
  grid: false,
  axes: false,
  bounds: [-5.7, 5.7, -8.1, 8.1],
  touch: true
)

# Dark mahogany room + polished wooden outer rail + emerald tournament felt
scene.rect("room_bg", 0.0, 0.0, 11.4, 16.2, radius: 0.3, fillGradient: ["#090D16", "#111827", "#030712"], stroke: "#1E293B", strokeWidth: 1.5)
scene.rect("wood_outer", 0.0, 0.0, 10.1, 14.9, radius: 0.55, fillGradient: ["#7C2D12", "#5C210B", "#431407"], stroke: "#D97706", strokeWidth: 2.6, dropShadow: true)
scene.rect("felt_cloth", 0.0, 0.0, 8.85, 13.65, radius: 0.28, fillGradient: ["#10B981", "#059669", "#065F46"], stroke: "#047857", strokeWidth: 2.2)

# Baulk line, D-arc & foot spot
scene.segment("baulk", [-4.3, -3.6], [4.3, -3.6], color: "#A7F3D066", strokeWidth: 1.4)
scene.circle("center_spot", [0.0, 0.0], 0.10, fill: "#A7F3D088", stroke: "#00000000")
scene.circle("foot_spot", [0.0, 1.8], 0.11, fill: "#FDE047AA", stroke: "#00000000")

# Rail ivory diamond sights
for s in -2..2:
  sy = s * 2.5
  scene.circle("dl_{s}", [-4.76, sy], 0.075, fill: "#FDE68A", stroke: "#92400E", strokeWidth: 0.6)
  scene.circle("dr_{s}", [4.76, sy], 0.075, fill: "#FDE68A", stroke: "#92400E", strokeWidth: 0.6)

# 6 Pockets with brass jaws
for pi in 0..<pockets.length:
  pk = pockets[pi]
  scene.circle("pk_brass_{pi}", [pk[0], pk[1]], 0.60, fill: "#B45309", stroke: "#F59E0B", strokeWidth: 1.4)
  scene.circle("pk_hole_{pi}", [pk[0], pk[1]], 0.48, fill: "#020617", stroke: "#0F172A", strokeWidth: 1.0)

# Cue motion comet trail
for ti in 0..<trail.length:
  tp = trail[ti]
  frac = (ti + 1) / (trail.length + 1)
  scene.circle("tr_{ti}", [tp[0], tp[1]], ballR * 0.62 * frac, fill: "#F8FAFC33", stroke: "#00000000")

# Ghost-Ball SphereCast Aiming Guide + Animated Wooden Cue Stick!
cueRender = world.body("cue")
if cueRender != null and (stopped or strikeT > 0.0):
  dxA = math.cos(aimAng)
  dyA = math.sin(aimAng)
  if stopped:
    cast = world.sphereCast([cueRender.x, cueRender.y, 0.0], [dxA, dyA, 0.0], ballR, maxDist: 18.0, excludeId: "cue")
    scene.segment("aim_line", [cueRender.x, cueRender.y], [cast.x, cast.y], color: "#FDE047CC", strokeWidth: 1.8, dashed: true)
    scene.circle("ghost_ring", [cast.x, cast.y], ballR, fill: "#38BDF822", stroke: "#38BDF8DD", strokeWidth: 1.7)
    gCol = if cast.kind == "body": "#34D399EE" else: "#F472B6DD"
    scene.segment("deflect_line", [cast.x, cast.y], [cast.x + cast.targetDx * 2.7, cast.y + cast.targetDy * 2.7], color: gCol, strokeWidth: 2.2)

  # Wooden cue stick with smooth pullback & strike snap!
  pullDist = if strikeT > 0.0: (0.14 - strikeT * 3.0) else: (0.48 + aimPow * 1.85)
  tipX = cueRender.x - dxA * pullDist
  tipY = cueRender.y - dyA * pullDist
  buttX = cueRender.x - dxA * (pullDist + 5.6)
  buttY = cueRender.y - dyA * (pullDist + 5.6)
  midX = cueRender.x - dxA * (pullDist + 3.2)
  midY = cueRender.y - dyA * (pullDist + 3.2)
  scene.segment("cue_wood", [tipX, tipY], [midX, midY], color: "#FDE68A", strokeWidth: 4.5)
  scene.segment("cue_grip", [midX, midY], [buttX, buttY], color: "#78350F", strokeWidth: 6.2)
  scene.circle("cue_chalk", [tipX, tipY], 0.09, fill: "#38BDF8", stroke: "#E0F2FE", strokeWidth: 0.8)

# Render all glossy balls with shadows + specular shine dots + 8-ball center ring!
for b in world.bodies():
  col = if b.id == "cue": "#F8FAFC" else: (if b.tag == "eight": "#111827" else: "#F59E0B")
  # Use body's assigned color if available
  bCol = if b.id == "cue": "#F8FAFC" else: (if b.tag == "eight": "#111827" else: b.color)
  scene.circle("sh_{b.id}", [b.x + 0.08, b.y - 0.09], ballR * 1.02, fill: "#02061755", stroke: "#00000000")
  scene.circle("bl_{b.id}", [b.x, b.y], ballR, fill: bCol, stroke: "#F8FAFC66", strokeWidth: 1.1)
  # Specular light reflection dot
  scene.circle("sp_{b.id}", [b.x - ballR * 0.30, b.y + ballR * 0.30], ballR * 0.25, fill: "#FFFFFFAA", stroke: "#00000000")
  if b.tag == "eight":
    scene.circle("e8_{b.id}", [b.x, b.y], ballR * 0.42, fill: "#F8FAFC", stroke: "#00000000")

# Spark burst rings
for ri in 0..<rings.length:
  rg = rings[ri]
  scene.circle("fx_{ri}", [rg[0], rg[1]], rg[2], fill: "#00000000", stroke: rg[3], strokeWidth: 2.0)

# Power meter bar at bottom when aiming
if aiming:
  pCol = if aimPow > 0.78: "#EF4444" else: (if aimPow > 0.45: "#F59E0B" else: "#10B981")
  scene.rect("pwr_bg", 0.0, -7.55, 6.2, 0.42, radius: 0.16, fill: "#0F172ADD", stroke: "#475569", strokeWidth: 1.2)
  pw = math.max(0.2, 6.0 * aimPow)
  scene.rect("pwr_fill", -3.0 + pw * 0.5, -7.55, pw, 0.30, radius: 0.12, fill: pCol, stroke: "#00000000")

scene.label("hdr", [0.0, 7.58], msg, color: "#A7F3D0", fontSize: 11.5, align: "center", bold: true)
scene.readout("النقاط", score, decimals: 0, color: "#10B981")
scene.readout("المتبقية", remObj, decimals: 0, color: "#FACC15")
scene.readout("الضربات", shots, decimals: 0, color: "#38BDF8")
scene.render()
''');
  return ws;
}

// ============================================================================
// 2. PRO PHYSICS AIR HOCKEY 2D — 60fps Elastic Collisions + Smart AI
// ============================================================================
QudsWorkspace _buildAirHockeyPro2D() {
  final ws = QudsWorkspace(name: 'Pro Physics Air Hockey 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro Physics Air Hockey 2D",
  "engine": "quds:physics + quds:viz",
  "tiers": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏒 هوكي الهواء الفيزيائي 2D (Pro Physics Air Hockey)
# فيزياء quds:physics فائقة الاستجابة + خصم ذكي متدرج + ذيل نيون وشرر التصادم
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
tierBtn = viz.button("tier", label: "🏆 تغيير الصعوبة")
resetBtn = viz.button("reset", label: "🔄 مباراة جديدة")

var lastTier = viz.state("lastTier", 0)
var lastReset = viz.state("lastReset", 0)
var tier = viz.state("tier", 1)
var pScore = viz.state("pScore", 0)
var aiScore = viz.state("aiScore", 0)
var prevPx = viz.state("prevPx", 0.0)
var prevPy = viz.state("prevPy", -4.5)
var aiX = viz.state("aiX", 0.0)
var aiY = viz.state("aiY", 4.8)
var trail = viz.state("trail", [])
var sparks = viz.state("sparks", [])
var msg = viz.state("msg", "حرّك المضرب الأزرق بإصبعك وسجّل 7 أهداف!")
var initDone = viz.state("init", false)

world = phys.world(
  "air_hockey_2d",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.996,
  substeps: 6,
  bounds: [-4.5, 4.5, -6.8, 6.8, -1.0, 1.0]
)

servePuck(towardPlayer: bool):
  world.reset()
  sy = if towardPlayer: -1.4 else: 1.4
  world.sphere("puck", [0.0, sy, 0.0], radius: 0.42, mass: 0.7, restitution: 0.96, friction: 0.01, tag: "puck", color: "#FDE047")
  world.sphere("p_mallet", [prevPx, prevPy, 0.0], radius: 0.68, mass: 6.0, restitution: 0.95, friction: 0.02, tag: "mallet", color: "#38BDF8")
  world.sphere("ai_mallet", [aiX, aiY, 0.0], radius: 0.68, mass: 6.0, restitution: 0.95, friction: 0.02, tag: "mallet", color: "#F43F5E")

if not initDone:
  servePuck(true)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  pScore = 0
  aiScore = 0
  trail = []
  servePuck(true)
  msg = "مباراة جديدة! اضرب القرص نحو المرمى العلوي"
  audio.sfx("powerup")

if tierBtn > lastTier:
  lastTier = tierBtn
  tier = if tier >= 5: 1 else: tier + 1
  msg = "🏆 مستوى الذكاء الاصطناعي: {tier}/5"
  audio.sfx("click")

dt = phys.clamp(clk.dt, 0.006, 0.04)

# Player mallet tracks touch directly inside lower half with real velocity impulse!
var targetX = prevPx
var targetY = prevPy
if ptr.down:
  targetX = phys.clamp(ptr.x, -3.75, 3.75)
  targetY = phys.clamp(ptr.y, -6.05, -0.75)
newPx = phys.lerp(prevPx, targetX, phys.clamp(dt * 24.0, 0.0, 1.0))
newPy = phys.lerp(prevPy, targetY, phys.clamp(dt * 24.0, 0.0, 1.0))
pVx = phys.clamp((newPx - prevPx) / dt, -26.0, 26.0)
pVy = phys.clamp((newPy - prevPy) / dt, -26.0, 26.0)
prevPx = newPx
prevPy = newPy
world.setPos("p_mallet", [newPx, newPy, 0.0])
world.setVel("p_mallet", [pVx, pVy, 0.0])

# Adaptive AI mallet in upper half
pk = world.body("puck")
var aiTargetX = 0.0
var aiTargetY = 5.1
if pk != null:
  if pk.y > -0.6:
    aiTargetX = phys.clamp(pk.x, -3.6, 3.6)
    aiTargetY = phys.clamp(pk.y + 0.55, 1.0, 5.8)
  else:
    aiTargetX = phys.clamp(pk.x * 0.55, -2.5, 2.5)
    aiTargetY = 5.3
aiSpd = 5.0 + tier * 2.4
nAiX = phys.lerp(aiX, aiTargetX, phys.clamp(dt * aiSpd, 0.0, 1.0))
nAiY = phys.lerp(aiY, aiTargetY, phys.clamp(dt * aiSpd, 0.0, 1.0))
world.setPos("ai_mallet", [nAiX, nAiY, 0.0])
world.setVel("ai_mallet", [phys.clamp((nAiX - aiX) / dt, -18.0, 18.0), phys.clamp((nAiY - aiY) / dt, -18.0, 18.0), 0.0])
aiX = nAiX
aiY = nAiY

evs = world.step(dt)
for ev in evs:
  if ev.impact > 0.8:
    sparks.add([ev.x, ev.y, 0.16, "#38BDF8"])
    audio.tone(440.0 + phys.clamp(ev.impact * 24.0, 0.0, 360.0), ms: 26, wave: "triangle", volume: 0.45)

# Clamp puck speed & check Goals!
pkNow = world.body("puck")
if pkNow != null:
  if pkNow.speed > 26.0:
    sc = 26.0 / pkNow.speed
    world.setVel("puck", [pkNow.vx * sc, pkNow.vy * sc, 0.0])
  trail.add([pkNow.x, pkNow.y])
  if trail.length > 14:
    var nt = []
    for i in 1..<trail.length:
      nt.add(trail[i])
    trail = nt
  # Goal crease width: X in [-1.65, 1.65]
  if pkNow.y > 6.25 and math.abs(pkNow.x) < 1.65:
    pScore = pScore + 1
    sparks.add([0.0, 6.5, 0.35, "#10B981"])
    audio.sfx("coin")
    if pScore >= 7:
      tier = if tier >= 5: 1 else: tier + 1
      pScore = 0
      aiScore = 0
      msg = "🏆 فزت بالمباراة! ترقية إلى المستوى {tier}/5"
      audio.sfx("success")
    else:
      msg = "⚽ هدف رائع لك! ({pScore} - {aiScore})"
    trail = []
    servePuck(false)
  else if pkNow.y < -6.25 and math.abs(pkNow.x) < 1.65:
    aiScore = aiScore + 1
    sparks.add([0.0, -6.5, 0.35, "#F43F5E"])
    audio.sfx("hit")
    msg = "🥅 سجل الخصم هدفاً! ({pScore} - {aiScore})"
    if aiScore >= 7:
      pScore = 0
      aiScore = 0
      msg = "انتهت الجولة — أعد المحاولة وهزيمة الخصم!"
    trail = []
    servePuck(true)

var nextSp = []
for sp in sparks:
  nr = sp[2] + dt * 4.2
  if nr < 1.25:
    nextSp.add([sp[0], sp[1], nr, sp[3]])
sparks = nextSp

viz.setState("lastTier", lastTier)
viz.setState("lastReset", lastReset)
viz.setState("tier", tier)
viz.setState("pScore", pScore)
viz.setState("aiScore", aiScore)
viz.setState("prevPx", prevPx)
viz.setState("prevPy", prevPy)
viz.setState("aiX", aiX)
viz.setState("aiY", aiY)
viz.setState("trail", trail)
viz.setState("sparks", sparks)
viz.setState("msg", msg)
viz.setState("init", initDone)

scene = viz.scene(
  title: "🏒 هوكي الهواء الفيزيائي — مستوى {tier}/5",
  grid: false,
  axes: false,
  bounds: [-5.4, 5.4, -7.8, 7.8],
  touch: true
)
scene.rect("rink_frame", 0.0, 0.0, 9.6, 14.3, radius: 0.55, fillGradient: ["#0F172A", "#1E293B", "#020617"], stroke: "#38BDF8", strokeWidth: 2.6, dropShadow: true)
scene.rect("ice", 0.0, 0.0, 9.0, 13.6, radius: 0.35, fillGradient: ["#0B132B", "#0F172A", "#090E1E"], stroke: "#1E3A8A", strokeWidth: 1.5)
scene.segment("mid_line", [-4.4, 0.0], [4.4, 0.0], color: "#EC489988", strokeWidth: 2.0, dashed: true)
scene.circle("mid_ring", [0.0, 0.0], 1.5, fill: "#00000000", stroke: "#38BDF866", strokeWidth: 1.8)

# Top & Bottom glowing goal mouths
scene.rect("goal_top", 0.0, 6.72, 3.3, 0.28, radius: 0.1, fill: "#10B981", stroke: "#A7F3D0", strokeWidth: 1.5)
scene.rect("goal_bot", 0.0, -6.72, 3.3, 0.28, radius: 0.1, fill: "#F43F5E", stroke: "#FECDD3", strokeWidth: 1.5)

for i in 0..<trail.length:
  tp = trail[i]
  f = (i + 1) / (trail.length + 1)
  scene.circle("t_{i}", [tp[0], tp[1]], 0.34 * f, fill: "#FDE04744", stroke: "#00000000")

# Puck & Mallets
pRender = world.body("puck")
if pRender != null:
  scene.circle("puck_g", [pRender.x, pRender.y], 0.44, fill: "#FACC15", stroke: "#FEF08A", strokeWidth: 2.2)
  scene.circle("puck_c", [pRender.x, pRender.y], 0.20, fill: "#F59E0B", stroke: "#00000000")

scene.circle("m_p", [prevPx, prevPy], 0.68, fill: "#0284C7", stroke: "#7DD3FC", strokeWidth: 2.6)
scene.circle("m_p_in", [prevPx, prevPy], 0.30, fill: "#E0F2FE", stroke: "#38BDF8", strokeWidth: 1.5)

scene.circle("m_ai", [aiX, aiY], 0.68, fill: "#E11D48", stroke: "#FDA4AF", strokeWidth: 2.6)
scene.circle("m_ai_in", [aiX, aiY], 0.30, fill: "#FFE4E6", stroke: "#F43F5E", strokeWidth: 1.5)

for i in 0..<sparks.length:
  sp = sparks[i]
  scene.circle("sp_{i}", [sp[0], sp[1]], sp[2], fill: "#00000000", stroke: sp[3], strokeWidth: 2.0)

scene.label("msg_l", [0.0, 7.35], msg, color: "#7DD3FC", fontSize: 11.2, align: "center", bold: true)
scene.readout("أنت", pScore, decimals: 0, color: "#38BDF8")
scene.readout("الخصم", aiScore, decimals: 0, color: "#F43F5E")
scene.readout("المستوى", tier, decimals: 0, color: "#FACC15")
scene.render()
''');
  return ws;
}

// ============================================================================
// 3. PHYSICS FORTRESS CATAPULT 2D — Stacked Castles + Ballistic Arc + Bombs
// ============================================================================
QudsWorkspace _buildAngryCatapult2D() {
  final ws = QudsWorkspace(name: 'Physics Fortress Catapult 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Physics Fortress Catapult 2D",
  "engine": "quds:physics + quds:viz",
  "fortresses": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏹 المنجنيق وهدم القلاع الفيزيائي 2D (Physics Fortress Catapult)
# قلاع مبنية من كتل فيزيائية حقيقية بـ quds:physics + مسار باليستي حي وقنابل صدمية!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
ammoBtn = viz.button("ammo", label: "💣 تبديل القذيفة")
nextBtn = viz.button("next", label: "⏭️ القلعة التالية")
resetBtn = viz.button("reset", label: "🔄 إعادة")

var lastAmmo = viz.state("lastAmmo", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var shotsLeft = viz.state("shotsLeft", 6)
var bombMode = viz.state("bombMode", false)
var aiming = viz.state("aiming", false)
var aimVx = viz.state("aimVx", 11.5)
var aimVy = viz.state("aimVy", 9.0)
var shotIdx = viz.state("shotIdx", 0)
var rings = viz.state("rings", [])
var msg = viz.state("msg", "اسحب للخلف عند المنجنيق وأطلق لهدم القلعة وإسقاط الأهداف الحمراء!")
var initDone = viz.state("init", false)

slingX = -5.2
slingY = -2.2

world = phys.world(
  "catapult_2d",
  gravity: [0.0, -13.5, 0.0],
  damping: 0.992,
  substeps: 6,
  bounds: [-7.5, 7.5, -4.4, 8.5, -1.0, 1.0]
)

buildCastle(st: int):
  world.reset()
  world.plane("ground", normal: [0.0, 1.0, 0.0], offset: -4.4, restitution: 0.25, friction: 0.72)
  # Stacked wooden/stone pillars & red armored targets!
  cols = 2 + (st % 2)
  baseX = 2.0
  for c in 0..<cols:
    px = baseX + c * 1.95
    world.box("pil_{c}_0", [px, -3.55, 0.0], size: [0.42, 1.65, 1.0], mass: 1.5, restitution: 0.2, friction: 0.65, tag: "wood", color: "#B45309")
    world.box("pil_{c}_1", [px + 1.05, -3.55, 0.0], size: [0.42, 1.65, 1.0], mass: 1.5, restitution: 0.2, friction: 0.65, tag: "wood", color: "#B45309")
    world.box("beam_{c}", [px + 0.52, -2.52, 0.0], size: [1.65, 0.36, 1.0], mass: 1.2, restitution: 0.2, friction: 0.65, tag: "stone", color: "#64748B")
    world.sphere("tgt_{c}", [px + 0.52, -3.95, 0.0], radius: 0.42, mass: 0.9, restitution: 0.45, friction: 0.5, tag: "target", color: "#EF4444")
    if st >= 2:
      world.sphere("tgt_top_{c}", [px + 0.52, -1.92, 0.0], radius: 0.38, mass: 0.8, restitution: 0.45, friction: 0.5, tag: "target", color: "#F43F5E")
  if st >= 3:
    world.box("shield_front", [0.85, -3.2, 0.0], size: [0.45, 2.3, 1.0], mass: 2.8, restitution: 0.15, friction: 0.75, tag: "stone", color: "#475569")

if not initDone:
  buildCastle(stage)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  shotsLeft = 6
  buildCastle(stage)
  msg = "أُعيد بناء القلعة {stage}/5!"
  audio.sfx("powerup")

if nextBtn > lastNext:
  lastNext = nextBtn
  stage = if stage >= 5: 1 else: stage + 1
  shotsLeft = 6
  buildCastle(stage)
  msg = "🏰 القلعة {stage}/5 — حطم الحصون!"
  audio.sfx("levelup")

if ammoBtn > lastAmmo:
  lastAmmo = ammoBtn
  bombMode = not bombMode
  msg = if bombMode: "💣 وضع القنبلة الصدمية — تنفجر عند الاصطدام!" else: "🪨 وضع الصخرة الثقيلة — اختراق قوي"
  audio.sfx("click")

dt = phys.clamp(clk.dt, 0.006, 0.04)

# Pull-back slingshot control
if ptr.down and shotsLeft > 0:
  aiming = true
  dx = phys.clamp(slingX - ptr.x, -0.5, 4.5)
  dy = phys.clamp(slingY - ptr.y, -2.5, 4.0)
  aimVx = phys.clamp(dx * 4.6, 3.0, 18.5)
  aimVy = phys.clamp(dy * 4.4, 2.5, 16.5)
else if aiming:
  aiming = false
  if shotsLeft > 0:
    shotIdx = shotIdx + 1
    shotsLeft = shotsLeft - 1
    rad = if bombMode: 0.42 else: 0.38
    mass = if bombMode: 2.4 else: 4.2
    tag = if bombMode: "bomb" else: "rock"
    col = if bombMode: "#F97316" else: "#CBD5E1"
    world.sphere("proj_{shotIdx}", [slingX, slingY, 0.0], radius: rad, mass: mass, restitution: 0.42, friction: 0.45, tag: tag, color: col)
    world.setVel("proj_{shotIdx}", [aimVx, aimVy, 0.0])
    msg = if bombMode: "💣 أُطلقت القنبلة!" else: "🏹 أُطلقت الصخرة!"
    audio.sfx("launch")

evs = world.step(dt)
for ev in evs:
  if ev.impact > 2.2:
    rings.add([ev.x, ev.y, 0.22, "#F59E0B"])
    audio.tone(180.0, ms: 38, wave: "sawtooth", volume: 0.42)
    # Shockwave bomb blast!
    if ev.tagA == "bomb" or ev.tagB == "bomb":
      bId = if ev.tagA == "bomb": ev.a else: ev.b
      world.remove(bId)
      rings.add([ev.x, ev.y, 0.55, "#EF4444"])
      nearby = world.overlapSphere([ev.x, ev.y, 0.0], 2.7)
      for nid in nearby:
        nb = world.body(nid)
        if nb != null:
          bx = nb.x - ev.x
          by = nb.y - ev.y + 0.6
          bl = math.sqrt(bx * bx + by * by) + 0.01
          world.applyImpulse(nid, [(bx / bl) * 24.0, (by / bl) * 24.0, 0.0])
      audio.sfx("explosion")

# Check defeated targets (hit hard or knocked away!)
var targetsLeft = 0
for tg in world.bodies(tag: "target"):
  if tg.speed > 4.2 or tg.x > 6.8 or tg.y < -4.25:
    world.remove(tg.id)
    score = score + 250
    rings.add([tg.x, tg.y, 0.35, "#34D399"])
    audio.sfx("coin")
  else:
    targetsLeft = targetsLeft + 1

if targetsLeft == 0:
  score = score + 400 + shotsLeft * 75
  stage = if stage >= 5: 1 else: stage + 1
  shotsLeft = 6
  buildCastle(stage)
  msg = "🏆 هدمت القلعة بالكامل! انتقال إلى القلعة {stage}/5"
  audio.sfx("success")

var nextR = []
for rg in rings:
  nr = rg[2] + dt * 4.5
  if nr < 1.9:
    nextR.add([rg[0], rg[1], nr, rg[3]])
rings = nextR

viz.setState("lastAmmo", lastAmmo)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("shotsLeft", shotsLeft)
viz.setState("bombMode", bombMode)
viz.setState("aiming", aiming)
viz.setState("aimVx", aimVx)
viz.setState("aimVy", aimVy)
viz.setState("shotIdx", shotIdx)
viz.setState("rings", rings)
viz.setState("msg", msg)
viz.setState("init", initDone)

scene = viz.scene(
  title: "🏹 المنجنيق الفيزيائي — القلعة {stage}/5",
  grid: false,
  axes: false,
  bounds: [-7.5, 7.5, -5.2, 6.2],
  touch: true
)
scene.rect("sky", 0.0, 0.8, 15.0, 11.4, fillGradient: ["#0C4A6E", "#0284C7", "#38BDF8"], stroke: "#00000000")
scene.rect("meadow", 0.0, -4.8, 15.0, 0.9, fillGradient: ["#15803D", "#166534"], stroke: "#22C55E", strokeWidth: 2.0)

# Wooden slingshot fork
scene.segment("sl_base", [slingX, -4.4], [slingX, slingY], color: "#78350F", strokeWidth: 8.0)
scene.segment("sl_l", [slingX, slingY], [slingX - 0.42, slingY + 0.72], color: "#92400E", strokeWidth: 5.5)
scene.segment("sl_r", [slingX, slingY], [slingX + 0.42, slingY + 0.72], color: "#92400E", strokeWidth: 5.5)

# Live ballistic trajectory preview while aiming!
if aiming:
  arc = phys.ballisticArc([slingX, slingY, 0.0], [aimVx, aimVy, 0.0], gravity: [0.0, -13.5, 0.0], steps: 14, dt: 0.075)
  for ai in 1..<arc.length:
    ap = arc[ai]
    if ap[1] > -4.3:
      scene.circle("arc_{ai}", [ap[0], ap[1]], 0.10, fill: "#FEF08A", stroke: "#00000000")

# Render all physics bodies
for b in world.bodies():
  if b.shape == "box":
    col = if b.tag == "wood": "#B45309" else: "#64748B"
    strk = if b.tag == "wood": "#F59E0B" else: "#CBD5E1"
    scene.rect("bx_{b.id}", b.x, b.y, b.w, b.h, radius: 0.06, fill: col, stroke: strk, strokeWidth: 1.5, dropShadow: true)
  else:
    col = if b.tag == "target": "#EF4444" else: (if b.tag == "bomb": "#F97316" else: "#E2E8F0")
    scene.circle("sp_{b.id}", [b.x, b.y], b.radius, fill: col, stroke: "#F8FAFC", strokeWidth: 1.6)
    if b.tag == "target":
      scene.circle("eye_{b.id}", [b.x, b.y], b.radius * 0.42, fill: "#FEF08A", stroke: "#00000000")

for i in 0..<rings.length:
  rg = rings[i]
  scene.circle("fx_{i}", [rg[0], rg[1]], rg[2], fill: "#00000000", stroke: rg[3], strokeWidth: 2.2)

scene.label("hdr", [0.0, 5.55], msg, color: "#FEF08A", fontSize: 11.0, align: "center", bold: true)
scene.readout("النقاط", score, decimals: 0, color: "#10B981")
scene.readout("القذائف", shotsLeft, decimals: 0, color: "#F59E0B")
scene.readout("الأهداف", targetsLeft, decimals: 0, color: "#EF4444")
scene.render()
''');
  return ws;
}

// ============================================================================
// 4. PRO PHYSICS TRICK-SHOT BASKETBALL 2D — Rim Bounce + Swish + Wind
// ============================================================================
QudsWorkspace _buildBasketballPro2D() {
  final ws = QudsWorkspace(name: 'Pro Physics Basketball 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro Physics Basketball 2D",
  "engine": "quds:physics + quds:viz",
  "arenas": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏀 كرة السلة الفيزيائية الاحترافية 2D (Pro Physics Basketball)
# ارتداد حقيقي عن اللوح والحلقة بفيزياء quds:physics + مسار قطع مكافئ + رياح وسلاسل Swish!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
nextBtn = viz.button("next", label: "⏭️ الملعب التالي")
resetBtn = viz.button("reset", label: "🔄 إعادة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var streak = viz.state("streak", 0)
var aiming = viz.state("aiming", false)
var aimVx = viz.state("aimVx", 7.8)
var aimVy = viz.state("aimVy", 11.2)
var inFlight = viz.state("inFlight", false)
var touchedRim = viz.state("touchedRim", false)
var scoredShot = viz.state("scoredShot", false)
var prevY = viz.state("prevY", -3.2)
var rings = viz.state("rings", [])
var msg = viz.state("msg", "اسحب للخلف للتصويب نحو السلة وحقّق Swish نظيف!")
var initDone = viz.state("init", false)

ballStartX = -4.2
ballStartY = -2.6

world = phys.world(
  "basketball_2d",
  gravity: [0.0, -14.8, 0.0],
  damping: 0.996,
  substeps: 8,
  bounds: [-6.8, 6.8, -4.6, 7.8, -1.0, 1.0]
)

setupArena(st: int):
  world.reset()
  hoopY = 1.6 + (st - 1) * 0.35
  # Backboard + Left/Right rigid rim posts!
  world.box("board", [5.35, hoopY + 0.95, 0.0], size: [0.28, 2.6, 1.0], mass: 0.0, fixed: true, restitution: 0.78, tag: "board")
  world.sphere("rim_l", [3.45, hoopY, 0.0], radius: 0.14, mass: 0.0, fixed: true, restitution: 0.72, tag: "rim")
  world.sphere("rim_r", [5.05, hoopY, 0.0], radius: 0.14, mass: 0.0, fixed: true, restitution: 0.72, tag: "rim")
  world.sphere("bball", [ballStartX, ballStartY, 0.0], radius: 0.46, mass: 1.0, restitution: 0.76, friction: 0.18, tag: "ball")

if not initDone:
  setupArena(stage)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  score = 0
  streak = 0
  inFlight = false
  setupArena(stage)
  audio.sfx("powerup")

if nextBtn > lastNext:
  lastNext = nextBtn
  stage = if stage >= 5: 1 else: stage + 1
  inFlight = false
  setupArena(stage)
  msg = "🏀 الملعب {stage}/5 جاهز!"
  audio.sfx("levelup")

dt = phys.clamp(clk.dt, 0.006, 0.04)
hoopY = 1.6 + (stage - 1) * 0.35
windForce = if stage >= 3: math.sin(clk.t * 1.4) * (stage - 2) * 1.45 else: 0.0

if not inFlight:
  world.setPos("bball", [ballStartX, ballStartY, 0.0])
  world.setVel("bball", [0.0, 0.0, 0.0])
  if ptr.down:
    aiming = true
    dx = phys.clamp(ballStartX - ptr.x, 0.4, 4.2)
    dy = phys.clamp(ballStartY - ptr.y, 0.4, 4.5)
    aimVx = phys.clamp(dx * 3.8, 3.5, 14.5)
    aimVy = phys.clamp(dy * 4.4, 5.0, 17.5)
  else if aiming:
    aiming = false
    inFlight = true
    touchedRim = false
    scoredShot = false
    prevY = ballStartY
    world.setVel("bball", [aimVx, aimVy, 0.0])
    audio.sfx("launch")
else:
  if windForce != 0.0:
    world.applyForce("bball", [windForce, 0.0, 0.0])
  evs = world.step(dt)
  for ev in evs:
    if ev.tagA == "rim" or ev.tagB == "rim" or ev.tagA == "board" or ev.tagB == "board":
      touchedRim = true
      audio.tone(320.0, ms: 32, wave: "triangle", volume: 0.45)

  b = world.body("bball")
  if b != null:
    # Check downward crossing through hoop opening (X in [3.55, 4.95])
    if not scoredShot and prevY >= hoopY and b.y < hoopY and b.vy < 0.0 and b.x > 3.55 and b.x < 4.95:
      scoredShot = true
      streak = streak + 1
      bonus = if not touchedRim: (200 + streak * 50) else: (120 + streak * 25)
      score = score + bonus
      rings.add([4.25, hoopY, 0.30, "#10B981"])
      msg = if not touchedRim: "🔥 SWISH نظيف! +{bonus} (سلسلة x{streak})" else: "🏀 سلة رائعة! +{bonus} (سلسلة x{streak})"
      audio.sfx("coin")
      if streak >= 3 and stage < 5:
        stage = stage + 1
        setupArena(stage)
        inFlight = false
        msg = "🏆 سلسلة نارية! ترقية للملعب {stage}/5"
        audio.sfx("success")
    prevY = b.y
    if b.y <= -4.1 or b.x > 6.3 or b.x < -6.3:
      if not scoredShot:
        streak = 0
        msg = "أعد المحاولة — عدّل زاوية الرمية!"
      inFlight = false

var nextR = []
for rg in rings:
  nr = rg[2] + dt * 4.0
  if nr < 1.8:
    nextR.add([rg[0], rg[1], nr, rg[3]])
rings = nextR

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("streak", streak)
viz.setState("aiming", aiming)
viz.setState("aimVx", aimVx)
viz.setState("aimVy", aimVy)
viz.setState("inFlight", inFlight)
viz.setState("touchedRim", touchedRim)
viz.setState("scoredShot", scoredShot)
viz.setState("prevY", prevY)
viz.setState("rings", rings)
viz.setState("msg", msg)
viz.setState("init", initDone)

scene = viz.scene(
  title: "🏀 كرة السلة الفيزيائية — ملعب {stage}/5",
  grid: false,
  axes: false,
  bounds: [-6.8, 6.8, -5.0, 6.8],
  touch: true
)
scene.rect("arena_bg", 0.0, 0.9, 13.6, 11.8, fillGradient: ["#0F172A", "#1E1B4B", "#090D1F"], stroke: "#00000000")
scene.rect("court_floor", 0.0, -4.65, 13.6, 0.75, fillGradient: ["#B45309", "#92400E"], stroke: "#F59E0B", strokeWidth: 2.0)

# Backboard, Pole & Net
scene.segment("pole", [5.65, -4.3], [5.65, hoopY + 0.9], color: "#475569", strokeWidth: 8.0)
scene.rect("bboard", 5.35, hoopY + 0.95, 0.28, 2.6, radius: 0.05, fill: "#F8FAFC", stroke: "#38BDF8", strokeWidth: 2.0)
scene.segment("net_l", [3.55, hoopY], [3.75, hoopY - 1.25], color: "#E2E8F0AA", strokeWidth: 1.8)
scene.segment("net_m", [4.25, hoopY], [4.25, hoopY - 1.25], color: "#E2E8F0AA", strokeWidth: 1.8)
scene.segment("net_r", [4.95, hoopY], [4.75, hoopY - 1.25], color: "#E2E8F0AA", strokeWidth: 1.8)
scene.segment("rim_bar", [3.45, hoopY], [5.05, hoopY], color: "#F97316", strokeWidth: 4.5)

if aiming and not inFlight:
  arc = phys.ballisticArc([ballStartX, ballStartY, 0.0], [aimVx, aimVy, 0.0], gravity: [windForce, -14.8, 0.0], steps: 14, dt: 0.065)
  for ai in 1..<arc.length:
    ap = arc[ai]
    if ap[1] > -4.2:
      scene.circle("pa_{ai}", [ap[0], ap[1]], 0.10, fill: "#FDE047", stroke: "#00000000")

bRender = world.body("bball")
if bRender != null:
  scene.circle("b_fill", [bRender.x, bRender.y], 0.46, fill: "#F97316", stroke: "#7C2D12", strokeWidth: 2.0)
  scene.segment("seam1", [bRender.x - 0.42, bRender.y], [bRender.x + 0.42, bRender.y], color: "#431407", strokeWidth: 1.4)
  scene.segment("seam2", [bRender.x, bRender.y - 0.42], [bRender.x, bRender.y + 0.42], color: "#431407", strokeWidth: 1.4)
  scene.circle("b_hi", [bRender.x - 0.14, bRender.y + 0.14], 0.11, fill: "#FED7AA88", stroke: "#00000000")

for i in 0..<rings.length:
  rg = rings[i]
  scene.circle("fx_{i}", [rg[0], rg[1]], rg[2], fill: "#00000000", stroke: rg[3], strokeWidth: 2.2)

scene.label("hdr", [0.0, 6.2], msg, color: "#FDE047", fontSize: 11.2, align: "center", bold: true)
scene.readout("النقاط", score, decimals: 0, color: "#10B981")
scene.readout("السلسلة", "x{streak}", color: "#F59E0B")
scene.readout("الرياح", windForce, decimals: 1, color: "#38BDF8")
scene.render()
''');
  return ws;
}

// ============================================================================
// 5. ROYAL PHYSICS CARROM BOARD 2D — Striker + White/Black Coins + Red Queen
// ============================================================================
QudsWorkspace _buildCarromMasters2D() {
  final ws = QudsWorkspace(name: 'Royal Physics Carrom Board 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Royal Physics Carrom Board 2D",
  "engine": "quds:physics + quds:viz",
  "tables": 5
}''');
  ws.writeFile('main.quds', r'''
# 🪙 كيرم الفيزياء الملكي 2D (Royal Physics Carrom Board)
# لوح كيرم خشبي فاخر بفيزياء quds:physics + حجر الضرب + الأقراص والملكة الحمراء
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
leftBtn = viz.button("left", label: "⬅️ حرك يسار")
rightBtn = viz.button("right", label: "➡️ حرك يمين")
nextBtn = viz.button("next", label: "⏭️ اللوح التالي")
resetBtn = viz.button("reset", label: "🔄 إعادة")

var lastL = viz.state("lastL", 0)
var lastR = viz.state("lastR", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var stage = viz.state("stage", 1)
var score = viz.state("score", 0)
var strikerX = viz.state("strikerX", 0.0)
var aiming = viz.state("aiming", false)
var aimAng = viz.state("aimAng", 1.570796)
var aimPow = viz.state("aimPow", 0.0)
var rings = viz.state("rings", [])
var msg = viz.state("msg", "اسحب للخلف لإطلاق حجر الضرب وأدخل الأقراص والملكة الحمراء!")
var initDone = viz.state("init", false)

boardLim = 5.4
pockets = [
  [-5.1, -5.1], [5.1, -5.1],
  [-5.1, 5.1],  [5.1, 5.1]
]

world = phys.world(
  "carrom_2d",
  gravity: [0.0, 0.0, 0.0],
  damping: 0.981,
  substeps: 8,
  bounds: [-boardLim, boardLim, -boardLim, boardLim, -1.0, 1.0]
)

setupBoard(st: int):
  world.reset()
  strikerX = 0.0
  world.sphere("striker", [0.0, -3.7, 0.0], radius: 0.42, mass: 1.85, restitution: 0.93, friction: 0.04, tag: "striker", color: "#38BDF8")
  # Red Queen in center!
  world.sphere("queen", [0.0, 0.0, 0.0], radius: 0.34, mass: 1.0, restitution: 0.93, friction: 0.04, tag: "queen", color: "#EF4444")
  # Ring of White & Black carrom coins around the Queen
  nCoins = 6 + (st - 1)
  ringR = 0.80
  for i in 0..<nCoins:
    ang = (i / nCoins) * 6.28318
    cx = math.cos(ang) * ringR
    cy = math.sin(ang) * ringR
    isWhite = (i % 2) == 0
    col = if isWhite: "#FEF3C7" else: "#1E293B"
    tag = if isWhite: "white" else: "black"
    world.sphere("c{i}", [cx, cy, 0.0], radius: 0.34, mass: 1.0, restitution: 0.93, friction: 0.04, tag: tag, color: col)

if not initDone:
  setupBoard(stage)
  initDone = true

if resetBtn > lastReset:
  lastReset = resetBtn
  setupBoard(stage)
  msg = "تمت إعادة ترتيب أقراص الكيرم!"
  audio.sfx("powerup")

if nextBtn > lastNext:
  lastNext = nextBtn
  stage = if stage >= 5: 1 else: stage + 1
  setupBoard(stage)
  msg = "🪙 لوح الكيرم {stage}/5 جاهز!"
  audio.sfx("levelup")

dt = phys.clamp(clk.dt, 0.006, 0.04)
stopped = world.allStopped(threshold: 0.14, sleep: true)

if stopped:
  if leftBtn > lastL:
    lastL = leftBtn
    strikerX = phys.clamp(strikerX - 0.85, -3.4, 3.4)
    audio.sfx("click")
  if rightBtn > lastR:
    lastR = rightBtn
    strikerX = phys.clamp(strikerX + 0.85, -3.4, 3.4)
    audio.sfx("click")
  world.setPos("striker", [strikerX, -3.7, 0.0])
  world.setVel("striker", [0.0, 0.0, 0.0])

  if ptr.down:
    aiming = true
    dx = strikerX - ptr.x
    dy = -3.7 - ptr.y
    dist = math.sqrt(dx * dx + dy * dy)
    if dist > 0.15:
      aimAng = math.atan2(dy, dx)
      aimPow = phys.clamp((dist - 0.2) / 3.4, 0.15, 1.0)
  else if aiming:
    aiming = false
    if aimPow > 0.15:
      spd = 6.5 + aimPow * 17.5
      world.setVel("striker", [math.cos(aimAng) * spd, math.sin(aimAng) * spd, 0.0])
      msg = "💥 ضربة حجر الكيرم!"
      audio.tone(360.0 + aimPow * 240.0, ms: 42, wave: "triangle", volume: 0.5)

evs = world.step(dt)
for ev in evs:
  if ev.impact > 0.7:
    rings.add([ev.x, ev.y, 0.16, "#F59E0B"])
    audio.tone(580.0, ms: 24, wave: "triangle", volume: 0.35)

var coinsLeft = 0
var strikerFoul = false
for b in world.bodies():
  var inPk = false
  for pk in pockets:
    dx = b.x - pk[0]
    dy = b.y - pk[1]
    if dx * dx + dy * dy < 0.76 * 0.76:
      inPk = true
      rings.add([pk[0], pk[1], 0.28, "#FACC15"])
  if inPk:
    if b.id == "striker":
      strikerFoul = true
    else:
      world.remove(b.id)
      pts = if b.tag == "queen": 500 else: (if b.tag == "white": 150 else: 100)
      score = score + pts
      msg = if b.tag == "queen": "👑 أدخلت الملكة الحمراء! +500" else: "✨ قرص في الجيب! +{pts}"
      audio.sfx("coin")
  else if b.id != "striker":
    coinsLeft = coinsLeft + 1

if strikerFoul:
  world.setPos("striker", [strikerX, -3.7, 0.0])
  world.setVel("striker", [0.0, 0.0, 0.0])
  score = math.max(0, score - 50)
  msg = "⚠️ سقط حجر الضرب (-50)!"
  audio.sfx("hit")

if coinsLeft == 0:
  score = score + 500
  stage = if stage >= 5: 1 else: stage + 1
  setupBoard(stage)
  msg = "🏆 مسحت لوح الكيرم! +500 — لوح {stage}/5"
  audio.sfx("success")

var nextR = []
for rg in rings:
  nr = rg[2] + dt * 3.6
  if nr < 1.2:
    nextR.add([rg[0], rg[1], nr, rg[3]])
rings = nextR

viz.setState("lastL", lastL)
viz.setState("lastR", lastR)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("stage", stage)
viz.setState("score", score)
viz.setState("strikerX", strikerX)
viz.setState("aiming", aiming)
viz.setState("aimAng", aimAng)
viz.setState("aimPow", aimPow)
viz.setState("rings", rings)
viz.setState("msg", msg)
viz.setState("init", initDone)

scene = viz.scene(
  title: "🪙 كيرم الفيزياء الملكي — لوح {stage}/5",
  grid: false,
  axes: false,
  bounds: [-6.5, 6.5, -6.7, 6.7],
  touch: true
)
scene.rect("frame", 0.0, 0.0, 12.2, 12.2, radius: 0.65, fillGradient: ["#451A03", "#78350F", "#290F02"], stroke: "#D97706", strokeWidth: 2.8, dropShadow: true)
scene.rect("plywood", 0.0, 0.0, 10.8, 10.8, radius: 0.35, fillGradient: ["#FEF3C7", "#FDE68A", "#FCD34D"], stroke: "#92400E", strokeWidth: 2.0)

# Ornate Carrom Center Rose & Diagonal Foul Lines
scene.circle("rose_out", [0.0, 0.0], 1.35, fill: "#00000000", stroke: "#B45309", strokeWidth: 1.8)
scene.circle("rose_in", [0.0, 0.0], 0.38, fill: "#EF444433", stroke: "#DC2626", strokeWidth: 1.4)
scene.segment("diag1", [-3.8, -3.8], [-1.3, -1.3], color: "#92400E88", strokeWidth: 1.3)
scene.segment("diag2", [3.8, -3.8], [1.3, -1.3], color: "#92400E88", strokeWidth: 1.3)
scene.segment("diag3", [-3.8, 3.8], [-1.3, 1.3], color: "#92400E88", strokeWidth: 1.3)
scene.segment("diag4", [3.8, 3.8], [1.3, 1.3], color: "#92400E88", strokeWidth: 1.3)

# Baselines
scene.rect("base_bot", 0.0, -3.7, 6.8, 0.56, radius: 0.28, fill: "#00000000", stroke: "#92400E", strokeWidth: 1.6)
scene.circle("bb_l", [-3.4, -3.7], 0.28, fill: "#EF4444", stroke: "#7F1D1D", strokeWidth: 1.2)
scene.circle("bb_r", [3.4, -3.7], 0.28, fill: "#EF4444", stroke: "#7F1D1D", strokeWidth: 1.2)

# 4 Corner Pockets
for pi in 0..<pockets.length:
  pk = pockets[pi]
  scene.circle("pk_{pi}", [pk[0], pk[1]], 0.58, fill: "#0F172A", stroke: "#B45309", strokeWidth: 2.0)

# Aiming SphereCast Guide!
if stopped:
  dx = math.cos(aimAng)
  dy = math.sin(aimAng)
  cast = world.sphereCast([strikerX, -3.7, 0.0], [dx, dy, 0.0], 0.42, maxDist: 14.0, excludeId: "striker")
  scene.segment("aim_c", [strikerX, -3.7], [cast.x, cast.y], color: "#0284C7CC", strokeWidth: 2.0, dashed: true)
  scene.circle("ghost_c", [cast.x, cast.y], 0.42, fill: "#38BDF822", stroke: "#0284C7", strokeWidth: 1.5)

# Render Coins & Striker
for b in world.bodies():
  scene.circle("sh_{b.id}", [b.x + 0.06, b.y - 0.07], b.radius, fill: "#00000033", stroke: "#00000000")
  if b.id == "striker":
    scene.circle("st_out", [b.x, b.y], b.radius, fill: "#0284C7", stroke: "#E0F2FE", strokeWidth: 2.2)
    scene.circle("st_in", [b.x, b.y], b.radius * 0.48, fill: "#7DD3FC", stroke: "#0369A1", strokeWidth: 1.2)
  else if b.tag == "queen":
    scene.circle("qn_out", [b.x, b.y], b.radius, fill: "#DC2626", stroke: "#FECACA", strokeWidth: 1.8)
    scene.circle("qn_in", [b.x, b.y], b.radius * 0.45, fill: "#FCA5A5", stroke: "#00000000")
  else if b.tag == "white":
    scene.circle("wc_{b.id}", [b.x, b.y], b.radius, fill: "#FFFBEB", stroke: "#D97706", strokeWidth: 1.6)
    scene.circle("wci_{b.id}", [b.x, b.y], b.radius * 0.45, fill: "#FDE68A", stroke: "#00000000")
  else:
    scene.circle("bc_{b.id}", [b.x, b.y], b.radius, fill: "#1E293B", stroke: "#64748B", strokeWidth: 1.6)
    scene.circle("bci_{b.id}", [b.x, b.y], b.radius * 0.45, fill: "#475569", stroke: "#00000000")

for i in 0..<rings.length:
  rg = rings[i]
  scene.circle("fx_{i}", [rg[0], rg[1]], rg[2], fill: "#00000000", stroke: rg[3], strokeWidth: 2.0)

scene.label("hdr", [0.0, 6.28], msg, color: "#FEF3C7", fontSize: 11.0, align: "center", bold: true)
scene.readout("النقاط", score, decimals: 0, color: "#10B981")
scene.readout("الأقراص", coinsLeft, decimals: 0, color: "#F59E0B")
scene.readout("اللوح", stage, decimals: 0, color: "#38BDF8")
scene.render()
''');
  return ws;
}
