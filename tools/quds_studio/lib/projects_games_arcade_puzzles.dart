/// Ten Distinct, Touch-Playable Multi-File Game & Puzzle Projects for Quds Studio:
/// 1. XO (Tic-Tac-Toe vs Unbeatable Minimax AI & 2-Player)
/// 2. Tetris (Classic 10x18 Falling Bricks — all 7 Tetrominoes)
/// 3. Turbo Highway Car Race (4-Lane Finger-Slide Dodge & Coins)
/// 4. 2048 Neon Merge Puzzle (4x4 Sliding & Merging Tiles)
/// 5. 15-Puzzle Sliding Tiles (Tap-to-Slide Guaranteed-Solvable Grid)
/// 6. Neon Snake Arcade (14x14 Growing Snake + Golden Fruit)
/// 7. Lights Out 5x5 Logic Puzzle (Multi-Level Solvable Toggle Grid)
/// 8. Memory Match Cards 4x4 (Tap-to-Flip 8 Neon Pairs)
/// 9. Minesweeper 7x7 Logic Puzzle (Flood-Fill Reveal + Flag Mode)
/// 10. Connect Four vs Smart AI (7x6 Gravity Drop 4-in-a-Row)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ============================================================================
// 1. XO (Tic-Tac-Toe vs Unbeatable Minimax AI & 2-Player Mode)
// ============================================================================

QudsWorkspace buildXoMinimaxGameWorkspace() => QudsWorkspace(
      name: 'game_xo_minimax',
      packageName: 'game_xo_minimax',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "XO Minimax Arena",
  "boardSize": 3,
  "modes": ["AI (Minimax)", "2 Players"]
}
''',
        'game/ai.quds': '''# Win detection & unbeatable Minimax AI for 3x3 XO (0=empty, 1=X, 2=O)

checkWinLine(b: List) -> List:
    lines = [
        [0, 1, 2], [3, 4, 5], [6, 7, 8],
        [0, 3, 6], [1, 4, 7], [2, 5, 8],
        [0, 4, 8], [2, 4, 6]
    ]
    var i = 0
    while i < 8:
        ln = lines[i]
        a = b[ln[0]]
        if a != 0 and a == b[ln[1]] and a == b[ln[2]]:
            return [a, ln[0], ln[2]]
        i = i + 1
    return [0, -1, -1]

isBoardFull(b: List) -> bool:
    var i = 0
    while i < 9:
        if b[i] == 0:
            return false
        i = i + 1
    return true

minimax(b: List, isAiTurn: bool, depth: int, alphaIn: int, betaIn: int) -> int:
    w = checkWinLine(b)[0]
    if w == 2:
        return 10 - depth
    if w == 1:
        return depth - 10
    if isBoardFull(b):
        return 0
    var alpha = alphaIn
    var beta = betaIn
    if isAiTurn:
        var best = -99
        var i = 0
        while i < 9:
            if b[i] == 0:
                b[i] = 2
                sc = minimax(b, false, depth + 1, alpha, beta)
                b[i] = 0
                if sc > best:
                    best = sc
                if best > alpha:
                    alpha = best
                if beta <= alpha:
                    break
            i = i + 1
        return best
    var bestMin = 99
    var j = 0
    while j < 9:
        if b[j] == 0:
            b[j] = 1
            sc2 = minimax(b, true, depth + 1, alpha, beta)
            b[j] = 0
            if sc2 < bestMin:
                bestMin = sc2
            if bestMin < beta:
                beta = bestMin
            if beta <= alpha:
                break
        j = j + 1
    return bestMin

bestAiMove(b: List) -> int:
    # Instant optimal opening book (avoids exploring 8! tree on move 1)
    var empties = 0
    var k = 0
    while k < 9:
        if b[k] == 0:
            empties = empties + 1
        k = k + 1
    if empties >= 8:
        if b[4] == 0:
            return 4
        return 0
    var bestScore = -99
    var move = -1
    var i = 0
    while i < 9:
        if b[i] == 0:
            b[i] = 2
            sc = minimax(b, false, 0, -99, 99)
            b[i] = 0
            if sc > bestScore:
                bestScore = sc
                move = i
        i = i + 1
    return move
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.ai as ai

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

newClicks = viz.button("xo_new", label: "🔄 جولة جديدة")
modeClicks = viz.button("xo_mode", label: "🤖 تبديل AI / لاعبان")

var lastNew = viz.state("lastNew", 0)
var lastMode = viz.state("lastMode", 0)
var lastTaps = viz.state("lastTaps", 0)
var vsAi = viz.state("vsAi", true)
var board = viz.state("board", [0, 0, 0, 0, 0, 0, 0, 0, 0])
var turn = viz.state("turn", 1)
var winner = viz.state("winner", 0)
var winA = viz.state("winA", -1)
var winB = viz.state("winB", -1)
var isDraw = viz.state("isDraw", false)
var scoreX = viz.state("scoreX", 0)
var scoreO = viz.state("scoreO", 0)
var scoreD = viz.state("scoreD", 0)

if modeClicks > lastMode:
    lastMode = modeClicks
    vsAi = not vsAi
    board = [0, 0, 0, 0, 0, 0, 0, 0, 0]
    turn = 1
    winner = 0
    winA = -1
    winB = -1
    isDraw = false
    audio.sfx("click", volume: 0.6)

if newClicks > lastNew:
    lastNew = newClicks
    board = [0, 0, 0, 0, 0, 0, 0, 0, 0]
    turn = 1
    winner = 0
    winA = -1
    winB = -1
    isDraw = false
    audio.sfx("click", volume: 0.6)

# Tap directly on any 3x3 cell (grid spans [-3.6, 3.6] x [-3.6, 3.6])
if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if winner != 0 or isDraw:
        board = [0, 0, 0, 0, 0, 0, 0, 0, 0]
        turn = 1
        winner = 0
        winA = -1
        winB = -1
        isDraw = false
    else:
        if ptr.x >= -3.6 and ptr.x <= 3.6 and ptr.y >= -3.6 and ptr.y <= 3.6:
            var col = ((ptr.x + 3.6) / 2.4).floor()
            var row = ((3.6 - ptr.y) / 2.4).floor()
            if col < 0:
                col = 0
            if col > 2:
                col = 2
            if row < 0:
                row = 0
            if row > 2:
                row = 2
            idx = row * 3 + col
            if board[idx] == 0:
                board[idx] = turn
                audio.sfx("paddle", volume: 0.65)
                chk = ai.checkWinLine(board)
                if chk[0] != 0:
                    winner = chk[0]
                    winA = chk[1]
                    winB = chk[2]
                    if winner == 1:
                        scoreX = scoreX + 1
                    else:
                        scoreO = scoreO + 1
                    audio.sfx("levelup", volume: 0.8)
                else if ai.isBoardFull(board):
                    isDraw = true
                    scoreD = scoreD + 1
                else:
                    if vsAi:
                        mv = ai.bestAiMove(board)
                        if mv >= 0:
                            board[mv] = 2
                            chk2 = ai.checkWinLine(board)
                            if chk2[0] != 0:
                                winner = chk2[0]
                                winA = chk2[1]
                                winB = chk2[2]
                                scoreO = scoreO + 1
                                audio.sfx("crash", volume: 0.7)
                            else if ai.isBoardFull(board):
                                isDraw = true
                                scoreD = scoreD + 1
                    else:
                        turn = if turn == 1: 2 else: 1

viz.setState("lastNew", lastNew)
viz.setState("lastMode", lastMode)
viz.setState("lastTaps", lastTaps)
viz.setState("vsAi", vsAi)
viz.setState("board", board)
viz.setState("turn", turn)
viz.setState("winner", winner)
viz.setState("winA", winA)
viz.setState("winB", winB)
viz.setState("isDraw", isDraw)
viz.setState("scoreX", scoreX)
viz.setState("scoreO", scoreO)
viz.setState("scoreD", scoreD)

scene = viz.scene(title: "XO Minimax — إكس أو", grid: false, axes: false, bounds: [-4.6, 4.6, -4.8, 4.8], touch: true)
scene.polygon("bg", [[-4.4, -4.5], [4.4, -4.5], [4.4, 4.5], [-4.4, 4.5]], stroke: "#1E293B", fill: "#070D1D", closed: true)

# Grid lines
scene.segment("v1", [-1.2, -3.6], [-1.2, 3.6], color: "#334155", strokeWidth: 3.0)
scene.segment("v2", [1.2, -3.6], [1.2, 3.6], color: "#334155", strokeWidth: 3.0)
scene.segment("h1", [-3.6, -1.2], [3.6, -1.2], color: "#334155", strokeWidth: 3.0)
scene.segment("h2", [-3.6, 1.2], [3.6, 1.2], color: "#334155", strokeWidth: 3.0)

# Draw X and O marks
var i = 0
while i < 9:
    r = (i / 3).floor()
    c = i % 3
    cx = -2.4 + c * 2.4
    cy = 2.4 - r * 2.4
    val = board[i]
    if val == 1:
        scene.segment("xa_" + i.toString(), [cx - 0.65, cy - 0.65], [cx + 0.65, cy + 0.65], color: "#38BDF8", strokeWidth: 5.0)
        scene.segment("xb_" + i.toString(), [cx - 0.65, cy + 0.65], [cx + 0.65, cy - 0.65], color: "#38BDF8", strokeWidth: 5.0)
    else if val == 2:
        scene.circle("o_" + i.toString(), [cx, cy], 0.72, stroke: "#F43F5E")
    i = i + 1

# Winning glow line
if winner != 0 and winA >= 0 and winB >= 0:
    ax = -2.4 + (winA % 3) * 2.4
    ay = 2.4 - (winA / 3).floor() * 2.4
    bx = -2.4 + (winB % 3) * 2.4
    by = 2.4 - (winB / 3).floor() * 2.4
    scene.segment("win_ln", [ax, ay], [bx, by], color: "#FACC15", strokeWidth: 6.0)

