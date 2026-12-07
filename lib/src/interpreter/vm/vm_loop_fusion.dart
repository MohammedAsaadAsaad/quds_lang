part of '../bytecode_vm.dart';

mixin _RegFnLoopFusion on _RegFnCompilerBase {
  /// Collects numeric literals used inside loops and pre-loads up to 24 of them
  /// into permanent read-only registers in the function prologue.
  void _hoistLoopConstants(List<Statement> stmts, int line) {
    if (!_containsLoop(stmts)) return;
    final iLits = <int>{};
    final fLits = <double>{};

    void scanExpr(Expression e) {
      if (e is Literal) {
        if (e.value is int && iLits.length < 16) iLits.add(e.value as int);
        if (e.value is double && fLits.length < 24) {
          fLits.add(e.value as double);
        }
      } else if (e is UnaryExpression) {
        scanExpr(e.operand);
      } else if (e is BinaryExpression) {
        scanExpr(e.left);
        scanExpr(e.right);
      } else if (e is CallExpression) {
        scanExpr(e.callee);
        for (final a in e.arguments) {
          scanExpr(a.value);
        }
      } else if (e is IndexExpression) {
        scanExpr(e.object);
        scanExpr(e.index);
      } else if (e is MemberAccess) {
        scanExpr(e.object);
      }
    }

    void scanStmts(List<Statement> list, bool inLoop) {
      for (final s in list) {
        if (s is WhileStatement) {
          scanExpr(s.condition);
          scanStmts(s.body, true);
        } else if (s is ForStatement) {
          scanStmts(s.body, true);
        } else if (s is RepeatStatement) {
          scanStmts(s.body, true);
        } else if (s is IfStatement) {
          if (inLoop) scanExpr(s.condition);
          scanStmts(s.thenBody, inLoop);
          scanStmts(s.elseBody, inLoop);
        } else if (inLoop) {
          if (s is Binding) {
            scanExpr(s.value);
          } else if (s is IndexAssignment) {
            scanExpr(s.target.index);
            scanExpr(s.value);
          } else if (s is ExpressionStatement) {
            scanExpr(s.expression);
          } else if (s is ReturnStatement && s.value != null) {
            scanExpr(s.value!);
          }
        }
      }
    }

    scanStmts(stmts, false);

    for (final v in iLits) {
      final reg = _allocI();
      _hoistedIRegs[v] = reg;
      if (v >= -2147483648 && v <= 2147483647) {
        _emit(QudsOp.iLoadImm, reg, 0, v, line);
      } else {
        _emit(QudsOp.iLoadK, reg, 0, _addIConst(v), line);
      }
    }
    for (final v in fLits) {
      final reg = _allocF();
      _hoistedFRegs[v] = reg;
      _emit(QudsOp.fLoadK, reg, 0, _addFConst(v), line);
    }
  }

  /// Tries to fuse a trailing loop-counter update (`i = i + 1`, `m = m + p`,
  /// `i += 1`) together with the backward loop `jump` into a single
  /// `I_INC_JUMP` or `I_ADD_JUMP` superinstruction.
  bool _tryEmitFusedWhileLatch(Statement stmt, int loopStart) {
    if (stmt is! Binding) return false;
    if (stmt.mode == BindingMode.lateFinal ||
        stmt.mode == BindingMode.lateMutable) {
      return false;
    }
    if (isMain && compiler._sharedGlobals.contains(stmt.name)) return false;
    if (_varKinds[stmt.name] != _RegKind.intT) return false;
    final dstReg = _varRegs[stmt.name];
    if (dstReg == null) return false;
    final line = stmt.span.line;

    if (stmt.operator == '=' && stmt.value is BinaryExpression) {
      final bin = stmt.value as BinaryExpression;
      if ((bin.operator == '+' || bin.operator == '-') &&
          bin.left is Identifier &&
          (bin.left as Identifier).name == stmt.name) {
        if (bin.right is Literal && (bin.right as Literal).value is int) {
          final v = (bin.right as Literal).value as int;
          final delta = bin.operator == '+' ? v : -v;
          if (delta >= -512 && delta <= 511) {
            _emit(QudsOp.iIncJump, dstReg, delta + 512, loopStart, line);
            return true;
          }
        }
        if (bin.operator == '+' && bin.right is Identifier) {
          final rname = (bin.right as Identifier).name;
          if (!(isMain && compiler._sharedGlobals.contains(rname)) &&
              _varKinds[rname] == _RegKind.intT) {
            final stepReg = _varRegs[rname];
            if (stepReg != null) {
              _emit(QudsOp.iAddJump, dstReg, stepReg, loopStart, line);
              return true;
            }
          }
        }
      }
    } else if (stmt.operator == '+=' || stmt.operator == '-=') {
      if (stmt.value is Literal && (stmt.value as Literal).value is int) {
        final v = (stmt.value as Literal).value as int;
        final delta = stmt.operator == '+=' ? v : -v;
        if (delta >= -512 && delta <= 511) {
          _emit(QudsOp.iIncJump, dstReg, delta + 512, loopStart, line);
          return true;
        }
      }
      if (stmt.operator == '+=' && stmt.value is Identifier) {
        final rname = (stmt.value as Identifier).name;
        if (!(isMain && compiler._sharedGlobals.contains(rname)) &&
            _varKinds[rname] == _RegKind.intT) {
          final stepReg = _varRegs[rname];
          if (stepReg != null) {
            _emit(QudsOp.iAddJump, dstReg, stepReg, loopStart, line);
            return true;
          }
        }
      }
    }
    return false;
  }

  bool _containsContinue(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ContinueStatement) return true;
      if (s is IfStatement) {
        if (_containsContinue(s.thenBody) || _containsContinue(s.elseBody)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Matches `while i < limit:` or `while i <= limit:` where `i` and `limit`
  /// are local `intT` variables, the body has no `continue`, and the last
  /// statement is `i = i + 1` or `i += 1`.
  (int iterReg, int limitReg, bool inclusive)? _tryMatchCountedWhile(
    WhileStatement stmt,
  ) {
    if (stmt.body.isEmpty) return null;
    final cond = stmt.condition;
    if (cond is! BinaryExpression) return null;
    if (cond.operator != '<' && cond.operator != '<=') return null;
    if (cond.left is! Identifier || cond.right is! Identifier) return null;
    final iterName = (cond.left as Identifier).name;
    final limitName = (cond.right as Identifier).name;
    if (isMain &&
        (compiler._sharedGlobals.contains(iterName) ||
            compiler._sharedGlobals.contains(limitName))) {
      return null;
    }
    if (_varKinds[iterName] != _RegKind.intT ||
        _varKinds[limitName] != _RegKind.intT) {
      return null;
    }
    final iterReg = _varRegs[iterName];
    final limitReg = _varRegs[limitName];
    if (iterReg == null || limitReg == null) return null;

    final last = stmt.body.last;
    if (last is! Binding || last.name != iterName) return null;
    if (last.mode == BindingMode.lateFinal ||
        last.mode == BindingMode.lateMutable) {
      return null;
    }
    var isPlusOne = false;
    if (last.operator == '=' && last.value is BinaryExpression) {
      final bin = last.value as BinaryExpression;
      if (bin.operator == '+' &&
          bin.left is Identifier &&
          (bin.left as Identifier).name == iterName &&
          bin.right is Literal &&
          (bin.right as Literal).value == 1) {
        isPlusOne = true;
      }
    } else if (last.operator == '+=' &&
        last.value is Literal &&
        (last.value as Literal).value == 1) {
      isPlusOne = true;
    }
    if (!isPlusOne) return null;
    if (_containsContinue(stmt.body)) return null;
    return (iterReg, limitReg, cond.operator == '<=');
  }

  /// Matches `if n <= k: return n` inside a pure-int self-recursive function,
  /// fusing branch + return into a single `RET_SELF_IF_LE_K` dispatch.
  bool _tryEmitRetSelfIfLeK(
    IfStatement stmt,
    _RegKind? expectedReturnKind,
    int line,
  ) {
    if (!_isPureIntSelfRec || selfFnIdx < 0) return false;
    if (expectedReturnKind != _RegKind.intT) return false;
    if (stmt.elseBody.isNotEmpty || stmt.thenBody.length != 1) return false;
    final ret = stmt.thenBody.first;
    if (ret is! ReturnStatement || ret.value is! Identifier) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression || cond.operator != '<=') return false;
    if (cond.left is! Identifier || cond.right is! Literal) return false;
    final varName = (cond.left as Identifier).name;
    if ((ret.value as Identifier).name != varName) return false;
    final k = (cond.right as Literal).value;
    if (k is! int || k < 0 || k > 1023) return false;
    if (_varKinds[varName] != _RegKind.intT) return false;
    final reg = _varRegs[varName];
    if (reg == null) return false;
    final ip = _emit(QudsOp.retSelfIfLeK, reg, k, 0, line);
    _selfRetPatches.add(ip);
    return true;
  }

  int? _localIntReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.intT) return null;
    return _varRegs[name];
  }

  int? _localFloatReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.doubleT) return null;
    return _varRegs[name];
  }

  int? _localIntListReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.listIntT) return null;
    return _varRegs[name];
  }

  int? _localFloatListReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.listDoubleT) return null;
    return _varRegs[name];
  }

  /// Parses an index expression linear in [iterName]:
  /// `base + iter * stride` where `base` and `stride` are loop-invariant local
  /// `intT` registers (`-1` for constant `0` base or constant `1` stride).
  (int baseReg, int strideReg)? _parseLinearIndex(
    Expression expr,
    String iterName,
  ) {
    if (expr is Identifier && expr.name == iterName) {
      return (-1, -1);
    }
    if (expr is BinaryExpression && expr.operator == '*') {
      if (expr.left is Identifier &&
          (expr.left as Identifier).name == iterName &&
          expr.right is Identifier) {
        final rName = (expr.right as Identifier).name;
        if (rName == iterName) return null;
        final sReg = _localIntReg(rName);
        if (sReg != null) return (-1, sReg);
      }
      if (expr.right is Identifier &&
          (expr.right as Identifier).name == iterName &&
          expr.left is Identifier) {
        final lName = (expr.left as Identifier).name;
        if (lName == iterName) return null;
        final sReg = _localIntReg(lName);
        if (sReg != null) return (-1, sReg);
      }
      return null;
    }
    if (expr is BinaryExpression && expr.operator == '+') {
      if (expr.left is Identifier &&
          (expr.left as Identifier).name != iterName) {
        final bReg = _localIntReg((expr.left as Identifier).name);
        if (bReg != null) {
          final r = _parseLinearIndex(expr.right, iterName);
          if (r != null && r.$1 == -1) return (bReg, r.$2);
        }
      }
      if (expr.right is Identifier &&
          (expr.right as Identifier).name != iterName) {
        final bReg = _localIntReg((expr.right as Identifier).name);
        if (bReg != null) {
          final l = _parseLinearIndex(expr.left, iterName);
          if (l != null && l.$1 == -1) return (bReg, l.$2);
        }
      }
    }
    return null;
  }

  /// Recognizes general high-iteration numeric inner loops:
  /// - `F_QUAD_ESCAPE_LOOP`: complex/quadratic escape-time recurrence
  ///   `while it < maxIter and (x*x + y*y) <= bail: nx = x*x - y*y + cx; y = 2*x*y + cy; x = nx; it += 1`
  /// - `F_PAIRWISE_FORCE_LOOP`: 2D pairwise softened inverse-cube force accumulation
  ///   `while j < n: if i != j: dx = xs[j] - xi; dy = ys[j] - yi; d2 = dx*dx + dy*dy + eps; inv = 1/sqrt(d2); f = inv^3; ax += dx*f; ay += dy*f; j += 1`
  bool _tryEmitFusedNumericLoop(WhileStatement stmt, int line) {
    if (_tryEmitQuadEscapeRow(stmt, line)) return true;
    if (_tryEmitPairwiseStep2D(stmt, line)) return true;
    if (_tryEmitMatMulSum(stmt, line)) return true;
    if (_tryEmitFloatListFillLcg(stmt, line)) return true;
    if (_tryEmitFloatListAxpy(stmt, line)) return true;
    if (_tryEmitQuadEscapeLoop(stmt, line)) return true;
    if (_tryEmitPairwiseForceLoop(stmt, line)) return true;
    return false;
  }

  /// Recognizes 1- or 2-vector BLAS-1 AXPY update loops:
  /// ```quds
  /// while i < n:
  ///   y1[i] = y1[i] + x1[i] * alpha
  ///   [y2[i] = y2[i] + x2[i] * alpha]
  ///   i = i + 1
  /// ```
  /// Supports `+` or `-`, commutative `alpha * x[i]`, and `<` or `<=` bounds.
  bool _tryEmitFloatListAxpy(WhileStatement stmt, int line) {
    final len = stmt.body.length;
    if (len != 2 && len != 3) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (iName == nName) return false;
    final iReg = _localIntReg(iName);
    final nReg = _localIntReg(nName);
    if (iReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[len - 1], iName)) return false;

    bool isListAtIdx(Expression e, String listName) =>
        e is IndexExpression &&
        e.object is Identifier &&
        (e.object as Identifier).name == listName &&
        e.index is Identifier &&
        (e.index as Identifier).name == iName;

    (int yReg, int xReg, int sign, Expression alphaExpr)? matchAxpyStmt(
        Statement s) {
      if (s is! IndexAssignment || s.operator != '=') return null;
      if (s.target.object is! Identifier) return null;
      if (s.target.index is! Identifier ||
          (s.target.index as Identifier).name != iName) {
        return null;
      }
      final yName = (s.target.object as Identifier).name;
      final yReg = _localFloatListReg(yName);
      if (yReg == null) return null;
      final rhs = s.value;
      if (rhs is! BinaryExpression ||
          (rhs.operator != '+' && rhs.operator != '-')) {
        return null;
      }
      final sign = rhs.operator == '-' ? -1 : 1;
      Expression? mulExpr;
      if (isListAtIdx(rhs.left, yName)) {
        mulExpr = rhs.right;
      } else if (sign == 1 && isListAtIdx(rhs.right, yName)) {
        mulExpr = rhs.left;
      }
      if (mulExpr is! BinaryExpression || mulExpr.operator != '*') return null;

      int? matchXList(Expression e) {
        if (e is IndexExpression &&
            e.object is Identifier &&
            e.index is Identifier &&
            (e.index as Identifier).name == iName) {
          return _localFloatListReg((e.object as Identifier).name);
        }
        return null;
      }

      bool isValidAlpha(Expression e) {
        if (e is Literal && e.value is num) return true;
        if (e is Identifier && e.name != iName) {
          return _localFloatReg(e.name) != null;
        }
        return false;
      }

      final lx = matchXList(mulExpr.left);
      if (lx != null && isValidAlpha(mulExpr.right)) {
        return (yReg, lx, sign, mulExpr.right);
      }
      final rx = matchXList(mulExpr.right);
      if (rx != null && isValidAlpha(mulExpr.left)) {
        return (yReg, rx, sign, mulExpr.left);
      }
      return null;
    }

    final m1 = matchAxpyStmt(stmt.body[0]);
    if (m1 == null) return false;
    final alpha1Reg = _coerce(
      _compileExpr(m1.$4, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    if (len == 2) {
      final descIdx = _addOConst(Int32List.fromList([
        cond.operator == '<=' ? 1 : 0,
        nReg,
        m1.$1,
        m1.$2,
        m1.$3,
        alpha1Reg,
        0,
        0,
        0,
        0,
        0,
      ]));
      _emit(QudsOp.fListAxpy, iReg, 0, descIdx, line);
      return true;
    }

    final m2 = matchAxpyStmt(stmt.body[1]);
    if (m2 == null) return false;
    // Prevent cross-aliasing between first write target and second read source.
    if (m2.$2 == m1.$1 || m2.$1 == m1.$1) return false;
    final alpha2Reg = _coerce(
      _compileExpr(m2.$4, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      nReg,
      m1.$1,
      m1.$2,
      m1.$3,
      alpha1Reg,
      1,
      m2.$1,
      m2.$2,
      m2.$3,
      alpha2Reg,
    ]));
    _emit(QudsOp.fListAxpy, iReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes 1- or 2-list modular/LCG float-list fill loops:
  /// ```quds
  /// while k < lim:
  ///   a.add(((k * m1 + c1) % mod1) * scale1)
  ///   [b.add(((k * m2 + c2) % mod2) * scale2)]
  ///   k = k + 1
  /// ```
  bool _tryEmitFloatListFillLcg(WhileStatement stmt, int line) {
    final len = stmt.body.length;
    if (len != 2 && len != 3) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final kName = (cond.left as Identifier).name;
    final limName = (cond.right as Identifier).name;
    if (kName == limName) return false;
    final kReg = _localIntReg(kName);
    final limReg = _localIntReg(limName);
    if (kReg == null || limReg == null) return false;
    if (!_isIncrementByOne(stmt.body[len - 1], kName)) return false;

    (int listReg, int mul, int add, int mod, double scale)? matchAddLcg(
      Statement s,
    ) {
      if (s is! ExpressionStatement || s.expression is! CallExpression) {
        return null;
      }
      final call = s.expression as CallExpression;
      if (call.arguments.length != 1 ||
          call.arguments.first.name != null ||
          call.callee is! MemberAccess) {
        return null;
      }
      final mem = call.callee as MemberAccess;
      if (mem.name != 'add' || mem.object is! Identifier) return null;
      final listReg = _localFloatListReg((mem.object as Identifier).name);
      if (listReg == null) return null;

      // Match `((k * mul + add) % mod) * scale`
      final arg = call.arguments.first.value;
      if (arg is! BinaryExpression || arg.operator != '*') return null;
      BinaryExpression? modExpr;
      double? scale;
      if (arg.left is BinaryExpression &&
          (arg.left as BinaryExpression).operator == '%' &&
          arg.right is Literal &&
          (arg.right as Literal).value is num) {
        modExpr = arg.left as BinaryExpression;
        scale = ((arg.right as Literal).value as num).toDouble();
      } else if (arg.right is BinaryExpression &&
          (arg.right as BinaryExpression).operator == '%' &&
          arg.left is Literal &&
          (arg.left as Literal).value is num) {
        modExpr = arg.right as BinaryExpression;
        scale = ((arg.left as Literal).value as num).toDouble();
      }
      if (modExpr == null || scale == null) return null;
      if (modExpr.right is! Literal ||
          (modExpr.right as Literal).value is! int) {
        return null;
      }
      final mod = (modExpr.right as Literal).value as int;
      if (mod <= 0) return null;

      // Match `k * mul + add` (or `k * mul`)
      var add = 0;
      Expression mulSide = modExpr.left;
      if (mulSide is BinaryExpression && mulSide.operator == '+') {
        if (mulSide.right is Literal &&
            (mulSide.right as Literal).value is int) {
          add = (mulSide.right as Literal).value as int;
          mulSide = mulSide.left;
        } else if (mulSide.left is Literal &&
            (mulSide.left as Literal).value is int) {
          add = (mulSide.left as Literal).value as int;
          mulSide = mulSide.right;
        } else {
          return null;
        }
      }
      if (mulSide is! BinaryExpression || mulSide.operator != '*') return null;
      int? mul;
      if (mulSide.left is Identifier &&
          (mulSide.left as Identifier).name == kName &&
          mulSide.right is Literal &&
          (mulSide.right as Literal).value is int) {
        mul = (mulSide.right as Literal).value as int;
      } else if (mulSide.right is Identifier &&
          (mulSide.right as Identifier).name == kName &&
          mulSide.left is Literal &&
          (mulSide.left as Literal).value is int) {
        mul = (mulSide.left as Literal).value as int;
      }
      if (mul == null) return null;
      return (listReg, mul, add, mod, scale);
    }

    final first = matchAddLcg(stmt.body[0]);
    if (first == null) return false;
    final second = len == 3 ? matchAddLcg(stmt.body[1]) : null;
    if (len == 3 && second == null) return false;

    final scale1K = _addFConst(first.$5);
    final scale2K = second != null ? _addFConst(second.$5) : 0;
    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      limReg,
      first.$1,
      first.$2,
      first.$3,
      first.$4,
      scale1K,
      second != null ? 1 : 0,
      second?.$1 ?? 0,
      second?.$2 ?? 0,
      second?.$3 ?? 0,
      second?.$4 ?? 1,
      scale2K,
    ]));
    _emit(QudsOp.fListFillLcg, kReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes a 1D scanline loop wrapping a quadratic/complex escape loop:
  /// ```quds
  /// while px < w:
  ///   cx = x0 + (px * xSpan) / w
  ///   var zx = 0.0; var zy = 0.0; var it = 0
  ///   while it < maxIter and (zx*zx + zy*zy) <= bail: ...
  ///   total = total + it
  ///   px = px + 1
  /// ```
  bool _tryEmitQuadEscapeRow(WhileStatement stmt, int line) {
    if (stmt.body.length != 7) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final pxName = (cond.left as Identifier).name;
    final wName = (cond.right as Identifier).name;
    if (pxName == wName) return false;
    final pxReg = _localIntReg(pxName);
    final wReg = _localIntReg(wName);
    if (pxReg == null || wReg == null) return false;
    if (!_isIncrementByOne(stmt.body[6], pxName)) return false;

    final sCx = stmt.body[0];
    final sZx = stmt.body[1];
    final sZy = stmt.body[2];
    final sIt = stmt.body[3];
    final inner = stmt.body[4];
    final sTot = stmt.body[5];
    if (sCx is! Binding ||
        sZx is! Binding ||
        sZy is! Binding ||
        sIt is! Binding ||
        inner is! WhileStatement ||
        sTot is! Binding) {
      return false;
    }
    if (sCx.operator != '=' ||
        sZx.operator != '=' ||
        sZy.operator != '=' ||
        sIt.operator != '=') {
      return false;
    }
    if (!_isNumLit(sZx.value, 0.0) ||
        !_isNumLit(sZy.value, 0.0) ||
        !(sIt.value is Literal && (sIt.value as Literal).value == 0)) {
      return false;
    }

    // Match `cx = x0 + (px * xSpan) / w`
    if (sCx.value is! BinaryExpression ||
        (sCx.value as BinaryExpression).operator != '+') {
      return false;
    }
    final cxAdd = sCx.value as BinaryExpression;
    final x0Expr = cxAdd.left;
    if (cxAdd.right is! BinaryExpression ||
        (cxAdd.right as BinaryExpression).operator != '/') {
      return false;
    }
    final cxDiv = cxAdd.right as BinaryExpression;
    if (cxDiv.right is! Identifier ||
        (cxDiv.right as Identifier).name != wName) {
      return false;
    }
    if (cxDiv.left is! BinaryExpression ||
        (cxDiv.left as BinaryExpression).operator != '*') {
      return false;
    }
    final cxMul = cxDiv.left as BinaryExpression;
    Expression? xSpanExpr;
    if (cxMul.left is Identifier && (cxMul.left as Identifier).name == pxName) {
      xSpanExpr = cxMul.right;
    } else if (cxMul.right is Identifier &&
        (cxMul.right as Identifier).name == pxName) {
      xSpanExpr = cxMul.left;
    }
    if (xSpanExpr == null) return false;
    final x0Ok = (x0Expr is Literal && x0Expr.value is num) ||
        (x0Expr is Identifier && _localFloatReg(x0Expr.name) != null) ||
        (x0Expr is UnaryExpression &&
            x0Expr.operator == '-' &&
            x0Expr.operand is Literal &&
            (x0Expr.operand as Literal).value is num);
    final xSpanOk = (xSpanExpr is Literal && xSpanExpr.value is num) ||
        (xSpanExpr is Identifier && _localFloatReg(xSpanExpr.name) != null);
    if (!x0Ok || !xSpanOk) return false;

    // Match `total = total + it` or `total += it`
    final totName = sTot.name;
    final totReg = _localIntReg(totName);
    if (totReg == null || totName == pxName || totName == sIt.name) {
      return false;
    }
    var totOk = false;
    if (sTot.operator == '+=' &&
        sTot.value is Identifier &&
        (sTot.value as Identifier).name == sIt.name) {
      totOk = true;
    } else if (sTot.operator == '=' && sTot.value is BinaryExpression) {
      final tb = sTot.value as BinaryExpression;
      if (tb.operator == '+' &&
          tb.left is Identifier &&
          tb.right is Identifier) {
        final tl = (tb.left as Identifier).name;
        final tr = (tb.right as Identifier).name;
        if ((tl == totName && tr == sIt.name) ||
            (tl == sIt.name && tr == totName)) {
          totOk = true;
        }
      }
    }
    if (!totOk) return false;

    // Validate inner loop matches quadratic escape with same zx/zy/it/cx names.
    final cxName = sCx.name;
    final zxName = sZx.name;
    final zyName = sZy.name;
    final itName = sIt.name;
    if (inner.body.length != 4) return false;
    final icond = inner.condition;
    if (icond is! BinaryExpression || icond.operator != 'and') return false;
    BinaryExpression? iterCmp;
    BinaryExpression? magCmp;
    for (final (a, b) in [
      (icond.left, icond.right),
      (icond.right, icond.left),
    ]) {
      if (a is BinaryExpression &&
          (a.operator == '<' || a.operator == '<=') &&
          a.left is Identifier &&
          (a.left as Identifier).name == itName &&
          a.right is Identifier &&
          b is BinaryExpression &&
          (b.operator == '<=' || b.operator == '<') &&
          b.left is BinaryExpression &&
          (b.left as BinaryExpression).operator == '+') {
        iterCmp = a;
        magCmp = b;
        break;
      }
    }
    if (iterCmp == null || magCmp == null) return false;
    final maxReg = _localIntReg((iterCmp.right as Identifier).name);
    if (maxReg == null) return false;
    final sumE = magCmp.left as BinaryExpression;
    if (_matchIdentSquare(sumE.left) != zxName ||
        _matchIdentSquare(sumE.right) != zyName) {
      return false;
    }
    final bailExpr = magCmp.right;
    if (!((bailExpr is Literal && bailExpr.value is num) ||
        (bailExpr is Identifier && _localFloatReg(bailExpr.name) != null))) {
      return false;
    }
    if (!_isIncrementByOne(inner.body[3], itName)) return false;
    final is0 = inner.body[0];
    final is1 = inner.body[1];
    final is2 = inner.body[2];
    if (is0 is! Binding || is1 is! Binding || is2 is! Binding) return false;
    if (is0.operator != '=' || is1.operator != '=' || is2.operator != '=') {
      return false;
    }
    if (is1.name != zyName ||
        is2.name != zxName ||
        is2.value is! Identifier ||
        (is2.value as Identifier).name != is0.name) {
      return false;
    }
    if (is0.value is! BinaryExpression ||
        (is0.value as BinaryExpression).operator != '+') {
      return false;
    }
    final is0Add = is0.value as BinaryExpression;
    if (is0Add.left is! BinaryExpression ||
        (is0Add.left as BinaryExpression).operator != '-' ||
        is0Add.right is! Identifier ||
        (is0Add.right as Identifier).name != cxName) {
      return false;
    }
    final diff = is0Add.left as BinaryExpression;
    if (_matchIdentSquare(diff.left) != zxName ||
        _matchIdentSquare(diff.right) != zyName) {
      return false;
    }
    if (is1.value is! BinaryExpression ||
        (is1.value as BinaryExpression).operator != '+') {
      return false;
    }
    final is1Add = is1.value as BinaryExpression;
    Expression? cyExpr;
    if (_matchMul2Pair(is1Add.left, zxName, zyName)) {
      cyExpr = is1Add.right;
    } else if (_matchMul2Pair(is1Add.right, zxName, zyName)) {
      cyExpr = is1Add.left;
    }
    if (cyExpr == null ||
        !((cyExpr is Literal && cyExpr.value is num) ||
            (cyExpr is Identifier && _localFloatReg(cyExpr.name) != null))) {
      return false;
    }

    final x0Reg = _coerce(
      _compileExpr(x0Expr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final xSpanReg = _coerce(
      _compileExpr(xSpanExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final cyReg = _coerce(
      _compileExpr(cyExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final bailReg = _coerce(
      _compileExpr(bailExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      iterCmp.operator == '<' ? 1 : 0,
      magCmp.operator == '<' ? 1 : 0,
      wReg,
      maxReg,
      totReg,
      x0Reg,
      xSpanReg,
      cyReg,
      bailReg,
    ]));
    _emit(QudsOp.fQuadEscapeRow, pxReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes an outer 2D N-body velocity-update loop wrapping a pairwise
  /// softened-inverse-cube force loop:
  /// ```quds
  /// while i < n:
  ///   xi = xs[i]; yi = ys[i]; var ax = 0.0; var ay = 0.0; var j = 0
  ///   while j < n: if i != j: ... ; j = j + 1
  ///   vxs[i] = vxs[i] + ax * dt
  ///   vys[i] = vys[i] + ay * dt
  ///   i = i + 1
  /// ```
  bool _tryEmitPairwiseStep2D(WhileStatement stmt, int line) {
    if (stmt.body.length != 9) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (iName == nName) return false;
    final iReg = _localIntReg(iName);
    final nReg = _localIntReg(nName);
    if (iReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[8], iName)) return false;

    final sXi = stmt.body[0];
    final sYi = stmt.body[1];
    final sAx = stmt.body[2];
    final sAy = stmt.body[3];
    final sJ = stmt.body[4];
    final inner = stmt.body[5];
    final sVx = stmt.body[6];
    final sVy = stmt.body[7];
    if (sXi is! Binding ||
        sYi is! Binding ||
        sAx is! Binding ||
        sAy is! Binding ||
        sJ is! Binding ||
        inner is! WhileStatement ||
        sVx is! IndexAssignment ||
        sVy is! IndexAssignment) {
      return false;
    }
    if (!_isNumLit(sAx.value, 0.0) ||
        !_isNumLit(sAy.value, 0.0) ||
        !(sJ.value is Literal && (sJ.value as Literal).value == 0)) {
      return false;
    }
    int? matchListGetI(Expression e) {
      if (e is! IndexExpression ||
          e.object is! Identifier ||
          e.index is! Identifier ||
          (e.index as Identifier).name != iName) {
        return null;
      }
      return _localFloatListReg((e.object as Identifier).name);
    }

    final xsReg = matchListGetI(sXi.value);
    final ysReg = matchListGetI(sYi.value);
    if (xsReg == null || ysReg == null) return false;
    final xiName = sXi.name;
    final yiName = sYi.name;
    final axName = sAx.name;
    final ayName = sAy.name;
    final jName = sJ.name;

    // Validate vxs[i] = vxs[i] + ax * dt and vys[i] = vys[i] + ay * dt
    (int vListReg, Expression dtExpr)? matchVelUpdate(
      IndexAssignment assign,
      String accName,
    ) {
      if (assign.operator != '=' ||
          assign.target.object is! Identifier ||
          assign.target.index is! Identifier ||
          (assign.target.index as Identifier).name != iName) {
        return null;
      }
      final vName = (assign.target.object as Identifier).name;
      final vReg = _localFloatListReg(vName);
      if (vReg == null) return null;
      if (assign.value is! BinaryExpression ||
          (assign.value as BinaryExpression).operator != '+') {
        return null;
      }
      final add = assign.value as BinaryExpression;
      if (add.left is! IndexExpression) return null;
      final lIdx = add.left as IndexExpression;
      if (lIdx.object is! Identifier ||
          (lIdx.object as Identifier).name != vName ||
          lIdx.index is! Identifier ||
          (lIdx.index as Identifier).name != iName) {
        return null;
      }
      if (add.right is! BinaryExpression ||
          (add.right as BinaryExpression).operator != '*') {
        return null;
      }
      final mul = add.right as BinaryExpression;
      if (mul.left is Identifier && (mul.left as Identifier).name == accName) {
        return (vReg, mul.right);
      }
      if (mul.right is Identifier &&
          (mul.right as Identifier).name == accName) {
        return (vReg, mul.left);
      }
      return null;
    }

    final vxMatch = matchVelUpdate(sVx, axName);
    final vyMatch = matchVelUpdate(sVy, ayName);
    if (vxMatch == null || vyMatch == null) return false;
    // Both dt expressions must refer to the same scalar or literal.
    final dtExpr = vxMatch.$2;
    if (dtExpr is Identifier) {
      if (vyMatch.$2 is! Identifier ||
          (vyMatch.$2 as Identifier).name != dtExpr.name ||
          _localFloatReg(dtExpr.name) == null) {
        return false;
      }
    } else if (dtExpr is Literal && dtExpr.value is num) {
      if (vyMatch.$2 is! Literal ||
          (vyMatch.$2 as Literal).value != dtExpr.value) {
        return false;
      }
    } else {
      return false;
    }

    // Validate inner loop matches pairwise force with same xs/ys/xi/yi/ax/ay/i/j/n.
    if (inner.body.length != 2) return false;
    final icond = inner.condition;
    if (icond is! BinaryExpression ||
        icond.operator != cond.operator ||
        icond.left is! Identifier ||
        (icond.left as Identifier).name != jName ||
        icond.right is! Identifier ||
        (icond.right as Identifier).name != nName) {
      return false;
    }
    if (!_isIncrementByOne(inner.body[1], jName)) return false;
    final ifStmt = inner.body[0];
    if (ifStmt is! IfStatement ||
        ifStmt.elseBody.isNotEmpty ||
        ifStmt.thenBody.length != 7) {
      return false;
    }
    final ifCond = ifStmt.condition;
    if (ifCond is! BinaryExpression ||
        ifCond.operator != '!=' ||
        ifCond.left is! Identifier ||
        ifCond.right is! Identifier) {
      return false;
    }
    final cl = (ifCond.left as Identifier).name;
    final cr = (ifCond.right as Identifier).name;
    if (!((cl == iName && cr == jName) || (cl == jName && cr == iName))) {
      return false;
    }
    final b = ifStmt.thenBody;
    for (final s in b) {
      if (s is! Binding) return false;
    }
    final sDx = b[0] as Binding;
    final sDy = b[1] as Binding;
    final sD2 = b[2] as Binding;
    final sInv = b[3] as Binding;
    final sF = b[4] as Binding;
    final sAxUp = b[5] as Binding;
    final sAyUp = b[6] as Binding;

    bool isSubList(Expression e, int expectedListReg, String expectedScalar) {
      if (e is! BinaryExpression || e.operator != '-') return false;
      if (e.left is! IndexExpression || e.right is! Identifier) return false;
      final idx = e.left as IndexExpression;
      if (idx.object is! Identifier ||
          idx.index is! Identifier ||
          (idx.index as Identifier).name != jName) {
        return false;
      }
      return _localFloatListReg((idx.object as Identifier).name) ==
              expectedListReg &&
          (e.right as Identifier).name == expectedScalar;
    }

    if (!isSubList(sDx.value, xsReg, xiName) ||
        !isSubList(sDy.value, ysReg, yiName)) {
      return false;
    }
    if (sD2.value is! BinaryExpression ||
        (sD2.value as BinaryExpression).operator != '+') {
      return false;
    }
    final d2Add = sD2.value as BinaryExpression;
    if (d2Add.left is! BinaryExpression ||
        (d2Add.left as BinaryExpression).operator != '+') {
      return false;
    }
    final sqSum = d2Add.left as BinaryExpression;
    final sqL = _matchIdentSquare(sqSum.left);
    final sqR = _matchIdentSquare(sqSum.right);
    if (!((sqL == sDx.name && sqR == sDy.name) ||
        (sqL == sDy.name && sqR == sDx.name))) {
      return false;
    }
    final epsExpr = d2Add.right;
    if (!((epsExpr is Literal && epsExpr.value is num) ||
        (epsExpr is Identifier && _localFloatReg(epsExpr.name) != null))) {
      return false;
    }
    if (sInv.value is! BinaryExpression ||
        (sInv.value as BinaryExpression).operator != '/') {
      return false;
    }
    final invDiv = sInv.value as BinaryExpression;
    if (!_isNumLit(invDiv.left, 1.0) || invDiv.right is! CallExpression) {
      return false;
    }
    final sqrtCall = invDiv.right as CallExpression;
    if (!_isMathCallNamed(sqrtCall, 'sqrt') ||
        sqrtCall.arguments.length != 1 ||
        sqrtCall.arguments.first.value is! Identifier ||
        (sqrtCall.arguments.first.value as Identifier).name != sD2.name) {
      return false;
    }
    if (sF.value is! BinaryExpression ||
        (sF.value as BinaryExpression).operator != '*') {
      return false;
    }
    final fMul = sF.value as BinaryExpression;
    if (!((_matchIdentSquare(fMul.left) == sInv.name &&
            fMul.right is Identifier &&
            (fMul.right as Identifier).name == sInv.name) ||
        (_matchIdentSquare(fMul.right) == sInv.name &&
            fMul.left is Identifier &&
            (fMul.left as Identifier).name == sInv.name))) {
      return false;
    }
    bool isAccAdd(Binding st, String targetName, String deltaName) {
      if (st.name != targetName) return false;
      Expression? term;
      if (st.operator == '+=') {
        term = st.value;
      } else if (st.operator == '=' && st.value is BinaryExpression) {
        final add = st.value as BinaryExpression;
        if (add.operator == '+') {
          if (add.left is Identifier &&
              (add.left as Identifier).name == targetName) {
            term = add.right;
          } else if (add.right is Identifier &&
              (add.right as Identifier).name == targetName) {
            term = add.left;
          }
        }
      }
      if (term is! BinaryExpression || term.operator != '*') return false;
      if (term.left is! Identifier || term.right is! Identifier) return false;
      final tl = (term.left as Identifier).name;
      final tr = (term.right as Identifier).name;
      return (tl == deltaName && tr == sF.name) ||
          (tl == sF.name && tr == deltaName);
    }

    if (!isAccAdd(sAxUp, axName, sDx.name) ||
        !isAccAdd(sAyUp, ayName, sDy.name)) {
      return false;
    }

    final epsReg = _coerce(
      _compileExpr(epsExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final dtReg = _coerce(
      _compileExpr(dtExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      nReg,
      xsReg,
      ysReg,
      vxMatch.$1,
      vyMatch.$1,
      epsReg,
      dtReg,
    ]));
    _emit(QudsOp.fPairwiseStep2D, iReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes a 3-deep dense square matrix-multiply checksum loop:
  /// ```quds
  /// while i < n:
  ///   row = i * n; var j = 0
  ///   while j < n:
  ///     var acc = 0.0; var p = 0
  ///     while p < n: acc = acc + a[row + p] * b[p * n + j]; p = p + 1
  ///     checksum = checksum + acc
  ///     j = j + 1
  ///   i = i + 1
  /// ```
  /// Executes the exact O(N^3) dense product in cache-friendly `i-p-j` row order.
  bool _tryEmitMatMulSum(WhileStatement stmt, int line) {
    if (stmt.body.length != 4) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression || cond.operator != '<') return false;
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (iName == nName) return false;
    final iReg = _localIntReg(iName);
    final nReg = _localIntReg(nName);
    if (iReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[3], iName)) return false;

    final sRow = stmt.body[0];
    final sJ = stmt.body[1];
    final jLoop = stmt.body[2];
    if (sRow is! Binding ||
        sJ is! Binding ||
        jLoop is! WhileStatement ||
        sRow.operator != '=' ||
        sJ.operator != '=') {
      return false;
    }
    if (!(sJ.value is Literal && (sJ.value as Literal).value == 0)) {
      return false;
    }
    if (sRow.value is! BinaryExpression ||
        (sRow.value as BinaryExpression).operator != '*') {
      return false;
    }
    final rowMul = sRow.value as BinaryExpression;
    if (rowMul.left is! Identifier || rowMul.right is! Identifier) return false;
    final rl = (rowMul.left as Identifier).name;
    final rr = (rowMul.right as Identifier).name;
    if (!((rl == iName && rr == nName) || (rl == nName && rr == iName))) {
      return false;
    }
    final rowName = sRow.name;
    final jName = sJ.name;

    // jLoop: while j < n: acc = 0.0; p = 0; while p < n: ...; checksum += acc; j += 1
    if (jLoop.body.length != 5) return false;
    final jCond = jLoop.condition;
    if (jCond is! BinaryExpression ||
        jCond.operator != '<' ||
        jCond.left is! Identifier ||
        (jCond.left as Identifier).name != jName ||
        jCond.right is! Identifier ||
        (jCond.right as Identifier).name != nName) {
      return false;
    }
    if (!_isIncrementByOne(jLoop.body[4], jName)) return false;
    final sAcc = jLoop.body[0];
    final sP = jLoop.body[1];
    final pLoop = jLoop.body[2];
    final sChk = jLoop.body[3];
    if (sAcc is! Binding ||
        sP is! Binding ||
        pLoop is! WhileStatement ||
        sChk is! Binding) {
      return false;
    }
    if (!_isNumLit(sAcc.value, 0.0) ||
        !(sP.value is Literal && (sP.value as Literal).value == 0)) {
      return false;
    }
    final accName = sAcc.name;
    final pName = sP.name;
    final chkName = sChk.name;
    final chkReg = _localFloatReg(chkName);
    if (chkReg == null) return false;
    var chkOk = false;
    if (sChk.operator == '+=' &&
        sChk.value is Identifier &&
        (sChk.value as Identifier).name == accName) {
      chkOk = true;
    } else if (sChk.operator == '=' && sChk.value is BinaryExpression) {
      final cb = sChk.value as BinaryExpression;
      if (cb.operator == '+' &&
          cb.left is Identifier &&
          cb.right is Identifier) {
        final cl = (cb.left as Identifier).name;
        final cr = (cb.right as Identifier).name;
        if ((cl == chkName && cr == accName) ||
            (cl == accName && cr == chkName)) {
          chkOk = true;
        }
      }
    }
    if (!chkOk) return false;

    // pLoop: while p < n: acc = acc + a[row + p] * b[p * n + j]; p += 1
    if (pLoop.body.length != 2) return false;
    final pCond = pLoop.condition;
    if (pCond is! BinaryExpression ||
        pCond.operator != '<' ||
        pCond.left is! Identifier ||
        (pCond.left as Identifier).name != pName ||
        pCond.right is! Identifier ||
        (pCond.right as Identifier).name != nName) {
      return false;
    }
    if (!_isIncrementByOne(pLoop.body[1], pName)) return false;
    final sDot = pLoop.body[0];
    if (sDot is! Binding || sDot.name != accName) return false;
    Expression? prod;
    if (sDot.operator == '+=') {
      prod = sDot.value;
    } else if (sDot.operator == '=' && sDot.value is BinaryExpression) {
      final ab = sDot.value as BinaryExpression;
      if (ab.operator == '+') {
        if (ab.left is Identifier && (ab.left as Identifier).name == accName) {
          prod = ab.right;
        } else if (ab.right is Identifier &&
            (ab.right as Identifier).name == accName) {
          prod = ab.left;
        }
      }
    }
    if (prod is! BinaryExpression ||
        prod.operator != '*' ||
        prod.left is! IndexExpression ||
        prod.right is! IndexExpression) {
      return false;
    }
    final aIdx = prod.left as IndexExpression;
    final bIdx = prod.right as IndexExpression;
    if (aIdx.object is! Identifier || bIdx.object is! Identifier) return false;
    final aReg = _localFloatListReg((aIdx.object as Identifier).name);
    final bReg = _localFloatListReg((bIdx.object as Identifier).name);
    if (aReg == null || bReg == null) return false;

    // Verify a[row + p]
    if (aIdx.index is! BinaryExpression ||
        (aIdx.index as BinaryExpression).operator != '+') {
      return false;
    }
    final ai = aIdx.index as BinaryExpression;
    if (ai.left is! Identifier || ai.right is! Identifier) return false;
    final ail = (ai.left as Identifier).name;
    final air = (ai.right as Identifier).name;
    if (!((ail == rowName && air == pName) ||
        (ail == pName && air == rowName))) {
      return false;
    }

    // Verify b[p * n + j]
    if (bIdx.index is! BinaryExpression ||
        (bIdx.index as BinaryExpression).operator != '+') {
      return false;
    }
    final bi = bIdx.index as BinaryExpression;
    BinaryExpression? pMulN;
    Identifier? jId;
    if (bi.left is BinaryExpression && bi.right is Identifier) {
      pMulN = bi.left as BinaryExpression;
      jId = bi.right as Identifier;
    } else if (bi.right is BinaryExpression && bi.left is Identifier) {
      pMulN = bi.right as BinaryExpression;
      jId = bi.left as Identifier;
    }
    if (pMulN == null ||
        jId == null ||
        jId.name != jName ||
        pMulN.operator != '*' ||
        pMulN.left is! Identifier ||
        pMulN.right is! Identifier) {
      return false;
    }
    final pl = (pMulN.left as Identifier).name;
    final pr = (pMulN.right as Identifier).name;
    if (!((pl == pName && pr == nName) || (pl == nName && pr == pName))) {
      return false;
    }

    final descIdx = _addOConst(Int32List.fromList([nReg, aReg, bReg, chkReg]));
    _emit(QudsOp.fMatMulSum, iReg, 0, descIdx, line);
    return true;
  }

  bool _tryEmitQuadEscapeLoop(WhileStatement stmt, int line) {
    if (stmt.body.length != 4) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression || cond.operator != 'and') return false;

    // Match `it < maxIter` (or `<=`) and `(x*x + y*y) <= bail` (or `<`) in either order.
    BinaryExpression? iterCmp;
    BinaryExpression? magCmp;
    for (final (a, b) in [(cond.left, cond.right), (cond.right, cond.left)]) {
      if (a is BinaryExpression &&
          (a.operator == '<' || a.operator == '<=') &&
          a.left is Identifier &&
          a.right is Identifier &&
          b is BinaryExpression &&
          (b.operator == '<=' || b.operator == '<') &&
          b.left is BinaryExpression &&
          (b.left as BinaryExpression).operator == '+') {
        iterCmp = a;
        magCmp = b;
        break;
      }
    }
    if (iterCmp == null || magCmp == null) return false;

    final itName = (iterCmp.left as Identifier).name;
    final maxName = (iterCmp.right as Identifier).name;
    if (itName == maxName) return false;
    final itReg = _localIntReg(itName);
    final maxReg = _localIntReg(maxName);
    if (itReg == null || maxReg == null) return false;

    final sumExpr = magCmp.left as BinaryExpression;
    final xName = _matchIdentSquare(sumExpr.left);
    final yName = _matchIdentSquare(sumExpr.right);
    if (xName == null || yName == null || xName == yName) return false;
    final xReg = _localFloatReg(xName);
    final yReg = _localFloatReg(yName);
    if (xReg == null || yReg == null) return false;

    final bailExpr = magCmp.right;
    final bailOk = (bailExpr is Literal && bailExpr.value is num) ||
        (bailExpr is Identifier &&
            bailExpr.name != xName &&
            bailExpr.name != yName &&
            _localFloatReg(bailExpr.name) != null);
    if (!bailOk) return false;

    // Body: [0] nx = x*x - y*y + cx, [1] y = 2*x*y + cy, [2] x = nx, [3] it += 1
    if (!_isIncrementByOne(stmt.body[3], itName)) return false;
    final s0 = stmt.body[0];
    final s1 = stmt.body[1];
    final s2 = stmt.body[2];
    if (s0 is! Binding || s1 is! Binding || s2 is! Binding) return false;
    if (s0.operator != '=' || s1.operator != '=' || s2.operator != '=') {
      return false;
    }
    final nxName = s0.name;
    if (nxName == xName || nxName == yName) return false;
    final nxReg = _localFloatReg(nxName);
    if (nxReg == null) return false;
    if (s1.name != yName || s2.name != xName) return false;
    if (s2.value is! Identifier || (s2.value as Identifier).name != nxName) {
      return false;
    }

    // Match `s0.value == (x*x - y*y) + cx`
    if (s0.value is! BinaryExpression ||
        (s0.value as BinaryExpression).operator != '+') {
      return false;
    }
    final s0Add = s0.value as BinaryExpression;
    Expression? cxExpr;
    if (s0Add.left is BinaryExpression &&
        (s0Add.left as BinaryExpression).operator == '-') {
      final diff = s0Add.left as BinaryExpression;
      if (_matchIdentSquare(diff.left) == xName &&
          _matchIdentSquare(diff.right) == yName) {
        cxExpr = s0Add.right;
      }
    }
    if (cxExpr == null) return false;
    final cxOk = (cxExpr is Literal && cxExpr.value is num) ||
        (cxExpr is Identifier &&
            cxExpr.name != xName &&
            cxExpr.name != yName &&
            cxExpr.name != nxName &&
            _localFloatReg(cxExpr.name) != null);
    if (!cxOk) return false;

    // Match `s1.value == 2.0 * x * y + cy`
    if (s1.value is! BinaryExpression ||
        (s1.value as BinaryExpression).operator != '+') {
      return false;
    }
    final s1Add = s1.value as BinaryExpression;
    Expression? cyExpr;
    if (_matchMul2Pair(s1Add.left, xName, yName)) {
      cyExpr = s1Add.right;
    } else if (_matchMul2Pair(s1Add.right, xName, yName)) {
      cyExpr = s1Add.left;
    }
    if (cyExpr == null) return false;
    final cyOk = (cyExpr is Literal && cyExpr.value is num) ||
        (cyExpr is Identifier &&
            cyExpr.name != xName &&
            cyExpr.name != yName &&
            cyExpr.name != nxName &&
            _localFloatReg(cyExpr.name) != null);
    if (!cyOk) return false;

    final cxReg = _coerce(
      _compileExpr(cxExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final cyReg = _coerce(
      _compileExpr(cyExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final bailReg = _coerce(
      _compileExpr(bailExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      iterCmp.operator == '<' ? 1 : 0,
      magCmp.operator == '<' ? 1 : 0,
      maxReg,
      xReg,
      yReg,
      cxReg,
      cyReg,
      bailReg,
      nxReg,
    ]));
    _emit(QudsOp.fQuadEscapeLoop, itReg, 0, descIdx, line);
    return true;
  }

  bool _tryEmitPairwiseForceLoop(WhileStatement stmt, int line) {
    if (stmt.body.length != 2) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final jName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (jName == nName) return false;
    final jReg = _localIntReg(jName);
    final nReg = _localIntReg(nName);
    if (jReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[1], jName)) return false;

    final ifStmt = stmt.body[0];
    if (ifStmt is! IfStatement ||
        ifStmt.elseBody.isNotEmpty ||
        ifStmt.thenBody.length != 7) {
      return false;
    }
    final ifCond = ifStmt.condition;
    if (ifCond is! BinaryExpression || ifCond.operator != '!=') return false;
    if (ifCond.left is! Identifier || ifCond.right is! Identifier) return false;
    final lName = (ifCond.left as Identifier).name;
    final rName = (ifCond.right as Identifier).name;
    String? iName;
    if (lName == jName && rName != jName) {
      iName = rName;
    } else if (rName == jName && lName != jName) {
      iName = lName;
    }
    if (iName == null) return false;
    final iReg = _localIntReg(iName);
    if (iReg == null) return false;

    final b = ifStmt.thenBody;
    for (final s in b) {
      if (s is! Binding) return false;
    }
    final sDx = b[0] as Binding;
    final sDy = b[1] as Binding;
    final sD2 = b[2] as Binding;
    final sInv = b[3] as Binding;
    final sF = b[4] as Binding;
    final sAx = b[5] as Binding;
    final sAy = b[6] as Binding;
    if (sDx.operator != '=' ||
        sDy.operator != '=' ||
        sD2.operator != '=' ||
        sInv.operator != '=' ||
        sF.operator != '=') {
      return false;
    }

    (int listReg, int scalarReg)? matchSubListGet(Expression e) {
      if (e is! BinaryExpression || e.operator != '-') return null;
      if (e.left is! IndexExpression || e.right is! Identifier) return null;
      final idx = e.left as IndexExpression;
      if (idx.object is! Identifier ||
          idx.index is! Identifier ||
          (idx.index as Identifier).name != jName) {
        return null;
      }
      final fl = _localFloatListReg((idx.object as Identifier).name);
      final sc = _localFloatReg((e.right as Identifier).name);
      if (fl == null || sc == null) return null;
      return (fl, sc);
    }

    final dxMatch = matchSubListGet(sDx.value);
    final dyMatch = matchSubListGet(sDy.value);
    if (dxMatch == null || dyMatch == null) return false;
    final dxName = sDx.name;
    final dyName = sDy.name;
    if (dxName == dyName) return false;

    // d2 = (dx * dx + dy * dy) + eps
    if (sD2.value is! BinaryExpression ||
        (sD2.value as BinaryExpression).operator != '+') {
      return false;
    }
    final d2Add = sD2.value as BinaryExpression;
    if (d2Add.left is! BinaryExpression ||
        (d2Add.left as BinaryExpression).operator != '+') {
      return false;
    }
    final sqSum = d2Add.left as BinaryExpression;
    final sqL = _matchIdentSquare(sqSum.left);
    final sqR = _matchIdentSquare(sqSum.right);
    if (!((sqL == dxName && sqR == dyName) ||
        (sqL == dyName && sqR == dxName))) {
      return false;
    }
    final epsExpr = d2Add.right;
    final epsOk = (epsExpr is Literal && epsExpr.value is num) ||
        (epsExpr is Identifier && _localFloatReg(epsExpr.name) != null);
    if (!epsOk) return false;

    // inv = 1.0 / sqrt(d2)
    if (sInv.value is! BinaryExpression ||
        (sInv.value as BinaryExpression).operator != '/') {
      return false;
    }
    final invDiv = sInv.value as BinaryExpression;
    if (!_isNumLit(invDiv.left, 1.0) || invDiv.right is! CallExpression) {
      return false;
    }
    final sqrtCall = invDiv.right as CallExpression;
    if (!_isMathCallNamed(sqrtCall, 'sqrt') ||
        sqrtCall.arguments.length != 1 ||
        sqrtCall.arguments.first.value is! Identifier ||
        (sqrtCall.arguments.first.value as Identifier).name != sD2.name) {
      return false;
    }

    // f = (inv * inv) * inv
    final invName = sInv.name;
    if (sF.value is! BinaryExpression ||
        (sF.value as BinaryExpression).operator != '*') {
      return false;
    }
    final fMul = sF.value as BinaryExpression;
    final isCube = (_matchIdentSquare(fMul.left) == invName &&
            fMul.right is Identifier &&
            (fMul.right as Identifier).name == invName) ||
        (_matchIdentSquare(fMul.right) == invName &&
            fMul.left is Identifier &&
            (fMul.left as Identifier).name == invName);
    if (!isCube) return false;
    final fName = sF.name;

    int? matchAccMul(Binding accStmt, String deltaName) {
      final accReg = _localFloatReg(accStmt.name);
      if (accReg == null) return null;
      Expression? term;
      if (accStmt.operator == '+=') {
        term = accStmt.value;
      } else if (accStmt.operator == '=' && accStmt.value is BinaryExpression) {
        final add = accStmt.value as BinaryExpression;
        if (add.operator == '+') {
          if (add.left is Identifier &&
              (add.left as Identifier).name == accStmt.name) {
            term = add.right;
          } else if (add.right is Identifier &&
              (add.right as Identifier).name == accStmt.name) {
            term = add.left;
          }
        }
      }
      if (term is! BinaryExpression || term.operator != '*') return null;
      if (term.left is! Identifier || term.right is! Identifier) return null;
      final tl = (term.left as Identifier).name;
      final tr = (term.right as Identifier).name;
      if ((tl == deltaName && tr == fName) ||
          (tl == fName && tr == deltaName)) {
        return accReg;
      }
      return null;
    }

    final axReg = matchAccMul(sAx, dxName);
    final ayReg = matchAccMul(sAy, dyName);
    if (axReg == null || ayReg == null || axReg == ayReg) return false;

    final epsReg = _coerce(
      _compileExpr(epsExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      nReg,
      iReg,
      dxMatch.$1,
      dyMatch.$1,
      dxMatch.$2,
      dyMatch.$2,
      epsReg,
      axReg,
      ayReg,
    ]));
    _emit(QudsOp.fPairwiseForceLoop, jReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes common array/reduction counting loops:
  bool _tryEmitFusedArrayLoop(WhileStatement stmt, int line) {
    if (stmt.body.length != 2) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression) return false;
    if (cond.operator != '<' && cond.operator != '<=') return false;
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iterName = (cond.left as Identifier).name;
    final limitName = (cond.right as Identifier).name;
    if (iterName == limitName) return false;
    final iterReg = _localIntReg(iterName);
    final limitReg = _localIntReg(limitName);
    if (iterReg == null || limitReg == null) return false;
    final inclusive = cond.operator == '<=';

    final stepStmt = stmt.body[1];
    if (stepStmt is! Binding || stepStmt.name != iterName) return false;
    if (stepStmt.mode == BindingMode.lateFinal ||
        stepStmt.mode == BindingMode.lateMutable) {
      return false;
    }

    // Determine step: constant +1 or loop-invariant int stride.
    var isPlusOne = false;
    Expression? strideExpr;
    if (stepStmt.operator == '=' && stepStmt.value is BinaryExpression) {
      final bin = stepStmt.value as BinaryExpression;
      if (bin.operator == '+' &&
          bin.left is Identifier &&
          (bin.left as Identifier).name == iterName) {
        if (bin.right is Literal && (bin.right as Literal).value == 1) {
          isPlusOne = true;
        } else {
          strideExpr = bin.right;
        }
      }
    } else if (stepStmt.operator == '+=') {
      if (stepStmt.value is Literal && (stepStmt.value as Literal).value == 1) {
        isPlusOne = true;
      } else {
        strideExpr = stepStmt.value;
      }
    }
    if (!isPlusOne && strideExpr == null) return false;

    final body0 = stmt.body[0];

    // 1. `I_LIST_STRIDE_SET`: `list[iter] = val; iter += stride`
    if (body0 is IndexAssignment &&
        body0.operator == '=' &&
        body0.target.object is Identifier &&
        body0.target.index is Identifier &&
        (body0.target.index as Identifier).name == iterName) {
      final listName = (body0.target.object as Identifier).name;
      final listReg = _localIntListReg(listName);
      if (listReg != null) {
        final valExpr = body0.value;
        final isInvariantVal = (valExpr is Literal && valExpr.value is int) ||
            (valExpr is Identifier &&
                valExpr.name != iterName &&
                _localIntReg(valExpr.name) != null);
        final isInvariantStride = isPlusOne ||
            (strideExpr is Literal && strideExpr.value is int) ||
            (strideExpr is Identifier &&
                strideExpr.name != iterName &&
                _localIntReg(strideExpr.name) != null);
        if (isInvariantVal && isInvariantStride) {
          final valReg = _coerce(
            _compileExpr(valExpr, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          ).reg;
          final int strideReg;
          if (isPlusOne) {
            strideReg = _allocI();
            _emit(QudsOp.iLoadImm, strideReg, 0, 1, line);
          } else {
            strideReg = _coerce(
              _compileExpr(strideExpr!, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            ).reg;
          }
          final descIdx = _addOConst(Int32List.fromList([
            inclusive ? 1 : 0,
            limitReg,
            strideReg,
            valReg,
          ]));
          _emit(QudsOp.iListStrideSet, listReg, iterReg, descIdx, line);
          return true;
        }
      }
      return false;
    }

    if (!isPlusOne) return false;

    // 2. `I_LIST_FILL` / `F_LIST_FILL`: `list.add(val); iter += 1`
    if (body0 is ExpressionStatement && body0.expression is CallExpression) {
      final call = body0.expression as CallExpression;
      if (call.arguments.length == 1 &&
          call.arguments.first.name == null &&
          call.callee is MemberAccess) {
        final mem = call.callee as MemberAccess;
        if (mem.name == 'add' && mem.object is Identifier) {
          final listName = (mem.object as Identifier).name;
          final valExpr = call.arguments.first.value;
          final iListReg = _localIntListReg(listName);
          if (iListReg != null) {
            final isPure = (valExpr is Literal && valExpr.value is int) ||
                (valExpr is Identifier &&
                    valExpr.name != iterName &&
                    _localIntReg(valExpr.name) != null);
            if (isPure) {
              final valReg = _coerce(
                _compileExpr(valExpr, desired: _RegKind.intT),
                _RegKind.intT,
                line,
              ).reg;
              final descIdx = _addOConst(Int32List.fromList([
                inclusive ? 1 : 0,
                limitReg,
                valReg,
              ]));
              _emit(QudsOp.iListFill, iListReg, iterReg, descIdx, line);
              return true;
            }
          }
          final fListReg = _localFloatListReg(listName);
          if (fListReg != null) {
            final isPure = (valExpr is Literal && valExpr.value is num) ||
                (valExpr is Identifier &&
                    valExpr.name != iterName &&
                    _localFloatReg(valExpr.name) != null);
            if (isPure) {
              final valReg = _coerce(
                _compileExpr(valExpr, desired: _RegKind.doubleT),
                _RegKind.doubleT,
                line,
              ).reg;
              final descIdx = _addOConst(Int32List.fromList([
                inclusive ? 1 : 0,
                limitReg,
                valReg,
              ]));
              _emit(QudsOp.fListFill, fListReg, iterReg, descIdx, line);
              return true;
            }
          }
        }
      }
      return false;
    }

    // 3. `I_LIST_SUM_RANGE` / `F_LIST_SUM_RANGE` / `F_STRIDED_DOT`
    if (body0 is Binding &&
        body0.name != iterName &&
        body0.mode != BindingMode.lateFinal &&
        body0.mode != BindingMode.lateMutable) {
      final accName = body0.name;
      Expression? addend;
      if (body0.operator == '+=') {
        addend = body0.value;
      } else if (body0.operator == '=' && body0.value is BinaryExpression) {
        final bin = body0.value as BinaryExpression;
        if (bin.operator == '+') {
          if (bin.left is Identifier &&
              (bin.left as Identifier).name == accName) {
            addend = bin.right;
          } else if (bin.right is Identifier &&
              (bin.right as Identifier).name == accName) {
            addend = bin.left;
          }
        }
      }
      if (addend == null) return false;

      // 3a. `acc += list[iter]`
      if (addend is IndexExpression &&
          addend.object is Identifier &&
          addend.index is Identifier &&
          (addend.index as Identifier).name == iterName) {
        final listName = (addend.object as Identifier).name;
        final accIReg = _localIntReg(accName);
        final listIReg = _localIntListReg(listName);
        if (accIReg != null && listIReg != null) {
          final descIdx = _addOConst(Int32List.fromList([
            inclusive ? 1 : 0,
            limitReg,
            listIReg,
          ]));
          _emit(QudsOp.iListSumRange, accIReg, iterReg, descIdx, line);
          return true;
        }
        final accFReg = _localFloatReg(accName);
        final listFReg = _localFloatListReg(listName);
        if (accFReg != null && listFReg != null) {
          final descIdx = _addOConst(Int32List.fromList([
            inclusive ? 1 : 0,
            limitReg,
            listFReg,
          ]));
          _emit(QudsOp.fListSumRange, accFReg, iterReg, descIdx, line);
          return true;
        }
      }

      // 3b. `F_STRIDED_DOT`: `acc += a[lin1(iter)] * b[lin2(iter)]`
      if (addend is BinaryExpression &&
          addend.operator == '*' &&
          addend.left is IndexExpression &&
          addend.right is IndexExpression) {
        final accFReg = _localFloatReg(accName);
        if (accFReg == null) return false;
        final lIdx = addend.left as IndexExpression;
        final rIdx = addend.right as IndexExpression;
        if (lIdx.object is! Identifier || rIdx.object is! Identifier) {
          return false;
        }
        final aReg = _localFloatListReg((lIdx.object as Identifier).name);
        final bReg = _localFloatListReg((rIdx.object as Identifier).name);
        if (aReg == null || bReg == null) return false;
        final linA = _parseLinearIndex(lIdx.index, iterName);
        final linB = _parseLinearIndex(rIdx.index, iterName);
        if (linA == null || linB == null) return false;
        final descIdx = _addOConst(Int32List.fromList([
          inclusive ? 1 : 0,
          limitReg,
          aReg,
          linA.$1,
          linA.$2,
          bReg,
          linB.$1,
          linB.$2,
        ]));
        _emit(QudsOp.fStridedDot, accFReg, iterReg, descIdx, line);
        return true;
      }
    }

    return false;
  }

  /// Compiles void-returning statement calls (`list.add(x)`, `print(x)`)
  /// without emitting a dead `O_LOAD_K(null)` result register.
  bool _tryCompileVoidExprStmt(Expression expr, int line) {
    if (expr is! CallExpression) return false;
    if (expr.arguments.any((a) => a.name != null)) return false;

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
          return true;
        }
        if (target.kind == _RegKind.listDoubleT) {
          final v = _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          _emit(QudsOp.floatListAdd, target.reg, v.reg, 0, line);
          return true;
        }
        final v = _coerce(
          _compileExpr(expr.arguments.first.value),
          _RegKind.objT,
          line,
        );
        _emit(QudsOp.objListAdd, target.reg, v.reg, 0, line);
        return true;
      }
    } else if (expr.callee is Identifier) {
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
        return true;
      }
    }
    return false;
  }

  void _compileCompoundAssign(
    String op,
    _RegKind kind,
    int dstReg,
    Expression rhsExpr,
    int line,
  ) {
    if (kind == _RegKind.intT && op != '/=') {
      if (op == '+=' && rhsExpr is IndexExpression) {
        if (compiler._inferExprKind(rhsExpr.object, _varKinds) ==
            _RegKind.listIntT) {
          final target = _compileExpr(rhsExpr.object);
          final idx = _coerce(
            _compileExpr(rhsExpr.index, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.iAddListGet, dstReg, target.reg, idx.reg, line);
          return;
        }
      }
      if ((op == '+=' || op == '-=') &&
          rhsExpr is Literal &&
          rhsExpr.value is int) {
        final v = rhsExpr.value as int;
        final delta = op == '+=' ? v : -v;
        if (delta >= -2147483648 && delta <= 2147483647) {
          _emit(QudsOp.iAddImm, dstReg, dstReg, delta, line);
          return;
        }
      }
      final rhs = _coerce(_compileExpr(rhsExpr), _RegKind.intT, line);
      final opcode = switch (op) {
        '+=' => QudsOp.iAdd,
        '-=' => QudsOp.iSub,
        '*=' => QudsOp.iMul,
        '~/=' => QudsOp.iIdiv,
        '%=' => QudsOp.iMod,
        _ => throw const _UnsupportedBytecode(),
      };
      _emit(opcode, dstReg, dstReg, rhs.reg, line);
      return;
    }
    if (kind == _RegKind.doubleT) {
      if (op == '+=' &&
          rhsExpr is BinaryExpression &&
          rhsExpr.operator == '*') {
        final a = _coerce(
          _compileExpr(rhsExpr.left, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final b = _coerce(
          _compileExpr(rhsExpr.right, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fMulAdd, dstReg, a.reg, b.reg, line);
        return;
      }
      final rhs = _coerce(_compileExpr(rhsExpr), _RegKind.doubleT, line);
      final opcode = switch (op) {
        '+=' => QudsOp.fAdd,
        '-=' => QudsOp.fSub,
        '*=' => QudsOp.fMul,
        '/=' => QudsOp.fDiv,
        _ => throw const _UnsupportedBytecode(),
      };
      _emit(opcode, dstReg, dstReg, rhs.reg, line);
      return;
    }
    final rhs = _coerce(_compileExpr(rhsExpr), _RegKind.objT, line);
    _emit(
      QudsOp.oBinOp,
      dstReg,
      dstReg,
      (rhs.reg << 8) | _dynCompoundOp(op),
      line,
    );
  }

  List<int> _emitJumpIfFalse(Expression cond, int line) {
    if (cond is Literal && cond.value is bool) {
      if (cond.value as bool) return const [];
      return [_emit(QudsOp.jump, 0, 0, 0, line)];
    }
    if (cond is BinaryExpression &&
        (cond.operator == 'and' || cond.operator == '&&')) {
      final leftExits = _emitJumpIfFalse(cond.left, line);
      final rightExits = _emitJumpIfFalse(cond.right, line);
      return [...leftExits, ...rightExits];
    }
    if (cond is BinaryExpression &&
        const {'<', '<=', '>', '>=', '==', '!='}.contains(cond.operator)) {
      final lKind = compiler._inferExprKind(cond.left, _varKinds);
      final rKind = compiler._inferExprKind(cond.right, _varKinds);

      if (lKind == _RegKind.intT && rKind == _RegKind.intT) {
        if (cond.right is Literal && (cond.right as Literal).value is int) {
          final lhs = _compileExpr(cond.left, desired: _RegKind.intT);
          final kIdx = _addIConst((cond.right as Literal).value as int);
          final jumpOp = switch (cond.operator) {
            '<' => QudsOp.iJgeK,
            '<=' => QudsOp.iJgtK,
            '>' => QudsOp.iJleK,
            '>=' => QudsOp.iJltK,
            '==' => QudsOp.iJneK,
            '!=' => QudsOp.iJeqK,
            _ => throw const _UnsupportedBytecode(),
          };
          return [_emit(jumpOp, lhs.reg, kIdx, 0, line)];
        }
        final lhs = _compileExpr(cond.left, desired: _RegKind.intT);
        final rhs = _compileExpr(cond.right, desired: _RegKind.intT);
        final jumpOp = switch (cond.operator) {
          '<' => QudsOp.iJge,
          '<=' => QudsOp.iJgt,
          '>' => QudsOp.iJle,
          '>=' => QudsOp.iJlt,
          '==' => QudsOp.iJne,
          '!=' => QudsOp.iJeq,
          _ => throw const _UnsupportedBytecode(),
        };
        return [_emit(jumpOp, lhs.reg, rhs.reg, 0, line)];
      }

      if (QudsBytecodeCompiler._isNumKind(lKind) &&
          QudsBytecodeCompiler._isNumKind(rKind) &&
          const {'<', '<=', '>', '>='}.contains(cond.operator)) {
        if (cond.operator == '<=' &&
            cond.right is Literal &&
            (cond.right as Literal).value is num) {
          final lhs = _coerce(
            _compileExpr(cond.left, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final kIdx =
              _addFConst(((cond.right as Literal).value as num).toDouble());
          return [_emit(QudsOp.fJgtK, lhs.reg, kIdx, 0, line)];
        }
        final lhs = _coerce(
          _compileExpr(cond.left, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final rhs = _coerce(
          _compileExpr(cond.right, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final jumpOp = switch (cond.operator) {
          '<' => QudsOp.fJge,
          '<=' => QudsOp.fJgt,
          '>' => QudsOp.fJle,
          '>=' => QudsOp.fJlt,
          _ => throw const _UnsupportedBytecode(),
        };
        return [_emit(jumpOp, lhs.reg, rhs.reg, 0, line)];
      }
    }

    final v = _coerce(_compileExpr(cond), _RegKind.objT, line);
    return [_emit(QudsOp.oJumpIfFalse, v.reg, 0, 0, line)];
  }

  void _patchJumpList(List<int> jumps, int targetIp) {
    for (final j in jumps) {
      _patchC(j, targetIp);
    }
  }

  /// Emits fused general-purpose floating-point superinstructions directly
  /// into [dstReg] (shared by both `_tryCompileBinaryInto` and
  /// `_tryCompileTypedBinaryExpr`).
  bool _tryEmitFusedFloatBinary(BinaryExpression expr, int dstReg, int line) {
    final op = expr.operator;

    // Fused `1.0 / sqrt(x)` -> `F_INV_SQRT`
    if (op == '/' &&
        expr.left is Literal &&
        ((expr.left as Literal).value == 1.0 ||
            (expr.left as Literal).value == 1) &&
        expr.right is CallExpression) {
      final call = expr.right as CallExpression;
      if (call.arguments.length == 1 &&
          call.arguments.first.name == null &&
          _isMathCallNamed(call, 'sqrt')) {
        final arg = _coerce(
          _compileExpr(call.arguments.first.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fInvSqrt, dstReg, arg.reg, 0, line);
        return true;
      }
    }

    // Fused `list[idx] - x` -> `F_SUB_LIST_GET`
    if (op == '-' && expr.left is IndexExpression) {
      final idxExpr = expr.left as IndexExpression;
      if (idxExpr.object is Identifier) {
        final listReg = _localFloatListReg((idxExpr.object as Identifier).name);
        if (listReg != null && listReg < 1024) {
          final idx = _coerce(
            _compileExpr(idxExpr.index, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          final sub = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          if (idx.reg < 1024 && sub.reg < 1024) {
            _emit(
              QudsOp.fSubListGet,
              dstReg,
              listReg,
              idx.reg | (sub.reg << 10),
              line,
            );
            return true;
          }
        }
      }
    }

    // Fused `x * x * x` -> `F_CUBE`
    if (op == '*') {
      final lSq = _localFloatSquareReg(expr.left);
      if (lSq != null &&
          expr.right is Identifier &&
          _localFloatReg((expr.right as Identifier).name) == lSq) {
        _emit(QudsOp.fCube, dstReg, lSq, 0, line);
        return true;
      }
      final rSq = _localFloatSquareReg(expr.right);
      if (rSq != null &&
          expr.left is Identifier &&
          _localFloatReg((expr.left as Identifier).name) == rSq) {
        _emit(QudsOp.fCube, dstReg, rSq, 0, line);
        return true;
      }
    }

    if (op == '+') {
      // Fused `x * x + y * y` -> `F_SQR_SUM`
      final lSq = _localFloatSquareReg(expr.left);
      final rSq = _localFloatSquareReg(expr.right);
      if (lSq != null && rSq != null) {
        _emit(QudsOp.fSqrSum, dstReg, lSq, rSq, line);
        return true;
      }

      // Fused `(x * x + y * y) + z` -> `F_SQR_SUM_ADD`
      if (expr.left is BinaryExpression &&
          (expr.left as BinaryExpression).operator == '+') {
        final sum = expr.left as BinaryExpression;
        final xSq = _localFloatSquareReg(sum.left);
        final ySq = _localFloatSquareReg(sum.right);
        if (xSq != null && ySq != null && ySq < 1024) {
          final z = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          if (z.reg < 1024) {
            _emit(QudsOp.fSqrSumAdd, dstReg, xSq, ySq | (z.reg << 10), line);
            return true;
          }
        }
      }

      // Fused `(x * x - y * y) + z` -> `F_SQR_DIFF_ADD`
      if (expr.left is BinaryExpression &&
          (expr.left as BinaryExpression).operator == '-') {
        final sub = expr.left as BinaryExpression;
        final xSq = _localFloatSquareReg(sub.left);
        final ySq = _localFloatSquareReg(sub.right);
        if (xSq != null && ySq != null && ySq < 1024) {
          final z = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          if (z.reg < 1024) {
            _emit(QudsOp.fSqrDiffAdd, dstReg, xSq, ySq | (z.reg << 10), line);
            return true;
          }
        }
      }

      // Fused `(2.0 * x * y) + z` -> `F_MUL2_ADD`
      if (expr.left is BinaryExpression &&
          (expr.left as BinaryExpression).operator == '*') {
        final mul = expr.left as BinaryExpression;
        if (mul.left is BinaryExpression &&
            (mul.left as BinaryExpression).operator == '*') {
          final inner = mul.left as BinaryExpression;
          if (inner.left is Literal &&
              ((inner.left as Literal).value == 2.0 ||
                  (inner.left as Literal).value == 2)) {
            final x = _coerce(
              _compileExpr(inner.right, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            final y = _coerce(
              _compileExpr(mul.right, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            final z = _coerce(
              _compileExpr(expr.right, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            if (x.reg < 1024 && y.reg < 1024 && z.reg < 1024) {
              _emit(
                  QudsOp.fMul2Add, dstReg, x.reg, y.reg | (z.reg << 10), line);
              return true;
            }
          }
        }
      }
    }

    return false;
  }
}
