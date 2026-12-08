/// Bytecode Optimization Pipeline for [QudsCompiledUserFn] (`QudsFnBytecodeVm`).
///
/// 100% Pure Dart — runs automatically on compiled function bytecode and `.qbc`
/// bundles prior to execution or packaging:
/// 1. **Basic-Block Constant Folding**: folds pure arithmetic, comparison,
///    unary, and string-concatenation operations on known constants into single
///    `loadConst` instructions, and folds constant conditional jumps.
/// 2. **Peephole Optimization**: eliminates redundant self-moves (`move r, r`),
///    jump-to-next-instruction (`jump pc+4`), threads jump chains (`jump -> jump`),
///    and folds immediate `op tmp -> move dst, tmp` pairs.
/// 3. **Reachability Dead-Code Elimination (DCE)**: traces reachable basic blocks
///    from `pc = 0` and all [QudsFnExceptionHandler.handlerPc] entries, drops
///    unreachable instructions (e.g. code after `return`/`throw`/`jump`), and
///    remaps all jump targets and exception handler PC ranges accurately.
library;

import 'dart:typed_data';

import '../lexer.dart';
import 'fn_bytecode_vm.dart';

/// Telemetry summary produced by [QudsFnBytecodeOptimizer.optimizeWithStats].
class QudsBytecodeOptStats {
  const QudsBytecodeOptStats({
    required this.instructionsBefore,
    required this.instructionsAfter,
    required this.constantsFolded,
    required this.peepholesApplied,
    required this.deadInstructionsRemoved,
  });

  final int instructionsBefore;
  final int instructionsAfter;
  final int constantsFolded;
  final int peepholesApplied;
  final int deadInstructionsRemoved;

  double get reductionPercent => instructionsBefore == 0
      ? 0.0
      : ((instructionsBefore - instructionsAfter) / instructionsBefore) * 100.0;

  Map<String, Object?> toJson() => {
        'instructionsBefore': instructionsBefore,
        'instructionsAfter': instructionsAfter,
        'constantsFolded': constantsFolded,
        'peepholesApplied': peepholesApplied,
        'deadInstructionsRemoved': deadInstructionsRemoved,
        'reductionPercent': double.parse(reductionPercent.toStringAsFixed(1)),
      };
}

/// Multi-pass optimizer for [QudsCompiledUserFn].
abstract final class QudsFnBytecodeOptimizer {
  static bool _isJumpOp(int op) =>
      op == QudsFnOp.jump ||
      op == QudsFnOp.jumpBack ||
      op == QudsFnOp.jumpIfFalse ||
      op == QudsFnOp.jumpIfTrue ||
      op == QudsFnOp.jumpIfPresent;

  static bool _isUnconditionalTerminator(int op) =>
      op == QudsFnOp.ret ||
      op == QudsFnOp.retNull ||
      op == QudsFnOp.throwErr ||
      op == QudsFnOp.rethrowErr ||
      op == QudsFnOp.jump ||
      op == QudsFnOp.jumpBack ||
      op == QudsFnOp.matchTable;

  /// Optimizes [fn] and returns the optimized [QudsCompiledUserFn].
  static QudsCompiledUserFn optimize(QudsCompiledUserFn fn) =>
      optimizeWithStats(fn).$1;

