/// Quds Calc Pro — Animated Standard, Scientific, Graphing & Unit/Base
/// Calculator built into Quds Studio with spring-press tactile animations,
/// glowing OLED glass display, DEG/RAD, 2nd shift, Memory (MC/MR/M+/M-),
/// tappable History Tape, live `f(x)` Plotter, and Unit/Base Converter.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio_engine.dart';

/// Pure-Dart recursive-descent mathematical expression evaluator supporting
/// Standard + Scientific operations (`+ - * / ^ %`, parentheses, `sin/cos/tan`,
/// `asin/acos/atan`, `sinh/cosh/tanh`, `ln/log/sqrt/cbrt/abs/exp/fact`, `π`, `e`,
/// implicit multiplication like `2π` or `3(4+5)`, and `x` variable for graphing).
class QudsCalcEvaluator {
  const QudsCalcEvaluator({this.degrees = true, this.xValue});

  final bool degrees;
  final double? xValue;

  double evaluate(String raw) {
    final normalized = raw
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('π', 'pi')
        .replaceAll('√', 'sqrt')
        .replaceAll(' ', '')
        .trim();
    if (normalized.isEmpty) return 0.0;
    final tokens = _tokenize(normalized);
    final parser = _CalcParser(tokens, degrees: degrees, xValue: xValue);
    final result = parser.parseExpression();
    if (!result.isFinite) {
      throw const FormatException('Math domain error');
    }
    return result;
  }

  static String formatResult(double value) {
    if (value.isNaN || value.isInfinite) return 'Error';
    if (value.abs() < 1e-12) return '0';
    if (value.abs() >= 1e12 || (value.abs() > 0 && value.abs() < 1e-7)) {
      return value.toStringAsExponential(6).replaceFirst(RegExp(r'0+e'), 'e');
    }
    if ((value - value.roundToDouble()).abs() < 1e-10) {
      return value.round().toString();
    }
    var s = value.toStringAsFixed(10);
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    return s;
  }

  List<_CalcToken> _tokenize(String s) {
    final out = <_CalcToken>[];
    var i = 0;
    while (i < s.length) {
      final ch = s[i];
      if ((ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) || ch == '.') {
        final start = i;
        while (i < s.length &&
            ((s.codeUnitAt(i) >= 48 && s.codeUnitAt(i) <= 57) ||
                s[i] == '.')) {
          i++;
        }
        if (i < s.length && (s[i] == 'E' || s[i] == 'e')) {
          final nextIdx = i + 1;
          if (nextIdx < s.length &&
              (s[nextIdx] == '+' ||
                  s[nextIdx] == '-' ||
                  (s.codeUnitAt(nextIdx) >= 48 &&
                      s.codeUnitAt(nextIdx) <= 57))) {
            i = nextIdx + 1;
            while (i < s.length &&
                s.codeUnitAt(i) >= 48 &&
                s.codeUnitAt(i) <= 57) {
              i++;
            }
          }
        }
        out.add(_CalcToken(_TokKind.number, s.substring(start, i)));
        continue;
      }
      if ((ch.codeUnitAt(0) >= 65 && ch.codeUnitAt(0) <= 90) ||
          (ch.codeUnitAt(0) >= 97 && ch.codeUnitAt(0) <= 122)) {
        final start = i;
        while (i < s.length &&
            ((s.codeUnitAt(i) >= 65 && s.codeUnitAt(i) <= 90) ||
                (s.codeUnitAt(i) >= 97 && s.codeUnitAt(i) <= 122) ||
                (s.codeUnitAt(i) >= 48 && s.codeUnitAt(i) <= 57))) {
          i++;
        }
        out.add(_CalcToken(_TokKind.ident, s.substring(start, i).toLowerCase()));
        continue;
      }
      if ('+-*/^%!(),'.contains(ch)) {
        out.add(_CalcToken(_TokKind.op, ch));
        i++;
        continue;
      }
      throw FormatException('Unexpected character: $ch');
    }

    // Insert implicit `*` where appropriate: e.g. `2pi`, `2(3+4)`, `)(`, `2sin(x)`
    final expanded = <_CalcToken>[];
    for (var k = 0; k < out.length; k++) {
      final cur = out[k];
      if (expanded.isNotEmpty) {
        final prev = expanded.last;
        final prevValueLike = prev.kind == _TokKind.number ||
            (prev.kind == _TokKind.op && (prev.text == ')' || prev.text == '!')) ||
            (prev.kind == _TokKind.ident &&
                (prev.text == 'pi' || prev.text == 'e' || prev.text == 'x'));
        final curStartLike = cur.kind == _TokKind.ident ||
            (cur.kind == _TokKind.op && cur.text == '(');
        if (prevValueLike && curStartLike) {
          expanded.add(const _CalcToken(_TokKind.op, '*'));
        }
      }
      expanded.add(cur);
    }
    return expanded;
  }
}

