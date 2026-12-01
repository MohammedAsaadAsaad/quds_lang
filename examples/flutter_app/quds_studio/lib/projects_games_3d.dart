/// 5 Flagship Real-Time 3D Games written 100% in interpreted Quds (`.quds`)
/// powered by Quds Studio's built-in `quds:engine3d` 3D engine & `quds:physics`
/// rigid-body physics engine.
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
# 🏎️ سباق النيون ثلاثي الأبعاد 3D (Cyber Neon 3D Racer)
# 100% لغة قدس المفسرة — محرك quds:engine3d + quds:audio
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
nitroClicks = e3d.button("nitro", caption: "⚡ تيربو نيترو")
resetClicks = e3d.button("restart", caption: "🔄 إعادة السباق")

lastReset = e3d.state("lastReset", 0)
lastNitro = e3d.state("lastNitro", 0)
var carX = e3d.state("carX", 0.0)
var dist = e3d.state("dist", 0.0)
var score = e3d.state("score", 0)
var hp = e3d.state("hp", 100.0)
var nitro = e3d.state("nitro", 100.0)
var boostTimer = e3d.state("boost", 0.0)
var over = e3d.state("over", false)

# Obstacle Z positions & lanes (5 rival cars + 3 turbo rings)
var rz = e3d.state("rz", [22.0, 40.0, 58.0, 76.0, 94.0])
var rl = e3d.state("rl", [-3.2, 0.0, 3.2, -3.2, 3.2])
var ringZ = e3d.state("ringZ", [30.0, 62.0, 92.0])
var ringX = e3d.state("ringX", [0.0, -3.2, 3.2])

if resetClicks > lastReset:
  e3d.setState("lastReset", resetClicks)
  carX = 0.0
  dist = 0.0
  score = 0
  hp = 100.0
  nitro = 100.0
  boostTimer = 0.0
  over = false
  rz = [22.0, 40.0, 58.0, 76.0, 94.0]
  rl = [-3.2, 0.0, 3.2, -3.2, 3.2]
  ringZ = [30.0, 62.0, 92.0]
  ringX = [0.0, -3.2, 3.2]
  audio.sfx("powerup")

if nitroClicks > lastNitro:
  e3d.setState("lastNitro", nitroClicks)
  if not over and nitro >= 25.0:
    boostTimer = 1.6
    nitro = nitro - 25.0
    audio.sfx("laser")

stage = phys.clamp((dist / 260.0).floor() + 1.0, 1.0, 5.0).toInt()
baseSpeed = 24.0 + stage * 5.0
var speed = baseSpeed
if boostTimer > 0.0:
  speed = baseSpeed * 1.55
  boostTimer = math.max(0.0, boostTimer - clk.dt)

if not over:
  targetX = phys.clamp(ptr.x * 5.0, -4.2, 4.2)
  carX = phys.lerp(carX, targetX, phys.clamp(clk.dt * 11.0, 0.0, 1.0))
  dist = dist + speed * clk.dt
  score = score + (speed * clk.dt * 1.4).toInt()
  nitro = phys.clamp(nitro + clk.dt * 7.5, 0.0, 100.0)

  # Move rival traffic cars
  for i in 0..4:
    var z = rz[i] - (speed * 0.78) * clk.dt
    var lx = rl[i]
    if z < 2.2 and z > -1.8 and (lx - carX).abs() < 1.55:
      if boostTimer > 0.0:
        score = score + 120
        z = 92.0 + i * 7.0
        audio.sfx("coin")
      else:
        hp = math.max(0.0, hp - 28.0)
        z = 95.0 + i * 6.0
        audio.sfx("explosion")
        if hp <= 0.0:
          over = true
          audio.sfx("gameover")
    if z < -10.0:
      z = 92.0 + ((clk.frame + i * 19) % 18)
      laneIdx = (clk.frame + i * 7) % 3
      lx = (laneIdx - 1) * 3.2
    rz[i] = z
    rl[i] = lx

  # Move golden turbo rings
  for j in 0..2:
    var gz = ringZ[j] - speed * clk.dt
    var gx = ringX[j]
    if gz < 1.8 and gz > -1.5 and (gx - carX).abs() < 2.0:
      score = score + 250
      nitro = phys.clamp(nitro + 30.0, 0.0, 100.0)
      gz = 96.0 + j * 14.0
      laneR = (clk.frame + j * 5) % 3
      gx = (laneR - 1) * 3.2
      audio.sfx("coin")
    if gz < -8.0:
      gz = 96.0 + j * 12.0
      laneR = (clk.frame + j * 11) % 3
      gx = (laneR - 1) * 3.2
    ringZ[j] = gz
    ringX[j] = gx

e3d.setState("carX", carX)
e3d.setState("dist", dist)
e3d.setState("score", score)
e3d.setState("hp", hp)
e3d.setState("nitro", nitro)
e3d.setState("boost", boostTimer)
e3d.setState("over", over)
e3d.setState("rz", rz)
e3d.setState("rl", rl)
e3d.setState("ringZ", ringZ)
e3d.setState("ringX", ringX)

# Build rich 3D Synthwave Scene
s = e3d.scene(
  "🏎️ سباق النيون ثلاثي الأبعاد",
  sky: ["#030712", "#170B3B", "#4C1D95", "#DB2777"],
  fog: "#2E1065",
  fogNear: 28.0,
  fogFar: 98.0,
  ambient: 0.42,
  sun: [0.25, 0.7, 0.65],
  sunColor: "#FDE047"
)

camRollOffset = carX * 0.65
s.camera(
  pos: [camRollOffset, 4.4, -9.2],
  target: [carX * 0.45, 1.0, 20.0],
  fov: 64.0
)