  /// Optimizes [fn] and returns both the optimized function and [QudsBytecodeOptStats].
  static (QudsCompiledUserFn, QudsBytecodeOptStats) optimizeWithStats(
    QudsCompiledUserFn fn,
  ) {
    final origCount = fn.code.length >> 2;
    if (origCount == 0) {
      return (
        fn,
        const QudsBytecodeOptStats(
          instructionsBefore: 0,
          instructionsAfter: 0,
          constantsFolded: 0,
          peepholesApplied: 0,
          deadInstructionsRemoved: 0,
        ),
      );
    }

    final code = List<int>.from(fn.code);
    final constants = List<Object?>.from(fn.constants);
    final spans = List<SourceSpan>.from(fn.spans);
    var handlers = List<QudsFnExceptionHandler>.from(fn.exceptionHandlers);

    var constantsFolded = 0;
    var peepholesApplied = 0;

    // Collect all basic-block leaders (jump targets + exception handler boundaries).
    Set<int> computeLeaders(List<int> c, List<QudsFnExceptionHandler> hs) {
      final leaders = <int>{0};
      for (var pc = 0; pc < c.length; pc += 4) {
        final op = c[pc];
        if (_isJumpOp(op)) {
          leaders.add(c[pc + 2]);
          leaders.add(pc + 4);
        } else if (op == QudsFnOp.matchTable) {
          final spec = constants[c[pc + 2]] as QudsFnMatchTableSpec;
          leaders.addAll(spec.targets.values);
          if (spec.defaultPc >= 0) leaders.add(spec.defaultPc);
          leaders.add(pc + 4);
        }
      }
      for (final h in hs) {
        leaders.add(h.startPc);
        leaders.add(h.endPc);
        leaders.add(h.handlerPc);
      }
      return leaders;
    }

    int addConst(Object? v) {
      for (var i = 0; i < constants.length; i++) {
        if (identical(constants[i], v) ||
            (v is num &&
                constants[i] is num &&
                v.runtimeType == constants[i].runtimeType &&
                v == constants[i]) ||
            (v is String && constants[i] == v)) {
          return i;
        }
      }
      constants.add(v);
      return constants.length - 1;
    }

    // Pass 1: Basic-Block Constant Folding & Branch Folding
    {
      final leaders = computeLeaders(code, handlers);
      // Maps reg -> known compile-time constant value (null sentinel wrapped via Box)
      final knownConsts = <int, _ConstVal>{};
      for (var pc = 0; pc < code.length; pc += 4) {
        if (leaders.contains(pc)) {
          knownConsts.clear();
        }
        final op = code[pc];
        final dst = code[pc + 1];
        final a = code[pc + 2];
        final b = code[pc + 3];

        switch (op) {
          case QudsFnOp.loadConst:
            final v = constants[a];
            if (v == null ||
                v is bool ||
                v is int ||
                v is double ||
                v is String) {
              knownConsts[dst] = _ConstVal(v);
            } else {
              knownConsts.remove(dst);
            }

          case QudsFnOp.move:
            final src = knownConsts[a];
            if (src != null) {
              knownConsts[dst] = src;
            } else {
              knownConsts.remove(dst);
            }

          case QudsFnOp.neg:
            final src = knownConsts[a];
            if (src != null && src.value is num) {
              final folded = -(src.value as num);
              final k = addConst(folded);
              code[pc] = QudsFnOp.loadConst;
              code[pc + 2] = k;
              code[pc + 3] = 0;
              knownConsts[dst] = _ConstVal(folded);
              constantsFolded++;
            } else {
              knownConsts.remove(dst);
            }

          case QudsFnOp.not:
            final src = knownConsts[a];
            if (src != null && src.value is bool) {
              final folded = !(src.value as bool);
              final k = addConst(folded);
              code[pc] = QudsFnOp.loadConst;
              code[pc + 2] = k;
              code[pc + 3] = 0;
              knownConsts[dst] = _ConstVal(folded);
              constantsFolded++;
            } else {
              knownConsts.remove(dst);
            }

          case QudsFnOp.add:
          case QudsFnOp.sub:
          case QudsFnOp.mul:
          case QudsFnOp.div:
          case QudsFnOp.intDiv:
          case QudsFnOp.mod:
          case QudsFnOp.lt:
          case QudsFnOp.le:
          case QudsFnOp.gt:
          case QudsFnOp.ge:
          case QudsFnOp.eq:
          case QudsFnOp.ne:
            final lv = knownConsts[a];
            final rv = knownConsts[b];
            final folded = (lv != null && rv != null)
                ? _tryFoldBinary(op, lv.value, rv.value)
                : null;
            if (folded != null) {
              final k = addConst(folded.value);
              code[pc] = QudsFnOp.loadConst;
              code[pc + 2] = k;
              code[pc + 3] = 0;
              knownConsts[dst] = folded;
              constantsFolded++;
            } else {
              knownConsts.remove(dst);
            }

          case QudsFnOp.jumpIfFalse:
            final cv = knownConsts[dst];
            if (cv != null && cv.value is bool) {
              if (cv.value == false) {
                code[pc] = QudsFnOp.jump;
                code[pc + 1] = 0;
              } else {
                // Never taken -> self-move NOP (cleaned in peephole pass)
                code[pc] = QudsFnOp.move;
                code[pc + 1] = 0;
                code[pc + 2] = 0;
                code[pc + 3] = 0;
              }
              constantsFolded++;
            }

          case QudsFnOp.jumpIfTrue:
            final cv = knownConsts[dst];
            if (cv != null && cv.value is bool) {
              if (cv.value == true) {
                code[pc] = QudsFnOp.jump;
                code[pc + 1] = 0;
              } else {
                code[pc] = QudsFnOp.move;
                code[pc + 1] = 0;
                code[pc + 2] = 0;
                code[pc + 3] = 0;
              }
              constantsFolded++;
            }

          case QudsFnOp.call0:
          case QudsFnOp.call1:
          case QudsFnOp.call2:
          case QudsFnOp.callN:
          case QudsFnOp.callMember0:
          case QudsFnOp.callMember1:
          case QudsFnOp.callMemberN:
          case QudsFnOp.storeOuter:
          case QudsFnOp.storeBoxed:
          case QudsFnOp.setIndex:
          case QudsFnOp.setMember:
          case QudsFnOp.setThisField:
            // Calls / stores only invalidate dst (registers are function-local).
            knownConsts.remove(dst);

          default:
            // Any instruction writing to dst invalidates its known constant.
            if (op != QudsFnOp.jump &&
                op != QudsFnOp.jumpBack &&
                op != QudsFnOp.ret &&
                op != QudsFnOp.retNull &&
                op != QudsFnOp.throwErr &&
                op != QudsFnOp.rethrowErr &&
                op != QudsFnOp.expectBool) {
              knownConsts.remove(dst);
            }
        }
      }
    }

    // Pass 2: Jump-chain threading & Peephole elimination
    final keep = List<bool>.filled(code.length >> 2, true);
    {
      final leaders = computeLeaders(code, handlers);

      // Thread jump -> jump chains (up to 8 hops to stay cycle-safe)
      for (var pc = 0; pc < code.length; pc += 4) {
        final op = code[pc];
        if (!_isJumpOp(op)) continue;
        var target = code[pc + 2];
        var hops = 0;
        while (target >= 0 &&
            target < code.length &&
            code[target] == QudsFnOp.jump &&
            hops < 8) {
          final nextTarget = code[target + 2];
          if (nextTarget == target) break;
          target = nextTarget;
          hops++;
        }
        if (target != code[pc + 2]) {
          code[pc + 2] = target;
          peepholesApplied++;
        }
      }

      for (var idx = 0; idx < keep.length; idx++) {
        final pc = idx << 2;
        final op = code[pc];
        final dst = code[pc + 1];
        final a = code[pc + 2];

        // Redundant self-move (`move r, r`)
        if (op == QudsFnOp.move && dst == a) {
          keep[idx] = false;
          peepholesApplied++;
          continue;
        }
        // Jump to immediately next instruction (`jump pc + 4`)
        if (op == QudsFnOp.jump && a == pc + 4) {
          keep[idx] = false;
          peepholesApplied++;
          continue;
        }
        // Fuse `loadConst tmp, k; move dst, tmp` when tmp is overwritten or non-leader
        if (op == QudsFnOp.loadConst &&
            idx + 1 < keep.length &&
            !leaders.contains(pc + 4) &&
            code[pc + 4] == QudsFnOp.move &&
            code[pc + 6] == dst &&
            dst >= fn.arity) {
          // Only safe if `tmp` (`dst`) isn't read again before redefinition
          if (!_regReadBeforeWrite(code, pc + 8, dst)) {
            code[pc + 1] = code[pc + 5];
            keep[idx + 1] = false;
            peepholesApplied++;
            idx++;
          }
        }
      }
    }

    // Pass 3: Reachability Dead-Code Elimination (DCE)
    final nInst = keep.length;
    final reachable = List<bool>.filled(nInst, false);
    final worklist = <int>[];

    void markPc(int pc) {
      if (pc < 0 || pc >= code.length) return;
      final idx = pc >> 2;
      if (!reachable[idx]) {
        reachable[idx] = true;
        worklist.add(idx);
      }
    }

    markPc(0);
    for (final h in handlers) {
      markPc(h.handlerPc);
    }

    while (worklist.isNotEmpty) {
      final idx = worklist.removeLast();
      final pc = idx << 2;
      final op = code[pc];
      if (!keep[idx]) {
        if (idx + 1 < nInst) markPc(pc + 4);
        continue;
      }
      if (_isJumpOp(op)) {
        markPc(code[pc + 2]);
      } else if (op == QudsFnOp.matchTable) {
        final spec = constants[code[pc + 2]] as QudsFnMatchTableSpec;
        for (final targetPc in spec.targets.values) {
          markPc(targetPc);
        }
        if (spec.defaultPc >= 0) markPc(spec.defaultPc);
      }
      if (!_isUnconditionalTerminator(op) && idx + 1 < nInst) {
        markPc(pc + 4);
      }
    }

    var deadRemoved = 0;
    for (var i = 0; i < nInst; i++) {
      if (keep[i] && !reachable[i]) {
        keep[i] = false;
        deadRemoved++;
      }
    }

    // Compact surviving instructions and remap every PC target & handler range.
    final oldToNewPc = List<int>.filled(nInst + 1, 0);
    var newPc = 0;
    for (var i = 0; i < nInst; i++) {
      oldToNewPc[i] = newPc;
      if (keep[i]) newPc += 4;
    }
    oldToNewPc[nInst] = newPc;

    int remapPc(int oldPc) {
      final idx = (oldPc >> 2).clamp(0, nInst);
      return oldToNewPc[idx];
    }

    for (var i = 0; i < constants.length; i++) {
      final c = constants[i];
      if (c is QudsFnMatchTableSpec) {
        final remapped = <Object?, int>{
          for (final entry in c.targets.entries)
            entry.key: remapPc(entry.value),
        };
        constants[i] = QudsFnMatchTableSpec(
          remapped,
          c.defaultPc >= 0 ? remapPc(c.defaultPc) : -1,
        );
      }
    }

    final outCode = Int32List(newPc);
    final outSpans = <SourceSpan>[];
    var w = 0;
    for (var i = 0; i < nInst; i++) {
      if (!keep[i]) continue;
      final oldPc = i << 2;
      final op = code[oldPc];
      outCode[w] = op;
      outCode[w + 1] = code[oldPc + 1];
      outCode[w + 2] =
          _isJumpOp(op) ? remapPc(code[oldPc + 2]) : code[oldPc + 2];
      outCode[w + 3] = code[oldPc + 3];
      outSpans.add(spans[i]);
      w += 4;
    }

    final outHandlers = <QudsFnExceptionHandler>[];
    for (final h in handlers) {
      final ns = remapPc(h.startPc);
      final ne = remapPc(h.endPc);
      if (ns >= ne) continue; // Entire guarded region was dead
      outHandlers.add(QudsFnExceptionHandler(
        startPc: ns,
        endPc: ne,
        handlerPc: remapPc(h.handlerPc),
        errReg: h.errReg,
        traceReg: h.traceReg,
        typeName: h.typeName,
        isFinally: h.isFinally,
      ));
    }

    final optimized = QudsCompiledUserFn(
      name: fn.name,
      code: outCode,
      constants: List.unmodifiable(constants),
      spans: List.unmodifiable(outSpans),
      numRegs: fn.numRegs,
      arity: fn.arity,
      outerNames: fn.outerNames,
      mutatedOuters: fn.mutatedOuters,
      exceptionHandlers: List.unmodifiable(outHandlers),
    );
    final stats = QudsBytecodeOptStats(
      instructionsBefore: origCount,
      instructionsAfter: outCode.length >> 2,
      constantsFolded: constantsFolded,
      peepholesApplied: peepholesApplied,
      deadInstructionsRemoved: deadRemoved,
    );
    return (optimized, stats);
  }

