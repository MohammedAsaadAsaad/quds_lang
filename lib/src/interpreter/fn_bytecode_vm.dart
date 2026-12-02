/// General-Purpose Indexed-Local Register Bytecode Compiler & Synchronous VM
/// (`QudsFnBytecodeVm`) for accelerating arbitrary [QudsUserFunction] bodies.
///
/// Pure Dart (zero `dart:io` or FFI). Compiles eligible Quds function bodies
/// lazily on first call into flat 4-word `Int32List` register bytecode where:
/// - All parameters and local variables live in fixed integer register slots
///   (`regs[0..numLocals-1]`) — **zero `QudsEnvironment` / `HashMap` lookups**.
/// - All free outer variables (e.g. imported SDK functions like `encodeJson`,
///   `parseJson`, `web.*`, or outer module globals) are resolved **once** per
///   invocation into a flat `List<QudsSlot>` array (`outerSlots[idx].value`).
/// - Map literals with constant keys use a single `makeMapConstKeys` opcode
///   without re-evaluating keys on every iteration.
/// - 2-part and 3-part interpolated strings concatenate directly without
///   allocating a `StringBuffer`.
/// - Execution runs in a **pure synchronous `FutureOr<Object?>` dispatch loop**
///   with step/timeout checks on loop back-edges and calls, seamlessly yielding
///   or transitioning to async only when a cooperative yield or real `Future`
///   occurs.
/// - Any unsupported construct (closures, local functions, `defer`, `try`,
///   `shadow`, `late`, reactive writes, debugger/profiler hooks) causes the
///   compiler to return `null` so [QudsEvaluator] executes with 100% identical
///   semantics.
library;

import 'dart:async';
import 'dart:typed_data';

import '../ast.dart';
import '../source.dart';
import 'environment.dart';
import 'evaluator.dart';
import 'exceptions.dart';
import 'values.dart';

/// Flat 4-word opcodes (`op`, `dst`, `a`, `b`) for [QudsFnBytecodeVm].
abstract final class QudsFnOp {
  static const int retNull = 0;
  static const int ret = 1;
  static const int loadConst = 2;
  static const int move = 3;
  static const int loadOuter = 4;
  static const int storeOuter = 5;
  static const int add = 6;
  static const int sub = 7;
  static const int mul = 8;
  static const int div = 9;
  static const int intDiv = 10;
  static const int mod = 11;
  static const int lt = 12;
  static const int le = 13;
  static const int gt = 14;
  static const int ge = 15;
  static const int eq = 16;
  static const int ne = 17;
  static const int neg = 18;
  static const int not = 19;
  static const int bitNot = 20;
  static const int binaryFallback = 21;
  static const int jump = 22;
  static const int jumpBack = 23;
  static const int jumpIfFalse = 24;
  static const int jumpIfTrue = 25;
  static const int jumpIfPresent = 26;
  static const int expectBool = 27;
  static const int makeList = 28;
  static const int makeSet = 29;
  static const int makeMap = 30;
  static const int makeMapConstKeys = 31;
  static const int makeString2 = 32;
  static const int makeString3 = 33;
  static const int makeStringN = 34;
  static const int getIndex = 35;
  static const int setIndex = 36;
  static const int getMember = 37;
  static const int getLength = 38;
  static const int setMember = 39;
  static const int call0 = 40;
  static const int call1 = 41;
  static const int call2 = 42;
  static const int callN = 43;
  static const int callMember0 = 44;
  static const int callMember1 = 45;
  static const int callMemberN = 46;
  static const int resultUnwrap = 47;
  static const int listAdd = 48;
  static const int typeTest = 49;
  static const int convert = 50;
}

class _FnMemberSpec {
  const _FnMemberSpec(this.name, this.nullAware);
  final String name;
  final bool nullAware;
}

class _FnCallNSpec {
  const _FnCallNSpec(this.startReg, this.argc);
  final int startReg;
  final int argc;
}

class _FnMemberCallSpec {
  const _FnMemberCallSpec(this.name, this.nullAware, this.startReg, this.argc);
  final String name;
  final bool nullAware;
  final int startReg;
  final int argc;
}

class _FnTypeTestSpec {
  const _FnTypeTestSpec(this.operator, this.type);
  final String operator;
  final String type;
}

class _FnConvertSpec {
  const _FnConvertSpec(this.type, this.safe);
  final String type;
  final bool safe;
}

class _FnMapConstKeysSpec {
  const _FnMapConstKeysSpec(this.keys, this.valStartReg);
  final List<Object?> keys;
  final int valStartReg;
}

class _FnLoopPatch {
  _FnLoopPatch(this.continueTarget);
  final int continueTarget;
  final List<int> breakJumps = [];
}

/// Compiled indexed-register bytecode for a single [QudsUserFunction].
class QudsCompiledUserFn {
  const QudsCompiledUserFn({
    required this.name,
    required this.code,
    required this.constants,
    required this.spans,
    required this.numRegs,
    required this.arity,
    required this.outerNames,
    required this.mutatedOuters,
  });

  final String name;
  final Int32List code;
  final List<Object?> constants;
  final List<SourceSpan> spans;
  final int numRegs;
  final int arity;
  final List<String> outerNames;
  final List<bool> mutatedOuters;
}

class _UnsupportedFnBytecode implements Exception {
  const _UnsupportedFnBytecode();
}

/// Lazily compiles a [QudsUserFunction] into [QudsCompiledUserFn].
class QudsFnBytecodeCompiler {
  QudsFnBytecodeCompiler._(this._closure);

  final QudsEnvironment _closure;
  final List<int> _code = [];
  final List<Object?> _constants = [];
  final List<SourceSpan> _spans = [];

  /// Stack of lexical scopes mapping local name -> (regIndex, isMutable).
  final List<Map<String, (int, bool)>> _scopes = [];
  final Map<String, int> _outerIndex = {};
  final List<String> _outerNames = [];
  final List<bool> _mutatedOuters = [];
  final List<_FnLoopPatch> _loops = [];

  int _nextReg = 0;
  int _maxReg = 1;

  static final Expando<_FnCacheBox> _cache =
      Expando<_FnCacheBox>('quds_fn_bytecode_cache');

  /// Returns a cached [QudsCompiledUserFn] for [fn], or `null` if [fn] uses
  /// features that require [QudsEvaluator].
  static QudsCompiledUserFn? getOrCompile(QudsUserFunction fn) {
    final existing = _cache[fn];
    if (existing != null) return existing.compiled;
    final compiled = tryCompile(fn);
    _cache[fn] = _FnCacheBox(compiled);
    return compiled;
  }