# Animated synthwave asphalt highway & stone desert flanks (elevation-layered!)
scroll = dist % 8.0
s.plane("road", pos: [0, 0, 38.0], size: [14.0, 108.0], color: "#111827", gridColor: "#EC4899", gridStep: 4.5, material: "asphalt", roughness: 0.80)
s.plane("desertL", pos: [-26.0, -0.08, 38.0], size: [38.0, 108.0], color: "#09071A", gridColor: "#6366F1", gridStep: 7.0, material: "stone", roughness: 0.88)
s.plane("desertR", pos: [26.0, -0.08, 38.0], size: [38.0, 108.0], color: "#09071A", gridColor: "#6366F1", gridStep: 7.0, material: "stone", roughness: 0.88)

# Glowing roadside glass neon towers & lane markers scrolling past
for k in 0..7:
  pz = k * 12.0 - scroll + 2.0
  if pz > -4.0:
    hTower = 4.5 + ((k * 3) % 5) * 1.4
    s.box("pL_{k}", pos: [-8.5, hTower * 0.5, pz], size: [1.2, hTower, 1.2], color: "#1E1B4B", accent: "#38BDF8", emissive: 0.28, material: "glass", roughness: 0.15)
    s.box("pR_{k}", pos: [8.5, hTower * 0.5, pz], size: [1.2, hTower, 1.2], color: "#1E1B4B", accent: "#EC4899", emissive: 0.28, material: "glass", roughness: 0.15)
    s.box("dashL_{k}", pos: [-1.6, 0.04, pz], size: [0.16, 0.04, 3.2], color: "#38BDF8", emissive: 0.8, castShadow: false, material: "neon")
    s.box("dashR_{k}", pos: [1.6, 0.04, pz], size: [0.16, 0.04, 3.2], color: "#38BDF8", emissive: 0.8, castShadow: false, material: "neon")

# Giant Synthwave Sun on the horizon
s.sphere("synthSun", pos: [0, 15.0, 88.0], radius: 11.0, color: "#F43F5E", emissive: 0.95, glow: true, castShadow: false, segments: 12)

# Hero 3D Neon Sports Car
tilt = -(ptr.x * 0.22)
var heroColor = "#38BDF8"
if boostTimer > 0.0:
  heroColor = "#FDE047"
s.car("hero", pos: [carX, 0.05, 0.0], rot: [0.0, ptr.x * 0.14, tilt], scale: 1.05, color: heroColor, accent: "#EC4899", emissive: 0.22, glow: boostTimer > 0.0)
s.light(pos: [carX, 2.2, 2.5], color: "#38BDF8", intensity: 1.8, radius: 16.0)

# Thruster exhaust sparks
for sp in 0..3:
  s.particle(
    pos: [carX - 0.38 + (sp % 2) * 0.76, 0.32, -1.6 - sp * 0.7],
    size: 0.22,
    color: "#F43F5E",
    glow: true
  )

# Rival 3D Traffic Cars
rivalColors = ["#F43F5E", "#F59E0B", "#A855F7", "#10B981", "#FB7185"]
for i in 0..4:
  if rz[i] > -4.0 and rz[i] < 92.0:
    s.car("rival_{i}", pos: [rl[i], 0.05, rz[i]], rot: [0, 3.14159, 0], scale: 1.0, color: rivalColors[i], accent: "#0F172A", emissive: 0.16)

# Golden Metallic Turbo Rings
for j in 0..2:
  if ringZ[j] > -2.0 and ringZ[j] < 92.0:
    s.ring("ring_{j}", pos: [ringX[j], 1.7, ringZ[j]], radius: 1.55, thickness: 0.22, rot: [0, clk.t * 2.2 + j, 0], color: "#FDE047", accent: "#F59E0B", emissive: 0.65, glow: true, material: "metal", metallic: 0.9)

# Screen-space HUD
s.hudBar("الدرع", value: hp, max: 100.0, x: 0.04, y: 0.04, width: 0.34, color: "#10B981")
s.hudBar("نيترو", value: nitro, max: 100.0, x: 0.04, y: 0.095, width: 0.34, color: "#38BDF8")
s.hud("المرحلة {stage}/5 • {score}", x: 0.96, y: 0.06, color: "#F8FAFC", size: 12.5, align: "right", bg: "#0F172A")
if over:
  s.hud("💥 انتهى السباق! اضغط 🔄 إعادة السباق", x: 0.5, y: 0.5, color: "#FEF08A", size: 17.0, bg: "#881337")
else:
  s.hud("اسحب بإصبعك يميناً ويساراً للقيادة 3D", x: 0.5, y: 0.94, color: "#CBD5E1", size: 11.5)

s.readout("السرعة", "{(speed * 8).toInt()} km/h", color: "#38BDF8")
s.readout("المرحلة", "{stage} / 5", color: "#EC4899")
s.readout("النقاط", score, color: "#FDE047")
s.render()
''');
  return ws;
}

QudsWorkspace _buildStarTrench3D() {
  final ws = QudsWorkspace(name: 'Star Trench 3D');
  ws.writeFile('assets/config.json', '''{
  "game": "Star Trench 3D",
  "engine": "quds:engine3d",
  "stages": 5
}''');
  ws.writeFile('main.quds', r'''
# 🚀 معركة الفضاء ثلاثية الأبعاد 3D (Star Trench 3D)
# مقاتلة فضائية 3D داخل خندق نيون مع إطلاق ليزر مزدوج وكويكبات وبوابات طاقة
use quds:engine3d as e3d
use quds:physics as phys
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
fireClicks = e3d.button("fire", caption: "🔫 ليزر مزدوج")
shieldClicks = e3d.button("shield", caption: "🛡️ درع طاقة")
resetClicks = e3d.button("reset", caption: "🔄 جولة جديدة")