modeTxt = if vsAi: "ضد الذكاء Minimax" else: "وضع لاعبين (2P)"
if winner == 1:
    scene.label("st", [0.0, 4.1], "فاز X! 🎉 — المس اللوحة لجولة جديدة", color: "#10B981")
else if winner == 2:
    scene.label("st", [0.0, 4.1], "فاز O! — المس اللوحة لجولة جديدة", color: "#F43F5E")
else if isDraw:
    scene.label("st", [0.0, 4.1], "تعادل! 🤝 — المس اللوحة لجولة جديدة", color: "#FACC15")
else:
    turnTxt = if turn == 1: "دور X" else: "دور O"
    scene.label("st", [0.0, 4.1], modeTxt + " · " + turnTxt + " — المس أي مربع", color: "#38BDF8")

scene.readout("فوز X", scoreX, color: "#38BDF8")
scene.readout("فوز O", scoreO, color: "#F43F5E")
scene.readout("تعادل", scoreD, color: "#FACC15")
scene.render()
''',
      },
    );

// ============================================================================
// 2. Tetris Classic Bricks (10x18 Falling Tetrominoes — All 7 Shapes)
// ============================================================================

QudsWorkspace buildTetrisBricksGameWorkspace() => QudsWorkspace(
      name: 'game_tetris_bricks',
      packageName: 'game_tetris_bricks',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Quds Tetris Bricks",
  "cols": 10,
  "rows": 18,
  "pieces": 7
}
''',
        'game/tetromino.quds': '''# All 7 classic Tetrominoes, rotation & collision helpers

pieceColor(kind: int) -> String:
    if kind == 1:
        return "#22D3EE"
    if kind == 2:
        return "#FACC15"
    if kind == 3:
        return "#A855F7"
    if kind == 4:
        return "#10B981"
    if kind == 5:
        return "#F43F5E"
    if kind == 6:
        return "#3B82F6"
    return "#F97316"

baseCells(kind: int) -> List:
    if kind == 1:
        return [[-1, 0], [0, 0], [1, 0], [2, 0]]
    if kind == 2:
        return [[0, 0], [1, 0], [0, 1], [1, 1]]
    if kind == 3:
        return [[-1, 0], [0, 0], [1, 0], [0, 1]]
    if kind == 4:
        return [[0, 0], [1, 0], [-1, 1], [0, 1]]
    if kind == 5:
        return [[-1, 0], [0, 0], [0, 1], [1, 1]]
    if kind == 6:
        return [[-1, 0], [-1, 1], [0, 1], [1, 1]]
    return [[1, 0], [-1, 1], [0, 1], [1, 1]]

rotatedCells(kind: int, rot: int) -> List:
    raw = baseCells(kind)
    if kind == 2:
        return raw
    var out = []
    var i = 0
    while i < 4:
        var x = raw[i][0]
        var y = raw[i][1]
        var r = 0
        while r < (rot % 4):
            nx = -y
            ny = x
            x = nx
            y = ny
            r = r + 1
        out.add([x, y])
        i = i + 1
    return out

canPlace(grid: List, kind: int, rot: int, px: int, py: int) -> bool:
    cells = rotatedCells(kind, rot)
    var i = 0
    while i < 4:
        gx = px + cells[i][0]
        gy = py + cells[i][1]
        if gx < 0 or gx >= 10 or gy >= 18:
            return false
        if gy >= 0:
            if grid[gy * 10 + gx] != 0:
                return false
        i = i + 1
    return true

emptyGrid() -> List:
    var g = []
    var i = 0
    while i < 180:
        g.add(0)
        i = i + 1
    return g

rectBox(x: double, y: double, s: double) -> List:
    hs = s * 0.46
    return [[x - hs, y - hs], [x + hs, y - hs], [x + hs, y + hs], [x - hs, y + hs]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.tetromino as tet

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

leftBtn = viz.button("tet_left", label: "⬅️ يسار")
rotBtn = viz.button("tet_rot", label: "🔄 تدوير")
rightBtn = viz.button("tet_right", label: "➡️ يمين")
dropBtn = viz.button("tet_drop", label: "⬇️ إسقاط")
resetBtn = viz.button("tet_reset", label: "🆕 جديد")

var lastL = viz.state("lastL", 0)
var lastR = viz.state("lastR", 0)
var lastRot = viz.state("lastRot", 0)
var lastDrop = viz.state("lastDrop", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)

var grid = viz.state("grid", tet.emptyGrid())
var rng = viz.state("rng", 42)
var kind = viz.state("kind", 3)
var nextKind = viz.state("nextKind", 1)
var rot = viz.state("rot", 0)
var px = viz.state("px", 4)
var py = viz.state("py", 0)
var accum = viz.state("accum", 0.0)
var score = viz.state("score", 0)
var linesCleared = viz.state("linesCleared", 0)
var gameOver = viz.state("gameOver", false)

if resetBtn > lastReset:
    lastReset = resetBtn
    grid = tet.emptyGrid()
    kind = 3
    nextKind = 1
    rot = 0
    px = 4
    py = 0
    accum = 0.0
    score = 0
    linesCleared = 0
    gameOver = false
    audio.sfx("click", volume: 0.6)

var wantLeft = false
var wantRight = false
var wantRot = false
var wantDrop = false

if leftBtn > lastL:
    lastL = leftBtn
    wantLeft = true
if rightBtn > lastR:
    lastR = rightBtn
    wantRight = true
if rotBtn > lastRot:
    lastRot = rotBtn
    wantRot = true
if dropBtn > lastDrop:
    lastDrop = dropBtn
    wantDrop = true

# Direct screen touch zones: left/right sides move, top rotates, bottom hard-drops
if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if gameOver:
        grid = tet.emptyGrid()
        kind = 1
        nextKind = 3
        rot = 0
        px = 4
        py = 0
        score = 0
        linesCleared = 0
        gameOver = false
    else:
        if ptr.y < -5.2:
            wantDrop = true
        else if ptr.y > 4.2:
            wantRot = true
        else if ptr.x < -1.0:
            wantLeft = true
        else if ptr.x > 1.0:
            wantRight = true
        else:
            wantRot = true

if not gameOver:
    if wantLeft and tet.canPlace(grid, kind, rot, px - 1, py):
        px = px - 1
        audio.sfx("click", volume: 0.35)
    if wantRight and tet.canPlace(grid, kind, rot, px + 1, py):
        px = px + 1
        audio.sfx("click", volume: 0.35)
    if wantRot:
        nrot = (rot + 1) % 4
        if tet.canPlace(grid, kind, nrot, px, py):
            rot = nrot
            audio.sfx("paddle", volume: 0.45)
        else if tet.canPlace(grid, kind, nrot, px - 1, py):
            px = px - 1
            rot = nrot
            audio.sfx("paddle", volume: 0.45)
        else if tet.canPlace(grid, kind, nrot, px + 1, py):
            px = px + 1
            rot = nrot
            audio.sfx("paddle", volume: 0.45)

    var lockNow = false
    if wantDrop:
        while tet.canPlace(grid, kind, rot, px, py + 1):
            py = py + 1
            score = score + 2
        lockNow = true

    var dt = clk.dt
    if dt > 0.06:
        dt = 0.06
    level = 1 + (linesCleared / 5).floor()
    var stepInterval = 0.62 - (level - 1) * 0.05
    if stepInterval < 0.16:
        stepInterval = 0.16
    accum = accum + dt
    if accum >= stepInterval or lockNow:
        accum = 0.0
        if not lockNow and tet.canPlace(grid, kind, rot, px, py + 1):
            py = py + 1
        else:
            # Lock piece into board
            cells = tet.rotatedCells(kind, rot)
            var i = 0
            while i < 4:
                gx = px + cells[i][0]
                gy = py + cells[i][1]
                if gy >= 0 and gy < 18 and gx >= 0 and gx < 10:
                    grid[gy * 10 + gx] = kind
                i = i + 1
            audio.sfx("brick", volume: 0.5)

            # Clear full rows
            var clearedNow = 0
            var r = 17
            while r >= 0:
                var full = true
                var c = 0
                while c < 10:
                    if grid[r * 10 + c] == 0:
                        full = false
                    c = c + 1
                if full:
                    clearedNow = clearedNow + 1
                    var rr = r
                    while rr > 0:
                        var cc = 0
                        while cc < 10:
                            grid[rr * 10 + cc] = grid[(rr - 1) * 10 + cc]
                            cc = cc + 1
                        rr = rr - 1
                    var cc2 = 0
                    while cc2 < 10:
                        grid[cc2] = 0
                        cc2 = cc2 + 1
                else:
                    r = r - 1

            if clearedNow > 0:
                linesCleared = linesCleared + clearedNow
                score = score + clearedNow * clearedNow * 100
                audio.sfx("levelup", volume: 0.85)

            # Spawn next piece
            rng = (rng * 1103515245 + 12345) % 2147483647
            kind = nextKind
            nextKind = (rng % 7) + 1
            rot = 0
            px = 4
            py = 0
            if not tet.canPlace(grid, kind, rot, px, py):
                gameOver = true
                audio.sfx("crash", volume: 0.8)

viz.setState("lastL", lastL)
viz.setState("lastR", lastR)
viz.setState("lastRot", lastRot)
viz.setState("lastDrop", lastDrop)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("grid", grid)
viz.setState("rng", rng)
viz.setState("kind", kind)
viz.setState("nextKind", nextKind)
viz.setState("rot", rot)
viz.setState("px", px)
viz.setState("py", py)
viz.setState("accum", accum)
viz.setState("score", score)
viz.setState("linesCleared", linesCleared)
viz.setState("gameOver", gameOver)

# Render 10x18 Tetris Arena
scene = viz.scene(title: "Tetris Bricks — تتريس", grid: false, axes: false, bounds: [-6.0, 6.0, -9.8, 9.8], touch: true)
scene.polygon("well", [[-5.1, -9.1], [5.1, -9.1], [5.1, 9.1], [-5.1, 9.1]], stroke: "#334155", fill: "#060B17", closed: true)

# Locked blocks
var gy2 = 0
while gy2 < 18:
    var gx2 = 0
    while gx2 < 10:
        v = grid[gy2 * 10 + gx2]
        if v != 0:
            wx = -4.5 + gx2 * 1.0
            wy = 8.5 - gy2 * 1.0
            scene.polygon("g_" + gy2.toString() + "_" + gx2.toString(), tet.rectBox(wx, wy, 0.96), stroke: "#F8FAFC", fill: tet.pieceColor(v), closed: true)
        gx2 = gx2 + 1
    gy2 = gy2 + 1

# Ghost landing shadow + active falling Tetromino
if not gameOver:
    var ghostY = py
    while tet.canPlace(grid, kind, rot, px, ghostY + 1):
        ghostY = ghostY + 1
    activeCells = tet.rotatedCells(kind, rot)
    var k = 0
    while k < 4:
        gx = px + activeCells[k][0]
        gy = ghostY + activeCells[k][1]
        if gy >= 0 and gy < 18:
            scene.polygon("gh_" + k.toString(), tet.rectBox(-4.5 + gx * 1.0, 8.5 - gy * 1.0, 0.92), stroke: "#475569", fill: "#1E293B", closed: true)
        k = k + 1
    var k2 = 0
    while k2 < 4:
        ax = px + activeCells[k2][0]
        ay = py + activeCells[k2][1]
        if ay >= 0 and ay < 18:
            scene.polygon("ac_" + k2.toString(), tet.rectBox(-4.5 + ax * 1.0, 8.5 - ay * 1.0, 0.96), stroke: "#FFFFFF", fill: tet.pieceColor(kind), closed: true)
        k2 = k2 + 1

if gameOver:
    scene.label("over", [0.0, 0.5], "GAME OVER — المس الشاشة للإعادة", color: "#F43F5E")

scene.readout("النقاط", score, color: "#38BDF8")
scene.readout("الأسطر", linesCleared, color: "#10B981")
scene.readout("المستوى", 1 + (linesCleared / 5).floor(), color: "#FACC15")
scene.render()
''',
      },
    );

