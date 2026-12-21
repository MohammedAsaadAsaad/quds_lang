part of '../bytecode_vm.dart';

QudsPureIntSelfRecSpec? _analyzePureIntSelfRec(List<int> code) {
  if (code.length < 4) return null;
  for (var ip = 0; ip < code.length; ip += 2) {
    final op = code[ip] & 0xFF;
    switch (op) {
      case QudsOp.iLoadK:
      case QudsOp.iLoadImm:
      case QudsOp.iMove:
      case QudsOp.iAdd:
      case QudsOp.iAddImm:
      case QudsOp.iSub:
      case QudsOp.iMul:
      case QudsOp.iIdiv:
      case QudsOp.iMod:
      case QudsOp.iNeg:
      case QudsOp.iJge:
      case QudsOp.iJgt:
      case QudsOp.iJle:
      case QudsOp.iJlt:
      case QudsOp.iJne:
      case QudsOp.iJeq:
      case QudsOp.iJgtK:
      case QudsOp.iJgeK:
      case QudsOp.iJltK:
      case QudsOp.iJleK:
      case QudsOp.iJneK:
      case QudsOp.iJeqK:
      case QudsOp.jump:
      case QudsOp.retSelfIfLeK:
      case QudsOp.callSelfI1Sub:
      case QudsOp.retSelfI:
      case QudsOp.retI:
      case QudsOp.retVoid:
        break;
      default:
        return null;
    }
  }
  int? baseK;
  final w0 = code[0];
  if ((w0 & 0xFF) == QudsOp.retSelfIfLeK && ((w0 >> 8) & 0x3FF) == 0) {
    baseK = (w0 >> 18) & 0x3FF;
  }
  // Check canonical binary self-recurrence:
  // [0] retSelfIfLeK(a=0, b=baseK)
  // [2] callSelfI1Sub(a=r1, b=0, delta1<0)
  // [4] callSelfI1Sub(a=r2, b=0, delta2<0)
  // [6] iAdd(a=r3, b=r1, c=r2) (or swapped)
  // [8] retSelfI(a=r3)
  // (Trailing unreachable retI from implicit return guard is allowed.)
  if (baseK != null && code.length >= 10) {
    final w1 = code[2];
    final c1 = code[3];
    final w2 = code[4];
    final c2 = code[5];
    final w3 = code[6];
    final c3 = code[7];
    final w4 = code[8];
    if ((w1 & 0xFF) == QudsOp.callSelfI1Sub &&
        ((w1 >> 18) & 0x3FF) == 0 &&
        (w2 & 0xFF) == QudsOp.callSelfI1Sub &&
        ((w2 >> 18) & 0x3FF) == 0 &&
        (w3 & 0xFF) == QudsOp.iAdd &&
        (w4 & 0xFF) == QudsOp.retSelfI) {
      final r1 = (w1 >> 8) & 0x3FF;
      final r2 = (w2 >> 8) & 0x3FF;
      final r3 = (w3 >> 8) & 0x3FF;
      final addB = (w3 >> 18) & 0x3FF;
      final retA = (w4 >> 8) & 0x3FF;
      final d1 = _unpackSignedDelta10(c1);
      final d2 = _unpackSignedDelta10(c2);
      if (r1 != 0 &&
          r2 != 0 &&
          r1 != r2 &&
          retA == r3 &&
          ((addB == r1 && c3 == r2) || (addB == r2 && c3 == r1)) &&
          d1 < 0 &&
          d2 < 0) {
        return QudsPureIntSelfRecSpec(
          baseK: baseK,
          isBinaryAddRec: true,
          delta1: d1,
          delta2: d2,
        );
      }
    }
  }
  return QudsPureIntSelfRecSpec(baseK: baseK, isBinaryAddRec: false);
}

int _bankFor(_RegKind k) => switch (k) {
      _RegKind.intT => _Bank.i,
      _RegKind.doubleT => _Bank.f,
      _RegKind.listIntT => _Bank.il,
      _RegKind.listDoubleT => _Bank.fl,
      _RegKind.objT || _RegKind.unknown || _RegKind.emptyList => _Bank.o,
    };

/// Matches general-purpose 2-statement counted array loops:
/// - `I_LIST_FILL` / `F_LIST_FILL`: `while k <=/< lim: list.add(val); k += 1`
/// - `I_LIST_STRIDE_SET`: `while m <=/< lim: list[m] = val; m += stride`
/// - `I_LIST_SUM_RANGE` / `F_LIST_SUM_RANGE`: `while i <=/< lim: acc += list[i]; i += 1`
/// - `F_STRIDED_DOT`: `while p <=/< lim: acc += a[lin1(p)] * b[lin2(p)]; p += 1`
bool _isIncrementByOne(Statement stmt, String varName) {
  if (stmt is! Binding || stmt.name != varName) return false;
  if (stmt.mode == BindingMode.lateFinal ||
      stmt.mode == BindingMode.lateMutable) {
    return false;
  }
  if (stmt.operator == '+=' &&
      stmt.value is Literal &&
      (stmt.value as Literal).value == 1) {
    return true;
  }
  if (stmt.operator == '=' && stmt.value is BinaryExpression) {
    final b = stmt.value as BinaryExpression;
    if (b.operator == '+' &&
        b.left is Identifier &&
        (b.left as Identifier).name == varName &&
        b.right is Literal &&
        (b.right as Literal).value == 1) {
      return true;
    }
  }
  return false;
}

String? _matchIdentSquare(Expression expr) {
  if (expr is BinaryExpression &&
      expr.operator == '*' &&
      expr.left is Identifier &&
      expr.right is Identifier) {
    final l = (expr.left as Identifier).name;
    final r = (expr.right as Identifier).name;
    if (l == r) return l;
  }
  return null;
}

bool _isNumLit(Expression expr, double expected) =>
    expr is Literal &&
    expr.value is num &&
    (expr.value as num).toDouble() == expected;

bool _matchMul2Pair(Expression expr, String xName, String yName) {
  if (expr is! BinaryExpression || expr.operator != '*') return false;
  bool isPair(Expression a, Expression b) =>
      a is Identifier &&
      b is Identifier &&
      ((a.name == xName && b.name == yName) ||
          (a.name == yName && b.name == xName));
  // (2.0 * x) * y or (x * 2.0) * y
  if (expr.left is BinaryExpression &&
      (expr.left as BinaryExpression).operator == '*' &&
      expr.right is Identifier) {
    final l = expr.left as BinaryExpression;
    if (_isNumLit(l.left, 2.0) && isPair(l.right, expr.right)) return true;
    if (_isNumLit(l.right, 2.0) && isPair(l.left, expr.right)) return true;
    if (isPair(l.left, l.right) && _isNumLit(expr.right, 2.0)) return true;
  }
  // 2.0 * (x * y)
  if (_isNumLit(expr.left, 2.0) &&
      expr.right is BinaryExpression &&
      (expr.right as BinaryExpression).operator == '*') {
    final r = expr.right as BinaryExpression;
    if (isPair(r.left, r.right)) return true;
  }
  return false;
}

int _dynCompoundOp(String op) => switch (op) {
      '+=' => _DynBinOp.add,
      '-=' => _DynBinOp.sub,
      '*=' => _DynBinOp.mul,
      '/=' => _DynBinOp.div,
      '~/=' => _DynBinOp.idiv,
      '%=' => _DynBinOp.mod,
      _ => throw const _UnsupportedBytecode(),
    };

int? _unaryMathIntr(String name) => switch (name) {
      'sin' => _Intr.sin,
      'cos' => _Intr.cos,
      'tan' => _Intr.tan,
      'abs' => _Intr.abs,
      'exp' => _Intr.exp,
      'log' => _Intr.log,
      'floor' => _Intr.floor,
      'ceil' => _Intr.ceil,
      'round' => _Intr.round,
      _ => null,
    };

int? _binaryMathIntr(String name) => switch (name) {
      'pow' => _Intr.pow,
      'min' => _Intr.min,
      'max' => _Intr.max,
      _ => null,
    };

abstract class _RegFnCompilerBase {
  _RegFnCompilerBase(
    this.compiler,
    this.name, {
    required this.isMain,
    required this.selfFnIdx,
  });

  final QudsBytecodeCompiler compiler;
  final String name;
  final bool isMain;
  final int selfFnIdx;
  final List<int> _code = [];
  final List<int> _lines = [];
  final List<int> _iConsts = [];
  final Map<int, int> _iConstMap = {};
  final List<double> _fConsts = [];
  final Map<double, int> _fConstMap = {};
  final List<Object?> _oConsts = [];
  final List<QudsBytecodeCallSite> _callSites = [];
  final List<_LoopPatch> _loopStack = [];
  final Map<String, _RegKind> _varKinds = {};
  final Map<String, int> _varRegs = {};
  final Set<String> _emptyListCandidates = {};