lastReset = e3d.state("lastReset", 0)
lastFire = e3d.state("lastFire", 0)
lastShield = e3d.state("lastShield", 0)
var sx = e3d.state("sx", 0.0)
var sy = e3d.state("sy", 2.4)
var score = e3d.state("score", 0)
var hull = e3d.state("hull", 100.0)
var energy = e3d.state("energy", 100.0)
var shieldT = e3d.state("shieldT", 0.0)
var over = e3d.state("over", false)
var scroll = e3d.state("scroll", 0.0)

# Active laser bolts (4 slots: x, y, z; z < 0 means inactive)
var bx = e3d.state("bx", [0.0, 0.0, 0.0, 0.0])
var by = e3d.state("by", [2.0, 2.0, 2.0, 2.0])
var bz = e3d.state("bz", [-1.0, -1.0, -1.0, -1.0])
var nextBolt = e3d.state("nextBolt", 0)

# 6 Asteroid/Enemy targets in 3D space
var ex = e3d.state("ex", [-3.5, 2.8, 0.0, -2.0, 3.8, -1.2])
var ey = e3d.state("ey", [2.4, 3.8, 1.8, 4.2, 2.2, 3.2])
var ez = e3d.state("ez", [28.0, 42.0, 56.0, 68.0, 82.0, 94.0])
var eKind = e3d.state("eKind", [0, 1, 0, 1, 0, 1])

# Warp gate ring
var gateX = e3d.state("gateX", 0.0)
var gateY = e3d.state("gateY", 3.0)
var gateZ = e3d.state("gateZ", 48.0)

if resetClicks > lastReset:
  e3d.setState("lastReset", resetClicks)
  sx = 0.0
  sy = 2.4
  score = 0
  hull = 100.0
  energy = 100.0
  shieldT = 0.0
  over = false
  bz = [-1.0, -1.0, -1.0, -1.0]
  ez = [28.0, 42.0, 56.0, 68.0, 82.0, 94.0]
  gateZ = 48.0
  audio.sfx("powerup")

if shieldClicks > lastShield:
  e3d.setState("lastShield", shieldClicks)
  if not over and energy >= 35.0:
    shieldT = 2.5
    energy = energy - 35.0
    audio.sfx("powerup")

stage = phys.clamp((score / 600.0).floor() + 1.0, 1.0, 5.0).toInt()
flySpeed = 20.0 + stage * 4.2

# Fire twin laser bolts on button tap OR auto-fire while holding touch
autoFire = (not over) and (ptr.down and (clk.frame % 14 == 0))
if (not over) and (fireClicks > lastFire or autoFire):
  e3d.setState("lastFire", fireClicks)
  slot = nextBolt % 4
  bx[slot] = sx
  by[slot] = sy
  bz[slot] = 2.2
  nextBolt = nextBolt + 1
  audio.sfx("laser")

if not over:
  tx = phys.clamp(ptr.x * 5.2, -4.8, 4.8)
  ty = phys.clamp(2.8 + ptr.y * 2.4, 1.0, 5.4)
  sx = phys.lerp(sx, tx, phys.clamp(clk.dt * 10.0, 0.0, 1.0))
  sy = phys.lerp(sy, ty, phys.clamp(clk.dt * 10.0, 0.0, 1.0))
  scroll = scroll + flySpeed * clk.dt
  energy = phys.clamp(energy + clk.dt * 9.0, 0.0, 100.0)
  if shieldT > 0.0:
    shieldT = math.max(0.0, shieldT - clk.dt)

  # Advance laser bolts
  for b in 0..3:
    if bz[b] >= 0.0:
      bz[b] = bz[b] + 68.0 * clk.dt
      if bz[b] > 92.0:
        bz[b] = -1.0

  # Advance enemies & check laser + ship collisions
  for i in 0..5:
    var z = ez[i] - flySpeed * clk.dt
    var x = ex[i]
    var y = ey[i]
    var hit = false
    for b in 0..3:
      if bz[b] >= 0.0 and (bz[b] - z).abs() < 3.6 and (bx[b] - x).abs() < 1.85 and (by[b] - y).abs() < 1.85:
        bz[b] = -1.0
        hit = true
        score = score + 110
        audio.sfx("explosion")
    if hit:
      z = 88.0 + ((clk.frame + i * 13) % 18)
      x = (((clk.frame * 3 + i * 17) % 10) - 4.5) * 0.95
      y = 1.4 + ((clk.frame + i * 7) % 4) * 1.05
    else if z < 1.8 and z > -1.5 and (x - sx).abs() < 1.6 and (y - sy).abs() < 1.5:
      if shieldT > 0.0:
        score = score + 80
        audio.sfx("coin")
      else:
        hull = math.max(0.0, hull - 25.0)
        audio.sfx("explosion")
        if hull <= 0.0:
          over = true
          audio.sfx("gameover")
      z = 90.0 + i * 6.0
    else if z < -8.0:
      z = 88.0 + i * 5.0
      x = (((clk.frame + i * 23) % 9) - 4.0) * 1.05
      y = 1.3 + ((clk.frame + i * 5) % 4) * 1.0
    ez[i] = z
    ex[i] = x
    ey[i] = y

  # Warp gate bonus ring
  gateZ = gateZ - flySpeed * clk.dt
  if gateZ < 1.6 and gateZ > -1.5 and (gateX - sx).abs() < 2.2 and (gateY - sy).abs() < 2.2:
    score = score + 220
    energy = phys.clamp(energy + 35.0, 0.0, 100.0)
    gateZ = 92.0
    gateX = (((clk.frame * 7) % 7) - 3.0) * 1.2
    gateY = 1.8 + ((clk.frame * 3) % 3) * 1.1
    audio.sfx("coin")
  if gateZ < -8.0:
    gateZ = 92.0
    gateX = (((clk.frame * 5) % 7) - 3.0) * 1.1

