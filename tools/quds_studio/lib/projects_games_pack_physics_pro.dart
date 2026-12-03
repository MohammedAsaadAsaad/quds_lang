/// Five Flagship 2D Physics Games written 100% in concise interpreted Quds
/// powered by `quds:viz` (6 code-shortening features: `viz.store`, `@viz.once`,
/// `@viz.on`, `viz.aimControl`, `viz.moveControl`, `sc.preset`, `sc.attach`,
/// `sc.overlay`), `quds:physics`, and `quds:audio`:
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

/// All 5 flagship 2D `quds:physics` games registered in Games Hub.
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
// 1. PRO 8-BALL PHYSICS BILLIARDS 2D — Concise quds:viz + quds:physics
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
# 🎱 بلياردو 8-Ball الاحترافي 2D — مختصر عبر ميزات quds:viz الست!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(stage: 1, score: 0, potted: 0, shots: 0, won: false, msg: "اسحب للخلف للتصويب والضرب أو اضغط 🎱 ضرب!")

pockets = [[-3.0, 5.75], [3.0, 5.75], [-3.05, 0.0], [3.05, 0.0], [-3.0, -5.75], [3.0, -5.75]]
world = phys.world("billiards_2d", gravity: [0.0, 0.0, 0.0], damping: 0.985, substeps: 6, bounds: [-3.1, 3.1, -5.85, 5.85, -1.0, 1.0])

rackTable(lv: int):
  world.reset()
  world.sphere("cue", [0.0, -3.6, 0.0], r: 0.30, mass: 1.15, restitution: 0.92, friction: 0.04, tag: "cue", color: "#F8FAFC")
  cols = ["#FACC15", "#2563EB", "#EF4444", "#7C3AED", "#F97316", "#16A34A", "#991B1B", "#0F172A", "#EAB308", "#3B82F6"]
  ry = 1.6 + (lv - 1) * 0.12
  var idx = 0
  for row in 0..3:
    for c in 0..row:
      bx = (c - row * 0.5) * 0.64
      by = ry + row * 0.56
      id = if row == 2 and c == 1: "b8" else: "b_{idx}"
      col = if id == "b8": "#0F172A" else: cols[idx % cols.length]
      world.sphere(id, [bx, by, 0.0], r: 0.30, mass: 1.0, restitution: 0.92, friction: 0.05, tag: if id == "b8": "eight" else: "ball", color: col)
      idx += 1
  st.potted = 0
  st.shots = 0
  st.won = false

@viz.once
initPool():
  rackTable(st.stage)

cue = world.body("cue")
allCalm = world.allStopped(0.28)
cx = if cue != null: cue.x else: 0.0
cy = if cue != null: cue.y else: -3.6
aim = viz.aimControl("pool2d", ptr, origin: [cx, cy], active: allCalm and not st.won, minPower: 4.0, maxPower: 26.0, powerScale: 6.2, defaultAngle: 1.5708, defaultPower: 18.0)

shootCue():
  if allCalm and not st.won:
    world.setVel("cue", [aim.vx, aim.vy, 0.0])
    st.shots += 1
    st.msg = "ضربة #{st.shots} بقوة {(aim.power * 3.8).toInt()}%"
    audio.sfx("hit")

if aim.fired:
  shootCue()

@viz.on("shoot", caption: "🎱 ضرب")
onShoot():
  shootCue()

@viz.on("next", caption: "⏭️ الطاولة التالية")
onNext():
  st.stage = (st.stage % 5) + 1
  rackTable(st.stage)
  audio.sfx("levelup")

@viz.on("reset", caption: "🔄 إعادة الترتيب")
onReset():
  rackTable(st.stage)
  audio.sfx("powerup")

onClack(ev: Object):
  audio.tone(540.0 + math.min(400.0, ev.impact * 40.0), ms: 26, wave: "triangle", volume: 0.4)

world.onHit(onClack, minImpact: 1.0)
world.step(clk.dt)

