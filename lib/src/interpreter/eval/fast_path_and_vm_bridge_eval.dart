part of '../evaluator.dart';

mixin _FastPathAndVmBridgeEvalMixin on _QudsEvaluatorBase {
  /// True only when an extension operator could intercept an operation that
  /// Tier-1 Register Bytecode VM executes directly (primitive arithmetic/logic
  /// or `List` indexing).
  bool get hasTier1BlockingExtensionOperators {
    if (_extensionOperators.isEmpty) return false;
    if (hasPrimitiveExtensionOperators) return true;
    if (_extensionOperators.containsKey('String')) return true;
    final listOps = _extensionOperators['List'];
    if (listOps != null &&
        (listOps.containsKey('[]') || listOps.containsKey('[]='))) {
      return true;
    }
    return false;
  }

// -------------------------------------------------------------------------
  // Sound FutureOr<Object?> synchronous fast-path (zero Future allocations
  // when synchronous; exact-once async continuation on first Future or yield)
  // -------------------------------------------------------------------------

  FutureOr<Object?> _execBlockFast(
    List<Statement> statements,
    QudsEnvironment env, {
    bool returnLastExpression = false,
    bool hoistDeclarations = false,
  }) {
    for (final s in statements) {
      if (s is DeferStatement) {
        return executeBlock(
          statements,
          env,
          returnLastExpression: returnLastExpression,
          hoistDeclarations: hoistDeclarations,
        );
      }
    }
    if (hoistDeclarations) {
      _hoistFunctions(statements, env);
    }
    Object? lastValue;
    for (var i = 0; i < statements.length; i++) {
      final stmt = statements[i];
      if (_tickNeedsYield(stmt.span)) {
        onStepProgress?.call(_steps, stmt.span);
        return _execBlockAsyncTail(
          statements,
          i,
          env,
          returnLastExpression: returnLastExpression,
          hoistDeclarations: hoistDeclarations,
          lastValue: lastValue,
          yieldFirst: true,
        );
      }
      final res =
          _execStatementFast(stmt, env, alreadyHoisted: hoistDeclarations);
      if (res is Future<Object?>) {
        return _execBlockAsyncAfterStmt(
          res,
          stmt,
          statements,
          i,
          env,
          returnLastExpression: returnLastExpression,
          hoistDeclarations: hoistDeclarations,
          lastValue: lastValue,
        );
      }
      if (returnLastExpression && stmt is ExpressionStatement) {
        lastValue = res;
      }
    }
    return lastValue;
  }

  FutureOr<Object?> _execStatementFast(
    Statement stmt,
    QudsEnvironment env, {
    bool alreadyHoisted = false,
  }) {
    switch (stmt) {
      case FunctionDeclaration():
        if (_hasRuntimeDecorators(stmt.annotations)) {
          return _execStatement(stmt, env, alreadyHoisted: alreadyHoisted);
        }
        if (!alreadyHoisted) _registerFunctionDeclaration(stmt, env);
        return null;
      case AnnotationDeclaration():
        _declaredAnnotations.add(stmt.name);
        return null;
      case SectionDeclaration():
      case AliasDeclaration():
      case PartDirective():
        return null;
      case UnitDeclaration():
        _registerUnit(stmt, env);
        return null;
      case BijectionDeclaration():
        _registerBijection(stmt, env);
        return null;
      case FlagsDeclaration():
        _registerFlags(stmt, env);
        return null;
      case LiteralUnionDeclaration():
        _registerLiteralUnion(stmt, env);
        return null;
      case ExpressionStatement(:final expression):
        return _evalExprFast(expression, env);
      case Binding():
        if (stmt.value is DotShorthand ||
            (stmt.type != null && _units.isNotEmpty) ||
            stmt.mode == BindingMode.computed ||
            _computedCells.isNotEmpty ||
            _watchers.isNotEmpty) {
          return _execBinding(stmt, env);
        }
        if (stmt.operator == '=') {
          if (stmt.open) {
            env.bind(
              stmt.name,
              stmt.mode,
              null,
              stmt.span,
              declaredType: stmt.type,
              open: true,
              allowMutation: allowMutation,
            );
            return null;
          }
          final val = _evalExprFast(stmt.value, env);
          if (val is Future<Object?>) {
            return val.then((v) {
              env.bind(
                stmt.name,
                stmt.mode,
                v,
                stmt.span,
                declaredType: stmt.type,
                open: false,
                allowMutation: allowMutation,
              );
              return null;
            });
          }
          env.bind(
            stmt.name,
            stmt.mode,
            val,
            stmt.span,
            declaredType: stmt.type,
            open: false,
            allowMutation: allowMutation,
          );
          return null;
        }
        if (stmt.operator == '??=') return _execBinding(stmt, env);
        final current = env.get(stmt.name, stmt.span);
        final rhs = _evalExprFast(stmt.value, env);
        final baseOp = stmt.operator.substring(0, stmt.operator.length - 1);
        if (rhs is Future<Object?>) {
          return rhs.then((r) async {
            final updated = await _applyBinaryOp(current, baseOp, r, stmt.span);
            env.assignExisting(stmt.name, updated, stmt.span,
                allowMutation: allowMutation);
            return null;
          });
        }
        final updated = _applyBinaryFast(current, baseOp, rhs, stmt.span);
        if (updated is Future<Object?>) {
          return updated.then((u) {
            env.assignExisting(stmt.name, u, stmt.span,
                allowMutation: allowMutation);
            return null;
          });
        }
        env.assignExisting(stmt.name, updated, stmt.span,
            allowMutation: allowMutation);
        return null;
      case ReturnStatement(:final value):
        if (value == null) throw const ReturnSignal(null);
        final res = _evalExprFast(value, env);
        if (res is Future<Object?>) {
          return res.then((v) => throw ReturnSignal(v));
        }
        throw ReturnSignal(res);
      case BreakStatement(:final label, :final value):
        if (value == null) {
          throw BreakSignal(label: label, value: null, hasValue: false);
        }
        final res = _evalExprFast(value, env);
        if (res is Future<Object?>) {
          return res.then(
              (v) => throw BreakSignal(label: label, value: v, hasValue: true));
        }
        throw BreakSignal(label: label, value: res, hasValue: true);
      case ContinueStatement(:final label):
        throw ContinueSignal(label: label);
      case ThrowStatement(:final value):
        if (!allowExceptions) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            'Throwing exceptions is disabled by the active execution policy.',
            stmt.span,
            stackFrames: stackFrames,
          );
        }
        final res = _evalExprFast(value, env);
        if (res is Future<Object?>) {
          return res
              .then((v) => throw QudsThrownValue(v, stmt.span, stackFrames));
        }
        throw QudsThrownValue(res, stmt.span, stackFrames);
      case IfStatement(:final condition, :final thenBody, :final elseBody):
        final cond = _evalExprFast(condition, env);
        if (cond is Future<Object?>) {
          return cond.then((c) {
            if (_expectBool(c, condition.span)) {
              return _execBlockFast(thenBody, env.child(),
                  hoistDeclarations: true);
            } else if (elseBody.isNotEmpty) {
              return _execBlockFast(elseBody, env.child(),
                  hoistDeclarations: true);
            }
            return null;
          });
        }
        if (_expectBool(cond, condition.span)) {
          return _execBlockFast(thenBody, env.child(), hoistDeclarations: true);
        } else if (elseBody.isNotEmpty) {
          return _execBlockFast(elseBody, env.child(), hoistDeclarations: true);
        }
        return null;
      case WhenStatement(:final condition, :final body):
        final cond = _evalExprFast(condition, env);
        if (cond is Future<Object?>) {
          return cond.then((c) => _expectBool(c, condition.span)
              ? _execBlockFast(body, env.child(), hoistDeclarations: true)
              : null);
        }
        if (_expectBool(cond, condition.span)) {
          return _execBlockFast(body, env.child(), hoistDeclarations: true);
        }
        return null;
      case GuardStatement(:final condition, :final elseBody):
        final cond = _evalExprFast(condition, env);
        if (cond is Future<Object?>) {
          return cond.then((c) => !_expectBool(c, condition.span)
              ? _execBlockFast(elseBody, env.child(), hoistDeclarations: true)
              : null);
        }
        if (!_expectBool(cond, condition.span)) {
          return _execBlockFast(elseBody, env.child(), hoistDeclarations: true);
        }
        return null;
      case WhileStatement():
        return _execWhileFast(stmt, env);
      case ForStatement():
        return _execForFast(stmt, env);
      case IndexAssignment(:final target, :final operator, :final value):
        if (operator != '=') {
          return _execIndexAssignment(target, operator, value, env, stmt.span);
        }
        final container = _evalExprFast(target.object, env);
        if (container is Future<Object?>) {
          return container.then((c) async {
            final idx = await _evalExprFast(target.index, env);
            final rhs = await _evalExprFast(value, env);
            _assignIndexSync(c, idx, rhs, stmt.span);
            return null;
          });
        }
        final idx = _evalExprFast(target.index, env);
        if (idx is Future<Object?>) {
          return idx.then((i) async {
            final rhs = await _evalExprFast(value, env);
            _assignIndexSync(container, i, rhs, stmt.span);
            return null;
          });
        }
        final rhs = _evalExprFast(value, env);
        if (rhs is Future<Object?>) {
          return rhs.then((v) {
            _assignIndexSync(container, idx, v, stmt.span);
            return null;
          });
        }
        if (container is List || container is Map) {
          _assignIndexSync(container, idx, rhs, stmt.span);
          return null;
        }
        return _execStatement(stmt, env, alreadyHoisted: alreadyHoisted);
      default:
        return _execStatement(stmt, env, alreadyHoisted: alreadyHoisted);
    }
  }

  FutureOr<Object?> _execWhileFast(WhileStatement stmt, QudsEnvironment env) {
    final meta = _whileMetaCache[stmt] ??= _analyzeWhileLoop(stmt);

    // 1. Automatic Tier-1 Unboxed Register-VM Loop Promotion!
    // Promotes pure-compute numeric / list-building loops inside general
    // functions (e.g. scripts calling quds:math / quds:viz / quds:web).
    if (enableTier1Loops &&
        !meta.usesLoopContext &&
        !meta.hasNonLocalJump &&
        !meta.hasClosuresOrLocalFns &&
        stmt.elseBody.isEmpty &&
        maxLoopIterations == null &&
        maxHeapBytes == null &&
        allowMutation &&
        onBeforeStatement == null &&
        (onBeforeCall == null || onBeforeCallRequiresCapabilityOnly) &&
        !hasTier1BlockingExtensionOperators &&
        meta.outerRefs.isNotEmpty) {
      if (_tryRunWhileTier1(stmt, meta, env)) {
        return null;
      }
    }

    // 2. Zero-allocation loop scope elision / single reusable child scope.
    var canElideScope = !meta.usesLoopContext &&
        !meta.hasExplicitLocalBindings &&
        !meta.hasClosuresOrLocalFns;
    if (canElideScope && meta.implicitBindings.isNotEmpty) {
      for (final name in meta.implicitBindings) {
        final slot = env.resolveSlot(name);
        if (slot == null || !slot.mutable) {
          canElideScope = false;
          break;
        }
      }
    }
    final canReuseScope = !canElideScope && !meta.hasClosuresOrLocalFns;
    final reusableEnv = canReuseScope ? env.child() : null;

    var index = 0;
    while (true) {
      if (_tickNeedsYield(stmt.span)) {
        onStepProgress?.call(_steps, stmt.span);
        return _execWhileAsyncTail(stmt, env, index, yieldFirst: true);
      }
      if (maxLoopIterations != null && index >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      final cond = _evalExprFast(stmt.condition, env);
      if (cond is Future<Object?>) {
        return _execWhileAsyncAfterCond(stmt, env, index, cond);
      }
      if (!_expectBool(cond, stmt.condition.span)) break;

      final QudsEnvironment iterEnv;
      if (canElideScope) {
        iterEnv = env;
      } else if (reusableEnv != null) {
        reusableEnv.clearLocalSlots();
        if (meta.usesLoopContext) {
          reusableEnv.define(
            r'$',
            QudsLoopContext(
              index: index,
              count: -1,
              first: index == 0,
              last: false,
            ),
          );
        }
        iterEnv = reusableEnv;
      } else {
        iterEnv = env.child();
        if (meta.usesLoopContext) {
          iterEnv.define(
            r'$',
            QudsLoopContext(
              index: index,
              count: -1,
              first: index == 0,
              last: false,
            ),
          );
        }
      }
      try {
        final bodyRes = _execBlockFast(
          stmt.body,
          iterEnv,
          hoistDeclarations: meta.hasClosuresOrLocalFns,
        );
        if (bodyRes is Future<Object?>) {
          return _execWhileAsyncAfterBody(stmt, env, index, bodyRes);
        }
      } on ContinueSignal catch (sig) {
        if (sig.label != null) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null) rethrow;
        return sig.value;
      }
      index++;
    }
    if (stmt.elseBody.isNotEmpty) {
      return _execBlockFast(stmt.elseBody, env.child(),
          hoistDeclarations: true);
    }
    return null;
  }

  bool _tryRunWhileTier1(
    WhileStatement stmt,
    _WhileLoopMeta meta,
    QudsEnvironment env,
  ) {
    final scalarNames = <String>[];
    final scalarTypes = <String>[];
    final scalarValues = <Object?>[];
    final emptyListNames = <String>[];
    final emptyListRefs = <List<Object?>>[];
    final mutatedScalarNames = <String>[];
    final typeKeyBuf = StringBuffer();

    for (final name in meta.outerRefs) {
      final slot = env.resolveSlot(name);
      if (slot == null) {
        // Loop-local immutable variable created inside the loop body (not outer).
        if (meta.implicitBindings.contains(name)) continue;
        return false;
      }
      if (!slot.initialized) return false;
      final val = slot.value;
      final isAssigned = meta.assignedNames.contains(name);
      if (isAssigned && !slot.mutable) return false;

      if (val is int) {
        scalarNames.add(name);
        scalarTypes.add('int');
        scalarValues.add(val);
        if (isAssigned) mutatedScalarNames.add(name);
        typeKeyBuf
          ..write(name)
          ..write(':i|');
      } else if (val is double) {
        scalarNames.add(name);
        scalarTypes.add('double');
        scalarValues.add(val);
        if (isAssigned) mutatedScalarNames.add(name);
        typeKeyBuf
          ..write(name)
          ..write(':f|');
      } else if (val is bool) {
        scalarNames.add(name);
        scalarTypes.add('bool');
        scalarValues.add(val);
        if (isAssigned) mutatedScalarNames.add(name);
        typeKeyBuf
          ..write(name)
          ..write(':b|');
      } else if (val is List<Object?> &&
          val.isEmpty &&
          !isAssigned &&
          meta.listAddTargets.contains(name)) {
        emptyListNames.add(name);
        emptyListRefs.add(val);
        typeKeyBuf
          ..write(name)
          ..write(':el|');
      } else {
        return false;
      }
    }

    final typeKey = typeKeyBuf.toString();
    QudsCompiledLoopKernel? kernel;
    if (meta.compiledKernels.containsKey(typeKey)) {
      kernel = meta.compiledKernels[typeKey];
    } else {
      kernel = QudsBytecodeCompiler.tryCompileWhileLoop(
        stmt,
        scalarParamNames: scalarNames,
        scalarParamTypes: scalarTypes,
        emptyListNames: emptyListNames,
        mutatedScalarNames: mutatedScalarNames,
        file: stmt.span.file,
      );
      meta.compiledKernels[typeKey] = kernel;
    }
    if (kernel == null) return false;

    final remainingSteps = maxSteps != null ? (maxSteps! - _steps) : null;
    final res = QudsBytecodeVm.invokeFunction(
      kernel.program,
      kernel.fnIndex,
      scalarValues,
      maxSteps: remainingSteps,
      maxCallDepth: maxCallDepth,
      maxCollectionLength: maxCollectionLength,
      timeout: timeout,
      onPrint: (line) => onPrint(line, stmt.span),
    );
    if (!res.succeeded) {
      final err = res.error;
      if (err is QudsPolicyViolationException) throw err;
      if (err is QudsRuntimeException) throw err;
      throw QudsRuntimeException('$err', stmt.span);
    }

    final out = res.value;
    if (out is! List) return false;
    var outIdx = 0;
    for (var i = 0; i < emptyListRefs.length; i++) {
      final produced = out[outIdx++];
      final target = emptyListRefs[i];
      if (target is QudsTypedFloatList &&
          produced is QudsTypedFloatList &&
          target.adoptUnboxedFrom(produced)) {
        _checkCollectionSize(target.length, stmt.span);
      } else if (produced is Iterable) {
        target.addAll(produced);
        _checkCollectionSize(target.length, stmt.span);
      }
    }
    for (var i = 0; i < mutatedScalarNames.length; i++) {
      env.assignExisting(
        mutatedScalarNames[i],
        out[outIdx++],
        stmt.span,
        allowMutation: allowMutation,
      );
    }
    return true;
  }

  /// True when a `for i in a..b:` body has no `$` loop context usage, no
  /// closures/local functions/classes that could capture the per-iteration slot,
  /// and no local variable declarations (only outer assignments/calls/control).
  bool _isSimpleForRangeBody(ForStatement stmt) {
    final cached = _forSimpleRangeCache[stmt];
    if (cached != null) return cached;
    var ok = true;
    void walkExpr(Expression e) {
      if (!ok) return;
      switch (e) {
        case Identifier(:final name):
          if (name == r'$') ok = false;
        case Lambda() ||
              CaptureExpression() ||
              DoExpression() ||
              AwaitExpression():
          ok = false;
        case BinaryExpression(:final left, :final right):
          walkExpr(left);
          walkExpr(right);
        case UnaryExpression(:final operand):
          walkExpr(operand);
        case MemberAccess(:final object):
          walkExpr(object);
        case IndexExpression(:final object, :final index):
          walkExpr(object);
          walkExpr(index);
        case CallExpression(:final callee, :final arguments):
          walkExpr(callee);
          for (final a in arguments) {
            walkExpr(a.value);
          }
        case IfExpression(:final condition, :final thenValue, :final elseValue):
          walkExpr(condition);
          walkExpr(thenValue);
          walkExpr(elseValue);
        case Literal() || ThisExpression() || DurationLiteral():
          break;
        default:
          ok = false;
      }
    }

    void walkStmt(Statement s) {
      if (!ok) return;
      switch (s) {
        case ExpressionStatement(:final expression):
          walkExpr(expression);
        case Binding(:final operator, :final value, :final mode, :final open):
          if (mode != BindingMode.inferred || open) {
            ok = false;
            return;
          }
          if (operator != '=' &&
              operator != '+=' &&
              operator != '-=' &&
              operator != '*=' &&
              operator != '/=') {
            ok = false;
            return;
          }
          walkExpr(value);
        case MemberAssignment(:final object, :final value):
          walkExpr(object);
          walkExpr(value);
        case IndexAssignment(:final target, :final value):
          walkExpr(target);
          walkExpr(value);
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          walkExpr(condition);
          for (final t in thenBody) {
            walkStmt(t);
          }
          for (final e in elseBody) {
            walkStmt(e);
          }
        case ReturnStatement(:final value):
          if (value != null) walkExpr(value);
        case BreakStatement() || ContinueStatement():
          break;
        default:
          ok = false;
      }
    }

    for (final s in stmt.body) {
      walkStmt(s);
    }
    // Also ensure every Binding inside body targets an existing outer binding
    // at runtime (verified via `iterEnv` having only `stmt.name`, and checked
    // below before reusing the single slot).
    _forSimpleRangeCache[stmt] = ok;
    return ok;
  }

  Future<Object?> _execForRangeAsyncTail(
    ForStatement stmt,
    QudsEnvironment env,
    QudsEnvironment iterEnv,
    QudsSlot iterSlot,
    int cur,
    int end,
    bool inclusive,
    int step,
    int iterCount, {
    required bool yieldFirst,
    Future<Object?>? pendingBody,
  }) async {
    if (pendingBody != null) {
      try {
        await pendingBody;
      } on ContinueSignal catch (sig) {
        if (sig.label != null) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null) rethrow;
        return sig.value;
      }
      cur += step;
      iterCount++;
    }
    var first = yieldFirst;
    while (step > 0
        ? (inclusive ? cur <= end : cur < end)
        : (inclusive ? cur >= end : cur > end)) {
      if (first) {
        first = false;
        await Future<void>.delayed(Duration.zero);
      } else {
        final t = _tick(stmt.span);
        if (t != null) await t;
      }
      if (maxLoopIterations != null && iterCount >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      iterSlot.value = cur;
      try {
        final r = _execBlockFast(stmt.body, iterEnv, hoistDeclarations: false);
        if (r is Future<Object?>) await r;
      } on ContinueSignal catch (sig) {
        if (sig.label != null) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null) rethrow;
        return sig.value;
      }
      cur += step;
      iterCount++;
    }
    return null;
  }

  FutureOr<Object?> _execForFast(ForStatement stmt, QudsEnvironment env) {
    final iterVal = _evalExprFast(stmt.iterable, env);
    if (iterVal is Future<Object?>) {
      return iterVal.then((v) async {
        final stepVal =
            stmt.step != null ? await _evalExprFast(stmt.step!, env) : null;
        final material = _materializeForIterable(v, stepVal, stmt);
        return _execForAsyncTail(stmt, env, material, 0, yieldFirst: false);
      });
    }
    Object? stepVal;
    if (stmt.step != null) {
      final sv = _evalExprFast(stmt.step!, env);
      if (sv is Future<Object?>) {
        return sv.then((s) {
          final material = _materializeForIterable(iterVal, s, stmt);
          return _execForAsyncTail(stmt, env, material, 0, yieldFirst: false);
        });
      }
      stepVal = sv;
    }

    // Zero-allocation fast path for integer range loops `for i in a..b:`:
    // avoids materializing a List and avoids allocating a child QudsEnvironment
    // + QudsLoopContext on every iteration.
    if (iterVal is QudsRange &&
        stmt.index == null &&
        stmt.elseBody.isEmpty &&
        _isSimpleForRangeBody(stmt)) {
      final stepInt = stmt.step != null
          ? _expectInt(stepVal, stmt.step!.span)
          : iterVal.step;
      if (stepInt == 0) {
        throw QudsRuntimeException(
          'For-loop step cannot be 0.',
          stmt.step?.span ?? stmt.iterable.span,
        );
      }
      // Verify no body binding would create a fresh local in iterEnv (only
      // assignments to already-existing outer mutable vars).
      var allOuterMut = true;
      for (final s in stmt.body) {
        if (s is Binding) {
          final outer = env.resolveSlot(s.name);
          if (outer == null || !outer.mutable) {
            allOuterMut = false;
            break;
          }
        }
      }
      if (allOuterMut) {
        final end = iterVal.end;
        final inclusive = iterVal.inclusive;
        var cur = iterVal.start;
        final iterEnv = env.child();
        final iterSlot = QudsSlot(name: stmt.name, value: cur, mutable: false);
        iterEnv.attachSlot(stmt.name, iterSlot);
        var iterCount = 0;
        while (stepInt > 0
            ? (inclusive ? cur <= end : cur < end)
            : (inclusive ? cur >= end : cur > end)) {
          if (_tickNeedsYield(stmt.span)) {
            onStepProgress?.call(_steps, stmt.span);
            return _execForRangeAsyncTail(
              stmt,
              env,
              iterEnv,
              iterSlot,
              cur,
              end,
              inclusive,
              stepInt,
              iterCount,
              yieldFirst: true,
            );
          }
          if (maxLoopIterations != null && iterCount >= maxLoopIterations!) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.loopLimit,
              'Loop exceeded maximum iteration limit ($maxLoopIterations).',
              stmt.span,
              stackFrames: stackFrames,
            );
          }
          iterSlot.value = cur;
          try {
            final r =
                _execBlockFast(stmt.body, iterEnv, hoistDeclarations: false);
            if (r is Future<Object?>) {
              return _execForRangeAsyncTail(
                stmt,
                env,
                iterEnv,
                iterSlot,
                cur,
                end,
                inclusive,
                stepInt,
                iterCount,
                yieldFirst: false,
                pendingBody: r,
              );
            }
          } on ContinueSignal catch (sig) {
            if (sig.label != null) rethrow;
          } on BreakSignal catch (sig) {
            if (sig.label != null) rethrow;
            return sig.value;
          }
          cur += stepInt;
          iterCount++;
        }
        return null;
      }
    }

    final material = _materializeForIterable(iterVal, stepVal, stmt);
    for (var i = 0; i < material.length; i++) {
      if (_tickNeedsYield(stmt.span)) {
        onStepProgress?.call(_steps, stmt.span);
        return _execForAsyncTail(stmt, env, material, i, yieldFirst: true);
      }
      if (maxLoopIterations != null && i >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      final iterEnv = _buildForIterEnv(stmt, env, material, i);
      try {
        final r = _execBlockFast(stmt.body, iterEnv, hoistDeclarations: true);
        if (r is Future<Object?>) {
          return _execForAsyncAfterBody(stmt, env, material, i, r);
        }
      } on ContinueSignal catch (sig) {
        if (sig.label != null) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null) rethrow;
        return sig.value;
      }
    }
    if (stmt.elseBody.isNotEmpty) {
      return _execBlockFast(stmt.elseBody, env.child(),
          hoistDeclarations: true);
    }
    return null;
  }

  FutureOr<Object?> _evalExprFast(Expression expr, QudsEnvironment env) {
    switch (expr) {
      case Literal(:final value):
        return value;
      case DurationLiteral(:final microseconds):
        if (_units.isNotEmpty) return _evalExpr(expr, env);
        return Duration(microseconds: microseconds);
      case UnitLiteral():
      case RadixLiteral():
      case DecimalLiteral():
        return _evalExpr(expr, env);
      case RegexLiteral(:final pattern, :final flags):
        try {
          return QudsRegexValue(analyzeRegexLiteral(pattern, flags));
        } on FormatException catch (e) {
          throw QudsRuntimeException(
              'Invalid regex literal: ${e.message}', expr.span);
        }
      case WalrusExpression(:final name, :final value):
        final raw = _evalExprFast(value, env);
        Object? apply(Object? v) {
          final existing = env.resolveSlot(name);
          if (existing != null) {
            if (!existing.mutable) {
              throw QudsRuntimeException(
                'Cannot assign immutable binding `$name` with `:=`.',
                expr.span,
                code: 'E202',
              );
            }
            existing.value = v;
          } else {
            env.define(name, v, mutable: true);
          }
          return v;
        }
        if (raw is Future<Object?>) return raw.then(apply);
        return apply(raw);
      case Identifier(:final name):
        if (name == 'missing') return QudsMissing.instance;
        final slot = env.resolveSlot(name);
        if (slot != null) return slot.value;
        final self = env.resolveSlot('this')?.value;
        if (self is QudsInstance && _hasInstanceMember(self, name)) {
          return _evalMemberRead(self, name, false, expr.span);
        }
        if (self != null && self is! QudsInstance) {
          if (_lookupExtensionProperty(self, name) != null ||
              _lookupExtension(self, name) != null ||
              _lookupBuiltinMember(self, name, expr.span) != _noMember) {
            return _evalMemberRead(self, name, false, expr.span);
          }
        }
        final staticClass = _enclosingStaticClass(env);
        if (staticClass != null && _hasStaticMember(staticClass, name)) {
          return _evalMemberRead(staticClass, name, false, expr.span);
        }
        return env.get(name, expr.span);
      case ThisExpression():
        return env.get('this', expr.span);
      case UnaryExpression(:final operator, :final operand):
        final v = _evalExprFast(operand, env);
        if (v is Future<Object?>) {
          return v.then((val) => _applyUnaryOp(operator, val, expr.span));
        }
        return _applyUnaryOp(operator, v, expr.span);
      case BinaryExpression(:final left, :final operator, :final right):
        if (operator == '&&' || operator == 'and') {
          final l = _evalExprFast(left, env);
          if (l is Future<Object?>) {
            return l.then((lv) async => _expectBool(lv, left.span)
                ? _expectBool(await _evalExprFast(right, env), right.span)
                : false);
          }
          if (!_expectBool(l, left.span)) return false;
          final r = _evalExprFast(right, env);
          if (r is Future<Object?>) {
            return r.then((rv) => _expectBool(rv, right.span));
          }
          return _expectBool(r, right.span);
        }
        if (operator == '||' || operator == 'or') {
          final l = _evalExprFast(left, env);
          if (l is Future<Object?>) {
            return l.then((lv) async => _expectBool(lv, left.span)
                ? true
                : _expectBool(await _evalExprFast(right, env), right.span));
          }
          if (_expectBool(l, left.span)) return true;
          final r = _evalExprFast(right, env);
          if (r is Future<Object?>) {
            return r.then((rv) => _expectBool(rv, right.span));
          }
          return _expectBool(r, right.span);
        }
        if (operator == '??') {
          final l = _evalExprFast(left, env);
          if (l is Future<Object?>) {
            return l.then((lv) => (lv != null && lv is! QudsMissing)
                ? lv
                : _evalExprFast(right, env));
          }
          if (l != null && l is! QudsMissing) return l;
          return _evalExprFast(right, env);
        }
        if (_units.isNotEmpty &&
            (left is DurationLiteral ||
                left is UnitLiteral ||
                right is DurationLiteral ||
                right is UnitLiteral)) {
          return _evalExpr(expr, env);
        }
        final l = _evalExprFast(left, env);
        if (l is Future<Object?>) {
          return l.then((lv) async {
            final rv = await _evalExprFast(right, env);
            return _applyBinaryFast(lv, operator, rv, expr.span);
          });
        }
        final r = _evalExprFast(right, env);
        if (r is Future<Object?>) {
          return r.then((rv) => _applyBinaryFast(l, operator, rv, expr.span));
        }
        return _applyBinaryFast(l, operator, r, expr.span);
      case IfExpression(:final condition, :final thenValue, :final elseValue):
        final cond = _evalExprFast(condition, env);
        if (cond is Future<Object?>) {
          return cond.then((c) => _expectBool(c, condition.span)
              ? _evalExprFast(thenValue, env)
              : _evalExprFast(elseValue, env));
        }
        return _expectBool(cond, condition.span)
            ? _evalExprFast(thenValue, env)
            : _evalExprFast(elseValue, env);
      case RangeExpression(:final start, :final end, :final inclusive):
        final s = _evalExprFast(start, env);
        if (s is Future<Object?>) {
          return s.then((sv) async {
            final ev = await _evalExprFast(end, env);
            return QudsRange(
                _expectInt(sv, start.span), _expectInt(ev, end.span),
                inclusive: inclusive);
          });
        }
        final e = _evalExprFast(end, env);
        if (e is Future<Object?>) {
          return e.then((ev) => QudsRange(
              _expectInt(s, start.span), _expectInt(ev, end.span),
              inclusive: inclusive));
        }
        return QudsRange(_expectInt(s, start.span), _expectInt(e, end.span),
            inclusive: inclusive);
      case IndexExpression(:final object, :final index, :final nullAware):
        final container = _evalExprFast(object, env);
        if (container is Future<Object?>) {
          return container.then((c) async {
            if (nullAware && c == null) return null;
            final i = await _evalExprFast(index, env);
            return _evalIndexReadFast(c, i, expr.span);
          });
        }
        if (nullAware && container == null) return null;
        final idx = _evalExprFast(index, env);
        if (idx is Future<Object?>) {
          return idx.then((i) => _evalIndexReadFast(container, i, expr.span));
        }
        return _evalIndexReadFast(container, idx, expr.span);
      case MemberAccess(:final object, :final name, :final nullAware):
        final recv = _evalExprFast(object, env);
        if (recv is Future<Object?>) {
          return recv
              .then((r) => _evalMemberReadFast(r, name, nullAware, expr.span));
        }
        if (recv is QudsInstance) {
          final ic = _memberFieldIc[expr];
          if (ic != null && identical(ic, recv.qudsClass)) {
            return recv.fields[name];
          }
          if (!recv.qudsClass.hasAnyFieldHooks &&
              !recv.qudsClass.hasAnyMethodDecorators &&
              recv.fields.containsKey(name)) {
            _memberFieldIc[expr] = recv.qudsClass;
            return recv.fields[name];
          }
        }
        return _evalMemberReadFast(recv, name, nullAware, expr.span);
      case ListExpression(:final elements, :final nullAware):
        if (elements.isEmpty) return QudsTypedFloatList.empty();
        if (nullAware.any((e) => e)) return _evalExpr(expr, env);
        final out = <Object?>[];
        for (var i = 0; i < elements.length; i++) {
          final el = elements[i];
          if (el is SpreadElement ||
              el is NullAwareElement ||
              el is CollectionIf ||
              el is CollectionFor) {
            return _evalListTailAsync(out, elements, i, env, expr.span);
          }
          final v = _evalExprFast(el, env);
          if (v is Future<Object?>) {
            return v.then((val) {
              out.add(val);
              _checkCollectionSize(out.length, expr.span);
              return _evalListTailAsync(out, elements, i + 1, env, expr.span);
            });
          }
          out.add(v);
        }
        _checkCollectionSize(out.length, expr.span);
        return out;
      case MapExpression(:final keys, :final values):
        for (final keyExpr in keys) {
          if (keyExpr is MapComprehension || keyExpr is SpreadElement) {
            return _evalExpr(expr, env);
          }
        }
        final out = <Object?, Object?>{};
        for (var i = 0; i < keys.length; i++) {
          final k = _evalExprFast(keys[i], env);
          if (k is Future<Object?>) {
            return _evalMapTailAsync(
                out, keys, values, i, k, null, env, expr.span);
          }
          final v = _evalExprFast(values[i], env);
          if (v is Future<Object?>) {
            return _evalMapTailAsync(
                out, keys, values, i, k, v, env, expr.span);
          }
          out[k] = v;
        }
        _checkCollectionSize(out.length, expr.span);
        return out;
      case SetExpression(:final elements, :final nullAware):
        if (nullAware.any((e) => e)) return _evalExpr(expr, env);
        final out = <Object?>{};
        for (var i = 0; i < elements.length; i++) {
          final el = elements[i];
          if (el is SpreadElement ||
              el is NullAwareElement ||
              el is CollectionIf ||
              el is CollectionFor) {
            return _evalExpr(expr, env);
          }
          final v = _evalExprFast(el, env);
          if (v is Future<Object?>) {
            return _evalExpr(expr, env);
          }
          out.add(v);
        }
        _checkCollectionSize(out.length, expr.span);
        return out;
      case InterpolatedString(:final parts):
        final buf = StringBuffer();
        for (var i = 0; i < parts.length; i++) {
          final v = _evalExprFast(parts[i], env);
          if (v is Future<Object?>) {
            return v.then((val) async {
              final f = formatValueForOutput(val, expr.span);
              buf.write(f is Future<String> ? await f : f);
              _checkStringLength(buf.length, expr.span);
              for (var j = i + 1; j < parts.length; j++) {
                final fj = formatValueForOutput(
                    await _evalExprFast(parts[j], env), expr.span);
                buf.write(fj is Future<String> ? await fj : fj);
                _checkStringLength(buf.length, expr.span);
              }
              return buf.toString();
            });
          }
          final f = formatValueForOutput(v, expr.span);
          if (f is Future<String>) {
            return f.then((str) async {
              buf.write(str);
              _checkStringLength(buf.length, expr.span);
              for (var j = i + 1; j < parts.length; j++) {
                final fj = formatValueForOutput(
                    await _evalExprFast(parts[j], env), expr.span);
                buf.write(fj is Future<String> ? await fj : fj);
                _checkStringLength(buf.length, expr.span);
              }
              return buf.toString();
            });
          }
          buf.write(f);
          _checkStringLength(buf.length, expr.span);
        }
        return buf.toString();
      case TypeApplication(:final callee):
        return _evalExprFast(callee, env);
      case TypeTestExpression(:final operand, :final operator, :final type):
        final v = _evalExprFast(operand, env);
        if (v is Future<Object?>) {
          return v.then((val) =>
              _applyTypeTestSync(val, operator, type, expr.span, env: env));
        }
        return _applyTypeTestSync(v, operator, type, expr.span, env: env);
      case ConversionExpression(:final operand, :final type, :final safe):
        final v = _evalExprFast(operand, env);
        if (v is Future<Object?>) {
          return v.then(
              (val) => _applyConversion(val, type, safe, expr.span, env: env));
        }
        return _applyConversion(v, type, safe, expr.span, env: env);
      case CallExpression(:final callee, :final arguments):
        return _evalCallFast(callee, arguments, env, expr.span);
      default:
        return _evalExpr(expr, env);
    }
  }

  FutureOr<Object?> _evalIndexReadFast(
      Object? container, Object? idx, SourceSpan span) {
    if (_extensionOperators.isNotEmpty) {
      final overload = _resolveOperatorOverload(container, '[]', [idx]);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          return _invokeExtension(fn, container, [idx], const {}, span);
        }
        return _invokeUserFunctionFast(
            fn.bind(container as QudsInstance), [idx], const {}, span);
      }
    }
    if (container is List && idx is int) {
      final realIdx = idx < 0 ? container.length + idx : idx;
      if (realIdx < 0 || realIdx >= container.length) {
        throw QudsRuntimeException(
          'Index $idx out of bounds for List of length ${container.length}.',
          span,
          code: 'R302',
        );
      }
      return container[realIdx];
    }
    if (container is Map) return container[idx];
    if (container is QudsTypedBuffer && idx is int) {
      return container.getAt(idx, span);
    }
    if (container is String && idx is int) {
      final realIdx = idx < 0 ? container.length + idx : idx;
      if (realIdx < 0 || realIdx >= container.length) {
        throw QudsRuntimeException(
          'Index $idx out of bounds for String of length ${container.length}.',
          span,
          code: 'R302',
        );
      }
      return container[realIdx];
    }
    return _evalIndexRead(container, idx, span);
  }

  FutureOr<Object?> _applyBinaryFast(
    Object? left,
    String op,
    Object? right,
    SourceSpan span,
  ) {
    if (left is QudsTypedBuffer || right is QudsTypedBuffer) {
      return QudsTypedBuffer.applyBinaryOp(left, op, right, span);
    }
    if (left is QudsUnitValue || right is QudsUnitValue) {
      return _applyBinaryOp(left, op, right, span);
    }
    if (left is List &&
        right is num &&
        const {'<', '<=', '>', '>=', '==', '!='}.contains(op)) {
      return _applyBinaryOp(left, op, right, span);
    }
    if (left is QudsInstance ||
        (_extensionOperators.isNotEmpty &&
            ((left is! num && left is! bool) ||
                hasPrimitiveExtensionOperators))) {
      final overload = _resolveOperatorOverload(left, op, [right]);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          return _invokeExtension(fn, left, [right], const {}, span);
        }
        return _invokeUserFunctionFast(
            fn.bind(left as QudsInstance), [right], const {}, span);
      }
    }
    switch (op) {
      case '==':
        return qudsEquals(left, right);
      case '!=':
        return !qudsEquals(left, right);
      case '+':
        if (left is num && right is num) return left + right;
        if (left is BigInt && right is BigInt) return left + right;
        if (left is String) {
          if (right is String) {
            final out = left + right;
            _checkStringLength(out.length, span);
            return out;
          }
          final rhs = formatValueForOutput(right, span);
          if (rhs is Future<String>) {
            return rhs.then((s) {
              final out = left + s;
              _checkStringLength(out.length, span);
              return out;
            });
          }
          final out = left + rhs;
          _checkStringLength(out.length, span);
          return out;
        }
        return _applyBinaryOp(left, op, right, span);
      case '-':
        if (left is num && right is num) return left - right;
        if (left is BigInt && right is BigInt) return left - right;
        return _applyBinaryOp(left, op, right, span);
      case '*':
        if (left is num && right is num) return left * right;
        if (left is BigInt && right is BigInt) return left * right;
        return _applyBinaryOp(left, op, right, span);
      case '/':
        if (left is num && right is num) return left / right;
        if (left is BigInt && right is BigInt) return left / right;
        return _applyBinaryOp(left, op, right, span);
      case '~/':
        if (left is num && right is num) {
          if (right == 0) {
            throw QudsRuntimeException('Integer division by zero.', span);
          }
          return left ~/ right;
        }
        if (left is BigInt && right is BigInt) {
          if (right == BigInt.zero) {
            throw QudsRuntimeException('Integer division by zero.', span);
          }
          return left ~/ right;
        }
        return _applyBinaryOp(left, op, right, span);
      case '%':
        if (left is num && right is num) {
          if (right == 0) {
            throw QudsRuntimeException('Remainder by zero.', span);
          }
          return left % right;
        }
        if (left is BigInt && right is BigInt) {
          if (right == BigInt.zero) {
            throw QudsRuntimeException('Remainder by zero.', span);
          }
          return left % right;
        }
        return _applyBinaryOp(left, op, right, span);
      case '**':
        if (left is int && right is int) {
          if (right >= 0) {
            var res = 1;
            var b = left;
            var e = right;
            while (e > 0) {
              if ((e & 1) == 1) res *= b;
              e >>= 1;
              if (e > 0) b *= b;
            }
            return res;
          }
          return math.pow(left, right).toDouble();
        }
        if (left is num && right is num) {
          return math.pow(left, right).toDouble();
        }
        if (left is BigInt && right is int) {
          if (right < 0) {
            throw QudsRuntimeException(
                'BigInt exponent cannot be negative.', span);
          }
          return left.pow(right);
        }
        return _applyBinaryOp(left, op, right, span);
      case '<':
        if (left is num && right is num) return left < right;
        if (left is BigInt && right is BigInt) return left < right;
        return _compare(left, right, span) < 0;
      case '<=':
        if (left is num && right is num) return left <= right;
        if (left is BigInt && right is BigInt) return left <= right;
        return _compare(left, right, span) <= 0;
      case '>':
        if (left is num && right is num) return left > right;
        if (left is BigInt && right is BigInt) return left > right;
        return _compare(left, right, span) > 0;
      case '>=':
        if (left is num && right is num) return left >= right;
        if (left is BigInt && right is BigInt) return left >= right;
        return _compare(left, right, span) >= 0;
      case '&':
        if (left is int && right is int) return left & right;
        if (left is BigInt && right is BigInt) return left & right;
        return _applyBinaryOp(left, op, right, span);
      case '|':
        if (left is int && right is int) return left | right;
        if (left is BigInt && right is BigInt) return left | right;
        return _applyBinaryOp(left, op, right, span);
      case '^':
        if (left is int && right is int) return left ^ right;
        if (left is BigInt && right is BigInt) return left ^ right;
        return _applyBinaryOp(left, op, right, span);
      case '<<':
        if (left is int && right is int) return left << right;
        if (left is BigInt && right is int) return left << right;
        return _applyBinaryOp(left, op, right, span);
      case '>>':
        if (left is int && right is int) return left >> right;
        if (left is BigInt && right is int) return left >> right;
        return _applyBinaryOp(left, op, right, span);
      default:
        return _applyBinaryOp(left, op, right, span);
    }
  }

  FutureOr<Object?> _evalMemberReadFast(
    Object? receiver,
    String name,
    bool nullAware,
    SourceSpan span,
  ) {
    if (receiver == null) {
      if (nullAware) return null;
      throw QudsRuntimeException('Cannot access `.$name` on `null`.', span,
          code: 'R301');
    }
    if (receiver is QudsCallable && name == 'name') {
      return receiver.name;
    }
    if (receiver is QudsCallable && name == 'call') {
      return receiver;
    }
    if (receiver is QudsInstance) {
      if (receiver.qudsClass.hasAnyFieldHooks ||
          receiver.qudsClass.hasAnyMethodDecorators) {
        return _evalMemberRead(receiver, name, nullAware, span);
      }
      if (receiver.fields.containsKey(name)) return receiver.fields[name];
      final prop = receiver.qudsClass.lookupProperty(name);
      if (prop == null && _findFieldDecl(receiver.qudsClass, name) == null) {
        final method = receiver.qudsClass.lookupMethod(name);
        if (method != null) return method.bind(receiver);
      }
      return _evalMemberRead(receiver, name, nullAware, span);
    }
    if (receiver is QudsNamespace) return receiver.getMember(name, span);
    if (receiver is QudsCallableNamespace) {
      return receiver.getMember(name, span);
    }
    if (receiver is QudsTypedBuffer) {
      return receiver.resolveMember(name, span);
    }
    if (receiver is QudsMemberObject) {
      return receiver.resolveMember(name, span);
    }
    if (receiver is QudsLoopContext) return receiver.getMember(name, span);
    if (receiver is List) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'first' => receiver.first,
        'last' => receiver.last,
        _ => _evalMemberRead(receiver, name, nullAware, span),
      };
    }
    if (receiver is String) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        _ => _evalMemberRead(receiver, name, nullAware, span),
      };
    }
    if (receiver is Map) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        _ => _evalMemberRead(receiver, name, nullAware, span),
      };
    }
    if (receiver is num) {
      return switch (name) {
        'abs' => receiver.abs(),
        'isNaN' => receiver.isNaN,
        'isFinite' => receiver.isFinite,
        'isInfinite' => receiver.isInfinite,
        'isNegative' => receiver.isNegative,
        'sign' => receiver.sign,
        'floor' => receiver.floor(),
        'ceil' => receiver.ceil(),
        'round' => receiver.round(),
        'truncate' => receiver.truncate(),
        'toDouble' => receiver.toDouble(),
        'toInt' => receiver.toInt(),
        _ => _evalMemberRead(receiver, name, nullAware, span),
      };
    }
    if (receiver is BigInt) {
      return switch (name) {
        'sign' => receiver.sign,
        'isNegative' => receiver.isNegative,
        'isEven' => receiver.isEven,
        'isOdd' => receiver.isOdd,
        'bitLength' => receiver.bitLength,
        'toDouble' => receiver.toDouble(),
        'toInt' => receiver.toInt(),
        _ => _evalMemberRead(receiver, name, nullAware, span),
      };
    }
    return _evalMemberRead(receiver, name, nullAware, span);
  }

  FutureOr<Object?> _evalCallFast(
    Expression calleeExpr,
    List<Argument> arguments,
    QudsEnvironment env,
    SourceSpan span,
  ) {
    if (onBeforeCall != null && !onBeforeCallRequiresCapabilityOnly) {
      return _evalCall(calleeExpr, arguments, env, span);
    }

    if (calleeExpr is MemberAccess) {
      final recv = _evalExprFast(calleeExpr.object, env);
      if (recv is Future<Object?>) {
        return recv.then((r) =>
            _evalMemberCallWithRecvFast(r, calleeExpr, arguments, env, span));
      }
      return _evalMemberCallWithRecvFast(
          recv, calleeExpr, arguments, env, span);
    }

    final callee = _evalExprFast(calleeExpr, env);
    if (callee is Future<Object?>) {
      return callee
          .then((c) => _evalArgsAndInvokeFast(c, arguments, env, span));
    }
    return _evalArgsAndInvokeFast(callee, arguments, env, span);
  }

  FutureOr<Object?> _evalMemberCallWithRecvFast(
    Object? recv,
    MemberAccess calleeExpr,
    List<Argument> arguments,
    QudsEnvironment env,
    SourceSpan span,
  ) {
    if (recv == null && calleeExpr.nullAware) return null;

    if (recv is QudsClass) {
      final namedCtor = recv.constructors[calleeExpr.name];
      if (namedCtor != null) {
        return _evalArgsThen(
          arguments,
          env,
          (pos, named) =>
              _instantiateClass(recv, pos, named, span, ctor: namedCtor),
        );
      }
      final staticMethod = recv.staticMethods[calleeExpr.name];
      if (staticMethod != null) {
        return _evalArgsAndInvokeFast(staticMethod, arguments, env, span);
      }
    }

    if (recv is QudsInstance) {
      final cls = recv.qudsClass;
      final cached = _memberMethodIc[calleeExpr];
      if (cached != null && identical(cached.$1, cls)) {
        final method = cached.$2;
        if (_callDepth >= maxCallDepth) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.callDepth,
            'Maximum call depth ($maxCallDepth) exceeded.',
            span,
            stackFrames: stackFrames,
          );
        }
        return _evalArgsThen(
          arguments,
          env,
          (pos, named) => _invokeUserFunctionFast(
            method,
            pos,
            named,
            span,
            receiverOverride: recv,
          ),
        );
      }
      if (!cls.hasAnyFieldHooks &&
          !cls.hasAnyMethodDecorators &&
          !recv.fields.containsKey(calleeExpr.name) &&
          cls.lookupProperty(calleeExpr.name) == null) {
        final method = cls.lookupMethod(calleeExpr.name);
        if (method != null && !method.isAsync && method.generator.isEmpty) {
          _memberMethodIc[calleeExpr] = (cls, method);
          if (_callDepth >= maxCallDepth) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.callDepth,
              'Maximum call depth ($maxCallDepth) exceeded.',
              span,
              stackFrames: stackFrames,
            );
          }
          return _evalArgsThen(
            arguments,
            env,
            (pos, named) => _invokeUserFunctionFast(
              method,
              pos,
              named,
              span,
              receiverOverride: recv,
            ),
          );
        }
      }
    }

    if (recv is QudsNamespace || recv is QudsCallableNamespace) {
      final member = recv is QudsNamespace
          ? recv.getMember(calleeExpr.name, calleeExpr.span)
          : (recv as QudsCallableNamespace)
              .getMember(calleeExpr.name, calleeExpr.span);
      return _evalArgsAndInvokeFast(member, arguments, env, span);
    }

    if (arguments.every((a) => a.name == null && a.value is! SpreadElement)) {
      if (recv is num) {
        if (arguments.isEmpty) {
          switch (calleeExpr.name) {
            case 'abs':
              return recv.abs();
            case 'truncateToDouble':
              return recv.truncateToDouble();
            case 'floorToDouble':
              return recv.floorToDouble();
            case 'ceilToDouble':
              return recv.ceilToDouble();
            case 'roundToDouble':
              return recv.roundToDouble();
            case 'truncate':
              return recv.truncate();
            case 'floor':
              return recv.floor();
            case 'ceil':
              return recv.ceil();
            case 'round':
              return recv.round();
            case 'toDouble':
              return recv.toDouble();
            case 'toInt':
              return recv.toInt();
          }
        }
        if (calleeExpr.name == 'toStringAsFixed' && arguments.length == 1) {
          return _evalArgsThen(
            arguments,
            env,
            (pos, _) => recv
                .toStringAsFixed(_expectInt(pos[0], arguments[0].value.span)),
          );
        }
      }

      if (recv is BigInt) {
        if (arguments.isEmpty) {
          switch (calleeExpr.name) {
            case 'abs':
              return recv.abs();
            case 'toDouble':
              return recv.toDouble();
            case 'toInt':
              return recv.toInt();
          }
        }
        if (calleeExpr.name == 'gcd' && arguments.length == 1) {
          return _evalArgsThen(
              arguments, env, (pos, _) => recv.gcd(pos[0] as BigInt));
        }
        if (calleeExpr.name == 'pow' && arguments.length == 1) {
          return _evalArgsThen(
            arguments,
            env,
            (pos, _) => recv.pow(_expectInt(pos[0], arguments[0].value.span)),
          );
        }
      }

      if (recv is QudsResult) {
        if (calleeExpr.name == 'unwrap' && arguments.isEmpty) {
          return recv.unwrap();
        }
        if (calleeExpr.name == 'unwrapOr' &&
            arguments.length == 1 &&
            arguments[0].name == null &&
            arguments[0].value is! SpreadElement) {
          final fb = _evalExprFast(arguments[0].value, env);
          if (fb is Future<Object?>) {
            return fb.then((v) => recv.unwrapOr(v));
          }
          return recv.unwrapOr(fb);
        }
      }

      if (recv is List) {
        if (calleeExpr.name == 'add' &&
            arguments.length == 1 &&
            arguments[0].name == null &&
            arguments[0].value is! SpreadElement) {
          final v = _evalExprFast(arguments[0].value, env);
          if (v is Future<Object?>) {
            return v.then((val) {
              recv.add(_coerceForList(recv, val));
              _checkCollectionSize(recv.length, span);
              return null;
            });
          }
          recv.add(_coerceForList(recv, v));
          _checkCollectionSize(recv.length, span);
          return null;
        }
        if (calleeExpr.name == 'removeAt' && arguments.length == 1) {
          return _evalArgsThen(
            arguments,
            env,
            (pos, _) =>
                recv.removeAt(_expectInt(pos[0], arguments[0].value.span)),
          );
        }
        if (calleeExpr.name == 'contains' && arguments.length == 1) {
          return _evalArgsThen(
            arguments,
            env,
            (pos, _) => recv.any((e) => qudsEquals(e, pos[0])),
          );
        }
      }

      if (recv is String) {
        if (arguments.isEmpty) {
          switch (calleeExpr.name) {
            case 'trim':
              return recv.trim();
            case 'toLowerCase':
              return recv.toLowerCase();
            case 'toUpperCase':
              return recv.toUpperCase();
          }
        }
        if (arguments.length == 1) {
          switch (calleeExpr.name) {
            case 'split':
              return _evalArgsThen(arguments, env, (pos, _) {
                final pat = pos[0];
                return recv.split(pat is core.Pattern ? pat : '$pat');
              });
            case 'startsWith':
              return _evalArgsThen(arguments, env, (pos, _) {
                final pat = pos[0];
                return recv.startsWith(pat is core.Pattern ? pat : '$pat');
              });
            case 'endsWith':
              return _evalArgsThen(
                  arguments, env, (pos, _) => recv.endsWith('${pos[0]}'));
            case 'contains':
              return _evalArgsThen(arguments, env, (pos, _) {
                final pat = pos[0];
                return recv.contains(pat is core.Pattern ? pat : '$pat');
              });
            case 'indexOf':
              return _evalArgsThen(arguments, env, (pos, _) {
                final pat = pos[0];
                return recv.indexOf(pat is core.Pattern ? pat : '$pat');
              });
            case 'substring':
              return _evalArgsThen(
                arguments,
                env,
                (pos, _) =>
                    recv.substring(_expectInt(pos[0], arguments[0].value.span)),
              );
          }
        }
        if (calleeExpr.name == 'substring' && arguments.length == 2) {
          return _evalArgsThen(
            arguments,
            env,
            (pos, _) => recv.substring(
              _expectInt(pos[0], arguments[0].value.span),
              _expectInt(pos[1], arguments[1].value.span),
            ),
          );
        }
      }
    }

    final member =
        _evalMemberReadFast(recv, calleeExpr.name, false, calleeExpr.span);
    if (member is Future<Object?>) {
      return member
          .then((m) => _evalArgsAndInvokeFast(m, arguments, env, span));
    }
    return _evalArgsAndInvokeFast(member, arguments, env, span);
  }

  FutureOr<Object?> _evalArgsAndInvokeFast(
    Object? callee,
    List<Argument> arguments,
    QudsEnvironment env,
    SourceSpan span,
  ) =>
      _evalArgsThen(
        arguments,
        env,
        (pos, named) => _invokeCallableFast(callee, pos, named, span),
      );

  FutureOr<Object?> _invokeCallableFast(
    Object? callee,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) {
    if (_callDepth >= maxCallDepth) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.callDepth,
        'Maximum call depth ($maxCallDepth) exceeded.',
        span,
        stackFrames: stackFrames,
      );
    }
    if (callee is QudsNativeFunction) {
      final needsHook = onBeforeCall != null &&
          (!onBeforeCallRequiresCapabilityOnly ||
              callee.requiredCapability != null);
      if (!needsHook) {
        return vmInvokeSyncNative(callee, positional, span, named: named);
      }
      return invokeCallable(callee, positional, named, span);
    }
    if (callee is QudsUserFunction &&
        !callee.isAsync &&
        callee.generator.isEmpty &&
        (callee.receiver == null ||
            (!callee.receiver!.qudsClass.hasAnyFieldHooks &&
                !callee.receiver!.qudsClass.hasAnyMethodDecorators))) {
      return _invokeUserFunctionFast(callee, positional, named, span);
    }
    if (callee is QudsOverloadSet) {
      final selected = _selectOverload(callee, positional, named, span);
      if (!selected.isAsync && selected.generator.isEmpty) {
        return _invokeUserFunctionFast(selected, positional, named, span);
      }
    }
    if (callee is QudsClass &&
        callee.classFactory == null &&
        !callee.hasAnyFieldHooks &&
        callee.constructors[''] == null &&
        callee.declaration.requirements.isEmpty) {
      return _instantiateClassFast(callee, positional, named, span);
    }
    return invokeCallable(callee, positional, named, span);
  }

  /// Executes a [QudsNativeFunction] synchronously with zero Future allocation
  /// when the callback returns a non-Future value (and safely propagates
  /// Futures when the callback is async).
  FutureOr<Object?> vmInvokeSyncNative(
    QudsNativeFunction callee,
    List<Object?> positional,
    SourceSpan span, {
    Map<String, Object?> named = const <String, Object?>{},
  }) {
    if (_callDepth >= maxCallDepth) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.callDepth,
        'Maximum call depth ($maxCallDepth) exceeded.',
        span,
        stackFrames: stackFrames,
      );
    }
    if (callee.requiredCapability != null) {
      checkCapabilitySync?.call(callee.name, callee.requiredCapability!, span);
    }
    final prevSpan = _activeNativeSpan;
    _activeNativeSpan = span;
    final ctx = callee.usesContext
        ? QudsCallContext(
            span: span,
            functionName: callee.name,
            emitOutput: _emitOutputBound,
            emitPrint: _emitPrintBound,
            invokeCallable: _invokeCallableBound,
            interactiveInputs: interactiveInputs,
          )
        : _pureCallContext;
    _callDepth++;
    var isAsyncResult = false;
    try {
      final result = callee.callback(positional, named, ctx);
      if (result is Future<Object?>) {
        isAsyncResult = true;
        return result.whenComplete(() {
          _callDepth--;
          _activeNativeSpan = prevSpan;
        });
      }
      return result;
    } on QudsRuntimeException {
      rethrow;
    } on QudsThrownValue {
      rethrow;
    } catch (err) {
      throw QudsThrownValue(err, span, stackFrames);
    } finally {
      if (!isAsyncResult) {
        _callDepth--;
        _activeNativeSpan = prevSpan;
      }
    }
  }

  FutureOr<Object?> _invokeUserFunctionFast(
    QudsUserFunction fn,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span, {
    QudsInstance? receiverOverride,
  }) {
    final receiver = receiverOverride ?? fn.receiver;
    if (fn.memoizeMaxSize != null ||
        fn.isContextManager ||
        fn.requires.isNotEmpty ||
        fn.ensures.isNotEmpty) {
      final target = receiverOverride != null && fn.receiver == null
          ? fn.bind(receiverOverride)
          : fn;
      return _invokeUserFunction(target, positional, named, span);
    }
    // General-purpose Indexed-Local Register Bytecode fast path (functions + plain class methods)!
    final canBytecodeReceiver = receiver == null ||
        (!receiver.qudsClass.hasAnyFieldHooks &&
            !receiver.qudsClass.hasAnyMethodDecorators &&
            receiver.qudsClass.superclass == null &&
            receiver.qudsClass.mixins.isEmpty &&
            receiver.qudsClass.properties.isEmpty);
    if (enableTier1Loops &&
        allowMutation &&
        onBeforeStatement == null &&
        (onBeforeCall == null || onBeforeCallRequiresCapabilityOnly) &&
        profiler == null &&
        maxLoopIterations == null &&
        named.isEmpty &&
        canBytecodeReceiver &&
        (fn.body != null || fn.expressionBody != null) &&
        positional.length == fn.parameters.length) {
      final compiled = QudsFnBytecodeCompiler.getOrCompile(
        fn,
        receiverClass: receiver?.qudsClass,
      );
      if (compiled != null) {
        _callDepth++;
        try {
          final res = QudsFnBytecodeVm.execute(
            compiled,
            fn,
            positional,
            this as QudsEvaluator,
            span,
            receiver: receiver,
          );
          if (res is Future<Object?>) {
            return res.whenComplete(() => _callDepth--);
          }
          _callDepth--;
          return res;
        } catch (_) {
          _callDepth--;
          rethrow;
        }
      }
    }

    final callEnv = fn.closure.child(isFunctionBoundary: true);
    if (receiver != null) {
      callEnv.define('this', receiver);
      if (receiver.qudsClass.superclass != null) {
        callEnv.define(
          'super',
          QudsSuperProxy(receiver, receiver.qudsClass.superclass!),
        );
      }
      _exposeInstanceFields(receiver, callEnv);
    }

    // Bind parameters; fall back seamlessly to async helper only if a default value is async.
    var posIdx = 0;
    Set<String>? usedNamed;
    final hasNamed = named.isNotEmpty;
    for (var i = 0; i < fn.parameters.length; i++) {
      final param = fn.parameters[i];
      if (param.variadic) {
        final rest = posIdx < positional.length
            ? positional.sublist(posIdx)
            : <Object?>[];
        posIdx = positional.length;
        callEnv.define(param.name, rest, mutable: param.mutable);
        continue;
      }
      if (hasNamed && named.containsKey(param.name)) {
        (usedNamed ??= <String>{}).add(param.name);
        final val = named[param.name];
        callEnv.define(
          param.name,
          param.type.startsWith('Optional') &&
                  val is! QudsOptional &&
                  val is! QudsMissing
              ? QudsOptional.present(val)
              : val,
          mutable: param.mutable,
          declaredType: param.type,
        );
      } else if (!param.isNamed && posIdx < positional.length) {
        final val = positional[posIdx++];
        callEnv.define(
          param.name,
          param.type.startsWith('Optional') &&
                  val is! QudsOptional &&
                  val is! QudsMissing
              ? QudsOptional.present(val)
              : val,
          mutable: param.mutable,
          declaredType: param.type,
        );
      } else if (param.kind == ParameterKind.optionalNamed &&
          posIdx < positional.length) {
        callEnv.define(param.name, positional[posIdx++],
            mutable: param.mutable, declaredType: param.type);
      } else if (param.defaultValue != null) {
        final defVal = _evalExprFast(param.defaultValue!, callEnv);
        if (defVal is Future<Object?>) {
          final bound =
              receiverOverride != null ? fn.bind(receiverOverride) : fn;
          return _invokeUserFunction(bound, positional, named, span);
        }
        callEnv.define(param.name, defVal,
            mutable: param.mutable, declaredType: param.type);
      } else if (param.type.startsWith('Optional')) {
        callEnv.define(param.name, const QudsOptional.missing(),
            mutable: param.mutable, declaredType: param.type);
      } else {
        throw QudsRuntimeException(
          'Missing required argument `${param.name}`.',
          span,
          code: 'E500',
        );
      }
    }
    if (posIdx < positional.length) {
      throw QudsRuntimeException(
        'Too many positional arguments: expected at most $posIdx, got ${positional.length}.',
        span,
        code: 'E500',
      );
    }
    if (hasNamed) {
      for (final key in named.keys) {
        if (usedNamed == null || !usedNamed.contains(key)) {
          throw QudsRuntimeException(
            'Unknown named argument `$key`.',
            span,
            code: 'E500',
          );
        }
      }
    }

    _callDepth++;
    try {
      FutureOr<Object?> res;
      var returnsDirectValue = fn.expressionBody != null;
      if (fn.expressionBody != null) {
        res = _evalExprFast(fn.expressionBody!, callEnv);
      } else if (fn.body != null) {
        final body = fn.body!;
        if (_canUseTailReturnFastPath(body)) {
          // Execute prefix statements and evaluate the final `return expr`
          // directly without throwing/catching a ReturnSignal exception.
          final lastIdx = body.length - 1;
          var syncDone = true;
          Future<Object?>? pendingPrefix;
          for (var i = 0; i < lastIdx; i++) {
            final stmt = body[i];
            if (_tickNeedsYield(stmt.span)) {
              onStepProgress?.call(_steps, stmt.span);
              pendingPrefix = _execBlockAsyncTail(
                body,
                i,
                callEnv,
                returnLastExpression: false,
                hoistDeclarations: false,
                lastValue: null,
                yieldFirst: true,
              );
              syncDone = false;
              break;
            }
            final sr = _execStatementFast(stmt, callEnv, alreadyHoisted: true);
            if (sr is Future<Object?>) {
              pendingPrefix = _execBlockAsyncAfterStmt(
                sr,
                stmt,
                body,
                i,
                callEnv,
                returnLastExpression: false,
                hoistDeclarations: false,
                lastValue: null,
              );
              syncDone = false;
              break;
            }
          }
          if (syncDone) {
            final tailRet = body[lastIdx] as ReturnStatement;
            returnsDirectValue = true;
            res = tailRet.value == null
                ? null
                : _evalExprFast(tailRet.value!, callEnv);
          } else {
            res = pendingPrefix;
          }
        } else {
          res = _execBlockFast(body, callEnv, hoistDeclarations: true);
        }
      } else {
        _callDepth--;
        throw QudsRuntimeException(
          'External function `${fn.name}` cannot be executed in the interpreter without a host binding.',
          span,
        );
      }
      if (res is Future<Object?>) {
        return _finishUserFnAsync(
          res,
          fn,
          callEnv,
          receiver: receiver,
          returnsDirectValue: returnsDirectValue,
        );
      }
      _callDepth--;
      if (receiver != null) {
        _syncInstanceFieldsBack(receiver, callEnv);
      }
      return returnsDirectValue ? res : null;
    } on ReturnSignal catch (ret) {
      _callDepth--;
      if (receiver != null) {
        _syncInstanceFieldsBack(receiver, callEnv);
      }
      return ret.value;
    } on PropagateErrorSignal catch (prop) {
      _callDepth--;
      if (receiver != null) {
        _syncInstanceFieldsBack(receiver, callEnv);
      }
      return prop.errorResult;
    } catch (_) {
      _callDepth--;
      if (receiver != null) {
        _syncInstanceFieldsBack(receiver, callEnv);
      }
      rethrow;
    }
  }

  FutureOr<QudsInstance> _instantiateClassFast(
    QudsClass klass,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) {
    final allFields = _collectAllInstanceFields(klass);
    final fields = <String, Object?>{};
    for (final f in allFields) {
      if (f.isEvent) {
        fields[f.name] = QudsEventChannel(f.name);
      } else if (f.initializer != null) {
        final v = _evalExprFast(f.initializer!, klass.definingEnv);
        if (v is Future<Object?>) {
          return _instantiateClass(klass, positional, named, span);
        }
        fields[f.name] = v;
      } else if (!f.requiredField && f.lazyBody == null) {
        fields[f.name] = null;
      }
    }
    final instance = QudsInstance(klass, fields);
    vmRecordAllocation(64 + fields.length * 16, span);
    var posIdx = 0;
    for (final f in allFields) {
      if (f.isStatic || f.isEvent || f.lazyBody != null || f.isConst) continue;
      if (named.containsKey(f.name)) {
        instance.fields[f.name] = named[f.name];
      } else if (posIdx < positional.length &&
          (f.requiredField || f.initializer == null || named.isEmpty)) {
        instance.fields[f.name] = positional[posIdx++];
      } else if (f.requiredField && !instance.fields.containsKey(f.name)) {
        throw QudsRuntimeException(
          'Missing required field `${f.name}` for `${klass.name}`.',
          span,
          code: 'E500',
        );
      }
    }
    return instance;
  }