e3d.setState("sx", sx)
e3d.setState("sy", sy)
e3d.setState("score", score)
e3d.setState("hull", hull)
e3d.setState("energy", energy)
e3d.setState("shieldT", shieldT)
e3d.setState("over", over)
e3d.setState("scroll", scroll)
e3d.setState("bx", bx)
e3d.setState("by", by)
e3d.setState("bz", bz)
e3d.setState("nextBolt", nextBolt)
e3d.setState("ex", ex)
e3d.setState("ey", ey)
e3d.setState("ez", ez)
e3d.setState("gateX", gateX)
e3d.setState("gateY", gateY)
e3d.setState("gateZ", gateZ)

# Build Deep-Space Trench 3D Scene
s = e3d.scene(
  "🚀 معركة الفضاء 3D",
  sky: ["#020617", "#07132B", "#0F294A"],
  fog: "#07132B",
  fogNear: 26.0,
  fogFar: 96.0,
  ambient: 0.36,
  sun: [-0.4, 0.8, -0.3],
  sunColor: "#E0F2FE"
)

s.camera(
  pos: [sx * 0.55, sy + 2.1, -8.5],
  target: [sx * 0.35, sy, 24.0],
  fov: 65.0
)

# Metallic trench floor & armored canyon ribs
s.plane("trenchFloor", pos: [0, 0, 42.0], size: [16.0, 108.0], color: "#0B1224", gridColor: "#0EA5E9", gridStep: 4.0, material: "metal", metallic: 0.65, roughness: 0.30)
ribOff = scroll % 12.0
for r in 0..7:
  rz = r * 12.0 - ribOff + 2.0
  if rz > -3.0:
    s.box("wallL_{r}", pos: [-8.2, 4.2, rz], size: [2.2, 8.5, 4.5], color: "#1E293B", accent: "#38BDF8", emissive: 0.12, material: "metal", metallic: 0.78, roughness: 0.28)
    s.box("wallR_{r}", pos: [8.2, 4.2, rz], size: [2.2, 8.5, 4.5], color: "#1E293B", accent: "#38BDF8", emissive: 0.12, material: "metal", metallic: 0.78, roughness: 0.28)
    s.box("stripL_{r}", pos: [-7.0, 4.2, rz], size: [0.16, 0.25, 4.5], color: "#38BDF8", emissive: 0.9, castShadow: false, material: "neon")
    s.box("stripR_{r}", pos: [7.0, 4.2, rz], size: [0.16, 0.25, 4.5], color: "#38BDF8", emissive: 0.9, castShadow: false, material: "neon")

# Hero 3D Starfighter
var shipColor = "#38BDF8"
if shieldT > 0.0:
  shipColor = "#34D399"
s.ship("hero", pos: [sx, sy, 0.0], rot: [ptr.y * 0.22, 0.0, -ptr.x * 0.45], scale: 1.05, color: shipColor, accent: "#F43F5E", emissive: 0.28, glow: true)
s.light(pos: [sx, sy, 2.0], color: shipColor, intensity: 1.8, radius: 18.0)

# Twin Laser Bolts
for b in 0..3:
  if bz[b] >= 0.0:
    s.box("laserL_{b}", pos: [bx[b] - 0.55, by[b] - 0.1, bz[b]], size: [0.16, 0.16, 2.6], color: "#38BDF8", emissive: 0.95, glow: true, castShadow: false, material: "neon")
    s.box("laserR_{b}", pos: [bx[b] + 0.55, by[b] - 0.1, bz[b]], size: [0.16, 0.16, 2.6], color: "#38BDF8", emissive: 0.95, glow: true, castShadow: false, material: "neon")

# 3D Rocky Asteroids & Metallic Enemy Drones
for i in 0..5:
  if ez[i] > -2.0 and ez[i] < 92.0:
    if eKind[i] == 0:
      s.sphere("ast_{i}", pos: [ex[i], ey[i], ez[i]], radius: 1.15, rot: [clk.t + i, clk.t * 0.8, 0], color: "#9A4A12", accent: "#D97706", emissive: 0.08, segments: 8, material: "stone", roughness: 0.88)
    else:
      s.pyramid("drone_{i}", pos: [ex[i], ey[i], ez[i]], size: [1.8, 1.5, 2.0], rot: [0.4, clk.t * 2.0 + i, 0], color: "#F43F5E", accent: "#FDA4AF", emissive: 0.35, glow: true, material: "metal", metallic: 0.85, roughness: 0.22)

# Metallic Warp Gate Ring
if gateZ > -2.0 and gateZ < 92.0:
  s.ring("gate", pos: [gateX, gateY, gateZ], radius: 2.0, thickness: 0.24, rot: [0, 0, clk.t * 1.8], color: "#FDE047", accent: "#38BDF8", emissive: 0.72, glow: true, material: "metal", metallic: 0.9)

# Star speed streaks
for st in 0..10:
  sz = ((st * 19.0 - scroll * 1.4) % 80.0 + 80.0) % 80.0 + 4.0
  s.particle(pos: [((st * 37) % 14) - 7.0, 1.0 + ((st * 13) % 7), sz], size: 0.18, color: "#BAE6FD", glow: true)