for p in world.inZones(pockets, 0.56):
  bid = p[0]
  if bid == "cue":
    world.setPos("cue", [0.0, -3.6, 0.0])
    world.setVel("cue", [0.0, 0.0, 0.0])
    st.score = math.max(0, st.score - 40)
    st.msg = "⚠️ خطأ! سقطت الكرة البيضاء — أعيدت للبداية"
    audio.sfx("hit")
  else:
    world.remove(bid)
    st.potted += 1
    st.score += if bid == "b8": 300 else: 100
    audio.sfx("coin")
    if bid == "b8":
      st.won = true
      st.msg = "🏆 أدخلت كرة 8 السوداء! فوز في الطاولة {st.stage}/5!"
      audio.sfx("success")

sc = viz.scene(preset: "table", bounds: [-4.6, 4.6, -7.2, 7.2])
sc.rect("wood_frame", [0.0, 0.0], 7.5, 13.1, radius: 0.45, fill: "#5C2D16", stroke: "#92400E", strokeWidth: 3.0)
sc.rect("felt_bed", [0.0, 0.0], 6.4, 12.0, radius: 0.25, fill: "#047857", stroke: "#064E3B", strokeWidth: 2.2)
sc.line("baulk", [-3.1, -3.6], [3.1, -3.6], color: "#FFFFFF44", dashed: true)
for pi in 0..<pockets.length:
  sc.circle("pk_{pi}", pockets[pi], 0.46, fill: "#020617", stroke: "#92400E", strokeWidth: 2.0)

if allCalm and not st.won:
  hit = world.sphereCast([cx, cy, 0.0], [aim.dirX, aim.dirY, 0.0], 0.30, maxDist: 11.5, ignore: "cue")
  ex = if hit != null: hit.x else: cx + aim.dirX * 5.2
  ey = if hit != null: hit.y else: cy + aim.dirY * 5.2
  sc.segment("aim_line", [cx, cy], [ex, ey], color: "#FEF08A", dashed: true, strokeWidth: 1.8)
  if hit != null:
    sc.circle("ghost_ring", [hit.x, hit.y], 0.30, stroke: "#FEF08AAA", strokeWidth: 1.5, dashed: true)
    sc.segment("deflect_line", [hit.x, hit.y], [hit.x + hit.targetDx * 2.2, hit.y + hit.targetDy * 2.2], color: "#38BDF8", dashed: true, strokeWidth: 1.8)
  pull = 0.55 + (aim.power / 26.0) * 1.15
  sc.segment("cue_wood", [cx - aim.dirX * pull, cy - aim.dirY * pull], [cx - aim.dirX * (pull + 3.6), cy - aim.dirY * (pull + 3.6)], color: "#D97706", strokeWidth: 4.5)