// -------------------------------------------------------------------------
  // Universal Register VM Runtime Bridge
  // -------------------------------------------------------------------------

  /// Starts budget accounting for a Universal Register VM execution.
  void vmBeginRun({bool resetBudget = true}) {
    if (resetBudget) {
      _steps = 0;
      _nextCheckStep = yieldEveryNSteps > 0 ? yieldEveryNSteps : 4096;
      _lastYieldUs = 0;
      _stopped = false;
      _stopwatch = Stopwatch()..start();
    }
  }

  /// Stops budget stopwatch at the end of a Universal Register VM execution.
  void vmEndRun({bool resetBudget = true}) {
    if (resetBudget) {
      _stopwatch?.stop();
    }
  }

  /// Advances step counter and yields cooperatively when required.
  Future<void>? vmTick(SourceSpan span) => _tick(span);

  /// Batched back-edge step accounting for [QudsFnBytecodeVm], preserving
  /// stop, maxSteps, timeout, and cooperative yield guarantees (yielding
  /// cooperatively at most once per 4 ms so UI stays silky-smooth at 60-120 fps
  /// without paying OS timer sleep latency on sub-millisecond loops).
  bool vmAddStepsNeedsYield(int delta, SourceSpan span) {
    if (_stopped) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.stopped,
        'Execution stopped by host controller.',
        span,
        stackFrames: stackFrames,
      );
    }
    final nextSteps = _steps + delta;
    _steps = nextSteps;
    if (maxSteps != null && nextSteps > maxSteps!) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.stepLimit,
        'Execution exceeded maximum step limit ($maxSteps steps).',
        span,
        stackFrames: stackFrames,
      );
    }
    if (nextSteps < _nextCheckStep) return false;
    final stride = yieldEveryNSteps > 0 ? yieldEveryNSteps : 4096;
    _nextCheckStep = nextSteps + stride;
    final sw = _stopwatch;
    if (sw != null) {
      final elapsedUs = sw.elapsedMicroseconds;
      if (timeout != null && elapsedUs > timeout!.inMicroseconds) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.timeout,
          'Execution timed out after ${timeout!.inMilliseconds}ms.',
          span,
          stackFrames: stackFrames,
        );
      }
      if (yieldEveryNSteps > 0 && elapsedUs - _lastYieldUs >= 4000) {
        _lastYieldUs = elapsedUs;
        return true;
      }
    }
    return false;
  }

  /// Synchronously assigns `container[idx] = val` with policy checks.
  void vmAssignIndexSync(
    Object? container,
    Object? idx,
    Object? val,
    SourceSpan span,
  ) =>
      _assignIndexSync(container, idx, val, span);

  /// Evaluates `is`, `is!`, or `as` type test synchronously.
  Object? vmApplyTypeTest(
    Object? v,
    String operator,
    String type,
    SourceSpan span,
  ) =>
      _applyTypeTestSync(v, operator, type, span);

  /// Returns whether runtime value [v] matches Quds type annotation [type]
  /// (used by bytecode VM typed `catch` handlers).
  bool vmMatchesType(Object? v, String type) => _matchesType(v, type);

  /// Materializes a synchronous iterable (`List`, `Set`, `QudsRange`, `String`)
  /// into an indexable `List` for bytecode `for-in` loops (zero-copy for `List`).
  List<Object?> vmToListSync(Object? iterable, SourceSpan span) {
    if (iterable is List) {
      _checkCollectionSize(iterable.length, span);
      return iterable;
    }
    if (iterable is QudsTypedBuffer) {
      final out = iterable.elements.toList(growable: false);
      _checkCollectionSize(out.length, span);
      return out;
    }
    if (iterable is QudsRange) {
      final out = iterable.toList(growable: false);
      _checkCollectionSize(out.length, span);
      return out;
    }
    if (iterable is Map) {
      final out = iterable.entries.toList(growable: false);
      _checkCollectionSize(out.length, span);
      return out;
    }
    if (iterable is Iterable) {
      final out = iterable.toList(growable: false);
      _checkCollectionSize(out.length, span);
      return out;
    }
    if (iterable is String) {
      final out = List<Object?>.generate(
        iterable.length,
        (i) => iterable[i],
        growable: false,
      );
      _checkCollectionSize(out.length, span);
      return out;
    }
    throw QudsRuntimeException(
      'Cannot iterate over value of type `${qudsTypeName(iterable)}`.',
      span,
      code: 'R305',
      stackFrames: stackFrames,
    );
  }

  /// Whether field [name] on [cls] can be read directly from `instance.fields`
  /// via the bytecode VM's monomorphic inline cache (no hooks/decorators/getters).
  bool vmCanFastReadField(QudsClass cls, String name) =>
      !cls.hasAnyFieldHooks &&
      !cls.hasAnyMethodDecorators &&
      cls.lookupProperty(name) == null;

  /// Whether field [name] on [cls] can be written directly into `instance.fields`
  /// via the bytecode VM's monomorphic inline cache (mutable, no hooks/setters).
  bool vmCanFastWriteField(QudsClass cls, String name) {
    if (cls.hasAnyFieldHooks || cls.lookupProperty(name) != null) return false;
    final decl = _findFieldDecl(cls, name);
    if (decl != null && !decl.mutable) return false;
    return true;
  }

  /// Tracks cumulative heap bytes allocated during this session and enforces
  /// `maxHeapBytes` quota when configured.
  void vmRecordAllocation(int bytes, SourceSpan span) {
    if (bytes <= 0) return;
    _allocatedBytes += bytes;
    final limit = maxHeapBytes;
    if (limit != null && _allocatedBytes > limit) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.memoryLimit,
        'Memory quota exceeded: allocated $_allocatedBytes bytes (limit $limit bytes).',
        span,
        stackFrames: stackFrames,
      );
    }
  }

  /// Evaluates `to` / `to?` conversion.
  FutureOr<Object?> vmApplyConversion(
    Object? v,
    String type,
    bool safe,
    SourceSpan span,
  ) =>
      _applyConversion(v, type, safe, span, env: globalEnv);

  /// Enforces collection size policy.
  void vmCheckCollectionSize(int size, SourceSpan span) =>
      _checkCollectionSize(size, span);

  /// Enforces string length policy.
  void vmCheckStringLength(int length, SourceSpan span) =>
      _checkStringLength(length, span);

  /// Whether any reactive `computed` cells or `watch` blocks are registered.
  bool get vmHasReactiveState =>
      _computedCells.isNotEmpty || _watchers.isNotEmpty;

  /// Flushes reactive `computed` cells and `watch` listeners.
  Future<void> vmNotifyStateChanged() => _notifyStateChanged();

  /// Hoists a list of function declarations into [env].
  void vmHoistFunctions(List<Statement> statements, QudsEnvironment env) =>
      _hoistFunctions(statements, env);

  /// Executes a single AST statement in [env].
  Future<Object?> vmExecStatement(
    Statement stmt,
    QudsEnvironment env, {
    bool alreadyHoisted = true,
  }) =>
      _execStatement(stmt, env, alreadyHoisted: alreadyHoisted);

  /// Evaluates a single AST expression in [env].
  FutureOr<Object?> vmEvalExpr(Expression expr, QudsEnvironment env) =>
      _evalExprFast(expr, env);

  /// Reads a member on any Quds or Dart runtime value.
  FutureOr<Object?> vmEvalMemberRead(
    Object? receiver,
    String name,
    bool nullAware,
    SourceSpan span,
  ) =>
      _evalMemberReadFast(receiver, name, nullAware, span);

  /// Assigns a member on any Quds runtime object/class with full semantics.
  Future<void> vmExecMemberAssign(
    Object? receiver,
    String name,
    String operator,
    Object? rhsValue,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    if (!allowMutation) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.featureDisabled,
        'Member mutation (`.$name`) is disabled by the active execution policy.',
        span,
        stackFrames: stackFrames,
      );
    }
    Object? newValue;
    if (operator == '=') {
      newValue = rhsValue;
    } else {
      final current = await _evalMemberRead(receiver, name, false, span);
      if (operator == '??=' && current != null) return;
      if (operator == '??=') {
        newValue = rhsValue;
      } else {
        final baseOp = operator.substring(0, operator.length - 1);
        newValue = await _applyBinaryOp(current, baseOp, rhsValue, span);
      }
    }
    if (receiver is QudsInstance) {
      await _assignInstanceField(receiver, name, newValue, env, span);
      return;
    }
    if (receiver is QudsClass) {
      var finalValue = newValue;
      final staticHooks = receiver.fieldHooks[name];
      if (staticHooks != null && staticHooks.isNotEmpty) {
        final oldVal = receiver.staticFields[name];
        for (var i = staticHooks.length - 1; i >= 0; i--) {
          final setter = staticHooks[i].setter;
          if (setter != null) {
            finalValue =
                await invokeCallable(setter, [finalValue], const {}, span);
          }
        }
        if (!qudsEquals(oldVal, finalValue)) {
          for (var i = staticHooks.length - 1; i >= 0; i--) {
            final onChange = staticHooks[i].onChange;
            if (onChange != null) {
              await invokeCallable(
                  onChange, [oldVal, finalValue], const {}, span);
            }
          }
        }
      }
      receiver.staticFields[name] = finalValue;
      await _notifyStateChanged();
      return;
    }
    if (receiver is List && name == 'length') {
      final newLen = _expectInt(newValue, span);
      _checkCollectionSize(newLen, span);
      receiver.length = newLen;
      await _notifyStateChanged();
      return;
    }
    if (receiver is QudsNamespace && receiver.onSetMember != null) {
      receiver.onSetMember!(name, newValue, span);
      await _notifyStateChanged();
      return;
    }
    throw QudsRuntimeException(
      'Cannot assign member `$name` on `${qudsTypeName(receiver)}`.',
      span,
    );
  }

  /// Reads an index on List/Map/String/QudsInstance.
  FutureOr<Object?> vmEvalIndexRead(
    Object? container,
    Object? index,
    SourceSpan span,
  ) =>
      _evalIndexReadFast(container, index, span);

  /// Assigns an index on List/Map/QudsInstance with policy & operator checks.
  Future<void> vmExecIndexAssign(
    Object? container,
    Object? index,
    String operator,
    Object? rhsValue,
    SourceSpan span,
  ) async {
    if (!allowMutation) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.featureDisabled,
        'Index mutation is disabled by the active execution policy.',
        span,
        stackFrames: stackFrames,
      );
    }
    Object? newValue;
    if (operator == '=') {
      newValue = rhsValue;
    } else {
      final current = await _evalIndexRead(container, index, span);
      if (operator == '??=' && current != null) return;
      if (operator == '??=') {
        newValue = rhsValue;
      } else {
        final baseOp = operator.substring(0, operator.length - 1);
        newValue = await _applyBinaryOp(current, baseOp, rhsValue, span);
      }
    }
    if (container is List) {
      final idx = _expectInt(index, span);
      final resolved = idx < 0 ? container.length + idx : idx;
      if (resolved < 0 || resolved >= container.length) {
        throw QudsRuntimeException(
          'List index $idx out of range (length ${container.length}).',
          span,
          code: 'R302',
        );
      }
      container[resolved] = _coerceForList(container, newValue);
      return;
    }
    if (container is Map) {
      container[index] = newValue;
      _checkCollectionSize(container.length, span);
      return;
    }
    if (container is QudsInstance || _extensionOperators.isNotEmpty) {
      final overload =
          _resolveOperatorOverload(container, '[]=', [index, newValue]);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          await _invokeExtension(
              fn, container, [index, newValue], const {}, span);
        } else {
          await invokeCallable(fn.bind(container as QudsInstance),
              [index, newValue], const {}, span);
        }
        return;
      }
    }
    throw QudsRuntimeException(
      'Cannot index-assign on `${qudsTypeName(container)}`.',
      span,
    );
  }

  /// Applies a binary operator (with operator overloading on QudsInstance).
  FutureOr<Object?> vmApplyBinary(
    Object? left,
    String op,
    Object? right,
    SourceSpan span,
  ) =>
      _applyBinaryFast(left, op, right, span);

  /// Applies a unary operator.
  FutureOr<Object?> vmApplyUnary(String op, Object? value, SourceSpan span) =>
      _applyUnaryOp(op, value, span);

  /// Validates boolean condition value.
  bool vmExpectBool(Object? value, SourceSpan span) => _expectBool(value, span);

  /// Invokes a callable using the fast synchronous path when possible.
  FutureOr<Object?> vmInvokeCallable(
    Object? callee,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) =>
      _invokeCallableFast(callee, positional, named, span);

  /// Invokes a named constructor or method on a receiver cleanly.
  FutureOr<Object?> vmInvokeMemberCall(
    Object? receiver,
    String name,
    bool nullAware,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) {
    if (receiver == null && nullAware) return null;
    if (named.isEmpty) {
      if (receiver is num) {
        if (positional.isEmpty) {
          switch (name) {
            case 'abs':
              return receiver.abs();
            case 'truncateToDouble':
              return receiver.truncateToDouble();
            case 'floorToDouble':
              return receiver.floorToDouble();
            case 'ceilToDouble':
              return receiver.ceilToDouble();
            case 'roundToDouble':
              return receiver.roundToDouble();
            case 'truncate':
              return receiver.truncate();
            case 'floor':
              return receiver.floor();
            case 'ceil':
              return receiver.ceil();
            case 'round':
              return receiver.round();
            case 'toDouble':
              return receiver.toDouble();
            case 'toInt':
              return receiver.toInt();
          }
        }
        if (name == 'toStringAsFixed' && positional.length == 1) {
          return receiver.toStringAsFixed(_expectInt(positional[0], span));
        }
      }
      if (receiver is BigInt) {
        if (positional.isEmpty) {
          switch (name) {
            case 'abs':
              return receiver.abs();
            case 'toDouble':
              return receiver.toDouble();
            case 'toInt':
              return receiver.toInt();
          }
        }
        if (name == 'gcd' && positional.length == 1) {
          return receiver.gcd(positional[0] as BigInt);
        }
        if (name == 'pow' && positional.length == 1) {
          return receiver.pow(_expectInt(positional[0], span));
        }
      }
      if (receiver is List) {
        if (name == 'add' && positional.length == 1) {
          if (!allowMutation) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.featureDisabled,
              'Mutation is disallowed by policy.',
              span,
            );
          }
          _checkCollectionSize(receiver.length + 1, span, deltaBytes: 16);
          receiver.add(positional[0]);
          return null;
        }
        if (name == 'removeAt' && positional.length == 1) {
          if (!allowMutation) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.featureDisabled,
              'Mutation is disallowed by policy.',
              span,
            );
          }
          return receiver.removeAt(_expectInt(positional[0], span));
        }
        if (name == 'clear' && positional.isEmpty) {
          if (!allowMutation) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.featureDisabled,
              'Mutation is disallowed by policy.',
              span,
            );
          }
          receiver.clear();
          return null;
        }
        if (name == 'contains' && positional.length == 1) {
          return receiver.contains(positional[0]);
        }
        if (name == 'indexOf' && positional.length == 1) {
          return receiver.indexOf(positional[0]);
        }
      }
      if (receiver is Map) {
        if (name == 'remove' && positional.length == 1) {
          if (!allowMutation) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.featureDisabled,
              'Mutation is disallowed by policy.',
              span,
            );
          }
          return receiver.remove(positional[0]);
        }
        if (name == 'containsKey' && positional.length == 1) {
          return receiver.containsKey(positional[0]);
        }
      }
      if (receiver is String) {
        if (positional.isEmpty) {
          switch (name) {
            case 'trim':
              return receiver.trim();
            case 'toLowerCase':
              return receiver.toLowerCase();
            case 'toUpperCase':
              return receiver.toUpperCase();
          }
        } else if (positional.length == 1 && positional[0] is String) {
          final arg = positional[0] as String;
          switch (name) {
            case 'startsWith':
              return receiver.startsWith(arg);
            case 'endsWith':
              return receiver.endsWith(arg);
            case 'contains':
              return receiver.contains(arg);
          }
        }
      }
    }
    if (receiver is QudsClass) {
      final namedCtor = receiver.constructors[name];
      if (namedCtor != null) {
        return _instantiateClass(receiver, positional, named, span,
            ctor: namedCtor);
      }
      final staticMethod = receiver.staticMethods[name];
      if (staticMethod != null) {
        return _invokeCallableFast(staticMethod, positional, named, span);
      }
    }
    final member = _evalMemberReadFast(receiver, name, nullAware, span);
    if (member is Future<Object?>) {
      return member
          .then((m) => _invokeCallableFast(m, positional, named, span));
    }
    return _invokeCallableFast(member, positional, named, span);
  }

  /// Registers an extension/augment declaration.
  void vmRegisterExtension(ExtensionDeclaration ext, QudsEnvironment env) =>
      registerExtension(ext, env);
}