  /// Hoisted read-only constant registers (populated in prologue for functions
  /// containing loops so hot loops never re-load numeric literals!).
  final Map<int, int> _hoistedIRegs = {};
  final Map<double, int> _hoistedFRegs = {};

  /// Local basic-block Common Subexpression Elimination (CSE) caches for pure
  /// float/int binary operations. Automatically invalidated whenever an operand
  /// or destination register is written, reclaimed, or across control-flow merges.
  final Map<(int, int, int), int> _cseF = {};
  final Map<(int, int, int), int> _cseI = {};

  /// Patch list for `CALL_FN_SELF_I1_SUB` instructions whose final `iSize` is
  /// patched once function compilation completes.
  final List<(int ip, int delta)> _selfCallPatches = [];
  final List<int> _selfRetPatches = [];
  bool _isPureIntSelfRec = false;
  int _iNext = 0;
  int _fNext = 0;
  int _oNext = 0;
  int _ilNext = 0;
  int _flNext = 0;
  int _iMax = 0;
  int _fMax = 0;
  int _oMax = 0;
  int _ilMax = 0;
  int _flMax = 0;

  void _hoistLoopConstants(List<Statement> stmts, int line);
  bool _tryEmitFusedWhileLatch(Statement stmt, int loopStart);
  (int iterReg, int limitReg, bool inclusive)? _tryMatchCountedWhile(
    WhileStatement stmt,
  );
  bool _tryEmitRetSelfIfLeK(
    IfStatement stmt,
    _RegKind? expectedReturnKind,
    int line,
  );
  int? _localFloatReg(String name);
  bool _tryEmitFusedNumericLoop(WhileStatement stmt, int line);
  bool _tryEmitFusedArrayLoop(WhileStatement stmt, int line);
  bool _tryCompileVoidExprStmt(Expression expr, int line);
  void _compileCompoundAssign(
    String op,
    _RegKind kind,
    int dstReg,
    Expression rhsExpr,
    int line,
  );
  List<int> _emitJumpIfFalse(Expression cond, int line);
  void _patchJumpList(List<int> jumps, int targetIp);
  bool _tryEmitFusedFloatBinary(BinaryExpression expr, int dstReg, int line);

  void _clearCse() {
    _cseF.clear();
    _cseI.clear();
  }

  void _invalidateF(int reg) {
    if (_cseF.isEmpty) return;
    _cseF.removeWhere((k, v) => v == reg || k.$2 == reg || k.$3 == reg);
  }

  void _invalidateI(int reg) {
    if (_cseI.isEmpty) return;
    _cseI.removeWhere((k, v) => v == reg || k.$2 == reg || k.$3 == reg);
  }

  void _pruneCseTemps() {
    if (_cseF.isNotEmpty) {
      _cseF.removeWhere(
        (k, v) => v >= _fNext || k.$2 >= _fNext || k.$3 >= _fNext,
      );
    }
    if (_cseI.isNotEmpty) {
      _cseI.removeWhere(
        (k, v) => v >= _iNext || k.$2 >= _iNext || k.$3 >= _iNext,
      );
    }
  }

  (int, int, int) _cseKey(int op, int r1, int r2) {
    final commutative = op == QudsOp.fAdd ||
        op == QudsOp.fMul ||
        op == QudsOp.iAdd ||
        op == QudsOp.iMul;
    if (commutative && r1 > r2) return (op, r2, r1);
    return (op, r1, r2);
  }