s.hudBar("الهيكل", value: hull, max: 100.0, x: 0.04, y: 0.04, width: 0.34, color: "#10B981")
s.hudBar("الطاقة", value: energy, max: 100.0, x: 0.04, y: 0.095, width: 0.34, color: "#38BDF8")
s.hud("الموجة {stage}/5 • {score}", x: 0.96, y: 0.06, color: "#F8FAFC", size: 12.5, align: "right", bg: "#0F172A")
if over:
  s.hud("💥 تدمرت المركبة! اضغط 🔄 جولة جديدة", x: 0.5, y: 0.5, color: "#FEF08A", size: 16.5, bg: "#881337")
else:
  s.hud("المس وحرك للتحليق وإطلاق الليزر تلقائياً", x: 0.5, y: 0.94, color: "#CBD5E1", size: 11.5)

s.readout("الموجة", "{stage} / 5", color: "#38BDF8")
s.readout("النقاط", score, color: "#FDE047")
s.readout("الهيكل", "{hull.toInt()}%", color: "#10B981")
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
# 🔮 متاهة الكرة المعلقة 3D (Sky Marble Physics 3D)
# مدعومة بمحرك الفيزياء الحقيقي quds:physics + quds:engine3d
use quds:physics as phys
use quds:engine3d as e3d
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
jumpClicks = e3d.button("jump", caption: "⬆️ قفز فيزيائي")
nextClicks = e3d.button("next", caption: "⏭️ المرحلة التالية")
resetClicks = e3d.button("reset", caption: "🔄 إعادة")

var stage = e3d.state("stage", 1)
var score = e3d.state("score", 0)
var lastJump = e3d.state("lastJump", 0)
var lastNext = e3d.state("lastNext", 0)
var lastReset = e3d.state("lastReset", 0)
var needBuild = e3d.state("needBuild", true)
var gems = e3d.state("gems", [true, true, true])

if nextClicks > lastNext:
  e3d.setState("lastNext", nextClicks)
  stage = (stage % 5) + 1
  needBuild = true
  audio.sfx("powerup")

if resetClicks > lastReset:
  e3d.setState("lastReset", resetClicks)
  needBuild = true
  audio.sfx("click")

w = phys.world("sky_marble", gravity: [0, -24.0, 0], damping: 0.992, substeps: 4)

if needBuild or clk.frame == 0:
  w.reset()
  w.plane("deck", normal: [0, 1, 0], offset: 0.0, restitution: 0.45, friction: 0.16)
  # Arena boundary walls
  w.box("wallN", pos: [0, 0.7, 13.0], size: [18.0, 1.4, 0.8], fixed: true, tag: "wall", color: "#334155")
  w.box("wallS", pos: [0, 0.7, -9.0], size: [18.0, 1.4, 0.8], fixed: true, tag: "wall", color: "#334155")
  w.box("wallW", pos: [-9.0, 0.7, 2.0], size: [0.8, 1.4, 22.8], fixed: true, tag: "wall", color: "#334155")
  w.box("wallE", pos: [9.0, 0.7, 2.0], size: [0.8, 1.4, 22.8], fixed: true, tag: "wall", color: "#334155")
  # Stage-specific 3D maze bumpers
  w.box("obs1", pos: [-2.8 + stage * 0.6, 0.75, -2.5], size: [6.0, 1.5, 1.1], fixed: true, tag: "bumper", color: "#7C3AED")
  w.box("obs2", pos: [2.6 - stage * 0.5, 0.75, 2.5], size: [6.2, 1.5, 1.1], fixed: true, tag: "bumper", color: "#EC4899")
  w.box("obs3", pos: [-1.5, 0.75, 7.2], size: [5.0 + stage * 0.5, 1.5, 1.1], fixed: true, tag: "bumper", color: "#0EA5E9")
  if stage >= 3:
    w.box("obs4", pos: [4.2, 0.75, -5.0], size: [1.6, 1.5, 4.2], fixed: true, tag: "bumper", color: "#F59E0B")
  # Player marble sphere
  w.sphere("marble", pos: [0.0, 1.4, -6.5], radius: 0.68, mass: 1.2, restitution: 0.58, friction: 0.14, tag: "marble", color: "#38BDF8")
  gems = [true, true, true]
  needBuild = false

# Tilt 3D gravity smoothly with finger drag!
var gx = 0.0
var gz = 0.0
if ptr.down or ptr.active:
  gx = phys.clamp(ptr.x * 20.0, -18.0, 18.0)
  gz = phys.clamp(ptr.y * 20.0, -18.0, 18.0)
w.setGravity(gx, -24.0, gz)

if jumpClicks > lastJump:
  e3d.setState("lastJump", jumpClicks)
  mb = w.body("marble")
  if mb != null and (mb.grounded or mb.y < 1.2):
    w.impulse("marble", [0.0, 13.5, 0.0])
    audio.sfx("jump")

events = w.step(clk.dt)
for ev in events:
  if ev.impact > 3.5:
    audio.sfx("hit")

m = w.body("marble")
mx = m.x
my = m.y
mz = m.z

# Collectible 3D gems
gemPos = [[-5.2, 0.9, -1.0], [5.4, 0.9, 4.8], [-4.8, 0.9, 9.8]]
for g in 0..2:
  if gems[g]:
    gp = gemPos[g]
    if phys.distance([mx, my, mz], gp) < 1.45:
      gems[g] = false
      score = score + 150
      audio.sfx("coin")

# Goal warp ring at the far end of the maze
goalPos = [0.0, 1.3, 10.6]
if phys.distance([mx, my, mz], goalPos) < 1.65:
  score = score + 400
  stage = (stage % 5) + 1
  needBuild = true
  audio.sfx("powerup")

e3d.setState("stage", stage)
e3d.setState("score", score)
e3d.setState("needBuild", needBuild)
e3d.setState("gems", gems)