sc.attach(world)
sc.overlay(
  title: "🎱 طاولة {st.stage}/5  |  النقاط: {st.score}  |  أُدخلت: {st.potted}",
  subtitle: st.msg,
  bar: ["قوة الضربة", aim.power, 26.0, "#FACC15"],
  banner: if st.won: "🏆 فزت بالطاولة! اضغط ⏭️ الطاولة التالية" else: null,
  stats: [["النقاط", st.score, "#22C55E"], ["الضربات", st.shots, "#38BDF8"], ["الأهداف", st.potted, "#FACC15"]]
)
sc.render()
''');
  return ws;
}

// ============================================================================
// 2. PRO PHYSICS AIR HOCKEY 2D — Concise quds:viz (6 Features + MoveControl!)
// ============================================================================
QudsWorkspace _buildAirHockeyPro2D() {
  final ws = QudsWorkspace(name: 'Pro Physics Air Hockey 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro Physics Air Hockey 2D",
  "engine": "quds:physics + quds:viz",
  "tiers": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏒 هوكي الهواء الفيزيائي 2D — مختصر عبر viz.moveControl و sc.attach و sc.overlay!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(tier: 1, pScore: 0, aiScore: 0, aiX: 0.0, aiY: 4.8, trail: [], msg: "حرّك المضرب الأزرق بإصبعك وسجّل 7 أهداف!")
pad = viz.moveControl("hockey_p", ptr, x: 0.0, y: -4.5, minX: -3.75, maxX: 3.75, minY: -6.0, maxY: -0.75, smooth: 18.0)

world = phys.world("air_hockey_2d", gravity: [0.0, 0.0, 0.0], damping: 0.996, substeps: 6, bounds: [-4.5, 4.5, -6.8, 6.8, -1.0, 1.0])

servePuck(towardPlayer: bool):
  world.reset()
  sy = if towardPlayer: -1.4 else: 1.4
  world.sphere("puck", [0.0, sy, 0.0], r: 0.42, mass: 0.7, restitution: 0.96, friction: 0.01, tag: "puck", color: "#FDE047", glow: true)
  world.sphere("p_mallet", [pad.x, pad.y, 0.0], r: 0.68, mass: 6.0, restitution: 0.95, friction: 0.02, tag: "mallet", color: "#38BDF8", glow: true)
  world.sphere("ai_mallet", [st.aiX, st.aiY, 0.0], r: 0.68, mass: 6.0, restitution: 0.95, friction: 0.02, tag: "mallet", color: "#F43F5E", glow: true)
  st.trail = []

@viz.once
initHockey():
  servePuck(true)

@viz.on("tier", caption: "🏆 تغيير الصعوبة")
onTier():
  st.tier = (st.tier % 5) + 1
  st.msg = "🏆 الدوري {st.tier}/5 — سرعة الذكاء الاصطناعي أعلى!"
  audio.sfx("levelup")

@viz.on("reset", caption: "🔄 مباراة جديدة")
onReset():
  st.pScore = 0
  st.aiScore = 0
  servePuck(true)
  st.msg = "مباراة جديدة! سجّل 7 أهداف للفوز"
  audio.sfx("powerup")

pm = world.body("p_mallet")
if pm != null:
  world.setVel("p_mallet", [(pad.x - pm.x) / math.max(0.01, clk.dt), (pad.y - pm.y) / math.max(0.01, clk.dt), 0.0])
  world.setPos("p_mallet", [pad.x, pad.y, 0.0])

var pk = world.body("puck")
aiSpd = 5.2 + st.tier * 1.45
tx = if pk != null and pk.y > -0.8: phys.clamp(pk.x, -3.5, 3.5) else: 0.0
ty = if pk != null and pk.y > 0.2: phys.clamp(pk.y + 0.55, 1.0, 5.8) else: 4.8
ax = st.aiX + phys.clamp(tx - st.aiX, -aiSpd * clk.dt, aiSpd * clk.dt)
ay = st.aiY + phys.clamp(ty - st.aiY, -aiSpd * clk.dt, aiSpd * clk.dt)
world.setVel("ai_mallet", [(ax - st.aiX) / math.max(0.01, clk.dt), (ay - st.aiY) / math.max(0.01, clk.dt), 0.0])
world.setPos("ai_mallet", [ax, ay, 0.0])
st.aiX = ax
st.aiY = ay

onStrike(ev: Object):
  audio.tone(420.0 + math.min(520.0, ev.impact * 35.0), ms: 24, wave: "sine", volume: 0.45)

world.onHit(onStrike, minImpact: 1.5)
world.step(clk.dt)

pk = world.body("puck")
if pk != null:
  if pk.speed > 19.0:
    k = 19.0 / pk.speed
    world.setVel("puck", [pk.vx * k, pk.vy * k, 0.0])
  st.trail.add([pk.x, pk.y])
  if st.trail.length > 14:
    st.trail.removeAt(0)
  if pk.x.abs() < 1.65 and pk.y > 6.25:
    st.pScore += 1
    st.msg = if st.pScore >= 7: "🏆 فزت بالمباراة! انتقلت للدوري التالي" else: "⚽ هدف رائع! ({st.pScore} - {st.aiScore})"
    if st.pScore >= 7:
      st.tier = (st.tier % 5) + 1
      st.pScore = 0
      st.aiScore = 0
    servePuck(false)
    audio.sfx("success")
  else if pk.x.abs() < 1.65 and pk.y < -6.25:
    st.aiScore += 1
    st.msg = "💥 هدف للخصم! ({st.pScore} - {st.aiScore})"
    if st.aiScore >= 7:
      st.pScore = 0
      st.aiScore = 0
    servePuck(true)
    audio.sfx("hit")

sc = viz.scene(preset: "neon", bounds: [-5.4, 5.4, -7.8, 7.8])
sc.rect("rink", [0.0, 0.0], 9.2, 13.8, radius: 0.65, fill: "#0F172A", stroke: "#38BDF8", strokeWidth: 2.6, glow: true)
sc.line("center_l", [-4.5, 0.0], [4.5, 0.0], color: "#F43F5E88", dashed: true)
sc.circle("center_c", [0.0, 0.0], 1.45, stroke: "#38BDF866", strokeWidth: 1.8)
sc.rect("goal_top", [0.0, 6.85], 3.3, 0.32, fill: "#F43F5E", stroke: "#FDA4AF", glow: true)
sc.rect("goal_bot", [0.0, -6.85], 3.3, 0.32, fill: "#38BDF8", stroke: "#BAE6FD", glow: true)
if st.trail.length >= 2:
  sc.trail("puck_trail", st.trail, color: "#FDE047", strokeWidth: 3.2, glow: true)
sc.attach(world)
sc.overlay(
  title: "🏒 دوري {st.tier}/5  |  أنت {st.pScore} : {st.aiScore} الذكاء",
  subtitle: st.msg,
  stats: [["أنت", st.pScore, "#38BDF8"], ["الخصم", st.aiScore, "#F43F5E"], ["الدوري", "{st.tier}/5", "#FACC15"]]
)
sc.render()
''');
  return ws;
}