  /// Conservative scan to verify [reg] is not read in the remainder of the
  /// straight-line block starting at [startPc] before being overwritten.
  static bool _regReadBeforeWrite(List<int> code, int startPc, int reg) {
    for (var pc = startPc; pc < code.length; pc += 4) {
      final op = code[pc];
      final dst = code[pc + 1];
      final a = code[pc + 2];
      final b = code[pc + 3];
      if (_isJumpOp(op) ||
          op == QudsFnOp.call0 ||
          op == QudsFnOp.call1 ||
          op == QudsFnOp.call2 ||
          op == QudsFnOp.callN ||
          op == QudsFnOp.callMember0 ||
          op == QudsFnOp.callMember1 ||
          op == QudsFnOp.callMemberN ||
          op == QudsFnOp.makeList ||
          op == QudsFnOp.makeSet ||
          op == QudsFnOp.makeMap ||
          op == QudsFnOp.makeMapConstKeys ||
          op == QudsFnOp.makeString3 ||
          op == QudsFnOp.makeStringN ||
          op == QudsFnOp.makeClosure) {
        return true; // Conservative across calls/variadic register spans/branches
      }
      if (op == QudsFnOp.ret ||
          op == QudsFnOp.throwErr ||
          op == QudsFnOp.rethrowErr ||
          op == QudsFnOp.storeOuter ||
          op == QudsFnOp.storeBoxed ||
          op == QudsFnOp.setThisField ||
          op == QudsFnOp.setIndex ||
          op == QudsFnOp.setMember ||
          op == QudsFnOp.expectBool) {
        if (op == QudsFnOp.setThisField) {
          if (dst == reg) return true;
          continue;
        }
        if (dst == reg || a == reg || b == reg) return true;
        if (op == QudsFnOp.ret ||
            op == QudsFnOp.throwErr ||
            op == QudsFnOp.rethrowErr) {
          return false;
        }
        continue;
      }
      if (op == QudsFnOp.retNull) return false;
      if (op == QudsFnOp.loadConst ||
          op == QudsFnOp.getThisField ||
          op == QudsFnOp.loadThis) {
        if (dst == reg) return false;
        continue;
      }
      if (a == reg || b == reg) return true;
      if (dst == reg) return false;
    }
    return false;
  }