// ============================================================================
// 3. Turbo Highway Car Race (4-Lane Finger-Slide Racer + Traffic + Coins)
// ============================================================================

QudsWorkspace buildTurboCarRaceWorkspace() => QudsWorkspace(
      name: 'game_turbo_car_race',
      packageName: 'game_turbo_car_race',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Turbo Highway Car Race",
  "lanes": 4,
  "maxSpeed": 280
}
''',
        'game/highway.quds': '''# Geometry & lane math for 4-lane highway racer

laneCenter(lane: int) -> double:
    return -3.0 + lane * 2.0

carBody(cx: double, cy: double, w: double, h: double) -> List:
    hw = w * 0.5
    hh = h * 0.5
    return [[cx - hw, cy - hh], [cx + hw, cy - hh], [cx + hw, cy + hh], [cx - hw, cy + hh]]

clampX(x: double, lo: double, hi: double) -> double:
    if x < lo:
        return lo
    if x > hi:
        return hi
    return x
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.highway as hw

clk = viz.animate(fps: 60)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

nitroSlider = viz.slider("nitro", min: 0.8, max: 1.8, value: 1.1, label: "سرعة التيربو")
resetBtn = viz.button("race_reset", label: "🏁 سباق جديد")

var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var carX = viz.state("carX", -1.0)
var roadOff = viz.state("roadOff", 0.0)
var rng = viz.state("rng", 1337)
var score = viz.state("score", 0)
var best = viz.state("best", 0)
var coins = viz.state("coins", 0)
var distM = viz.state("distM", 0.0)
var gameOver = viz.state("gameOver", false)

# 3 oncoming traffic cars [lane, y, colorIdx]
var e1Lane = viz.state("e1Lane", 0)
var e1Y = viz.state("e1Y", 7.5)
var e2Lane = viz.state("e2Lane", 2)
var e2Y = viz.state("e2Y", 13.0)
var e3Lane = viz.state("e3Lane", 3)
var e3Y = viz.state("e3Y", 18.5)

var coinLane = viz.state("coinLane", 1)
var coinY = viz.state("coinY", 10.0)

if resetBtn > lastReset or (gameOver and ptr.taps > lastTaps):
    if resetBtn > lastReset:
        lastReset = resetBtn
    if ptr.taps > lastTaps:
        lastTaps = ptr.taps
    carX = -1.0
    score = 0
    coins = 0
    distM = 0.0
    e1Lane = 0
    e1Y = 8.0
    e2Lane = 2
    e2Y = 13.5
    e3Lane = 3
    e3Y = 19.0
    coinLane = 1
    coinY = 10.5
    gameOver = false
    audio.sfx("click", volume: 0.6)
else if ptr.taps > lastTaps:
    lastTaps = ptr.taps

# Smooth finger steering across the 4 lanes
if not gameOver and (ptr.down or ptr.active):
    target = hw.clampX(ptr.x, -3.4, 3.4)
    carX = carX + (target - carX) * 0.35

var dt = clk.dt
if dt > 0.045:
    dt = 0.045

if not gameOver:
    var speed = (7.2 + distM * 0.012) * nitroSlider
    if speed > 18.0:
        speed = 18.0
    roadOff = (roadOff + speed * dt) % 2.4
    distM = distM + speed * dt * 4.5
    score = distM.round() + coins * 50

    e1Y = e1Y - speed * dt
    e2Y = e2Y - (speed * 0.92) * dt
    e3Y = e3Y - (speed * 1.06) * dt
    coinY = coinY - (speed * 0.85) * dt

    if e1Y < -8.2:
        rng = (rng * 1103515245 + 12345) % 2147483647
        e1Lane = rng % 4
        e1Y = 8.5 + (rng % 4)
    if e2Y < -8.2:
        rng = (rng * 1103515245 + 12345) % 2147483647
        e2Lane = rng % 4
        e2Y = 10.0 + (rng % 5)
    if e3Y < -8.2:
        rng = (rng * 1103515245 + 12345) % 2147483647
        e3Lane = rng % 4
        e3Y = 12.0 + (rng % 4)
    if coinY < -8.2:
        rng = (rng * 1103515245 + 12345) % 2147483647
        coinLane = rng % 4
        coinY = 9.0

    # Coin pickup
    cx = hw.laneCenter(coinLane)
    if (carX - cx).abs() < 1.05 and (coinY - (-4.2)).abs() < 1.4:
        coins = coins + 1
        audio.sfx("levelup", volume: 0.7)
        rng = (rng * 1103515245 + 12345) % 2147483647
        coinLane = rng % 4
        coinY = 11.0

    # Traffic collision checks
    if ((carX - hw.laneCenter(e1Lane)).abs() < 1.12 and (e1Y - (-4.2)).abs() < 1.95) or ((carX - hw.laneCenter(e2Lane)).abs() < 1.12 and (e2Y - (-4.2)).abs() < 1.95) or ((carX - hw.laneCenter(e3Lane)).abs() < 1.12 and (e3Y - (-4.2)).abs() < 1.95):
        gameOver = true
        if score > best:
            best = score
        audio.sfx("crash", volume: 0.85)

viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("carX", carX)
viz.setState("roadOff", roadOff)
viz.setState("rng", rng)
viz.setState("score", score)
viz.setState("best", best)
viz.setState("coins", coins)
viz.setState("distM", distM)
viz.setState("gameOver", gameOver)
viz.setState("e1Lane", e1Lane)
viz.setState("e1Y", e1Y)
viz.setState("e2Lane", e2Lane)
viz.setState("e2Y", e2Y)
viz.setState("e3Lane", e3Lane)
viz.setState("e3Y", e3Y)
viz.setState("coinLane", coinLane)
viz.setState("coinY", coinY)

# Render Neon Night Highway
scene = viz.scene(title: "Turbo Highway — سباق السيارات", grid: false, axes: false, bounds: [-5.2, 5.2, -7.2, 7.2], touch: true)
scene.polygon("grass", [[-5.2, -7.2], [5.2, -7.2], [5.2, 7.2], [-5.2, 7.2]], stroke: "#0F172A", fill: "#052E16", closed: true)
scene.polygon("road", [[-4.1, -7.2], [4.1, -7.2], [4.1, 7.2], [-4.1, 7.2]], stroke: "#FACC15", fill: "#0F172A", closed: true)

# Animated dashed lane dividers
var dy = -7.0
while dy < 7.5:
    yy = dy - roadOff
    scene.segment("d1_" + dy.toString(), [-2.0, yy], [-2.0, yy + 1.1], color: "#475569", strokeWidth: 2.2)
    scene.segment("d2_" + dy.toString(), [0.0, yy], [0.0, yy + 1.1], color: "#FACC15", strokeWidth: 2.6)
    scene.segment("d3_" + dy.toString(), [2.0, yy], [2.0, yy + 1.1], color: "#475569", strokeWidth: 2.2)
    dy = dy + 2.4

# Golden nitro coin
scene.circle("coin", [hw.laneCenter(coinLane), coinY], 0.44, stroke: "#FEF08A", fill: "#F59E0B")

# Traffic cars
scene.polygon("e1", hw.carBody(hw.laneCenter(e1Lane), e1Y, 1.18, 2.05), stroke: "#FDA4AF", fill: "#F43F5E", closed: true)
scene.polygon("e2", hw.carBody(hw.laneCenter(e2Lane), e2Y, 1.24, 2.35), stroke: "#FED7AA", fill: "#F97316", closed: true)
scene.polygon("e3", hw.carBody(hw.laneCenter(e3Lane), e3Y, 1.18, 2.05), stroke: "#DDD6FE", fill: "#8B5CF6", closed: true)