# Render 3D Sky Arena with 1-line syncPhysics!
s = e3d.scene(
  "🔮 متاهة الكرة المعلقة 3D",
  sky: ["#020617", "#1E1B4B", "#3B0764"],
  fog: "#1E1B4B",
  fogNear: 22.0,
  fogFar: 75.0,
  ambient: 0.42,
  sun: [0.45, 0.85, -0.3]
)

s.followCamera(
  target: [mx, my, mz],
  offset: [0.0, 8.5, -10.5],
  lookAhead: [0.0, 0.4, 3.2],
  fov: 58.0
)

s.plane("arenaFloor", pos: [0, 0, 2.0], size: [18.0, 22.0], color: "#131C31", gridColor: "#334155", gridStep: 2.2, material: "marble", roughness: 0.22)

# Sync ALL rigid bodies from quds:physics in ONE single line!
s.syncPhysics(w, glowTags: ["marble"], emissiveTags: ["marble"], material: "marble", roughness: 0.24)
s.light(pos: [mx, my + 2.5, mz], color: "#38BDF8", intensity: 1.9, radius: 14.0)

# Draw remaining floating golden crystal gems
for g in 0..2:
  if gems[g]:
    gp = gemPos[g]
    bob = math.sin(clk.t * 3.2 + g) * 0.25
    s.pyramid("gem_{g}", pos: [gp[0], gp[1] + bob, gp[2]], size: [0.85, 1.1, 0.85], rot: [0, clk.t * 2.4 + g, 0], color: "#FDE047", accent: "#F59E0B", emissive: 0.55, glow: true, material: "glass", roughness: 0.10)

# Spinning goal portal ring
s.ring("goal", pos: goalPos, radius: 1.35, thickness: 0.22, rot: [0, clk.t * 2.0, 0], color: "#10B981", accent: "#34D399", emissive: 0.8, glow: true, material: "neon")
s.billboard("🎯 الهدف", pos: [0.0, 3.1, 10.6], color: "#34D399", size: 12.0)

s.hud("المرحلة {stage}/5  •  النقاط {score}", x: 0.5, y: 0.055, color: "#F8FAFC", size: 13.5, bg: "#0F172A")
s.hud("اسحب على الشاشة لتوجيه جاذبية الكرة 3D نحو البوابة الخضراء", x: 0.5, y: 0.94, color: "#CBD5E1", size: 11.5)

s.readout("المرحلة", "{stage} / 5", color: "#A855F7")
s.readout("النقاط", score, color: "#FDE047")
s.readout("سرعة الكرة", "{m.speed.toStringAsFixed(1)} m/s", color: "#38BDF8")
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
# 💥 هدم الأبراج الفيزيائي 3D (Tower Demolition 3D)
# محرك الفيزياء quds:physics + معاينة المسار الباليستي phys.ballisticArc + quds:engine3d
use quds:physics as phys
use quds:engine3d as e3d
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
fireClicks = e3d.button("fire", caption: "💥 إطلاق قذيفة")
nextClicks = e3d.button("next", caption: "⏭️ برج جديد")
resetClicks = e3d.button("reset", caption: "🔄 إعادة")

var stage = e3d.state("stage", 1)
var score = e3d.state("score", 0)
var shots = e3d.state("shots", 0)
var lastFire = e3d.state("lastFire", 0)
var lastNext = e3d.state("lastNext", 0)
var lastReset = e3d.state("lastReset", 0)
var needBuild = e3d.state("needBuild", true)
var ballId = e3d.state("ballId", 0)
var cleared = e3d.state("cleared", false)

if nextClicks > lastNext:
  e3d.setState("lastNext", nextClicks)
  stage = (stage % 5) + 1
  needBuild = true
  audio.sfx("powerup")

if resetClicks > lastReset:
  e3d.setState("lastReset", resetClicks)
  needBuild = true
  audio.sfx("click")

w = phys.world("tower_demo", gravity: [0, -18.0, 0], damping: 0.994, substeps: 5)

if needBuild or clk.frame == 0:
  w.reset()
  w.plane("ground", normal: [0, 1, 0], offset: 0.0, restitution: 0.35, friction: 0.55)
  # Build a 3D architectural fortress tower depending on stage (1..5)
  layers = 3 + phys.clamp(stage * 0.5, 0.0, 2.0).toInt()
  cols = 3
  palette = ["#F59E0B", "#EA580C", "#E11D48", "#8B5CF6", "#0EA5E9"]
  for ly in 0..(layers - 1):
    for cx in 0..(cols - 1):
      bx = (cx - 1.0) * 1.95
      by = 0.8 + ly * 1.62
      bz = 14.0 + ((stage % 2) * 1.5)
      c = palette[(ly + cx) % 5]
      w.box("blk_{ly}_{cx}", pos: [bx, by, bz], size: [1.55, 1.55, 1.55], mass: 1.4, restitution: 0.25, friction: 0.5, tag: "crate", color: c)
  # Golden treasure crown cube on top
  w.box("crown", pos: [0.0, 0.8 + layers * 1.62, 14.0 + ((stage % 2) * 1.5)], size: [1.3, 1.3, 1.3], mass: 1.0, restitution: 0.3, tag: "crown", color: "#FDE047")
  shots = 0
  cleared = false
  needBuild = false

# Aim 3D cannon smoothly using touch coordinates
aimYaw = phys.clamp(ptr.x * 0.45, -0.45, 0.45)
aimPitch = phys.clamp(0.32 + ptr.y * 0.26, 0.14, 0.65)
launchSpeed = 24.5
vx = math.sin(aimYaw) * math.cos(aimPitch) * launchSpeed
vy = math.sin(aimPitch) * launchSpeed
vz = math.cos(aimYaw) * math.cos(aimPitch) * launchSpeed
muzzle = [math.sin(aimYaw) * 1.5, 1.55, -2.2]

