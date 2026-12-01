/// 5 Flagship Real-Time 3D Games written 100% in interpreted Quds (`.quds`)
/// powered by `quds:engine3d` (presets, `store`, `moveControl`, `overlay`,
/// `attach`, `@e3d.once`/`@e3d.on`) and `quds:physics` rigid-body physics.
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

/// All 5 flagship 3D Quds games featured in the `🧊 ألعاب 3D` Games Hub genre.
List<StudioProjectTemplate> get flagship3dGameTemplates => [
      StudioProjectTemplate(
        id: 'game_3d_cyber_racer',
        nameAr: '🏎️ سباق النيون ثلاثي الأبعاد 3D',
        nameEn: '🏎️ Cyber Neon 3D Racer',
        subtitleAr:
            'محرك 3D حقيقي · سيارة سباق ثلاثية الأبعاد، طريق مضيء، حلقات تيربو، و5 مراحل سرعة',
        subtitleEn:
            'True 3D Engine · 3D neon racer, perspective highway, turbo rings & 5 speed stages',
        icon: Icons.directions_car_filled_rounded,
        accentColor: const Color(0xFFEC4899),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildCyberRacer3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_star_trench',
        nameAr: '🚀 معركة الفضاء ثلاثية الأبعاد 3D',
        nameEn: '🚀 Star Trench 3D Shooter',
        subtitleAr:
            'مقاتلة فضائية 3D داخل خندق نيون · إطلاق ليزر، كويكبات ثلاثية الأبعاد، وبوابات طاقة',
        subtitleEn:
            '3D starfighter trench run · dual lasers, 3D asteroids, warp gates & 5 waves',
        icon: Icons.rocket_launch_rounded,
        accentColor: const Color(0xFF38BDF8),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildStarTrench3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_sky_marble',
        nameAr: '🔮 متاهة الكرة المعلقة 3D (فيزياء)',
        nameEn: '🔮 Sky Marble Physics 3D',
        subtitleAr:
            'مدعومة بـ quds:physics · أمل الساحة بإصبعك لتوجيه الجاذبية 3D وتجاوز الحواجز',
        subtitleEn:
            'Powered by quds:physics · Tilt 3D gravity by touch, bounce off bumpers & reach the portal',
        icon: Icons.sports_basketball_rounded,
        accentColor: const Color(0xFFA855F7),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildSkyMarble3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_tower_demolition',
        nameAr: '💥 هدم الأبراج الفيزيائي 3D',
        nameEn: '💥 3D Physics Tower Demolition',
        subtitleAr:
            'محرك quds:physics + مسار باليستي 3D · وجّه المدفع واهدم أبراج المكعبات في 5 مراحل',
        subtitleEn:
            'quds:physics rigid-body stacking + 3D ballistic arc preview · Smash 5 tower fortresses',
        icon: Icons.fort_rounded,
        accentColor: const Color(0xFFF59E0B),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildTowerDemolition3D,
      ),
      StudioProjectTemplate(
        id: 'game_3d_voxel_parkour',
        nameAr: '🏃 قفز السحاب ثلاثي الأبعاد 3D',
        nameEn: '🏃 Cloud Voxel Parkour 3D',
        subtitleAr:
            'منصات عائمة فوق السحاب بفيزياء quds:physics · اقفز بين الجزر المضيئة واجمع التيجان',
        subtitleEn:
            'Floating sky-island 3D parkour powered by quds:physics · Jump platforms & collect crowns',
        icon: Icons.terrain_rounded,
        accentColor: const Color(0xFF10B981),
        section: WorkspaceSection.gamesHub,
        gameGenre: GameGenre.games3d,
        stagesCount: 5,
        builder: _buildVoxelParkour3D,
      ),
    ];