# Player F1 / Sports Car + windshield + headlights
scene.polygon("player", hw.carBody(carX, -4.2, 1.18, 2.15), stroke: "#E0F2FE", fill: "#06B6D4", closed: true)
scene.polygon("glass", hw.carBody(carX, -3.95, 0.84, 0.65), stroke: "#38BDF8", fill: "#0F172A", closed: true)
scene.circle("hl1", [carX - 0.36, -3.12], 0.14, stroke: "#FEF08A", fill: "#FEF08A")
scene.circle("hl2", [carX + 0.36, -3.12], 0.14, stroke: "#FEF08A", fill: "#FEF08A")

if gameOver:
    scene.circle("boom", [carX, -3.6], 1.4, stroke: "#F43F5E", fill: "#F97316")
    scene.label("over", [0.0, 0.5], "💥 حادث! المس الشاشة لإعادة السباق", color: "#F43F5E")

scene.readout("النقاط", score, color: "#38BDF8")
scene.readout("العملات", coins, color: "#FACC15")
scene.readout("أعلى رقم", best, color: "#10B981")
scene.render()
''',
      },
    );

// ============================================================================
// 4. 2048 Neon Sliding Merge Puzzle
// ============================================================================

QudsWorkspace build2048PuzzleWorkspace() => QudsWorkspace(
      name: 'game_2048_puzzle',
      packageName: 'game_2048_puzzle',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "2048 Neon Puzzle",
  "size": 4,
  "target": 2048
}
''',
        'game/merge2048.quds': '''# Real 4x4 slide & merge engine for 2048

tileColor(v: int) -> String:
    if v == 0:
        return "#111C33"
    if v == 2:
        return "#1E3A5F"
    if v == 4:
        return "#0284C7"
    if v == 8:
        return "#0D9488"
    if v == 16:
        return "#10B981"
    if v == 32:
        return "#F59E0B"
    if v == 64:
        return "#F97316"
    if v == 128:
        return "#EC4899"
    if v == 256:
        return "#A855F7"
    return "#F43F5E"

spawnTile(b: List, rng: int) -> int:
    var empties = []
    var i = 0
    while i < 16:
        if b[i] == 0:
            empties.add(i)
        i = i + 1
    if empties.length == 0:
        return rng
    n1 = (rng * 1103515245 + 12345) % 2147483647
    slot = empties[n1 % empties.length]
    n2 = (n1 * 1103515245 + 12345) % 2147483647
    b[slot] = if (n2 % 10) == 0: 4 else: 2
    return n2

mergeLine(line: List) -> List:
    # Returns [v0, v1, v2, v3, gainedPoints]
    var nz = []
    var i = 0
    while i < 4:
        if line[i] != 0:
            nz.add(line[i])
        i = i + 1
    var out = []
    var pts = 0
    var j = 0
    while j < nz.length:
        if j + 1 < nz.length and nz[j] == nz[j + 1]:
            nv = nz[j] * 2
            out.add(nv)
            pts = pts + nv
            j = j + 2
        else:
            out.add(nz[j])
            j = j + 1
    while out.length < 4:
        out.add(0)
    out.add(pts)
    return out

cellBox(cx: double, cy: double, s: double) -> List:
    h = s * 0.45
    return [[cx - h, cy - h], [cx + h, cy - h], [cx + h, cy + h], [cx - h, cy + h]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.merge2048 as m2

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

upBtn = viz.button("g2_up", label: "⬆️ أعلى")
downBtn = viz.button("g2_down", label: "⬇️ أسفل")
leftBtn = viz.button("g2_left", label: "⬅️ يسار")
rightBtn = viz.button("g2_right", label: "➡️ يمين")
newBtn = viz.button("g2_new", label: "🔄 جديد")

var lUp = viz.state("lUp", 0)
var lDn = viz.state("lDn", 0)
var lLt = viz.state("lLt", 0)
var lRt = viz.state("lRt", 0)
var lNw = viz.state("lNw", 0)
var lTap = viz.state("lTap", 0)
var rng = viz.state("rng", 77)
var score = viz.state("score", 0)
var board = viz.state("board", [2, 0, 0, 2, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])

if newBtn > lNw:
    lNw = newBtn
    board = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    rng = m2.spawnTile(board, rng)
    rng = m2.spawnTile(board, rng)
    score = 0
    audio.sfx("click", volume: 0.6)

var dir = ""
if upBtn > lUp:
    lUp = upBtn
    dir = "U"
if downBtn > lDn:
    lDn = downBtn
    dir = "D"
if leftBtn > lLt:
    lLt = leftBtn
    dir = "L"
if rightBtn > lRt:
    lRt = rightBtn
    dir = "R"

# Direct tap on board edges to slide
if ptr.taps > lTap:
    lTap = ptr.taps
    if (ptr.x).abs() > (ptr.y).abs():
        dir = if ptr.x > 0.0: "R" else: "L"
    else:
        dir = if ptr.y > 0.0: "U" else: "D"

if dir != "":
    var changed = false
    var k = 0
    while k < 4:
        var line = [0, 0, 0, 0]
        var idx = [0, 0, 0, 0]
        if dir == "L":
            idx = [k * 4, k * 4 + 1, k * 4 + 2, k * 4 + 3]
        else if dir == "R":
            idx = [k * 4 + 3, k * 4 + 2, k * 4 + 1, k * 4]
        else if dir == "U":
            idx = [k, 4 + k, 8 + k, 12 + k]
        else:
            idx = [12 + k, 8 + k, 4 + k, k]
        var j = 0
        while j < 4:
            line[j] = board[idx[j]]
            j = j + 1
        res = m2.mergeLine(line)
        score = score + res[4]
        var j2 = 0
        while j2 < 4:
            if board[idx[j2]] != res[j2]:
                changed = true
                board[idx[j2]] = res[j2]
            j2 = j2 + 1
        k = k + 1
    if changed:
        rng = m2.spawnTile(board, rng)
        audio.sfx("paddle", volume: 0.6)

var maxTile = 2
var m = 0
while m < 16:
    if board[m] > maxTile:
        maxTile = board[m]
    m = m + 1

viz.setState("lUp", lUp)
viz.setState("lDn", lDn)
viz.setState("lLt", lLt)
viz.setState("lRt", lRt)
viz.setState("lNw", lNw)
viz.setState("lTap", lTap)
viz.setState("rng", rng)
viz.setState("score", score)
viz.setState("board", board)

scene = viz.scene(title: "2048 Neon — لغز الأرقام", grid: false, axes: false, bounds: [-4.8, 4.8, -4.8, 5.2], touch: true)
scene.polygon("frame", [[-4.3, -4.3], [4.3, -4.3], [4.3, 4.3], [-4.3, 4.3]], stroke: "#334155", fill: "#070D1D", closed: true)

var r = 0
while r < 4:
    var c = 0
    while c < 4:
        v = board[r * 4 + c]
        cx = -3.0 + c * 2.0
        cy = 3.0 - r * 2.0
        scene.polygon("t_" + r.toString() + "_" + c.toString(), m2.cellBox(cx, cy, 1.85), stroke: "#1E293B", fill: m2.tileColor(v), closed: true)
        if v > 0:
            scene.label("lb_" + r.toString() + "_" + c.toString(), [cx, cy], v.toString(), color: "#F8FAFC")
        c = c + 1
    r = r + 1

scene.label("hint", [0.0, 4.75], "المس حواف اللوحة أو استخدم الأسهم لدمج 2048", color: "#94A3B8")
scene.readout("النقاط", score, color: "#38BDF8")
scene.readout("أكبر رقم", maxTile, color: "#FACC15")
scene.render()
''',
      },
    );

// ============================================================================
// 5. 15-Puzzle Sliding Tiles (Guaranteed-Solvable Tap-to-Slide)
// ============================================================================

QudsWorkspace build15SlidingPuzzleWorkspace() => QudsWorkspace(
      name: 'game_15_sliding_puzzle',
      packageName: 'game_15_sliding_puzzle',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "15-Puzzle Sliding Tiles",
  "size": 4
}
''',
        'game/slider15.quds': '''# Guaranteed-solvable 15-puzzle generator & checker

shuffledBoard(seed: int) -> List:
    var b = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0]
    var blank = 15
    var rng = seed
    var step = 0
    while step < 70:
        br = (blank / 4).floor()
        bc = blank % 4
        var neigh = []
        if br > 0:
            neigh.add(blank - 4)
        if br < 3:
            neigh.add(blank + 4)
        if bc > 0:
            neigh.add(blank - 1)
        if bc < 3:
            neigh.add(blank + 1)
        rng = (rng * 1103515245 + 12345) % 2147483647
        pick = neigh[rng % neigh.length]
        b[blank] = b[pick]
        b[pick] = 0
        blank = pick
        step = step + 1
    return b

countSolved(b: List) -> int:
    var ok = 0
    var i = 0
    while i < 15:
        if b[i] == i + 1:
            ok = ok + 1
        i = i + 1
    return ok