// ============================================================================
// 3. PHYSICS FORTRESS CATAPULT 2D — Textured Bricks/Crates + AimControl!
// ============================================================================
QudsWorkspace _buildAngryCatapult2D() {
  final ws = QudsWorkspace(name: 'Physics Fortress Catapult 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Physics Fortress Catapult 2D",
  "engine": "quds:physics + quds:viz",
  "stages": 5
}''');
  ws.writeAssetBytes(
      'assets/brick.bmp', generateQudsProceduralTextureBmp('brick', size: 48));
  ws.writeAssetBytes(
      'assets/crate.bmp', generateQudsProceduralTextureBmp('crate', size: 48));
  ws.writeAssetBytes(
      'assets/wood.bmp', generateQudsProceduralTextureBmp('wood', size: 48));

  ws.writeFile('main.quds', r'''
# 🏹 المنجنيق وهدم القلاع الفيزيائي 2D — مع صور طوب وصناديق حقيقية + viz.aimControl!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(stage: 1, score: 0, shots: 0, flying: false, flyT: 0.0, cleared: false, msg: "اسحب الصخرة للخلف أو اضغط 🏹 إطلاق لهدم القلعة!")

sling = [-6.2, -1.6]
world = phys.world("catapult_2d", gravity: [0.0, -16.5, 0.0], damping: 0.994, substeps: 6, bounds: [-9.2, 9.2, -4.6, 8.0, -1.0, 1.0])

buildFortress(lv: int):
  world.reset()
  world.plane("ground", normal: [0.0, 1.0, 0.0], offset: -4.4, restitution: 0.25, friction: 0.6)
  world.sphere("rock", [sling[0], sling[1], 0.0], r: 0.45, mass: 4.5, restitution: 0.45, tag: "rock", color: "#475569")
  bx = 3.2 + (lv % 2) * 0.8
  for row in 0..2:
    by = -3.7 + row * 1.4
    world.box("pl_{row}", [bx - 1.5, by, 0.0], size: [0.95, 1.35, 1.0], mass: 1.3, tag: "brick", color: "#B94A34", texture: "assets/brick.bmp")
    world.box("pr_{row}", [bx + 1.5, by, 0.0], size: [0.95, 1.35, 1.0], mass: 1.3, tag: "brick", color: "#B94A34", texture: "assets/brick.bmp")
  world.box("roof", [bx, -0.3, 0.0], size: [4.4, 0.55, 1.0], mass: 1.4, tag: "wood", color: "#A86C38", texture: "assets/wood.bmp")
  world.box("crate_c", [bx, -3.7, 0.0], size: [1.1, 1.1, 1.0], mass: 1.0, tag: "crate", color: "#C28442", texture: "assets/crate.bmp")
  world.sphere("king", [bx, 0.55, 0.0], r: 0.52, mass: 0.8, tag: "king", color: "#22C55E", glow: true)
  st.shots = 0
  st.flying = false
  st.flyT = 0.0
  st.cleared = false

@viz.once
initCatapult():
  buildFortress(st.stage)

aim = viz.aimControl("catapult2d", ptr, origin: sling, active: not st.flying and not st.cleared, minPower: 8.0, maxPower: 25.0, powerScale: 6.2, defaultAngle: 0.58, defaultPower: 18.5)

launchRock():
  if not st.flying and not st.cleared:
    world.setPos("rock", [sling[0], sling[1], 0.0])
    world.setVel("rock", [aim.vx, aim.vy, 0.0])
    st.flying = true
    st.flyT = 0.0
    st.shots += 1
    audio.sfx("launch")

if aim.fired:
  launchRock()

@viz.on("fire", caption: "🏹 إطلاق")
onFire():
  launchRock()

@viz.on("next", caption: "⏭️ القلعة التالية")
onNext():
  st.stage = (st.stage % 5) + 1
  buildFortress(st.stage)
  audio.sfx("levelup")

@viz.on("reset", caption: "🔄 إعادة")
onReset():
  buildFortress(st.stage)
  audio.sfx("powerup")

onCrash(ev: Object):
  st.score += (ev.impact * 4).toInt()
  audio.sfx("hit")

if st.flying:
  st.flyT += clk.dt
  world.onHit(onCrash, minImpact: 2.2)
  world.step(clk.dt)
  rk = world.body("rock")
  if st.flyT > 4.0 or (rk != null and rk.speed < 0.35 and st.flyT > 1.0):
    st.flying = false
    world.setPos("rock", [sling[0], sling[1], 0.0])
    world.setVel("rock", [0.0, 0.0, 0.0])

king = world.body("king")
if not st.cleared and king != null and king.y < -3.2:
  st.cleared = true
  st.score += 500
  st.msg = "🏆 سقطت القلعة بالكامل! +500 — اضغط ⏭️ القلعة التالية"
  audio.sfx("success")

sc = viz.scene(preset: "meadow", bounds: [-9.2, 9.2, -5.0, 7.6])
sc.rect("meadow_floor", [0.0, -4.75], 18.8, 0.75, fill: "#15803D", stroke: "#4ADE80")
sc.rect("sling_post", [sling[0], -3.1], 0.32, 2.7, fill: "#78350F", stroke: "#F59E0B")
if not st.flying and not st.cleared:
  arc = phys.ballisticArc([sling[0], sling[1], 0.0], [aim.vx, aim.vy, 0.0], gravity: [0.0, -16.5, 0.0], steps: 14, dt: 0.08)
  for ai in 1..<arc.length:
    sc.circle("arc_{ai}", [arc[ai][0], arc[ai][1]], 0.13, fill: "#FEF08A", glow: true)
sc.attach(world)
sc.overlay(
  title: "🏹 قلعة {st.stage}/5  |  النقاط: {st.score}  |  الطلقات: {st.shots}",
  subtitle: st.msg,
  bar: ["قوة السحب", aim.power, 25.0, "#F97316"],
  banner: if st.cleared: "🏆 انهارت القلعة! اضغط ⏭️ التالي" else: null,
  stats: [["القلعة", "{st.stage}/5", "#F97316"], ["النقاط", st.score, "#FACC15"], ["الطلقات", st.shots, "#38BDF8"]]
)
sc.render()
''');
  return ws;
}

// ============================================================================
// 4. PRO PHYSICS TRICK-SHOT BASKETBALL 2D — Concise AimControl + Attach!
// ============================================================================
QudsWorkspace _buildBasketballPro2D() {
  final ws = QudsWorkspace(name: 'Pro Physics Basketball 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Pro Physics Basketball 2D",
  "engine": "quds:physics + quds:viz",
  "arenas": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏀 كرة السلة الفيزيائية الاحترافية 2D — مختصرة عبر viz.aimControl و sc.attach!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(stage: 1, score: 0, streak: 0, inFlight: false, flyT: 0.0, scored: false, msg: "اسحب للخلف للتصويب نحو السلة وحقّق Swish نظيف!")

start = [-4.2, -2.6]
hoopY = 1.6 + (st.stage - 1) * 0.32
world = phys.world("basketball_2d", gravity: [0.0, -14.8, 0.0], damping: 0.996, substeps: 8, bounds: [-6.8, 6.8, -4.6, 7.8, -1.0, 1.0])

setupArena(lv: int):
  world.reset()
  hy = 1.6 + (lv - 1) * 0.32
  world.plane("floor", normal: [0.0, 1.0, 0.0], offset: -4.4, restitution: 0.76, friction: 0.2)
  world.box("board", [5.35, hy + 0.95, 0.0], size: [0.28, 2.6, 1.0], fixed: true, restitution: 0.78, tag: "board", color: "#F8FAFC")
  world.sphere("rim_l", [3.45, hy, 0.0], r: 0.14, fixed: true, restitution: 0.72, tag: "rim", color: "#EF4444")
  world.sphere("rim_r", [5.05, hy, 0.0], r: 0.14, fixed: true, restitution: 0.72, tag: "rim", color: "#EF4444")
  world.sphere("bball", [start[0], start[1], 0.0], r: 0.46, mass: 1.0, restitution: 0.76, friction: 0.18, tag: "ball", color: "#F97316")
  st.inFlight = false
  st.flyT = 0.0
  st.scored = false

@viz.once
initBasket():
  setupArena(st.stage)

aim = viz.aimControl("basket2d", ptr, origin: start, active: not st.inFlight, minPower: 8.0, maxPower: 22.0, powerScale: 5.5, defaultAngle: 0.95, defaultPower: 14.5)

shootBall():
  if not st.inFlight:
    world.setPos("bball", [start[0], start[1], 0.0])
    world.setVel("bball", [aim.vx, aim.vy, 0.0])
    st.inFlight = true
    st.flyT = 0.0
    st.scored = false
    audio.sfx("launch")

if aim.fired:
  shootBall()

@viz.on("shoot", caption: "🏀 تسديد")
onShoot():
  shootBall()

@viz.on("next", caption: "⏭️ الملعب التالي")
onNext():
  st.stage = (st.stage % 5) + 1
  setupArena(st.stage)
  st.msg = "🏀 الملعب {st.stage}/5 جاهز!"
  audio.sfx("levelup")

@viz.on("reset", caption: "🔄 إعادة")
onReset():
  st.reset()
  setupArena(1)
  audio.sfx("powerup")

onRimHit(ev: Object):
  audio.tone(360.0, ms: 30, wave: "triangle", volume: 0.45)

if st.inFlight:
  st.flyT += clk.dt
  world.onHit(onRimHit, minImpact: 1.2)
  world.step(clk.dt)
  b = world.body("bball")
  if b != null and not st.scored and (b.x - 4.25).abs() < 0.72 and (b.y - (hoopY - 0.3)).abs() < 0.52 and b.vy < 0.0:
    st.scored = true
    st.streak += 1
    pts = 120 + st.streak * 40
    st.score += pts
    st.msg = "🔥 سلة نظيفة SWISH! +{pts} (x{st.streak})"
    audio.sfx("success")
  if st.flyT > 3.6 or (b != null and b.speed < 0.4 and st.flyT > 0.9):
    if not st.scored:
      st.streak = 0
      st.msg = "حاول مجدداً بتعديل زاوية وقوة الرمية!"
    st.inFlight = false
    world.setPos("bball", [start[0], start[1], 0.0])
    world.setVel("bball", [0.0, 0.0, 0.0])

sc = viz.scene(preset: "court", bounds: [-6.8, 6.8, -4.8, 7.6])
sc.rect("court_floor", [0.0, -4.6], 13.8, 0.5, fill: "#78350F", stroke: "#F59E0B")
sc.segment("net_l", [3.45, hoopY], [3.75, hoopY - 1.25], color: "#E2E8F0", strokeWidth: 1.8)
sc.segment("net_r", [5.05, hoopY], [4.75, hoopY - 1.25], color: "#E2E8F0", strokeWidth: 1.8)
sc.segment("rim_bar", [3.45, hoopY], [5.05, hoopY], color: "#EF4444", strokeWidth: 4.0)
if not st.inFlight:
  arc = phys.ballisticArc([start[0], start[1], 0.0], [aim.vx, aim.vy, 0.0], gravity: [0.0, -14.8, 0.0], steps: 14, dt: 0.075)
  for ai in 1..<arc.length:
    sc.circle("arc_{ai}", [arc[ai][0], arc[ai][1]], 0.12, fill: "#FDE047", glow: true)
sc.attach(world)
sc.overlay(
  title: "🏀 ملعب {st.stage}/5  |  النقاط: {st.score}  |  سلسلة: x{st.streak}",
  subtitle: st.msg,
  bar: ["قوة الرمية", aim.power, 22.0, "#F59E0B"],
  stats: [["النقاط", st.score, "#F59E0B"], ["السلسلة", "x{st.streak}", "#22C55E"], ["الملعب", "{st.stage}/5", "#38BDF8"]]
)
sc.render()
''');
  return ws;
}