QudsWorkspace _buildCyberRacer3D() {
  final ws = QudsWorkspace(name: 'Cyber Neon 3D Racer');
  ws.writeFile('assets/config.json', '''{
  "game": "Cyber Neon 3D Racer",
  "engine": "quds:engine3d",
  "stages": 5,
  "maxLanes": 3
}''');
  ws.writeFile('main.quds', r'''
# 🏎️ سباق النيون ثلاثي الأبعاد 3D
use quds:engine3d as e3d
use quds:game as game
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  dist: 0.0, score: 0, hp: 100.0, nitro: 100.0, boost: 0.0, over: false,
  rz: [22.0, 40.0, 58.0, 76.0, 94.0], rl: [-3.2, 0.0, 3.2, -3.2, 3.2],
  ringZ: [30.0, 62.0, 92.0], ringX: [0.0, -3.2, 3.2]
)
steer = e3d.moveControl("racer", ptr, active: not st.over, scaleX: 5.0, clampX: 4.2, smooth: 11.0)

@e3d.on("nitro", caption: "⚡ تيربو نيترو")
onNitro():
  if not st.over and st.nitro >= 25.0:
    st.boost = 1.6
    st.nitro -= 25.0
    audio.sfx("laser")

@e3d.on("restart", caption: "🔄 إعادة السباق")
onRestart():
  st.reset()
  steer.reset()
  audio.sfx("powerup")

stage = phys.clamp((st.dist / 260.0).floor() + 1.0, 1.0, 5.0).toInt()
baseSpeed = 24.0 + stage * 5.0
var speed = baseSpeed
if st.boost > 0.0:
  speed = baseSpeed * 1.55
  st.boost = math.max(0.0, st.boost - clk.dt)

if not st.over:
  st.dist += speed * clk.dt
  st.score += (speed * clk.dt * 1.4).toInt()
  st.nitro = phys.clamp(st.nitro + clk.dt * 7.5, 0.0, 100.0)
  for i in 0..4:
    var z = st.rz[i] - (speed * 0.78) * clk.dt
    var lx = st.rl[i]
    if z < 2.2 and z > -1.8 and (lx - steer.x).abs() < 1.55:
      if st.boost > 0.0:
        st.score += 120
        z = 92.0 + i * 7.0
        audio.sfx("coin")
      else:
        st.hp = math.max(0.0, st.hp - 28.0)
        z = 95.0 + i * 6.0
        audio.sfx("explosion")
        if st.hp <= 0.0:
          st.over = true
          audio.sfx("gameover")
    if z < -10.0:
      z = 92.0 + ((clk.frame + i * 19) % 18)
      lx = (((clk.frame + i * 7) % 3) - 1) * 3.2
    st.rz[i] = z
    st.rl[i] = lx
  for j in 0..2:
    var gz = st.ringZ[j] - speed * clk.dt
    var gx = st.ringX[j]
    if gz < 1.8 and gz > -1.5 and (gx - steer.x).abs() < 2.0:
      st.score += 250
      st.nitro = phys.clamp(st.nitro + 30.0, 0.0, 100.0)
      gz = 96.0 + j * 14.0
      gx = (((clk.frame + j * 5) % 3) - 1) * 3.2
      audio.sfx("coin")
    if gz < -8.0:
      gz = 96.0 + j * 12.0
      gx = (((clk.frame + j * 11) % 3) - 1) * 3.2
    st.ringZ[j] = gz
    st.ringX[j] = gx

s = e3d.scene("🏎️ سباق النيون ثلاثي الأبعاد", preset: "night_neon")
s.camera(pos: [steer.x * 0.65, 4.4, -9.2], target: [steer.x * 0.45, 1.0, 20.0], fov: 64.0)

scroll = st.dist % 8.0
s.plane("road", pos: [0, 0, 38.0], size: [14.0, 108.0], color: "#111827", gridColor: "#EC4899", gridStep: 4.5, material: "asphalt", roughness: 0.80)
s.plane("desertL", pos: [-26.0, -0.08, 38.0], size: [38.0, 108.0], color: "#09071A", gridColor: "#6366F1", gridStep: 7.0, material: "stone", roughness: 0.88)
s.plane("desertR", pos: [26.0, -0.08, 38.0], size: [38.0, 108.0], color: "#09071A", gridColor: "#6366F1", gridStep: 7.0, material: "stone", roughness: 0.88)

for k in 0..7:
  pz = k * 12.0 - scroll + 2.0
  if pz > -4.0:
    hTower = 4.5 + ((k * 3) % 5) * 1.4
    s.box("pL_{k}", pos: [-8.5, hTower * 0.5, pz], size: [1.2, hTower, 1.2], color: "#1E1B4B", accent: "#38BDF8", emissive: 0.28, material: "glass", roughness: 0.15)
    s.box("pR_{k}", pos: [8.5, hTower * 0.5, pz], size: [1.2, hTower, 1.2], color: "#1E1B4B", accent: "#EC4899", emissive: 0.28, material: "glass", roughness: 0.15)
    s.box("dashL_{k}", pos: [-1.6, 0.04, pz], size: [0.16, 0.04, 3.2], color: "#38BDF8", emissive: 0.8, castShadow: false, material: "neon")
    s.box("dashR_{k}", pos: [1.6, 0.04, pz], size: [0.16, 0.04, 3.2], color: "#38BDF8", emissive: 0.8, castShadow: false, material: "neon")

s.sphere("synthSun", pos: [0, 15.0, 88.0], radius: 11.0, color: "#F43F5E", emissive: 0.95, glow: true, castShadow: false, segments: 12)
game.car(s, "hero", pos: [steer.x, 0.05, 0.0], rot: [0.0, ptr.x * 0.14, -(ptr.x * 0.22)], scale: 1.05, color: if st.boost > 0.0: "#FDE047" else: "#38BDF8", accent: "#EC4899", emissive: 0.22, glow: st.boost > 0.0)
s.light(pos: [steer.x, 2.2, 2.5], color: "#38BDF8", intensity: 1.8, radius: 16.0)

for sp in 0..3:
  s.particle(pos: [steer.x - 0.38 + (sp % 2) * 0.76, 0.32, -1.6 - sp * 0.7], size: 0.22, color: "#F43F5E", glow: true)

rivalColors = ["#F43F5E", "#F59E0B", "#A855F7", "#10B981", "#FB7185"]
for i in 0..4:
  if st.rz[i] > -4.0 and st.rz[i] < 92.0:
    game.car(s, "rival_{i}", pos: [st.rl[i], 0.05, st.rz[i]], rot: [0, 3.14159, 0], scale: 1.0, color: rivalColors[i], accent: "#0F172A", emissive: 0.16)

for j in 0..2:
  if st.ringZ[j] > -2.0 and st.ringZ[j] < 92.0:
    s.ring("ring_{j}", pos: [st.ringX[j], 1.7, st.ringZ[j]], radius: 1.55, thickness: 0.22, rot: [0, clk.t * 2.2 + j, 0], color: "#FDE047", accent: "#F59E0B", emissive: 0.65, glow: true, material: "metal", metallic: 0.9)

s.overlay(
  title: "المرحلة {stage}/5 • {st.score}",
  titleX: 0.96, titleY: 0.06, titleAlign: "right", titleSize: 12.5,
  bars: [["الدرع", st.hp, 100.0, "#10B981"], ["نيترو", st.nitro, 100.0, "#38BDF8"]],
  banner: if st.over: "💥 انتهى السباق! اضغط 🔄 إعادة السباق" else: null,
  bannerBg: "#881337",
  hint: if not st.over: "اسحب بإصبعك يميناً ويساراً للقيادة 3D" else: null,
  stats: [["السرعة", "{(speed * 8).toInt()} km/h", "#38BDF8"], ["المرحلة", "{stage} / 5", "#EC4899"], ["النقاط", st.score, "#FDE047"]]
)
s.render()
''');
  return ws;
}

