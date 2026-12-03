/// 100% Pure Interpreted Quds Animated Calculator (`Quds Calc Pro`):
/// - Zero Dart calculator logic — entire recursive-descent math parser/evaluator,
///   Standard ↔ Scientific keypad with `2nd` Shift & `DEG/RAD`, Memory (`MC/MR/M+/M-/ANS`),
///   interactive History drawer, live `f(x)` interactive Function Grapher with touch trace,
///   Unit & Programmer Base Converter (`DEC/HEX/BIN/OCT`), and 60fps spring-press tactile
///   animations run natively on the Quds Interpreter / Register Bytecode VM!
library;

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

QudsWorkspace buildQudsCalcProWorkspace() => QudsWorkspace(
      name: 'quds_calc_pro',
      packageName: 'quds_calc_pro',
      entryPoint: 'main.quds',
      files: {
        'assets/config.json': r'''{
  "app": "آلة قدس الحاسبة المتكاملة — Quds Calc Pro",
  "engine": "100% Pure Interpreted Quds (Register Bytecode VM)",
  "modes": ["Standard", "Scientific", "Graph f(x)", "Units & Bases"],
  "features": [
    "Recursive-descent expression parser with implicit multiplication",
    "60fps spring-press tactile animations & glowing LCD display",
    "DEG/RAD + 2nd Shift (sin/cos/tan, asin/acos/atan, sinh/cosh/tanh, ln/log, !, ^)",
    "Memory (MC/MR/M+/M-/ANS) + tappable History drawer",
    "Live interactive f(x) function grapher with touch trace & zoom",
    "Unit converter (Length, Mass, Temp, Speed, Area) + DEC/HEX/BIN/OCT bases"
  ]
}
''',
        'engine/parser.quds':
            r'''# Pure-Quds Recursive-Descent Mathematical Expression Parser & Evaluator
# Supports: + - * / ^ % ! unary +/-, nested (...), implicit multiplication,
# constants (pi, π, e, ans), variable x, DEG/RAD trig, inverse & hyperbolic trig,
# ln, log (base 10), sqrt (√), cbrt (∛), abs, exp, fact.
use dart:math as m

isDigitCode(c: int) -> bool:
    return c >= 48 and c <= 57

isAlphaCode(c: int) -> bool:
    return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95

# Token representation: [kind, text]
# kind: 0=num, 1=ident, 2=op, 3=lparen, 4=rparen, 5=eof
tokenizeExpr(raw: String) -> List:
    var toks = []
    var i = 0
    n = raw.length
    while i < n:
        ch = raw.substring(i, i + 1)
        code = raw.codeUnitAt(i)
        if ch == " " or ch == "\t":
            i = i + 1
        else if isDigitCode(code) or ch == ".":
            start = i
            var hasDot = false
            while i < n:
                c2 = raw.codeUnitAt(i)
                ch2 = raw.substring(i, i + 1)
                if isDigitCode(c2):
                    i = i + 1
                else if ch2 == "." and not hasDot:
                    hasDot = true
                    i = i + 1
                else:
                    break
            toks.add([0, raw.substring(start, i)])
        else if isAlphaCode(code):
            start = i
            while i < n and isAlphaCode(raw.codeUnitAt(i)):
                i = i + 1
            toks.add([1, raw.substring(start, i)])
        else if ch == "π":
            toks.add([1, "pi"])
            i = i + 1
        else if ch == "√":
            toks.add([1, "sqrt"])
            i = i + 1
        else if ch == "∛":
            toks.add([1, "cbrt"])
            i = i + 1
        else if ch == "×":
            toks.add([2, "*"])
            i = i + 1
        else if ch == "÷":
            toks.add([2, "/"])
            i = i + 1
        else if ch == "−":
            toks.add([2, "-"])
            i = i + 1
        else if ch == "+" or ch == "-" or ch == "*" or ch == "/" or ch == "^" or ch == "%" or ch == "!":
            toks.add([2, ch])
            i = i + 1
        else if ch == "(":
            toks.add([3, "("])
            i = i + 1
        else if ch == ")":
            toks.add([4, ")"])
            i = i + 1
        else:
            i = i + 1
    toks.add([5, ""])
    return toks

# State layout: st = [toks, pos, isDeg, xVal, ansVal, hasErr]
peekKind(st: List) -> int:
    toks = st[0]
    pos = st[1]
    t = toks[pos]
    return t[0]

peekText(st: List) -> String:
    toks = st[0]
    pos = st[1]
    t = toks[pos]
    return t[1]

advanceTok(st: List) -> List:
    toks = st[0]
    pos = st[1]
    t = toks[pos]
    if t[0] != 5:
        st[1] = pos + 1
    return t

calcFactorial(v: double) -> double:
    if v < 0.0 or v > 170.0:
        return 0.0 / 0.0
    n = v.round()
    if (v - n).abs() > 0.000001:
        return 0.0 / 0.0
    var acc = 1.0
    var i = 2
    while i <= n:
        acc = acc * i
        i = i + 1
    return acc

applyFunc(name: String, v: double, isDeg: bool, st: List) -> double:
    toRad = 3.141592653589793 / 180.0
    toDeg = 180.0 / 3.141592653589793
    if name == "sin":
        return m.sin(if isDeg: v * toRad else: v)
    if name == "cos":
        return m.cos(if isDeg: v * toRad else: v)
    if name == "tan":
        return m.tan(if isDeg: v * toRad else: v)
    if name == "asin":
        if v < -1.0 or v > 1.0:
            st[5] = true
            return 0.0
        r = m.asin(v)
        if isDeg:
            return r * toDeg
        return r
    if name == "acos":
        if v < -1.0 or v > 1.0:
            st[5] = true
            return 0.0
        r = m.acos(v)
        if isDeg:
            return r * toDeg
        return r
    if name == "atan":
        r = m.atan(v)
        if isDeg:
            return r * toDeg
        return r
    if name == "sinh":
        return (m.exp(v) - m.exp(-v)) * 0.5
    if name == "cosh":
        return (m.exp(v) + m.exp(-v)) * 0.5
    if name == "tanh":
        ep = m.exp(v)
        em = m.exp(-v)
        return (ep - em) / (ep + em)
    if name == "ln":
        if v <= 0.0:
            st[5] = true
            return 0.0
        return m.log(v)
    if name == "log":
        if v <= 0.0:
            st[5] = true
            return 0.0
        return m.log(v) / m.ln10
    if name == "sqrt":
        if v < 0.0:
            st[5] = true
            return 0.0
        return m.sqrt(v)
    if name == "cbrt":
        if v < 0.0:
            return -m.pow(-v, 1.0 / 3.0)
        return m.pow(v, 1.0 / 3.0)
    if name == "abs":
        return v.abs()
    if name == "exp":
        return m.exp(v)
    if name == "fact":
        r = calcFactorial(v)
        if r != r:
            st[5] = true
            return 0.0
        return r
    st[5] = true
    return 0.0

parsePrimary(st: List) -> double:
    k = peekKind(st)
    if k == 0:
        t = advanceTok(st)
        parsed = t[1] to? double
        if parsed == null:
            st[5] = true
            return 0.0
        return parsed
    if k == 1:
        t = advanceTok(st)
        name = t[1]
        if name == "pi" or name == "PI":
            return 3.141592653589793
        if name == "e" or name == "E":
            return 2.718281828459045
        if name == "x" or name == "X":
            return st[3]
        if name == "ans" or name == "ANS":
            return st[4]
        var arg = 0.0
        if peekKind(st) == 3:
            advanceTok(st)
            arg = parseAdd(st)
            if peekKind(st) == 4:
                advanceTok(st)
        else:
            arg = parseUnary(st)
        return applyFunc(name, arg, st[2], st)
    if k == 3:
        advanceTok(st)
        v = parseAdd(st)
        if peekKind(st) == 4:
            advanceTok(st)
        return v
    st[5] = true
    return 0.0

parsePostfix(st: List) -> double:
    var v = parsePrimary(st)
    while not st[5]:
        if peekKind(st) == 2 and peekText(st) == "!":
            advanceTok(st)
            r = calcFactorial(v)
            if r != r:
                st[5] = true
                return 0.0
            v = r
        else if peekKind(st) == 2 and peekText(st) == "%":
            advanceTok(st)
            v = v * 0.01
        else:
            break
    return v

parsePow(st: List) -> double:
    base = parsePostfix(st)
    if not st[5] and peekKind(st) == 2 and peekText(st) == "^":
        advanceTok(st)
        expVal = parseUnary(st)
        r = m.pow(base, expVal)
        if r != r:
            st[5] = true
            return 0.0
        return r
    return base

parseUnary(st: List) -> double:
    if peekKind(st) == 2 and peekText(st) == "-":
        advanceTok(st)
        return -parseUnary(st)
    if peekKind(st) == 2 and peekText(st) == "+":
        advanceTok(st)
        return parseUnary(st)
    return parsePow(st)

parseMul(st: List) -> double:
    var left = parseUnary(st)
    while not st[5]:
        k = peekKind(st)
        txt = peekText(st)
        if k == 2 and txt == "*":
            advanceTok(st)
            left = left * parseUnary(st)
        else if k == 2 and txt == "/":
            advanceTok(st)
            rhs = parseUnary(st)
            if rhs == 0.0:
                st[5] = true
                return 0.0
            left = left / rhs
        else if k == 3 or k == 1:
            # Implicit multiplication: 2(3+4), 2pi, 3sin(30), (2+1)(4)
            left = left * parseUnary(st)
        else:
            break
    return left

parseAdd(st: List) -> double:
    var left = parseMul(st)
    while not st[5]:
        if peekKind(st) == 2 and peekText(st) == "+":
            advanceTok(st)
            left = left + parseMul(st)
        else if peekKind(st) == 2 and peekText(st) == "-":
            advanceTok(st)
            left = left - parseMul(st)
        else:
            break
    return left

# Returns [ok: bool, value: double]
evalExpr(raw: String, isDeg: bool, xVal: double, ansVal: double) -> List:
    if raw.length == 0:
        return [true, 0.0]
    toks = tokenizeExpr(raw)
    if toks.length <= 1:
        return [true, 0.0]
    var st = [toks, 0, isDeg, xVal, ansVal, false]
    v = parseAdd(st)
    if st[5] or peekKind(st) != 5:
        return [false, 0.0]
    if v != v or v > 1e300 or v < -1e300:
        return [false, 0.0]
    return [true, v]

formatCalcNum(v: double) -> String:
    if v != v:
        return "خطأ"
    var clean = v
    if clean.abs() < 1e-12:
        clean = 0.0
    if clean.abs() >= 1e11 or (clean != 0.0 and clean.abs() < 1e-6):
        return clean.toStringAsFixed(4)
    rounded = clean.round()
    if (clean - rounded).abs() < 1e-9:
        return "{rounded}"
    raw = clean.toStringAsFixed(8)
    var end = raw.length
    while end > 1 and raw.substring(end - 1, end) == "0":
        end = end - 1
    if end > 1 and raw.substring(end - 1, end) == ".":
        end = end - 1
    return raw.substring(0, end)
''',
        'engine/converter.quds':
            r'''# Pure-Quds Unit & Programmer Number-Base Converter Engine

categoryName(cat: int) -> String:
    if cat == 0:
        return "طول"
    if cat == 1:
        return "كتلة"
    if cat == 2:
        return "حرارة"
    if cat == 3:
        return "سرعة"
    if cat == 4:
        return "مساحة"
    return "أنظمة"

unitCount(cat: int) -> int:
    if cat == 0:
        return 6
    if cat == 1:
        return 5
    if cat == 2:
        return 3
    if cat == 3:
        return 4
    if cat == 4:
        return 4
    return 4

unitLabel(cat: int, idx: int) -> String:
    if cat == 0:
        labels = ["متر (m)", "كم (km)", "سم (cm)", "قدم (ft)", "إنش (in)", "ميل (mi)"]
        return labels[idx % 6]
    if cat == 1:
        labels = ["كغ (kg)", "غرام (g)", "باوند (lb)", "أونصة (oz)", "طن (ton)"]
        return labels[idx % 5]
    if cat == 2:
        labels = ["مئوي (°C)", "فهرنهايت (°F)", "كلفن (K)"]
        return labels[idx % 3]
    if cat == 3:
        labels = ["م/ث (m/s)", "كم/س (km/h)", "ميل/س (mph)", "عقدة (kn)"]
        return labels[idx % 4]
    if cat == 4:
        labels = ["م² (m²)", "كم² (km²)", "قدم² (ft²)", "فدان (acre)"]
        return labels[idx % 4]
    labels = ["DEC (10)", "HEX (16)", "BIN (2)", "OCT (8)"]
    return labels[idx % 4]

unitFactorToBase(cat: int, idx: int) -> double:
    if cat == 0:
        f = [1.0, 1000.0, 0.01, 0.3048, 0.0254, 1609.344]
        return f[idx % 6]
    if cat == 1:
        f = [1.0, 0.001, 0.45359237, 0.02834952, 1000.0]
        return f[idx % 5]
    if cat == 3:
        f = [1.0, 0.27777778, 0.44704, 0.51444444]
        return f[idx % 4]
    if cat == 4:
        f = [1.0, 1000000.0, 0.09290304, 4046.8564]
        return f[idx % 4]
    return 1.0

convertUnit(cat: int, val: double, fromIdx: int, toIdx: int) -> double:
    if cat == 2:
        # Temperature: convert to Celsius first
        var cVal = val
        fi = fromIdx % 3
        ti = toIdx % 3
        if fi == 1:
            cVal = (val - 32.0) * 5.0 / 9.0
        else if fi == 2:
            cVal = val - 273.15
        if ti == 0:
            return cVal
        if ti == 1:
            return cVal * 9.0 / 5.0 + 32.0
        return cVal + 273.15
    base = val * unitFactorToBase(cat, fromIdx)
    return base / unitFactorToBase(cat, toIdx)

toBaseString(val: double, radix: int) -> String:
    var n = val.round()
    var neg = false
    if n < 0:
        neg = true
        n = -n
    if n == 0:
        return "0"
    digits = "0123456789ABCDEF"
    var out = ""
    var steps = 0
    while n > 0 and steps < 48:
        rem = n % radix
        out = "{digits.substring(rem, rem + 1)}{out}"
        n = n ~/ radix
        steps = steps + 1
    if neg:
        return "-{out}"
    return out
''',
        'main.quds':
            r'''# 🧮 Quds Calc Pro — 100% Pure Interpreted Quds Animated Calculator
# Powered by Quds Register Bytecode VM + Quds GPU 2D Engine (60fps)
use quds:viz as viz
use quds:audio as audio
use dart:math as m
use engine.parser as parser
use engine.converter as conv

clk = viz.animate(fps: 60)
ptr = viz.pointer()
var dt = clk.dt
if dt <= 0.0 or dt > 0.08:
    dt = 0.0167

# Persistent interactive calculator state (preserved across 60fps frames)
var tab = viz.state("tab", 0)              # 0=Standard, 1=Scientific, 2=Graph, 3=Converter
var expr = viz.state("expr", "")
var dispRes = viz.state("dispRes", "0")
var justEval = viz.state("justEval", false)
var isDeg = viz.state("isDeg", true)
var is2nd = viz.state("is2nd", false)
var memVal = viz.state("memVal", 0.0)
var ansVal = viz.state("ansVal", 0.0)
var showHist = viz.state("showHist", false)
var histItems = viz.state("histItems", [])
var histExprs = viz.state("histExprs", [])
var prevDown = viz.state("prevDown", false)

# 60fps micro-animation state
var animKey = viz.state("animKey", "")
var animKX = viz.state("animKX", 0.0)
var animKY = viz.state("animKY", 0.0)
var animT = viz.state("animT", 0.0)
var evalFlash = viz.state("evalFlash", 0.0)
var tabGlowX = viz.state("tabGlowX", -3.6)

# Graph f(x) state
var graphPreset = viz.state("graphPreset", 0)
var graphZoom = viz.state("graphZoom", 5.0)
var traceX = viz.state("traceX", 0.0)
var graphCustom = viz.state("graphCustom", "")

# Converter state
var convCat = viz.state("convCat", 0)
var convFrom = viz.state("convFrom", 0)
var convTo = viz.state("convTo", 1)
var convStr = viz.state("convStr", "100")

# Decay smooth animations every frame
if animT > 0.0:
    animT = animT - dt * 5.2
    if animT < 0.0:
        animT = 0.0
if evalFlash > 0.0:
    evalFlash = evalFlash - dt * 2.6
    if evalFlash < 0.0:
        evalFlash = 0.0

targetTabX = -3.6 + tab * 2.4
tabGlowX = tabGlowX + (targetTabX - tabGlowX) * 0.28

hitRect(px: double, py: double, cx: double, cy: double, w: double, h: double) -> bool:
    return (px - cx).abs() <= w * 0.5 and (py - cy).abs() <= h * 0.5

var isFreshTap = ptr.down and not prevDown
prevDown = ptr.down

# Trigger spring-press animation + pitch-tuned tactile click
var tappedAction = ""
var tappedX = 0.0
var tappedY = 0.0

# 1. Check Top 4 Mode Tabs (y = 7.75)
if isFreshTap and (ptr.y - 7.75).abs() <= 0.58:
    var ti = 0
    while ti < 4:
        tx = -3.6 + ti * 2.4
        if hitRect(ptr.x, ptr.y, tx, 7.75, 2.28, 1.0):
            tab = ti
            showHist = false
            animKey = "tab_{ti}"
            animKX = tx
            animKY = 7.75
            animT = 1.0
            audio.sfx("click", volume: 0.42, pitch: 1.25)
            isFreshTap = false
            break
        ti = ti + 1

# 2. Handle Standard (0) & Scientific (1) Mode Taps
if (tab == 0 or tab == 1) and isFreshTap:
    # Memory & Utility Ribbon (y = 2.62, 6 pills)
    memKeys = ["MC", "MR", "M+", "M-", "ANS", "HIST"]
    var mi = 0
    while mi < 6:
        mx = -4.0 + mi * 1.6
        if hitRect(ptr.x, ptr.y, mx, 2.62, 1.50, 0.78):
            tappedAction = memKeys[mi]
            tappedX = mx
            tappedY = 2.62
            isFreshTap = false
            break
        mi = mi + 1

    # History Overlay Tap (if open)
    if showHist and isFreshTap:
        if hitRect(ptr.x, ptr.y, 0.0, -7.6, 4.4, 0.95):
            showHist = false
            audio.sfx("click", volume: 0.35, pitch: 0.9)
            isFreshTap = false
        else:
            var hi = 0
            while hi < histItems.length and hi < 6:
                hy = 1.2 - hi * 1.25
                if hitRect(ptr.x, ptr.y, 0.0, hy, 8.8, 1.08):
                    expr = histExprs[hi]
                    resPair = parser.evalExpr(expr, isDeg, 0.0, ansVal)
                    if resPair[0]:
                        dispRes = parser.formatCalcNum(resPair[1])
                    justEval = false
                    showHist = false
                    audio.sfx("click", volume: 0.45, pitch: 1.3)
                    isFreshTap = false
                    break
                hi = hi + 1

    # Standard 4x5 Keypad hit-test
    if tab == 0 and not showHist and isFreshTap:
        stdRows = [
            ["C", "DEL", "%", "÷"],
            ["7", "8", "9", "×"],
            ["4", "5", "6", "−"],
            ["1", "2", "3", "+"],
            ["±", "0", ".", "="]
        ]
        var r = 0
        while r < 5 and isFreshTap:
            rowList = stdRows[r]
            cy = 1.10 - r * 2.02
            var c = 0
            while c < 4:
                cx = -3.52 + c * 2.35
                if hitRect(ptr.x, ptr.y, cx, cy, 2.16, 1.80):
                    tappedAction = rowList[c]
                    tappedX = cx
                    tappedY = cy
                    isFreshTap = false
                    break
                c = c + 1
            r = r + 1

    # Scientific 5x7 Keypad hit-test
    if tab == 1 and not showHist and isFreshTap:
        sciRows = if is2nd: [
            ["2nd", "DEG", "sinh", "cosh", "tanh"],
            ["asin", "acos", "atan", "exp", "∛"],
            ["x²", "x!", "1/x", "(", ")"],
            ["C", "DEL", "^", "%", "÷"],
            ["7", "8", "9", "π", "×"],
            ["4", "5", "6", "e", "−"],
            ["1", "2", "3", "x", "+"],
            ["±", "0", ".", "abs", "="]
        ] else: [
            ["2nd", "DEG", "sin", "cos", "tan"],
            ["ln", "log", "√", "x²", "^"],
            ["(", ")", "π", "e", "!"],
            ["C", "DEL", "%", "1/x", "÷"],
            ["7", "8", "9", "abs", "×"],
            ["4", "5", "6", "x", "−"],
            ["1", "2", "3", "ANS", "+"],
            ["±", "0", ".", "f(x)", "="]
        ]
        var r = 0
        while r < 8 and isFreshTap:
            rowList = sciRows[r]
            cy = 1.56 - r * 1.29
            var c = 0
            while c < 5:
                cx = -3.80 + c * 1.90
                if hitRect(ptr.x, ptr.y, cx, cy, 1.76, 1.14):
                    tappedAction = rowList[c]
                    tappedX = cx
                    tappedY = cy
                    isFreshTap = false
                    break
                c = c + 1
            r = r + 1

# Process calculator action in pure Quds!
if tappedAction != "":
    animKey = tappedAction
    animKX = tappedX
    animKY = tappedY
    animT = 1.0
    var pitch = 1.0
    var isSuccess = false

    if tappedAction == "HIST":
        showHist = not showHist
        pitch = 1.25
    else if tappedAction == "DEG":
        isDeg = not isDeg
        pitch = 1.32
    else if tappedAction == "2nd":
        is2nd = not is2nd
        pitch = 1.36
    else if tappedAction == "f(x)":
        if expr.length > 0:
            graphCustom = expr
            graphPreset = 6
        tab = 2
        pitch = 1.35
    else if tappedAction == "C":
        expr = ""
        dispRes = "0"
        justEval = false
        pitch = 0.78
    else if tappedAction == "DEL":
        if expr.length > 0:
            expr = expr.substring(0, expr.length - 1)
        if expr.length == 0:
            dispRes = "0"
        justEval = false
        pitch = 0.85
    else if tappedAction == "MC":
        memVal = 0.0
        pitch = 0.85
    else if tappedAction == "MR":
        ms = parser.formatCalcNum(memVal)
        if justEval:
            expr = ms
            justEval = false
        else:
            expr = "{expr}{ms}"
        pitch = 1.2
    else if tappedAction == "M+":
        ev = parser.evalExpr(if expr.length > 0: expr else: dispRes, isDeg, 0.0, ansVal)
        if ev[0]:
            memVal = memVal + ev[1]
        pitch = 1.28
    else if tappedAction == "M-":
        ev = parser.evalExpr(if expr.length > 0: expr else: dispRes, isDeg, 0.0, ansVal)
        if ev[0]:
            memVal = memVal - ev[1]
        pitch = 1.15
    else if tappedAction == "ANS":
        if justEval:
            expr = "ANS"
            justEval = false
        else:
            expr = "{expr}ANS"
        pitch = 1.15
    else if tappedAction == "±":
        if expr.length > 0:
            if expr.substring(0, 1) == "-":
                expr = expr.substring(1, expr.length)
            else:
                expr = "-({expr})"
        else:
            expr = "-"
        justEval = false
        pitch = 1.1
    else if tappedAction == "1/x":
        if expr.length > 0:
            expr = "1/({expr})"
        else:
            expr = "1/"
        justEval = false
        pitch = 1.2
    else if tappedAction == "x²":
        if expr.length > 0:
            expr = "({expr})^2"
        justEval = false
        pitch = 1.2
    else if tappedAction == "x!":
        if expr.length > 0:
            expr = "{expr}!"
        justEval = false
        pitch = 1.22
    else if tappedAction == "=":
        if expr.length > 0:
            ev = parser.evalExpr(expr, isDeg, 0.0, ansVal)
            if ev[0]:
                formatted = parser.formatCalcNum(ev[1])
                entry = "{expr} = {formatted}"
                var newHist = [entry]
                var newExprs = [expr]
                var hi = 0
                while hi < histItems.length and hi < 5:
                    newHist.add(histItems[hi])
                    newExprs.add(histExprs[hi])
                    hi = hi + 1
                histItems = newHist
                histExprs = newExprs
                ansVal = ev[1]
                dispRes = formatted
                expr = formatted
                justEval = true
                evalFlash = 1.0
                isSuccess = true
            else:
                dispRes = "خطأ في الصيغة"
                pitch = 0.65
    else:
        # Functions that append "(" automatically
        isFn = tappedAction == "sin" or tappedAction == "cos" or tappedAction == "tan" or tappedAction == "asin" or tappedAction == "acos" or tappedAction == "atan" or tappedAction == "sinh" or tappedAction == "cosh" or tappedAction == "tanh" or tappedAction == "ln" or tappedAction == "log" or tappedAction == "√" or tappedAction == "∛" or tappedAction == "abs" or tappedAction == "exp"
        isOp = tappedAction == "+" or tappedAction == "−" or tappedAction == "×" or tappedAction == "÷" or tappedAction == "^" or tappedAction == "%" or tappedAction == "!"
        if justEval and not isOp:
            expr = ""
        justEval = false
        if isFn:
            expr = "{expr}{tappedAction}("
            pitch = 1.28
        else:
            expr = "{expr}{tappedAction}"
            pitch = if isOp: 1.15 else: 1.0

    # Live preview evaluation as user types!
    if tappedAction != "=" and expr.length > 0:
        # Auto-close open parens for smooth live preview
        var openP = 0
        var ci = 0
        while ci < expr.length:
            ch = expr.substring(ci, ci + 1)
            if ch == "(":
                openP = openP + 1
            else if ch == ")":
                openP = openP - 1
            ci = ci + 1
        var previewExpr = expr
        while openP > 0:
            previewExpr = "{previewExpr})"
            openP = openP - 1
        pv = parser.evalExpr(previewExpr, isDeg, 0.0, ansVal)
        if pv[0]:
            dispRes = parser.formatCalcNum(pv[1])

    if isSuccess:
        audio.sfx("success", volume: 0.55)
    else:
        audio.sfx("click", volume: 0.38, pitch: pitch)

# 3. Handle Graph f(x) Tab (tab == 2) interactions
graphFormulas = ["sin(x)", "cos(2*x)", "x^2-2", "x^3-2*x", "exp(-x^2)*3", "sin(x*2)+cos(x)"]
if tab == 2:
    # Touch-to-trace live cursor on the plot area!
    if ptr.down and ptr.y >= -1.2 and ptr.y <= 5.4 and ptr.x >= -4.5 and ptr.x <= 4.5:
        traceX = (ptr.x / 4.4) * graphZoom
    if isFreshTap:
        # Preset formula chips (2 rows x 3 cols)
        var gi = 0
        while gi < 6:
            gx = -3.05 + (gi % 3) * 3.05
            gy = -3.45 - (gi ~/ 3) * 1.18
            if hitRect(ptr.x, ptr.y, gx, gy, 2.86, 0.96):
                graphPreset = gi
                animKey = "gp_{gi}"
                animKX = gx
                animKY = gy
                animT = 1.0
                audio.sfx("click", volume: 0.4, pitch: 1.25)
                break
            gi = gi + 1
        # Zoom controls & Custom formula button
        if hitRect(ptr.x, ptr.y, -3.1, -6.4, 2.7, 1.05):
            graphZoom = m.max(2.0, graphZoom - 1.5)
            audio.sfx("click", volume: 0.4, pitch: 1.3)
        else if hitRect(ptr.x, ptr.y, 0.0, -6.4, 2.7, 1.05):
            graphZoom = m.min(16.0, graphZoom + 1.5)
            audio.sfx("click", volume: 0.4, pitch: 0.95)
        else if hitRect(ptr.x, ptr.y, 3.1, -6.4, 2.7, 1.05):
            graphZoom = 5.0
            traceX = 0.0
            audio.sfx("click", volume: 0.4, pitch: 1.1)

# 4. Handle Converter Tab (tab == 3) interactions
if tab == 3 and isFreshTap:
    # 6 Category chips (y = 6.2)
    var ci = 0
    while ci < 6:
        cx = -4.0 + ci * 1.6
        if hitRect(ptr.x, ptr.y, cx, 6.25, 1.48, 0.88):
            convCat = ci
            convFrom = 0
            convTo = 1
            audio.sfx("click", volume: 0.4, pitch: 1.28)
            isFreshTap = false
            break
        ci = ci + 1
    # From / Swap / To buttons (y = 4.6)
    if isFreshTap and convCat < 5:
        if hitRect(ptr.x, ptr.y, -2.8, 4.65, 3.3, 1.15):
            convFrom = (convFrom + 1) % conv.unitCount(convCat)
            audio.sfx("click", volume: 0.4, pitch: 1.18)
            isFreshTap = false
        else if hitRect(ptr.x, ptr.y, 0.0, 4.65, 1.5, 1.15):
            tmp = convFrom
            convFrom = convTo
            convTo = tmp
            audio.sfx("click", volume: 0.45, pitch: 1.35)
            isFreshTap = false
        else if hitRect(ptr.x, ptr.y, 2.8, 4.65, 3.3, 1.15):
            convTo = (convTo + 1) % conv.unitCount(convCat)
            audio.sfx("click", volume: 0.4, pitch: 1.18)
            isFreshTap = false
    # Built-in Converter Numeric Keypad (4x4, y = -2.2..-7.8)
    if isFreshTap:
        cRows = [
            ["7", "8", "9", "C"],
            ["4", "5", "6", "DEL"],
            ["1", "2", "3", "±"],
            ["0", "00", ".", "ANS"]
        ]
        var r = 0
        while r < 4 and isFreshTap:
            rl = cRows[r]
            cy = -2.25 - r * 1.72
            var c = 0
            while c < 4:
                cx = -3.52 + c * 2.35
                if hitRect(ptr.x, ptr.y, cx, cy, 2.14, 1.52):
                    k = rl[c]
                    animKey = "cv_{k}"
                    animKX = cx
                    animKY = cy
                    animT = 1.0
                    if k == "C":
                        convStr = "0"
                    else if k == "DEL":
                        if convStr.length > 1:
                            convStr = convStr.substring(0, convStr.length - 1)
                        else:
                            convStr = "0"
                    else if k == "±":
                        if convStr.substring(0, 1) == "-":
                            convStr = convStr.substring(1, convStr.length)
                        else if convStr != "0":
                            convStr = "-{convStr}"
                    else if k == "ANS":
                        convStr = parser.formatCalcNum(ansVal)
                    else if k == ".":
                        if convStr.indexOf(".") < 0:
                            convStr = "{convStr}."
                    else:
                        if convStr == "0":
                            convStr = k
                        else if convStr.length < 12:
                            convStr = "{convStr}{k}"
                    audio.sfx("click", volume: 0.36, pitch: 1.08)
                    isFreshTap = false
                    break
                c = c + 1
            r = r + 1

# Persist all updated state cleanly
viz.setState("tab", tab)
viz.setState("expr", expr)
viz.setState("dispRes", dispRes)
viz.setState("justEval", justEval)
viz.setState("isDeg", isDeg)
viz.setState("is2nd", is2nd)
viz.setState("memVal", memVal)
viz.setState("ansVal", ansVal)
viz.setState("showHist", showHist)
viz.setState("histItems", histItems)
viz.setState("histExprs", histExprs)
viz.setState("prevDown", prevDown)
viz.setState("animKey", animKey)
viz.setState("animKX", animKX)
viz.setState("animKY", animKY)
viz.setState("animT", animT)
viz.setState("evalFlash", evalFlash)
viz.setState("tabGlowX", tabGlowX)
viz.setState("graphPreset", graphPreset)
viz.setState("graphZoom", graphZoom)
viz.setState("traceX", traceX)
viz.setState("graphCustom", graphCustom)
viz.setState("convCat", convCat)
viz.setState("convFrom", convFrom)
viz.setState("convTo", convTo)
viz.setState("convStr", convStr)

# ============================================================================
# GPU 2D RENDERER (100% Driven by Quds!)
# ============================================================================

scene = viz.scene(
    title: "🧮 آلة قدس الحاسبة (Quds Calc Pro — 100% Quds)",
    grid: false,
    axes: false,
    bounds: [-5.0, 5.0, -8.8, 8.8],
    touch: true
)

# Obsidian chassis backdrop
scene.rect("chassis", 0.0, 0.0, 9.95, 17.55, radius: 0.35, fillGradient: ["#070D19", "#0C1526", "#050912"], stroke: "#1E293B", strokeWidth: 1.6)

# Top Mode Switcher Bar + Animated Sliding Glow Pill!
scene.rect("tab_bar", 0.0, 7.75, 9.50, 1.16, radius: 0.28, fill: "#0F172A", stroke: "#1E293B", strokeWidth: 1.2)
scene.rect("tab_pill", tabGlowX, 7.75, 2.26, 0.96, radius: 0.24, fillGradient: ["#10B981", "#0EA5E9"], stroke: "#A7F3D0", strokeWidth: 1.4, glow: true)
tabLabels = ["قياسي", "علمي", "رسم f(x)", "تحويل"]
var tIdx = 0
while tIdx < 4:
    tx = -3.6 + tIdx * 2.4
    tc = if tab == tIdx: "#FFFFFF" else: "#94A3B8"
    scene.label("tl_{tIdx}", [tx, 7.75], tabLabels[tIdx], color: tc, fontSize: 12.5, bold: true, align: "center")
    tIdx = tIdx + 1

# Helper to draw a glossy spring-animated calculator key
drawCalcKey(id: String, cx: double, cy: double, w: double, h: double, caption: String, c1: String, c2: String, strokeCol: String, textCol: String, fSize: double, isGlow: bool) -> void:
    var sw = w
    var sh = h
    var sCol = strokeCol
    var gFlag = isGlow
    if animKey == id and animT > 0.01:
        squeeze = m.sin(animT * 3.14159) * 0.11
        sw = w * (1.0 - squeeze)
        sh = h * (1.0 - squeeze)
        sCol = "#FFFFFF"
        gFlag = true
    scene.rect("k_{id}", cx, cy, sw, sh, radius: 0.24, fillGradient: [c1, c2], stroke: sCol, strokeWidth: if gFlag: 1.8 else: 1.1, glow: gFlag, dropShadow: true)
    scene.label("kl_{id}", [cx, cy], caption, color: textCol, fontSize: fSize, bold: true, align: "center")

# ----------------------------------------------------------------------------
# VIEW A: STANDARD (0) & SCIENTIFIC (1) CALCULATOR
# ----------------------------------------------------------------------------
if tab == 0 or tab == 1:
    # Glowing Glass LCD Display Panel
    dispBorder = if evalFlash > 0.05: "#34D399" else: "#1E3A5F"
    scene.rect("lcd", 0.0, 5.08, 9.45, 3.65, radius: 0.30, fillGradient: ["#081523", "#0D2033", "#06101B"], stroke: dispBorder, strokeWidth: if evalFlash > 0.05: 2.8 else: 1.5, glow: evalFlash > 0.05, dropShadow: true)

    # Top badges inside LCD (DEG/RAD, MEM indicator, 100% QUDS badge)
    degTxt = if isDeg: "DEG" else: "RAD"
    scene.label("b_deg", [-3.85, 6.45], degTxt, color: "#38BDF8", fontSize: 10.5, bold: true, align: "center", bg: "#0F2942CC")
    if memVal != 0.0:
        scene.label("b_mem", [-2.25, 6.45], "M", color: "#FBBF24", fontSize: 10.5, bold: true, align: "center", bg: "#422006CC")
    if is2nd and tab == 1:
        scene.label("b_2nd", [-0.75, 6.45], "2ND", color: "#C084FC", fontSize: 10.5, bold: true, align: "center", bg: "#3B0764CC")
    scene.label("b_quds", [3.15, 6.45], "⚡ QUDS VM", color: "#34D399", fontSize: 9.8, bold: true, align: "center", bg: "#064E3BAA")

    # Expression line + Huge Result Display
    shownExpr = if expr.length == 0: "أدخل معادلة..." else: expr
    scene.label("lcd_expr", [4.35, 5.52], shownExpr, color: "#94A3B8", fontSize: 14.0, bold: false, align: "right")
    resCol = if evalFlash > 0.05: "#6EE7B7" else: "#F8FAFC"
    scene.label("lcd_res", [4.35, 4.18], "= {dispRes}", color: resCol, fontSize: 25.0, bold: true, align: "right")

    # Memory & History Ribbon (y = 2.62)
    memLabels = ["MC", "MR", "M+", "M-", "ANS", if showHist: "إغلاق" else: "السجل"]
    memKeys = ["MC", "MR", "M+", "M-", "ANS", "HIST"]
    var mi = 0
    while mi < 6:
        mx = -4.0 + mi * 1.6
        mk = memKeys[mi]
        isHistBtn = mi == 5 and showHist
        drawCalcKey(
            mk, mx, 2.62, 1.48, 0.78, memLabels[mi],
            if isHistBtn: "#4F46E5" else: "#1E293B",
            if isHistBtn: "#312E81" else: "#0F172A",
            if isHistBtn: "#818CF8" else: "#334155",
            if isHistBtn: "#FFFFFF" else: "#CBD5E1",
            10.5, isHistBtn
        )
        mi = mi + 1

    if showHist:
        # Sleek Interactive History Panel over keypad
        scene.rect("hist_bg", 0.0, -3.15, 9.45, 10.2, radius: 0.28, fillGradient: ["#0F172A", "#080E1C"], stroke: "#38BDF8", strokeWidth: 1.5, dropShadow: true)
        scene.label("hist_hdr", [0.0, 1.55], "📜 سجل العمليات (اضغط لاستعادة المعادلة)", color: "#7DD3FC", fontSize: 12.0, bold: true, align: "center")
        if histItems.length == 0:
            scene.label("hist_empty", [0.0, -2.5], "لا توجد عمليات مسجلة بعد", color: "#64748B", fontSize: 13.5, bold: true, align: "center")
        else:
            var hi = 0
            while hi < histItems.length and hi < 6:
                hy = 0.45 - hi * 1.22
                scene.rect("hr_{hi}", 0.0, hy, 8.75, 1.02, radius: 0.18, fillGradient: ["#1E293B", "#131C2E"], stroke: "#334155")
                scene.label("ht_{hi}", [4.0, hy], histItems[hi], color: "#F1F5F9", fontSize: 12.5, bold: true, align: "right")
                hi = hi + 1
        drawCalcKey("close_h", 0.0, -7.45, 4.2, 0.92, "العودة للوحة المفاتيح", "#0EA5E9", "#0369A1", "#7DD3FC", "#FFFFFF", 12.0, true)
    else if tab == 0:
        # STANDARD 4x5 KEYPAD
        stdRows = [
            ["C", "DEL", "%", "÷"],
            ["7", "8", "9", "×"],
            ["4", "5", "6", "−"],
            ["1", "2", "3", "+"],
            ["±", "0", ".", "="]
        ]
        var r = 0
        while r < 5:
            rl = stdRows[r]
            cy = 1.10 - r * 2.02
            var c = 0
            while c < 4:
                cx = -3.52 + c * 2.35
                k = rl[c]
                lbl = if k == "DEL": "⌫" else: k
                if k == "=":
                    drawCalcKey(k, cx, cy, 2.16, 1.80, lbl, "#10B981", "#059669", "#6EE7B7", "#FFFFFF", 22.0, true)
                else if k == "C" or k == "DEL":
                    drawCalcKey(k, cx, cy, 2.16, 1.80, lbl, "#4C1D24", "#2B1117", "#FB7185", "#FDA4AF", 18.0, false)
                else if c == 3 or k == "%":
                    drawCalcKey(k, cx, cy, 2.16, 1.80, lbl, "#1E3A5F", "#12243D", "#38BDF8", "#7DD3FC", 21.0, false)
                else:
                    drawCalcKey(k, cx, cy, 2.16, 1.80, lbl, "#1E293B", "#111827", "#334155", "#F8FAFC", 20.0, false)
                c = c + 1
            r = r + 1
    else:
        # SCIENTIFIC 5x8 KEYPAD
        sciRows = if is2nd: [
            ["2nd", "DEG", "sinh", "cosh", "tanh"],
            ["asin", "acos", "atan", "exp", "∛"],
            ["x²", "x!", "1/x", "(", ")"],
            ["C", "DEL", "^", "%", "÷"],
            ["7", "8", "9", "π", "×"],
            ["4", "5", "6", "e", "−"],
            ["1", "2", "3", "x", "+"],
            ["±", "0", ".", "abs", "="]
        ] else: [
            ["2nd", "DEG", "sin", "cos", "tan"],
            ["ln", "log", "√", "x²", "^"],
            ["(", ")", "π", "e", "!"],
            ["C", "DEL", "%", "1/x", "÷"],
            ["7", "8", "9", "abs", "×"],
            ["4", "5", "6", "x", "−"],
            ["1", "2", "3", "ANS", "+"],
            ["±", "0", ".", "f(x)", "="]
        ]
        var r = 0
        while r < 8:
            rl = sciRows[r]
            cy = 1.56 - r * 1.29
            var c = 0
            while c < 5:
                cx = -3.80 + c * 1.90
                k = rl[c]
                lbl = if k == "DEL": "⌫" else: (if k == "DEG": (if isDeg: "DEG" else: "RAD") else: k)
                if k == "=":
                    drawCalcKey(k, cx, cy, 1.76, 1.14, lbl, "#10B981", "#059669", "#6EE7B7", "#FFFFFF", 18.0, true)
                else if k == "2nd" and is2nd:
                    drawCalcKey(k, cx, cy, 1.76, 1.14, lbl, "#9333EA", "#6B21A8", "#D8B4FE", "#FFFFFF", 12.5, true)
                else if k == "C" or k == "DEL":
                    drawCalcKey(k, cx, cy, 1.76, 1.14, lbl, "#4C1D24", "#2B1117", "#FB7185", "#FDA4AF", 14.0, false)
                else if c == 4 or k == "f(x)":
                    drawCalcKey(k, cx, cy, 1.76, 1.14, lbl, "#1E3A5F", "#12243D", "#38BDF8", "#7DD3FC", 15.0, false)
                else if r < 3 or c == 3:
                    drawCalcKey(k, cx, cy, 1.76, 1.14, lbl, "#251E40", "#161229", "#6366F1", "#C4B5FD", 12.0, false)
                else:
                    drawCalcKey(k, cx, cy, 1.76, 1.14, lbl, "#1E293B", "#111827", "#334155", "#F8FAFC", 16.0, false)
                c = c + 1
            r = r + 1

# ----------------------------------------------------------------------------
# VIEW B: LIVE FUNCTION GRAPHER f(x) (tab == 2)
# ----------------------------------------------------------------------------
if tab == 2:
    activeF = if graphPreset == 6 and graphCustom.length > 0: graphCustom else: graphFormulas[graphPreset % 6]
    # Graph Canvas Frame
    scene.rect("g_box", 0.0, 2.15, 9.45, 7.65, radius: 0.28, fillGradient: ["#050C18", "#0A1527"], stroke: "#38BDF8", strokeWidth: 1.5, dropShadow: true)
    # Axes inside graph box (center at (0, 2.15), width 8.8, height 6.6)
    scene.segment("g_ax", [-4.4, 2.15], [4.4, 2.15], color: "#334155", strokeWidth: 1.4)
    scene.segment("g_ay", [0.0, -1.2], [0.0, 5.5], color: "#334155", strokeWidth: 1.4)
    # Sample f(x) in pure Quds across 72 points!
    var pts = []
    var si = 0
    while si <= 72:
        sx = -4.4 + si * (8.8 / 72.0)
        xMath = (sx / 4.4) * graphZoom
        ev = parser.evalExpr(activeF, false, xMath, ansVal)
        if ev[0]:
            yMath = ev[1]
            sy = 2.15 + (yMath / graphZoom) * 3.2
            if sy >= -1.1 and sy <= 5.4:
                pts.add([sx, sy])
        si = si + 1
    if pts.length >= 2:
        scene.curve("g_curve", pts, gradient: ["#38BDF8", "#10B981", "#FBBF24", "#EC4899"], strokeWidth: 3.4, glow: true, showHead: true)

    # Touch-to-trace live cursor dot & telemetry!
    trEv = parser.evalExpr(activeF, false, traceX, ansVal)
    trY = if trEv[0]: trEv[1] else: 0.0
    dotX = (traceX / graphZoom) * 4.4
    dotY = 2.15 + (trY / graphZoom) * 3.2
    if dotY >= -1.1 and dotY <= 5.4:
        scene.segment("tr_v", [dotX, -1.1], [dotX, 5.4], color: "#FBBF2455", strokeWidth: 1.1)
        scene.circle("tr_dot", [dotX, dotY], 0.22, stroke: "#FFFFFF", fillGradient: ["#FFFFFF", "#FDE047", "#D97706"], glow: true)

    scene.label("g_title", [0.0, 6.40], "f(x) = {activeF}   |   نطاق ±{graphZoom.toStringAsFixed(1)}", color: "#7DD3FC", fontSize: 12.5, bold: true, align: "center", bg: "#0F172ACC")
    scene.label("g_trace", [0.0, -2.15], "المس الرسم للتتبع: x = {parser.formatCalcNum(traceX)}  ⇒  f(x) = {parser.formatCalcNum(trY)}", color: "#34D399", fontSize: 12.0, bold: true, align: "center", bg: "#064E3B99")

    # 6 Formula Preset Cards
    var gi = 0
    while gi < 6:
        gx = -3.05 + (gi % 3) * 3.05
        gy = -3.45 - (gi ~/ 3) * 1.18
        sel = graphPreset == gi
        drawCalcKey("gp_{gi}", gx, gy, 2.86, 0.96, graphFormulas[gi], if sel: "#0EA5E9" else: "#1E293B", if sel: "#0369A1" else: "#0F172A", if sel: "#BAE6FD" else: "#334155", "#FFFFFF", 11.5, sel)
        gi = gi + 1

    # Zoom Buttons
    drawCalcKey("z_in", -3.1, -6.4, 2.7, 1.05, "🔍 تقريب (+)", "#1E3A5F", "#0F243D", "#38BDF8", "#7DD3FC", 11.5, false)
    drawCalcKey("z_out", 0.0, -6.4, 2.7, 1.05, "🔎 تبعيد (−)", "#1E3A5F", "#0F243D", "#38BDF8", "#7DD3FC", 11.5, false)
    drawCalcKey("z_rst", 3.1, -6.4, 2.7, 1.05, "↺ إعادة ضبط", "#1E293B", "#0F172A", "#64748B", "#CBD5E1", 11.5, false)

# ----------------------------------------------------------------------------
# VIEW C: UNITS & PROGRAMMER BASES CONVERTER (tab == 3)
# ----------------------------------------------------------------------------
if tab == 3:
    # 6 Category Selector Pills
    var ci = 0
    while ci < 6:
        cx = -4.0 + ci * 1.6
        sel = convCat == ci
        drawCalcKey("cc_{ci}", cx, 6.25, 1.48, 0.88, conv.categoryName(ci), if sel: "#10B981" else: "#1E293B", if sel: "#059669" else: "#0F172A", if sel: "#6EE7B7" else: "#334155", "#FFFFFF", 11.0, sel)
        ci = ci + 1

    parsedConv = convStr to? double
    cVal = if parsedConv == null: 0.0 else: parsedConv

    if convCat < 5:
        # Physical Unit Selector Row
        drawCalcKey("u_from", -2.8, 4.65, 3.3, 1.15, conv.unitLabel(convCat, convFrom), "#1E3A5F", "#0F243D", "#38BDF8", "#7DD3FC", 11.5, false)
        drawCalcKey("u_swap", 0.0, 4.65, 1.5, 1.15, "⇄", "#F59E0B", "#B45309", "#FDE68A", "#FFFFFF", 18.0, true)
        drawCalcKey("u_to", 2.8, 4.65, 3.3, 1.15, conv.unitLabel(convCat, convTo), "#14532D", "#052E16", "#34D399", "#6EE7B7", 11.5, false)

        outVal = conv.convertUnit(convCat, cVal, convFrom, convTo)
        scene.rect("c_card", 0.0, 1.85, 9.45, 3.7, radius: 0.30, fillGradient: ["#081523", "#0E2236"], stroke: "#10B981", strokeWidth: 1.8, glow: true, dropShadow: true)
        scene.label("c_in", [4.2, 2.85], "{convStr}  {conv.unitLabel(convCat, convFrom)}", color: "#94A3B8", fontSize: 13.5, bold: true, align: "right")
        scene.label("c_eq", [0.0, 1.85], "⇩", color: "#38BDF8", fontSize: 18.0, bold: true, align: "center")
        scene.label("c_out", [4.2, 0.78], "{parser.formatCalcNum(outVal)}  {conv.unitLabel(convCat, convTo)}", color: "#34D399", fontSize: 20.0, bold: true, align: "right")
    else:
        # Programmer Bases simultaneous display (DEC / HEX / BIN / OCT)
        scene.rect("b_card", 0.0, 2.50, 9.45, 5.55, radius: 0.30, fillGradient: ["#081523", "#0E2236"], stroke: "#A855F7", strokeWidth: 1.8, glow: true, dropShadow: true)
        scene.label("b_dec", [4.2, 4.35], "DEC:  {conv.toBaseString(cVal, 10)}", color: "#F8FAFC", fontSize: 15.0, bold: true, align: "right")
        scene.label("b_hex", [4.2, 3.15], "HEX:  0x{conv.toBaseString(cVal, 16)}", color: "#38BDF8", fontSize: 15.0, bold: true, align: "right")
        scene.label("b_bin", [4.2, 1.95], "BIN:  {conv.toBaseString(cVal, 2)}", color: "#34D399", fontSize: 13.5, bold: true, align: "right")
        scene.label("b_oct", [4.2, 0.75], "OCT:  0o{conv.toBaseString(cVal, 8)}", color: "#FBBF24", fontSize: 15.0, bold: true, align: "right")

    # Built-in Converter Keypad (4x4)
    cRows = [
        ["7", "8", "9", "C"],
        ["4", "5", "6", "DEL"],
        ["1", "2", "3", "±"],
        ["0", "00", ".", "ANS"]
    ]
    var r = 0
    while r < 4:
        rl = cRows[r]
        cy = -2.25 - r * 1.72
        var c = 0
        while c < 4:
            cx = -3.52 + c * 2.35
            k = rl[c]
            lbl = if k == "DEL": "⌫" else: k
            isUtil = k == "C" or k == "DEL"
            isSp = k == "±" or k == "ANS"
            drawCalcKey(
                "cv_{k}", cx, cy, 2.14, 1.52, lbl,
                if isUtil: "#4C1D24" else: (if isSp: "#1E3A5F" else: "#1E293B"),
                if isUtil: "#2B1117" else: (if isSp: "#0F243D" else: "#111827"),
                if isUtil: "#FB7185" else: (if isSp: "#38BDF8" else: "#334155"),
                if isUtil: "#FDA4AF" else: "#F8FAFC",
                16.5, false
            )
            c = c + 1
        r = r + 1

# Expanding tactile ripple halo on the pressed key!
if animT > 0.05:
    ripR = 0.35 + (1.0 - animT) * 0.85
    scene.circle("rip", [animKX, animKY], ripR, stroke: "#34D399AA", strokeWidth: 2.0, glow: true)

scene.readout("الوضع", tabLabels[tab], color: "#38BDF8")
scene.readout("النتيجة", dispRes, color: "#34D399")
scene.readout("الذاكرة M", parser.formatCalcNum(memVal), color: "#FBBF24")
scene.readout("الزاوية", if isDeg: "DEG" else: "RAD", color: "#C084FC")
scene.render()
''',
      },
    );

final StudioProjectTemplate qudsCalcProTemplate = StudioProjectTemplate(
  id: 'quds_calc_pro',
  nameAr: '🧮 آلة قدس الحاسبة (قياسي + علمي + رسم + تحويل)',
  nameEn: '🧮 Quds Calc Pro (100% Quds Interpreted)',
  subtitleAr: 'مكتوبة 100% بلغة قدس المفسرة: قياسي + علمي + رسم f(x) + تحويل وحدات وأنظمة بحركات 60fps',
  subtitleEn: '100% pure interpreted Quds: Standard + Scientific + Live f(x) Graph + Units/Bases at 60fps',
  icon: Icons.calculate_rounded,
  accentColor: const Color(0xFF10B981),
  builder: buildQudsCalcProWorkspace,
  section: WorkspaceSection.proAppsTools,
);