  static QudsCompiledUserFn? tryCompile(QudsUserFunction fn) {
    if (fn.isAsync ||
        fn.generator.isNotEmpty ||
        fn.receiver != null ||
        fn.body == null) {
      return null;
    }
    for (final p in fn.parameters) {
      if (p.variadic ||
          p.defaultValue != null ||
          p.isNamed ||
          p.type.startsWith('Optional')) {
        return null;
      }
    }
    final c = QudsFnBytecodeCompiler._(fn.closure);
    try {
      c._compileFunction(fn);
      return QudsCompiledUserFn(
        name: fn.name,
        code: Int32List.fromList(c._code),
        constants: List.unmodifiable(c._constants),
        spans: List.unmodifiable(c._spans),
        numRegs: c._maxReg,
        arity: fn.parameters.length,
        outerNames: List.unmodifiable(c._outerNames),
        mutatedOuters: List.unmodifiable(c._mutatedOuters),
      );
    } on _UnsupportedFnBytecode {
      return null;
    }
  }

  int _allocReg() {
    final r = _nextReg++;
    if (_nextReg > _maxReg) _maxReg = _nextReg;
    return r;
  }

  int _allocContiguous(int count) {
    final start = _nextReg;
    _nextReg += count;
    if (_nextReg > _maxReg) _maxReg = _nextReg;
    return start;
  }

  int _addConst(Object? val) {
    _constants.add(val);
    return _constants.length - 1;
  }

  int _emit(int op, int dst, int a, int b, SourceSpan span) {
    final pc = _code.length;
    _code.add(op);
    _code.add(dst);
    _code.add(a);
    _code.add(b);
    _spans.add(span);
    return pc;
  }

  void _patchJump(int pc, int targetPc) {
    _code[pc + 2] = targetPc;
  }