// ============================================================================
// 5. ROYAL PHYSICS CARROM BOARD 2D — Wooden Texture + AimControl + Zones!
// ============================================================================
QudsWorkspace _buildCarromMasters2D() {
  final ws = QudsWorkspace(name: 'Royal Physics Carrom Board 2D');
  ws.writeFile('assets/config.json', '''{
  "game": "Royal Physics Carrom Board 2D",
  "engine": "quds:physics + quds:viz",
  "tables": 5
}''');
  ws.writeAssetBytes(
      'assets/wood.bmp', generateQudsProceduralTextureBmp('wood', size: 64));

  ws.writeFile('main.quds', r'''
# 🪙 كيرم الفيزياء الملكي 2D — مختصر عبر ميزات quds:viz الست + خامة خشب حقيقية!
use quds:viz as viz
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = viz.animate(fps: 60)
ptr = viz.pointer()
st = viz.store(table: 1, score: 0, potted: 0, queenGot: false, won: false, msg: "اسحب حجر الضرب للخلف وأطلقه لإدخال الأقراص والملكة الحمراء!")

pockets = [[-4.25, 4.25], [4.25, 4.25], [-4.25, -4.25], [4.25, -4.25]]
world = phys.world("carrom_2d", gravity: [0.0, 0.0, 0.0], damping: 0.978, substeps: 6, bounds: [-4.5, 4.5, -4.5, 4.5, -1.0, 1.0])

setupCarrom(lv: int):
  world.reset()
  world.sphere("striker", [0.0, -3.15, 0.0], r: 0.42, mass: 2.2, restitution: 0.90, friction: 0.03, tag: "striker", color: "#38BDF8", glow: true)
  world.sphere("queen", [0.0, 0.0, 0.0], r: 0.30, mass: 1.0, restitution: 0.90, friction: 0.04, tag: "queen", color: "#EF4444", glow: true)
  for i in 0..5:
    a = i * 1.0472
    col = if i % 2 == 0: "#FEF3C7" else: "#1E293B"
    world.sphere("c_{i}", [math.cos(a) * 0.68, math.sin(a) * 0.68, 0.0], r: 0.30, mass: 1.0, restitution: 0.90, friction: 0.04, tag: "coin", color: col)
  st.potted = 0
  st.queenGot = false
  st.won = false

@viz.once
initCarrom():
  setupCarrom(st.table)

stk = world.body("striker")
allCalm = world.allStopped(0.25)
sx = if stk != null: stk.x else: 0.0
sy = if stk != null: stk.y else: -3.15
aim = viz.aimControl("carrom2d", ptr, origin: [sx, sy], active: allCalm and not st.won, minPower: 5.0, maxPower: 25.0, powerScale: 6.5, defaultAngle: 1.57, defaultPower: 16.0)

strikeNow():
  if allCalm and not st.won:
    world.setVel("striker", [aim.vx, aim.vy, 0.0])
    audio.sfx("hit")

if aim.fired:
  strikeNow()

@viz.on("strike", caption: "🪙 اضرب")
onStrike():
  strikeNow()

@viz.on("next", caption: "⏭️ الطاولة التالية")
onNext():
  st.table = (st.table % 5) + 1
  setupCarrom(st.table)
  audio.sfx("levelup")

@viz.on("reset", caption: "🔄 إعادة")
onReset():
  setupCarrom(st.table)
  audio.sfx("powerup")

onClack(ev: Object):
  audio.tone(620.0 + math.min(350.0, ev.impact * 35.0), ms: 20, wave: "triangle", volume: 0.4)

world.onHit(onClack, minImpact: 1.0)
world.step(clk.dt)

for p in world.inZones(pockets, 0.56):
  bid = p[0]
  if bid == "striker":
    world.setPos("striker", [0.0, -3.15, 0.0])
    world.setVel("striker", [0.0, 0.0, 0.0])
    st.score = math.max(0, st.score - 25)
    st.msg = "⚠️ خطأ! سقط حجر الضرب — أعيد لخط البداية"
    audio.sfx("hit")
  else:
    world.remove(bid)
    st.potted += 1
    if bid == "queen":
      st.queenGot = true
      st.score += 250
      st.msg = "👑 أدخلت الملكة الحمراء! +250 نقطة"
      audio.sfx("success")
    else:
      st.score += 100
      audio.sfx("coin")

if allCalm and stk != null and (stk.y > -2.6 or stk.y < -3.6):
  world.setPos("striker", [phys.clamp(stk.x, -2.8, 2.8), -3.15, 0.0])
  world.setVel("striker", [0.0, 0.0, 0.0])

if not st.won and st.potted >= 7:
  st.won = true
  st.msg = "🏆 نظّفت لوح الكيرم بالكامل! اضغط ⏭️ الطاولة التالية"
  audio.sfx("success")

sc = viz.scene(preset: "dark", bounds: [-5.6, 5.6, -5.6, 5.6])
sc.rect("outer_wood", [0.0, 0.0], 10.4, 10.4, radius: 0.55, fill: "#5C2D16", stroke: "#B45309", strokeWidth: 3.0, texture: "assets/wood.bmp")
sc.rect("board_face", [0.0, 0.0], 9.2, 9.2, radius: 0.30, fill: "#FDE68A", stroke: "#92400E", strokeWidth: 2.2)
sc.circle("center_ring", [0.0, 0.0], 1.35, stroke: "#DC2626AA", strokeWidth: 1.8)
sc.line("base_line", [-3.0, -3.15], [3.0, -3.15], color: "#92400E88", strokeWidth: 1.8)
for pi in 0..<pockets.length:
  sc.circle("cpk_{pi}", pockets[pi], 0.48, fill: "#0F172A", stroke: "#78350F", strokeWidth: 2.0)
if allCalm and not st.won:
  sc.segment("aim_c", [sx, sy], [sx + aim.dirX * 3.8, sy + aim.dirY * 3.8], color: "#0284C7", dashed: true, strokeWidth: 2.0)
sc.attach(world)
sc.overlay(
  title: "🪙 كيرم {st.table}/5  |  النقاط: {st.score}  |  الأقراص: {st.potted}/7",
  subtitle: st.msg,
  bar: ["قوة الضربة", aim.power, 25.0, "#38BDF8"],
  banner: if st.won: "🏆 فزت بلوح الكيرم! اضغط ⏭️ التالي" else: null,
  stats: [["النقاط", st.score, "#F59E0B"], ["الأقراص", "{st.potted}/7", "#22C55E"], ["الملكة", if st.queenGot: "👑 نعم" else: "—", "#EF4444"]]
)
sc.render()
''');
  return ws;
}