tilePoly(cx: double, cy: double) -> List:
    return [[cx - 0.88, cy - 0.88], [cx + 0.88, cy - 0.88], [cx + 0.88, cy + 0.88], [cx - 0.88, cy + 0.88]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.slider15 as s15

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

shufBtn = viz.button("p15_shuf", label: "🔀 خلط جديد")

var lastShuf = viz.state("lastShuf", 0)
var lastTaps = viz.state("lastTaps", 0)
var seed = viz.state("seed", 91)
var board = viz.state("board", s15.shuffledBoard(91))
var moves = viz.state("moves", 0)

if shufBtn > lastShuf:
    lastShuf = shufBtn
    seed = seed + 37
    board = s15.shuffledBoard(seed)
    moves = 0
    audio.sfx("click", volume: 0.6)

# Tap any tile next to the empty gap to slide it
if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if ptr.x >= -4.0 and ptr.x <= 4.0 and ptr.y >= -4.0 and ptr.y <= 4.0:
        var col = ((ptr.x + 4.0) / 2.0).floor()
        var row = ((4.0 - ptr.y) / 2.0).floor()
        if col >= 0 and col < 4 and row >= 0 and row < 4:
            idx = row * 4 + col
            var blank = 0
            var k = 0
            while k < 16:
                if board[k] == 0:
                    blank = k
                k = k + 1
            br = (blank / 4).floor()
            bc = blank % 4
            dist = (row - br).abs() + (col - bc).abs()
            if dist == 1:
                board[blank] = board[idx]
                board[idx] = 0
                moves = moves + 1
                audio.sfx("paddle", volume: 0.65)
                if s15.countSolved(board) == 15:
                    audio.sfx("levelup", volume: 0.9)

solved = s15.countSolved(board)

viz.setState("lastShuf", lastShuf)
viz.setState("lastTaps", lastTaps)
viz.setState("seed", seed)
viz.setState("board", board)
viz.setState("moves", moves)

scene = viz.scene(title: "15-Puzzle — لغز الأرقام المنزلقة", grid: false, axes: false, bounds: [-4.6, 4.6, -4.6, 5.1], touch: true)
scene.polygon("bg", [[-4.2, -4.2], [4.2, -4.2], [4.2, 4.2], [-4.2, 4.2]], stroke: "#334155", fill: "#070D1D", closed: true)

var i = 0
while i < 16:
    v = board[i]
    if v != 0:
        r = (i / 4).floor()
        c = i % 4
        cx = -3.0 + c * 2.0
        cy = 3.0 - r * 2.0
        inPlace = v == i + 1
        fillCol = if inPlace: "#059669" else: "#1D4ED8"
        scene.polygon("c_" + i.toString(), s15.tilePoly(cx, cy), stroke: "#E2E8F0", fill: fillCol, closed: true)
        scene.label("n_" + i.toString(), [cx, cy], v.toString(), color: "#FFFFFF")
    i = i + 1

if solved == 15:
    scene.label("win", [0.0, 4.65], "🎉 أحسنت! حللت لغز الـ 15 بالكامل!", color: "#10B981")
else:
    scene.label("hint", [0.0, 4.65], "المس أي قطعة بجانب الفراغ لتحريكها", color: "#94A3B8")

scene.readout("الحركات", moves, color: "#38BDF8")
scene.readout("مرتّبة", solved, unit: "/15", color: "#10B981")
scene.render()
''',
      },
    );

// ============================================================================
// 6. Neon Snake Arcade (14x14 Growing Snake + Apples)
// ============================================================================

QudsWorkspace buildNeonSnakeWorkspace() => QudsWorkspace(
      name: 'game_neon_snake',
      packageName: 'game_neon_snake',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Neon Snake Arcade",
  "grid": 14
}
''',
        'game/snake_logic.quds': '''# Grid cell box helper for 14x14 Neon Snake

cellRect(gx: int, gy: int) -> List:
    cx = -6.5 + gx * 1.0
    cy = 6.5 - gy * 1.0
    return [[cx - 0.44, cy - 0.44], [cx + 0.44, cy - 0.44], [cx + 0.44, cy + 0.44], [cx - 0.44, cy + 0.44]]

containsCell(xs: List, ys: List, x: int, y: int) -> bool:
    var i = 0
    while i < xs.length:
        if xs[i] == x and ys[i] == y:
            return true
        i = i + 1
    return false
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.snake_logic as sn

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

upB = viz.button("sn_u", label: "⬆️")
dnB = viz.button("sn_d", label: "⬇️")
ltB = viz.button("sn_l", label: "⬅️")
rtB = viz.button("sn_r", label: "➡️")
reB = viz.button("sn_re", label: "🔄 جديد")

var lU = viz.state("lU", 0)
var lD = viz.state("lD", 0)
var lL = viz.state("lL", 0)
var lR = viz.state("lR", 0)
var lRe = viz.state("lRe", 0)
var lTap = viz.state("lTap", 0)

var xs = viz.state("xs", [7, 6, 5])
var ys = viz.state("ys", [7, 7, 7])
var dx = viz.state("dx", 1)
var dy = viz.state("dy", 0)
var foodX = viz.state("foodX", 10)
var foodY = viz.state("foodY", 5)
var rng = viz.state("rng", 555)
var acc = viz.state("acc", 0.0)
var score = viz.state("score", 0)
var best = viz.state("best", 0)
var dead = viz.state("dead", false)

if reB > lRe:
    lRe = reB
    xs = [7, 6, 5]
    ys = [7, 7, 7]
    dx = 1
    dy = 0
    foodX = 10
    foodY = 5
    score = 0
    dead = false
    audio.sfx("click", volume: 0.6)

if upB > lU:
    lU = upB
    if dy != 1:
        dx = 0
        dy = -1
if dnB > lD:
    lD = dnB
    if dy != -1:
        dx = 0
        dy = 1
if ltB > lL:
    lL = ltB
    if dx != 1:
        dx = -1
        dy = 0
if rtB > lR:
    lR = rtB
    if dx != -1:
        dx = 1
        dy = 0

if ptr.taps > lTap:
    lTap = ptr.taps
    if dead:
        xs = [7, 6, 5]
        ys = [7, 7, 7]
        dx = 1
        dy = 0
        score = 0
        dead = false
    else:
        if (ptr.x).abs() > (ptr.y).abs():
            if ptr.x > 0.0 and dx != -1:
                dx = 1
                dy = 0
            else if ptr.x < 0.0 and dx != 1:
                dx = -1
                dy = 0
        else:
            if ptr.y > 0.0 and dy != 1:
                dx = 0
                dy = -1
            else if ptr.y < 0.0 and dy != -1:
                dx = 0
                dy = 1

var dt = clk.dt
if dt > 0.06:
    dt = 0.06
if not dead:
    acc = acc + dt
    var stepT = 0.19 - score * 0.002
    if stepT < 0.08:
        stepT = 0.08
    if acc >= stepT:
        acc = 0.0
        nx = xs[0] + dx
        ny = ys[0] + dy
        if nx < 0 or nx >= 14 or ny < 0 or ny >= 14 or sn.containsCell(xs, ys, nx, ny):
            dead = true
            if score > best:
                best = score
            audio.sfx("crash", volume: 0.8)
        else:
            var newXs = [nx]
            var newYs = [ny]
            ate = nx == foodX and ny == foodY
            lim = if ate: xs.length else: xs.length - 1
            var i = 0
            while i < lim:
                newXs.add(xs[i])
                newYs.add(ys[i])
                i = i + 1
            xs = newXs
            ys = newYs
            if ate:
                score = score + 10
                audio.sfx("levelup", volume: 0.7)
                rng = (rng * 1103515245 + 12345) % 2147483647
                foodX = rng % 14
                rng = (rng * 1103515245 + 12345) % 2147483647
                foodY = rng % 14

viz.setState("lU", lU)
viz.setState("lD", lD)
viz.setState("lL", lL)
viz.setState("lR", lR)
viz.setState("lRe", lRe)
viz.setState("lTap", lTap)
viz.setState("xs", xs)
viz.setState("ys", ys)
viz.setState("dx", dx)
viz.setState("dy", dy)
viz.setState("foodX", foodX)
viz.setState("foodY", foodY)
viz.setState("rng", rng)
viz.setState("acc", acc)
viz.setState("score", score)
viz.setState("best", best)
viz.setState("dead", dead)

scene = viz.scene(title: "Neon Snake — الأفعى", grid: false, axes: false, bounds: [-7.4, 7.4, -7.4, 7.6], touch: true)
scene.polygon("arena", [[-7.0, -7.0], [7.0, -7.0], [7.0, 7.0], [-7.0, 7.0]], stroke: "#10B981", fill: "#050A14", closed: true)

# Apple
scene.circle("apple", [-6.5 + foodX * 1.0, 6.5 - foodY * 1.0], 0.42, stroke: "#FCA5A5", fill: "#F43F5E")

# Snake body
var k = 0
while k < xs.length:
    col = if k == 0: "#34D399" else: "#059669"
    scene.polygon("s_" + k.toString(), sn.cellRect(xs[k], ys[k]), stroke: "#022C22", fill: col, closed: true)
    k = k + 1

if dead:
    scene.label("dead", [0.0, 0.5], "GAME OVER — المس الشاشة للإعادة", color: "#F43F5E")

scene.readout("النقاط", score, color: "#10B981")
scene.readout("الطول", xs.length, color: "#38BDF8")
scene.readout("أعلى رقم", best, color: "#FACC15")
scene.render()
''',
      },
    );

// ============================================================================
// 7. Lights Out 5x5 Logic Puzzle (Guaranteed-Solvable Multi-Level)
// ============================================================================

QudsWorkspace buildLightsOutPuzzleWorkspace() => QudsWorkspace(
      name: 'game_lights_out_puzzle',
      packageName: 'game_lights_out_puzzle',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Lights Out 5x5 Logic Puzzle",
  "size": 5
}
''',
        'game/lights_logic.quds': '''# Guaranteed-solvable 5x5 Lights Out puzzle logic

toggleAt(grid: List, r: int, c: int) -> void:
    pts = [[r, c], [r - 1, c], [r + 1, c], [r, c - 1], [r, c + 1]]
    var i = 0
    while i < 5:
        rr = pts[i][0]
        cc = pts[i][1]
        if rr >= 0 and rr < 5 and cc >= 0 and cc < 5:
            idx = rr * 5 + cc
            grid[idx] = if grid[idx] == 1: 0 else: 1
        i = i + 1