if fireClicks > lastFire:
  e3d.setState("lastFire", fireClicks)
  ballId = ballId + 1
  shots = shots + 1
  w.sphere(
    "ball_{ballId}",
    pos: muzzle,
    radius: 0.58,
    vel: [vx, vy, vz],
    mass: 4.5,
    restitution: 0.45,
    friction: 0.3,
    tag: "cannonball",
    color: "#38BDF8"
  )
  audio.sfx("explosion")

events = w.step(clk.dt)
for ev in events:
  if ev.impact > 3.2:
    score = score + (ev.impact * 4).toInt()
    audio.sfx("hit")

# Count how many tower blocks have been knocked down!
var knocked = 0
crates = w.bodies(tag: "crate")
for b in crates:
  if b.y < 1.1 or b.z > 17.5 or b.x.abs() > 4.5:
    knocked = knocked + 1

crownBody = w.body("crown")
if not cleared and crownBody != null and crownBody.y < 1.3:
  cleared = true
  score = score + 500
  audio.sfx("powerup")

e3d.setState("stage", stage)
e3d.setState("score", score)
e3d.setState("shots", shots)
e3d.setState("needBuild", needBuild)
e3d.setState("ballId", ballId)
e3d.setState("cleared", cleared)

# Render 3D Sunset Arena + Ballistic Aim Arc + Rigid-Body Tower!
s = e3d.scene(
  "💥 هدم الأبراج الفيزيائي 3D",
  sky: ["#0F172A", "#1E293B", "#7C2D12", "#F59E0B"],
  fog: "#431407",
  fogNear: 26.0,
  fogFar: 90.0,
  ambient: 0.42,
  sun: [0.5, 0.75, -0.4],
  sunColor: "#FEF08A"
)

s.camera(
  pos: [aimYaw * 4.5, 6.2, -10.5],
  target: [0.0, 3.2, 13.5],
  fov: 58.0
)

s.plane("ground", pos: [0, 0, 14.0], size: [36.0, 56.0], color: "#3A2D23", gridStep: 3.0, material: "stone", roughness: 0.86)

# 3D Heavy Timber Cannon Carriage & Forged Steel Barrel
s.box("cannonBase", pos: [0.0, 0.55, -2.8], size: [2.2, 1.1, 2.2], color: "#6B3A1E", accent: "#92400E", material: "wood", roughness: 0.38)
s.cylinder("cannonBarrel", pos: [muzzle[0] * 0.5, 1.35, -2.5], radius: 0.38, height: 2.2, rot: [1.57 - aimPitch, aimYaw, 0], color: "#1E293B", accent: "#64748B", emissive: 0.12, material: "metal", metallic: 0.90, roughness: 0.20)

# Live 3D Ballistic Trajectory Preview from quds:physics!
arc = phys.ballisticArc(muzzle, [vx, vy, vz], gravity: [0, -18.0, 0], steps: 14, dt: 0.065)
s.particles(points: arc, size: 0.22, color: "#FDE047", glow: true)

# Sync ALL physics stone cubes & metallic cannonballs in 1 line!
s.syncPhysics(w, glowTags: ["cannonball", "crown"], emissiveTags: ["cannonball", "crown"], material: "stone", roughness: 0.68)
s.light(pos: [0.0, 8.0, 12.0], color: "#F59E0B", intensity: 1.5, radius: 22.0)

s.hud("البرج {stage}/5  •  النقاط {score}  •  القذائف {shots}", x: 0.5, y: 0.055, color: "#F8FAFC", size: 13.5, bg: "#0F172A")
if cleared:
  s.hud("🏆 انهار البرج! اضغط ⏭️ برج جديد", x: 0.5, y: 0.45, color: "#FEF08A", size: 17.0, bg: "#065F46")
else:
  s.hud("اسحب لتوجيه المسار الذهبي ثم اضغط 💥 إطلاق قذيفة", x: 0.5, y: 0.94, color: "#FEF3C7", size: 11.5)

s.readout("المرحلة", "{stage} / 5", color: "#F59E0B")
s.readout("المكعبات الساقطة", "{knocked}", color: "#38BDF8")
s.readout("النقاط", score, color: "#FDE047")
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
# 🏃 قفز السحاب ثلاثي الأبعاد 3D (Cloud Voxel Parkour 3D)
# لعبة منصات 3D حقيقية فوق السحاب باستخدام quds:physics + quds:engine3d
use quds:physics as phys
use quds:engine3d as e3d
use quds:audio as audio
use dart:math as math

clk = e3d.animate(fps: 60)
ptr = e3d.pointer()
jumpClicks = e3d.button("jump", caption: "⬆️ قفز")
dashClicks = e3d.button("dash", caption: "⚡ اندفاع للأمام")
resetClicks = e3d.button("reset", caption: "🔄 إعادة")

var stage = e3d.state("stage", 1)
var score = e3d.state("score", 0)
var lastJump = e3d.state("lastJump", 0)
var lastDash = e3d.state("lastDash", 0)
var lastReset = e3d.state("lastReset", 0)
var needBuild = e3d.state("needBuild", true)
var jumpsLeft = e3d.state("jumpsLeft", 2)
var ringsGot = e3d.state("ringsGot", [false, false, false, false, false])

if resetClicks > lastReset:
  e3d.setState("lastReset", resetClicks)
  needBuild = true
  audio.sfx("click")

w = phys.world("voxel_parkour", gravity: [0, -28.0, 0], damping: 0.99, substeps: 4)

# 6 floating 3D sky islands per stage
platX = [0.0, -2.4, 2.5, -1.8, 2.2, 0.0]
platY = [0.0, 1.3, 2.6, 4.0, 5.4, 6.8]
platZ = [0.0, 6.2, 12.6, 19.2, 25.8, 32.5]