QudsWorkspace _buildStarTrench3D() {
  final ws = QudsWorkspace(name: 'Star Trench 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Star Trench 3D",
  "engine": "quds:engine3d + quds:game",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 🚀 معركة الفضاء ثلاثية الأبعاد 3D
use quds:engine3d as e3d
use quds:game as game
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(
  score: 0, hull: 100.0, energy: 100.0, shieldT: 0.0, over: false, scroll: 0.0, nextBolt: 0,
  bx: [0.0, 0.0, 0.0, 0.0], by: [2.0, 2.0, 2.0, 2.0], bz: [-1.0, -1.0, -1.0, -1.0],
  ex: [-3.5, 2.8, 0.0, -2.0, 3.8, -1.2], ey: [2.4, 3.8, 1.8, 4.2, 2.2, 3.2],
  ez: [28.0, 42.0, 56.0, 68.0, 82.0, 94.0], eKind: [0, 1, 0, 1, 0, 1],
  gateX: 0.0, gateY: 3.0, gateZ: 48.0
)
ship = e3d.moveControl("ship", ptr, active: not st.over, scaleX: 5.2, scaleY: 2.4, minX: -4.8, maxX: 4.8, minY: 1.0, maxY: 5.4, offsetY: 2.8, initY: 2.4, smooth: 10.0)

fireLaser():
  if not st.over:
    slot = st.nextBolt % 4
    st.bx[slot] = ship.x
    st.by[slot] = ship.y
    st.bz[slot] = 2.2
    st.nextBolt += 1
    audio.sfx("laser")

@e3d.on("fire", caption: "🔫 ليزر مزدوج")
onFire():
  fireLaser()

@e3d.on("shield", caption: "🛡️ درع طاقة")
onShield():
  if not st.over and st.energy >= 35.0:
    st.shieldT = 2.5
    st.energy -= 35.0
    audio.sfx("powerup")

@e3d.on("reset", caption: "🔄 جولة جديدة")
onReset():
  st.reset()
  ship.reset()
  audio.sfx("powerup")

if not st.over and ptr.down and (clk.frame % 14 == 0):
  fireLaser()

stage = phys.clamp((st.score / 600.0).floor() + 1.0, 1.0, 5.0).toInt()
flySpeed = 20.0 + stage * 4.2

if not st.over:
  st.scroll += flySpeed * clk.dt
  st.energy = phys.clamp(st.energy + clk.dt * 9.0, 0.0, 100.0)
  st.shieldT = math.max(0.0, st.shieldT - clk.dt)
  for b in 0..3:
    if st.bz[b] >= 0.0:
      st.bz[b] = st.bz[b] + 68.0 * clk.dt
      if st.bz[b] > 92.0:
        st.bz[b] = -1.0
  for i in 0..5:
    var z = st.ez[i] - flySpeed * clk.dt
    var x = st.ex[i]
    var y = st.ey[i]
    var hit = false
    for b in 0..3:
      if st.bz[b] >= 0.0 and (st.bz[b] - z).abs() < 3.6 and (st.bx[b] - x).abs() < 1.85 and (st.by[b] - y).abs() < 1.85:
        st.bz[b] = -1.0
        hit = true
        st.score += 110
        audio.sfx("explosion")
    if hit:
      z = 88.0 + ((clk.frame + i * 13) % 18)
      x = (((clk.frame * 3 + i * 17) % 10) - 4.5) * 0.95
      y = 1.4 + ((clk.frame + i * 7) % 4) * 1.05
    else if z < 1.8 and z > -1.5 and (x - ship.x).abs() < 1.6 and (y - ship.y).abs() < 1.5:
      if st.shieldT > 0.0:
        st.score += 80
        audio.sfx("coin")
      else:
        st.hull = math.max(0.0, st.hull - 25.0)
        audio.sfx("explosion")
        if st.hull <= 0.0:
          st.over = true
          audio.sfx("gameover")
      z = 90.0 + i * 6.0
    else if z < -8.0:
      z = 88.0 + i * 5.0
      x = (((clk.frame + i * 23) % 9) - 4.0) * 1.05
      y = 1.3 + ((clk.frame + i * 5) % 4) * 1.0
    st.ez[i] = z
    st.ex[i] = x
    st.ey[i] = y
  st.gateZ -= flySpeed * clk.dt
  if st.gateZ < 1.6 and st.gateZ > -1.5 and (st.gateX - ship.x).abs() < 2.2 and (st.gateY - ship.y).abs() < 2.2:
    st.score += 220
    st.energy = phys.clamp(st.energy + 35.0, 0.0, 100.0)
    st.gateZ = 92.0
    st.gateX = (((clk.frame * 7) % 7) - 3.0) * 1.2
    st.gateY = 1.8 + ((clk.frame * 3) % 3) * 1.1
    audio.sfx("coin")
  if st.gateZ < -8.0:
    st.gateZ = 92.0
    st.gateX = (((clk.frame * 5) % 7) - 3.0) * 1.1

s = e3d.scene("🚀 معركة الفضاء 3D", preset: "space")
s.camera(pos: [ship.x * 0.55, ship.y + 2.1, -8.5], target: [ship.x * 0.35, ship.y, 24.0], fov: 65.0)

s.plane("trenchFloor", pos: [0, 0, 42.0], size: [16.0, 108.0], color: "#0B1224", gridColor: "#0EA5E9", gridStep: 4.0, material: "metal", metallic: 0.65, roughness: 0.30)
ribOff = st.scroll % 12.0
for r in 0..7:
  rz = r * 12.0 - ribOff + 2.0
  if rz > -3.0:
    s.box("wallL_{r}", pos: [-8.2, 4.2, rz], size: [2.2, 8.5, 4.5], color: "#1E293B", accent: "#38BDF8", emissive: 0.12, material: "metal", metallic: 0.78, roughness: 0.28)
    s.box("wallR_{r}", pos: [8.2, 4.2, rz], size: [2.2, 8.5, 4.5], color: "#1E293B", accent: "#38BDF8", emissive: 0.12, material: "metal", metallic: 0.78, roughness: 0.28)
    s.box("stripL_{r}", pos: [-7.0, 4.2, rz], size: [0.16, 0.25, 4.5], color: "#38BDF8", emissive: 0.9, castShadow: false, material: "neon")
    s.box("stripR_{r}", pos: [7.0, 4.2, rz], size: [0.16, 0.25, 4.5], color: "#38BDF8", emissive: 0.9, castShadow: false, material: "neon")

shipColor = if st.shieldT > 0.0: "#34D399" else: "#38BDF8"
game.ship(s, "hero", pos: [ship.x, ship.y, 0.0], rot: [ptr.y * 0.22, 0.0, -ptr.x * 0.45], scale: 1.05, color: shipColor, accent: "#F43F5E", emissive: 0.28, glow: true)
s.light(pos: [ship.x, ship.y, 2.0], color: shipColor, intensity: 1.8, radius: 18.0)

for b in 0..3:
  if st.bz[b] >= 0.0:
    s.box("laserL_{b}", pos: [st.bx[b] - 0.55, st.by[b] - 0.1, st.bz[b]], size: [0.16, 0.16, 2.6], color: "#38BDF8", emissive: 0.95, glow: true, castShadow: false, material: "neon")
    s.box("laserR_{b}", pos: [st.bx[b] + 0.55, st.by[b] - 0.1, st.bz[b]], size: [0.16, 0.16, 2.6], color: "#38BDF8", emissive: 0.95, glow: true, castShadow: false, material: "neon")

for i in 0..5:
  if st.ez[i] > -2.0 and st.ez[i] < 92.0:
    if st.eKind[i] == 0:
      s.sphere("ast_{i}", pos: [st.ex[i], st.ey[i], st.ez[i]], radius: 1.15, rot: [clk.t + i, clk.t * 0.8, 0], color: "#9A4A12", accent: "#D97706", emissive: 0.08, segments: 8, material: "stone", roughness: 0.88)
    else:
      s.pyramid("drone_{i}", pos: [st.ex[i], st.ey[i], st.ez[i]], size: [1.8, 1.5, 2.0], rot: [0.4, clk.t * 2.0 + i, 0], color: "#F43F5E", accent: "#FDA4AF", emissive: 0.35, glow: true, material: "metal", metallic: 0.85, roughness: 0.22)

if st.gateZ > -2.0 and st.gateZ < 92.0:
  s.ring("gate", pos: [st.gateX, st.gateY, st.gateZ], radius: 2.0, thickness: 0.24, rot: [0, 0, clk.t * 1.8], color: "#FDE047", accent: "#38BDF8", emissive: 0.72, glow: true, material: "metal", metallic: 0.9)

for stIdx in 0..10:
  sz = ((stIdx * 19.0 - st.scroll * 1.4) % 80.0 + 80.0) % 80.0 + 4.0
  s.particle(pos: [((stIdx * 37) % 14) - 7.0, 1.0 + ((stIdx * 13) % 7), sz], size: 0.18, color: "#BAE6FD", glow: true)

s.overlay(
  title: "الموجة {stage}/5 • {st.score}",
  titleX: 0.96, titleY: 0.06, titleAlign: "right", titleSize: 12.5,
  bars: [["الهيكل", st.hull, 100.0, "#10B981"], ["الطاقة", st.energy, 100.0, "#38BDF8"]],
  banner: if st.over: "💥 تدمرت المركبة! اضغط 🔄 جولة جديدة" else: null,
  bannerBg: "#881337",
  hint: if not st.over: "المس وحرك للتحليق وإطلاق الليزر تلقائياً" else: null,
  stats: [["الموجة", "{stage} / 5", "#38BDF8"], ["النقاط", st.score, "#FDE047"], ["الهيكل", "{st.hull.toInt()}%", "#10B981"]]
)
s.render()
''');
  return ws;
}

QudsWorkspace _buildSkyMarble3D() {
  final ws = QudsWorkspace(name: 'Sky Marble Physics 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Sky Marble Physics 3D",
  "engine": "quds:engine3d + quds:physics",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 🔮 متاهة الكرة المعلقة 3D (فيزياء)
use quds:physics as phys
use quds:engine3d as e3d
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(stage: 1, score: 0, gems: [true, true, true])
w = phys.world("sky_marble", gravity: [0, -24.0, 0], damping: 0.992, substeps: 4)

buildMaze(stageNum: int):
  w.reset()
  w.plane("deck", normal: [0, 1, 0], offset: 0.0, restitution: 0.45, friction: 0.16)
  w.box("wallN", pos: [0, 0.7, 13.0], size: [18.0, 1.4, 0.8], fixed: true, tag: "wall", color: "#334155", material: "marble", roughness: 0.24)
  w.box("wallS", pos: [0, 0.7, -9.0], size: [18.0, 1.4, 0.8], fixed: true, tag: "wall", color: "#334155", material: "marble", roughness: 0.24)
  w.box("wallW", pos: [-9.0, 0.7, 2.0], size: [0.8, 1.4, 22.8], fixed: true, tag: "wall", color: "#334155", material: "marble", roughness: 0.24)
  w.box("wallE", pos: [9.0, 0.7, 2.0], size: [0.8, 1.4, 22.8], fixed: true, tag: "wall", color: "#334155", material: "marble", roughness: 0.24)
  w.box("obs1", pos: [-2.8 + stageNum * 0.6, 0.75, -2.5], size: [6.0, 1.5, 1.1], fixed: true, tag: "bumper", color: "#7C3AED", material: "marble", roughness: 0.22)
  w.box("obs2", pos: [2.6 - stageNum * 0.5, 0.75, 2.5], size: [6.2, 1.5, 1.1], fixed: true, tag: "bumper", color: "#EC4899", material: "marble", roughness: 0.22)
  w.box("obs3", pos: [-1.5, 0.75, 7.2], size: [5.0 + stageNum * 0.5, 1.5, 1.1], fixed: true, tag: "bumper", color: "#0EA5E9", material: "marble", roughness: 0.22)
  if stageNum >= 3:
    w.box("obs4", pos: [4.2, 0.75, -5.0], size: [1.6, 1.5, 4.2], fixed: true, tag: "bumper", color: "#F59E0B", material: "marble", roughness: 0.22)
  w.sphere("marble", pos: [0.0, 1.4, -6.5], r: 0.68, mass: 1.2, restitution: 0.58, friction: 0.14, tag: "marble", color: "#38BDF8", material: "glossy", roughness: 0.08, glow: true, emissive: 0.45)
  st.gems = [true, true, true]

@e3d.once
initMaze():
  buildMaze(st.stage)

@e3d.on("jump", caption: "⬆️ قفز فيزيائي")
onJump():
  mb = w.body("marble")
  if mb != null and (mb.grounded or mb.y < 1.2):
    w.impulse("marble", [0.0, 13.5, 0.0])
    audio.sfx("jump")

@e3d.on("next", caption: "⏭️ المرحلة التالية")
onNext():
  st.stage = (st.stage % 5) + 1
  buildMaze(st.stage)
  audio.sfx("powerup")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  buildMaze(st.stage)
  audio.sfx("click")

w.setGravity(
  if ptr.down or ptr.active: phys.clamp(ptr.x * 20.0, -18.0, 18.0) else: 0.0,
  -24.0,
  if ptr.down or ptr.active: phys.clamp(ptr.y * 20.0, -18.0, 18.0) else: 0.0
)

onWallBump(ev: Object):
  audio.sfx("hit")

w.onHit(onWallBump, minImpact: 3.5)
w.step(clk.dt)

m = w.body("marble")
gemPos = [[-5.2, 0.9, -1.0], [5.4, 0.9, 4.8], [-4.8, 0.9, 9.8]]
for g in 0..2:
  if st.gems[g] and phys.distance([m.x, m.y, m.z], gemPos[g]) < 1.45:
    st.gems[g] = false
    st.score += 150
    audio.sfx("coin")

goalPos = [0.0, 1.3, 10.6]
if phys.distance([m.x, m.y, m.z], goalPos) < 1.65:
  st.score += 400
  st.stage = (st.stage % 5) + 1
  buildMaze(st.stage)
  audio.sfx("powerup")

s = e3d.scene("🔮 متاهة الكرة المعلقة 3D", preset: "marble")
s.followCamera(target: [m.x, m.y, m.z], offset: [0.0, 8.5, -10.5], lookAhead: [0.0, 0.4, 3.2], fov: 58.0)
s.plane("arenaFloor", pos: [0, 0, 2.0], size: [18.0, 22.0], color: "#131C31", gridColor: "#334155", gridStep: 2.2, material: "marble", roughness: 0.22)
s.attach(w)
s.light(pos: [m.x, m.y + 2.5, m.z], color: "#38BDF8", intensity: 1.9, radius: 14.0)

for g in 0..2:
  if st.gems[g]:
    gp = gemPos[g]
    s.pyramid("gem_{g}", pos: [gp[0], gp[1] + math.sin(clk.t * 3.2 + g) * 0.25, gp[2]], size: [0.85, 1.1, 0.85], rot: [0, clk.t * 2.4 + g, 0], color: "#FDE047", accent: "#F59E0B", emissive: 0.55, glow: true, material: "glass", roughness: 0.10)

s.ring("goal", pos: goalPos, radius: 1.35, thickness: 0.22, rot: [0, clk.t * 2.0, 0], color: "#10B981", accent: "#34D399", emissive: 0.8, glow: true, material: "neon")
s.billboard("🎯 الهدف", pos: [0.0, 3.1, 10.6], color: "#34D399", size: 12.0)

s.overlay(
  title: "المرحلة {st.stage}/5  •  النقاط {st.score}",
  hint: "اسحب على الشاشة لتوجيه جاذبية الكرة 3D نحو البوابة الخضراء",
  stats: [["المرحلة", "{st.stage} / 5", "#A855F7"], ["النقاط", st.score, "#FDE047"], ["سرعة الكرة", "{m.speed.toStringAsFixed(1)} m/s", "#38BDF8"]]
)
s.render()
''');
  return ws;
}