buildLevel(lvl: int) -> List:
    var g = []
    var i = 0
    while i < 25:
        g.add(0)
        i = i + 1
    var rng = lvl * 97 + 13
    steps = 3 + lvl * 2
    var s = 0
    while s < steps:
        rng = (rng * 1103515245 + 12345) % 2147483647
        p = rng % 25
        toggleAt(g, (p / 5).floor(), p % 5)
        s = s + 1
    return g

countLit(g: List) -> int:
    var total = 0
    var i = 0
    while i < 25:
        total = total + g[i]
        i = i + 1
    return total

cellPoly(cx: double, cy: double) -> List:
    return [[cx - 0.72, cy - 0.72], [cx + 0.72, cy - 0.72], [cx + 0.72, cy + 0.72], [cx - 0.72, cy + 0.72]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.lights_logic as lo

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

nextBtn = viz.button("lo_next", label: "⏭️ مستوى تالٍ")
resetBtn = viz.button("lo_reset", label: "🔄 إعادة")

var lNext = viz.state("lNext", 0)
var lRes = viz.state("lRes", 0)
var lTap = viz.state("lTap", 0)
var level = viz.state("level", 1)
var moves = viz.state("moves", 0)
var grid = viz.state("grid", lo.buildLevel(1))

if nextBtn > lNext:
    lNext = nextBtn
    level = level + 1
    moves = 0
    grid = lo.buildLevel(level)
    audio.sfx("click", volume: 0.6)

if resetBtn > lRes:
    lRes = resetBtn
    moves = 0
    grid = lo.buildLevel(level)
    audio.sfx("click", volume: 0.6)

if ptr.taps > lTap:
    lTap = ptr.taps
    if lo.countLit(grid) == 0:
        level = level + 1
        moves = 0
        grid = lo.buildLevel(level)
    else if ptr.x >= -4.0 and ptr.x <= 4.0 and ptr.y >= -4.0 and ptr.y <= 4.0:
        col = ((ptr.x + 4.0) / 1.6).floor()
        row = ((4.0 - ptr.y) / 1.6).floor()
        if col >= 0 and col < 5 and row >= 0 and row < 5:
            lo.toggleAt(grid, row, col)
            moves = moves + 1
            if lo.countLit(grid) == 0:
                audio.sfx("levelup", volume: 0.9)
            else:
                audio.sfx("paddle", volume: 0.55)

lit = lo.countLit(grid)

viz.setState("lNext", lNext)
viz.setState("lRes", lRes)
viz.setState("lTap", lTap)
viz.setState("level", level)
viz.setState("moves", moves)
viz.setState("grid", grid)

scene = viz.scene(title: "Lights Out — لغز إطفاء الأنوار", grid: false, axes: false, bounds: [-4.6, 4.6, -4.6, 5.1], touch: true)
scene.polygon("bg", [[-4.2, -4.2], [4.2, -4.2], [4.2, 4.2], [-4.2, 4.2]], stroke: "#334155", fill: "#070D1D", closed: true)

var i = 0
while i < 25:
    r = (i / 5).floor()
    c = i % 5
    cx = -3.2 + c * 1.6
    cy = 3.2 - r * 1.6
    on = grid[i] == 1
    fillC = if on: "#F59E0B" else: "#111C33"
    strkC = if on: "#FEF08A" else: "#1E293B"
    scene.polygon("l_" + i.toString(), lo.cellPoly(cx, cy), stroke: strkC, fill: fillC, closed: true)
    i = i + 1

if lit == 0:
    scene.label("win", [0.0, 4.65], "✨ ممتاز! أطفأت جميع الأنوار — المس للمستوى التالي", color: "#10B981")
else:
    scene.label("h", [0.0, 4.65], "المس أي مصباح لتبديل حالته ومجاوريه الأربعة", color: "#94A3B8")

scene.readout("المستوى", level, color: "#38BDF8")
scene.readout("مضاءة", lit, color: "#F59E0B")
scene.readout("الخطوات", moves, color: "#10B981")
scene.render()
''',
      },
    );

// ============================================================================
// 8. Memory Match Cards 4x4 (Tap-to-Flip 8 Distinct Neon Pairs)
// ============================================================================

QudsWorkspace buildMemoryMatchWorkspace() => QudsWorkspace(
      name: 'game_memory_match',
      packageName: 'game_memory_match',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Memory Match 4x4",
  "pairs": 8
}
''',
        'game/cards_logic.quds': '''# Shuffled 4x4 card deck & symbol/color palette

shuffledDeck(seed: int) -> List:
    var d = [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7]
    var rng = seed
    var i = 15
    while i > 0:
        rng = (rng * 1103515245 + 12345) % 2147483647
        j = rng % (i + 1)
        tmp = d[i]
        d[i] = d[j]
        d[j] = tmp
        i = i - 1
    return d

cardSymbol(k: int) -> String:
    syms = ["★", "♦", "♥", "♣", "▲", "●", "✦", "⚡"]
    return syms[k % 8]

cardColor(k: int) -> String:
    cols = ["#FACC15", "#38BDF8", "#F43F5E", "#10B981", "#F97316", "#A855F7", "#EC4899", "#22D3EE"]
    return cols[k % 8]

cardPoly(cx: double, cy: double) -> List:
    return [[cx - 0.86, cy - 0.86], [cx + 0.86, cy - 0.86], [cx + 0.86, cy + 0.86], [cx - 0.86, cy + 0.86]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.cards_logic as cm

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

newBtn = viz.button("mem_new", label: "🔀 جولة جديدة")

var lNew = viz.state("lNew", 0)
var lTap = viz.state("lTap", 0)
var seed = viz.state("seed", 2026)
var deck = viz.state("deck", cm.shuffledDeck(2026))
# state per card: 0=hidden, 1=flipped, 2=matched
var st = viz.state("st", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var pick1 = viz.state("pick1", -1)
var pick2 = viz.state("pick2", -1)
var hideTimer = viz.state("hideTimer", 0.0)
var moves = viz.state("moves", 0)
var matched = viz.state("matched", 0)

if newBtn > lNew:
    lNew = newBtn
    seed = seed + 43
    deck = cm.shuffledDeck(seed)
    st = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    pick1 = -1
    pick2 = -1
    hideTimer = 0.0
    moves = 0
    matched = 0
    audio.sfx("click", volume: 0.6)

var dt = clk.dt
if dt > 0.06:
    dt = 0.06
if hideTimer > 0.0:
    hideTimer = hideTimer - dt
    if hideTimer <= 0.0:
        if pick1 >= 0 and st[pick1] == 1:
            st[pick1] = 0
        if pick2 >= 0 and st[pick2] == 1:
            st[pick2] = 0
        pick1 = -1
        pick2 = -1

if ptr.taps > lTap:
    lTap = ptr.taps
    if hideTimer <= 0.0 and ptr.x >= -4.0 and ptr.x <= 4.0 and ptr.y >= -4.0 and ptr.y <= 4.0:
        col = ((ptr.x + 4.0) / 2.0).floor()
        row = ((4.0 - ptr.y) / 2.0).floor()
        if col >= 0 and col < 4 and row >= 0 and row < 4:
            idx = row * 4 + col
            if st[idx] == 0:
                st[idx] = 1
                audio.sfx("click", volume: 0.5)
                if pick1 < 0:
                    pick1 = idx
                else:
                    pick2 = idx
                    moves = moves + 1
                    if deck[pick1] == deck[pick2]:
                        st[pick1] = 2
                        st[pick2] = 2
                        matched = matched + 1
                        pick1 = -1
                        pick2 = -1
                        audio.sfx("levelup", volume: 0.75)
                    else:
                        hideTimer = 0.75

viz.setState("lNew", lNew)
viz.setState("lTap", lTap)
viz.setState("seed", seed)
viz.setState("deck", deck)
viz.setState("st", st)
viz.setState("pick1", pick1)
viz.setState("pick2", pick2)
viz.setState("hideTimer", hideTimer)
viz.setState("moves", moves)
viz.setState("matched", matched)

scene = viz.scene(title: "Memory Match — تحدي الذاكرة", grid: false, axes: false, bounds: [-4.6, 4.6, -4.6, 5.1], touch: true)
scene.polygon("bg", [[-4.2, -4.2], [4.2, -4.2], [4.2, 4.2], [-4.2, 4.2]], stroke: "#334155", fill: "#070D1D", closed: true)

var i = 0
while i < 16:
    r = (i / 4).floor()
    c = i % 4
    cx = -3.0 + c * 2.0
    cy = 3.0 - r * 2.0
    s = st[i]
    if s == 0:
        scene.polygon("c_" + i.toString(), cm.cardPoly(cx, cy), stroke: "#334155", fill: "#13203A", closed: true)
        scene.label("q_" + i.toString(), [cx, cy], "?", color: "#475569")
    else:
        col = cm.cardColor(deck[i])
        fillBg = if s == 2: "#064E3B" else: "#1E293B"
        scene.polygon("c_" + i.toString(), cm.cardPoly(cx, cy), stroke: col, fill: fillBg, closed: true)
        scene.label("s_" + i.toString(), [cx, cy], cm.cardSymbol(deck[i]), color: col)
    i = i + 1

if matched == 8:
    scene.label("win", [0.0, 4.65], "🎉 رائع! طابقت جميع الأزواج الثمانية!", color: "#10B981")
else:
    scene.label("h", [0.0, 4.65], "المس بطاقتين متشابهتين لمطابقتهما", color: "#94A3B8")

scene.readout("الأزواج", matched, unit: "/8", color: "#10B981")
scene.readout("المحاولات", moves, color: "#38BDF8")
scene.render()
''',
      },
    );

// ============================================================================
// 9. Minesweeper 7x7 Logic Puzzle (Flood-Fill Zero Reveal + Flag Mode)
// ============================================================================