  int _allocI() {
    final r = _iNext++;
    if (_iNext > _iMax) _iMax = _iNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocF() {
    final r = _fNext++;
    if (_fNext > _fMax) _fMax = _fNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocO() {
    final r = _oNext++;
    if (_oNext > _oMax) _oMax = _oNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocIL() {
    final r = _ilNext++;
    if (_ilNext > _ilMax) _ilMax = _ilNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocFL() {
    final r = _flNext++;
    if (_flNext > _flMax) _flMax = _flNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocFor(_RegKind kind) => switch (kind) {
        _RegKind.intT => _allocI(),
        _RegKind.doubleT => _allocF(),
        _RegKind.listIntT => _allocIL(),
        _RegKind.listDoubleT => _allocFL(),
        _RegKind.objT || _RegKind.unknown || _RegKind.emptyList => _allocO(),
      };

  int _addIConst(int v) {
    final idx = _iConstMap[v];
    if (idx != null) return idx;
    final n = _iConsts.length;
    _iConsts.add(v);
    _iConstMap[v] = n;
    return n;
  }

  int _addFConst(double v) {
    final idx = _fConstMap[v];
    if (idx != null) return idx;
    final n = _fConsts.length;
    _fConsts.add(v);
    _fConstMap[v] = n;
    return n;
  }

  int _addOConst(Object? v) {
    for (var i = 0; i < _oConsts.length; i++) {
      if (identical(_oConsts[i], v) ||
          (_oConsts[i].runtimeType == v.runtimeType && _oConsts[i] == v)) {
        return i;
      }
    }
    _oConsts.add(v);
    return _oConsts.length - 1;
  }

  int _emit(int op, int a, int b, int c, int line) {
    final ip = _code.length;
    _code.add((op & 0xFF) | ((a & 0x3FF) << 8) | ((b & 0x3FF) << 18));
    _code.add(c);
    _lines.add(line);
    // Keep CSE caches sound whenever any register is modified or control transfers.
    switch (op) {
      case QudsOp.fLoadK:
      case QudsOp.fMove:
      case QudsOp.fAdd:
      case QudsOp.fSub:
      case QudsOp.fMul:
      case QudsOp.fDiv:
      case QudsOp.fNeg:
      case QudsOp.fMulAdd:
      case QudsOp.fSqrt:
      case QudsOp.fIntrinsic:
      case QudsOp.fIntrinsic2:
      case QudsOp.iToF:
      case QudsOp.iDivF:
      case QudsOp.floatListGet:
      case QudsOp.oToF:
      case QudsOp.fSqrSum:
      case QudsOp.fSqrDiffAdd:
      case QudsOp.fMul2Add:
      case QudsOp.fInvSqrt:
      case QudsOp.fCube:
      case QudsOp.fSubListGet:
      case QudsOp.fSqrSumAdd:
        _invalidateF(a);
      case QudsOp.iLoadK:
      case QudsOp.iLoadImm:
      case QudsOp.iMove:
      case QudsOp.iAdd:
      case QudsOp.iAddImm:
      case QudsOp.iSub:
      case QudsOp.iMul:
      case QudsOp.iIdiv:
      case QudsOp.iMod:
      case QudsOp.iNeg:
      case QudsOp.fToI:
      case QudsOp.intListGet:
      case QudsOp.iAddListGet:
      case QudsOp.intListLen:
      case QudsOp.floatListLen:
      case QudsOp.objListLen:
      case QudsOp.oToI:
        _invalidateI(a);
      case QudsOp.jump:
      case QudsOp.iIncJump:
      case QudsOp.iAddJump:
      case QudsOp.iIncJlt:
      case QudsOp.iIncJle:
      case QudsOp.iListFill:
      case QudsOp.fListFill:
      case QudsOp.iListStrideSet:
      case QudsOp.iListSumRange:
      case QudsOp.fListSumRange:
      case QudsOp.fStridedDot:
      case QudsOp.fQuadEscapeLoop:
      case QudsOp.fPairwiseForceLoop:
      case QudsOp.fQuadEscapeRow:
      case QudsOp.fPairwiseStep2D:
      case QudsOp.fMatMulSum:
      case QudsOp.fListFillLcg:
      case QudsOp.fListAxpy:
      case QudsOp.callFn:
      case QudsOp.callFnI1:
      case QudsOp.callSelfI1Sub:
      case QudsOp.retI:
      case QudsOp.retF:
      case QudsOp.retO:
      case QudsOp.retVoid:
      case QudsOp.retSelfI:
      case QudsOp.retSelfIfLeK:
        _clearCse();
      default:
        break;
    }
    return ip;
  }

  void _patchC(int ip, int c) {
    _code[ip + 1] = c;
  }

  bool _containsLoop(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is WhileStatement || s is ForStatement || s is RepeatStatement) {
        return true;
      }
      if (s is IfStatement) {
        if (_containsLoop(s.thenBody) || _containsLoop(s.elseBody)) return true;
      }
    }
    return false;
  }

  void _inferAllLocals(List<Statement> stmts) {
    compiler._inferStmtsEnv(
      stmts,
      _varKinds,
      isMain: isMain,
      outEmptyListCandidates: _emptyListCandidates,
    );

    for (final entry in _varKinds.entries) {
      if (!_varRegs.containsKey(entry.key)) {
        _varRegs[entry.key] = _allocFor(entry.value);
      }
    }
  }

  QudsBytecodeFunction compileFunction(FunctionDeclaration fn) {
    final paramKinds = compiler._fnParamKinds[fn.name]!;
    final paramBanks = Int32List(fn.parameters.length);
    final paramRegs = Int32List(fn.parameters.length);

    for (var i = 0; i < fn.parameters.length; i++) {
      final pName = fn.parameters[i].name;
      final pk = paramKinds[i];
      _varKinds[pName] = pk;
      final reg = _allocFor(pk);
      _varRegs[pName] = reg;
      paramBanks[i] = _bankFor(pk);
      paramRegs[i] = reg;
    }

    if (fn.body != null) {
      _inferAllLocals(fn.body!);
      _hoistLoopConstants(fn.body!, fn.span.line);
    }

    final retKind = compiler._fnReturnKinds[fn.name] ?? _RegKind.objT;
    final retBank = _bankFor(retKind);

    // Detect pure 1-int-arg self-recursive function (`fSize==0, oSize==0, ...`)
    _isPureIntSelfRec = fn.parameters.length == 1 &&
        paramKinds[0] == _RegKind.intT &&
        retKind == _RegKind.intT &&
        _fMax == 0 &&
        _oMax == 0 &&
        _ilMax == 0 &&
        _flMax == 0 &&
        fn.body != null &&
        !_containsLoop(fn.body!);

    if (fn.expressionBody != null) {
      final v = _compileExpr(fn.expressionBody!, desired: retKind);
      _emitReturn(v, retKind, fn.span.line);
    } else if (fn.body != null) {
      for (final stmt in fn.body!) {
        _compileStmt(stmt, expectedReturnKind: retKind);
      }
      _emit(QudsOp.retVoid, 0, 0, 0, fn.span.line);
    } else {
      throw const _UnsupportedBytecode();
    }

    // If function ended up using non-int registers, downgrade self-rec ops cleanly
    if (_fMax > 0 || _oMax > 0 || _ilMax > 0 || _flMax > 0) {
      if (_selfCallPatches.isNotEmpty || _selfRetPatches.isNotEmpty) {
        // Recompile safely without pure-int self-rec specialization
        final fallback = _RegFnCompiler(
          compiler,
          name,
          isMain: false,
          selfFnIdx: -1,
        );
        return fallback.compileFunction(fn);
      }
    } else {
      // Patch final `iSize` into all `callSelfI1Sub` and `retSelfI` instructions!
      for (final (ip, delta) in _selfCallPatches) {
        _patchC(ip, (delta * 1024) + (_iMax & 0x3FF));
      }
      for (final ip in _selfRetPatches) {
        _patchC(ip, _iMax);
      }
    }

    QudsPureIntSelfRecSpec? selfRecSpec;
    if (_isPureIntSelfRec &&
        _fMax == 0 &&
        _oMax == 0 &&
        _ilMax == 0 &&
        _flMax == 0 &&
        fn.parameters.length == 1 &&
        retBank == _Bank.i &&
        _selfCallPatches.isNotEmpty) {
      selfRecSpec = _analyzePureIntSelfRec(_code);
    }

    return QudsBytecodeFunction(
      name: name,
      arity: fn.parameters.length,
      iSize: _iMax,
      fSize: _fMax,
      oSize: _oMax,
      ilSize: _ilMax,
      flSize: _flMax,
      paramBanks: paramBanks,
      paramRegs: paramRegs,
      returnBank: retBank,
      code: Int32List.fromList(_code),
      lines: Int32List.fromList(_lines),
      iConsts: _intBufFrom(_iConsts),
      fConsts: Float64List.fromList(_fConsts),
      oConsts: List<Object?>.unmodifiable(_oConsts),
      callSites: List<QudsBytecodeCallSite>.unmodifiable(_callSites),
      pureIntSelfRec: selfRecSpec,
    );
  }

  QudsBytecodeFunction compileMain(List<Statement> stmts) {
    _inferAllLocals(stmts);
    _hoistLoopConstants(stmts, stmts.isEmpty ? 1 : stmts.first.span.line);
    var resBank = _Bank.none;
    var resReg = 0;

    for (var i = 0; i < stmts.length; i++) {
      final stmt = stmts[i];
      final isLast = i == stmts.length - 1;
      if (isLast && stmt is ExpressionStatement) {
        final v = _compileExpr(stmt.expression);
        resBank = v.bank;
        resReg = v.reg;
      } else {
        _compileStmt(stmt);
      }
    }

    final exports = <QudsBytecodeGlobalExport>[];
    for (final entry in compiler._globalSlots.entries) {
      if (compiler._sharedGlobals.contains(entry.key)) continue;
      final reg = _varRegs[entry.key];
      final kind = _varKinds[entry.key];
      if (reg != null && kind != null) {
        exports.add(QudsBytecodeGlobalExport(entry.value, _bankFor(kind), reg));
      }
    }

    _emit(QudsOp.halt, 0, 0, 0, stmts.isEmpty ? 1 : stmts.last.span.line);

    return QudsBytecodeFunction(
      name: '<main>',
      arity: 0,
      iSize: _iMax,
      fSize: _fMax,
      oSize: _oMax,
      ilSize: _ilMax,
      flSize: _flMax,
      paramBanks: Int32List(0),
      paramRegs: Int32List(0),
      returnBank: _Bank.o,
      code: Int32List.fromList(_code),
      lines: Int32List.fromList(_lines),
      iConsts: _intBufFrom(_iConsts),
      fConsts: Float64List.fromList(_fConsts),
      oConsts: List<Object?>.unmodifiable(_oConsts),
      callSites: List<QudsBytecodeCallSite>.unmodifiable(_callSites),
      exports: exports,
      resultBank: resBank,
      resultReg: resReg,
    );
  }

  void _emitReturn(_Val v, _RegKind retKind, int line) {
    final coerced = _coerce(v, retKind, line);
    switch (retKind) {
      case _RegKind.intT:
        if (_isPureIntSelfRec && selfFnIdx >= 0) {
          final ip = _emit(QudsOp.retSelfI, coerced.reg, 0, 0, line);
          _selfRetPatches.add(ip);
        } else {
          _emit(QudsOp.retI, coerced.reg, 0, 0, line);
        }
      case _RegKind.doubleT:
        _emit(QudsOp.retF, coerced.reg, 0, 0, line);
      default:
        final o = _coerce(coerced, _RegKind.objT, line);
        _emit(QudsOp.retO, o.reg, 0, 0, line);
    }
  }

  _Val _coerce(_Val v, _RegKind target, int line) {
    if (v.kind == target) return v;
    if (target == _RegKind.objT && v.kind == _RegKind.listIntT) {
      final dst = _allocO();
      _emit(QudsOp.intListToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.objT && v.kind == _RegKind.listDoubleT) {
      final dst = _allocO();
      _emit(QudsOp.floatListToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.doubleT && v.kind == _RegKind.intT) {
      final dst = _allocF();
      _emit(QudsOp.iToF, dst, v.reg, 0, line);
      return _Val(_RegKind.doubleT, dst, isTemp: true);
    }
    if (target == _RegKind.intT && v.kind == _RegKind.doubleT) {
      final dst = _allocI();
      _emit(QudsOp.fToI, dst, v.reg, 0, line);
      return _Val(_RegKind.intT, dst, isTemp: true);
    }
    if (target == _RegKind.objT && v.kind == _RegKind.intT) {
      final dst = _allocO();
      _emit(QudsOp.iToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.objT && v.kind == _RegKind.doubleT) {
      final dst = _allocO();
      _emit(QudsOp.fToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.intT && v.kind == _RegKind.objT) {
      final dst = _allocI();
      _emit(QudsOp.oToI, dst, v.reg, 0, line);
      return _Val(_RegKind.intT, dst, isTemp: true);
    }
    if (target == _RegKind.doubleT && v.kind == _RegKind.objT) {
      final dst = _allocF();
      _emit(QudsOp.oToF, dst, v.reg, 0, line);
      return _Val(_RegKind.doubleT, dst, isTemp: true);
    }
    return v;
  }

  void _compileStmt(Statement stmt, {_RegKind? expectedReturnKind}) {
    final savedI = _iNext;
    final savedF = _fNext;
    final savedO = _oNext;
    final savedIL = _ilNext;
    final savedFL = _flNext;
    final line = stmt.span.line;

    void restoreTemps() {
      _iNext = savedI;
      _fNext = savedF;
      _oNext = savedO;
      _ilNext = savedIL;
      _flNext = savedFL;
      _pruneCseTemps();
    }

    if (stmt is Binding) {
      if (stmt.mode == BindingMode.lateFinal ||
          stmt.mode == BindingMode.lateMutable) {
        throw const _UnsupportedBytecode();
      }
      if (isMain && compiler._sharedGlobals.contains(stmt.name)) {
        final slot = compiler._ensureGlobal(stmt.name);
        if (stmt.operator == '=') {
          final v = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(QudsOp.oStoreGlobal, v.reg, 0, slot, line);
        } else {
          final cur = _allocO();
          _emit(QudsOp.oLoadGlobal, cur, 0, slot, line);
          final rhs = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(
            QudsOp.oBinOp,
            cur,
            cur,
            (rhs.reg << 8) | _dynCompoundOp(stmt.operator),
            line,
          );
          _emit(QudsOp.oStoreGlobal, cur, 0, slot, line);
        }
        restoreTemps();
        return;
      }

      final reg = _varRegs[stmt.name];
      final kind = _varKinds[stmt.name];
      if (reg == null || kind == null) {
        final slot = compiler._globalSlots[stmt.name];
        if (slot == null) throw const _UnsupportedBytecode();
        if (stmt.operator == '=') {
          final v = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(QudsOp.oStoreGlobal, v.reg, 0, slot, line);
        } else {
          final cur = _allocO();
          _emit(QudsOp.oLoadGlobal, cur, 0, slot, line);
          final rhs = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(
            QudsOp.oBinOp,
            cur,
            cur,
            (rhs.reg << 8) | _dynCompoundOp(stmt.operator),
            line,
          );
          _emit(QudsOp.oStoreGlobal, cur, 0, slot, line);
        }
        restoreTemps();
        return;
      }

      if (stmt.operator == '=') {
        // Fused integer list-accumulation pattern: `acc = acc + intList[idx]`!
        if (kind == _RegKind.intT &&
            stmt.value is BinaryExpression &&
            (stmt.value as BinaryExpression).operator == '+' &&
            (stmt.value as BinaryExpression).left is Identifier &&
            ((stmt.value as BinaryExpression).left as Identifier).name ==
                stmt.name &&
            (stmt.value as BinaryExpression).right is IndexExpression) {
          final idxExpr =
              (stmt.value as BinaryExpression).right as IndexExpression;
          if (compiler._inferExprKind(idxExpr.object, _varKinds) ==
              _RegKind.listIntT) {
            final target = _compileExpr(idxExpr.object);
            final idx = _coerce(
              _compileExpr(idxExpr.index, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            _emit(QudsOp.iAddListGet, reg, target.reg, idx.reg, line);
            restoreTemps();
            return;
          }
        }
        // Fused multiply-add pattern: `acc = acc + (x * y)`!
        if (kind == _RegKind.doubleT &&
            stmt.value is BinaryExpression &&
            (stmt.value as BinaryExpression).operator == '+' &&
            (stmt.value as BinaryExpression).left is Identifier &&
            ((stmt.value as BinaryExpression).left as Identifier).name ==
                stmt.name &&
            (stmt.value as BinaryExpression).right is BinaryExpression &&
            ((stmt.value as BinaryExpression).right as BinaryExpression)
                    .operator ==
                '*') {
          final mul =
              (stmt.value as BinaryExpression).right as BinaryExpression;
          final a = _coerce(
            _compileExpr(mul.left, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final b = _coerce(
            _compileExpr(mul.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          _emit(QudsOp.fMulAdd, reg, a.reg, b.reg, line);
          restoreTemps();
          return;
        }
        if (stmt.value is ListExpression &&
            (stmt.value as ListExpression).elements.isEmpty) {
          if (kind == _RegKind.listIntT) {
            _emit(QudsOp.newIntList, reg, 0, 0, line);
          } else if (kind == _RegKind.listDoubleT) {
            _emit(QudsOp.newFloatList, reg, 0, 0, line);
          } else {
            _emit(QudsOp.newObjList, reg, 0, 0, line);
          }
        } else if ((kind == _RegKind.listIntT ||
                kind == _RegKind.listDoubleT) &&
            stmt.value is CallExpression &&
            (stmt.value as CallExpression).callee is MemberAccess &&
            ((stmt.value as CallExpression).callee as MemberAccess).object
                is Identifier &&
            (((stmt.value as CallExpression).callee as MemberAccess).object
                        as Identifier)
                    .name ==
                'List' &&
            ((stmt.value as CallExpression).callee as MemberAccess).name ==
                'filled' &&
            (stmt.value as CallExpression).arguments.length == 2 &&
            (stmt.value as CallExpression)
                .arguments
                .every((a) => a.name == null)) {
          final call = stmt.value as CallExpression;
          final lenReg = _coerce(
            _compileExpr(call.arguments[0].value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          ).reg;
          final zeroReg = _allocI();
          _emit(QudsOp.iLoadImm, zeroReg, 0, 0, line);
          if (kind == _RegKind.listIntT) {
            final valReg = _coerce(
              _compileExpr(call.arguments[1].value, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            ).reg;
            _emit(QudsOp.newIntList, reg, 0, 0, line);
            final descIdx = _addOConst(Int32List.fromList([2, lenReg, valReg]));
            _emit(QudsOp.iListFill, reg, zeroReg, descIdx, line);
          } else {
            final valReg = _coerce(
              _compileExpr(call.arguments[1].value, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            ).reg;
            _emit(QudsOp.newFloatList, reg, 0, 0, line);
            final descIdx = _addOConst(Int32List.fromList([2, lenReg, valReg]));
            _emit(QudsOp.fListFill, reg, zeroReg, descIdx, line);
          }
        } else {
          _compileExprInto(stmt.value, kind, reg);
        }
      } else {
        _compileCompoundAssign(stmt.operator, kind, reg, stmt.value, line);
      }
      restoreTemps();
      return;
    }

    if (stmt is IndexAssignment) {
      if (stmt.operator != '=') throw const _UnsupportedBytecode();
      final listVal = _compileExpr(stmt.target.object);
      final rawIdx = _compileExpr(stmt.target.index, desired: _RegKind.intT);
      if (rawIdx.kind != _RegKind.intT && rawIdx.kind != _RegKind.doubleT) {
        // Non-numeric keys (e.g., Map["key"] = val) belong on the Universal VM.
        throw const _UnsupportedBytecode();
      }
      final idxVal = _coerce(rawIdx, _RegKind.intT, line);
      if (listVal.kind == _RegKind.listIntT) {
        final rhs = _coerce(
          _compileExpr(stmt.value, desired: _RegKind.intT),
          _RegKind.intT,
          line,
        );
        _emit(QudsOp.intListSet, listVal.reg, idxVal.reg, rhs.reg, line);
      } else if (listVal.kind == _RegKind.listDoubleT) {
        final rhs = _coerce(
          _compileExpr(stmt.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.floatListSet, listVal.reg, idxVal.reg, rhs.reg, line);
      } else {
        final rhs = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
        _emit(QudsOp.objListSet, listVal.reg, idxVal.reg, rhs.reg, line);
      }
      restoreTemps();
      return;
    }

    if (stmt is ExpressionStatement) {
      // Avoid emitting dead `O_LOAD_K(null)` for void statement calls like
      // `list.add(x)` and `print(x)` inside hot loops!
      if (!_tryCompileVoidExprStmt(stmt.expression, line)) {
        _compileExpr(stmt.expression);
      }
      restoreTemps();
      return;
    }

    if (stmt is ReturnStatement) {
      if (stmt.value == null) {
        _emit(QudsOp.retVoid, 0, 0, 0, line);
      } else {
        final rk = expectedReturnKind ?? _RegKind.objT;
        final v = _compileExpr(stmt.value!, desired: rk);
        _emitReturn(v, rk, line);
      }
      restoreTemps();
      return;
    }

    if (stmt is IfStatement) {
      if (_tryEmitRetSelfIfLeK(stmt, expectedReturnKind, line)) {
        restoreTemps();
        return;
      }
      final jFalse = _emitJumpIfFalse(stmt.condition, line);
      for (final s in stmt.thenBody) {
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      if (stmt.elseBody.isNotEmpty) {
        final jEnd = _emit(QudsOp.jump, 0, 0, 0, line);
        _clearCse();
        _patchJumpList(jFalse, _code.length);
        for (final s in stmt.elseBody) {
          _compileStmt(s, expectedReturnKind: expectedReturnKind);
        }
        _patchC(jEnd, _code.length);
      } else {
        _patchJumpList(jFalse, _code.length);
      }
      _clearCse();
      restoreTemps();
      return;
    }

    if (stmt is WhileStatement) {
      if (stmt.elseBody.isNotEmpty) throw const _UnsupportedBytecode();
      if (_tryEmitFusedArrayLoop(stmt, line) ||
          _tryEmitFusedNumericLoop(stmt, line)) {
        restoreTemps();
        return;
      }
      // Loop Inversion with fused counted back-edge (`I_INC_JLT` / `I_INC_JLE`)
      // when `while i < limit:` or `while i <= limit:` ends with `i = i + 1`
      // (or `i += 1`) and has no `continue` statements in the body.
      final inverted = _tryMatchCountedWhile(stmt);
      if (inverted != null) {
        final (iterReg, limitReg, inclusive) = inverted;
        final preExitIp = _emit(
          inclusive ? QudsOp.iJgt : QudsOp.iJge,
          iterReg,
          limitReg,
          0,
          line,
        );
        _clearCse();
        final loopBody = _code.length;
        final patch = _LoopPatch(loopBody);
        _loopStack.add(patch);
        final body = stmt.body;
        for (var i = 0; i < body.length - 1; i++) {
          _compileStmt(body[i], expectedReturnKind: expectedReturnKind);
        }
        _emit(
          inclusive ? QudsOp.iIncJle : QudsOp.iIncJlt,
          iterReg,
          limitReg,
          loopBody,
          body.last.span.line,
        );
        final afterLoop = _code.length;
        _clearCse();
        _patchC(preExitIp, afterLoop);
        for (final b in patch.breaks) {
          _patchC(b, afterLoop);
        }
        _loopStack.removeLast();
        restoreTemps();
        return;
      }

      _clearCse();
      final loopStart = _code.length;
      final patch = _LoopPatch(loopStart);
      _loopStack.add(patch);
      final exitJumps = _emitJumpIfFalse(stmt.condition, line);
      // Keep condition temporaries pinned across the loop body so pure
      // subexpressions computed in the loop header (e.g. `zx * zx`) can be
      // reused by the body via local CSE with zero extra ops!
      var fusedLatch = false;
      final body = stmt.body;
      for (var i = 0; i < body.length; i++) {
        final s = body[i];
        if (i == body.length - 1 && _tryEmitFusedWhileLatch(s, loopStart)) {
          fusedLatch = true;
          break;
        }
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      if (!fusedLatch) {
        _emit(QudsOp.jump, 0, 0, loopStart, line);
      }
      final afterLoop = _code.length;
      _clearCse();
      _patchJumpList(exitJumps, afterLoop);
      for (final b in patch.breaks) {
        _patchC(b, afterLoop);
      }
      for (final c in patch.continues) {
        _patchC(c, loopStart);
      }
      _loopStack.removeLast();
      restoreTemps();
      return;
    }

    if (stmt is ForStatement) {
      if (stmt.awaiting ||
          stmt.index != null ||
          stmt.elseBody.isNotEmpty ||
          stmt.iterable is! RangeExpression) {
        throw const _UnsupportedBytecode();
      }
      final range = stmt.iterable as RangeExpression;
      final iterReg = _varRegs[stmt.name]!;
      _compileExprInto(range.start, _RegKind.intT, iterReg);
      final endReg = _allocI();
      _compileExprInto(range.end, _RegKind.intT, endReg);
      int? stepImm;
      var stepReg = -1;
      if (stmt.step == null) {
        stepImm = 1;
      } else if (stmt.step is Literal && (stmt.step as Literal).value is int) {
        stepImm = (stmt.step as Literal).value as int;
      } else {
        stepReg = _allocI();
        _compileExprInto(stmt.step!, _RegKind.intT, stepReg);
      }

      if (stepImm == 1) {
        final preExitIp = _emit(
          range.inclusive ? QudsOp.iJgt : QudsOp.iJge,
          iterReg,
          endReg,
          0,
          line,
        );
        _clearCse();
        final loopBody = _code.length;
        final patch = _LoopPatch(-1);
        _loopStack.add(patch);
        for (final s in stmt.body) {
          _compileStmt(s, expectedReturnKind: expectedReturnKind);
        }
        final stepIp = _code.length;
        _emit(
          range.inclusive ? QudsOp.iIncJle : QudsOp.iIncJlt,
          iterReg,
          endReg,
          loopBody,
          line,
        );
        final afterLoop = _code.length;
        _clearCse();
        _patchC(preExitIp, afterLoop);
        for (final b in patch.breaks) {
          _patchC(b, afterLoop);
        }
        for (final c in patch.continues) {
          _patchC(c, stepIp);
        }
        _loopStack.removeLast();
        restoreTemps();
        return;
      }

      _clearCse();
      final loopStart = _code.length;
      final exitIp = _emit(
        range.inclusive ? QudsOp.iJgt : QudsOp.iJge,
        iterReg,
        endReg,
        0,
        line,
      );
      final patch = _LoopPatch(-1);
      _loopStack.add(patch);
      for (final s in stmt.body) {
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      final stepIp = _code.length;
      if (stepImm != null && stepImm >= -512 && stepImm <= 511) {
        _emit(QudsOp.iIncJump, iterReg, stepImm + 512, loopStart, line);
      } else if (stepImm != null) {
        _emit(QudsOp.iAddImm, iterReg, iterReg, stepImm, line);
        _emit(QudsOp.jump, 0, 0, loopStart, line);
      } else {
        _emit(QudsOp.iAddJump, iterReg, stepReg, loopStart, line);
      }
      final afterLoop = _code.length;
      _clearCse();
      _patchC(exitIp, afterLoop);
      for (final b in patch.breaks) {
        _patchC(b, afterLoop);
      }
      for (final c in patch.continues) {
        _patchC(c, stepIp);
      }
      _loopStack.removeLast();
      restoreTemps();
      return;
    }

    if (stmt is RepeatStatement) {
      if (stmt.count == null) throw const _UnsupportedBytecode();
      final cntReg = _allocI();
      _compileExprInto(stmt.count!, _RegKind.intT, cntReg);
      final zeroConst = _addIConst(0);
      _clearCse();
      final loopStart = _code.length;
      final exitIp = _emit(QudsOp.iJleK, cntReg, zeroConst, 0, line);
      final patch = _LoopPatch(-1);
      _loopStack.add(patch);
      for (final s in stmt.body) {
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      final stepIp = _code.length;
      _emit(QudsOp.iIncJump, cntReg, 511, loopStart, line);
      final afterLoop = _code.length;
      _clearCse();
      _patchC(exitIp, afterLoop);
      for (final b in patch.breaks) {
        _patchC(b, afterLoop);
      }
      for (final c in patch.continues) {
        _patchC(c, stepIp);
      }
      _loopStack.removeLast();
      restoreTemps();
      return;
    }

    if (stmt is BreakStatement && stmt.label == null && _loopStack.isNotEmpty) {
      _loopStack.last.breaks.add(_emit(QudsOp.jump, 0, 0, 0, line));
      return;
    }

    if (stmt is ContinueStatement &&
        stmt.label == null &&
        _loopStack.isNotEmpty) {
      _loopStack.last.continues.add(_emit(QudsOp.jump, 0, 0, 0, line));
      return;
    }

    throw const _UnsupportedBytecode();
  }

  void _compileExprInto(Expression expr, _RegKind dstKind, int dstReg) {
    final line = expr.span.line;

    if (dstKind == _RegKind.intT && expr is Literal && expr.value is int) {
      final v = expr.value as int;
      final hoisted = _hoistedIRegs[v];
      if (hoisted != null) {
        _emit(QudsOp.iMove, dstReg, hoisted, 0, line);
        return;
      }
      if (v >= -2147483648 && v <= 2147483647) {
        _emit(QudsOp.iLoadImm, dstReg, 0, v, line);
      } else {
        _emit(QudsOp.iLoadK, dstReg, 0, _addIConst(v), line);
      }
      return;
    }

    if (dstKind == _RegKind.doubleT && expr is Literal && expr.value is num) {
      final d = (expr.value as num).toDouble();
      final hoisted = _hoistedFRegs[d];
      if (hoisted != null) {
        _emit(QudsOp.fMove, dstReg, hoisted, 0, line);
        return;
      }
      _emit(QudsOp.fLoadK, dstReg, 0, _addFConst(d), line);
      return;
    }

    if (dstKind == _RegKind.intT &&
        expr is BinaryExpression &&
        (expr.operator == '+' || expr.operator == '-') &&
        expr.right is Literal &&
        (expr.right as Literal).value is int) {
      final rv = (expr.right as Literal).value as int;
      final delta = expr.operator == '+' ? rv : -rv;
      if (delta >= -2147483648 && delta <= 2147483647) {
        final l = _coerce(
          _compileExpr(expr.left, desired: _RegKind.intT),
          _RegKind.intT,
          line,
        );
        _emit(QudsOp.iAddImm, dstReg, l.reg, delta, line);
        return;
      }
    }

    if (expr is BinaryExpression) {
      if (_tryCompileBinaryInto(expr, dstKind, dstReg)) return;
    }

    if (dstKind == _RegKind.doubleT && expr is CallExpression) {
      if (_tryCompileCallInto(expr, dstKind, dstReg)) return;
    }

    final val = _compileExpr(expr, desired: dstKind);
    final coerced = _coerce(val, dstKind, line);
    if (coerced.reg == dstReg) return;
    switch (dstKind) {
      case _RegKind.intT:
        _emit(QudsOp.iMove, dstReg, coerced.reg, 0, line);
      case _RegKind.doubleT:
        _emit(QudsOp.fMove, dstReg, coerced.reg, 0, line);
      case _RegKind.listIntT:
        _emit(QudsOp.ilMove, dstReg, coerced.reg, 0, line);
      case _RegKind.listDoubleT:
        _emit(QudsOp.flMove, dstReg, coerced.reg, 0, line);
      default:
        _emit(QudsOp.oMove, dstReg, coerced.reg, 0, line);
    }
  }

  bool _tryCompileBinaryInto(
      BinaryExpression expr, _RegKind dstKind, int dstReg) {
    final line = expr.span.line;
    final op = expr.operator;
    final lK = compiler._inferExprKind(expr.left, _varKinds);
    final rK = compiler._inferExprKind(expr.right, _varKinds);

    if (dstKind == _RegKind.intT &&
        lK == _RegKind.intT &&
        rK == _RegKind.intT &&
        const {'+', '-', '*', '~/', '%'}.contains(op)) {
      if ((op == '+' || op == '-') &&
          expr.right is Literal &&
          (expr.right as Literal).value is int) {
        final rv = (expr.right as Literal).value as int;
        final delta = op == '+' ? rv : -rv;
        if (delta >= -2147483648 && delta <= 2147483647) {
          final l = _coerce(
            _compileExpr(expr.left, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.iAddImm, dstReg, l.reg, delta, line);
          return true;
        }
      }
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.iAdd,
        '-' => QudsOp.iSub,
        '*' => QudsOp.iMul,
        '~/' => QudsOp.iIdiv,
        '%' => QudsOp.iMod,
        _ => throw const _UnsupportedBytecode(),
      };
      if (opcode == QudsOp.iAdd ||
          opcode == QudsOp.iSub ||
          opcode == QudsOp.iMul) {
        final key = _cseKey(opcode, l.reg, r.reg);
        final cached = _cseI[key];
        if (cached != null) {
          if (cached != dstReg) _emit(QudsOp.iMove, dstReg, cached, 0, line);
          return true;
        }
        _emit(opcode, dstReg, l.reg, r.reg, line);
        if (dstReg != l.reg && dstReg != r.reg) {
          _cseI[key] = dstReg;
        }
        return true;
      }
      _emit(opcode, dstReg, l.reg, r.reg, line);
      return true;
    }

    if (dstKind == _RegKind.doubleT &&
        QudsBytecodeCompiler._isNumKind(lK) &&
        QudsBytecodeCompiler._isNumKind(rK) &&
        const {'+', '-', '*', '/'}.contains(op)) {
      if (op == '/' && lK == _RegKind.intT && rK == _RegKind.intT) {
        final l = _compileExpr(expr.left, desired: _RegKind.intT);
        final r = _compileExpr(expr.right, desired: _RegKind.intT);
        _emit(QudsOp.iDivF, dstReg, l.reg, r.reg, line);
        return true;
      }
      if (_tryEmitFusedFloatBinary(expr, dstReg, line)) return true;
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.fAdd,
        '-' => QudsOp.fSub,
        '*' => QudsOp.fMul,
        '/' => QudsOp.fDiv,
        _ => throw const _UnsupportedBytecode(),
      };
      final key = _cseKey(opcode, l.reg, r.reg);
      final cached = _cseF[key];
      if (cached != null) {
        if (cached != dstReg) _emit(QudsOp.fMove, dstReg, cached, 0, line);
        return true;
      }
      _emit(opcode, dstReg, l.reg, r.reg, line);
      if (dstReg != l.reg && dstReg != r.reg) {
        _cseF[key] = dstReg;
      }
      return true;
    }

    return false;
  }

  _Val? _tryCompileTypedBinaryExpr(BinaryExpression expr, _RegKind inferred) {
    final line = expr.span.line;
    final op = expr.operator;
    final lK = compiler._inferExprKind(expr.left, _varKinds);
    final rK = compiler._inferExprKind(expr.right, _varKinds);

    if (inferred == _RegKind.intT &&
        lK == _RegKind.intT &&
        rK == _RegKind.intT &&
        const {'+', '-', '*', '~/', '%'}.contains(op)) {
      if ((op == '+' || op == '-') &&
          expr.right is Literal &&
          (expr.right as Literal).value is int) {
        final rv = (expr.right as Literal).value as int;
        final delta = op == '+' ? rv : -rv;
        if (delta >= -2147483648 && delta <= 2147483647) {
          final l = _coerce(
            _compileExpr(expr.left, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          final dst = _allocI();
          _emit(QudsOp.iAddImm, dst, l.reg, delta, line);
          return _Val(_RegKind.intT, dst, isTemp: true);
        }
      }
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.iAdd,
        '-' => QudsOp.iSub,
        '*' => QudsOp.iMul,
        '~/' => QudsOp.iIdiv,
        '%' => QudsOp.iMod,
        _ => throw const _UnsupportedBytecode(),
      };
      if (opcode == QudsOp.iAdd ||
          opcode == QudsOp.iSub ||
          opcode == QudsOp.iMul) {
        final key = _cseKey(opcode, l.reg, r.reg);
        final cached = _cseI[key];
        if (cached != null) {
          return _Val(_RegKind.intT, cached, isTemp: false);
        }
        final dst = _allocI();
        _emit(opcode, dst, l.reg, r.reg, line);
        _cseI[key] = dst;
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      final dst = _allocI();
      _emit(opcode, dst, l.reg, r.reg, line);
      return _Val(_RegKind.intT, dst, isTemp: true);
    }

    if (inferred == _RegKind.doubleT &&
        QudsBytecodeCompiler._isNumKind(lK) &&
        QudsBytecodeCompiler._isNumKind(rK) &&
        const {'+', '-', '*', '/'}.contains(op)) {
      if (op == '/' && lK == _RegKind.intT && rK == _RegKind.intT) {
        final l = _compileExpr(expr.left, desired: _RegKind.intT);
        final r = _compileExpr(expr.right, desired: _RegKind.intT);
        final dst = _allocF();
        _emit(QudsOp.iDivF, dst, l.reg, r.reg, line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      final probeDst = _allocF();
      if (_tryEmitFusedFloatBinary(expr, probeDst, line)) {
        return _Val(_RegKind.doubleT, probeDst, isTemp: true);
      }
      _fNext--;
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.fAdd,
        '-' => QudsOp.fSub,
        '*' => QudsOp.fMul,
        '/' => QudsOp.fDiv,
        _ => throw const _UnsupportedBytecode(),
      };
      final key = _cseKey(opcode, l.reg, r.reg);
      final cached = _cseF[key];
      if (cached != null) {
        return _Val(_RegKind.doubleT, cached, isTemp: false);
      }
      final dst = _allocF();
      _emit(opcode, dst, l.reg, r.reg, line);
      _cseF[key] = dst;
      return _Val(_RegKind.doubleT, dst, isTemp: true);
    }

    return null;
  }

  int? _localFloatSquareReg(Expression expr) {
    if (expr is! BinaryExpression || expr.operator != '*') return null;
    if (expr.left is! Identifier || expr.right is! Identifier) return null;
    final name = (expr.left as Identifier).name;
    if ((expr.right as Identifier).name != name) return null;
    return _localFloatReg(name);
  }

  bool _isMathCallNamed(CallExpression expr, String expected) {
    if (expr.callee is Identifier) {
      return (expr.callee as Identifier).name == expected;
    }
    if (expr.callee is MemberAccess) {
      final m = expr.callee as MemberAccess;
      return m.name == expected &&
          m.object is Identifier &&
          compiler._mathPrefixes.contains((m.object as Identifier).name);
    }
    return false;
  }

  bool _isMathIntrinsicCall(CallExpression expr) {
    if (expr.arguments.any((a) => a.name != null)) return false;
    String? mathName;
    if (expr.callee is Identifier) {
      mathName = (expr.callee as Identifier).name;
    } else if (expr.callee is MemberAccess) {
      final m = expr.callee as MemberAccess;
      if (m.object is Identifier &&
          compiler._mathPrefixes.contains((m.object as Identifier).name)) {
        mathName = m.name;
      }
    }
    if (mathName == null) return false;
    if (mathName == 'sqrt' && expr.arguments.length == 1) return true;
    if (_unaryMathIntr(mathName) != null && expr.arguments.length == 1) {
      return true;
    }
    if (_binaryMathIntr(mathName) != null && expr.arguments.length == 2) {
      return true;
    }
    return false;
  }

  bool _tryCompileCallInto(CallExpression expr, _RegKind dstKind, int dstReg) {
    final line = expr.span.line;
    if (expr.arguments.any((a) => a.name != null)) return false;

    String? mathName;
    if (expr.callee is Identifier) {
      mathName = (expr.callee as Identifier).name;
    } else if (expr.callee is MemberAccess) {
      final m = expr.callee as MemberAccess;
      if (m.object is Identifier &&
          compiler._mathPrefixes.contains((m.object as Identifier).name)) {
        mathName = m.name;
      }
    }
    if (mathName != null && dstKind == _RegKind.doubleT) {
      if (mathName == 'sqrt' && expr.arguments.length == 1) {
        final a = _coerce(
          _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fSqrt, dstReg, a.reg, 0, line);
        return true;
      }
      final intr1 = _unaryMathIntr(mathName);
      if (intr1 != null && expr.arguments.length == 1) {
        final a = _coerce(
          _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fIntrinsic, dstReg, a.reg, intr1, line);
        return true;
      }
      final intr2 = _binaryMathIntr(mathName);
      if (intr2 != null && expr.arguments.length == 2) {
        final a = _coerce(
          _compileExpr(expr.arguments[0].value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final b = _coerce(
          _compileExpr(expr.arguments[1].value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fIntrinsic2, dstReg, a.reg, (b.reg << 8) | intr2, line);
        return true;
      }
    }

    return false;
  }

  _Val _compileExpr(Expression expr, {_RegKind? desired}) {
    final line = expr.span.line;

    if (expr is Literal) {
      final v = expr.value;
      if (v is int) {
        if (desired == _RegKind.doubleT) {
          final d = v.toDouble();
          final hoisted = _hoistedFRegs[d];
          if (hoisted != null) {
            return _Val(_RegKind.doubleT, hoisted, isTemp: false);
          }
          final dst = _allocF();
          _emit(QudsOp.fLoadK, dst, 0, _addFConst(d), line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
        final hoisted = _hoistedIRegs[v];
        if (hoisted != null) {
          return _Val(_RegKind.intT, hoisted, isTemp: false);
        }
        final dst = _allocI();
        if (v >= -2147483648 && v <= 2147483647) {
          _emit(QudsOp.iLoadImm, dst, 0, v, line);
        } else {
          _emit(QudsOp.iLoadK, dst, 0, _addIConst(v), line);
        }
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      if (v is double) {
        final hoisted = _hoistedFRegs[v];
        if (hoisted != null) {
          return _Val(_RegKind.doubleT, hoisted, isTemp: false);
        }
        final dst = _allocF();
        _emit(QudsOp.fLoadK, dst, 0, _addFConst(v), line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      final dst = _allocO();
      _emit(QudsOp.oLoadK, dst, 0, _addOConst(v), line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is Identifier) {
      if (isMain && compiler._sharedGlobals.contains(expr.name)) {
        final dst = _allocO();
        _emit(
          QudsOp.oLoadGlobal,
          dst,
          0,
          compiler._globalSlots[expr.name]!,
          line,
        );
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      final reg = _varRegs[expr.name];
      final kind = _varKinds[expr.name];
      if (reg != null && kind != null) {
        return _Val(kind, reg, isTemp: false);
      }
      final gSlot = compiler._globalSlots[expr.name];
      if (gSlot != null) {
        final dst = _allocO();
        _emit(QudsOp.oLoadGlobal, dst, 0, gSlot, line);
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      if (expr.name == 'pi') {
        final dst = _allocF();
        _emit(QudsOp.fLoadK, dst, 0, _addFConst(math.pi), line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      if (expr.name == 'e') {
        final dst = _allocF();
        _emit(QudsOp.fLoadK, dst, 0, _addFConst(math.e), line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      throw const _UnsupportedBytecode();
    }

    if (expr is UnaryExpression) {
      final v = _compileExpr(expr.operand);
      if (expr.operator == '-') {
        if (v.kind == _RegKind.intT) {
          final dst = _allocI();
          _emit(QudsOp.iNeg, dst, v.reg, 0, line);
          return _Val(_RegKind.intT, dst, isTemp: true);
        }
        if (v.kind == _RegKind.doubleT) {
          final dst = _allocF();
          _emit(QudsOp.fNeg, dst, v.reg, 0, line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
        // Lists, custom instances, BigInt, Duration, and extension operators
        // use the Universal VM / Evaluator for full unary dispatch.
        throw const _UnsupportedBytecode();
      }
      if (expr.operator == '+') {
        if (v.kind == _RegKind.intT || v.kind == _RegKind.doubleT) {
          return v;
        }
        throw const _UnsupportedBytecode();
      }
      if (expr.operator == 'not') {
        final o = _coerce(v, _RegKind.objT, line);
        final dst = _allocO();
        _emit(QudsOp.oUnaryOp, dst, o.reg, 1, line);
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      if (expr.operator == '!') {
        final o = _coerce(v, _RegKind.objT, line);
        final dst = _allocO();
        _emit(QudsOp.oUnaryOp, dst, o.reg, 2, line);
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      throw const _UnsupportedBytecode();
    }

    if (expr is BinaryExpression) {
      if (expr.operator == 'and' || expr.operator == '&&') {
        final dst = _allocO();
        final l = _coerce(_compileExpr(expr.left), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, l.reg, 0, line);
        final jEnd = _emit(QudsOp.oJumpIfFalse, dst, 0, 0, line);
        final r = _coerce(_compileExpr(expr.right), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, r.reg, 0, line);
        _patchC(jEnd, _code.length);
        _clearCse();
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      if (expr.operator == 'or' || expr.operator == '||') {
        final dst = _allocO();
        final l = _coerce(_compileExpr(expr.left), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, l.reg, 0, line);
        final jEnd = _emit(QudsOp.oJumpIfTrue, dst, 0, 0, line);
        final r = _coerce(_compileExpr(expr.right), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, r.reg, 0, line);
        _patchC(jEnd, _code.length);
        _clearCse();
        return _Val(_RegKind.objT, dst, isTemp: true);
      }

      final inferred = compiler._inferExprKind(expr, _varKinds);
      if (inferred == _RegKind.intT || inferred == _RegKind.doubleT) {
        final compiled = _tryCompileTypedBinaryExpr(expr, inferred);
        if (compiled != null) return compiled;
      }

      if (const {'==', '!=', '<', '<=', '>', '>='}.contains(expr.operator)) {
        final cmpId = switch (expr.operator) {
          '==' => _DynBinOp.eq,
          '!=' => _DynBinOp.neq,
          '<' => _DynBinOp.lt,
          '<=' => _DynBinOp.lte,
          '>' => _DynBinOp.gt,
          '>=' => _DynBinOp.gte,
          _ => throw const _UnsupportedBytecode(),
        };
        final lK = compiler._inferExprKind(expr.left, _varKinds);
        final rK = compiler._inferExprKind(expr.right, _varKinds);
        if (lK == _RegKind.intT && rK == _RegKind.intT) {
          final l = _compileExpr(expr.left, desired: _RegKind.intT);
          final r = _compileExpr(expr.right, desired: _RegKind.intT);
          final dst = _allocO();
          _emit(QudsOp.iCmpToO, dst, l.reg, (r.reg << 8) | cmpId, line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if (QudsBytecodeCompiler._isNumKind(lK) &&
            QudsBytecodeCompiler._isNumKind(rK)) {
          final l = _coerce(
            _compileExpr(expr.left, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final r = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final dst = _allocO();
          _emit(QudsOp.fCmpToO, dst, l.reg, (r.reg << 8) | cmpId, line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
      }

      final l = _coerce(_compileExpr(expr.left), _RegKind.objT, line);
      final r = _coerce(_compileExpr(expr.right), _RegKind.objT, line);
      final opId = switch (expr.operator) {
        '+' => _DynBinOp.add,
        '-' => _DynBinOp.sub,
        '*' => _DynBinOp.mul,
        '/' => _DynBinOp.div,
        '~/' => _DynBinOp.idiv,
        '%' => _DynBinOp.mod,
        '==' => _DynBinOp.eq,
        '!=' => _DynBinOp.neq,
        '<' => _DynBinOp.lt,
        '<=' => _DynBinOp.lte,
        '>' => _DynBinOp.gt,
        '>=' => _DynBinOp.gte,
        _ => throw const _UnsupportedBytecode(),
      };
      final dst = _allocO();
      _emit(QudsOp.oBinOp, dst, l.reg, (r.reg << 8) | opId, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is ListExpression) {
      final listKind = compiler._inferExprKind(expr, _varKinds);
      if (listKind == _RegKind.listIntT) {
        final dst = _allocIL();
        _emit(QudsOp.newIntList, dst, 0, 0, line);
        for (final el in expr.elements) {
          final v = _coerce(
            _compileExpr(el, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.intListAdd, dst, v.reg, 0, line);
        }
        return _Val(_RegKind.listIntT, dst, isTemp: true);
      }
      if (listKind == _RegKind.listDoubleT) {
        final dst = _allocFL();
        _emit(QudsOp.newFloatList, dst, 0, 0, line);
        for (final el in expr.elements) {
          final v = _coerce(
            _compileExpr(el, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          _emit(QudsOp.floatListAdd, dst, v.reg, 0, line);
        }
        return _Val(_RegKind.listDoubleT, dst, isTemp: true);
      }
      final dst = _allocO();
      _emit(QudsOp.newObjList, dst, 0, 0, line);
      for (final el in expr.elements) {
        final v = _coerce(_compileExpr(el), _RegKind.objT, line);
        _emit(QudsOp.objListAdd, dst, v.reg, 0, line);
      }
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is IndexExpression) {
      if (expr.nullAware) throw const _UnsupportedBytecode();
      final target = _compileExpr(expr.object);
      final rawIdx = _compileExpr(expr.index, desired: _RegKind.intT);
      if (rawIdx.kind != _RegKind.intT && rawIdx.kind != _RegKind.doubleT) {
        // Non-numeric keys (e.g., Map["id"]) belong on the Universal VM.
        throw const _UnsupportedBytecode();
      }
      final idx = _coerce(rawIdx, _RegKind.intT, line);
      if (target.kind == _RegKind.listIntT) {
        final dst = _allocI();
        _emit(QudsOp.intListGet, dst, target.reg, idx.reg, line);
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      if (target.kind == _RegKind.listDoubleT) {
        final dst = _allocF();
        _emit(QudsOp.floatListGet, dst, target.reg, idx.reg, line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      final dst = _allocO();
      _emit(QudsOp.objListGet, dst, target.reg, idx.reg, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is InterpolatedString) {
      final count = expr.parts.length;
      final start = _oNext;
      final partRegs = <int>[];
      for (var i = 0; i < count; i++) {
        partRegs.add(_allocO());
      }
      for (var i = 0; i < count; i++) {
        final v = _coerce(_compileExpr(expr.parts[i]), _RegKind.objT, line);
        _emit(QudsOp.oMove, partRegs[i], v.reg, 0, line);
      }
      final dst = _allocO();
      _emit(QudsOp.concatStr, dst, start, count, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is MemberAccess) {
      if (expr.object is Identifier &&
          compiler._mathPrefixes.contains((expr.object as Identifier).name)) {
        final val = switch (expr.name) {
          'pi' => math.pi,
          'e' => math.e,
          'ln2' => math.ln2,
          'ln10' => math.ln10,
          'sqrt2' => math.sqrt2,
          _ => null,
        };
        if (val != null) {
          final dst = _allocF();
          _emit(QudsOp.fLoadK, dst, 0, _addFConst(val), line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
      }
      if (expr.name == 'length') {
        final target = _compileExpr(expr.object);
        final dst = _allocI();
        if (target.kind == _RegKind.listIntT) {
          _emit(QudsOp.intListLen, dst, target.reg, 0, line);
        } else if (target.kind == _RegKind.listDoubleT) {
          _emit(QudsOp.floatListLen, dst, target.reg, 0, line);
        } else {
          _emit(QudsOp.objListLen, dst, target.reg, 0, line);
        }
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      throw const _UnsupportedBytecode();
    }

    if (expr is CallExpression) {
      if (expr.arguments.any((a) => a.name != null)) {
        throw const _UnsupportedBytecode();
      }

      if (_isMathIntrinsicCall(expr)) {
        final dst = _allocF();
        if (_tryCompileCallInto(expr, _RegKind.doubleT, dst)) {
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
      }

      if (expr.callee is Identifier) {
        final cname = (expr.callee as Identifier).name;
        if (cname == 'print' && expr.arguments.length == 1) {
          final v = _compileExpr(expr.arguments.first.value);
          switch (v.kind) {
            case _RegKind.intT:
              _emit(QudsOp.printI, v.reg, 0, 0, line);
            case _RegKind.doubleT:
              _emit(QudsOp.printF, v.reg, 0, 0, line);
            default:
              final o = _coerce(v, _RegKind.objT, line);
              _emit(QudsOp.printO, o.reg, 0, 0, line);
          }
          final dst = _allocO();
          _emit(QudsOp.oLoadK, dst, 0, _addOConst(null), line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if ((cname == 'double' || cname == 'toDouble') &&
            expr.arguments.length == 1) {
          return _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
        }
        if ((cname == 'int' || cname == 'toInt') &&
            expr.arguments.length == 1) {
          return _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
        }

        final fnIdx = compiler._fnIndices[cname];
        if (fnIdx != null) {
          final decl = compiler._fnDecls[cname]!;
          if (expr.arguments.length != decl.parameters.length) {
            throw const _UnsupportedBytecode();
          }
          final pKinds = compiler._fnParamKinds[cname]!;
          final rKind = compiler._fnReturnKinds[cname] ?? _RegKind.objT;

          // Ultra-fast fused self-recursive 1-int-arg call (`fib(n - 1)` -> 1 op!)
          if (_isPureIntSelfRec &&
              fnIdx == selfFnIdx &&
              decl.parameters.length == 1 &&
              pKinds[0] == _RegKind.intT &&
              rKind == _RegKind.intT) {
            final argExpr = expr.arguments[0].value;
            if (argExpr is BinaryExpression &&
                (argExpr.operator == '-' || argExpr.operator == '+') &&
                argExpr.right is Literal &&
                (argExpr.right as Literal).value is int) {
              final raw = (argExpr.right as Literal).value as int;
              final delta = argExpr.operator == '+' ? raw : -raw;
              if (delta >= -1000 && delta <= 1000) {
                final src = _coerce(
                  _compileExpr(argExpr.left, desired: _RegKind.intT),
                  _RegKind.intT,
                  line,
                );
                final dst = _allocI();
                final ip = _emit(QudsOp.callSelfI1Sub, dst, src.reg, 0, line);
                _selfCallPatches.add((ip, delta));
                return _Val(_RegKind.intT, dst, isTemp: true);
              }
            }
            final argV = _coerce(
              _compileExpr(argExpr, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            final dst = _allocI();
            final ip = _emit(QudsOp.callSelfI1Sub, dst, argV.reg, 0, line);
            _selfCallPatches.add((ip, 0));
            return _Val(_RegKind.intT, dst, isTemp: true);
          }

          if (decl.parameters.length == 1 &&
              pKinds[0] == _RegKind.intT &&
              rKind == _RegKind.intT) {
            final argV = _coerce(
              _compileExpr(expr.arguments[0].value, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            final dst = _allocI();
            _emit(QudsOp.callFnI1, dst, argV.reg, fnIdx, line);
            return _Val(_RegKind.intT, dst, isTemp: true);
          }

          final srcBanks = Int32List(decl.parameters.length);
          final srcRegs = Int32List(decl.parameters.length);
          final dstBanks = Int32List(decl.parameters.length);
          final dstRegs = Int32List(decl.parameters.length);
          var pi = 0;
          var pf = 0;
          var po = 0;
          var pil = 0;
          var pfl = 0;
          for (var i = 0; i < decl.parameters.length; i++) {
            final pk = pKinds[i];
            final av = _coerce(
              _compileExpr(expr.arguments[i].value, desired: pk),
              pk,
              line,
            );
            srcBanks[i] = av.bank;
            srcRegs[i] = av.reg;
            final db = _bankFor(pk);
            dstBanks[i] = db;
            dstRegs[i] = switch (db) {
              _Bank.i => pi++,
              _Bank.f => pf++,
              _Bank.il => pil++,
              _Bank.fl => pfl++,
              _ => po++,
            };
          }
          final siteIdx = _callSites.length;
          _callSites.add(QudsBytecodeCallSite(
            srcBanks: srcBanks,
            srcRegs: srcRegs,
            dstBanks: dstBanks,
            dstRegs: dstRegs,
            retBank: _bankFor(rKind),
          ));
          final dst = _allocFor(rKind);
          _emit(QudsOp.callFn, dst, siteIdx, fnIdx, line);
          return _Val(rKind, dst, isTemp: true);
        }
        throw const _UnsupportedBytecode();
      }

      if (expr.callee is MemberAccess) {
        final mem = expr.callee as MemberAccess;
        if (mem.name == 'add' && expr.arguments.length == 1) {
          final target = _compileExpr(mem.object);
          if (target.kind == _RegKind.listIntT) {
            final v = _coerce(
              _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            _emit(QudsOp.intListAdd, target.reg, v.reg, 0, line);
          } else if (target.kind == _RegKind.listDoubleT) {
            final v = _coerce(
              _compileExpr(expr.arguments.first.value,
                  desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            _emit(QudsOp.floatListAdd, target.reg, v.reg, 0, line);
          } else {
            final v = _coerce(
                _compileExpr(expr.arguments.first.value), _RegKind.objT, line);
            _emit(QudsOp.objListAdd, target.reg, v.reg, 0, line);
          }
          final dst = _allocO();
          _emit(QudsOp.oLoadK, dst, 0, _addOConst(null), line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if (mem.name == 'toStringAsFixed' && expr.arguments.length == 1) {
          final target = _coerce(
            _compileExpr(mem.object, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final digits = _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          final dst = _allocO();
          _emit(QudsOp.toFixed, dst, target.reg, digits.reg, line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if (mem.name == 'abs' && expr.arguments.isEmpty) {
          final target = _coerce(
            _compileExpr(mem.object, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final dst = _allocF();
          _emit(QudsOp.fIntrinsic, dst, target.reg, _Intr.abs, line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
      }
      throw const _UnsupportedBytecode();
    }

    throw const _UnsupportedBytecode();
  }
}

class _RegFnCompiler extends _RegFnCompilerBase with _RegFnLoopFusion {
  _RegFnCompiler(super.compiler, super.name,
      {required super.isMain, required super.selfFnIdx});
}