enum _TokKind { number, ident, op }

class _CalcToken {
  const _CalcToken(this.kind, this.text);
  final _TokKind kind;
  final String text;
}

class _CalcParser {
  _CalcParser(this.tokens, {required this.degrees, this.xValue});

  final List<_CalcToken> tokens;
  final bool degrees;
  final double? xValue;
  int pos = 0;

  _CalcToken? get peek => pos < tokens.length ? tokens[pos] : null;

  bool matchOp(String op) {
    if (peek != null && peek!.kind == _TokKind.op && peek!.text == op) {
      pos++;
      return true;
    }
    return false;
  }

  double parseExpression() {
    var val = parseTerm();
    while (peek != null &&
        peek!.kind == _TokKind.op &&
        (peek!.text == '+' || peek!.text == '-')) {
      final op = tokens[pos++].text;
      final rhs = parseTerm();
      val = op == '+' ? val + rhs : val - rhs;
    }
    return val;
  }

  double parseTerm() {
    var val = parsePower();
    while (peek != null &&
        peek!.kind == _TokKind.op &&
        (peek!.text == '*' || peek!.text == '/' || peek!.text == '%')) {
      final op = tokens[pos++].text;
      final rhs = parsePower();
      if (op == '*') {
        val *= rhs;
      } else if (op == '/') {
        if (rhs == 0) throw const FormatException('Division by zero');
        val /= rhs;
      } else {
        val = val % rhs;
      }
    }
    return val;
  }

  double parsePower() {
    final base = parseUnary();
    if (matchOp('^')) {
      final exp = parsePower(); // right-associative
      return math.pow(base, exp).toDouble();
    }
    return base;
  }

  double parseUnary() {
    if (matchOp('+')) return parseUnary();
    if (matchOp('-')) return -parseUnary();
    return parsePostfix();
  }

  double parsePostfix() {
    var val = parsePrimary();
    while (matchOp('!')) {
      val = _factorial(val);
    }
    return val;
  }

  double _factorial(double n) {
    if (n < 0 || n > 170 || (n - n.roundToDouble()).abs() > 1e-9) {
      throw const FormatException('Factorial requires integer 0..170');
    }
    var acc = 1.0;
    for (var i = 2; i <= n.round(); i++) {
      acc *= i;
    }
    return acc;
  }

  double _toRad(double v) => degrees ? v * math.pi / 180.0 : v;
  double _fromRad(double v) => degrees ? v * 180.0 / math.pi : v;

  double parsePrimary() {
    final tok = peek;
    if (tok == null) throw const FormatException('Incomplete expression');
    if (tok.kind == _TokKind.number) {
      pos++;
      return double.parse(tok.text);
    }
    if (matchOp('(')) {
      final v = parseExpression();
      matchOp(')'); // forgiving auto-close on live preview
      return v;
    }
    if (tok.kind == _TokKind.ident) {
      pos++;
      final name = tok.text;
      if (name == 'pi') return math.pi;
      if (name == 'e') return math.e;
      if (name == 'x' && xValue != null) return xValue!;
      // Function call: fn(arg) or fn arg
      double arg;
      if (matchOp('(')) {
        arg = parseExpression();
        matchOp(')');
      } else {
        arg = parseUnary();
      }
      return switch (name) {
        'sin' => math.sin(_toRad(arg)),
        'cos' => math.cos(_toRad(arg)),
        'tan' => math.tan(_toRad(arg)),
        'asin' => _fromRad(math.asin(arg)),
        'acos' => _fromRad(math.acos(arg)),
        'atan' => _fromRad(math.atan(arg)),
        'sinh' => (math.exp(arg) - math.exp(-arg)) / 2.0,
        'cosh' => (math.exp(arg) + math.exp(-arg)) / 2.0,
        'tanh' => () {
            final ep = math.exp(arg);
            final em = math.exp(-arg);
            return (ep - em) / (ep + em);
          }(),
        'ln' => math.log(arg),
        'log' || 'log10' => math.log(arg) / math.ln10,
        'sqrt' => math.sqrt(arg),
        'cbrt' => arg < 0
            ? -math.pow(-arg, 1.0 / 3.0).toDouble()
            : math.pow(arg, 1.0 / 3.0).toDouble(),
        'abs' => arg.abs(),
        'exp' => math.exp(arg),
        'fact' => _factorial(arg),
        _ => throw FormatException('Unknown symbol: $name'),
      };
    }
    throw FormatException('Unexpected token: ${tok.text}');
  }
}