QudsWorkspace _buildTowerDemolition3D() {
  final ws = QudsWorkspace(name: '3D Physics Tower Demolition');
  ws.writeFile('assets/config.json', '''{
  "game": "3D Physics Tower Demolition",
  "engine": "quds:engine3d + quds:physics",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 💥 هدم الأبراج الفيزيائي 3D
use quds:physics as phys
use quds:engine3d as e3d
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(stage: 1, score: 0, shots: 0, ballId: 0, cleared: false)
w = phys.world("tower_demo", gravity: [0, -18.0, 0], damping: 0.994, substeps: 5)

buildTower(stageNum: int):
  w.reset()
  w.plane("ground", normal: [0, 1, 0], offset: 0.0, restitution: 0.35, friction: 0.55)
  layers = 3 + phys.clamp(stageNum * 0.5, 0.0, 2.0).toInt()
  palette = ["#F59E0B", "#EA580C", "#E11D48", "#8B5CF6", "#0EA5E9"]
  for ly in 0..(layers - 1):
    for cx in 0..2:
      w.box("blk_{ly}_{cx}", pos: [(cx - 1.0) * 1.95, 0.8 + ly * 1.62, 14.0 + ((stageNum % 2) * 1.5)], size: [1.55, 1.55, 1.55], mass: 1.4, restitution: 0.25, friction: 0.5, tag: "crate", color: palette[(ly + cx) % 5], material: "stone", roughness: 0.72)
  w.box("crown", pos: [0.0, 0.8 + layers * 1.62, 14.0 + ((stageNum % 2) * 1.5)], size: [1.3, 1.3, 1.3], mass: 1.0, restitution: 0.3, tag: "crown", color: "#FDE047", material: "metal", metallic: 0.92, glow: true, emissive: 0.45)
  st.shots = 0
  st.cleared = false

@e3d.once
initTower():
  buildTower(st.stage)

aimYaw = phys.clamp(ptr.x * 0.45, -0.45, 0.45)
aimPitch = phys.clamp(0.32 + ptr.y * 0.26, 0.14, 0.65)
vx = math.sin(aimYaw) * math.cos(aimPitch) * 24.5
vy = math.sin(aimPitch) * 24.5
vz = math.cos(aimYaw) * math.cos(aimPitch) * 24.5
muzzle = [math.sin(aimYaw) * 1.5, 1.55, -2.2]

@e3d.on("fire", caption: "💥 إطلاق قذيفة")
onFire():
  st.ballId += 1
  st.shots += 1
  w.sphere("ball_{st.ballId}", pos: muzzle, r: 0.58, vel: [vx, vy, vz], mass: 4.5, restitution: 0.45, friction: 0.3, tag: "cannonball", color: "#38BDF8", material: "metal", metallic: 0.9, glow: true, emissive: 0.45)
  audio.sfx("explosion")

@e3d.on("next", caption: "⏭️ برج جديد")
onNext():
  st.stage = (st.stage % 5) + 1
  buildTower(st.stage)
  audio.sfx("powerup")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  buildTower(st.stage)
  audio.sfx("click")

onSmash(ev: Object):
  st.score += (ev.impact * 4).toInt()
  audio.sfx("hit")

w.onHit(onSmash, minImpact: 3.2)
w.step(clk.dt)

var knocked = 0
for b in w.bodies(tag: "crate"):
  if b.y < 1.1 or b.z > 17.5 or b.x.abs() > 4.5:
    knocked += 1

crownBody = w.body("crown")
if not st.cleared and crownBody != null and crownBody.y < 1.3:
  st.cleared = true
  st.score += 500
  audio.sfx("powerup")

s = e3d.scene("💥 هدم الأبراج الفيزيائي 3D", preset: "sunset")
s.camera(pos: [aimYaw * 4.5, 6.2, -10.5], target: [0.0, 3.2, 13.5], fov: 58.0)

s.plane("ground", pos: [0, 0, 14.0], size: [36.0, 56.0], color: "#3A2D23", gridStep: 3.0, material: "stone", roughness: 0.86)
s.box("cannonBase", pos: [0.0, 0.55, -2.8], size: [2.2, 1.1, 2.2], color: "#6B3A1E", accent: "#92400E", material: "wood", roughness: 0.38)
s.cylinder("cannonBarrel", pos: [muzzle[0] * 0.5, 1.35, -2.5], radius: 0.38, height: 2.2, rot: [1.57 - aimPitch, aimYaw, 0], color: "#1E293B", accent: "#64748B", emissive: 0.12, material: "metal", metallic: 0.90, roughness: 0.20)
s.particles(points: phys.ballisticArc(muzzle, [vx, vy, vz], gravity: [0, -18.0, 0], steps: 14, dt: 0.065), size: 0.22, color: "#FDE047", glow: true)
s.attach(w)

s.overlay(
  title: "البرج {st.stage}/5  •  النقاط {st.score}  •  القذائف {st.shots}",
  banner: if st.cleared: "🏆 انهار البرج! اضغط ⏭️ برج جديد" else: null,
  hint: if not st.cleared: "اسحب لتوجيه المسار الذهبي ثم اضغط 💥 إطلاق قذيفة" else: null,
  hintColor: "#FEF3C7",
  stats: [["المرحلة", "{st.stage} / 5", "#F59E0B"], ["المكعبات الساقطة", "{knocked}", "#38BDF8"], ["النقاط", st.score, "#FDE047"]]
)
s.render()
''');
  return ws;
}