QudsWorkspace buildMinesweeperWorkspace() => QudsWorkspace(
      name: 'game_minesweeper_puzzle',
      packageName: 'game_minesweeper_puzzle',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Minesweeper 7x7",
  "size": 7,
  "mines": 9
}
''',
        'game/mine_logic.quds': '''# 7x7 Minesweeper generator, neighbor count & BFS flood-fill reveal

buildMines(seed: int) -> List:
    var m = []
    var i = 0
    while i < 49:
        m.add(0)
        i = i + 1
    var rng = seed
    var placed = 0
    while placed < 9:
        rng = (rng * 1103515245 + 12345) % 2147483647
        p = rng % 49
        if m[p] == 0:
            m[p] = 1
            placed = placed + 1
    return m

zeroState() -> List:
    var s = []
    var i = 0
    while i < 49:
        s.add(0)
        i = i + 1
    return s

neighborMines(mines: List, r: int, c: int) -> int:
    var cnt = 0
    var dr = -1
    while dr <= 1:
        var dc = -1
        while dc <= 1:
            if dr != 0 or dc != 0:
                rr = r + dr
                cc = c + dc
                if rr >= 0 and rr < 7 and cc >= 0 and cc < 7:
                    cnt = cnt + mines[rr * 7 + cc]
            dc = dc + 1
        dr = dr + 1
    return cnt

floodReveal(mines: List, rev: List, startR: int, startC: int) -> void:
    var qR = [startR]
    var qC = [startC]
    var head = 0
    while head < qR.length:
        r = qR[head]
        c = qC[head]
        head = head + 1
        idx = r * 7 + c
        if rev[idx] != 0:
            continue
        rev[idx] = 1
        if neighborMines(mines, r, c) == 0:
            var dr = -1
            while dr <= 1:
                var dc = -1
                while dc <= 1:
                    rr = r + dr
                    cc = c + dc
                    if rr >= 0 and rr < 7 and cc >= 0 and cc < 7:
                        if rev[rr * 7 + cc] == 0 and mines[rr * 7 + cc] == 0:
                            qR.add(rr)
                            qC.add(cc)
                    dc = dc + 1
                dr = dr + 1

numColor(n: int) -> String:
    if n == 1:
        return "#38BDF8"
    if n == 2:
        return "#10B981"
    if n == 3:
        return "#F59E0B"
    return "#F43F5E"

cellPoly(cx: double, cy: double) -> List:
    return [[cx - 0.52, cy - 0.52], [cx + 0.52, cy - 0.52], [cx + 0.52, cy + 0.52], [cx - 0.52, cy + 0.52]]
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.mine_logic as ml

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

modeBtn = viz.button("ms_mode", label: "🚩 تبديل كشف / علَم")
newBtn = viz.button("ms_new", label: "🔄 حقل جديد")

var lMode = viz.state("lMode", 0)
var lNew = viz.state("lNew", 0)
var lTap = viz.state("lTap", 0)
var flagMode = viz.state("flagMode", false)
var seed = viz.state("seed", 303)
var mines = viz.state("mines", ml.buildMines(303))
# rev: 0=hidden, 1=revealed, 2=flagged
var rev = viz.state("rev", ml.zeroState())
var lost = viz.state("lost", false)
var won = viz.state("won", false)

if modeBtn > lMode:
    lMode = modeBtn
    flagMode = not flagMode
    audio.sfx("click", volume: 0.5)

if newBtn > lNew:
    lNew = newBtn
    seed = seed + 59
    mines = ml.buildMines(seed)
    rev = ml.zeroState()
    lost = false
    won = false
    audio.sfx("click", volume: 0.6)

if ptr.taps > lTap:
    lTap = ptr.taps
    if not lost and not won and ptr.x >= -4.2 and ptr.x <= 4.2 and ptr.y >= -4.2 and ptr.y <= 4.2:
        col = ((ptr.x + 4.2) / 1.2).floor()
        row = ((4.2 - ptr.y) / 1.2).floor()
        if col >= 0 and col < 7 and row >= 0 and row < 7:
            idx = row * 7 + col
            if flagMode:
                if rev[idx] == 0:
                    rev[idx] = 2
                    audio.sfx("click", volume: 0.5)
                else if rev[idx] == 2:
                    rev[idx] = 0
                    audio.sfx("click", volume: 0.5)
            else:
                if rev[idx] == 0:
                    if mines[idx] == 1:
                        rev[idx] = 1
                        lost = true
                        audio.sfx("crash", volume: 0.85)
                    else:
                        ml.floodReveal(mines, rev, row, col)
                        audio.sfx("paddle", volume: 0.55)
                        var safeLeft = 0
                        var k = 0
                        while k < 49:
                            if mines[k] == 0 and rev[k] != 1:
                                safeLeft = safeLeft + 1
                            k = k + 1
                        if safeLeft == 0:
                            won = true
                            audio.sfx("levelup", volume: 0.9)

var flags = 0
var revealed = 0
var j = 0
while j < 49:
    if rev[j] == 2:
        flags = flags + 1
    if rev[j] == 1:
        revealed = revealed + 1
    j = j + 1

viz.setState("lMode", lMode)
viz.setState("lNew", lNew)
viz.setState("lTap", lTap)
viz.setState("flagMode", flagMode)
viz.setState("seed", seed)
viz.setState("mines", mines)
viz.setState("rev", rev)
viz.setState("lost", lost)
viz.setState("won", won)

scene = viz.scene(title: "Minesweeper — كاسحة الألغام", grid: false, axes: false, bounds: [-4.8, 4.8, -4.8, 5.2], touch: true)
scene.polygon("bg", [[-4.35, -4.35], [4.35, -4.35], [4.35, 4.35], [-4.35, 4.35]], stroke: "#334155", fill: "#070D1D", closed: true)

var i = 0
while i < 49:
    r = (i / 7).floor()
    c = i % 7
    cx = -3.6 + c * 1.2
    cy = 3.6 - r * 1.2
    st = rev[i]
    if st == 1 or (lost and mines[i] == 1):
        if mines[i] == 1:
            scene.polygon("m_" + i.toString(), ml.cellPoly(cx, cy), stroke: "#FDA4AF", fill: "#9F1239", closed: true)
            scene.label("b_" + i.toString(), [cx, cy], "💣", color: "#FFFFFF")
        else:
            scene.polygon("m_" + i.toString(), ml.cellPoly(cx, cy), stroke: "#1E293B", fill: "#0B1324", closed: true)
            cnt = ml.neighborMines(mines, r, c)
            if cnt > 0:
                scene.label("n_" + i.toString(), [cx, cy], cnt.toString(), color: ml.numColor(cnt))
    else if st == 2:
        scene.polygon("m_" + i.toString(), ml.cellPoly(cx, cy), stroke: "#F59E0B", fill: "#1E293B", closed: true)
        scene.label("f_" + i.toString(), [cx, cy], "🚩", color: "#F59E0B")
    else:
        scene.polygon("m_" + i.toString(), ml.cellPoly(cx, cy), stroke: "#334155", fill: "#162440", closed: true)
    i = i + 1

if won:
    scene.label("st", [0.0, 4.75], "🎉 نجحت بتنظيف حقل الألغام بالكامل!", color: "#10B981")
else if lost:
    scene.label("st", [0.0, 4.75], "💥 انفجر لغم! اضغط «حقل جديد»", color: "#F43F5E")
else:
    modeLbl = if flagMode: "الوضع: 🚩 وضع أعلام" else: "الوضع: ⛏️ كشف المربعات"
    scene.label("st", [0.0, 4.75], modeLbl, color: "#38BDF8")

scene.readout("الألغام", 9, color: "#F43F5E")
scene.readout("الأعلام", flags, color: "#F59E0B")
scene.readout("المكشوف", revealed, unit: "/40", color: "#10B981")
scene.render()
''',
      },
    );

// ============================================================================
// 10. Connect Four vs Smart AI (7x6 Vertical Gravity Drop 4-in-a-Row)
// ============================================================================

QudsWorkspace buildConnectFourWorkspace() => QudsWorkspace(
      name: 'game_connect_four_ai',
      packageName: 'game_connect_four_ai',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': '''{
  "game": "Connect Four AI",
  "cols": 7,
  "rows": 6
}
''',
        'game/c4_ai.quds': '''# 7x6 Connect Four gravity drop, 4-in-a-row win detector & tactical AI

emptyBoard() -> List:
    var b = []
    var i = 0
    while i < 42:
        b.add(0)
        i = i + 1
    return b

dropRow(b: List, col: int) -> int:
    var r = 5
    while r >= 0:
        if b[r * 7 + col] == 0:
            return r
        r = r - 1
    return -1

checkWin(b: List, player: int) -> bool:
    dirs = [[0, 1], [1, 0], [1, 1], [1, -1]]
    var r = 0
    while r < 6:
        var c = 0
        while c < 7:
            if b[r * 7 + c] == player:
                var d = 0
                while d < 4:
                    dr = dirs[d][0]
                    dc = dirs[d][1]
                    var cnt = 1
                    var k = 1
                    while k < 4:
                        rr = r + dr * k
                        cc = c + dc * k
                        if rr >= 0 and rr < 6 and cc >= 0 and cc < 7 and b[rr * 7 + cc] == player:
                            cnt = cnt + 1
                        k = k + 1
                    if cnt == 4:
                        return true
                    d = d + 1
            c = c + 1
        r = r + 1
    return false

