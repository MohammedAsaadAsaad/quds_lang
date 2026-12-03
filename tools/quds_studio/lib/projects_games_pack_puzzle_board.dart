/// Eleven High-Craft, Touch-Playable Multi-Stage Puzzle & Board Strategy Games
/// for Quds Studio's Games Hub, powered by the GPU 2D Engine (`scene.rect`,
/// radial `fillGradient`, drop shadows, neon glow, and crisp typography):
///
/// Puzzles & Logic (5 games):
///  1. Crystal Mini-Sudoku 6x6 (5 handcrafted solvable puzzles, live conflict glow)
///  2. Luminous Pipe Flow Connect (5x5 rotatable conduits + BFS energy flow)
///  3. Crystal Gem Match-3 Blast (6x6 swap, 3+ match cascades & combo bonus)
///  4. Golden Tower of Hanoi Pro (5 stages: 3..7 discs, optimal move tracker)
///  5. Sokoban Crystal Vault (5 handcrafted crate-pushing dungeon puzzles)
///
/// Board & Strategy (6 games):
///  6. Strategic Reversi / Othello 6x6 (8-dir flipping + corner-priority AI)
///  7. Royal Checkers 6x6 AI (diagonals, capture jumps, King halos + smart AI)
///  8. Chess Tactics: Checkmate (5 handcrafted mate-in-1/2 tactical puzzles)
///  9. Hex Territory Conquest AI (5 honeycomb arenas + conversion vs AI)
/// 10. Golden Nim Stones (5 multi-pile formations vs optimal XOR AI)
/// 11. Battleship Sonar Radar (5 seas on 6x6 sweeping sonar grid)
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ============================================================================
// 1. CRYSTAL MINI-SUDOKU 6x6 (5 Handcrafted Solvable Puzzles)
// ============================================================================