  static _ConstVal? _tryFoldBinary(int op, Object? l, Object? r) {
    if (l is num && r is num) {
      switch (op) {
        case QudsFnOp.add:
          return _ConstVal(l + r);
        case QudsFnOp.sub:
          return _ConstVal(l - r);
        case QudsFnOp.mul:
          return _ConstVal(l * r);
        case QudsFnOp.div:
          if (r == 0) return null;
          return _ConstVal(l / r);
        case QudsFnOp.intDiv:
          if (l is int && r is int && r != 0) return _ConstVal(l ~/ r);
          return null;
        case QudsFnOp.mod:
          if (r == 0) return null;
          return _ConstVal(l % r);
        case QudsFnOp.lt:
          return _ConstVal(l < r);
        case QudsFnOp.le:
          return _ConstVal(l <= r);
        case QudsFnOp.gt:
          return _ConstVal(l > r);
        case QudsFnOp.ge:
          return _ConstVal(l >= r);
        case QudsFnOp.eq:
          return _ConstVal(l == r);
        case QudsFnOp.ne:
          return _ConstVal(l != r);
      }
    }
    if (op == QudsFnOp.add && l is String && r is String) {
      return _ConstVal(l + r);
    }
    if (op == QudsFnOp.eq &&
        (l == null || l is bool || l is String) &&
        (r == null || r is bool || r is String)) {
      return _ConstVal(l == r);
    }
    if (op == QudsFnOp.ne &&
        (l == null || l is bool || l is String) &&
        (r == null || r is bool || r is String)) {
      return _ConstVal(l != r);
    }
    return null;
  }
}

class _ConstVal {
  const _ConstVal(this.value);
  final Object? value;
}