if needBuild or clk.frame == 0:
  w.reset()
  platColors = ["#0EA5E9", "#10B981", "#8B5CF6", "#F59E0B", "#EC4899", "#FDE047"]
  for i in 0..5:
    pw = 4.6 - phys.clamp(stage * 0.25, 0.0, 1.2)
    w.box(
      "plat_{i}",
      pos: [platX[i], platY[i], platZ[i]],
      size: [pw, 0.9, 4.2],
      fixed: true,
      restitution: 0.1,
      friction: 0.65,
      tag: "island",
      color: platColors[i]
    )
  w.box("player", pos: [0.0, 1.8, 0.0], size: [1.0, 1.0, 1.0], mass: 1.0, restitution: 0.08, friction: 0.4, tag: "hero", color: "#38BDF8")
  ringsGot = [false, false, false, false, false]
  jumpsLeft = 2
  needBuild = false

var p = w.body("player")
if p.grounded:
  jumpsLeft = 2

# Responsive 3D horizontal movement via finger drag
var moveX = 0.0
var moveZ = 0.0
if ptr.down or ptr.active:
  moveX = phys.clamp(ptr.x * 8.5, -8.0, 8.0)
  moveZ = phys.clamp((ptr.y + 0.25) * 9.5, -5.0, 9.5)
w.setVelocity("player", [moveX, p.vy, moveZ])

if jumpClicks > lastJump:
  e3d.setState("lastJump", jumpClicks)
  if jumpsLeft > 0:
    w.setVelocity("player", [moveX, 13.8, moveZ])
    jumpsLeft = jumpsLeft - 1
    audio.sfx("jump")

if dashClicks > lastDash:
  e3d.setState("lastDash", dashClicks)
  w.setVelocity("player", [moveX, math.max(p.vy, 7.5), 11.5])
  audio.sfx("laser")

w.step(clk.dt)
p = w.body("player")

# Respawn if player falls below the clouds
if p.y < -6.0:
  w.setPos("player", [0.0, 2.0, 0.0])
  w.setVelocity("player", [0.0, 0.0, 0.0])
  jumpsLeft = 2
  audio.sfx("hit")

# Collect floating sky crowns above islands 1..5
for i in 1..5:
  idx = i - 1
  if not ringsGot[idx]:
    if phys.distance([p.x, p.y, p.z], [platX[i], platY[i] + 1.6, platZ[i]]) < 1.85:
      ringsGot[idx] = true
      score = score + 200
      audio.sfx("coin")

# Reach the final summit golden island!
if phys.distance([p.x, p.y, p.z], [platX[5], platY[5] + 1.2, platZ[5]]) < 2.2:
  score = score + 500
  stage = (stage % 5) + 1
  needBuild = true
  audio.sfx("powerup")

e3d.setState("stage", stage)
e3d.setState("score", score)
e3d.setState("needBuild", needBuild)
e3d.setState("jumpsLeft", jumpsLeft)
e3d.setState("ringsGot", ringsGot)

# Build Vibrant Sky-Island 3D Scene
s = e3d.scene(
  "🏃 قفز السحاب 3D",
  sky: ["#0C4A6E", "#0284C7", "#38BDF8", "#BAE6FD"],
  fog: "#7DD3FC",
  fogNear: 28.0,
  fogFar: 92.0,
  ambient: 0.48,
  sun: [0.45, 0.9, -0.35],
  sunColor: "#FFFBEB"
)

s.followCamera(
  target: [p.x, p.y, p.z],
  offset: [0.0, 5.2, -9.2],
  lookAhead: [0.0, 0.8, 5.0],
  fov: 62.0
)

# Soft cloud sea far below
s.plane("clouds", pos: [0, -6.5, 18.0], size: [90.0, 110.0], color: "#E0F2FE", gridStep: 7.0, opacity: 0.72, material: "matte", roughness: 0.95)

# Sync player + all lush floating 3D sky islands from quds:physics!
s.syncPhysics(w, glowTags: ["hero"], emissiveTags: ["hero"], material: "grass", roughness: 0.68)
s.light(pos: [p.x, p.y + 3.0, p.z], color: "#38BDF8", intensity: 1.5, radius: 14.0)

# Floating gleaming golden crown rings above platforms
for i in 1..5:
  idx = i - 1
  if not ringsGot[idx]:
    s.ring(
      "crown_{i}",
      pos: [platX[i], platY[i] + 1.65 + math.sin(clk.t * 3.0 + i) * 0.25, platZ[i]],
      radius: 0.95,
      thickness: 0.18,
      rot: [0, clk.t * 2.5 + i, 0],
      color: "#FDE047",
      accent: "#F59E0B",
      emissive: 0.65,
      glow: true,
      material: "metal",
      metallic: 0.92,
      roughness: 0.16
    )

s.billboard("👑 القمة", pos: [platX[5], platY[5] + 3.2, platZ[5]], color: "#FEF08A", size: 12.5)
s.hud("المرحلة {stage}/5  •  النقاط {score}", x: 0.5, y: 0.055, color: "#0F172A", size: 13.5, bg: "#F8FAFC")
s.hud("اسحب للتحرك 3D واستخدم ⬆️ قفز (قفز مزدوج) و ⚡ اندفاع", x: 0.5, y: 0.94, color: "#0F172A", size: 11.5, bg: "#E0F2FE")

s.readout("المرحلة", "{stage} / 5", color: "#10B981")
s.readout("النقاط", score, color: "#F59E0B")
s.readout("الارتفاع", "{p.y.toStringAsFixed(1)} m", color: "#0EA5E9")
s.render()
''');
  return ws;
}