QudsWorkspace _buildVoxelParkour3D() {
  final ws = QudsWorkspace(name: 'Cloud Voxel Parkour 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Cloud Voxel Parkour 3D",
  "engine": "quds:engine3d + quds:physics",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 🏃 قفز السحاب ثلاثي الأبعاد 3D
use quds:physics as phys
use quds:engine3d as e3d
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
st = e3d.store(stage: 1, score: 0, jumpsLeft: 2, ringsGot: [false, false, false, false, false])
w = phys.world("voxel_parkour", gravity: [0, -28.0, 0], damping: 0.99, substeps: 4)

platX = [0.0, -2.4, 2.5, -1.8, 2.2, 0.0]
platY = [0.0, 1.3, 2.6, 4.0, 5.4, 6.8]
platZ = [0.0, 6.2, 12.6, 19.2, 25.8, 32.5]

buildCourse(stageNum: int):
  w.reset()
  platColors = ["#0EA5E9", "#10B981", "#8B5CF6", "#F59E0B", "#EC4899", "#FDE047"]
  for i in 0..5:
    pw = 4.6 - phys.clamp(stageNum * 0.25, 0.0, 1.2)
    w.box("plat_{i}", pos: [platX[i], platY[i], platZ[i]], size: [pw, 0.9, 4.2], fixed: true, restitution: 0.1, friction: 0.65, tag: "island", color: platColors[i], material: "grass", roughness: 0.68)
  w.box("player", pos: [0.0, 1.8, 0.0], size: [1.0, 1.0, 1.0], mass: 1.0, restitution: 0.08, friction: 0.4, tag: "hero", color: "#38BDF8", material: "glossy", glow: true, emissive: 0.45)
  st.ringsGot = [false, false, false, false, false]
  st.jumpsLeft = 2

@e3d.once
initCourse():
  buildCourse(st.stage)

var p = w.body("player")
if p.grounded:
  st.jumpsLeft = 2

moveX = if ptr.down or ptr.active: phys.clamp(ptr.x * 8.5, -8.0, 8.0) else: 0.0
moveZ = if ptr.down or ptr.active: phys.clamp((ptr.y + 0.25) * 9.5, -5.0, 9.5) else: 0.0
w.setVelocity("player", [moveX, p.vy, moveZ])

@e3d.on("jump", caption: "⬆️ قفز")
onJump():
  if st.jumpsLeft > 0:
    w.setVelocity("player", [moveX, 13.8, moveZ])
    st.jumpsLeft -= 1
    audio.sfx("jump")

@e3d.on("dash", caption: "⚡ اندفاع للأمام")
onDash():
  w.setVelocity("player", [moveX, math.max(p.vy, 7.5), 11.5])
  audio.sfx("laser")

@e3d.on("reset", caption: "🔄 إعادة")
onReset():
  buildCourse(st.stage)
  audio.sfx("click")

w.step(clk.dt)
p = w.body("player")

if p.y < -6.0:
  w.setPos("player", [0.0, 2.0, 0.0])
  w.setVelocity("player", [0.0, 0.0, 0.0])
  st.jumpsLeft = 2
  audio.sfx("hit")

for i in 1..5:
  idx = i - 1
  if not st.ringsGot[idx] and phys.distance([p.x, p.y, p.z], [platX[i], platY[i] + 1.6, platZ[i]]) < 1.85:
    st.ringsGot[idx] = true
    st.score += 200
    audio.sfx("coin")

if phys.distance([p.x, p.y, p.z], [platX[5], platY[5] + 1.2, platZ[5]]) < 2.2:
  st.score += 500
  st.stage = (st.stage % 5) + 1
  buildCourse(st.stage)
  audio.sfx("powerup")

s = e3d.scene("🏃 قفز السحاب 3D", preset: "sky")
s.followCamera(target: [p.x, p.y, p.z], offset: [0.0, 5.2, -9.2], lookAhead: [0.0, 0.8, 5.0], fov: 62.0)
s.plane("clouds", pos: [0, -6.5, 18.0], size: [90.0, 110.0], color: "#E0F2FE", gridStep: 7.0, opacity: 0.72, material: "matte", roughness: 0.95)
s.attach(w)
s.light(pos: [p.x, p.y + 3.0, p.z], color: "#38BDF8", intensity: 1.5, radius: 14.0)

for i in 1..5:
  if not st.ringsGot[i - 1]:
    s.ring("crown_{i}", pos: [platX[i], platY[i] + 1.65 + math.sin(clk.t * 3.0 + i) * 0.25, platZ[i]], radius: 0.95, thickness: 0.18, rot: [0, clk.t * 2.5 + i, 0], color: "#FDE047", accent: "#F59E0B", emissive: 0.65, glow: true, material: "metal", metallic: 0.92, roughness: 0.16)

s.billboard("👑 القمة", pos: [platX[5], platY[5] + 3.2, platZ[5]], color: "#FEF08A", size: 12.5)
s.overlay(
  title: "المرحلة {st.stage}/5  •  النقاط {st.score}",
  titleColor: "#0F172A", titleBg: "#F8FAFC",
  hint: "اسحب للتحرك 3D واستخدم ⬆️ قفز (قفز مزدوج) و ⚡ اندفاع",
  hintColor: "#0F172A", hintBg: "#E0F2FE",
  stats: [["المرحلة", "{st.stage} / 5", "#10B981"], ["النقاط", st.score, "#F59E0B"], ["الارتفاع", "{p.y.toStringAsFixed(1)} m", "#0EA5E9"]]
)
s.render()
''');
  return ws;
}