enum _CalcTab { standard, scientific, graph, converter }

class _CalcHistoryEntry {
  const _CalcHistoryEntry({required this.expression, required this.result});
  final String expression;
  final String result;
}

/// Full-featured, animated Standard & Scientific Calculator page inside Quds Studio.
class QudsCalculatorProPage extends StatefulWidget {
  const QudsCalculatorProPage({
    super.key,
    required this.isArabic,
    required this.isDark,
    this.onOpenSourceCode,
  });

  final bool isArabic;
  final bool isDark;
  final VoidCallback? onOpenSourceCode;

  @override
  State<QudsCalculatorProPage> createState() => _QudsCalculatorProPageState();
}

class _QudsCalculatorProPageState extends State<QudsCalculatorProPage> {
  _CalcTab _tab = _CalcTab.scientific;
  String _expr = '';
  String _livePreview = '0';
  String _lastAns = '0';
  double _memory = 0.0;
  bool _degrees = true;
  bool _shift2nd = false;
  bool _justEvaluated = false;
  final List<_CalcHistoryEntry> _history = [];

  // Graph tab state
  final TextEditingController _graphExprCtrl =
      TextEditingController(text: 'sin(x) * 2.5 + cos(2*x)');
  double _graphSpan = 6.0;

  // Converter tab state
  int _convCategory = 0; // 0=Length, 1=Temp, 2=Mass, 3=Data, 4=Programmer Base
  final TextEditingController _convInputCtrl =
      TextEditingController(text: '100');

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _graphExprCtrl.dispose();
    _convInputCtrl.dispose();
    super.dispose();
  }

  void _tapSound({double pitch = 1.0}) {
    HapticFeedback.selectionClick();
    try {
      QudsAudioEngine.instance.playUiSfx('click', volume: 0.35, pitch: pitch);
    } catch (_) {}
  }

  void _recomputePreview() {
    if (_expr.trim().isEmpty) {
      _livePreview = '0';
      return;
    }
    try {
      final ev = QudsCalcEvaluator(degrees: _degrees);
      final val = ev.evaluate(_expr);
      _livePreview = QudsCalcEvaluator.formatResult(val);
    } catch (_) {
      // Keep last valid preview while typing incomplete expression
    }
  }

  void _append(String token, {bool isOperator = false}) {
    _tapSound(pitch: isOperator ? 1.15 : 1.0);
    setState(() {
      if (_justEvaluated) {
        if (isOperator) {
          _expr = _lastAns;
        } else {
          _expr = '';
        }
        _justEvaluated = false;
      }
      _expr += token;
      _recomputePreview();
    });
  }

  void _clearAll() {
    _tapSound(pitch: 0.8);
    setState(() {
      _expr = '';
      _livePreview = '0';
      _justEvaluated = false;
    });
  }

  void _backspace() {
    _tapSound(pitch: 0.9);
    setState(() {
      _justEvaluated = false;
      if (_expr.isNotEmpty) {
        _expr = _expr.substring(0, _expr.length - 1);
      }
      _recomputePreview();
    });
  }

  void _toggleSign() {
    _tapSound(pitch: 1.05);
    setState(() {
      if (_expr.startsWith('-')) {
        _expr = _expr.substring(1);
      } else if (_expr.isNotEmpty) {
        _expr = '-($_expr)';
      }
      _recomputePreview();
    });
  }

  void _evaluateFinal() {
    if (_expr.trim().isEmpty) return;
    try {
      final ev = QudsCalcEvaluator(degrees: _degrees);
      final val = ev.evaluate(_expr);
      final formatted = QudsCalcEvaluator.formatResult(val);
      _tapSound(pitch: 1.35);
      setState(() {
        _history.insert(
          0,
          _CalcHistoryEntry(expression: _expr, result: formatted),
        );
        if (_history.length > 30) _history.removeLast();
        _lastAns = formatted;
        _livePreview = formatted;
        _expr = formatted;
        _justEvaluated = true;
      });
    } catch (e) {
      HapticFeedback.heavyImpact();
      setState(() {
        _livePreview = t('خطأ رياضي', 'Math Error');
      });
    }
  }

  void _memoryOp(String op) {
    _tapSound(pitch: 1.2);
    final cur = double.tryParse(_livePreview) ?? 0.0;
    setState(() {
      switch (op) {
        case 'MC':
          _memory = 0.0;
        case 'MR':
          _append(QudsCalcEvaluator.formatResult(_memory));
        case 'M+':
          _memory += cur;
        case 'M-':
          _memory -= cur;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isDark ? const Color(0xFF060B16) : const Color(0xFFF1F5F9);
    final card = widget.isDark ? const Color(0xFF0F172A) : Colors.white;
    final border = widget.isDark
        ? const Color(0xFF1E293B)
        : const Color(0xFFE2E8F0);

    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: card,
          elevation: 0,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF0EA5E9)],
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.calculate_rounded,
                    size: 18, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t('آلة قدس الحاسبة المتكاملة', 'Quds Calc Pro'),
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w800),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            if (widget.onOpenSourceCode != null)
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenSourceCode!();
                },
                icon: const Icon(Icons.code_rounded, size: 16),
                label: Text(t('الكود', 'Code')),
              ),
          ],
        ),
        body: Column(
          children: [
            // Mode Segmented Bar
            Container(
              color: card,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _modeChip(_CalcTab.standard, Icons.dialpad_rounded,
                        t('قياسي', 'Standard')),
                    const SizedBox(width: 6),
                    _modeChip(_CalcTab.scientific, Icons.functions_rounded,
                        t('علمي', 'Scientific')),
                    const SizedBox(width: 6),
                    _modeChip(_CalcTab.graph, Icons.show_chart_rounded,
                        t('رسم f(x)', 'Graph')),
                    const SizedBox(width: 6),
                    _modeChip(_CalcTab.converter, Icons.swap_horiz_rounded,
                        t('تحويل', 'Convert')),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: border),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutCubic,
                child: switch (_tab) {
                  _CalcTab.standard || _CalcTab.scientific =>
                    _buildCalcBody(card, border),
                  _CalcTab.graph => _buildGraphBody(card, border),
                  _CalcTab.converter => _buildConverterBody(card, border),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeChip(_CalcTab tab, IconData icon, String label) {
    final active = _tab == tab;
    return InkWell(
      key: Key('calc_tab_${tab.name}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        _tapSound(pitch: 1.1);
        setState(() => _tab = tab);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          gradient: active
              ? const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF0EA5E9)],
                )
              : null,
          color: active
              ? null
              : (widget.isDark
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 15,
                color: active
                    ? Colors.white
                    : (widget.isDark ? Colors.white70 : Colors.black87)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active
                    ? Colors.white
                    : (widget.isDark ? Colors.white70 : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalcBody(Color card, Color border) {
    final isSci = _tab == _CalcTab.scientific;
    return Column(
      key: ValueKey('calc_$isSci'),
      children: [
        // Glowing OLED Glass Display + History Strip
        Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: widget.isDark
                  ? const [Color(0xFF0C1829), Color(0xFF091220)]
                  : const [Color(0xFFFFFFFF), Color(0xFFF8FAFC)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.35),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status badges + Memory
              Row(
                children: [
                  _badge(
                    _degrees ? 'DEG' : 'RAD',
                    const Color(0xFF38BDF8),
                    onTap: () {
                      _tapSound(pitch: 1.2);
                      setState(() {
                        _degrees = !_degrees;
                        _recomputePreview();
                      });
                    },
                  ),
                  const SizedBox(width: 6),
                  if (_memory != 0.0)
                    _badge(
                      'M: ${QudsCalcEvaluator.formatResult(_memory)}',
                      const Color(0xFFF59E0B),
                    ),
                  const Spacer(),
                  if (_history.isNotEmpty)
                    InkWell(
                      onTap: _showHistorySheet,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.history_rounded,
                                size: 15, color: Color(0xFF38BDF8)),
                            const SizedBox(width: 4),
                            Text(
                              '${_history.length}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF38BDF8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // Expression line
              Directionality(
                textDirection: TextDirection.ltr,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Text(
                    _expr.isEmpty ? '0' : _expr,
                    key: const Key('calc_expression_display'),
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      color: widget.isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // Animated Result line
              Directionality(
                textDirection: TextDirection.ltr,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.14),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: Align(
                    key: ValueKey(_livePreview),
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '= $_livePreview',
                        key: const Key('calc_result_display'),
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: _justEvaluated
                              ? const Color(0xFF10B981)
                              : (widget.isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Memory bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          child: Row(
            children: [
              for (final m in const ['MC', 'MR', 'M+', 'M-', 'ANS'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _CalcKey(
                      label: m,
                      compact: true,
                      accent: m == 'ANS'
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF94A3B8),
                      isDark: widget.isDark,
                      onTap: () =>
                          m == 'ANS' ? _append(_lastAns) : _memoryOp(m),
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Animated Scientific Function Pad (smoothly expands/collapses!)
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: isSci ? _buildScientificRows() : const SizedBox.shrink(),
        ),

        // Core Tactile Standard Keypad
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Column(
              children: [
                _keyRow([
                  ('AC', const Color(0xFFFB7185), _clearAll),
                  ('⌫', const Color(0xFFF59E0B), _backspace),
                  ('%', const Color(0xFF38BDF8), () => _append('%', isOperator: true)),
                  ('÷', const Color(0xFF38BDF8), () => _append('÷', isOperator: true)),
                ]),
                _keyRow([
                  ('7', null, () => _append('7')),
                  ('8', null, () => _append('8')),
                  ('9', null, () => _append('9')),
                  ('×', const Color(0xFF38BDF8), () => _append('×', isOperator: true)),
                ]),
                _keyRow([
                  ('4', null, () => _append('4')),
                  ('5', null, () => _append('5')),
                  ('6', null, () => _append('6')),
                  ('−', const Color(0xFF38BDF8), () => _append('−', isOperator: true)),
                ]),
                _keyRow([
                  ('1', null, () => _append('1')),
                  ('2', null, () => _append('2')),
                  ('3', null, () => _append('3')),
                  ('+', const Color(0xFF38BDF8), () => _append('+', isOperator: true)),
                ]),
                _keyRow([
                  ('±', const Color(0xFF94A3B8), _toggleSign),
                  ('0', null, () => _append('0')),
                  ('.', null, () => _append('.')),
                  ('=', const Color(0xFF10B981), _evaluateFinal),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScientificRows() {
    final s = _shift2nd;
    final rows = <List<(String, VoidCallback, Color?)>>[
      [
        ('2nd', () => setState(() => _shift2nd = !_shift2nd),
            s ? const Color(0xFFF59E0B) : const Color(0xFFA855F7)),
        (s ? 'asin' : 'sin', () => _append(s ? 'asin(' : 'sin('), const Color(0xFFC084FC)),
        (s ? 'acos' : 'cos', () => _append(s ? 'acos(' : 'cos('), const Color(0xFFC084FC)),
        (s ? 'atan' : 'tan', () => _append(s ? 'atan(' : 'tan('), const Color(0xFFC084FC)),
        ('π', () => _append('π'), const Color(0xFF34D399)),
      ],
      [
        (s ? 'sinh' : 'ln', () => _append(s ? 'sinh(' : 'ln('), const Color(0xFF38BDF8)),
        (s ? 'cosh' : 'log', () => _append(s ? 'cosh(' : 'log('), const Color(0xFF38BDF8)),
        (s ? 'tanh' : '√x', () => _append(s ? 'tanh(' : 'sqrt('), const Color(0xFF38BDF8)),
        (s ? '∛x' : 'xʸ', () => _append(s ? 'cbrt(' : '^', isOperator: !s), const Color(0xFF38BDF8)),
        ('e', () => _append('e'), const Color(0xFF34D399)),
      ],
      [
        ('(', () => _append('('), const Color(0xFF94A3B8)),
        (')', () => _append(')'), const Color(0xFF94A3B8)),
        ('x²', () => _append('^2', isOperator: true), const Color(0xFF38BDF8)),
        ('n!', () => _append('!', isOperator: true), const Color(0xFFF59E0B)),
        ('|x|', () => _append('abs('), const Color(0xFF38BDF8)),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5),
              child: Row(
                children: [
                  for (final item in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: _CalcKey(
                          label: item.$1,
                          compact: true,
                          accent: item.$3,
                          isDark: widget.isDark,
                          onTap: item.$2,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _keyRow(List<(String, Color?, VoidCallback)> items) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            for (final item in items)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _CalcKey(
                    label: item.$1,
                    accent: item.$2,
                    isPrimary: item.$1 == '=',
                    isDark: widget.isDark,
                    onTap: item.$3,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color, {VoidCallback? onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }

  void _showHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(t('سجل العمليات الحسابية', 'Calculation History'),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              trailing: TextButton(
                onPressed: () {
                  setState(() => _history.clear());
                  Navigator.pop(ctx);
                },
                child: Text(t('مسح الكل', 'Clear')),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _history.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final h = _history[i];
                  return ListTile(
                    title: Text(h.expression,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontFamily: 'JetBrainsMono')),
                    trailing: Text(
                      '= ${h.result}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _append(h.result);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Interactive Live Function Plotter Tab ----
  Widget _buildGraphBody(Color card, Color border) {
    final expr = _graphExprCtrl.text;
    final pts = <Offset>[];
    String? err;
    for (var i = 0; i <= 180; i++) {
      final x = -_graphSpan + (2 * _graphSpan * i / 180.0);
      try {
        final y = QudsCalcEvaluator(degrees: false, xValue: x).evaluate(expr);
        if (y.isFinite && y.abs() < 1e4) {
          pts.add(Offset(x, y));
        }
      } catch (e) {
        err ??= '$e';
      }
    }

    return Padding(
      key: const ValueKey('calc_graph'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _graphExprCtrl,
            textDirection: TextDirection.ltr,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixText: 'f(x) = ',
              filled: true,
              fillColor: card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 14),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in const [
                'sin(x) * 2.5 + cos(2*x)',
                'x^2 - 4',
                'x^3 / 4 - 2*x',
                'exp(-0.3*x^2) * 4',
                'abs(sin(x)) * 3',
              ])
                ActionChip(
                  label: Text(preset,
                      style: const TextStyle(
                          fontFamily: 'JetBrainsMono', fontSize: 11)),
                  onPressed: () {
                    _graphExprCtrl.text = preset;
                    setState(() {});
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(t('نطاق المحور X:', 'X Range:')),
              Expanded(
                child: Slider(
                  value: _graphSpan,
                  min: 2.0,
                  max: 20.0,
                  onChanged: (v) => setState(() => _graphSpan = v),
                ),
              ),
              Text('±${_graphSpan.toStringAsFixed(0)}'),
            ],
          ),
          if (err != null && pts.isEmpty)
            Text(err, style: const TextStyle(color: Color(0xFFFB7185))),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF070E1C),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                ),
              ),
              child: CustomPaint(
                painter: _CalcGraphPainter(points: pts, span: _graphSpan),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- Unit & Programmer Base Converter Tab ----
  Widget _buildConverterBody(Color card, Color border) {
    final val = double.tryParse(_convInputCtrl.text.trim()) ?? 0.0;
    final rows = <(String, String)>[];
    switch (_convCategory) {
      case 0: // Length (input in meters)
        rows.addAll([
          (t('متر (m)', 'Meters'), QudsCalcEvaluator.formatResult(val)),
          (t('كيلومتر (km)', 'Kilometers'),
              QudsCalcEvaluator.formatResult(val / 1000.0)),
          (t('سنتيمتر (cm)', 'Centimeters'),
              QudsCalcEvaluator.formatResult(val * 100.0)),
          (t('ميل (mi)', 'Miles'),
              QudsCalcEvaluator.formatResult(val / 1609.344)),
          (t('قدم (ft)', 'Feet'),
              QudsCalcEvaluator.formatResult(val * 3.28084)),
        ]);
      case 1: // Temp (input in Celsius)
        rows.addAll([
          (t('مئوي (°C)', 'Celsius'), QudsCalcEvaluator.formatResult(val)),
          (t('فهرنهايت (°F)', 'Fahrenheit'),
              QudsCalcEvaluator.formatResult(val * 9.0 / 5.0 + 32.0)),
          (t('كلفن (K)', 'Kelvin'),
              QudsCalcEvaluator.formatResult(val + 273.15)),
        ]);
      case 2: // Mass (input in kg)
        rows.addAll([
          (t('كيلوغرام (kg)', 'Kilograms'), QudsCalcEvaluator.formatResult(val)),
          (t('غرام (g)', 'Grams'), QudsCalcEvaluator.formatResult(val * 1000.0)),
          (t('باوند (lb)', 'Pounds'),
              QudsCalcEvaluator.formatResult(val * 2.20462)),
          (t('أونصة (oz)', 'Ounces'),
              QudsCalcEvaluator.formatResult(val * 35.274)),
        ]);
      default: // Programmer bases (integer)
        final intVal = val.round();
        rows.addAll([
          ('DEC (10)', intVal.toString()),
          ('HEX (16)', '0x${intVal.toRadixString(16).toUpperCase()}'),
          ('BIN (2)', '0b${intVal.toRadixString(2)}'),
          ('OCT (8)', '0o${intVal.toRadixString(8)}'),
        ]);
    }

    return Padding(
      key: const ValueKey('calc_conv'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (idx, label) in [
                (0, t('الطول (م)', 'Length (m)')),
                (1, t('الحرارة (°C)', 'Temp (°C)')),
                (2, t('الكتلة (كغ)', 'Mass (kg)')),
                (3, t('الأنظمة العددية', 'HEX / BIN / OCT')),
              ])
                ChoiceChip(
                  selected: _convCategory == idx,
                  label: Text(label),
                  onSelected: (_) => setState(() => _convCategory = idx),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _convInputCtrl,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            textDirection: TextDirection.ltr,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: t('القيمة المُدخلة', 'Input Value'),
              filled: true,
              fillColor: card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 18),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    Text(rows[i].$1,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: SelectableText(
                        rows[i].$2,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Spring-animated tactile calculator button with press bounce & glow.
class _CalcKey extends StatefulWidget {
  const _CalcKey({
    required this.label,
    required this.onTap,
    required this.isDark,
    this.accent,
    this.isPrimary = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isDark;
  final Color? accent;
  final bool isPrimary;
  final bool compact;

  @override
  State<_CalcKey> createState() => _CalcKeyState();
}

class _CalcKeyState extends State<_CalcKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.isPrimary
        ? const Color(0xFF10B981)
        : (widget.isDark ? const Color(0xFF131D31) : Colors.white);
    final fgColor = widget.isPrimary
        ? Colors.white
        : (widget.accent ?? (widget.isDark ? Colors.white : const Color(0xFF0F172A)));

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.91 : 1.0,
        duration: const Duration(milliseconds: 95),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          height: widget.compact ? 36 : null,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: widget.isPrimary
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF10B981), Color(0xFF059669)],
                  )
                : null,
            color: widget.isPrimary ? null : bgColor,
            borderRadius: BorderRadius.circular(widget.compact ? 10 : 14),
            border: Border.all(
              color: _pressed
                  ? fgColor.withValues(alpha: 0.75)
                  : (widget.accent ?? const Color(0xFF334155))
                      .withValues(alpha: widget.isDark ? 0.30 : 0.18),
            ),
            boxShadow: _pressed
                ? [
                    BoxShadow(
                      color: fgColor.withValues(alpha: 0.25),
                      blurRadius: 10,
                    )
                  ]
                : null,
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: widget.compact ? 12.5 : 20,
              fontWeight: FontWeight.w700,
              color: fgColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _CalcGraphPainter extends CustomPainter {
  const _CalcGraphPainter({required this.points, required this.span});
  final List<Offset> points;
  final double span;

  @override
  void paint(Canvas canvas, Size size) {
    final midX = size.width * 0.5;
    final midY = size.height * 0.5;
    final sx = size.width / (span * 2);
    final sy = size.height / (span * 1.4);

    // Subtle grid
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;
    for (var g = -span.ceil(); g <= span.ceil(); g++) {
      final gx = midX + g * sx;
      canvas.drawLine(Offset(gx, 0), Offset(gx, size.height), gridPaint);
      final gy = midY - g * sy;
      if (gy >= 0 && gy <= size.height) {
        canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
      }
    }
    // Axes
    final axisPaint = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 1.6;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), axisPaint);
    canvas.drawLine(Offset(midX, 0), Offset(midX, size.height), axisPaint);

    if (points.length < 2) return;
    final path = Path();
    var started = false;
    for (final p in points) {
      final px = midX + p.dx * sx;
      final py = midY - p.dy * sy;
      if (!started) {
        path.moveTo(px, py);
        started = true;
      } else {
        path.lineTo(px, py);
      }
    }
    // Neon halo + crisp cyan curve
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x4410B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF34D399)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CalcGraphPainter old) =>
      old.points != points || old.span != span;
}