aiPickColumn(b: List) -> int:
    # 1. Take immediate winning column for AI (player 2)
    var c = 0
    while c < 7:
        r = dropRow(b, c)
        if r >= 0:
            b[r * 7 + c] = 2
            win = checkWin(b, 2)
            b[r * 7 + c] = 0
            if win:
                return c
        c = c + 1
    # 2. Block player 1 immediate win
    var c2 = 0
    while c2 < 7:
        r2 = dropRow(b, c2)
        if r2 >= 0:
            b[r2 * 7 + c2] = 1
            threat = checkWin(b, 1)
            b[r2 * 7 + c2] = 0
            if threat:
                return c2
        c2 = c2 + 1
    # 3. Prefer center-out columns
    order = [3, 2, 4, 1, 5, 0, 6]
    var i = 0
    while i < 7:
        col = order[i]
        if dropRow(b, col) >= 0:
            return col
        i = i + 1
    return -1
''',
        'main.quds': '''use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use game.c4_ai as c4

clk = viz.animate(fps: 30)
ptr = viz.pointer()
cfg = assets.readJson("assets/config.json")

newBtn = viz.button("c4_new", label: "🔄 جولة جديدة")

var lNew = viz.state("lNew", 0)
var lTap = viz.state("lTap", 0)
var board = viz.state("board", c4.emptyBoard())
var winner = viz.state("winner", 0)
var winsYou = viz.state("winsYou", 0)
var winsAi = viz.state("winsAi", 0)

if newBtn > lNew:
    lNew = newBtn
    board = c4.emptyBoard()
    winner = 0
    audio.sfx("click", volume: 0.6)

# Tap any of the 7 columns (spans x in [-4.2, 4.2]) to drop disc
if ptr.taps > lTap:
    lTap = ptr.taps
    if winner != 0:
        board = c4.emptyBoard()
        winner = 0
    else if ptr.x >= -4.2 and ptr.x <= 4.2:
        var col = ((ptr.x + 4.2) / 1.2).floor()
        if col < 0:
            col = 0
        if col > 6:
            col = 6
        r = c4.dropRow(board, col)
        if r >= 0:
            board[r * 7 + col] = 1
            audio.sfx("paddle", volume: 0.65)
            if c4.checkWin(board, 1):
                winner = 1
                winsYou = winsYou + 1
                audio.sfx("levelup", volume: 0.9)
            else:
                aiCol = c4.aiPickColumn(board)
                if aiCol >= 0:
                    ar = c4.dropRow(board, aiCol)
                    board[ar * 7 + aiCol] = 2
                    if c4.checkWin(board, 2):
                        winner = 2
                        winsAi = winsAi + 1
                        audio.sfx("crash", volume: 0.8)

viz.setState("lNew", lNew)
viz.setState("lTap", lTap)
viz.setState("board", board)
viz.setState("winner", winner)
viz.setState("winsYou", winsYou)
viz.setState("winsAi", winsAi)

scene = viz.scene(title: "Connect Four — 4 في صف واحد", grid: false, axes: false, bounds: [-4.8, 4.8, -4.2, 4.6], touch: true)
scene.polygon("board", [[-4.35, -3.75], [4.35, -3.75], [4.35, 3.75], [-4.35, 3.75]], stroke: "#38BDF8", fill: "#1E3A8A", closed: true)

var r = 0
while r < 6:
    var c = 0
    while c < 7:
        cx = -3.6 + c * 1.2
        cy = 3.0 - r * 1.2
        v = board[r * 7 + c]
        fillC = if v == 1: "#10B981" else if v == 2: "#F59E0B" else: "#070D1D"
        strkC = if v == 1: "#6EE7B7" else if v == 2: "#FDE68A" else: "#1E293B"
        scene.circle("d_" + r.toString() + "_" + c.toString(), [cx, cy], 0.46, stroke: strkC, fill: fillC)
        c = c + 1
    r = r + 1

if winner == 1:
    scene.label("st", [0.0, 4.2], "🎉 مبروك! فزت بـ 4 أقراص متتالية — المس للإعادة", color: "#10B981")
else if winner == 2:
    scene.label("st", [0.0, 4.2], "فاز الذكاء الاصطناعي — المس لجولة جديدة", color: "#F59E0B")
else:
    scene.label("st", [0.0, 4.2], "المس أي عمود لإسقاط قرصك الأخضر", color: "#38BDF8")

scene.readout("فوزك", winsYou, color: "#10B981")
scene.readout("فوز AI", winsAi, color: "#F59E0B")
scene.render()
''',
      },
    );

/// Registered list of all 10 new distinct touch-playable games & puzzles.
final List<StudioProjectTemplate> arcadeAndPuzzleGameTemplates = [
  StudioProjectTemplate(
    id: 'game_xo_minimax',
    nameAr: 'لعبة XO الذكية (Minimax AI + لاعبان)',
    nameEn: 'XO Tic-Tac-Toe (Minimax AI & 2P)',
    subtitleAr: 'المس أي مربع · ذكاء اصطناعي Minimax لا يُقهر أو وضع لاعبين',
    subtitleEn: 'Tap any cell · Unbeatable Minimax AI or 2-Player mode',
    icon: Icons.grid_3x3_rounded,
    accentColor: const Color(0xFF38BDF8),
    builder: buildXoMinimaxGameWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_tetris_bricks',
    nameAr: 'لعبة تتريس الكلاسيكية (Tetris Bricks)',
    nameEn: 'Tetris Falling Bricks Arcade',
    subtitleAr: '7 قطع تتريس ملونة + تدوير + شبح الهبوط + تحطيم الأسطر والمستويات',
    subtitleEn: 'All 7 Tetrominoes, rotation, ghost preview, line clears & levels',
    icon: Icons.view_module_rounded,
    accentColor: const Color(0xFFA855F7),
    builder: buildTetrisBricksGameWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_turbo_car_race',
    nameAr: 'لعبة سباق السيارات السريع (Car Race)',
    nameEn: 'Turbo Highway Car Race',
    subtitleAr: '4 مسارات ليلية · قيادة باللمس + تفادي السيارات + جمع العملات والتيربو',
    subtitleEn: '4-lane neon highway · Finger-slide steering, traffic & nitro coins',
    icon: Icons.directions_car_rounded,
    accentColor: const Color(0xFF06B6D4),
    builder: buildTurboCarRaceWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_2048_puzzle',
    nameAr: 'لغز 2048 النيون (2048 Merge Puzzle)',
    nameEn: '2048 Sliding Number Puzzle',
    subtitleAr: 'ادمج الأرقام المتشابهة حتى تصل إلى 2048 بألوان متدرجة ولمس مباشر',
    subtitleEn: 'Slide & merge matching tiles up to 2048 on a 4x4 neon grid',
    icon: Icons.apps_rounded,
    accentColor: const Color(0xFFF59E0B),
    builder: build2048PuzzleWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_15_sliding_puzzle',
    nameAr: 'لغز الأرقام المنزلقة (15-Puzzle)',
    nameEn: '15-Tile Sliding Puzzle',
    subtitleAr: 'المس أي قطعة بجانب الفراغ لترتيب الأرقام من 1 إلى 15 (قابل للحل دائماً)',
    subtitleEn: 'Tap adjacent tiles to order 1–15 with guaranteed-solvable shuffle',
    icon: Icons.extension_rounded,
    accentColor: const Color(0xFF10B981),
    builder: build15SlidingPuzzleWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_neon_snake',
    nameAr: 'لعبة الأفعى النيون (Neon Snake)',
    nameEn: 'Neon Snake Arcade',
    subtitleAr: 'أفعى نيون متنامية على شبكة 14×14 مع زيادة السرعة وأعلى نتيجة',
    subtitleEn: 'Classic growing neon snake on 14x14 grid with progressive speed',
    icon: Icons.route_rounded,
    accentColor: const Color(0xFF22C55E),
    builder: buildNeonSnakeWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_lights_out_puzzle',
    nameAr: 'لغز إطفاء الأنوار (Lights Out 5×5)',
    nameEn: 'Lights Out 5x5 Logic Puzzle',
    subtitleAr: 'المس أي مصباح لعكس حالته ومجاوريه حتى تطفئ اللوحة عبر مستويات متصاعدة',
    subtitleEn: 'Tap tiles to flip orthogonal neighbors across solvable levels',
    icon: Icons.lightbulb_outline_rounded,
    accentColor: const Color(0xFFF59E0B),
    builder: buildLightsOutPuzzleWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_memory_match',
    nameAr: 'لعبة تحدي الذاكرة (Memory Match 4×4)',
    nameEn: 'Memory Match Cards 4x4',
    subtitleAr: '16 بطاقة و8 أزواج رموز نيون ملونة · المس بطاقتين لمطابقتهما',
    subtitleEn: 'Flip & match 8 neon geometric card pairs on a 4x4 grid',
    icon: Icons.style_rounded,
    accentColor: const Color(0xFFEC4899),
    builder: buildMemoryMatchWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_minesweeper_puzzle',
    nameAr: 'لعبة كاسحة الألغام (Minesweeper 7×7)',
    nameEn: 'Minesweeper 7x7 Puzzle',
    subtitleAr: 'كشف تلقائي للمناطق الفارغة Flood-Fill + وضع الأعلام 🚩 + أرقام ملونة',
    subtitleEn: 'Classic 7x7 minefield with flood-fill zero reveal & flag toggle',
    icon: Icons.flag_rounded,
    accentColor: const Color(0xFFF43F5E),
    builder: buildMinesweeperWorkspace,
  ),
  StudioProjectTemplate(
    id: 'game_connect_four_ai',
    nameAr: 'لعبة كونكت فور — 4 في صف (Connect 4)',
    nameEn: 'Connect Four vs Tactical AI',
    subtitleAr: 'شبكة 7×6 بجاذبية الإسقاط ضد ذكاء اصطناعي يصد هجماتك ويقتنص الفوز',
    subtitleEn: '7x6 gravity drop discs against a tactical blocking & attacking AI',
    icon: Icons.lens_blur_rounded,
    accentColor: const Color(0xFF2563EB),
    builder: buildConnectFourWorkspace,
  ),
];