  (int, bool)? _lookupLocal(String name) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final hit = _scopes[i][name];
      if (hit != null) return hit;
    }
    return null;
  }

  int _ensureOuter(String name, {bool mutated = false}) {
    final existing = _outerIndex[name];
    if (existing != null) {
      if (mutated) _mutatedOuters[existing] = true;
      return existing;
    }
    // Verify the outer symbol exists in the lexical closure chain (else bail
    // so QudsEvaluator emits exact E200 error at runtime).
    if (_closure.resolveSlot(name) == null) {
      throw const _UnsupportedFnBytecode();
    }
    final idx = _outerNames.length;
    _outerNames.add(name);
    _mutatedOuters.add(mutated);
    _outerIndex[name] = idx;
    return idx;
  }

  void _compileFunction(QudsUserFunction fn) {
    final rootScope = <String, (int, bool)>{};
    _scopes.add(rootScope);
    for (final p in fn.parameters) {
      final r = _allocReg();
      rootScope[p.name] = (r, p.mutable);
    }
    for (final stmt in fn.body!) {
      _compileStmt(stmt);
    }
    _emit(QudsFnOp.retNull, 0, 0, 0, fn.span);
  }

  void _compileBlock(List<Statement> stmts) {
    final savedReg = _nextReg;
    _scopes.add(<String, (int, bool)>{});
    for (final stmt in stmts) {
      _compileStmt(stmt);
    }
    _scopes.removeLast();
    _nextReg = savedReg;
  }

  /// Detects pure numeric list-fill loops (`while i < n: xs.add(numericExpr); i = i + 1`)
  /// which [QudsEvaluator._execWhileFast] promotes directly to Tier-1 unboxed
  /// `Int64List` / `Float64List` kernels — bail out of fn bytecode so Tier-1
  /// loop promotion wins on those functions!
  static bool _isTier1NumericListLoop(WhileStatement stmt) {
    var hasListAdd = false;
    var hasComplexCall = false;
    void scanExpr(Expression e) {
      switch (e) {
        case CallExpression(:final callee, :final arguments):
          if (callee is MemberAccess &&
              callee.name == 'add' &&
              callee.object is Identifier &&
              arguments.length == 1) {
            hasListAdd = true;
            scanExpr(arguments[0].value);
          } else {
            hasComplexCall = true;
          }
        case MapExpression():
        case SetExpression():
        case InterpolatedString():
          hasComplexCall = true;
        case BinaryExpression(:final left, :final right):
          scanExpr(left);
          scanExpr(right);
        case UnaryExpression(:final operand):
          scanExpr(operand);
        case IndexExpression(:final object, :final index):
          scanExpr(object);
          scanExpr(index);
        default:
          break;
      }
    }

    for (final s in stmt.body) {
      if (s is ExpressionStatement) {
        scanExpr(s.expression);
      } else if (s is Binding) {
        scanExpr(s.value);
      } else {
        hasComplexCall = true;
      }
    }
    return hasListAdd && !hasComplexCall;
  }

  void _compileStmt(Statement stmt) {
    switch (stmt) {
      case Binding(
          :final name,
          :final mode,
          :final type,
          :final operator,
          :final value,
          :final open,
        ):
        if (open ||
            type != null && type.isNotEmpty ||
            value is DotShorthand ||
            operator == '??=') {
          throw const _UnsupportedFnBytecode();
        }
        if (mode == BindingMode.lateFinal ||
            mode == BindingMode.computed ||
            mode == BindingMode.shadow ||
            mode == BindingMode.shadowMutable) {
          throw const _UnsupportedFnBytecode();
        }

        if (operator != '=') {
          // Compound assignment (`+=`, `-=`, etc.) to existing mutable var.
          final baseOp = operator.substring(0, operator.length - 1);
          final local = _lookupLocal(name);
          final savedTmp = _nextReg;
          if (local != null) {
            if (!local.$2) throw const _UnsupportedFnBytecode(); // E202
            final rhs = _compileExpr(value);
            _emitBinary(local.$1, local.$1, rhs, baseOp, stmt.span);
            _nextReg = savedTmp;
            return;
          }
          final outerIdx = _ensureOuter(name, mutated: true);
          final curReg = _allocReg();
          _emit(QudsFnOp.loadOuter, curReg, outerIdx, 0, stmt.span);
          final rhs = _compileExpr(value);
          final resReg = _allocReg();
          _emitBinary(resReg, curReg, rhs, baseOp, stmt.span);
          _emit(QudsFnOp.storeOuter, resReg, outerIdx, 0, stmt.span);
          _nextReg = savedTmp;
          return;
        }

        if (mode == BindingMode.mutable || mode == BindingMode.constant) {
          // Explicit new local variable in current scope.
          if (_scopes.last.containsKey(name)) {
            throw const _UnsupportedFnBytecode(); // E201 duplicate
          }
          if (_lookupLocal(name) != null ||
              _closure.resolveSlot(name) != null) {
            throw const _UnsupportedFnBytecode(); // E203 shadow check
          }
          final reg = _allocReg();
          final savedTmp = _nextReg;
          final valReg = _compileExpr(value);
          if (valReg != reg) {
            _emit(QudsFnOp.move, reg, valReg, 0, stmt.span);
          }
          _nextReg = savedTmp;
          _scopes.last[name] = (reg, mode == BindingMode.mutable);
          return;
        }

        // BindingMode.inferred (`x = expr`):
        // Reassign if `x` is an existing mutable local/outer; otherwise bind new immutable local.
        final existingLocal = _lookupLocal(name);
        if (existingLocal != null) {
          if (!existingLocal.$2) {
            throw const _UnsupportedFnBytecode(); // E202 immutable reassign
          }
          final savedTmp = _nextReg;
          final valReg = _compileExpr(value);
          if (valReg != existingLocal.$1) {
            _emit(QudsFnOp.move, existingLocal.$1, valReg, 0, stmt.span);
          }
          _nextReg = savedTmp;
          return;
        }
        final outerSlot = _closure.resolveSlot(name);
        if (outerSlot != null) {
          if (!outerSlot.mutable) {
            throw const _UnsupportedFnBytecode(); // E202 or E203
          }
          final outerIdx = _ensureOuter(name, mutated: true);
          final savedTmp = _nextReg;
          final valReg = _compileExpr(value);
          _emit(QudsFnOp.storeOuter, valReg, outerIdx, 0, stmt.span);
          _nextReg = savedTmp;
          return;
        }
        // Fresh immutable local variable in current scope!
        final reg = _allocReg();
        final savedTmp = _nextReg;
        final valReg = _compileExpr(value);
        if (valReg != reg) {
          _emit(QudsFnOp.move, reg, valReg, 0, stmt.span);
        }
        _nextReg = savedTmp;
        _scopes.last[name] = (reg, false);

      case ExpressionStatement(:final expression):
        final savedTmp = _nextReg;
        _compileExpr(expression);
        _nextReg = savedTmp;

      case ReturnStatement(:final value):
        if (value == null) {
          _emit(QudsFnOp.retNull, 0, 0, 0, stmt.span);
        } else {
          final savedTmp = _nextReg;
          final r = _compileExpr(value);
          _emit(QudsFnOp.ret, r, 0, 0, stmt.span);
          _nextReg = savedTmp;
        }

      case IfStatement(:final condition, :final thenBody, :final elseBody):
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jFalse =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(thenBody);
        if (elseBody.isNotEmpty) {
          final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, stmt.span);
          _patchJump(jFalse, _code.length);
          _compileBlock(elseBody);
          _patchJump(jEnd, _code.length);
        } else {
          _patchJump(jFalse, _code.length);
        }

      case WhenStatement(:final condition, :final body):
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jFalse =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(body);
        _patchJump(jFalse, _code.length);

      case GuardStatement(:final condition, :final elseBody):
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jTrue = _emit(QudsFnOp.jumpIfTrue, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(elseBody);
        _patchJump(jTrue, _code.length);

      case WhileStatement(:final condition, :final body, :final elseBody):
        if (elseBody.isNotEmpty || _isTier1NumericListLoop(stmt)) {
          throw const _UnsupportedFnBytecode();
        }
        final loopStart = _code.length;
        final loopPatch = _FnLoopPatch(loopStart);
        _loops.add(loopPatch);
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jExit =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(body);
        final bodyOps = ((_code.length - loopStart) >> 2).clamp(1, 10000);
        _emit(QudsFnOp.jumpBack, 0, loopStart, bodyOps, stmt.span);
        final afterLoop = _code.length;
        _patchJump(jExit, afterLoop);
        for (final bj in loopPatch.breakJumps) {
          _patchJump(bj, afterLoop);
        }
        _loops.removeLast();

      case BreakStatement(:final label, :final value):
        if (label != null || value != null || _loops.isEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        final bj = _emit(QudsFnOp.jump, 0, 0, 0, stmt.span);
        _loops.last.breakJumps.add(bj);

      case ContinueStatement(:final label):
        if (label != null || _loops.isEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        _emit(QudsFnOp.jumpBack, 0, _loops.last.continueTarget, 2, stmt.span);

      case IndexAssignment(:final target, :final operator, :final value):
        if (operator != '=') throw const _UnsupportedFnBytecode();
        final savedTmp = _nextReg;
        final objReg = _compileExpr(target.object);
        final idxReg = _compileExpr(target.index);
        final valReg = _compileExpr(value);
        _emit(QudsFnOp.setIndex, objReg, idxReg, valReg, stmt.span);
        _nextReg = savedTmp;

      case MemberAssignment(
          :final object,
          :final name,
          :final operator,
          :final value,
        ):
        if (operator != '=') throw const _UnsupportedFnBytecode();
        final savedTmp = _nextReg;
        final objReg = _compileExpr(object);
        final valReg = _compileExpr(value);
        final kName = _addConst(name);
        _emit(QudsFnOp.setMember, objReg, valReg, kName, stmt.span);
        _nextReg = savedTmp;

      default:
        throw const _UnsupportedFnBytecode();
    }
  }

  void _emitBinary(int dst, int lReg, int rReg, String op, SourceSpan span) {
    final opCode = switch (op) {
      '+' => QudsFnOp.add,
      '-' => QudsFnOp.sub,
      '*' => QudsFnOp.mul,
      '/' => QudsFnOp.div,
      '~/' => QudsFnOp.intDiv,
      '%' => QudsFnOp.mod,
      '<' => QudsFnOp.lt,
      '<=' => QudsFnOp.le,
      '>' => QudsFnOp.gt,
      '>=' => QudsFnOp.ge,
      '==' => QudsFnOp.eq,
      '!=' => QudsFnOp.ne,
      _ => -1,
    };
    if (opCode != -1) {
      _emit(opCode, dst, lReg, rReg, span);
    } else {
      final meta = _addConst((rReg, op));
      _emit(QudsFnOp.binaryFallback, dst, lReg, meta, span);
    }
  }

  int _compileExpr(Expression expr) {
    switch (expr) {
      case Literal(:final value):
        final dst = _allocReg();
        final k = _addConst(value);
        _emit(QudsFnOp.loadConst, dst, k, 0, expr.span);
        return dst;

      case DurationLiteral(:final microseconds):
        final dst = _allocReg();
        final k = _addConst(Duration(microseconds: microseconds));
        _emit(QudsFnOp.loadConst, dst, k, 0, expr.span);
        return dst;

      case Identifier(:final name):
        if (name == r'$') throw const _UnsupportedFnBytecode();
        if (name == 'missing') {
          final dst = _allocReg();
          final k = _addConst(QudsMissing.instance);
          _emit(QudsFnOp.loadConst, dst, k, 0, expr.span);
          return dst;
        }
        final local = _lookupLocal(name);
        if (local != null) return local.$1;
        final outerIdx = _ensureOuter(name);
        final dst = _allocReg();
        _emit(QudsFnOp.loadOuter, dst, outerIdx, 0, expr.span);
        return dst;

      case UnaryExpression(:final operator, :final operand):
        final src = _compileExpr(operand);
        final dst = _allocReg();
        if (operator == '-') {
          _emit(QudsFnOp.neg, dst, src, 0, expr.span);
        } else if (operator == '!' || operator == 'not') {
          _emit(QudsFnOp.not, dst, src, 0, expr.span);
        } else if (operator == '~') {
          _emit(QudsFnOp.bitNot, dst, src, 0, expr.span);
        } else {
          throw const _UnsupportedFnBytecode();
        }
        return dst;

      case BinaryExpression(:final left, :final operator, :final right):
        if (operator == '&&' || operator == 'and') {
          final dst = _allocReg();
          final lReg = _compileExpr(left);
          _emit(QudsFnOp.expectBool, lReg, 0, 0, left.span);
          _emit(QudsFnOp.move, dst, lReg, 0, left.span);
          final jFalse = _emit(QudsFnOp.jumpIfFalse, lReg, 0, 0, left.span);
          final rReg = _compileExpr(right);
          _emit(QudsFnOp.expectBool, rReg, 0, 0, right.span);
          _emit(QudsFnOp.move, dst, rReg, 0, right.span);
          _patchJump(jFalse, _code.length);
          return dst;
        }
        if (operator == '||' || operator == 'or') {
          final dst = _allocReg();
          final lReg = _compileExpr(left);
          _emit(QudsFnOp.expectBool, lReg, 0, 0, left.span);
          _emit(QudsFnOp.move, dst, lReg, 0, left.span);
          final jTrue = _emit(QudsFnOp.jumpIfTrue, lReg, 0, 0, left.span);
          final rReg = _compileExpr(right);
          _emit(QudsFnOp.expectBool, rReg, 0, 0, right.span);
          _emit(QudsFnOp.move, dst, rReg, 0, right.span);
          _patchJump(jTrue, _code.length);
          return dst;
        }
        if (operator == '??') {
          final dst = _allocReg();
          final lReg = _compileExpr(left);
          _emit(QudsFnOp.move, dst, lReg, 0, left.span);
          final jPres = _emit(QudsFnOp.jumpIfPresent, lReg, 0, 0, left.span);
          final rReg = _compileExpr(right);
          _emit(QudsFnOp.move, dst, rReg, 0, right.span);
          _patchJump(jPres, _code.length);
          return dst;
        }
        final lReg = _compileExpr(left);
        final rReg = _compileExpr(right);
        final dst = _allocReg();
        _emitBinary(dst, lReg, rReg, operator, expr.span);
        return dst;

      case IfExpression(:final condition, :final thenValue, :final elseValue):
        final dst = _allocReg();
        final condReg = _compileExpr(condition);
        final jFalse =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        final thenReg = _compileExpr(thenValue);
        _emit(QudsFnOp.move, dst, thenReg, 0, thenValue.span);
        final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, expr.span);
        _patchJump(jFalse, _code.length);
        final elseReg = _compileExpr(elseValue);
        _emit(QudsFnOp.move, dst, elseReg, 0, elseValue.span);
        _patchJump(jEnd, _code.length);
        return dst;

      case MemberAccess(:final object, :final name, :final nullAware):
        final objReg = _compileExpr(object);
        final dst = _allocReg();
        if (!nullAware && name == 'length') {
          _emit(QudsFnOp.getLength, dst, objReg, 0, expr.span);
        } else {
          final spec = _addConst(_FnMemberSpec(name, nullAware));
          _emit(QudsFnOp.getMember, dst, objReg, spec, expr.span);
        }
        return dst;

      case IndexExpression(:final object, :final index):
        final objReg = _compileExpr(object);
        final idxReg = _compileExpr(index);
        final dst = _allocReg();
        _emit(QudsFnOp.getIndex, dst, objReg, idxReg, expr.span);
        return dst;

      case TypeApplication(:final callee):
        return _compileExpr(callee);

      case TypeTestExpression(:final operand, :final operator, :final type):
        final src = _compileExpr(operand);
        final dst = _allocReg();
        final spec = _addConst(_FnTypeTestSpec(operator, type));
        _emit(QudsFnOp.typeTest, dst, src, spec, expr.span);
        return dst;

      case ConversionExpression(:final operand, :final type, :final safe):
        final src = _compileExpr(operand);
        final dst = _allocReg();
        final spec = _addConst(_FnConvertSpec(type, safe));
        _emit(QudsFnOp.convert, dst, src, spec, expr.span);
        return dst;

      case InterpolatedString(:final parts):
        if (parts.length == 2) {
          final r0 = _compileExpr(parts[0]);
          final r1 = _compileExpr(parts[1]);
          final dst = _allocReg();
          _emit(QudsFnOp.makeString2, dst, r0, r1, expr.span);
          return dst;
        }
        if (parts.length == 3) {
          final start = _allocContiguous(3);
          for (var i = 0; i < 3; i++) {
            final r = _compileExpr(parts[i]);
            if (r != start + i) {
              _emit(QudsFnOp.move, start + i, r, 0, parts[i].span);
            }
          }
          final dst = _allocReg();
          _emit(QudsFnOp.makeString3, dst, start, 3, expr.span);
          return dst;
        }
        final start = _allocContiguous(parts.length);
        for (var i = 0; i < parts.length; i++) {
          final r = _compileExpr(parts[i]);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, parts[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeStringN, dst, start, parts.length, expr.span);
        return dst;

      case ListExpression(:final elements, :final nullAware):
        if (nullAware.any((e) => e) ||
            elements.any((e) =>
                e is SpreadElement ||
                e is NullAwareElement ||
                e is CollectionIf ||
                e is CollectionFor)) {
          throw const _UnsupportedFnBytecode();
        }
        final start = _allocContiguous(elements.length);
        for (var i = 0; i < elements.length; i++) {
          final r = _compileExpr(elements[i]);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, elements[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeList, dst, start, elements.length, expr.span);
        return dst;

      case SetExpression(:final elements, :final nullAware):
        if (nullAware.any((e) => e) ||
            elements.any((e) =>
                e is SpreadElement ||
                e is NullAwareElement ||
                e is CollectionIf ||
                e is CollectionFor)) {
          throw const _UnsupportedFnBytecode();
        }
        final start = _allocContiguous(elements.length);
        for (var i = 0; i < elements.length; i++) {
          final r = _compileExpr(elements[i]);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, elements[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeSet, dst, start, elements.length, expr.span);
        return dst;

      case MapExpression(:final keys, :final values):
        final count = keys.length;
        final allConstKeys = count > 0 && keys.every((k) => k is Literal);
        if (allConstKeys) {
          final constKeys = [for (final k in keys) (k as Literal).value];
          final start = _allocContiguous(count);
          for (var i = 0; i < count; i++) {
            final vr = _compileExpr(values[i]);
            if (vr != start + i) {
              _emit(QudsFnOp.move, start + i, vr, 0, values[i].span);
            }
          }
          final dst = _allocReg();
          final spec = _addConst(_FnMapConstKeysSpec(constKeys, start));
          _emit(QudsFnOp.makeMapConstKeys, dst, spec, count, expr.span);
          return dst;
        }
        final start = _allocContiguous(count * 2);
        for (var i = 0; i < count; i++) {
          final kr = _compileExpr(keys[i]);
          if (kr != start + i * 2) {
            _emit(QudsFnOp.move, start + i * 2, kr, 0, keys[i].span);
          }
          final vr = _compileExpr(values[i]);
          if (vr != start + i * 2 + 1) {
            _emit(QudsFnOp.move, start + i * 2 + 1, vr, 0, values[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeMap, dst, start, count, expr.span);
        return dst;

      case CallExpression(:final callee, :final arguments):
        for (final a in arguments) {
          if (a.name != null || a.value is SpreadElement) {
            throw const _UnsupportedFnBytecode();
          }
        }
        if (callee is MemberAccess) {
          final recvReg = _compileExpr(callee.object);
          if (!callee.nullAware &&
              callee.name == 'unwrap' &&
              arguments.isEmpty) {
            final dst = _allocReg();
            _emit(QudsFnOp.resultUnwrap, dst, recvReg, 0, expr.span);
            return dst;
          }
          if (!callee.nullAware &&
              callee.name == 'add' &&
              arguments.length == 1) {
            final argReg = _compileExpr(arguments[0].value);
            final dst = _allocReg();
            _emit(QudsFnOp.listAdd, dst, recvReg, argReg, expr.span);
            return dst;
          }
          final argc = arguments.length;
          if (argc == 0) {
            final dst = _allocReg();
            final spec = _addConst(
              _FnMemberCallSpec(callee.name, callee.nullAware, 0, 0),
            );
            _emit(QudsFnOp.callMember0, dst, recvReg, spec, expr.span);
            return dst;
          }
          if (argc == 1) {
            final argReg = _compileExpr(arguments[0].value);
            final dst = _allocReg();
            final spec = _addConst(
              _FnMemberCallSpec(callee.name, callee.nullAware, argReg, 1),
            );
            _emit(QudsFnOp.callMember1, dst, recvReg, spec, expr.span);
            return dst;
          }
          final start = _allocContiguous(argc);
          for (var i = 0; i < argc; i++) {
            final r = _compileExpr(arguments[i].value);
            if (r != start + i) {
              _emit(QudsFnOp.move, start + i, r, 0, arguments[i].value.span);
            }
          }
          final dst = _allocReg();
          final spec = _addConst(
            _FnMemberCallSpec(callee.name, callee.nullAware, start, argc),
          );
          _emit(QudsFnOp.callMemberN, dst, recvReg, spec, expr.span);
          return dst;
        }

        final calleeReg = _compileExpr(callee);
        final argc = arguments.length;
        if (argc == 0) {
          final dst = _allocReg();
          _emit(QudsFnOp.call0, dst, calleeReg, 0, expr.span);
          return dst;
        }
        if (argc == 1) {
          final a0 = _compileExpr(arguments[0].value);
          final dst = _allocReg();
          _emit(QudsFnOp.call1, dst, calleeReg, a0, expr.span);
          return dst;
        }
        if (argc == 2) {
          final start = _allocContiguous(2);
          final a0 = _compileExpr(arguments[0].value);
          if (a0 != start) {
            _emit(QudsFnOp.move, start, a0, 0, arguments[0].value.span);
          }
          final a1 = _compileExpr(arguments[1].value);
          if (a1 != start + 1) {
            _emit(QudsFnOp.move, start + 1, a1, 0, arguments[1].value.span);
          }
          final dst = _allocReg();
          _emit(QudsFnOp.call2, dst, calleeReg, start, expr.span);
          return dst;
        }
        final start = _allocContiguous(argc);
        for (var i = 0; i < argc; i++) {
          final r = _compileExpr(arguments[i].value);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, arguments[i].value.span);
          }
        }
        final dst = _allocReg();
        final spec = _addConst(_FnCallNSpec(start, argc));
        _emit(QudsFnOp.callN, dst, calleeReg, spec, expr.span);
        return dst;

      default:
        throw const _UnsupportedFnBytecode();
    }
  }
}

class _FnCacheBox {
  const _FnCacheBox(this.compiled);
  final QudsCompiledUserFn? compiled;
}

/// Synchronous-first Register Bytecode Executor for [QudsCompiledUserFn].
class QudsFnBytecodeVm {
  const QudsFnBytecodeVm._();

  static FutureOr<Object?> execute(
    QudsCompiledUserFn compiled,
    QudsUserFunction fn,
    List<Object?> positional,
    QudsEvaluator runtime,
    SourceSpan callSpan,
  ) {
    final outerCount = compiled.outerNames.length;
    final outerSlots = List<QudsSlot?>.filled(outerCount, null);
    for (var i = 0; i < outerCount; i++) {
      final slot = fn.closure.resolveSlot(compiled.outerNames[i]);
      if (slot == null) {
        throw QudsRuntimeException(
          'Undefined variable `${compiled.outerNames[i]}`.',
          callSpan,
          code: 'E200',
        );
      }
      if (compiled.mutatedOuters[i] && !slot.mutable) {
        throw QudsRuntimeException(
          'Cannot reassign immutable variable `${compiled.outerNames[i]}`.',
          callSpan,
          code: 'E202',
        );
      }
      outerSlots[i] = slot;
    }

    final regs = List<Object?>.filled(compiled.numRegs, null);
    for (var i = 0; i < compiled.arity; i++) {
      regs[i] = positional[i];
    }

    return _runSync(compiled, regs, outerSlots, runtime, 0);
  }

  static FutureOr<Object?> _runSync(
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int startPc,
  ) {
    final code = compiled.code;
    final constants = compiled.constants;
    final spans = compiled.spans;
    final len = code.length;
    var pc = startPc;
    final checkExt = runtime.hasExtensionOperators;
    final checkPrimExt = runtime.hasPrimitiveExtensionOperators;
    final arg1 = List<Object?>.filled(1, null);
    final arg2 = List<Object?>.filled(2, null);

    while (pc < len) {
      final op = code[pc];
      final dst = code[pc + 1];
      final a = code[pc + 2];
      final b = code[pc + 3];
      final spanIdx = pc >> 2;
      pc += 4;

      switch (op) {
        case QudsFnOp.retNull:
          return null;

        case QudsFnOp.ret:
          return regs[dst];

        case QudsFnOp.loadConst:
          regs[dst] = constants[a];

        case QudsFnOp.move:
          regs[dst] = regs[a];

        case QudsFnOp.loadOuter:
          final slot = outerSlots[a]!;
          if (!slot.initialized) {
            throw QudsRuntimeException(
              'Late variable `${slot.name}` was read before initialization.',
              spans[spanIdx],
              code: 'E204',
            );
          }
          regs[dst] = slot.value;

        case QudsFnOp.storeOuter:
          final slot = outerSlots[a]!;
          if (!runtime.allowMutation) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.featureDisabled,
              'Mutation of `${slot.name}` is disallowed by policy.',
              spans[spanIdx],
            );
          }
          slot.value = regs[dst];
          if (runtime.vmHasReactiveState) {
            return _resumeAfterVoid(
              runtime.vmNotifyStateChanged(),
              compiled,
              regs,
              outerSlots,
              runtime,
              pc,
            );
          }

        case QudsFnOp.add:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l + r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l + r;
          } else if (l is String && r is String && !checkExt) {
            final out = l + r;
            runtime.vmCheckStringLength(out.length, spans[spanIdx]);
            regs[dst] = out;
          } else {
            final res = runtime.vmApplyBinary(l, '+', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.sub:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l - r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l - r;
          } else {
            final res = runtime.vmApplyBinary(l, '-', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.mul:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l * r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l * r;
          } else {
            final res = runtime.vmApplyBinary(l, '*', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.div:
          final l = regs[a];
          final r = regs[b];
          if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l / r;
          } else {
            final res = runtime.vmApplyBinary(l, '/', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.intDiv:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && r != 0 && !checkPrimExt) {
            regs[dst] = l ~/ r;
          } else {
            final res = runtime.vmApplyBinary(l, '~/', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.mod:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && r != 0 && !checkPrimExt) {
            regs[dst] = l % r;
          } else if (l is num && r is num && r != 0 && !checkPrimExt) {
            regs[dst] = l % r;
          } else {
            final res = runtime.vmApplyBinary(l, '%', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.lt:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l < r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l < r;
          } else {
            final res = runtime.vmApplyBinary(l, '<', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.le:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l <= r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l <= r;
          } else {
            final res = runtime.vmApplyBinary(l, '<=', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.gt:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l > r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l > r;
          } else {
            final res = runtime.vmApplyBinary(l, '>', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.ge:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l >= r;
          } else if (l is num && r is num && !checkPrimExt) {
            regs[dst] = l >= r;
          } else {
            final res = runtime.vmApplyBinary(l, '>=', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.eq:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l == r;
          } else if (l is String && r is String && !checkExt) {
            regs[dst] = l == r;
          } else if (l is bool && r is bool && !checkPrimExt) {
            regs[dst] = l == r;
          } else {
            final res = runtime.vmApplyBinary(l, '==', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.ne:
          final l = regs[a];
          final r = regs[b];
          if (l is int && r is int && !checkPrimExt) {
            regs[dst] = l != r;
          } else if (l is String && r is String && !checkExt) {
            regs[dst] = l != r;
          } else if (l is bool && r is bool && !checkPrimExt) {
            regs[dst] = l != r;
          } else {
            final res = runtime.vmApplyBinary(l, '!=', r, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.neg:
          final v = regs[a];
          if (v is num && !checkPrimExt) {
            regs[dst] = -v;
          } else {
            final res = runtime.vmApplyUnary('-', v, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.not:
          regs[dst] = !runtime.vmExpectBool(regs[a], spans[spanIdx]);

        case QudsFnOp.bitNot:
          final res = runtime.vmApplyUnary('~', regs[a], spans[spanIdx]);
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.binaryFallback:
          final (rReg, opStr) = constants[b] as (int, String);
          final res =
              runtime.vmApplyBinary(regs[a], opStr, regs[rReg], spans[spanIdx]);
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.expectBool:
          runtime.vmExpectBool(regs[dst], spans[spanIdx]);

        case QudsFnOp.jump:
          pc = a;

        case QudsFnOp.jumpBack:
          pc = a;
          if (runtime.vmAddStepsNeedsYield(b, spans[spanIdx])) {
            return _resumeAfterVoid(
              Future<void>.delayed(Duration.zero),
              compiled,
              regs,
              outerSlots,
              runtime,
              pc,
            );
          }

        case QudsFnOp.jumpIfFalse:
          final v = regs[dst];
          if (v is bool) {
            if (!v) pc = a;
          } else if (!runtime.vmExpectBool(v, spans[spanIdx])) {
            pc = a;
          }

        case QudsFnOp.jumpIfTrue:
          final v = regs[dst];
          if (v is bool) {
            if (v) pc = a;
          } else if (runtime.vmExpectBool(v, spans[spanIdx])) {
            pc = a;
          }

        case QudsFnOp.jumpIfPresent:
          final v = regs[dst];
          if (v != null && v is! QudsMissing) pc = a;

        case QudsFnOp.makeList:
          final List<Object?> out;
          if (b == 0) {
            out = <Object?>[];
          } else if (b == 1) {
            out = <Object?>[regs[a]];
          } else if (b == 2) {
            out = <Object?>[regs[a], regs[a + 1]];
          } else if (b == 3) {
            out = <Object?>[regs[a], regs[a + 1], regs[a + 2]];
          } else {
            out = List<Object?>.filled(b, null, growable: true);
            for (var i = 0; i < b; i++) {
              out[i] = regs[a + i];
            }
          }
          runtime.vmCheckCollectionSize(b, spans[spanIdx]);
          regs[dst] = out;

        case QudsFnOp.makeSet:
          final out = <Object?>{};
          for (var i = 0; i < b; i++) {
            out.add(regs[a + i]);
          }
          runtime.vmCheckCollectionSize(out.length, spans[spanIdx]);
          regs[dst] = out;

        case QudsFnOp.makeMap:
          final out = <Object?, Object?>{};
          for (var i = 0; i < b; i++) {
            out[regs[a + i * 2]] = regs[a + i * 2 + 1];
          }
          runtime.vmCheckCollectionSize(out.length, spans[spanIdx]);
          regs[dst] = out;

        case QudsFnOp.makeMapConstKeys:
          final spec = constants[a] as _FnMapConstKeysSpec;
          final keys = spec.keys;
          final base = spec.valStartReg;
          final out = <Object?, Object?>{};
          for (var i = 0; i < b; i++) {
            out[keys[i]] = regs[base + i];
          }
          runtime.vmCheckCollectionSize(out.length, spans[spanIdx]);
          regs[dst] = out;

        case QudsFnOp.makeString2:
          final v0 = regs[a];
          final v1 = regs[b];
          if (v0 is String && v1 is int) {
            final out = '$v0$v1';
            runtime.vmCheckStringLength(out.length, spans[spanIdx]);
            regs[dst] = out;
          } else if (v0 is String && v1 is String) {
            final out = '$v0$v1';
            runtime.vmCheckStringLength(out.length, spans[spanIdx]);
            regs[dst] = out;
          } else if ((v0 is String || v0 is num || v0 is bool || v0 == null) &&
              (v1 is String || v1 is num || v1 is bool || v1 == null)) {
            final out = '$v0$v1';
            runtime.vmCheckStringLength(out.length, spans[spanIdx]);
            regs[dst] = out;
          } else {
            final s0 = runtime.formatValueForOutput(v0, spans[spanIdx]);
            final s1 = runtime.formatValueForOutput(v1, spans[spanIdx]);
            if (s0 is Future<String> || s1 is Future<String>) {
              return _resumeString2(s0, s1, dst, spans[spanIdx], compiled, regs,
                  outerSlots, runtime, pc);
            }
            final out = '$s0$s1';
            runtime.vmCheckStringLength(out.length, spans[spanIdx]);
            regs[dst] = out;
          }

        case QudsFnOp.makeString3:
          final v0 = regs[a];
          final v1 = regs[a + 1];
          final v2 = regs[a + 2];
          if ((v0 is String || v0 is num || v0 is bool || v0 == null) &&
              (v1 is String || v1 is num || v1 is bool || v1 == null) &&
              (v2 is String || v2 is num || v2 is bool || v2 == null)) {
            final out = '$v0$v1$v2';
            runtime.vmCheckStringLength(out.length, spans[spanIdx]);
            regs[dst] = out;
          } else {
            final res = _formatStringN(regs, a, 3, spans[spanIdx], runtime);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.makeStringN:
          final res = _formatStringN(regs, a, b, spans[spanIdx], runtime);
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.getIndex:
          final c = regs[a];
          final idx = regs[b];
          if (c is Map && !checkExt) {
            regs[dst] = c[idx];
          } else if (c is List && idx is int && !checkExt) {
            final realIdx = idx < 0 ? c.length + idx : idx;
            if (realIdx < 0 || realIdx >= c.length) {
              throw QudsRuntimeException(
                'Index $idx out of range for list of length ${c.length}.',
                spans[spanIdx],
              );
            }
            regs[dst] = c[realIdx];
          } else {
            final res = runtime.vmEvalIndexRead(c, idx, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.setIndex:
          final obj = regs[dst];
          final idx = regs[a];
          final val = regs[b];
          if ((obj is List && idx is int) || obj is Map) {
            runtime.vmAssignIndexSync(obj, idx, val, spans[spanIdx]);
          } else {
            return _resumeAfterVoid(
              runtime.vmExecIndexAssign(obj, idx, '=', val, spans[spanIdx]),
              compiled,
              regs,
              outerSlots,
              runtime,
              pc,
            );
          }

        case QudsFnOp.getLength:
          final obj = regs[a];
          if (obj is String) {
            regs[dst] = obj.length;
          } else if (obj is List) {
            regs[dst] = obj.length;
          } else if (obj is Map) {
            regs[dst] = obj.length;
          } else if (obj is Set) {
            regs[dst] = obj.length;
          } else {
            final res =
                runtime.vmEvalMemberRead(obj, 'length', false, spans[spanIdx]);
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.getMember:
          final spec = constants[b] as _FnMemberSpec;
          final res = runtime.vmEvalMemberRead(
              regs[a], spec.name, spec.nullAware, spans[spanIdx]);
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.setMember:
          final propName = constants[b] as String;
          final fut = runtime.vmExecMemberAssign(
            regs[dst],
            propName,
            '=',
            regs[a],
            runtime.globalEnv,
            spans[spanIdx],
          );
          return _resumeAfterVoid(fut, compiled, regs, outerSlots, runtime, pc);

        case QudsFnOp.resultUnwrap:
          final recv = regs[a];
          if (recv is QudsResult) {
            regs[dst] = recv.unwrap();
          } else {
            final res = runtime.vmInvokeMemberCall(
              recv,
              'unwrap',
              false,
              const <Object?>[],
              const <String, Object?>{},
              spans[spanIdx],
            );
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.listAdd:
          final recv = regs[a];
          if (recv is List) {
            recv.add(regs[b]);
            runtime.vmCheckCollectionSize(recv.length, spans[spanIdx]);
            regs[dst] = null;
          } else {
            final res = runtime.vmInvokeMemberCall(
              recv,
              'add',
              false,
              <Object?>[regs[b]],
              const <String, Object?>{},
              spans[spanIdx],
            );
            if (res is Future<Object?>) {
              return _resumeAssign(
                  res, dst, compiled, regs, outerSlots, runtime, pc);
            }
            regs[dst] = res;
          }

        case QudsFnOp.call0:
          final callee = regs[a];
          final FutureOr<Object?> res;
          if (callee is QudsNativeFunction && callee.isSync) {
            res = runtime.vmInvokeSyncNative(
                callee, const <Object?>[], spans[spanIdx]);
          } else {
            res = runtime.vmInvokeCallable(callee, const <Object?>[],
                const <String, Object?>{}, spans[spanIdx]);
          }
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.call1:
          final callee = regs[a];
          final FutureOr<Object?> res;
          if (callee is QudsNativeFunction && callee.isSync) {
            arg1[0] = regs[b];
            res = runtime.vmInvokeSyncNative(callee, arg1, spans[spanIdx]);
            arg1[0] = null;
          } else {
            res = runtime.vmInvokeCallable(callee, <Object?>[regs[b]],
                const <String, Object?>{}, spans[spanIdx]);
          }
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.call2:
          final callee = regs[a];
          final FutureOr<Object?> res;
          if (callee is QudsNativeFunction && callee.isSync) {
            arg2[0] = regs[b];
            arg2[1] = regs[b + 1];
            res = runtime.vmInvokeSyncNative(callee, arg2, spans[spanIdx]);
            arg2[0] = null;
            arg2[1] = null;
          } else {
            res = runtime.vmInvokeCallable(
                callee,
                <Object?>[regs[b], regs[b + 1]],
                const <String, Object?>{},
                spans[spanIdx]);
          }
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.callN:
          final spec = constants[b] as _FnCallNSpec;
          final pos = List<Object?>.generate(
              spec.argc, (i) => regs[spec.startReg + i],
              growable: false);
          final callee = regs[a];
          final FutureOr<Object?> res;
          if (callee is QudsNativeFunction && callee.isSync) {
            res = runtime.vmInvokeSyncNative(callee, pos, spans[spanIdx]);
          } else {
            res = runtime.vmInvokeCallable(
                callee, pos, const <String, Object?>{}, spans[spanIdx]);
          }
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.callMember0:
          final spec = constants[b] as _FnMemberCallSpec;
          final recv = regs[a];
          if (recv is QudsResult && spec.name == 'unwrap') {
            if (recv.isOk) {
              regs[dst] = recv.value;
              continue;
            }
          }
          final res = runtime.vmInvokeMemberCall(
            recv,
            spec.name,
            spec.nullAware,
            const <Object?>[],
            const <String, Object?>{},
            spans[spanIdx],
          );
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.callMember1:
          final spec = constants[b] as _FnMemberCallSpec;
          final res = runtime.vmInvokeMemberCall(
            regs[a],
            spec.name,
            spec.nullAware,
            <Object?>[regs[spec.startReg]],
            const <String, Object?>{},
            spans[spanIdx],
          );
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.callMemberN:
          final spec = constants[b] as _FnMemberCallSpec;
          final pos = List<Object?>.generate(
              spec.argc, (i) => regs[spec.startReg + i],
              growable: false);
          final res = runtime.vmInvokeMemberCall(
            regs[a],
            spec.name,
            spec.nullAware,
            pos,
            const <String, Object?>{},
            spans[spanIdx],
          );
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;

        case QudsFnOp.typeTest:
          final spec = constants[b] as _FnTypeTestSpec;
          regs[dst] = runtime.vmApplyTypeTest(
              regs[a], spec.operator, spec.type, spans[spanIdx]);

        case QudsFnOp.convert:
          final spec = constants[b] as _FnConvertSpec;
          final res = runtime.vmApplyConversion(
              regs[a], spec.type, spec.safe, spans[spanIdx]);
          if (res is Future<Object?>) {
            return _resumeAssign(
                res, dst, compiled, regs, outerSlots, runtime, pc);
          }
          regs[dst] = res;
      }
    }
    return null;
  }

  static FutureOr<Object?> _formatStringN(
    List<Object?> regs,
    int start,
    int count,
    SourceSpan span,
    QudsEvaluator runtime,
  ) {
    final buf = StringBuffer();
    for (var i = 0; i < count; i++) {
      final v = regs[start + i];
      if (v is String || v is num || v is bool || v == null) {
        buf.write(v);
        runtime.vmCheckStringLength(buf.length, span);
      } else {
        final f = runtime.formatValueForOutput(v, span);
        if (f is Future<String>) {
          return _formatStringNAsync(
              buf, f, regs, start, i + 1, count, span, runtime);
        }
        buf.write(f);
        runtime.vmCheckStringLength(buf.length, span);
      }
    }
    return buf.toString();
  }

  static Future<String> _formatStringNAsync(
    StringBuffer buf,
    Future<String> pending,
    List<Object?> regs,
    int start,
    int nextIdx,
    int count,
    SourceSpan span,
    QudsEvaluator runtime,
  ) async {
    buf.write(await pending);
    runtime.vmCheckStringLength(buf.length, span);
    for (var i = nextIdx; i < count; i++) {
      final f = runtime.formatValueForOutput(regs[start + i], span);
      buf.write(f is Future<String> ? await f : f);
      runtime.vmCheckStringLength(buf.length, span);
    }
    return buf.toString();
  }

  static Future<Object?> _resumeString2(
    FutureOr<String> s0,
    FutureOr<String> s1,
    int dst,
    SourceSpan span,
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int pc,
  ) async {
    final a = s0 is Future<String> ? await s0 : s0;
    final b = s1 is Future<String> ? await s1 : s1;
    final out = '$a$b';
    runtime.vmCheckStringLength(out.length, span);
    regs[dst] = out;
    final next = _runSync(compiled, regs, outerSlots, runtime, pc);
    return next is Future<Object?> ? await next : next;
  }

  static Future<Object?> _resumeAssign(
    Future<Object?> pending,
    int dst,
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int pc,
  ) async {
    regs[dst] = await pending;
    final next = _runSync(compiled, regs, outerSlots, runtime, pc);
    return next is Future<Object?> ? await next : next;
  }

  static Future<Object?> _resumeAfterVoid(
    Future<void> pending,
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int pc,
  ) async {
    await pending;
    final next = _runSync(compiled, regs, outerSlots, runtime, pc);
    return next is Future<Object?> ? await next : next;
  }
}