QudsWorkspace buildMiniSudoku6x6Workspace() => QudsWorkspace(
      name: 'game_mini_sudoku_6x6',
      packageName: 'game_mini_sudoku_6x6',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_mini_sudoku_6x6",
  "title": "سودوكو الكريستال 6×6",
  "gridSize": 6,
  "boxRows": 2,
  "boxCols": 3,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

stageTitle(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · بوابة الكريستال"
    if st == 2:
        return "المرحلة 2 · مصفوفة الياقوت"
    if st == 3:
        return "المرحلة 3 · توازن الزمرد"
    if st == 4:
        return "المرحلة 4 · ألغاز الألماس"
    return "المرحلة 5 · عرش السودوكو"

solutionFor(st: int) -> List:
    if st == 1:
        return [
            1, 2, 3, 4, 5, 6,
            4, 5, 6, 1, 2, 3,
            2, 3, 1, 5, 6, 4,
            5, 6, 4, 2, 3, 1,
            3, 1, 2, 6, 4, 5,
            6, 4, 5, 3, 1, 2
        ]
    if st == 2:
        return [
            6, 1, 3, 2, 4, 5,
            2, 4, 5, 6, 1, 3,
            3, 6, 1, 5, 2, 4,
            5, 2, 4, 3, 6, 1,
            1, 3, 6, 4, 5, 2,
            4, 5, 2, 1, 3, 6
        ]
    if st == 3:
        return [
            5, 3, 4, 6, 1, 2,
            6, 1, 2, 5, 3, 4,
            4, 5, 3, 2, 6, 1,
            2, 6, 1, 4, 5, 3,
            3, 4, 5, 1, 2, 6,
            1, 2, 6, 3, 4, 5
        ]
    if st == 4:
        return [
            4, 6, 2, 3, 1, 5,
            3, 1, 5, 4, 6, 2,
            6, 2, 4, 1, 5, 3,
            1, 5, 3, 6, 2, 4,
            2, 4, 6, 5, 3, 1,
            5, 3, 1, 2, 4, 6
        ]
    return [
        2, 5, 1, 6, 4, 3,
        6, 4, 3, 2, 5, 1,
        5, 1, 2, 4, 3, 6,
        4, 3, 6, 5, 1, 2,
        1, 2, 5, 3, 6, 4,
        3, 6, 4, 1, 2, 5
    ]

maskFor(st: int) -> List:
    # 1 = given fixed cell, 0 = player blank
    if st == 1:
        return [
            1, 0, 1, 1, 0, 1,
            0, 1, 1, 0, 1, 1,
            1, 1, 0, 1, 1, 0,
            1, 0, 1, 1, 0, 1,
            0, 1, 1, 0, 1, 1,
            1, 1, 0, 1, 1, 0
        ]
    if st == 2:
        return [
            1, 0, 1, 0, 1, 1,
            0, 1, 0, 1, 1, 0,
            1, 1, 0, 1, 0, 1,
            1, 0, 1, 0, 1, 1,
            0, 1, 1, 1, 0, 0,
            1, 0, 1, 1, 0, 1
        ]
    if st == 3:
        return [
            1, 0, 1, 0, 1, 0,
            0, 1, 0, 1, 0, 1,
            1, 0, 1, 1, 0, 1,
            0, 1, 1, 0, 1, 0,
            1, 0, 0, 1, 1, 0,
            0, 1, 1, 0, 0, 1
        ]
    if st == 4:
        return [
            1, 0, 0, 1, 0, 1,
            0, 1, 1, 0, 1, 0,
            0, 1, 0, 1, 0, 1,
            1, 0, 1, 0, 1, 0,
            1, 0, 1, 0, 0, 1,
            0, 1, 0, 1, 1, 0
        ]
    return [
        0, 1, 0, 1, 0, 1,
        1, 0, 1, 0, 1, 0,
        0, 1, 0, 0, 1, 1,
        1, 0, 1, 1, 0, 0,
        0, 0, 1, 0, 1, 0,
        1, 1, 0, 1, 0, 1
    ]

buildBoard(st: int) -> List:
    sol = solutionFor(st)
    msk = maskFor(st)
    var out = []
    var i = 0
    while i < 36:
        if msk[i] == 1:
            out.add(sol[i])
        else:
            out.add(0)
        i = i + 1
    return out

hasConflict(board: List, r: int, c: int) -> bool:
    val = board[r * 6 + c]
    if val == 0:
        return false
    var k = 0
    while k < 6:
        if k != c and board[r * 6 + k] == val:
            return true
        if k != r and board[k * 6 + c] == val:
            return true
        k = k + 1
    br = (r ~/ 2) * 2
    bc = (c ~/ 3) * 3
    var dr = 0
    while dr < 2:
        var dc = 0
        while dc < 3:
            rr = br + dr
            cc = bc + dc
            if (rr != r or cc != c) and board[rr * 6 + cc] == val:
                return true
            dc = dc + 1
        dr = dr + 1
    return false

clk = viz.animate(fps: 30)
ptr = viz.pointer()
hintClicks = viz.button("sdk_hint", label: "💡 تلميح ذكي")
nextClicks = viz.button("sdk_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("sdk_reset", label: "🔄 إعادة اللغز")

var lastHint = viz.state("lastHint", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var board = viz.state("board", buildBoard(1))
var selR = viz.state("selR", 0)
var selC = viz.state("selC", 1)
var moves = viz.state("moves", 0)
var hintsUsed = viz.state("hintsUsed", 0)
var solved = viz.state("solved", false)
var msg = viz.state("msg", "اضغط خانة فارغة ثم اختر رقماً من 1 إلى 6")

if resetClicks > lastReset:
    lastReset = resetClicks
    board = buildBoard(stage)
    moves = 0
    solved = false
    msg = "تمت إعادة المرحلة {stage}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    board = buildBoard(stage)
    moves = 0
    solved = false
    selR = 0
    selC = 0
    msg = "مرحلة جديدة: {stageTitle(stage)}"
    audio.sfx("levelup", volume: 0.8)

if hintClicks > lastHint and not solved:
    lastHint = hintClicks
    solH = solutionFor(stage)
    mskH = maskFor(stage)
    var filled = false
    if mskH[selR * 6 + selC] == 0 and board[selR * 6 + selC] != solH[selR * 6 + selC]:
        board[selR * 6 + selC] = solH[selR * 6 + selC]
        filled = true
    else:
        var hi = 0
        while hi < 36:
            if mskH[hi] == 0 and board[hi] != solH[hi]:
                board[hi] = solH[hi]
                selR = hi ~/ 6
                selC = hi % 6
                filled = true
                break
            hi = hi + 1
    if filled:
        hintsUsed = hintsUsed + 1
        msg = "✨ تم كشف الرقم الصحيح"
        audio.sfx("coin", volume: 0.7)

# Board geometry: 6x6 cells spanning x in [-3.9, 3.9], y in [-1.8, 6.0], cell = 1.3
if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    tx = ptr.tapX
    ty = ptr.tapY
    if solved:
        stage = if stage >= 5: 1 else: stage + 1
        board = buildBoard(stage)
        moves = 0
        solved = false
        msg = "انطلاق المرحلة {stage}!"
        audio.sfx("levelup", volume: 0.85)
    else:
        # Check tap on 6x6 board
        if tx >= -3.9 and tx <= 3.9 and ty >= -1.8 and ty <= 6.0:
            gc = ((tx + 3.9) / 1.3).floor()
            gr = ((6.0 - ty) / 1.3).floor()
            if gr >= 0 and gr < 6 and gc >= 0 and gc < 6:
                selR = gr
                selC = gc
                audio.sfx("click", volume: 0.5)
        # Check tap on number pad (1..6 + clear) at y in [-4.5, -2.9]
        else if ty >= -4.6 and ty <= -2.8 and tx >= -4.55 and tx <= 4.55:
            btnIdx = ((tx + 4.55) / 1.3).floor()
            if btnIdx >= 0 and btnIdx < 7:
                mskT = maskFor(stage)
                idx = selR * 6 + selC
                if mskT[idx] == 1:
                    msg = "🔒 هذه الخانة ثابتة من اللغز!"
                    audio.sfx("crash", volume: 0.5)
                else:
                    valSet = if btnIdx == 6: 0 else: btnIdx + 1
                    board[idx] = valSet
                    moves = moves + 1
                    if valSet == 0:
                        msg = "تم مسح الخانة"
                        audio.sfx("click", volume: 0.5)
                    else if hasConflict(board, selR, selC):
                        msg = "⚠️ تعارض! الرقم {valSet} مكرر في الصف أو العمود أو المربع"
                        audio.sfx("crash", volume: 0.65)
                    else:
                        msg = "وضع ممتاز للرقم {valSet}"
                        audio.sfx("coin", volume: 0.65)

# Evaluate conflicts & win state
var conflicts = 0
var filledCount = 0
var ci = 0
while ci < 36:
    if board[ci] != 0:
        filledCount = filledCount + 1
        if hasConflict(board, ci ~/ 6, ci % 6):
            conflicts = conflicts + 1
    ci = ci + 1

if filledCount == 36 and conflicts == 0 and not solved:
    solved = true
    msg = "🏆 أحسنت! اكتمل لغز السودوكو بنجاح!"
    audio.sfx("levelup", volume: 0.9)

viz.setState("lastHint", lastHint)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("board", board)
viz.setState("selR", selR)
viz.setState("selC", selC)
viz.setState("moves", moves)
viz.setState("hintsUsed", hintsUsed)
viz.setState("solved", solved)
viz.setState("msg", msg)

scene = viz.scene(title: "💎 سودوكو الكريستال 6×6 — {stageTitle(stage)}", grid: false, axes: false, bounds: [-5.4, 5.4, -5.6, 7.0], touch: true)
scene.rect("bg", 0.0, 0.7, 10.7, 12.5, radius: 0.25, fillGradient: ["#070B1E", "#0F172A", "#090D1E"], stroke: "#1E293B")
scene.rect("frame", 0.0, 2.1, 8.2, 8.2, radius: 0.28, fillGradient: ["#0F172A", "#1E1B4B"], stroke: "#38BDF8", strokeWidth: 2.2, glow: true, dropShadow: true)

mskDraw = maskFor(stage)
pulse = 0.5 + 0.5 * math.sin(clk.time * 5.0)
var r = 0
while r < 6:
    var c = 0
    while c < 6:
        cx = -3.9 + (c + 0.5) * 1.3
        cy = 6.0 - (r + 0.5) * 1.3
        idx = r * 6 + c
        val = board[idx]
        isFixed = mskDraw[idx] == 1
        isSel = r == selR and c == selC
        isConf = hasConflict(board, r, c)
        boxAlt = ((r ~/ 2) + (c ~/ 3)) % 2 == 0
        c1 = if isConf: "#7F1D1D" else: (if isSel: "#1E3A8A" else: (if isFixed: (if boxAlt: "#1E293B" else: "#172554") else: (if boxAlt: "#0F172A" else: "#131C3A")))
        c2 = if isConf: "#450A0A" else: (if isSel: "#1D4ED8" else: (if isFixed: "#0F172A" else: "#0B1120"))
        stCol = if isConf: "#FB7185" else: (if isSel: "#38BDF8" else: "#334155")
        scene.rect("cell_{r}_{c}", cx, cy, 1.18, 1.18, radius: 0.16, fillGradient: [c1, c2], stroke: stCol, strokeWidth: if isSel or isConf: 2.6 else: 1.2, glow: isSel or isConf, dropShadow: true)
        if val > 0:
            tCol = if isConf: "#FDA4AF" else: (if isFixed: "#E2E8F0" else: "#34D399")
            scene.label("num_{r}_{c}", [cx, cy], "{val}", color: tCol, fontSize: 19.0, bold: true, align: "center")
        c = c + 1
    r = r + 1

# Golden 2x3 subgrid divider rails
scene.curve("div_v", [[0.0, -1.85], [0.0, 6.05]], gradient: ["#FDE047", "#F59E0B", "#FDE047"], strokeWidth: 3.4, glow: true)
scene.curve("div_h1", [[-3.95, 3.4], [3.95, 3.4]], gradient: ["#FDE047", "#F59E0B", "#FDE047"], strokeWidth: 3.4, glow: true)
scene.curve("div_h2", [[-3.95, 0.8], [3.95, 0.8]], gradient: ["#FDE047", "#F59E0B", "#FDE047"], strokeWidth: 3.4, glow: true)

# On-canvas crystal number pad (1..6 + clear)
var b = 0
while b < 7:
    bx = -4.55 + (b + 0.5) * 1.3
    by = -3.7
    isClr = b == 6
    bCol1 = if isClr: "#9F1239" else: "#1E3A8A"
    bCol2 = if isClr: "#4C0519" else: "#0F172A"
    bStr = if isClr: "#FB7185" else: "#38BDF8"
    scene.rect("pad_{b}", bx, by, 1.14, 1.32, radius: 0.22, fillGradient: [bCol1, bCol2], stroke: bStr, strokeWidth: 2.0, glow: true, dropShadow: true)
    lblTxt = if isClr: "✕" else: "{b + 1}"
    scene.label("pad_t_{b}", [bx, by], lblTxt, color: if isClr: "#FDA4AF" else: "#F8FAFC", fontSize: 18.0, bold: true, align: "center")
    b = b + 1

scene.label("status_bar", [0.0, -5.05], msg, color: if conflicts > 0: "#FDA4AF" else: "#7DD3FC", fontSize: 12.5, bold: true, align: "center", bg: "#0F172ACC")

if solved:
    scene.rect("win_box", 0.0, 2.1, 8.6, 2.5, radius: 0.3, fillGradient: ["#064E3BEE", "#0F172AEE"], stroke: "#FDE047", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("win_t1", [0.0, 2.55], "🏆 رائع! حللت سودوكو المرحلة {stage}!", color: "#FDE047", fontSize: 17.0, bold: true, align: "center")
    scene.label("win_t2", [0.0, 1.65], "اضغط على اللوحة للانتقال للمرحلة التالية", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")
else:
    scene.circle("pulse_dot", [-4.6, 6.45], 0.14 + pulse * 0.04, stroke: "#38BDF8", fillGradient: ["#FFFFFF", "#38BDF8", "#1D4ED8"], glow: true)
    scene.label("hdr_l", [0.0, 6.45], "كل صف وعمود ومربع 2×3 يحتوي 1..6 بدون تكرار", color: "#CBD5E1", fontSize: 12.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#38BDF8")
scene.readout("التقدم", "{filledCount}/36", color: "#34D399")
scene.readout("التعارضات", conflicts, color: if conflicts > 0: "#FB7185" else: "#A7F3D0")
scene.readout("الحركات", moves, color: "#FBBF24")
scene.render()
''',
      },
    );

// ============================================================================
// 2. LUMINOUS PIPE FLOW CONNECT (5x5 Rotatable Conduits + BFS Energy Flow)
// ============================================================================

QudsWorkspace buildPipeFlowConnectWorkspace() => QudsWorkspace(
      name: 'game_pipe_flow_connect',
      packageName: 'game_pipe_flow_connect',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_pipe_flow_connect",
  "title": "توصيل الأنابيب المضيئة",
  "gridSize": 5,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Tile kinds: 0=block, 1=straight, 2=elbow, 3=tee, 4=cross, 5=source, 6=citadel
# Directions bitmask: N=1, E=2, S=4, W=8

stageName(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · مجرى الينبوع"
    if st == 2:
        return "المرحلة 2 · القناة المتعرجة"
    if st == 3:
        return "المرحلة 3 · التفرع المزدوج"
    if st == 4:
        return "المرحلة 4 · المفاعل الحلزوني"
    return "المرحلة 5 · شبكة القلاع الثلاث"

stageTypes(st: int) -> List:
    if st == 1:
        return [
            0, 0, 2, 1, 6,
            0, 0, 1, 0, 0,
            5, 1, 2, 0, 0,
            0, 0, 0, 0, 0,
            0, 0, 0, 0, 0
        ]
    if st == 2:
        return [
            5, 2, 0, 0, 0,
            0, 2, 1, 2, 0,
            0, 0, 0, 1, 0,
            0, 0, 0, 2, 2,
            0, 0, 0, 0, 6
        ]
    if st == 3:
        return [
            0, 0, 0, 0, 0,
            0, 0, 2, 1, 6,
            5, 1, 3, 0, 0,
            0, 0, 2, 1, 6,
            0, 0, 0, 0, 0
        ]
    if st == 4:
        return [
            0, 0, 0, 0, 0,
            0, 2, 1, 2, 0,
            2, 2, 0, 1, 0,
            1, 0, 2, 2, 0,
            5, 0, 2, 1, 6
        ]
    return [
        0, 0, 5, 0, 0,
        0, 2, 4, 2, 0,
        0, 1, 1, 1, 0,
        6, 2, 1, 2, 6,
        0, 0, 6, 0, 0
    ]

stageInitRots(st: int) -> List:
    # Rotations for fixed tiles (5=source, 6=citadel): 0=N, 1=E, 2=S, 3=W
    # Rotations for pipes are scrambled from solved state
    if st == 1:
        return [
            0, 0, 3, 0, 3,
            0, 0, 1, 0, 0,
            1, 0, 1, 0, 0,
            0, 0, 0, 0, 0,
            0, 0, 0, 0, 0
        ]
    if st == 2:
        return [
            1, 0, 0, 0, 0,
            0, 2, 0, 0, 0,
            0, 0, 0, 1, 0,
            0, 0, 0, 2, 0,
            0, 0, 0, 0, 0
        ]
    if st == 3:
        return [
            0, 0, 0, 0, 0,
            0, 0, 3, 0, 3,
            1, 0, 0, 0, 0,
            0, 0, 2, 0, 3,
            0, 0, 0, 0, 0
        ]
    if st == 4:
        return [
            0, 0, 0, 0, 0,
            0, 3, 0, 0, 0,
            3, 1, 0, 1, 0,
            1, 0, 3, 1, 0,
            0, 0, 2, 0, 3
        ]
    return [
        0, 0, 2, 0, 0,
        0, 3, 0, 0, 0,
        0, 1, 1, 1, 0,
        1, 1, 1, 2, 3,
        0, 0, 0, 0, 0
    ]

portMask(kind: int, rot: int) -> int:
    # Returns [N,E,S,W] bitmask: N=1, E=2, S=4, W=8
    r = rot % 4
    if kind == 1:
        if r == 0 or r == 2:
            return 5
        return 10
    if kind == 2:
        if r == 0:
            return 3
        if r == 1:
            return 6
        if r == 2:
            return 12
        return 9
    if kind == 3:
        if r == 0:
            return 11
        if r == 1:
            return 7
        if r == 2:
            return 14
        return 13
    if kind == 4:
        return 15
    if kind == 5 or kind == 6:
        if r == 0:
            return 1
        if r == 1:
            return 2
        if r == 2:
            return 4
        return 8
    return 0

hasDir(mask: int, dir: int) -> bool:
    if dir == 0:
        return (mask % 2) == 1
    if dir == 1:
        return ((mask ~/ 2) % 2) == 1
    if dir == 2:
        return ((mask ~/ 4) % 2) == 1
    return ((mask ~/ 8) % 2) == 1

computeFlow(types: List, rots: List) -> List:
    # BFS from source (kind == 5)
    var lit = []
    var i = 0
    while i < 25:
        lit.add(0)
        i = i + 1
    var q = []
    var s = 0
    while s < 25:
        if types[s] == 5:
            lit[s] = 1
            q.add(s)
        s = s + 1
    var head = 0
    while head < q.length:
        cur = q[head]
        head = head + 1
        cr = cur ~/ 5
        cc = cur % 5
        cm = portMask(types[cur], rots[cur])
        # North
        if cr > 0 and hasDir(cm, 0):
            nb = (cr - 1) * 5 + cc
            if lit[nb] == 0 and hasDir(portMask(types[nb], rots[nb]), 2):
                lit[nb] = 1
                q.add(nb)
        # East
        if cc < 4 and hasDir(cm, 1):
            nb = cr * 5 + (cc + 1)
            if lit[nb] == 0 and hasDir(portMask(types[nb], rots[nb]), 3):
                lit[nb] = 1
                q.add(nb)
        # South
        if cr < 4 and hasDir(cm, 2):
            nb = (cr + 1) * 5 + cc
            if lit[nb] == 0 and hasDir(portMask(types[nb], rots[nb]), 0):
                lit[nb] = 1
                q.add(nb)
        # West
        if cc > 0 and hasDir(cm, 3):
            nb = cr * 5 + (cc - 1)
            if lit[nb] == 0 and hasDir(portMask(types[nb], rots[nb]), 1):
                lit[nb] = 1
                q.add(nb)
    return lit

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("pipe_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("pipe_reset", label: "🔄 إعادة الأنابيب")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var rots = viz.state("rots", stageInitRots(1))
var moves = viz.state("moves", 0)
var solved = viz.state("solved", false)

if resetClicks > lastReset:
    lastReset = resetClicks
    rots = stageInitRots(stage)
    moves = 0
    solved = false
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    rots = stageInitRots(stage)
    moves = 0
    solved = false
    audio.sfx("levelup", volume: 0.8)

types = stageTypes(stage)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if solved:
        stage = if stage >= 5: 1 else: stage + 1
        rots = stageInitRots(stage)
        moves = 0
        solved = false
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        if tx >= -4.0 and tx <= 4.0 and ty >= -4.0 and ty <= 4.0:
            gc = ((tx + 4.0) / 1.6).floor()
            gr = ((4.0 - ty) / 1.6).floor()
            if gr >= 0 and gr < 5 and gc >= 0 and gc < 5:
                idx = gr * 5 + gc
                k = types[idx]
                if k == 1 or k == 2 or k == 3:
                    rots[idx] = (rots[idx] + 1) % 4
                    moves = moves + 1
                    audio.sfx("click", volume: 0.6)
                else:
                    audio.sfx("brick", volume: 0.4)

typesNow = stageTypes(stage)
lit = computeFlow(typesNow, rots)
var totalTargets = 0
var litTargets = 0
var ti = 0
while ti < 25:
    if typesNow[ti] == 6:
        totalTargets = totalTargets + 1
        if lit[ti] == 1:
            litTargets = litTargets + 1
    ti = ti + 1

if totalTargets > 0 and litTargets == totalTargets and not solved:
    solved = true
    audio.sfx("levelup", volume: 0.9)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("rots", rots)
viz.setState("moves", moves)
viz.setState("solved", solved)

scene = viz.scene(title: "💧 توصيل الأنابيب المضيئة — {stageName(stage)}", grid: false, axes: false, bounds: [-5.2, 5.2, -5.4, 5.4], touch: true)
scene.rect("bg", 0.0, 0.0, 10.3, 10.7, radius: 0.25, fillGradient: ["#04121D", "#0A1E2E", "#050B16"], stroke: "#1E293B")
scene.rect("board_fr", 0.0, 0.0, 8.4, 8.4, radius: 0.3, fillGradient: ["#0F172A", "#082F49"], stroke: "#38BDF8", strokeWidth: 2.2, glow: true, dropShadow: true)

pulse = 0.5 + 0.5 * math.sin(clk.time * 6.0)
var r = 0
while r < 5:
    var c = 0
    while c < 5:
        cx = -4.0 + (c + 0.5) * 1.6
        cy = 4.0 - (r + 0.5) * 1.6
        idx = r * 5 + c
        k = typesNow[idx]
        isLit = lit[idx] == 1
        tileC1 = if k == 0: "#0B1324" else: (if isLit: "#0C4A6E" else: "#1E293B")
        tileC2 = if k == 0: "#060A14" else: (if isLit: "#082F49" else: "#0F172A")
        tileStr = if k == 0: "#1E293B" else: (if isLit: "#38BDF8" else: "#475569")
        scene.rect("t_{r}_{c}", cx, cy, 1.48, 1.48, radius: 0.18, fillGradient: [tileC1, tileC2], stroke: tileStr, strokeWidth: if isLit: 2.2 else: 1.3, glow: isLit, dropShadow: true)
        if k > 0:
            pm = portMask(k, rots[idx])
            pipeW = 9.0
            coreW = 4.2
            outerCol = if isLit: "#0284C7" else: "#334155"
            coreGrad = if isLit: ["#FFFFFF", "#38BDF8", "#06B6D4"] else: ["#64748B", "#475569"]
            if hasDir(pm, 0):
                scene.curve("pn_o_{r}_{c}", [[cx, cy], [cx, cy + 0.78]], color: outerCol, strokeWidth: pipeW)
                scene.curve("pn_i_{r}_{c}", [[cx, cy], [cx, cy + 0.78]], gradient: coreGrad, strokeWidth: coreW, glow: isLit)
            if hasDir(pm, 1):
                scene.curve("pe_o_{r}_{c}", [[cx, cy], [cx + 0.78, cy]], color: outerCol, strokeWidth: pipeW)
                scene.curve("pe_i_{r}_{c}", [[cx, cy], [cx + 0.78, cy]], gradient: coreGrad, strokeWidth: coreW, glow: isLit)
            if hasDir(pm, 2):
                scene.curve("ps_o_{r}_{c}", [[cx, cy], [cx, cy - 0.78]], color: outerCol, strokeWidth: pipeW)
                scene.curve("ps_i_{r}_{c}", [[cx, cy], [cx, cy - 0.78]], gradient: coreGrad, strokeWidth: coreW, glow: isLit)
            if hasDir(pm, 3):
                scene.curve("pw_o_{r}_{c}", [[cx, cy], [cx - 0.78, cy]], color: outerCol, strokeWidth: pipeW)
                scene.curve("pw_i_{r}_{c}", [[cx, cy], [cx - 0.78, cy]], gradient: coreGrad, strokeWidth: coreW, glow: isLit)
            # Center hub joint
            if k == 5:
                scene.circle("src_{r}_{c}", [cx, cy], 0.44 + pulse * 0.04, stroke: "#6EE7B7", fillGradient: ["#FFFFFF", "#34D399", "#047857"], glow: true, dropShadow: true)
                scene.label("src_l_{r}_{c}", [cx, cy], "⚡", color: "#022C22", fontSize: 15.0, bold: true, align: "center")
            else if k == 6:
                cGrad = if isLit: ["#FFFFFF", "#FDE047", "#D97706"] else: ["#CBD5E1", "#64748B", "#1E293B"]
                scene.circle("cit_{r}_{c}", [cx, cy], 0.46, stroke: if isLit: "#FEF08A" else: "#94A3B8", fillGradient: cGrad, glow: isLit, dropShadow: true)
                scene.label("cit_l_{r}_{c}", [cx, cy], "🏰", color: "#0F172A", fontSize: 14.0, bold: true, align: "center")
            else:
                hubGrad = if isLit: ["#FFFFFF", "#38BDF8", "#0369A1"] else: ["#94A3B8", "#475569", "#1E293B"]
                scene.circle("hub_{r}_{c}", [cx, cy], 0.22, stroke: if isLit: "#E0F2FE" else: "#64748B", fillGradient: hubGrad, glow: isLit)
        c = c + 1
    r = r + 1

if solved:
    scene.rect("win_p", 0.0, 0.0, 8.2, 2.2, radius: 0.28, fillGradient: ["#064E3BEE", "#0F172AEE"], stroke: "#FDE047", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("win_p1", [0.0, 0.35], "🏆 تدفقت الطاقة للقلعة بنجاح!", color: "#FDE047", fontSize: 16.5, bold: true, align: "center")
    scene.label("win_p2", [0.0, -0.45], "اضغط على اللوحة لفتح المرحلة التالية", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")
else:
    scene.label("hint_p", [0.0, -4.75], "اضغط أي أنبوب لتدويره 90° وتوصيل الطاقة من ⚡ إلى 🏰", color: "#7DD3FC", fontSize: 12.5, bold: true, align: "center", bg: "#0F172ACC")

scene.readout("المرحلة", "{stage}/5", color: "#38BDF8")
scene.readout("القلاع المضاءة", "{litTargets}/{totalTargets}", color: "#FDE047")
scene.readout("الدورانات", moves, color: "#34D399")
scene.render()
''',
      },
    );

// ============================================================================
// 3. CRYSTAL GEM MATCH-3 BLAST (6x6 Swap, Cascades & Combo Bonus)
// ============================================================================

QudsWorkspace buildColorMatchBlastWorkspace() => QudsWorkspace(
      name: 'game_color_match_blast',
      packageName: 'game_color_match_blast',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_color_match_blast",
  "title": "انفجار الجواهر الثلاثي",
  "gridSize": 6,
  "gemTypes": 5,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

stageTarget(st: int) -> int:
    if st == 1:
        return 140
    if st == 2:
        return 240
    if st == 3:
        return 360
    if st == 4:
        return 500
    return 660

stageMoves(st: int) -> int:
    return 14 + st * 2

stageLabel(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · كهف الياقوت"
    if st == 2:
        return "المرحلة 2 · منجم الزمرد"
    if st == 3:
        return "المرحلة 3 · قصر الصفير"
    if st == 4:
        return "المرحلة 4 · خزينة التوباز"
    return "المرحلة 5 · عرش الجمشت"

nextGem(seed: int) -> int:
    v = ((seed * 1103515245 + 12345) ~/ 65536) % 32768
    av = if v < 0: -v else: v
    return (av % 5) + 1

initGemBoard(seedIn: int) -> List:
    var b = []
    var s = seedIn
    var r = 0
    while r < 6:
        var c = 0
        while c < 6:
            s = s + 7
            var g = nextGem(s)
            # Avoid immediate 3-in-a-row on start
            var tries = 0
            while tries < 5:
                badH = c >= 2 and b[r * 6 + c - 1] == g and b[r * 6 + c - 2] == g
                badV = r >= 2 and b[(r - 1) * 6 + c] == g and b[(r - 2) * 6 + c] == g
                if not badH and not badV:
                    break
                g = (g % 5) + 1
                tries = tries + 1
            b.add(g)
            c = c + 1
        r = r + 1
    return b

findMatches(b: List) -> List:
    var mark = []
    var i = 0
    while i < 36:
        mark.add(0)
        i = i + 1
    # Horizontal
    var r = 0
    while r < 6:
        var c = 0
        while c < 4:
            v = b[r * 6 + c]
            if v > 0 and b[r * 6 + c + 1] == v and b[r * 6 + c + 2] == v:
                mark[r * 6 + c] = 1
                mark[r * 6 + c + 1] = 1
                mark[r * 6 + c + 2] = 1
            c = c + 1
        r = r + 1
    # Vertical
    var c2 = 0
    while c2 < 6:
        var r2 = 0
        while r2 < 4:
            v2 = b[r2 * 6 + c2]
            if v2 > 0 and b[(r2 + 1) * 6 + c2] == v2 and b[(r2 + 2) * 6 + c2] == v2:
                mark[r2 * 6 + c2] = 1
                mark[(r2 + 1) * 6 + c2] = 1
                mark[(r2 + 2) * 6 + c2] = 1
            r2 = r2 + 1
        c2 = c2 + 1
    return mark

countMarked(mark: List) -> int:
    var cnt = 0
    var i = 0
    while i < 36:
        if mark[i] == 1:
            cnt = cnt + 1
        i = i + 1
    return cnt

resolveCascades(b: List, seedIn: int) -> List:
    # Returns [totalPoints, maxCombo, newSeed, burstsList]
    var pts = 0
    var combo = 0
    var s = seedIn
    var bursts = []
    var loops = 0
    while loops < 8:
        m = findMatches(b)
        cnt = countMarked(m)
        if cnt == 0:
            break
        combo = combo + 1
        pts = pts + cnt * 15 * combo
        var idx = 0
        while idx < 36:
            if m[idx] == 1:
                bursts.add([idx ~/ 6, idx % 6, b[idx]])
                b[idx] = 0
            idx = idx + 1
        # Gravity drop column by column
        var col = 0
        while col < 6:
            var writeR = 5
            var readR = 5
            while readR >= 0:
                if b[readR * 6 + col] != 0:
                    b[writeR * 6 + col] = b[readR * 6 + col]
                    if writeR != readR:
                        b[readR * 6 + col] = 0
                    writeR = writeR - 1
                readR = readR - 1
            while writeR >= 0:
                s = s + 13
                b[writeR * 6 + col] = nextGem(s)
                writeR = writeR - 1
            col = col + 1
        loops = loops + 1
    return [pts, combo, s, bursts]

clk = viz.animate(fps: 30)
ptr = viz.pointer()
shufClicks = viz.button("gem_shuf", label: "🔀 خلط الجواهر")
nextClicks = viz.button("gem_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("gem_reset", label: "🔄 إعادة المرحلة")

var lastShuf = viz.state("lastShuf", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var seed = viz.state("seed", 101)
var board = viz.state("board", initGemBoard(101))
var selR = viz.state("selR", -1)
var selC = viz.state("selC", -1)
var score = viz.state("score", 0)
var movesLeft = viz.state("movesLeft", stageMoves(1))
var lastCombo = viz.state("lastCombo", 0)
var burstFx = viz.state("burstFx", [])
var fxTimer = viz.state("fxTimer", 0.0)
var statusMsg = viz.state("statusMsg", "اضغط جوهرتين متجاورتين لتبديلهما وتكوين 3 متطابقة!")

dt = if clk.dt > 0.05: 0.05 else: (if clk.dt < 0.005: 0.033 else: clk.dt)
if fxTimer > 0.0:
    fxTimer = fxTimer - dt
    if fxTimer <= 0.0:
        burstFx = []

if resetClicks > lastReset:
    lastReset = resetClicks
    seed = seed + 37
    board = initGemBoard(seed)
    score = 0
    movesLeft = stageMoves(stage)
    selR = -1
    selC = -1
    lastCombo = 0
    burstFx = []
    statusMsg = "تمت إعادة {stageLabel(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    seed = seed + 53
    board = initGemBoard(seed)
    score = 0
    movesLeft = stageMoves(stage)
    selR = -1
    selC = -1
    lastCombo = 0
    burstFx = []
    statusMsg = "هدف جديد: {stageTarget(stage)} نقطة!"
    audio.sfx("levelup", volume: 0.8)

if shufClicks > lastShuf and movesLeft > 0:
    lastShuf = shufClicks
    seed = seed + 89
    board = initGemBoard(seed)
    selR = -1
    selC = -1
    statusMsg = "✨ تم خلط لوحة الجواهر!"
    audio.sfx("boost", volume: 0.6)

target = stageTarget(stage)
var won = score >= target
var lost = movesLeft <= 0 and not won

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if won:
        stage = if stage >= 5: 1 else: stage + 1
        seed = seed + 41
        board = initGemBoard(seed)
        score = 0
        movesLeft = stageMoves(stage)
        selR = -1
        selC = -1
        statusMsg = "مرحباً بك في {stageLabel(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else if not lost:
        tx = ptr.tapX
        ty = ptr.tapY
        if tx >= -4.2 and tx <= 4.2 and ty >= -4.2 and ty <= 4.2:
            gc = ((tx + 4.2) / 1.4).floor()
            gr = ((4.2 - ty) / 1.4).floor()
            if gr >= 0 and gr < 6 and gc >= 0 and gc < 6:
                if selR < 0:
                    selR = gr
                    selC = gc
                    audio.sfx("click", volume: 0.5)
                else if selR == gr and selC == gc:
                    selR = -1
                    selC = -1
                else:
                    dr = if gr > selR: gr - selR else: selR - gr
                    dc = if gc > selC: gc - selC else: selC - gc
                    if dr + dc == 1:
                        # Swap and test match
                        i1 = selR * 6 + selC
                        i2 = gr * 6 + gc
                        tmp = board[i1]
                        board[i1] = board[i2]
                        board[i2] = tmp
                        res = resolveCascades(board, seed)
                        gained = res[0]
                        if gained > 0:
                            score = score + gained
                            lastCombo = res[1]
                            seed = res[2]
                            burstFx = res[3]
                            fxTimer = 0.45
                            movesLeft = movesLeft - 1
                            if lastCombo >= 2:
                                statusMsg = "🔥 سلسلة خرافية x{lastCombo}! +{gained} نقطة!"
                                audio.sfx("levelup", volume: 0.8)
                            else:
                                statusMsg = "💥 انفجار جواهر +{gained} نقطة!"
                                audio.sfx("coin", volume: 0.75)
                        else:
                            # Revert invalid swap
                            board[i2] = board[i1]
                            board[i1] = tmp
                            statusMsg = "تبديل لا يصنع 3 جواهر متطابقة — جرّب خانة أخرى"
                            audio.sfx("crash", volume: 0.5)
                        selR = -1
                        selC = -1
                    else:
                        selR = gr
                        selC = gc
                        audio.sfx("click", volume: 0.5)

won = score >= stageTarget(stage)
lost = movesLeft <= 0 and not won

viz.setState("lastShuf", lastShuf)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("seed", seed)
viz.setState("board", board)
viz.setState("selR", selR)
viz.setState("selC", selC)
viz.setState("score", score)
viz.setState("movesLeft", movesLeft)
viz.setState("lastCombo", lastCombo)
viz.setState("burstFx", burstFx)
viz.setState("fxTimer", fxTimer)
viz.setState("statusMsg", statusMsg)

scene = viz.scene(title: "💎 انفجار الجواهر الثلاثي — {stageLabel(stage)}", grid: false, axes: false, bounds: [-5.3, 5.3, -5.5, 5.8], touch: true)
scene.rect("bg", 0.0, 0.15, 10.5, 11.2, radius: 0.25, fillGradient: ["#120724", "#1E113A", "#090517"], stroke: "#3B0764")
scene.rect("frame", 0.0, 0.0, 8.75, 8.75, radius: 0.3, fillGradient: ["#1E1B4B", "#0F172A"], stroke: "#A855F7", strokeWidth: 2.3, glow: true, dropShadow: true)

# Progress bar at top
prog = if score >= stageTarget(stage): 1.0 else: score / stageTarget(stage)
scene.rect("pbar_bg", 0.0, 4.95, 8.4, 0.45, radius: 0.2, fillGradient: ["#1E293B", "#0F172A"], stroke: "#475569")
if prog > 0.02:
    pw = 8.2 * prog
    scene.rect("pbar_fg", -4.1 + pw * 0.5, 4.95, pw, 0.34, radius: 0.16, fillGradient: ["#34D399", "#FBBF24", "#F472B6"], stroke: "#FEF08A", glow: true)
scene.label("pbar_l", [0.0, 4.95], "الهدف: {score} / {stageTarget(stage)}", color: "#F8FAFC", fontSize: 11.5, bold: true, align: "center")

var r = 0
while r < 6:
    var c = 0
    while c < 6:
        cx = -4.2 + (c + 0.5) * 1.4
        cy = 4.2 - (r + 0.5) * 1.4
        g = board[r * 6 + c]
        isSel = r == selR and c == selC
        scene.rect("sk_{r}_{c}", cx, cy, 1.28, 1.28, radius: 0.18, fillGradient: [if isSel: "#3B0764" else: "#171C36", "#0B1024"], stroke: if isSel: "#FDE047" else: "#2E355E", strokeWidth: if isSel: 2.8 else: 1.1, glow: isSel)
        bob = if isSel: 0.07 * math.sin(clk.time * 10.0) else: 0.0
        gy = cy + bob
        if g == 1:
            # Ruby Diamond
            scene.polygon("gm_{r}_{c}", [[cx, gy + 0.48], [cx + 0.45, gy], [cx, gy - 0.48], [cx - 0.45, gy]], stroke: "#FDA4AF", fillGradient: ["#FFFFFF", "#F43F5E", "#9F1239"], glow: isSel, dropShadow: true, closed: true)
        else if g == 2:
            # Sapphire Sphere
            scene.circle("gm_{r}_{c}", [cx, gy], 0.43, stroke: "#7DD3FC", fillGradient: ["#FFFFFF", "#38BDF8", "#1D4ED8"], glow: isSel, dropShadow: true)
        else if g == 3:
            # Emerald Hexagon
            scene.polygon("gm_{r}_{c}", [[cx, gy + 0.46], [cx + 0.40, gy + 0.23], [cx + 0.40, gy - 0.23], [cx, gy - 0.46], [cx - 0.40, gy - 0.23], [cx - 0.40, gy + 0.23]], stroke: "#6EE7B7", fillGradient: ["#FFFFFF", "#10B981", "#065F46"], glow: isSel, dropShadow: true, closed: true)
        else if g == 4:
            # Golden Topaz Cushion
            scene.rect("gm_{r}_{c}", cx, gy, 0.78, 0.78, radius: 0.2, fillGradient: ["#FFFFFF", "#FBBF24", "#B45309"], stroke: "#FEF08A", glow: isSel, dropShadow: true)
        else if g == 5:
            # Amethyst Crystal Pentagon
            scene.polygon("gm_{r}_{c}", [[cx, gy + 0.48], [cx + 0.46, gy + 0.12], [cx + 0.28, gy - 0.44], [cx - 0.28, gy - 0.44], [cx - 0.46, gy + 0.12]], stroke: "#E9D5FF", fillGradient: ["#FFFFFF", "#C084FC", "#6B21A8"], glow: isSel, dropShadow: true, closed: true)
        c = c + 1
    r = r + 1

# Burst particle rings on popped gems
var fi = 0
while fi < burstFx.length:
    bf = burstFx[fi]
    bx = -4.2 + (bf[1] + 0.5) * 1.4
    by = 4.2 - (bf[0] + 0.5) * 1.4
    rad = 0.35 + (0.45 - fxTimer) * 1.1
    scene.circle("fx_{fi}", [bx, by], rad, stroke: "#FDE047", strokeWidth: 2.4, glow: true)
    fi = fi + 1

scene.label("msg_g", [0.0, -4.9], statusMsg, color: "#E9D5FF", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if won:
    scene.rect("w_box", 0.0, 0.0, 8.2, 2.3, radius: 0.3, fillGradient: ["#064E3BEE", "#1E1B4BEE"], stroke: "#FDE047", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("w_t1", [0.0, 0.38], "🏆 انفجار أسطوري! حققت هدف المرحلة {stage}", color: "#FDE047", fontSize: 16.0, bold: true, align: "center")
    scene.label("w_t2", [0.0, -0.42], "اضغط على اللوحة لفتح المرحلة التالية", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")
else if lost:
    scene.rect("l_box", 0.0, 0.0, 8.0, 2.1, radius: 0.3, fillGradient: ["#4C0519EE", "#0F172AEE"], stroke: "#FB7185", strokeWidth: 2.8, glow: true, dropShadow: true)
    scene.label("l_t1", [0.0, 0.25], "⏳ نفدت الحركات — اضغط إعادة المرحلة", color: "#FDA4AF", fontSize: 15.5, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#C084FC")
scene.readout("النقاط", "{score}/{stageTarget(stage)}", color: "#FBBF24")
scene.readout("الحركات", movesLeft, color: if movesLeft <= 4: "#FB7185" else: "#34D399")
scene.readout("الكومبو", "x{lastCombo}", color: "#38BDF8")
scene.render()
''',
      },
    );

// ============================================================================
// 4. GOLDEN TOWER OF HANOI PRO (5 Stages: 3..7 Discs + Optimal Move Tracker)
// ============================================================================

QudsWorkspace buildTowerOfHanoiProWorkspace() => QudsWorkspace(
      name: 'game_tower_of_hanoi_pro',
      packageName: 'game_tower_of_hanoi_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_tower_of_hanoi_pro",
  "title": "أبراج هانوي الذهبية",
  "stages": 5,
  "minDiscs": 3,
  "maxDiscs": 7
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

discCount(st: int) -> int:
    return st + 2

optimalMoves(n: int) -> int:
    var p = 1
    var i = 0
    while i < n:
        p = p * 2
        i = i + 1
    return p - 1

initPegs(n: int) -> List:
    # Peg 0 has discs [n, n-1, ..., 1] bottom-to-top
    var p0 = []
    var d = n
    while d >= 1:
        p0.add(d)
        d = d - 1
    return [p0, [], []]

discGrad1(d: int) -> String:
    if d == 1:
        return "#38BDF8"
    if d == 2:
        return "#34D399"
    if d == 3:
        return "#FBBF24"
    if d == 4:
        return "#FB7185"
    if d == 5:
        return "#C084FC"
    if d == 6:
        return "#F97316"
    return "#2DD4BF"

discGrad2(d: int) -> String:
    if d == 1:
        return "#1D4ED8"
    if d == 2:
        return "#047857"
    if d == 3:
        return "#B45309"
    if d == 4:
        return "#9F1239"
    if d == 5:
        return "#6B21A8"
    if d == 6:
        return "#9A3412"
    return "#0F766E"

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("han_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("han_reset", label: "🔄 إعادة البرج")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var pegs = viz.state("pegs", initPegs(3))
var selPeg = viz.state("selPeg", -1)
var moves = viz.state("moves", 0)
var solved = viz.state("solved", false)
var msg = viz.state("msg", "انقل جميع الأقراص إلى العمود الأيمن — لا تضع قرصاً كبيراً فوق صغير!")

if resetClicks > lastReset:
    lastReset = resetClicks
    pegs = initPegs(discCount(stage))
    selPeg = -1
    moves = 0
    solved = false
    msg = "تمت إعادة المرحلة {stage} ({discCount(stage)} أقراص)"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    pegs = initPegs(discCount(stage))
    selPeg = -1
    moves = 0
    solved = false
    msg = "المرحلة {stage}: تحدي {discCount(stage)} أقراص (الأمثل: {optimalMoves(discCount(stage))} حركة)"
    audio.sfx("levelup", volume: 0.8)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if solved:
        stage = if stage >= 5: 1 else: stage + 1
        pegs = initPegs(discCount(stage))
        selPeg = -1
        moves = 0
        solved = false
        msg = "انطلاق المرحلة {stage} ({discCount(stage)} أقراص)!"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        tappedPeg = if tx < -1.8: 0 else: (if tx > 1.8: 2 else: 1)
        if selPeg < 0:
            if pegs[tappedPeg].length > 0:
                selPeg = tappedPeg
                msg = "اختر العمود الوجهة لوضع القرص المرفوع"
                audio.sfx("click", volume: 0.55)
            else:
                msg = "هذا العمود فارغ — اختر عموداً به أقراص"
        else if selPeg == tappedPeg:
            selPeg = -1
            msg = "تم إلغاء التحديد"
            audio.sfx("click", volume: 0.4)
        else:
            srcList = pegs[selPeg]
            dstList = pegs[tappedPeg]
            moving = srcList[srcList.length - 1]
            canPlace = if dstList.length == 0: true else: moving < dstList[dstList.length - 1]
            if canPlace:
                # Rebuild srcList without last item
                var newSrc = []
                var k = 0
                while k < srcList.length - 1:
                    newSrc.add(srcList[k])
                    k = k + 1
                pegs[selPeg] = newSrc
                dstList.add(moving)
                moves = moves + 1
                selPeg = -1
                msg = "نقلة صحيحة! ({moves} / {optimalMoves(discCount(stage))})"
                audio.sfx("coin", volume: 0.7)
            else:
                msg = "⚠️ غير مسموح! لا يمكن وضع قرص أكبر فوق قرص أصغر"
                selPeg = -1
                audio.sfx("crash", volume: 0.65)

nDiscs = discCount(stage)
optM = optimalMoves(nDiscs)
if pegs[2].length == nDiscs and not solved:
    solved = true
    if moves == optM:
        msg = "🌟 إتقان مثالي 100%! أنهيت البرج بأقل عدد حركات ({moves})!"
    else:
        msg = "🏆 أحسنت! نقلت البرج الكامل في {moves} حركة!"
    audio.sfx("levelup", volume: 0.9)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("pegs", pegs)
viz.setState("selPeg", selPeg)
viz.setState("moves", moves)
viz.setState("solved", solved)
viz.setState("msg", msg)

scene = viz.scene(title: "🏛️ أبراج هانوي الذهبية — المرحلة {stage} ({nDiscs} أقراص)", grid: false, axes: false, bounds: [-5.8, 5.8, -4.6, 5.2], touch: true)
scene.rect("bg", 0.0, 0.3, 11.5, 9.7, radius: 0.25, fillGradient: ["#0F0B1E", "#1C1427", "#090712"], stroke: "#422006")
scene.rect("pedestal", 0.0, -2.75, 10.6, 0.68, radius: 0.22, fillGradient: ["#FDE047", "#D97706", "#78350F"], stroke: "#FEF08A", strokeWidth: 2.0, glow: true, dropShadow: true)

pegXs = [-3.5, 0.0, 3.5]
pegNames = ["المصدر A", "الوسيط B", "الهدف C ★"]
var pIdx = 0
while pIdx < 3:
    px = pegXs[pIdx]
    isSelP = pIdx == selPeg
    # Subtle touch zone column highlight
    zoneStr = if isSelP: "#38BDF8" else: (if pIdx == 2: "#F59E0B55" else: "#33415544")
    scene.rect("zone_{pIdx}", px, 0.55, 3.25, 5.7, radius: 0.24, fillGradient: [if isSelP: "#1E3A8A44" else: "#0F172A33", "#09071222"], stroke: zoneStr, strokeWidth: if isSelP: 2.2 else: 1.0, glow: isSelP)
    # Brushed gold vertical rod
    scene.rect("rod_{pIdx}", px, 0.35, 0.26, 5.5, radius: 0.12, fillGradient: ["#FEF9C3", "#F59E0B", "#92400E"], stroke: "#FDE047", glow: isSelP, dropShadow: true)
    scene.circle("cap_{pIdx}", [px, 3.12], 0.20, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#FDE047", "#B45309"], glow: true)
    scene.label("plbl_{pIdx}", [px, -3.45], pegNames[pIdx], color: if pIdx == 2: "#FDE047" else: "#CBD5E1", fontSize: 12.5, bold: true, align: "center")

    # Render stacked discs
    pList = pegs[pIdx]
    var di = 0
    while di < pList.length:
        dSize = pList[di]
        isTop = di == pList.length - 1
        lifted = isSelP and isTop
        dw = 0.72 + dSize * 0.34
        dy = if lifted: 3.65 + 0.12 * math.sin(clk.time * 7.0) else: -2.1 + di * 0.56
        scene.rect("d_{pIdx}_{di}", px, dy, dw, 0.48, radius: 0.2, fillGradient: ["#FFFFFF", discGrad1(dSize), discGrad2(dSize)], stroke: if lifted: "#FEF08A" else: "#F8FAFC", strokeWidth: if lifted: 2.6 else: 1.4, glow: lifted, dropShadow: true)
        scene.label("dl_{pIdx}_{di}", [px, dy], "{dSize}", color: "#0F172A", fontSize: 11.5, bold: true, align: "center")
        di = di + 1
    pIdx = pIdx + 1

scene.label("h_msg", [0.0, -4.18], msg, color: "#FDE68A", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if solved:
    scene.rect("hw_bg", 0.0, 0.6, 8.8, 2.2, radius: 0.3, fillGradient: ["#064E3BEE", "#1E1B4BEE"], stroke: "#FDE047", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("hw_1", [0.0, 0.98], "🏆 اكتمل البرج الذهبي! ({moves} / {optM} حركة)", color: "#FDE047", fontSize: 16.0, bold: true, align: "center")
    scene.label("hw_2", [0.0, 0.18], "اضغط على اللوحة للتحدي التالي", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#FBBF24")
scene.readout("الأقراص", nDiscs, color: "#38BDF8")
scene.readout("الحركات", moves, color: "#34D399")
scene.readout("الحد الأمثل", optM, color: "#C084FC")
scene.render()
''',
      },
    );


// ============================================================================
// 5. SOKOBAN CRYSTAL VAULT (5 Handcrafted Crate-Pushing Dungeon Puzzles)
// ============================================================================

QudsWorkspace buildSokobanVaultWorkspace() => QudsWorkspace(
      name: 'game_sokoban_vault',
      packageName: 'game_sokoban_vault',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_sokoban_vault",
  "title": "حارس المخازن السحرية",
  "gridSize": 7,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Base map tiles: 0=floor, 1=wall, 2=golden pressure plate
sokoTitle(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · قاعة الفجر"
    if st == 2:
        return "المرحلة 2 · مخزن الأعمدة"
    if st == 3:
        return "المرحلة 3 · ساحة النجمة"
    if st == 4:
        return "المرحلة 4 · الممر المزدوج"
    return "المرحلة 5 · خزينة الصليب الملكي"

sokoWalls(st: int) -> List:
    if st == 1:
        return [
            1, 1, 1, 1, 1, 1, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 0, 0, 0, 2, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 0, 0, 0, 2, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 1, 1, 1, 1, 1, 1
        ]
    if st == 2:
        return [
            1, 1, 1, 1, 1, 1, 1,
            1, 2, 0, 0, 0, 0, 1,
            1, 0, 1, 0, 0, 0, 1,
            1, 0, 1, 0, 0, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 2, 0, 0, 0, 0, 1,
            1, 1, 1, 1, 1, 1, 1
        ]
    if st == 3:
        return [
            1, 1, 1, 1, 1, 1, 1,
            1, 0, 0, 2, 0, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 2, 0, 0, 0, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 0, 0, 0, 2, 0, 1,
            1, 1, 1, 1, 1, 1, 1
        ]
    if st == 4:
        return [
            1, 1, 1, 1, 1, 1, 1,
            1, 0, 2, 1, 2, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 0, 0, 0, 0, 0, 1,
            1, 1, 0, 0, 0, 1, 1,
            1, 0, 2, 0, 0, 0, 1,
            1, 1, 1, 1, 1, 1, 1
        ]
    return [
        1, 1, 1, 1, 1, 1, 1,
        1, 0, 0, 2, 0, 0, 1,
        1, 0, 0, 0, 0, 0, 1,
        1, 2, 0, 0, 0, 2, 1,
        1, 0, 0, 0, 0, 0, 1,
        1, 0, 0, 2, 0, 0, 1,
        1, 1, 1, 1, 1, 1, 1
    ]

sokoInitHero(st: int) -> List:
    if st == 1:
        return [2, 2]
    if st == 2:
        return [3, 3]
    if st == 3:
        return [3, 3]
    if st == 4:
        return [3, 1]
    return [3, 3]

sokoInitCrates(st: int) -> List:
    # Flat indices r*7 + c
    if st == 1:
        return [17, 31]
    if st == 2:
        return [18, 32]
    if st == 3:
        return [17, 23, 25]
    if st == 4:
        return [16, 25, 31]
    return [16, 18, 30, 32]

crateIndexAt(crates: List, idx: int) -> int:
    var i = 0
    while i < crates.length:
        if crates[i] == idx:
            return i
        i = i + 1
    return -1

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("soko_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("soko_reset", label: "🔄 إعادة المخزن")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var hero = viz.state("hero", sokoInitHero(1))
var crates = viz.state("crates", sokoInitCrates(1))
var steps = viz.state("steps", 0)
var pushes = viz.state("pushes", 0)
var solved = viz.state("solved", false)
var msg = viz.state("msg", "ادفع الصناديق البلورية فوق الألواح الذهبية بالأسهم أو باللمس حول البطل!")

if resetClicks > lastReset:
    lastReset = resetClicks
    hero = sokoInitHero(stage)
    crates = sokoInitCrates(stage)
    steps = 0
    pushes = 0
    solved = false
    msg = "تمت إعادة {sokoTitle(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    hero = sokoInitHero(stage)
    crates = sokoInitCrates(stage)
    steps = 0
    pushes = 0
    solved = false
    msg = "انطلاق {sokoTitle(stage)}"
    audio.sfx("levelup", volume: 0.8)

walls = sokoWalls(stage)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if solved:
        stage = if stage >= 5: 1 else: stage + 1
        hero = sokoInitHero(stage)
        crates = sokoInitCrates(stage)
        steps = 0
        pushes = 0
        solved = false
        msg = "مرحباً بك في {sokoTitle(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        var dr = 0
        var dc = 0
        # Check on-canvas D-pad controls at bottom (y in [-5.3, -2.5])
        if ty <= -2.3:
            if tx >= -1.1 and tx <= 1.1 and ty >= -3.65 and ty <= -2.35:
                dr = -1
            else if tx >= -1.1 and tx <= 1.1 and ty >= -5.25 and ty <= -3.95:
                dr = 1
            else if tx >= -3.1 and tx <= -1.2 and ty >= -4.8 and ty <= -3.1:
                dc = -1
            else if tx >= 1.2 and tx <= 3.1 and ty >= -4.8 and ty <= -3.1:
                dc = 1
        else if tx >= -4.2 and tx <= 4.2 and ty >= -1.9 and ty <= 6.5:
            # Tap relative to hero on 7x7 board (cell=1.2, top y=6.5, left x=-4.2)
            hx = -4.2 + (hero[1] + 0.5) * 1.2
            hy = 6.5 - (hero[0] + 0.5) * 1.2
            dx = tx - hx
            dy = ty - hy
            adx = if dx < 0.0: -dx else: dx
            ady = if dy < 0.0: -dy else: dy
            if adx > ady and adx > 0.25:
                dc = if dx > 0.0: 1 else: -1
            else if ady > 0.25:
                dr = if dy > 0.0: -1 else: 1

        if dr != 0 or dc != 0:
            nr = hero[0] + dr
            nc = hero[1] + dc
            nIdx = nr * 7 + nc
            if walls[nIdx] != 1:
                ci = crateIndexAt(crates, nIdx)
                if ci < 0:
                    hero[0] = nr
                    hero[1] = nc
                    steps = steps + 1
                    audio.sfx("click", volume: 0.45)
                else:
                    br = nr + dr
                    bc = nc + dc
                    bIdx = br * 7 + bc
                    if walls[bIdx] != 1 and crateIndexAt(crates, bIdx) < 0:
                        crates[ci] = bIdx
                        hero[0] = nr
                        hero[1] = nc
                        steps = steps + 1
                        pushes = pushes + 1
                        if walls[bIdx] == 2:
                            msg = "✨ استقر الصندوق على اللوح الذهبي!"
                            audio.sfx("coin", volume: 0.75)
                        else:
                            audio.sfx("paddle", volume: 0.55)
                    else:
                        msg = "لا يمكن دفع الصندوق — المسار مسدود!"
                        audio.sfx("crash", volume: 0.45)

wallsNow = sokoWalls(stage)
var onPlates = 0
var k = 0
while k < crates.length:
    if wallsNow[crates[k]] == 2:
        onPlates = onPlates + 1
    k = k + 1

if onPlates == crates.length and not solved:
    solved = true
    msg = "🏆 فُتح المخزن السحري بنجاح!"
    audio.sfx("levelup", volume: 0.9)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("hero", hero)
viz.setState("crates", crates)
viz.setState("steps", steps)
viz.setState("pushes", pushes)
viz.setState("solved", solved)
viz.setState("msg", msg)

scene = viz.scene(title: "📦 حارس المخازن السحرية — {sokoTitle(stage)}", grid: false, axes: false, bounds: [-5.2, 5.2, -5.8, 7.2], touch: true)
scene.rect("bg", 0.0, 0.7, 10.3, 12.9, radius: 0.25, fillGradient: ["#061114", "#0C1D24", "#050B11"], stroke: "#1E293B")
scene.rect("vault_fr", 0.0, 2.3, 8.75, 8.75, radius: 0.28, fillGradient: ["#0F172A", "#09111E"], stroke: "#10B981", strokeWidth: 2.2, glow: true, dropShadow: true)

pulse = 0.5 + 0.5 * math.sin(clk.time * 5.0)
var r = 0
while r < 7:
    var c = 0
    while c < 7:
        cx = -4.2 + (c + 0.5) * 1.2
        cy = 6.5 - (r + 0.5) * 1.2
        idx = r * 7 + c
        w = wallsNow[idx]
        if w == 1:
            scene.rect("wl_{r}_{c}", cx, cy, 1.12, 1.12, radius: 0.14, fillGradient: ["#475569", "#1E293B", "#0F172A"], stroke: "#64748B", dropShadow: true)
        else:
            scene.rect("fl_{r}_{c}", cx, cy, 1.12, 1.12, radius: 0.1, fillGradient: ["#0F172A", "#0B1120"], stroke: "#1E293B")
            if w == 2:
                scene.polygon("pl_{r}_{c}", [[cx, cy + 0.38], [cx + 0.38, cy], [cx, cy - 0.38], [cx - 0.38, cy]], stroke: "#FDE047", fillGradient: ["#FEF08A", "#F59E0B", "#78350F"], glow: true, closed: true)
                scene.circle("plc_{r}_{c}", [cx, cy], 0.14 + pulse * 0.03, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#FDE047"], glow: true)
        c = c + 1
    r = r + 1

# Draw crystal crates
var ci2 = 0
while ci2 < crates.length:
    cIdx = crates[ci2]
    cr = cIdx ~/ 7
    cc = cIdx % 7
    bx = -4.2 + (cc + 0.5) * 1.2
    by = 6.5 - (cr + 0.5) * 1.2
    locked = wallsNow[cIdx] == 2
    g1 = if locked: "#6EE7B7" else: "#FDE047"
    g2 = if locked: "#10B981" else: "#EA580C"
    g3 = if locked: "#065F46" else: "#7C2D12"
    scene.rect("cr_{ci2}", bx, by, 0.92, 0.92, radius: 0.18, fillGradient: [g1, g2, g3], stroke: if locked: "#A7F3D0" else: "#FEF08A", strokeWidth: 2.2, glow: locked, dropShadow: true)
    scene.label("crl_{ci2}", [bx, by], if locked: "✓" else: "◆", color: "#0F172A", fontSize: 15.0, bold: true, align: "center")
    ci2 = ci2 + 1

# Draw Guardian Hero
hx = -4.2 + (hero[1] + 0.5) * 1.2
hy = 6.5 - (hero[0] + 0.5) * 1.2
scene.circle("hero_sh", [hx, hy], 0.44, stroke: "#38BDF8", fillGradient: ["#FFFFFF", "#38BDF8", "#1D4ED8"], glow: true, dropShadow: true)
scene.label("hero_ico", [hx, hy], "🛡", color: "#0F172A", fontSize: 13.5, bold: true, align: "center")

# On-canvas D-pad buttons for comfortable touch play
scene.rect("dp_u", 0.0, -3.0, 1.9, 1.15, radius: 0.24, fillGradient: ["#1E3A8A", "#0F172A"], stroke: "#38BDF8", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.label("dp_ul", [0.0, -3.0], "▲", color: "#E0F2FE", fontSize: 17.0, bold: true, align: "center")

scene.rect("dp_d", 0.0, -4.55, 1.9, 1.15, radius: 0.24, fillGradient: ["#1E3A8A", "#0F172A"], stroke: "#38BDF8", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.label("dp_dl", [0.0, -4.55], "▼", color: "#E0F2FE", fontSize: 17.0, bold: true, align: "center")

scene.rect("dp_l", -2.15, -3.8, 1.8, 1.35, radius: 0.24, fillGradient: ["#1E3A8A", "#0F172A"], stroke: "#38BDF8", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.label("dp_ll", [-2.15, -3.8], "◀", color: "#E0F2FE", fontSize: 17.0, bold: true, align: "center")

scene.rect("dp_r", 2.15, -3.8, 1.8, 1.35, radius: 0.24, fillGradient: ["#1E3A8A", "#0F172A"], stroke: "#38BDF8", strokeWidth: 2.0, glow: true, dropShadow: true)
scene.label("dp_rl", [2.15, -3.8], "▶", color: "#E0F2FE", fontSize: 17.0, bold: true, align: "center")

scene.label("sk_msg", [0.0, -5.45], msg, color: "#A7F3D0", fontSize: 11.5, bold: true, align: "center", bg: "#0F172ACC")

if solved:
    scene.rect("sw_bg", 0.0, 2.3, 8.2, 2.3, radius: 0.3, fillGradient: ["#064E3BEE", "#0F172AEE"], stroke: "#FDE047", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("sw_1", [0.0, 2.7], "🏆 تم تأمين المخزن السحري!", color: "#FDE047", fontSize: 16.5, bold: true, align: "center")
    scene.label("sw_2", [0.0, 1.85], "اضغط على الشاشة لفتح المرحلة التالية", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#10B981")
scene.readout("الصناديق", "{onPlates}/{crates.length}", color: "#FDE047")
scene.readout("الخطوات", steps, color: "#38BDF8")
scene.readout("الدفع", pushes, color: "#C084FC")
scene.render()
''',
      },
    );

// ============================================================================
// 6. STRATEGIC REVERSI / OTHELLO 6x6 (8-Dir Flipping + Corner-Priority AI)
// ============================================================================

QudsWorkspace buildReversiOthelloAiWorkspace() => QudsWorkspace(
      name: 'game_reversi_othello_ai',
      packageName: 'game_reversi_othello_ai',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_reversi_othello_ai",
  "title": "أوثيلو الاستراتيجية 6×6",
  "boardSize": 6,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Board values: 0=empty, 1=Player (Emerald), 2=AI (Gold)

arenaName(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · حلبة المتدرب"
    if st == 2:
        return "المرحلة 2 · حصن الزوايا"
    if st == 3:
        return "المرحلة 3 · التقاطع المزدوج"
    if st == 4:
        return "المرحلة 4 · طوق الزمرد"
    return "المرحلة 5 · بطولة الأستاذ الأعظم"

initOthello(st: int) -> List:
    var b = []
    var i = 0
    while i < 36:
        b.add(0)
        i = i + 1
    # Standard center 4 discs
    b[2 * 6 + 2] = 2
    b[2 * 6 + 3] = 1
    b[3 * 6 + 2] = 1
    b[3 * 6 + 3] = 2
    if st == 3:
        b[1 * 6 + 1] = 1
        b[4 * 6 + 4] = 2
    else if st == 4:
        b[1 * 6 + 4] = 2
        b[4 * 6 + 1] = 1
    else if st == 5:
        b[1 * 6 + 2] = 2
        b[4 * 6 + 3] = 1
    return b

collectFlips(b: List, r: int, c: int, player: int) -> List:
    if b[r * 6 + c] != 0:
        return []
    opp = if player == 1: 2 else: 1
    drs = [-1, -1, -1, 0, 0, 1, 1, 1]
    dcs = [-1, 0, 1, -1, 1, -1, 0, 1]
    var allFlips = []
    var d = 0
    while d < 8:
        dr = drs[d]
        dc = dcs[d]
        var cr = r + dr
        var cc = c + dc
        var line = []
        while cr >= 0 and cr < 6 and cc >= 0 and cc < 6 and b[cr * 6 + cc] == opp:
            line.add(cr * 6 + cc)
            cr = cr + dr
            cc = cc + dc
        if line.length > 0 and cr >= 0 and cr < 6 and cc >= 0 and cc < 6 and b[cr * 6 + cc] == player:
            var li = 0
            while li < line.length:
                allFlips.add(line[li])
                li = li + 1
        d = d + 1
    return allFlips

applyMove(b: List, r: int, c: int, player: int) -> int:
    flips = collectFlips(b, r, c, player)
    if flips.length == 0:
        return 0
    b[r * 6 + c] = player
    var i = 0
    while i < flips.length:
        b[flips[i]] = player
        i = i + 1
    return flips.length

hasAnyMove(b: List, player: int) -> bool:
    var i = 0
    while i < 36:
        if b[i] == 0:
            fl = collectFlips(b, i ~/ 6, i % 6, player)
            if fl.length > 0:
                return true
        i = i + 1
    return false

cellWeight(r: int, c: int, st: int) -> int:
    isCorner = (r == 0 or r == 5) and (c == 0 or c == 5)
    if isCorner:
        return 30 + st * 8
    isNearCorner = (r == 0 or r == 5 or r == 1 or r == 4) and (c == 0 or c == 5 or c == 1 or c == 4)
    isEdge = r == 0 or r == 5 or c == 0 or c == 5
    if isEdge:
        return 8 + st * 2
    if isNearCorner:
        return -6 - st * 2
    return 3

chooseAiMove(b: List, st: int) -> int:
    var bestIdx = -1
    var bestScore = -9999
    var i = 0
    while i < 36:
        if b[i] == 0:
            r = i ~/ 6
            c = i % 6
            fl = collectFlips(b, r, c, 2)
            if fl.length > 0:
                sc = fl.length * 4 + cellWeight(r, c, st)
                if sc > bestScore:
                    bestScore = sc
                    bestIdx = i
        i = i + 1
    return bestIdx

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("oth_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("oth_reset", label: "🔄 مباراة جديدة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var board = viz.state("board", initOthello(1))
var lastMove = viz.state("lastMove", -1)
var gameOver = viz.state("gameOver", false)
var msg = viz.state("msg", "دورك (الزمرد) — اضغط خانة متوهجة لقلب أقراص الذكاء الاصطناعي!")

if resetClicks > lastReset:
    lastReset = resetClicks
    board = initOthello(stage)
    lastMove = -1
    gameOver = false
    msg = "بدأت جولة جديدة في {arenaName(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    board = initOthello(stage)
    lastMove = -1
    gameOver = false
    msg = "تحدي جديد: {arenaName(stage)}"
    audio.sfx("levelup", volume: 0.8)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if gameOver:
        stage = if stage >= 5: 1 else: stage + 1
        board = initOthello(stage)
        lastMove = -1
        gameOver = false
        msg = "جولة جديدة: {arenaName(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        if tx >= -4.2 and tx <= 4.2 and ty >= -4.2 and ty <= 4.2:
            gc = ((tx + 4.2) / 1.4).floor()
            gr = ((4.2 - ty) / 1.4).floor()
            if gr >= 0 and gr < 6 and gc >= 0 and gc < 6:
                flipped = applyMove(board, gr, gc, 1)
                if flipped > 0:
                    lastMove = gr * 6 + gc
                    audio.sfx("coin", volume: 0.7)
                    # AI turns (repeats if player must pass)
                    var aiSteps = 0
                    while aiSteps < 4:
                        aiIdx = chooseAiMove(board, stage)
                        if aiIdx >= 0:
                            aiFl = applyMove(board, aiIdx ~/ 6, aiIdx % 6, 2)
                            lastMove = aiIdx
                            msg = "قلبت {flipped} قرصاً · وردّ الخصم بـ {aiFl}"
                            if hasAnyMove(board, 1):
                                break
                        else:
                            msg = "الذكاء الاصطناعي لا يملك حركة — دورك مجدداً!"
                            break
                        aiSteps = aiSteps + 1
                    if not hasAnyMove(board, 1) and not hasAnyMove(board, 2):
                        gameOver = true
                else:
                    msg = "حركة غير قانونية — اختر خانة محاطة بحلقة خضراء متوهجة"
                    audio.sfx("crash", volume: 0.45)

var pCount = 0
var aiCount = 0
var ci = 0
while ci < 36:
    if board[ci] == 1:
        pCount = pCount + 1
    else if board[ci] == 2:
        aiCount = aiCount + 1
    ci = ci + 1

if not gameOver and not hasAnyMove(board, 1) and not hasAnyMove(board, 2):
    gameOver = true

if gameOver:
    if pCount > aiCount:
        msg = "🏆 انتصار استراتيجي! الزمرد {pCount} مقابل الذهب {aiCount}"
    else if aiCount > pCount:
        msg = "🤖 تفوق الذكاء الاصطناعي ({aiCount} - {pCount}) — اضغط للمحاولة"
    else:
        msg = "🤝 تعادل متكافئ ({pCount} - {aiCount})!"

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("board", board)
viz.setState("lastMove", lastMove)
viz.setState("gameOver", gameOver)
viz.setState("msg", msg)

scene = viz.scene(title: "🟢 أوثيلو الاستراتيجية 6×6 — {arenaName(stage)}", grid: false, axes: false, bounds: [-5.3, 5.3, -5.5, 5.5], touch: true)
scene.rect("bg", 0.0, 0.0, 10.5, 10.9, radius: 0.25, fillGradient: ["#02140E", "#062B1F", "#020E0A"], stroke: "#065F46")
scene.rect("felt_fr", 0.0, 0.0, 8.8, 8.8, radius: 0.3, fillGradient: ["#064E3B", "#022C22"], stroke: "#FBBF24", strokeWidth: 2.5, glow: true, dropShadow: true)

pulse = 0.5 + 0.5 * math.sin(clk.time * 5.0)
var r = 0
while r < 6:
    var c = 0
    while c < 6:
        cx = -4.2 + (c + 0.5) * 1.4
        cy = 4.2 - (r + 0.5) * 1.4
        idx = r * 6 + c
        v = board[idx]
        isLast = idx == lastMove
        validHint = v == 0 and not gameOver and collectFlips(board, r, c, 1).length > 0
        c1 = if validHint: "#065F46" else: "#043B2C"
        c2 = if validHint: "#047857" else: "#022C22"
        stCol = if isLast: "#38BDF8" else: (if validHint: "#6EE7B7" else: "#065F46")
        scene.rect("sq_{r}_{c}", cx, cy, 1.3, 1.3, radius: 0.14, fillGradient: [c1, c2], stroke: stCol, strokeWidth: if isLast or validHint: 2.2 else: 1.1, glow: isLast)
        if v == 1:
            scene.circle("d_{r}_{c}", [cx, cy], 0.49, stroke: "#A7F3D0", fillGradient: ["#FFFFFF", "#34D399", "#047857"], glow: isLast, dropShadow: true)
        else if v == 2:
            scene.circle("d_{r}_{c}", [cx, cy], 0.49, stroke: "#FEF08A", fillGradient: ["#FFFFFF", "#FDE047", "#B45309"], glow: isLast, dropShadow: true)
        else if validHint:
            scene.circle("h_{r}_{c}", [cx, cy], 0.20 + pulse * 0.06, stroke: "#6EE7B7", fillGradient: ["#A7F3D055", "#10B98122"], glow: true)
        c = c + 1
    r = r + 1

scene.label("oth_msg", [0.0, -4.92], msg, color: "#FDE68A", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if gameOver:
    winP = pCount >= aiCount
    scene.rect("ow_bg", 0.0, 0.0, 8.4, 2.3, radius: 0.3, fillGradient: [if winP: "#064E3BEE" else: "#4C0519EE", "#0F172AEE"], stroke: if winP: "#FDE047" else: "#FB7185", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("ow_1", [0.0, 0.35], if winP: "🏆 فزت بالجولة! ({pCount} - {aiCount})" else: "🤖 فاز الذكاء الاصطناعي ({aiCount} - {pCount})", color: if winP: "#FDE047" else: "#FDA4AF", fontSize: 16.5, bold: true, align: "center")
    scene.label("ow_2", [0.0, -0.45], "اضغط على اللوحة لخوض المرحلة التالية", color: "#E2E8F0", fontSize: 13.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#34D399")
scene.readout("الزمرد (أنت)", pCount, color: "#6EE7B7")
scene.readout("الذهب (AI)", aiCount, color: "#FDE047")
scene.render()
''',
      },
    );

// ============================================================================
// 7. ROYAL CHECKERS 6x6 AI (Diagonals, Capture Jumps, King Halos + Smart AI)
// ============================================================================

QudsWorkspace buildCheckersArenaAiWorkspace() => QudsWorkspace(
      name: 'game_checkers_arena_ai',
      packageName: 'game_checkers_arena_ai',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_checkers_arena_ai",
  "title": "الداما الملكية 6×6",
  "boardSize": 6,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Piece codes: 0=empty, 1=Player Man, 2=Player King, 3=AI Man, 4=AI King

checkersTitle(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · المعركة الكلاسيكية"
    if st == 2:
        return "المرحلة 2 · طليعة الملوك"
    if st == 3:
        return "المرحلة 3 · هجوم الأجنحة"
    if st == 4:
        return "المرحلة 4 · مبارزة التاج الذهبي"
    return "المرحلة 5 · الساحة الملكية الكبرى"

initCheckers(st: int) -> List:
    var b = []
    var i = 0
    while i < 36:
        b.add(0)
        i = i + 1
    # Standard dark squares: (r + c) % 2 == 1
    var r = 0
    while r < 6:
        var c = 0
        while c < 6:
            if (r + c) % 2 == 1:
                if r <= 1:
                    b[r * 6 + c] = 3
                else if r >= 4:
                    b[r * 6 + c] = 1
            c = c + 1
        r = r + 1
    if st == 2:
        b[5 * 6 + 2] = 2
        b[0 * 6 + 3] = 4
    else if st == 3:
        b[3 * 6 + 2] = 1
        b[2 * 6 + 3] = 3
    else if st == 4:
        b[4 * 6 + 1] = 2
        b[4 * 6 + 5] = 2
        b[1 * 6 + 0] = 4
        b[1 * 6 + 4] = 4
    else if st == 5:
        b[0 * 6 + 1] = 4
        b[0 * 6 + 5] = 4
        b[5 * 6 + 0] = 2
        b[5 * 6 + 4] = 2
    return b

isPlayerPiece(v: int) -> bool:
    return v == 1 or v == 2

isAiPiece(v: int) -> bool:
    return v == 3 or v == 4

pieceMoves(b: List, r: int, c: int) -> List:
    # Returns list of [tr, tc, capIdx] where capIdx = -1 for normal move
    v = b[r * 6 + c]
    if v == 0:
        return []
    var drs = []
    if v == 1:
        drs = [-1]
    else if v == 3:
        drs = [1]
    else:
        drs = [-1, 1]
    dcs = [-1, 1]
    var out = []
    var di = 0
    while di < drs.length:
        dr = drs[di]
        var dci = 0
        while dci < 2:
            dc = dcs[dci]
            nr = r + dr
            nc = c + dc
            if nr >= 0 and nr < 6 and nc >= 0 and nc < 6:
                nv = b[nr * 6 + nc]
                if nv == 0:
                    out.add([nr, nc, -1])
                else:
                    enemy = if isPlayerPiece(v): isAiPiece(nv) else: isPlayerPiece(nv)
                    if enemy:
                        jr = nr + dr
                        jc = nc + dc
                        if jr >= 0 and jr < 6 and jc >= 0 and jc < 6 and b[jr * 6 + jc] == 0:
                            out.add([jr, jc, nr * 6 + nc])
            dci = dci + 1
        di = di + 1
    return out

executeCheckersMove(b: List, fr: int, fc: int, tr: int, tc: int, capIdx: int) -> bool:
    # Returns true if promoted to King
    var v = b[fr * 6 + fc]
    b[fr * 6 + fc] = 0
    if capIdx >= 0:
        b[capIdx] = 0
    var promoted = false
    if v == 1 and tr == 0:
        v = 2
        promoted = true
    else if v == 3 and tr == 5:
        v = 4
        promoted = true
    b[tr * 6 + tc] = v
    return promoted

aiPlayCheckers(b: List) -> List:
    # Returns [movedBool, capturedBool]
    var best = []
    var bestScore = -999
    var i = 0
    while i < 36:
        if isAiPiece(b[i]):
            r = i ~/ 6
            c = i % 6
            ms = pieceMoves(b, r, c)
            var mi = 0
            while mi < ms.length:
                m = ms[mi]
                var sc = m[0] * 3
                if m[2] >= 0:
                    sc = sc + 60
                if m[0] == 5 and b[i] == 3:
                    sc = sc + 28
                if m[1] >= 1 and m[1] <= 4:
                    sc = sc + 4
                if sc > bestScore:
                    bestScore = sc
                    best = [r, c, m[0], m[1], m[2]]
                mi = mi + 1
        i = i + 1
    if best.length == 0:
        return [false, false]
    executeCheckersMove(b, best[0], best[1], best[2], best[3], best[4])
    return [true, best[4] >= 0]

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("chk_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("chk_reset", label: "🔄 إعادة الداما")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var board = viz.state("board", initCheckers(1))
var selR = viz.state("selR", -1)
var selC = viz.state("selC", -1)
var captures = viz.state("captures", 0)
var status = viz.state("status", 0)
var msg = viz.state("msg", "اضغط قطعة زرقاء لاختيارها ثم اضغط المربع المتوهج للتحرك أو القفز!")

if resetClicks > lastReset:
    lastReset = resetClicks
    board = initCheckers(stage)
    selR = -1
    selC = -1
    captures = 0
    status = 0
    msg = "إعادة {checkersTitle(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    board = initCheckers(stage)
    selR = -1
    selC = -1
    captures = 0
    status = 0
    msg = "بدأت {checkersTitle(stage)}"
    audio.sfx("levelup", volume: 0.8)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if status != 0:
        stage = if stage >= 5: 1 else: stage + 1
        board = initCheckers(stage)
        selR = -1
        selC = -1
        captures = 0
        status = 0
        msg = "مرحلة جديدة: {checkersTitle(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        if tx >= -4.2 and tx <= 4.2 and ty >= -4.2 and ty <= 4.2:
            gc = ((tx + 4.2) / 1.4).floor()
            gr = ((4.2 - ty) / 1.4).floor()
            if gr >= 0 and gr < 6 and gc >= 0 and gc < 6:
                v = board[gr * 6 + gc]
                if isPlayerPiece(v):
                    selR = gr
                    selC = gc
                    audio.sfx("click", volume: 0.5)
                else if selR >= 0:
                    ms = pieceMoves(board, selR, selC)
                    var matched = []
                    var k = 0
                    while k < ms.length:
                        if ms[k][0] == gr and ms[k][1] == gc:
                            matched = ms[k]
                            break
                        k = k + 1
                    if matched.length > 0:
                        promo = executeCheckersMove(board, selR, selC, gr, gc, matched[2])
                        if matched[2] >= 0:
                            captures = captures + 1
                            audio.sfx("explosion", volume: 0.7)
                            msg = "⚔️ قفزة أسر رائعة!"
                        else:
                            audio.sfx("coin", volume: 0.6)
                            msg = "حركة موفقة!"
                        if promo:
                            msg = "👑 تتويج ملكي! أصبحت القطعة ملكاً يتحرك بكل الاتجاهات!"
                            audio.sfx("levelup", volume: 0.85)
                        selR = -1
                        selC = -1
                        aiRes = aiPlayCheckers(board)
                        if not aiRes[0]:
                            status = 1
                            msg = "🏆 انتصار! لم يعد للخصم أي حركة متاحة!"
                            audio.sfx("levelup", volume: 0.9)
                        else if aiRes[1]:
                            msg = "⚠️ قام الخصم بقفزة أسر — خطط لردك!"
                    else:
                        msg = "اختر مربعاً متوهجاً للانتقال"
                        audio.sfx("crash", volume: 0.4)

var pLeft = 0
var aiLeft = 0
var pCanMove = false
var ci = 0
while ci < 36:
    if isPlayerPiece(board[ci]):
        pLeft = pLeft + 1
        if pieceMoves(board, ci ~/ 6, ci % 6).length > 0:
            pCanMove = true
    else if isAiPiece(board[ci]):
        aiLeft = aiLeft + 1
    ci = ci + 1

if status == 0:
    if aiLeft == 0:
        status = 1
        msg = "🏆 نصر ملكي ساحق! قضيت على جميع قطع الخصم!"
        audio.sfx("levelup", volume: 0.9)
    else if pLeft == 0 or not pCanMove:
        status = 2
        msg = "💥 تفوق الخصم في هذه الجولة — اضغط للمحاولة"
        audio.sfx("crash", volume: 0.7)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("board", board)
viz.setState("selR", selR)
viz.setState("selC", selC)
viz.setState("captures", captures)
viz.setState("status", status)
viz.setState("msg", msg)

validTargets = if selR >= 0: pieceMoves(board, selR, selC) else: []

scene = viz.scene(title: "👑 الداما الملكية 6×6 — {checkersTitle(stage)}", grid: false, axes: false, bounds: [-5.3, 5.3, -5.5, 5.5], touch: true)
scene.rect("bg", 0.0, 0.0, 10.5, 10.9, radius: 0.25, fillGradient: ["#180C06", "#27140A", "#0D0705"], stroke: "#78350F")
scene.rect("frame", 0.0, 0.0, 8.85, 8.85, radius: 0.3, fillGradient: ["#451A03", "#1C0A00"], stroke: "#F59E0B", strokeWidth: 2.6, glow: true, dropShadow: true)

pulse = 0.5 + 0.5 * math.sin(clk.time * 6.0)
var r = 0
while r < 6:
    var c = 0
    while c < 6:
        cx = -4.2 + (c + 0.5) * 1.4
        cy = 4.2 - (r + 0.5) * 1.4
        dark = (r + c) % 2 == 1
        isSel = r == selR and c == selC
        var isTarget = false
        var isJump = false
        var ti = 0
        while ti < validTargets.length:
            if validTargets[ti][0] == r and validTargets[ti][1] == c:
                isTarget = true
                if validTargets[ti][2] >= 0:
                    isJump = true
            ti = ti + 1
        sqC1 = if isSel: "#1E3A8A" else: (if dark: "#1E293B" else: "#78350F")
        sqC2 = if isSel: "#172554" else: (if dark: "#0F172A" else: "#451A03")
        stCol = if isJump: "#FDE047" else: (if isTarget: "#38BDF8" else: (if isSel: "#7DD3FC" else: "#334155"))
        scene.rect("sq_{r}_{c}", cx, cy, 1.34, 1.34, radius: 0.12, fillGradient: [sqC1, sqC2], stroke: stCol, strokeWidth: if isSel or isTarget: 2.5 else: 1.0, glow: isSel or isJump)

        v = board[r * 6 + c]
        if v == 1 or v == 2:
            if v == 2:
                scene.circle("kh_{r}_{c}", [cx, cy], 0.55, stroke: "#FDE047", strokeWidth: 2.5, glow: true)
            scene.circle("pc_{r}_{c}", [cx, cy], 0.46, stroke: if v == 2: "#FEF08A" else: "#7DD3FC", fillGradient: ["#FFFFFF", "#38BDF8", "#1D4ED8"], glow: isSel or v == 2, dropShadow: true)
            if v == 2:
                scene.label("kl_{r}_{c}", [cx, cy], "★", color: "#FEF08A", fontSize: 16.0, bold: true, align: "center")
        else if v == 3 or v == 4:
            if v == 4:
                scene.circle("kh_{r}_{c}", [cx, cy], 0.55, stroke: "#FDE047", strokeWidth: 2.5, glow: true)
            scene.circle("pc_{r}_{c}", [cx, cy], 0.46, stroke: if v == 4: "#FEF08A" else: "#FDA4AF", fillGradient: ["#FFFFFF", "#F43F5E", "#9F1239"], glow: v == 4, dropShadow: true)
            if v == 4:
                scene.label("kl_{r}_{c}", [cx, cy], "★", color: "#FEF08A", fontSize: 16.0, bold: true, align: "center")
        else if isTarget:
            scene.circle("tg_{r}_{c}", [cx, cy], 0.22 + pulse * 0.05, stroke: if isJump: "#FDE047" else: "#38BDF8", fillGradient: ["#FFFFFF", if isJump: "#F59E0B" else: "#38BDF8"], glow: true)
        c = c + 1
    r = r + 1

scene.label("chk_m", [0.0, -4.92], msg, color: "#FDE68A", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if status != 0:
    winC = status == 1
    scene.rect("cw_bg", 0.0, 0.0, 8.4, 2.3, radius: 0.3, fillGradient: [if winC: "#064E3BEE" else: "#4C0519EE", "#0F172AEE"], stroke: if winC: "#FDE047" else: "#FB7185", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("cw_1", [0.0, 0.35], if winC: "🏆 نصر ملكي في المرحلة {stage}!" else: "⚔️ خسرت الجولة — اضغط لجولة جديدة", color: if winC: "#FDE047" else: "#FDA4AF", fontSize: 16.5, bold: true, align: "center")
    scene.label("cw_2", [0.0, -0.45], "اضغط على اللوحة للمتابعة", color: "#E2E8F0", fontSize: 13.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#F59E0B")
scene.readout("قطعك", pLeft, color: "#38BDF8")
scene.readout("الخصم", aiLeft, color: "#FB7185")
scene.readout("الأسر", captures, color: "#FDE047")
scene.render()
''',
      },
    );

// ============================================================================
// 8. CHESS TACTICS: CHECKMATE (5 Handcrafted Checkmate-in-1/2 Puzzles)
// ============================================================================

QudsWorkspace buildChessTacticsMateWorkspace() => QudsWorkspace(
      name: 'game_chess_tactics_mate',
      packageName: 'game_chess_tactics_mate',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_chess_tactics_mate",
  "title": "ألغاز الشطرنج: كش ملك",
  "boardSize": 6,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Piece codes:
# White (Player): 1=King ♔, 2=Queen ♕, 3=Rook ♖, 4=Bishop ♗, 5=Knight ♘
# Black (Enemy):  11=King ♚, 12=Queen ♛, 13=Rook ♜, 14=Bishop ♝, 15=Knight ♞, 16=Pawn ♟

chessTitle(st: int) -> String:
    if st == 1:
        return "اللغز 1 · كش ملك الصف الخلفي (في نقلة)"
    if st == 2:
        return "اللغز 2 · قبلة الوزير الملكية (في نقلة)"
    if st == 3:
        return "اللغز 3 · كش ملك الحصان المخنوق (في نقلة)"
    if st == 4:
        return "اللغز 4 · بطارية الفيل والرخ (في نقلة)"
    return "اللغز 5 · تضحية الرد الإجباري (في نقلتين)"

chessHintText(st: int) -> String:
    if st == 1:
        return "💡 حرّك الرخ الأبيض ♖ إلى الصف العلوي a6 لإعطاء كش ملك!"
    if st == 2:
        return "💡 حرّك الوزير ♕ أمام الملك الأسود (d5) بحماية ملكك!"
    if st == 3:
        return "💡 اقفز بالحصان ♘ إلى d5 لكش ملك مخنوق لا مفر منه!"
    if st == 4:
        return "💡 اسحب الفيل ♗ إلى c4 لفتح عمود الرخ وإعطاء كش ملك قطري!"
    return "💡 النقلة 1: حرّك الوزير ♕ إلى a6 ثم التهم الرخ المعترض!"

initChessBoard(st: int) -> List:
    var b = []
    var i = 0
    while i < 36:
        b.add(0)
        i = i + 1
    if st == 1:
        # Back-rank Rook Mate: R(5,0)->(0,0)
        b[0 * 6 + 5] = 11
        b[1 * 6 + 4] = 16
        b[1 * 6 + 5] = 16
        b[5 * 6 + 0] = 3
        b[5 * 6 + 1] = 1
    else if st == 2:
        # Queen Kiss of Death: Q(2,0)->(1,3) supported by K(2,3)
        b[0 * 6 + 3] = 11
        b[2 * 6 + 3] = 1
        b[2 * 6 + 0] = 2
    else if st == 3:
        # Smothered Knight Mate: N(3,2)->(1,3)
        b[0 * 6 + 5] = 11
        b[0 * 6 + 4] = 13
        b[1 * 6 + 4] = 16
        b[1 * 6 + 5] = 16
        b[3 * 6 + 2] = 5
        b[5 * 6 + 0] = 1
    else if st == 4:
        # Discovered Battery Mate: B(3,1)->(2,2) while R(5,1) guards col 1
        b[0 * 6 + 0] = 11
        b[1 * 6 + 0] = 16
        b[5 * 6 + 1] = 3
        b[3 * 6 + 1] = 4
        b[5 * 6 + 5] = 1
    else:
        # Mate in 2: Q(3,0)->(0,0), Black forced r(2,3)->(0,3), Q(0,0)->(0,3)#
        b[0 * 6 + 5] = 11
        b[1 * 6 + 4] = 16
        b[1 * 6 + 5] = 16
        b[2 * 6 + 3] = 13
        b[3 * 6 + 0] = 2
        b[5 * 6 + 0] = 3
        b[5 * 6 + 1] = 1
    return b

expectedMove(st: int, step: int) -> List:
    # [fromR, fromC, toR, toC]
    if st == 1:
        return [5, 0, 0, 0]
    if st == 2:
        return [2, 0, 1, 3]
    if st == 3:
        return [3, 2, 1, 3]
    if st == 4:
        return [3, 1, 2, 2]
    if step == 0:
        return [3, 0, 0, 0]
    return [0, 0, 0, 3]

pieceGlyph(v: int) -> String:
    if v == 1:
        return "♔"
    if v == 2:
        return "♕"
    if v == 3:
        return "♖"
    if v == 4:
        return "♗"
    if v == 5:
        return "♘"
    if v == 11:
        return "♚"
    if v == 12:
        return "♛"
    if v == 13:
        return "♜"
    if v == 14:
        return "♝"
    if v == 15:
        return "♞"
    if v == 16:
        return "♟"
    return ""

clk = viz.animate(fps: 30)
ptr = viz.pointer()
hintClicks = viz.button("chs_hint", label: "💡 تلميح تكتيكي")
nextClicks = viz.button("chs_next", label: "⏭️ اللغز التالي")
resetClicks = viz.button("chs_reset", label: "🔄 إعادة اللغز")

var lastHint = viz.state("lastHint", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var board = viz.state("board", initChessBoard(1))
var selR = viz.state("selR", -1)
var selC = viz.state("selC", -1)
var stepIdx = viz.state("stepIdx", 0)
var attempts = viz.state("attempts", 0)
var solved = viz.state("solved", false)
var showHint = viz.state("showHint", false)
var msg = viz.state("msg", "الأبيض يلعب — اضغط قطعتك ثم المربع الحاسم لإعطاء كش ملك!")

if resetClicks > lastReset:
    lastReset = resetClicks
    board = initChessBoard(stage)
    selR = -1
    selC = -1
    stepIdx = 0
    solved = false
    showHint = false
    msg = "تمت إعادة {chessTitle(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    board = initChessBoard(stage)
    selR = -1
    selC = -1
    stepIdx = 0
    solved = false
    showHint = false
    msg = "{chessTitle(stage)} — جد نقلة كش ملك!"
    audio.sfx("levelup", volume: 0.8)

if hintClicks > lastHint:
    lastHint = hintClicks
    showHint = true
    msg = chessHintText(stage)
    audio.sfx("coin", volume: 0.6)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if solved:
        stage = if stage >= 5: 1 else: stage + 1
        board = initChessBoard(stage)
        selR = -1
        selC = -1
        stepIdx = 0
        solved = false
        showHint = false
        msg = "تحدي جديد: {chessTitle(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        if tx >= -4.2 and tx <= 4.2 and ty >= -4.2 and ty <= 4.2:
            gc = ((tx + 4.2) / 1.4).floor()
            gr = ((4.2 - ty) / 1.4).floor()
            if gr >= 0 and gr < 6 and gc >= 0 and gc < 6:
                v = board[gr * 6 + gc]
                if v >= 1 and v <= 5:
                    selR = gr
                    selC = gc
                    audio.sfx("click", volume: 0.5)
                else if selR >= 0:
                    attempts = attempts + 1
                    exp = expectedMove(stage, stepIdx)
                    if selR == exp[0] and selC == exp[1] and gr == exp[2] and gc == exp[3]:
                        moving = board[selR * 6 + selC]
                        board[selR * 6 + selC] = 0
                        board[gr * 6 + gc] = moving
                        selR = -1
                        selC = -1
                        if stage == 5 and stepIdx == 0:
                            # Forced Black reply: Rook (2,3) -> (0,3)
                            board[2 * 6 + 3] = 0
                            board[0 * 6 + 3] = 13
                            stepIdx = 1
                            msg = "⚡ كش! اعترض الرخ الأسود — أكمل نقلة كش ملك القاضية!"
                            audio.sfx("coin", volume: 0.8)
                        else:
                            solved = true
                            msg = "👑 كش ملك! تكتيك أستاذ شطرنج حقيقي!"
                            audio.sfx("levelup", volume: 0.9)
                    else:
                        msg = "❌ ليست نقلة كش ملك — فكّر في محاصرة الملك الأسود!"
                        selR = -1
                        selC = -1
                        audio.sfx("crash", volume: 0.55)

viz.setState("lastHint", lastHint)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("board", board)
viz.setState("selR", selR)
viz.setState("selC", selC)
viz.setState("stepIdx", stepIdx)
viz.setState("attempts", attempts)
viz.setState("solved", solved)
viz.setState("showHint", showHint)
viz.setState("msg", msg)

expNow = expectedMove(stage, stepIdx)

scene = viz.scene(title: "♟️ ألغاز الشطرنج: كش ملك — {chessTitle(stage)}", grid: false, axes: false, bounds: [-5.4, 5.4, -5.5, 5.5], touch: true)
scene.rect("bg", 0.0, 0.0, 10.7, 10.9, radius: 0.25, fillGradient: ["#0A0D1A", "#15192E", "#060812"], stroke: "#334155")
scene.rect("board_fr", 0.0, 0.0, 8.88, 8.88, radius: 0.3, fillGradient: ["#1E293B", "#0F172A"], stroke: "#F59E0B", strokeWidth: 2.5, glow: true, dropShadow: true)

filesLbl = ["a", "b", "c", "d", "e", "f"]
var fl = 0
while fl < 6:
    fx = -4.2 + (fl + 0.5) * 1.4
    fy = 4.2 - (fl + 0.5) * 1.4
    scene.label("fl_{fl}", [fx, -4.45], filesLbl[fl], color: "#94A3B8", fontSize: 11.0, bold: true, align: "center")
    scene.label("rk_{fl}", [-4.62, fy], "{6 - fl}", color: "#94A3B8", fontSize: 11.0, bold: true, align: "center")
    fl = fl + 1

var r = 0
while r < 6:
    var c = 0
    while c < 6:
        cx = -4.2 + (c + 0.5) * 1.4
        cy = 4.2 - (r + 0.5) * 1.4
        light = (r + c) % 2 == 0
        isSel = r == selR and c == selC
        isHintSq = showHint and not solved and ((r == expNow[0] and c == expNow[1]) or (r == expNow[2] and c == expNow[3]))
        c1 = if isSel: "#047857" else: (if light: "#334155" else: "#1E1B4B")
        c2 = if isSel: "#064E3B" else: (if light: "#1E293B" else: "#0F172A")
        stCol = if isHintSq: "#FDE047" else: (if isSel: "#34D399" else: "#475569")
        scene.rect("csq_{r}_{c}", cx, cy, 1.34, 1.34, radius: 0.1, fillGradient: [c1, c2], stroke: stCol, strokeWidth: if isSel or isHintSq: 2.6 else: 1.0, glow: isSel or isHintSq)
        v = board[r * 6 + c]
        if v > 0:
            isW = v <= 5
            isBKing = v == 11
            pGrad = if isW: ["#FFFFFF", "#FDE68A", "#B45309"] else: (if isBKing and solved: ["#FDA4AF", "#E11D48", "#4C0519"] else: ["#64748B", "#334155", "#0F172A"])
            scene.circle("cp_{r}_{c}", [cx, cy], 0.50, stroke: if isW: "#FEF08A" else: "#FB7185", fillGradient: pGrad, glow: isSel or (isBKing and solved), dropShadow: true)
            scene.label("cg_{r}_{c}", [cx, cy], pieceGlyph(v), color: if isW: "#0F172A" else: "#F8FAFC", fontSize: 21.0, bold: true, align: "center")
        c = c + 1
    r = r + 1

scene.label("ch_msg", [0.0, -5.02], msg, color: "#FDE68A", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if solved:
    scene.rect("ch_win", 0.0, 0.0, 8.2, 2.3, radius: 0.3, fillGradient: ["#064E3BEE", "#1E1B4BEE"], stroke: "#FDE047", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("ch_w1", [0.0, 0.35], "👑 كش ملك! حللت لغز الشطرنج {stage}", color: "#FDE047", fontSize: 16.5, bold: true, align: "center")
    scene.label("ch_w2", [0.0, -0.45], "اضغط على الرقعة للانتقال للغز التالي", color: "#A7F3D0", fontSize: 13.0, bold: true, align: "center")

scene.readout("اللغز", "{stage}/5", color: "#F59E0B")
scene.readout("المحاولات", attempts, color: "#38BDF8")
scene.readout("الحالة", if solved: "كش ملك 👑" else: "دور الأبيض ♔", color: if solved: "#34D399" else: "#FDE047")
scene.render()
''',
      },
    );


// ============================================================================
// 9. HEX TERRITORY CONQUEST AI (5 Honeycomb Arenas + Conversion vs AI)
// ============================================================================

QudsWorkspace buildHexTerritoryAiWorkspace() => QudsWorkspace(
      name: 'game_hex_territory_ai',
      packageName: 'game_hex_territory_ai',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_hex_territory_ai",
  "title": "احتلال الخلايا السداسية",
  "gridRows": 5,
  "gridCols": 5,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Cell states: 0=empty, 1=Player (Emerald), 2=AI (Crimson), 9=Blocked pillar

hexArenaName(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · خلية الفجر المفتوحة"
    if st == 2:
        return "المرحلة 2 · الأعمدة التوأم"
    if st == 3:
        return "المرحلة 3 · قلعة الألماس"
    if st == 4:
        return "المرحلة 4 · ممر الجسر الحرج"
    return "المرحلة 5 · قلب الإمبراطورية السداسية"

initHexBoard(st: int) -> List:
    var b = []
    var i = 0
    while i < 25:
        b.add(0)
        i = i + 1
    b[4 * 5 + 0] = 1
    b[0 * 5 + 4] = 2
    if st == 2:
        b[1 * 5 + 2] = 9
        b[3 * 5 + 2] = 9
        b[4 * 5 + 1] = 1
        b[0 * 5 + 3] = 2
    else if st == 3:
        b[2 * 5 + 2] = 9
        b[1 * 5 + 1] = 9
        b[3 * 5 + 3] = 9
        b[4 * 5 + 0] = 1
        b[0 * 5 + 0] = 1
        b[0 * 5 + 4] = 2
        b[4 * 5 + 4] = 2
    else if st == 4:
        b[2 * 5 + 0] = 9
        b[2 * 5 + 1] = 9
        b[2 * 5 + 3] = 9
        b[2 * 5 + 4] = 9
        b[4 * 5 + 2] = 1
        b[0 * 5 + 2] = 2
    else if st == 5:
        b[1 * 5 + 2] = 9
        b[3 * 5 + 2] = 9
        b[2 * 5 + 1] = 9
        b[4 * 5 + 0] = 1
        b[3 * 5 + 0] = 1
        b[0 * 5 + 4] = 2
        b[1 * 5 + 4] = 2
    return b

hexNeighbors(r: int, c: int) -> List:
    var out = []
    var drs = []
    var dcs = []
    if r % 2 == 0:
        drs = [0, 0, -1, -1, 1, 1]
        dcs = [-1, 1, -1, 0, -1, 0]
    else:
        drs = [0, 0, -1, -1, 1, 1]
        dcs = [-1, 1, 0, 1, 0, 1]
    var k = 0
    while k < 6:
        nr = r + drs[k]
        nc = c + dcs[k]
        if nr >= 0 and nr < 5 and nc >= 0 and nc < 5:
            out.add(nr * 5 + nc)
        k = k + 1
    return out

isExpandable(b: List, idx: int, player: int) -> bool:
    if b[idx] != 0:
        return false
    nbs = hexNeighbors(idx ~/ 5, idx % 5)
    var i = 0
    while i < nbs.length:
        if b[nbs[i]] == player:
            return true
        i = i + 1
    return false

claimHex(b: List, idx: int, player: int) -> int:
    # Claims cell and converts all adjacent enemy cells; returns converted count
    opp = if player == 1: 2 else: 1
    b[idx] = player
    nbs = hexNeighbors(idx ~/ 5, idx % 5)
    var conv = 0
    var i = 0
    while i < nbs.length:
        ni = nbs[i]
        if b[ni] == opp:
            b[ni] = player
            conv = conv + 1
        i = i + 1
    return conv

hasHexMove(b: List, player: int) -> bool:
    var i = 0
    while i < 25:
        if isExpandable(b, i, player):
            return true
        i = i + 1
    return false

bestHexAiMove(b: List) -> int:
    var bestIdx = -1
    var bestSc = -999
    var i = 0
    while i < 25:
        if isExpandable(b, i, 2):
            r = i ~/ 5
            c = i % 5
            nbs = hexNeighbors(r, c)
            var conv = 0
            var k = 0
            while k < nbs.length:
                if b[nbs[k]] == 1:
                    conv = conv + 1
                k = k + 1
            dr = if r > 2: r - 2 else: 2 - r
            dc = if c > 2: c - 2 else: 2 - c
            sc = 10 + conv * 18 - (dr + dc) * 2
            if sc > bestSc:
                bestSc = sc
                bestIdx = i
        i = i + 1
    return bestIdx

hexCenter(r: int, c: int) -> List:
    ox = if r % 2 == 1: 0.74 else: 0.0
    cx = -3.32 + c * 1.48 + ox
    cy = 2.65 - r * 1.30
    return [cx, cy]

hexPolyPts(cx: double, cy: double, rad: double) -> List:
    var pts = []
    var k = 0
    while k < 6:
        ang = (k * 60.0 + 30.0) * 3.14159265 / 180.0
        pts.add([cx + math.cos(ang) * rad, cy + math.sin(ang) * rad])
        k = k + 1
    return pts

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("hex_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("hex_reset", label: "🔄 إعادة الخلية")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var board = viz.state("board", initHexBoard(1))
var lastClaim = viz.state("lastClaim", -1)
var gameOver = viz.state("gameOver", false)
var msg = viz.state("msg", "اضغط أي خلية متوهجة مجاورة لأرضك للتوسع وتحويل خلايا العدو المجاورة!")

if resetClicks > lastReset:
    lastReset = resetClicks
    board = initHexBoard(stage)
    lastClaim = -1
    gameOver = false
    msg = "إعادة {hexArenaName(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    board = initHexBoard(stage)
    lastClaim = -1
    gameOver = false
    msg = "معركة جديدة: {hexArenaName(stage)}"
    audio.sfx("levelup", volume: 0.8)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if gameOver:
        stage = if stage >= 5: 1 else: stage + 1
        board = initHexBoard(stage)
        lastClaim = -1
        gameOver = false
        msg = "انطلاق {hexArenaName(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        var hitIdx = -1
        var bestD2 = 0.62
        var hi = 0
        while hi < 25:
            ct = hexCenter(hi ~/ 5, hi % 5)
            dx = tx - ct[0]
            dy = ty - ct[1]
            d2 = dx * dx + dy * dy
            if d2 < bestD2:
                bestD2 = d2
                hitIdx = hi
            hi = hi + 1
        if hitIdx >= 0 and isExpandable(board, hitIdx, 1):
            conv = claimHex(board, hitIdx, 1)
            lastClaim = hitIdx
            if conv > 0:
                audio.sfx("levelup", volume: 0.75)
            else:
                audio.sfx("coin", volume: 0.65)
            # AI response
            var loops = 0
            while loops < 6:
                aiM = bestHexAiMove(board)
                if aiM >= 0:
                    aiC = claimHex(board, aiM, 2)
                    msg = "استوليت وحوّلت {conv} خلية · الخصم استولى وحوّل {aiC}"
                    if hasHexMove(board, 1):
                        break
                else:
                    msg = "الخصم محاصر! أكمل التوسع!"
                    break
                loops = loops + 1
        else if hitIdx >= 0:
            msg = "اختر خلية فارغة مجاورة مباشرة لخلاياك الخضراء المتوهجة!"
            audio.sfx("crash", volume: 0.45)

var pCells = 0
var aiCells = 0
var ci = 0
while ci < 25:
    if board[ci] == 1:
        pCells = pCells + 1
    else if board[ci] == 2:
        aiCells = aiCells + 1
    ci = ci + 1

if not gameOver and not hasHexMove(board, 1) and not hasHexMove(board, 2):
    gameOver = true
    if pCells >= aiCells:
        msg = "🏆 سيطرت على الخلية السداسية ({pCells} مقابل {aiCells})!"
        audio.sfx("levelup", volume: 0.9)
    else:
        msg = "🤖 تفوق الذكاء الاصطناعي ({aiCells} مقابل {pCells})"
        audio.sfx("crash", volume: 0.7)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("board", board)
viz.setState("lastClaim", lastClaim)
viz.setState("gameOver", gameOver)
viz.setState("msg", msg)

scene = viz.scene(title: "⬡ احتلال الخلايا السداسية — {hexArenaName(stage)}", grid: false, axes: false, bounds: [-5.3, 5.3, -4.8, 4.6], touch: true)
scene.rect("bg", 0.0, -0.1, 10.5, 9.3, radius: 0.25, fillGradient: ["#050918", "#0E162B", "#040712"], stroke: "#1E293B")

pulse = 0.5 + 0.5 * math.sin(clk.time * 5.5)
var r = 0
while r < 5:
    var c = 0
    while c < 5:
        idx = r * 5 + c
        ct = hexCenter(r, c)
        cx = ct[0]
        cy = ct[1]
        v = board[idx]
        canExp = not gameOver and isExpandable(board, idx, 1)
        pts = hexPolyPts(cx, cy, 0.78)
        if v == 9:
            scene.polygon("hx_{r}_{c}", pts, stroke: "#F59E0B", fillGradient: ["#334155", "#0F172A"], dropShadow: true, closed: true)
            scene.label("hxl_{r}_{c}", [cx, cy], "⛨", color: "#94A3B8", fontSize: 14.0, bold: true, align: "center")
        else if v == 1:
            scene.polygon("hx_{r}_{c}", pts, stroke: "#A7F3D0", fillGradient: ["#6EE7B7", "#10B981", "#064E3B"], glow: idx == lastClaim, dropShadow: true, closed: true)
            scene.circle("hxc_{r}_{c}", [cx, cy], 0.22, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#34D399"], glow: true)
        else if v == 2:
            scene.polygon("hx_{r}_{c}", pts, stroke: "#FDA4AF", fillGradient: ["#FB7185", "#E11D48", "#4C0519"], glow: false, dropShadow: true, closed: true)
            scene.circle("hxc_{r}_{c}", [cx, cy], 0.22, stroke: "#FFE4E6", fillGradient: ["#FFFFFF", "#F43F5E"])
        else:
            stH = if canExp: "#34D399" else: "#334155"
            fg1 = if canExp: "#064E3B" else: "#1E293B"
            scene.polygon("hx_{r}_{c}", pts, stroke: stH, fillGradient: [fg1, "#0F172A"], strokeWidth: if canExp: 2.3 else: 1.2, glow: canExp, dropShadow: true, closed: true)
            if canExp:
                scene.circle("hxh_{r}_{c}", [cx, cy], 0.16 + pulse * 0.05, stroke: "#6EE7B7", fillGradient: ["#A7F3D066", "#10B98122"], glow: true)
        c = c + 1
    r = r + 1

scene.label("hx_msg", [0.0, -4.15], msg, color: "#A7F3D0", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if gameOver:
    winH = pCells >= aiCells
    scene.rect("hw_b", 0.0, 0.0, 8.4, 2.2, radius: 0.3, fillGradient: [if winH: "#064E3BEE" else: "#4C0519EE", "#0F172AEE"], stroke: if winH: "#FDE047" else: "#FB7185", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("hw_t1", [0.0, 0.35], if winH: "🏆 انتصار الزمرد ({pCells} - {aiCells})!" else: "🤖 سيطر الذكاء الاصطناعي ({aiCells} - {pCells})", color: if winH: "#FDE047" else: "#FDA4AF", fontSize: 16.0, bold: true, align: "center")
    scene.label("hw_t2", [0.0, -0.42], "اضغط على الشاشة لفتح المرحلة التالية", color: "#E2E8F0", fontSize: 13.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#34D399")
scene.readout("أرضك ⬡", pCells, color: "#6EE7B7")
scene.readout("الخصم ⬡", aiCells, color: "#FB7185")
scene.render()
''',
      },
    );

// ============================================================================
// 10. GOLDEN NIM STONES (5 Strategic Multi-Pile Formations vs Optimal XOR AI)
// ============================================================================

QudsWorkspace buildNimGoldenStonesWorkspace() => QudsWorkspace(
      name: 'game_nim_golden_stones',
      packageName: 'game_nim_golden_stones',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_nim_golden_stones",
  "title": "تحدي الحجارة الذهبية",
  "maxTake": 3,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

nimStageTitle(st: int) -> String:
    if st == 1:
        return "المرحلة 1 · الأهرامات الثلاثة"
    if st == 2:
        return "المرحلة 2 · الميزان الذهبي"
    if st == 3:
        return "المرحلة 3 · أعمدة الصحراء الأربع"
    if st == 4:
        return "المرحلة 4 · خزينة الحكماء"
    return "المرحلة 5 · التحدي الملكي الخماسي"

initPiles(st: int) -> List:
    # Every initial formation has non-zero Grundy XOR (pile % 4) so first player can win!
    if st == 1:
        return [3, 5, 3]
    if st == 2:
        return [6, 5, 4]
    if st == 3:
        return [5, 6, 7, 2]
    if st == 4:
        return [7, 6, 5, 3]
    return [6, 7, 5, 4, 3]

xor4(a: int, b: int) -> int:
    # Exact bitwise XOR for 2-bit Grundy values 0..3
    b0 = ((a % 2) + (b % 2)) % 2
    b1 = (((a ~/ 2) % 2) + ((b ~/ 2) % 2)) % 2
    return b0 + b1 * 2

totalStones(piles: List) -> int:
    var s = 0
    var i = 0
    while i < piles.length:
        s = s + piles[i]
        i = i + 1
    return s

nimGrundyXor(piles: List) -> int:
    var x = 0
    var i = 0
    while i < piles.length:
        x = xor4(x, piles[i] % 4)
        i = i + 1
    return x

optimalAiTake(piles: List) -> List:
    # Bounded Nim (take 1..3): Grundy value of pile n is (n % 4).
    # Returns [pileIdx, takeCount]
    gAll = nimGrundyXor(piles)
    var i = 0
    while i < piles.length:
        cnt = piles[i]
        var t = 1
        while t <= 3:
            if cnt >= t:
                newG = xor4(xor4(gAll, cnt % 4), (cnt - t) % 4)
                if newG == 0:
                    return [i, t]
            t = t + 1
        i = i + 1
    # Fallback when already in zero-XOR losing state: take 1 from largest pile
    var bestP = 0
    var bestC = -1
    var k = 0
    while k < piles.length:
        if piles[k] > bestC:
            bestC = piles[k]
            bestP = k
        k = k + 1
    return [bestP, 1]

clk = viz.animate(fps: 30)
ptr = viz.pointer()
nextClicks = viz.button("nim_next", label: "⏭️ المرحلة التالية")
resetClicks = viz.button("nim_reset", label: "🔄 إعادة الحجارة")

var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var piles = viz.state("piles", initPiles(1))
var takeAmt = viz.state("takeAmt", 1)
var outcome = viz.state("outcome", 0)
var wins = viz.state("wins", 0)
var msg = viz.state("msg", "اختر عدد الحجارة (1..3) بالأسفل ثم اضغط كومة — من يأخذ الحجر الأخير يفوز!")

if resetClicks > lastReset:
    lastReset = resetClicks
    piles = initPiles(stage)
    outcome = 0
    msg = "إعادة {nimStageTitle(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    piles = initPiles(stage)
    outcome = 0
    msg = "تحدي جديد: {nimStageTitle(stage)}"
    audio.sfx("levelup", volume: 0.8)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if outcome != 0:
        stage = if stage >= 5: 1 else: stage + 1
        piles = initPiles(stage)
        outcome = 0
        msg = "انطلاق {nimStageTitle(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        # Bottom take-amount buttons (y in [-4.5, -2.9])
        if ty <= -2.7 and ty >= -4.7:
            if tx >= -3.8 and tx <= -1.3:
                takeAmt = 1
                msg = "الكمية المختارة: أخذ 1 حجر ذهبي"
                audio.sfx("click", volume: 0.5)
            else if tx >= -1.2 and tx <= 1.2:
                takeAmt = 2
                msg = "الكمية المختارة: أخذ 2 حجرين ذهبيين"
                audio.sfx("click", volume: 0.5)
            else if tx >= 1.3 and tx <= 3.8:
                takeAmt = 3
                msg = "الكمية المختارة: أخذ 3 أحجار ذهبية"
                audio.sfx("click", volume: 0.5)
        else if ty > -2.6 and ty <= 4.6:
            # Find tapped pile column
            nP = piles.length
            spanW = 9.2
            colW = spanW / nP
            pIdx = ((tx + spanW * 0.5) / colW).floor()
            if pIdx >= 0 and pIdx < nP:
                if piles[pIdx] > 0:
                    actualTake = if takeAmt > piles[pIdx]: piles[pIdx] else: takeAmt
                    piles[pIdx] = piles[pIdx] - actualTake
                    audio.sfx("coin", volume: 0.7)
                    if totalStones(piles) == 0:
                        outcome = 1
                        wins = wins + 1
                        msg = "🏆 أنت الفائز! أخذت آخر حجر ذهبي بذكاء خالص!"
                        audio.sfx("levelup", volume: 0.9)
                    else:
                        aiMove = optimalAiTake(piles)
                        ap = aiMove[0]
                        at = aiMove[1]
                        piles[ap] = piles[ap] - at
                        if totalStones(piles) == 0:
                            outcome = 2
                            msg = "🤖 أخذ ذكاء XOR الحجر الأخير ({at} من الكومة {ap + 1})!"
                            audio.sfx("crash", volume: 0.75)
                        else:
                            msg = "أخذت {actualTake} من كومة {pIdx + 1} · وأخذ AI {at} من كومة {ap + 1}"
                else:
                    msg = "هذه الكومة فارغة — اختر كومة أخرى!"
                    audio.sfx("crash", volume: 0.45)

rem = totalStones(piles)
gVal = nimGrundyXor(piles)

viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("piles", piles)
viz.setState("takeAmt", takeAmt)
viz.setState("outcome", outcome)
viz.setState("wins", wins)
viz.setState("msg", msg)

scene = viz.scene(title: "🪙 تحدي الحجارة الذهبية — {nimStageTitle(stage)}", grid: false, axes: false, bounds: [-5.5, 5.5, -5.5, 5.2], touch: true)
scene.rect("bg", 0.0, -0.15, 10.9, 10.6, radius: 0.25, fillGradient: ["#0D0A1E", "#1C142B", "#090714"], stroke: "#78350F")

# Render piles of glowing 3D golden stones
nP = piles.length
spanW = 9.2
colW = spanW / nP
pulse = 0.5 + 0.5 * math.sin(clk.time * 5.0)

var p = 0
while p < nP:
    px = -spanW * 0.5 + (p + 0.5) * colW
    cnt = piles[p]
    hasSt = cnt > 0
    # Touch column backdrop + golden pedestal
    scene.rect("col_{p}", px, 1.0, colW - 0.25, 6.2, radius: 0.24, fillGradient: [if hasSt: "#1E1B4B66" else: "#0F172A33", "#09071433"], stroke: if hasSt: "#F59E0B66" else: "#33415533", strokeWidth: 1.5)
    scene.rect("ped_{p}", px, -1.75, colW - 0.35, 0.55, radius: 0.16, fillGradient: ["#FDE047", "#B45309", "#451A03"], stroke: "#FEF08A", glow: hasSt, dropShadow: true)
    scene.label("pcnt_{p}", [px, -1.75], "كومة {p + 1} · ({cnt})", color: "#0F172A", fontSize: 11.5, bold: true, align: "center")
    # Stacked glowing golden stones
    var s = 0
    while s < cnt:
        sy = -1.05 + s * 0.68
        willTake = s >= cnt - takeAmt
        sGrad = if willTake: ["#FFFFFF", "#FEF08A", "#F59E0B"] else: ["#FEF9C3", "#F59E0B", "#92400E"]
        scene.circle("st_{p}_{s}", [px, sy], 0.31 + (if willTake: pulse * 0.025 else: 0.0), stroke: if willTake: "#FFFFFF" else: "#FDE047", fillGradient: sGrad, glow: willTake, dropShadow: true)
        s = s + 1
    p = p + 1

# Take amount selector buttons (1, 2, 3)
var tBtn = 1
while tBtn <= 3:
    bx = (tBtn - 2) * 2.55
    by = -3.7
    selT = takeAmt == tBtn
    scene.rect("tb_{tBtn}", bx, by, 2.25, 1.25, radius: 0.24, fillGradient: [if selT: "#D97706" else: "#1E293B", if selT: "#78350F" else: "#0F172A"], stroke: if selT: "#FEF08A" else: "#475569", strokeWidth: if selT: 2.6 else: 1.3, glow: selT, dropShadow: true)
    scene.label("tbl_{tBtn}", [bx, by], "أخذ {tBtn}", color: if selT: "#FFFFFF" else: "#CBD5E1", fontSize: 15.0, bold: true, align: "center")
    tBtn = tBtn + 1

scene.label("nm_msg", [0.0, -4.95], msg, color: "#FDE68A", fontSize: 12.0, bold: true, align: "center", bg: "#0F172ACC")

if outcome != 0:
    winN = outcome == 1
    scene.rect("nw_bg", 0.0, 1.0, 8.6, 2.3, radius: 0.3, fillGradient: [if winN: "#064E3BEE" else: "#4C0519EE", "#0F172AEE"], stroke: if winN: "#FDE047" else: "#FB7185", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("nw_1", [0.0, 1.38], if winN: "🏆 تغلّبت على ذكاء XOR الأسطوري!" else: "🤖 تفوق ذكاء XOR — اضغط لجولة جديدة", color: if winN: "#FDE047" else: "#FDA4AF", fontSize: 16.0, bold: true, align: "center")
    scene.label("nw_2", [0.0, 0.55], "اضغط على اللوحة لفتح المرحلة التالية", color: "#E2E8F0", fontSize: 13.0, bold: true, align: "center")

scene.readout("المرحلة", "{stage}/5", color: "#FBBF24")
scene.readout("الأحجار المتبقية", rem, color: "#FDE047")
scene.readout("الأخذ المختار", takeAmt, color: "#38BDF8")
scene.readout("قيمة XOR", gVal, color: "#C084FC")
scene.render()
''',
      },
    );

// ============================================================================
// 11. BATTLESHIP SONAR RADAR (5 Seas on 6x6 Sweeping Sonar Radar Grid)
// ============================================================================

QudsWorkspace buildBattleshipRadarWorkspace() => QudsWorkspace(
      name: 'game_battleship_radar',
      packageName: 'game_battleship_radar',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "id": "game_battleship_radar",
  "title": "معركة السفن بالرادار",
  "gridSize": 6,
  "stages": 5
}
''',
        'main.quds': r'''use quds:viz as viz
use quds:audio as audio
use quds:math as math

# Hidden ship IDs: 0=water, 1=Destroyer(2), 2=Submarine(3), 3=Cruiser(3), 4=Battleship(4)
# Shot states: 0=unknown, 1=miss, 2=hit

seaTitle(st: int) -> String:
    if st == 1:
        return "البحر 1 · مضيق الفجر"
    if st == 2:
        return "البحر 2 · خليج المرجان"
    if st == 3:
        return "البحر 3 · مثلث العواصف"
    if st == 4:
        return "البحر 4 · خندق السونار العميق"
    return "البحر 5 · أسطول الأدميرال الأعظم"

fleetMap(st: int) -> List:
    if st == 1:
        # 3 ships = 8 cells total
        return [
            0, 1, 1, 0, 0, 0,
            0, 0, 0, 0, 2, 0,
            0, 0, 0, 0, 2, 0,
            3, 3, 3, 0, 2, 0,
            0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0
        ]
    if st == 2:
        # 3 ships = 9 cells total
        return [
            2, 2, 2, 0, 0, 0,
            0, 0, 0, 0, 0, 1,
            0, 0, 3, 0, 0, 1,
            0, 0, 3, 0, 0, 0,
            0, 0, 3, 0, 0, 0,
            0, 4, 0, 0, 0, 0
        ]
    if st == 3:
        # 4 ships = 10 cells total
        return [
            0, 0, 0, 1, 1, 0,
            2, 0, 0, 0, 0, 0,
            2, 0, 3, 3, 3, 0,
            2, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 4, 0,
            0, 0, 0, 0, 4, 0
        ]
    if st == 4:
        # 4 ships = 11 cells total
        return [
            4, 4, 4, 4, 0, 0,
            0, 0, 0, 0, 0, 1,
            0, 2, 0, 0, 0, 1,
            0, 2, 0, 3, 3, 0,
            0, 2, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0
        ]
    # Stage 5: 4 ships = 12 cells total
    return [
        0, 2, 2, 2, 0, 0,
        0, 0, 0, 0, 0, 4,
        1, 1, 0, 0, 0, 4,
        0, 0, 0, 3, 0, 4,
        0, 0, 0, 3, 0, 4,
        0, 0, 0, 3, 0, 0
    ]

initShots() -> List:
    var s = []
    var i = 0
    while i < 36:
        s.add(0)
        i = i + 1
    return s

ammoForSea(st: int) -> int:
    return 25 - st

isShipSunk(fleet: List, shots: List, shipId: int) -> bool:
    if shipId == 0:
        return false
    var found = false
    var i = 0
    while i < 36:
        if fleet[i] == shipId:
            found = true
            if shots[i] != 2:
                return false
        i = i + 1
    return found

clk = viz.animate(fps: 30)
ptr = viz.pointer()
pingClicks = viz.button("bs_ping", label: "📡 نبضة سونار (كشف)")
nextClicks = viz.button("bs_next", label: "⏭️ البحر التالي")
resetClicks = viz.button("bs_reset", label: "🔄 إعادة المعركة")

var lastPing = viz.state("lastPing", 0)
var lastNext = viz.state("lastNext", 0)
var lastReset = viz.state("lastReset", 0)
var lastTaps = viz.state("lastTaps", 0)
var stage = viz.state("stage", 1)
var shots = viz.state("shots", initShots())
var ammo = viz.state("ammo", ammoForSea(1))
var pingsLeft = viz.state("pingsLeft", 2)
var pingTarget = viz.state("pingTarget", -1)
var score = viz.state("score", 0)
var status = viz.state("status", 0)
var msg = viz.state("msg", "اضغط إحداثيات الرادار لإطلاق طوربيد وإغراق جميع سفن العدو!")

if resetClicks > lastReset:
    lastReset = resetClicks
    shots = initShots()
    ammo = ammoForSea(stage)
    pingsLeft = 2
    pingTarget = -1
    status = 0
    msg = "إعادة الانتشار في {seaTitle(stage)}"
    audio.sfx("click", volume: 0.6)

if nextClicks > lastNext:
    lastNext = nextClicks
    stage = if stage >= 5: 1 else: stage + 1
    shots = initShots()
    ammo = ammoForSea(stage)
    pingsLeft = 2
    pingTarget = -1
    status = 0
    msg = "إبحار إلى {seaTitle(stage)}"
    audio.sfx("levelup", volume: 0.8)

fleet = fleetMap(stage)

if pingClicks > lastPing and status == 0:
    lastPing = pingClicks
    if pingsLeft > 0:
        var foundT = -1
        var pi = 0
        while pi < 36:
            if fleet[pi] > 0 and shots[pi] == 0:
                foundT = pi
                break
            pi = pi + 1
        if foundT >= 0:
            pingsLeft = pingsLeft - 1
            pingTarget = foundT
            msg = "📡 التقط السونار إشارة سفينة معادية باللون الذهبي!"
            audio.sfx("laser", volume: 0.7)
    else:
        msg = "نفدت نبضات السونار في هذا البحر!"
        audio.sfx("crash", volume: 0.45)

if ptr.taps > lastTaps:
    lastTaps = ptr.taps
    if status != 0:
        stage = if stage >= 5: 1 else: stage + 1
        shots = initShots()
        ammo = ammoForSea(stage)
        pingsLeft = 2
        pingTarget = -1
        status = 0
        msg = "مهمة جديدة: {seaTitle(stage)}"
        audio.sfx("levelup", volume: 0.85)
    else:
        tx = ptr.tapX
        ty = ptr.tapY
        if tx >= -4.2 and tx <= 4.2 and ty >= -4.2 and ty <= 4.2:
            gc = ((tx + 4.2) / 1.4).floor()
            gr = ((4.2 - ty) / 1.4).floor()
            if gr >= 0 and gr < 6 and gc >= 0 and gc < 6:
                idx = gr * 6 + gc
                if shots[idx] == 0 and ammo > 0:
                    ammo = ammo - 1
                    if idx == pingTarget:
                        pingTarget = -1
                    sid = fleet[idx]
                    if sid > 0:
                        shots[idx] = 2
                        score = score + 50
                        if isShipSunk(fleet, shots, sid):
                            score = score + 100
                            msg = "🔥 إصابة قاضية! أغرقت سفينة معادية بالكامل (+150)!"
                            audio.sfx("levelup", volume: 0.85)
                        else:
                            msg = "💥 إصابة مباشرة! استمر في القصف المجاور!"
                            audio.sfx("explosion", volume: 0.8)
                    else:
                        shots[idx] = 1
                        msg = "🌊 طرطشة ماء — لا توجد سفينة في هذه الإحداثية"
                        audio.sfx("click", volume: 0.5)

fleetNow = fleetMap(stage)
var totalShipCells = 0
var hitShipCells = 0
var ci = 0
while ci < 36:
    if fleetNow[ci] > 0:
        totalShipCells = totalShipCells + 1
        if shots[ci] == 2:
            hitShipCells = hitShipCells + 1
    ci = ci + 1

if status == 0:
    if hitShipCells == totalShipCells:
        status = 1
        msg = "🏆 تم تطهير {seaTitle(stage)} وإغراق الأسطول بالكامل!"
        audio.sfx("levelup", volume: 0.9)
    else if ammo <= 0:
        status = 2
        msg = "⚓ نفدت الطوربيدات — اضغط لإعادة المعركة"
        audio.sfx("crash", volume: 0.8)

viz.setState("lastPing", lastPing)
viz.setState("lastNext", lastNext)
viz.setState("lastReset", lastReset)
viz.setState("lastTaps", lastTaps)
viz.setState("stage", stage)
viz.setState("shots", shots)
viz.setState("ammo", ammo)
viz.setState("pingsLeft", pingsLeft)
viz.setState("pingTarget", pingTarget)
viz.setState("score", score)
viz.setState("status", status)
viz.setState("msg", msg)

scene = viz.scene(title: "🚢 معركة السفن بالرادار — {seaTitle(stage)}", grid: false, axes: false, bounds: [-5.4, 5.4, -5.5, 5.5], touch: true)
scene.rect("bg", 0.0, 0.0, 10.7, 10.9, radius: 0.25, fillGradient: ["#020F12", "#042026", "#020A0E"], stroke: "#0F766E")
scene.rect("radar_fr", 0.0, 0.0, 8.85, 8.85, radius: 0.3, fillGradient: ["#042F2E", "#02181B"], stroke: "#10B981", strokeWidth: 2.4, glow: true, dropShadow: true)

# Sweeping concentric sonar rings & live green radar beam
scene.circle("sr1", [0.0, 0.0], 1.5, stroke: "#10B98133", strokeWidth: 1.2)
scene.circle("sr2", [0.0, 0.0], 3.0, stroke: "#10B98133", strokeWidth: 1.2)
scene.circle("sr3", [0.0, 0.0], 4.2, stroke: "#10B98144", strokeWidth: 1.4)
ang = clk.time * 1.65
rx = math.cos(ang) * 4.25
ry = math.sin(ang) * 4.25
scene.curve("sweep", [[0.0, 0.0], [rx, ry]], gradient: ["#A7F3D0", "#10B981", "#04785700"], strokeWidth: 3.5, glow: true)

colsLbl = ["A", "B", "C", "D", "E", "F"]
var cl = 0
while cl < 6:
    cxL = -4.2 + (cl + 0.5) * 1.4
    cyL = 4.2 - (cl + 0.5) * 1.4
    scene.label("cl_{cl}", [cxL, 4.65], colsLbl[cl], color: "#6EE7B7", fontSize: 11.5, bold: true, align: "center")
    scene.label("rl_{cl}", [-4.65, cyL], "{cl + 1}", color: "#6EE7B7", fontSize: 11.5, bold: true, align: "center")
    cl = cl + 1

pulse = 0.5 + 0.5 * math.sin(clk.time * 7.0)
var r = 0
while r < 6:
    var c = 0
    while c < 6:
        cx = -4.2 + (c + 0.5) * 1.4
        cy = 4.2 - (r + 0.5) * 1.4
        idx = r * 6 + c
        sh = shots[idx]
        sid = fleetNow[idx]
        sunk = sid > 0 and isShipSunk(fleetNow, shots, sid)
        isPing = idx == pingTarget
        c1 = if sunk: "#450A0A" else: (if sh == 2: "#7F1D1D" else: (if sh == 1: "#0C4A6E" else: "#06353A"))
        c2 = if sunk: "#260505" else: (if sh == 2: "#450A0A" else: (if sh == 1: "#082F49" else: "#031C22"))
        stC = if isPing: "#FDE047" else: (if sunk: "#F59E0B" else: (if sh == 2: "#FB7185" else: "#10B98166"))
        scene.rect("g_{r}_{c}", cx, cy, 1.30, 1.30, radius: 0.14, fillGradient: [c1, c2], stroke: stC, strokeWidth: if isPing or sh == 2: 2.4 else: 1.1, glow: isPing or sh == 2)
        if sh == 1:
            # Water splash miss
            scene.circle("ms_{r}_{c}", [cx, cy], 0.28, stroke: "#38BDF8", fillGradient: ["#E0F2FE44", "#0284C722"])
            scene.circle("ms2_{r}_{c}", [cx, cy], 0.10, stroke: "#7DD3FC", fillGradient: ["#FFFFFF", "#38BDF8"])
        else if sh == 2:
            # Flaming torpedo hit
            scene.circle("ht_{r}_{c}", [cx, cy], 0.42 + pulse * 0.04, stroke: "#FDE047", fillGradient: ["#FFFFFF", "#FDE047", "#DC2626"], glow: true, dropShadow: true)
            scene.label("htl_{r}_{c}", [cx, cy], if sunk: "✕" else: "🔥", color: "#0F172A", fontSize: 14.0, bold: true, align: "center")
        else if isPing:
            scene.circle("pg_{r}_{c}", [cx, cy], 0.36 + pulse * 0.08, stroke: "#FDE047", strokeWidth: 2.5, glow: true)
            scene.label("pgl_{r}_{c}", [cx, cy], "◎", color: "#FEF08A", fontSize: 16.0, bold: true, align: "center")
        c = c + 1
    r = r + 1

scene.label("bs_msg", [0.0, -4.92], msg, color: "#6EE7B7", fontSize: 12.0, bold: true, align: "center", bg: "#02181BCC")

if status != 0:
    winB = status == 1
    scene.rect("bw_bg", 0.0, 0.0, 8.4, 2.3, radius: 0.3, fillGradient: [if winB: "#064E3BEE" else: "#4C0519EE", "#0F172AEE"], stroke: if winB: "#FDE047" else: "#FB7185", strokeWidth: 3.0, glow: true, dropShadow: true)
    scene.label("bw_1", [0.0, 0.35], if winB: "🏆 نصر بحري ساحق! أغرقت الأسطول ({score})" else: "⚓ نفدت الطوربيدات — اضغط لإعادة المعركة", color: if winB: "#FDE047" else: "#FDA4AF", fontSize: 16.0, bold: true, align: "center")
    scene.label("bw_2", [0.0, -0.45], "اضغط على شاشة الرادار للمتابعة", color: "#E2E8F0", fontSize: 13.0, bold: true, align: "center")

scene.readout("البحر", "{stage}/5", color: "#10B981")
scene.readout("الإصابات", "{hitShipCells}/{totalShipCells}", color: "#FB7185")
scene.readout("الطوربيدات", ammo, color: if ammo <= 5: "#FB7185" else: "#38BDF8")
scene.readout("السونار", pingsLeft, color: "#FDE047")
scene.render()
''',
      },
    );

/// Exported list of all 11 high-craft Puzzle & Board Strategy Games for Quds Studio's Games Hub.
final List<StudioProjectTemplate> puzzleAndBoardGamePackTemplates = [
  // ---- Puzzles & Logic (5 games) ----
  StudioProjectTemplate(
    id: 'game_mini_sudoku_6x6',
    nameAr: '💎 سودوكو الكريستال 6×6',
    nameEn: 'Crystal Mini-Sudoku 6x6',
    subtitleAr:
        '5 ألغاز 6×6 متدرجة · لوحة أرقام لمسية · تنبيه تعارض فوري وتلميحات ذكية',
    subtitleEn:
        '5 handcrafted 6x6 puzzles · touch number pad · live conflict glow & hints',
    icon: Icons.grid_on_rounded,
    accentColor: const Color(0xFF38BDF8),
    builder: buildMiniSudoku6x6Workspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.puzzlesLogic,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_pipe_flow_connect',
    nameAr: '💧 توصيل الأنابيب المضيئة',
    nameEn: 'Luminous Pipe Flow Connect',
    subtitleAr:
        '5 مراحل 5×5 · تدوير أنابيب لمسي · تدفق طاقة BFS مضيء من الينبوع إلى القلعة',
    subtitleEn:
        '5 stages on 5x5 grid · tap to rotate pipes · glowing BFS energy flow',
    icon: Icons.water_drop_rounded,
    accentColor: const Color(0xFF06B6D4),
    builder: buildPipeFlowConnectWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.puzzlesLogic,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_color_match_blast',
    nameAr: '✨ انفجار الجواهر الثلاثي',
    nameEn: 'Crystal Gem Match-3 Blast',
    subtitleAr:
        '5 مراحل أهداف نقاط · جواهر ثلاثية الأبعاد · تبديل وشلالات كومبو متتالية',
    subtitleEn:
        '5 target-score stages · 3D radial crystal gems · swaps, cascades & combos',
    icon: Icons.diamond_rounded,
    accentColor: const Color(0xFFC084FC),
    builder: buildColorMatchBlastWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.puzzlesLogic,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_tower_of_hanoi_pro',
    nameAr: '🏛️ أبراج هانوي الذهبية',
    nameEn: 'Golden Tower of Hanoi Pro',
    subtitleAr:
        '5 مراحل من 3 إلى 7 أقراص لامعة · أعمدة ذهبية · عداد الحركات المثلى',
    subtitleEn:
        '5 stages (3..7 glossy discs) · golden rods · legal-move & optimal tracker',
    icon: Icons.stacked_bar_chart_rounded,
    accentColor: const Color(0xFFF59E0B),
    builder: buildTowerOfHanoiProWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.puzzlesLogic,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_sokoban_vault',
    nameAr: '📦 حارس المخازن السحرية',
    nameEn: 'Sokoban Crystal Vault',
    subtitleAr:
        '5 مخازن ألغاز محبوكة · دفع صناديق الكريستال للألواح الذهبية بالأسهم أو اللمس',
    subtitleEn:
        '5 dungeon crate-pushing puzzles · tap around hero or D-pad · pressure plates',
    icon: Icons.inventory_2_rounded,
    accentColor: const Color(0xFF10B981),
    builder: buildSokobanVaultWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.puzzlesLogic,
    stagesCount: 5,
  ),
  // ---- Board & Strategy (6 games) ----
  StudioProjectTemplate(
    id: 'game_reversi_othello_ai',
    nameAr: '🟢 أوثيلو الاستراتيجية 6×6',
    nameEn: 'Strategic Reversi / Othello 6x6',
    subtitleAr:
        '5 حلبات 6×6 · أقراص زمرد وذهب 3D · قلب في 8 اتجاهات ضد ذكاء الزوايا',
    subtitleEn:
        '5 arenas on 6x6 board · 3D emerald/gold discs · 8-dir flips vs corner AI',
    icon: Icons.contrast_rounded,
    accentColor: const Color(0xFF34D399),
    builder: buildReversiOthelloAiWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.boardStrategy,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_checkers_arena_ai',
    nameAr: '👑 الداما الملكية 6×6',
    nameEn: 'Royal Checkers 6x6 AI',
    subtitleAr:
        '5 ساحات قتال · حركة قطرية وقفزات أسر · تتويج ملوك بهالة ذهبية ضد AI',
    subtitleEn:
        '5 battle arenas · diagonal capture jumps · golden King crowning vs AI',
    icon: Icons.workspace_premium_rounded,
    accentColor: const Color(0xFFF97316),
    builder: buildCheckersArenaAiWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.boardStrategy,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_chess_tactics_mate',
    nameAr: '♟️ ألغاز الشطرنج: كش ملك',
    nameEn: 'Chess Tactics: Checkmate',
    subtitleAr:
        '5 ألغاز كش ملك تكتيكية في نقلة أو نقلتين · رموز ملكية بارزة وتلميح تكتيكي',
    subtitleEn:
        '5 handcrafted mate-in-1/2 puzzles · beveled royal board · tactical hints',
    icon: Icons.emoji_events_rounded,
    accentColor: const Color(0xFFFBBF24),
    builder: buildChessTacticsMateWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.boardStrategy,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_hex_territory_ai',
    nameAr: '⬡ احتلال الخلايا السداسية',
    nameEn: 'Hex Territory Conquest AI',
    subtitleAr:
        '5 ساحات سداسية · توسّع باللمس وحوّل خلايا العدو المجاورة ضد AI شرس',
    subtitleEn:
        '5 honeycomb arenas · expand emerald territory & convert enemy cells vs AI',
    icon: Icons.hexagon_rounded,
    accentColor: const Color(0xFF2DD4BF),
    builder: buildHexTerritoryAiWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.boardStrategy,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_nim_golden_stones',
    nameAr: '🪙 تحدي الحجارة الذهبية',
    nameEn: 'Golden Nim Stones (XOR AI)',
    subtitleAr:
        '5 تشكيلات أكوام ذهبية مضيئة · اسحب 1..3 أحجار ضد خوارزمية XOR المثالية',
    subtitleEn:
        '5 multi-pile golden stone formations · take 1..3 stones vs optimal XOR AI',
    icon: Icons.toll_rounded,
    accentColor: const Color(0xFFEAB308),
    builder: buildNimGoldenStonesWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.boardStrategy,
    stagesCount: 5,
  ),
  StudioProjectTemplate(
    id: 'game_battleship_radar',
    nameAr: '🚢 معركة السفن بالرادار',
    nameEn: 'Battleship Sonar Radar',
    subtitleAr:
        '5 بحار على رادار سونار 6×6 دوّار · إطلاق طوربيدات ونبضة كشف سونار',
    subtitleEn:
        '5 seas on 6x6 sweeping sonar radar · torpedoes, splashes, hits & sonar ping',
    icon: Icons.radar_rounded,
    accentColor: const Color(0xFF14B8A6),
    builder: buildBattleshipRadarWorkspace,
    section: WorkspaceSection.gamesHub,
    gameGenre: GameGenre.boardStrategy,
    stagesCount: 5,
  ),
];
