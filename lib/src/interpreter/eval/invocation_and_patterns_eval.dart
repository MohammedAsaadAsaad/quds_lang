part of '../evaluator.dart';

mixin _InvocationAndPatternsEvalMixin on _QudsEvaluatorBase {
  int _positionalParamCapacity(QudsCallable fn) {
    if (fn is QudsUserFunction) {
      if (fn.parameters.any((p) => p.variadic)) return 99;
      return fn.parameters.where((p) => !p.isNamed).length;
    }
    return 1;
  }

  void _hoistFunctions(List<Statement> statements, QudsEnvironment env) {
    for (final stmt in statements) {
      if (stmt is AnnotationDeclaration) {
        _declaredAnnotations.add(stmt.name);
      }
    }
    final seenInBlock = <String, List<FunctionDeclaration>>{};
    final allowCrossRunReplace = env.isGlobal && env.allowTopLevelRebind;
    for (final stmt in statements) {
      if (stmt is FunctionDeclaration) {
        if (_hasRuntimeDecorators(stmt.annotations)) {
          // Decorated functions execute in statement order so imports and
          // decorators defined above them are already in scope.
          continue;
        }
        final prior = seenInBlock.putIfAbsent(stmt.name, () => []);
        for (final prev in prior) {
          if (QudsEnvironment.sameParameterShape(
              prev.parameters, stmt.parameters)) {
            throw QudsRuntimeException(
              'Duplicate function or unsupported overload: `${stmt.name}` '
              '(already defined on line ${prev.span.line}).',
              stmt.span,
              code: 'E201',
              stackFrames: stackFrames,
            );
          }
        }
        prior.add(stmt);
        _registerFunctionDeclaration(
          stmt,
          env,
          allowReplace: allowCrossRunReplace,
        );
      }
    }
  }

  void _registerFunctionDeclaration(
    FunctionDeclaration decl,
    QudsEnvironment env, {
    bool allowReplace = false,
  }) {
    if (decl.isAsync && !allowAsync) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.featureDisabled,
        'Async function `${decl.name}` is disabled by the active execution policy.',
        decl.span,
        stackFrames: stackFrames,
      );
    }
    final fn = QudsUserFunction(
      name: decl.name,
      parameters: decl.parameters,
      body: decl.body,
      expressionBody: decl.expressionBody,
      isAsync: decl.isAsync,
      generator: decl.generator,
      returnType: decl.returnType ?? '',
      closure: env,
      span: decl.span,
      isDecorator: decl.isDecorator,
      isContextManager: decl.annotations
          .any((a) => !a.isQualified && a.name == 'contextmanager'),
      memoizeMaxSize: parseMemoizeMaxSize(decl.annotations),
      requires: decl.requires,
      ensures: decl.ensures,
    );
    env.defineFunction(fn, allowReplace: allowReplace);
  }

  Future<void> _execBinding(Binding stmt, QudsEnvironment env) async {
    if (stmt.operator == '=') {
      final Object? val;
      if (stmt.open) {
        val = null;
      } else if (stmt.value is DotShorthand) {
        val = await _evalDotShorthand(
            stmt.value as DotShorthand, stmt.type, env, stmt.span);
      } else {
        final savedExpected = _expectedUnitName;
        if (stmt.type != null) {
          final base = _baseTypeName(stmt.type!);
          if (base == 'Duration' || _units.containsKey(base)) {
            _expectedUnitName = base;
          }
        }
        try {
          val = await _evalExpr(stmt.value, env);
        } finally {
          _expectedUnitName = savedExpected;
        }
      }
      env.bind(
        stmt.name,
        stmt.mode,
        val,
        stmt.span,
        declaredType: stmt.type,
        open: stmt.open,
        allowMutation: allowMutation,
      );
      if (stmt.mode == BindingMode.computed) {
        _computedCells.add(_QudsComputedEntry(stmt.name, stmt.value, env));
      } else if (_computedCells.isNotEmpty || _watchers.isNotEmpty) {
        await _notifyStateChanged();
      }
      return;
    }

    // Compound assignment (`+=`, `-=`, `*=`, `/=`, `~/=`, `%=`, `??=`, ...)
    final current = env.get(stmt.name, stmt.span);
    if (stmt.operator == '??=') {
      if (current == null) {
        final rhs = await _evalExpr(stmt.value, env);
        env.assignExisting(stmt.name, rhs, stmt.span,
            allowMutation: allowMutation);
        await _notifyStateChanged();
      }
      return;
    }
    final rhs = await _evalExpr(stmt.value, env);
    final baseOp = stmt.operator.substring(0, stmt.operator.length - 1);
    final updated = await _applyBinaryOp(current, baseOp, rhs, stmt.span);
    env.assignExisting(stmt.name, updated, stmt.span,
        allowMutation: allowMutation);
    await _notifyStateChanged();
  }

  int _operatorArgSpecificity(Object? arg, String rawType) {
    final trimmed = rawType.trim();
    if (trimmed.isEmpty || trimmed == 'dynamic') return 10;
    if (!_matchesExtensionTarget(arg, trimmed)) return -1;
    final nonNull = trimmed.endsWith('?')
        ? trimmed.substring(0, trimmed.length - 1).trim()
        : trimmed;
    final base = _baseTypeName(nonNull);
    if (base == 'Object' || base == 'dynamic') return 10;
    if (arg == null) return 20;
    if (arg is QudsInstance) {
      return arg.qudsClass.name == base ? 100 : 60;
    }
    if ((arg is int && base == 'int') ||
        (arg is double && base == 'double') ||
        (arg is String && base == 'String') ||
        (arg is bool && base == 'bool') ||
        (arg is List && base == 'List') ||
        (arg is Map && base == 'Map') ||
        (arg is Set && base == 'Set') ||
        (arg is BigInt && base == 'BigInt') ||
        (arg is Duration && base == 'Duration') ||
        (arg is math.Point && base == 'Point')) {
      return nonNull.contains('<') ? 110 : 100;
    }
    return 50;
  }

// -------------------------------------------------------------------------
  // Calls, Functions, Constructors, and Methods
  // -------------------------------------------------------------------------

  Future<Object?> _evalCall(
    Expression calleeExpr,
    List<Argument> arguments,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    // Handle null-aware method calls `obj?.method(...)`.
    if (calleeExpr is MemberAccess && calleeExpr.nullAware) {
      final recv = await _evalExpr(calleeExpr.object, env);
      if (recv == null) return null;
      final member =
          await _evalMemberRead(recv, calleeExpr.name, false, calleeExpr.span);
      final (pos, named) = await _evalArguments(arguments, env);
      return invokeCallable(member, pos, named, span);
    }

    // Handle named constructors `ClassName.ctorName(...)`.
    if (calleeExpr is MemberAccess) {
      final recv = await _evalExpr(calleeExpr.object, env);
      if (recv is QudsClass) {
        final namedCtor = recv.constructors[calleeExpr.name];
        if (namedCtor != null) {
          final (pos, named) = await _evalArguments(arguments, env);
          return _instantiateClass(recv, pos, named, span, ctor: namedCtor);
        }
        final staticMethod = recv.staticMethods[calleeExpr.name];
        if (staticMethod != null) {
          final (pos, named) = await _evalArguments(arguments, env);
          return invokeCallable(staticMethod, pos, named, span);
        }
      }
      final member =
          await _evalMemberRead(recv, calleeExpr.name, false, calleeExpr.span);
      final (pos, named) = await _evalArguments(arguments, env);
      return invokeCallable(member, pos, named, span);
    }

    final callee = await _evalExpr(calleeExpr, env);
    final (pos, named) = await _evalArguments(arguments, env);
    return invokeCallable(callee, pos, named, span);
  }

  /// Invokes any Quds callable (user function, overload set, native function,
  /// or class constructor).
  Future<Object?> invokeCallable(
    Object? callee,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) async {
    if (_callDepth >= maxCallDepth) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.callDepth,
        'Maximum call depth ($maxCallDepth) exceeded.',
        span,
        stackFrames: stackFrames,
      );
    }

    if (callee is QudsNativeFunction) {
      if (onBeforeCall != null &&
          (!onBeforeCallRequiresCapabilityOnly ||
              callee.requiredCapability != null)) {
        await onBeforeCall!(
          callee.name,
          positional,
          named,
          span,
          callee.requiredCapability,
        );
      } else if (callee.requiredCapability != null) {
        checkCapabilitySync?.call(
          callee.name,
          callee.requiredCapability!,
          span,
        );
      }
      final ctx = QudsCallContext(
        span: span,
        functionName: callee.name,
        emitOutput: (out) => onOutput(out, span),
        emitPrint: (line) => onPrint(line, span),
        invokeCallable: invokeCallable,
        interactiveInputs: interactiveInputs,
      );
      _callDepth++;
      try {
        final result = callee.callback(positional, named, ctx);
        return result is Future ? await result : result;
      } on QudsRuntimeException {
        rethrow;
      } on QudsThrownValue {
        rethrow;
      } catch (err) {
        throw QudsThrownValue(err, span, stackFrames);
      } finally {
        _callDepth--;
      }
    }

    if (callee is QudsOverloadSet) {
      final selected = _selectOverload(callee, positional, named, span);
      if (selected.isAsync) {
        return QudsFuture(
            _invokeUserFunction(selected, positional, named, span));
      }
      return _invokeUserFunction(selected, positional, named, span);
    }

    if (callee is QudsUserFunction) {
      if (callee.isAsync) {
        return QudsFuture(_invokeUserFunction(callee, positional, named, span));
      }
      return _invokeUserFunction(callee, positional, named, span);
    }

    if (callee is QudsClass) {
      if (callee.classFactory != null &&
          !_activeClassFactories.contains(callee)) {
        _activeClassFactories.add(callee);
        try {
          return await invokeCallable(
              callee.classFactory!, positional, named, span);
        } finally {
          _activeClassFactories.remove(callee);
        }
      }
      return _instantiateClass(callee, positional, named, span);
    }

    throw QudsRuntimeException(
      'Value of type `${qudsTypeName(callee)}` is not callable.',
      span,
      code: 'E500',
      stackFrames: stackFrames,
    );
  }

  QudsUserFunction _selectOverload(
    QudsOverloadSet set,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) {
    final candidates = <QudsUserFunction>[];
    for (final fn in set.overloads) {
      if (_canBindParameters(fn.parameters, positional, named)) {
        candidates.add(fn);
      }
    }
    if (candidates.isEmpty) {
      throw QudsRuntimeException(
        'No overload of `${set.name}` matches ${positional.length} positional and ${named.length} named arguments.',
        span,
        code: 'E500',
      );
    }
    if (candidates.length == 1) return candidates.first;
    // Pick best type match
    QudsUserFunction? best;
    var bestScore = -1;
    for (final fn in candidates) {
      var score = 0;
      for (var i = 0; i < fn.parameters.length && i < positional.length; i++) {
        final p = fn.parameters[i];
        if (p.type == '<infer>' || p.type == 'Object?' || p.type == 'dynamic') {
          score += 1;
        } else if (_matchesType(positional[i], p.type)) {
          score += 10;
        } else {
          score = -100;
          break;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        best = fn;
      }
    }
    return best ?? candidates.first;
  }

  bool _canBindParameters(
    List<Parameter> params,
    List<Object?> positional,
    Map<String, Object?> named,
  ) {
    final paramNames = {for (final p in params) p.name};
    for (final key in named.keys) {
      if (!paramNames.contains(key)) return false;
    }
    final hasVariadic = params.any((p) => p.variadic);
    if (!hasVariadic && positional.length > params.length) return false;
    for (var i = 0; i < params.length; i++) {
      final p = params[i];
      if (p.variadic) continue;
      final supplied = i < positional.length || named.containsKey(p.name);
      if (!supplied &&
          p.defaultValue == null &&
          !p.type.startsWith('Optional')) {
        return false;
      }
    }
    return true;
  }

  Future<Object?> _invokeUserFunction(
    QudsUserFunction fn,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) async {
    if (onBeforeCall != null && !onBeforeCallRequiresCapabilityOnly) {
      await onBeforeCall!(fn.name, positional, named, span, null);
    }

    final callEnv = fn.closure.child(isFunctionBoundary: true);
    if (fn.receiver != null) {
      callEnv.define('this', fn.receiver);
      if (fn.receiver!.qudsClass.superclass != null) {
        callEnv.define(
          'super',
          QudsSuperProxy(fn.receiver!, fn.receiver!.qudsClass.superclass!),
        );
      }
      if (fn.receiver!.qudsClass.hasAnyMethodDecorators) {
        await _exposeInstanceFieldsAsync(fn.receiver!, callEnv, span);
      } else {
        _exposeInstanceFields(fn.receiver!, callEnv);
      }
    }

    await _bindParameters(fn.parameters, positional, named, callEnv, span);

    // Enforce leading `require` preconditions before executing body (QUDS-172).
    if (fn.requires.isNotEmpty) {
      for (final clause in fn.requires) {
        final ok = _expectBool(
            await _evalExpr(clause.condition, callEnv), clause.span);
        if (!ok) {
          final msg = clause.message != null
              ? qudsFormatValue(await _evalExpr(clause.message!, callEnv))
              : 'require failed${clause.source != null ? ': ${clause.source}' : ''}';
          throw QudsThrownValue(ArgumentError(msg), clause.span, stackFrames);
        }
      }
    }

    Future<void> checkEnsures(Object? value) async {
      if (fn.ensures.isEmpty) return;
      final ensureEnv = callEnv.child();
      if (fn.returnType != 'void') {
        ensureEnv.define('result', value);
      }
      for (final clause in fn.ensures) {
        final ok = _expectBool(
            await _evalExpr(clause.condition, ensureEnv), clause.span);
        if (!ok) {
          final msg = clause.message != null
              ? qudsFormatValue(await _evalExpr(clause.message!, ensureEnv))
              : '${clause.kind} failed${clause.source != null ? ': ${clause.source}' : ''}';
          if (clause.isStrict) {
            throw QudsThrownValue(StateError(msg), clause.span, stackFrames);
          } else {
            throw QudsThrownValue(
                AssertionError(msg), clause.span, stackFrames);
          }
        }
      }
    }

    final memoCache = fn.memoCache;
    String? memoKey;
    if (memoCache != null) {
      final boundArgs = <Object?>[
        for (final p in fn.parameters) callEnv.get(p.name, span),
      ];
      memoKey = qudsMemoKey(boundArgs);
      if (memoCache.containsKey(memoKey)) {
        final hit = memoCache.remove(memoKey);
        memoCache[memoKey] = hit;
        return hit;
      }
    }
    void saveMemo(Object? value) {
      if (memoCache != null && memoKey != null) {
        if (memoCache.length >= fn.memoizeMaxSize!) {
          memoCache.remove(memoCache.keys.first);
        }
        memoCache[memoKey] = value;
      }
    }

    final frameName = fn.definingClass != null
        ? '${fn.definingClass!.name}.${fn.name}'
        : fn.name;
    final frame = QudsStackFrame(
      functionName: frameName,
      span: span,
      locals: trackFrameLocals ? callEnv.snapshotLocals() : const {},
    );

    if (fn.isContextManager && fn.body != null) {
      final yielded = Completer<Object?>();
      final resume = Completer<void>();
      final done = Completer<void>();
      () async {
        final pair = (yielded, resume);
        _cmYieldStack.add(pair);
        _callDepth++;
        _callStack.add(frame);
        try {
          await executeBlock(fn.body!, callEnv, hoistDeclarations: true);
          if (!yielded.isCompleted) {
            yielded.completeError(QudsRuntimeException(
                '@contextmanager `${fn.name}` did not yield a value.', span));
          }
          done.complete();
        } catch (err, st) {
          if (!yielded.isCompleted) {
            yielded.completeError(err, st);
            done.complete();
          } else {
            done.completeError(err, st);
          }
        } finally {
          _cmYieldStack.remove(pair);
          _callStack.remove(frame);
          _callDepth--;
        }
      }();
      final yieldedVal = await yielded.future;
      return QudsContextManagerHandle(yieldedVal, () async {
        if (!resume.isCompleted) resume.complete();
        await done.future;
      });
    }

    final callNode = profiler?.enterCall(frameName, positional, named, span);
    Object? returnVal;
    final isGen = fn.generator.isNotEmpty;
    final List<Object?>? genBuffer = isGen ? <Object?>[] : null;
    if (genBuffer != null) {
      _yieldStack.add(genBuffer);
    }
    _callDepth++;
    _callStack.add(frame);
    try {
      if (fn.expressionBody != null) {
        returnVal = await _evalExpr(fn.expressionBody!, callEnv);
        final out = isGen ? genBuffer : returnVal;
        await checkEnsures(out);
        saveMemo(out);
        return out;
      }
      if (fn.body != null) {
        await executeBlock(fn.body!, callEnv, hoistDeclarations: true);
      } else {
        throw QudsRuntimeException(
          'External function `${fn.name}` cannot be executed in the interpreter without a host binding.',
          span,
        );
      }
      if (isGen) {
        returnVal = genBuffer;
        return genBuffer;
      }
      await checkEnsures(null);
      saveMemo(null);
      return null;
    } on ReturnSignal catch (ret) {
      returnVal = isGen ? genBuffer : ret.value;
      await checkEnsures(returnVal);
      saveMemo(returnVal);
      return returnVal;
    } on PropagateErrorSignal catch (prop) {
      returnVal = prop.errorResult;
      await checkEnsures(returnVal);
      saveMemo(returnVal);
      return returnVal;
    } finally {
      if (genBuffer != null) {
        _yieldStack.removeLast();
      }
      profiler?.exitCall(callNode, returnVal);
      _callStack.removeLast();
      _callDepth--;
      // Sync back any field assignments made directly to bare field names.
      if (fn.receiver != null) {
        if (fn.receiver!.qudsClass.hasAnyFieldHooks) {
          await _syncInstanceFieldsBackAsync(fn.receiver!, callEnv, span);
        } else {
          _syncInstanceFieldsBack(fn.receiver!, callEnv);
        }
      }
    }
  }

  Future<void> _bindParameters(
    List<Parameter> params,
    List<Object?> positional,
    Map<String, Object?> named,
    QudsEnvironment callEnv,
    SourceSpan span,
  ) async {
    var posIdx = 0;
    final usedNamed = <String>{};

    for (final param in params) {
      if (param.variadic) {
        final rest = posIdx < positional.length
            ? positional.sublist(posIdx)
            : <Object?>[];
        posIdx = positional.length;
        callEnv.define(param.name, rest, mutable: param.mutable);
        continue;
      }

      if (named.containsKey(param.name)) {
        usedNamed.add(param.name);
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
        // QUDS-081 unified call syntax: optional-named parameters can also be passed positionally.
        final val = positional[posIdx++];
        callEnv.define(param.name, val,
            mutable: param.mutable, declaredType: param.type);
      } else if (param.defaultValue != null) {
        // QUDS-086: computed default arguments evaluated in callEnv so they can refer to earlier parameters!
        final defVal = await _evalExpr(param.defaultValue!, callEnv);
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
    for (final key in named.keys) {
      if (!usedNamed.contains(key)) {
        throw QudsRuntimeException(
          'Unknown named argument `$key`.',
          span,
          code: 'E500',
        );
      }
    }
  }

// -------------------------------------------------------------------------
  // Pattern Matching & Conversions
  // -------------------------------------------------------------------------

  Future<bool> _matchPattern(
    Pattern pattern,
    Object? value,
    QudsEnvironment env,
    SourceSpan span, {
    bool mutableBindings = false,
    bool assignExisting = false,
  }) async {
    void bindOrAssign(String name, Object? v,
        {bool shadow = false, required SourceSpan targetSpan}) {
      if (assignExisting && !shadow) {
        final existing = env.resolveSlot(name);
        if (existing != null) {
          if (!existing.mutable) {
            throw QudsRuntimeException(
              'Cannot assign immutable binding `$name`.',
              targetSpan,
              code: 'E202',
            );
          }
          existing.value = v;
          return;
        }
      }
      env.define(name, v, mutable: mutableBindings);
    }

    switch (pattern) {
      case WildcardPattern():
        return true;

      case BindingPattern(:final name, :final shadow):
        bindOrAssign(name, value, shadow: shadow, targetSpan: pattern.span);
        return true;

      case LiteralPattern(:final literal):
        final expected = await _evalExpr(literal, env);
        return qudsEquals(value, expected);

      case TypedPattern(:final type, :final name, :final shadow):
        if (!_matchesType(value, type)) return false;
        if (name != null) {
          bindOrAssign(name, value, shadow: shadow, targetSpan: pattern.span);
        }
        return true;

      case NullCheckPattern(:final inner):
        if (value == null) return false;
        return _matchPattern(inner, value, env, span,
            mutableBindings: mutableBindings, assignExisting: assignExisting);

      case NullAssertPattern(:final inner):
        if (value == null) {
          throw QudsRuntimeException(
              'Null assertion in pattern failed.', pattern.span);
        }
        return _matchPattern(inner, value, env, span,
            mutableBindings: mutableBindings, assignExisting: assignExisting);

      case CastPattern(:final inner, :final type):
        if (!_matchesType(value, type)) {
          throw QudsRuntimeException(
              'Pattern cast failed: `${qudsTypeName(value)}` is not `$type`.',
              pattern.span);
        }
        return _matchPattern(inner, value, env, span,
            mutableBindings: mutableBindings, assignExisting: assignExisting);

      case OrPattern(:final left, :final right):
        final tryLeft = env.child();
        if (await _matchPattern(left, value, tryLeft, span,
            mutableBindings: mutableBindings)) {
          for (final entry in tryLeft.localSlots.entries) {
            bindOrAssign(entry.key, entry.value.value,
                targetSpan: pattern.span);
          }
          return true;
        }
        return _matchPattern(right, value, env, span,
            mutableBindings: mutableBindings, assignExisting: assignExisting);

      case AndPattern(:final left, :final right):
        return await _matchPattern(left, value, env, span,
                mutableBindings: mutableBindings,
                assignExisting: assignExisting) &&
            await _matchPattern(right, value, env, span,
                mutableBindings: mutableBindings,
                assignExisting: assignExisting);

      case RelationalPattern(:final operator, value: final rhsExpr):
        final rhs = await _evalExpr(rhsExpr, env);
        final ok = await _applyBinaryOp(value, operator, rhs, pattern.span);
        return ok == true;

      case ListPattern(:final elements):
        if (value is! List) return false;
        final restIdx = elements.indexWhere((e) => e is RestPattern);
        if (restIdx < 0) {
          if (value.length != elements.length) return false;
          for (var i = 0; i < elements.length; i++) {
            if (!await _matchPattern(elements[i], value[i], env, span,
                mutableBindings: mutableBindings,
                assignExisting: assignExisting)) {
              return false;
            }
          }
          return true;
        }
        final tailCount = elements.length - restIdx - 1;
        if (value.length < restIdx + tailCount) return false;
        for (var i = 0; i < restIdx; i++) {
          if (!await _matchPattern(elements[i], value[i], env, span,
              mutableBindings: mutableBindings,
              assignExisting: assignExisting)) {
            return false;
          }
        }
        final restPat = elements[restIdx] as RestPattern;
        if (restPat.name != null) {
          bindOrAssign(
            restPat.name!,
            value.sublist(restIdx, value.length - tailCount),
            shadow: restPat.shadow,
            targetSpan: restPat.span,
          );
        }
        for (var i = 0; i < tailCount; i++) {
          if (!await _matchPattern(
            elements[restIdx + 1 + i],
            value[value.length - tailCount + i],
            env,
            span,
            mutableBindings: mutableBindings,
            assignExisting: assignExisting,
          )) {
            return false;
          }
        }
        return true;

      case MapPattern(:final keys, :final values):
        if (value is! Map) return false;
        for (var i = 0; i < keys.length; i++) {
          final k = await _evalExpr(keys[i], env);
          if (!value.containsKey(k)) return false;
          if (!await _matchPattern(values[i], value[k], env, span,
              mutableBindings: mutableBindings,
              assignExisting: assignExisting)) {
            return false;
          }
        }
        return true;

      case ConstructorPattern(:final typeName, :final fields, :final names):
        // Built-in Ok(v) / Error(e) / present(v)
        if (typeName == 'Ok' && value is QudsResult && value.isOk) {
          if (fields.isEmpty) return true;
          return _matchPattern(fields.first, value.value, env, span,
              mutableBindings: mutableBindings, assignExisting: assignExisting);
        }
        if (typeName == 'Error' && value is QudsResult && value.isError) {
          if (fields.isEmpty) return true;
          return _matchPattern(fields.first, value.error, env, span,
              mutableBindings: mutableBindings, assignExisting: assignExisting);
        }
        if (typeName == 'present' && value is QudsOptional && value.isPresent) {
          if (fields.isEmpty) return true;
          return _matchPattern(fields.first, value.value, env, span,
              mutableBindings: mutableBindings, assignExisting: assignExisting);
        }
        if (value is QudsInstance) {
          if (!value.qudsClass.isSubtypeOf(typeName)) return false;
          final classFields = _collectAllInstanceFields(value.qudsClass);
          for (var i = 0; i < fields.length; i++) {
            final fieldName = (i < names.length ? names[i] : null) ??
                (i < classFields.length ? classFields[i].name : null);
            if (fieldName == null || !value.fields.containsKey(fieldName)) {
              return false;
            }
            if (!await _matchPattern(
              fields[i],
              value.fields[fieldName],
              env,
              span,
              mutableBindings: mutableBindings,
              assignExisting: assignExisting,
            )) {
              return false;
            }
          }
          return true;
        }
        // Record destructuring `(a, b)`
        if (typeName.isEmpty && value is QudsRecord) {
          if (fields.length > value.positional.length + value.named.length) {
            return false;
          }
          var pIdx = 0;
          for (var i = 0; i < fields.length; i++) {
            final fieldName = i < names.length ? names[i] : null;
            final fv = fieldName != null
                ? value.named[fieldName]
                : (pIdx < value.positional.length
                    ? value.positional[pIdx++]
                    : null);
            if (!await _matchPattern(fields[i], fv, env, span,
                mutableBindings: mutableBindings,
                assignExisting: assignExisting)) {
              return false;
            }
          }
          return true;
        }
        // Tuple destructuring against a List of matching arity when all fields are positional
        if (typeName.isEmpty &&
            value is List &&
            value.length >= fields.length &&
            names.every((n) => n == null)) {
          for (var i = 0; i < fields.length; i++) {
            if (!await _matchPattern(fields[i], value[i], env, span,
                mutableBindings: mutableBindings,
                assignExisting: assignExisting)) {
              return false;
            }
          }
          return true;
        }
        return false;

      case RestPattern():
        return true;
    }
  }

  bool _matchesType(Object? value, String type, {QudsEnvironment? env}) {
    final trimmed = type.trim();
    if (trimmed == 'dynamic' || trimmed == 'Object?' || trimmed == 'Object') {
      return trimmed != 'Object' || value != null;
    }
    if (value == null) return trimmed.endsWith('?') || trimmed == 'Null';
    final base = _baseTypeName(trimmed);
    switch (base) {
      case 'int':
        return value is int;
      case 'double':
        return value is double;
      case 'num':
        return value is num;
      case 'bool':
        return value is bool;
      case 'String':
        return value is String;
      case 'BigInt':
        return value is BigInt;
      case 'List' || 'Array':
        return value is List;
      case 'Map' || 'Dict':
        return value is Map;
      case 'Set' || 'HashSet':
        return value is Set;
      case 'Iterable':
        return value is Iterable;
      case 'Duration':
        return value is Duration;
      case 'DateTime':
        return value is DateTime;
      case 'RegExp':
        return value is RegExp;
      case 'QudsRegex':
        return value is QudsRegexValue;
      case 'Future':
        return value is Future || value is QudsFuture;
      case 'Function':
        return value is QudsCallable;
      case 'Result':
        return value is QudsResult;
      case 'Ok':
        return value is QudsResult && value.isOk;
      case 'Error':
        return value is QudsResult && value.isError;
      case 'Optional':
        return value is QudsOptional || value is QudsMissing;
      case 'Exception':
        return value is Exception || value is Error;
      case 'ArgumentError':
        return value is ArgumentError;
      case 'StateError':
        return value is StateError;
      case 'RangeError':
        return value is RangeError;
      case 'FormatException':
        return value is FormatException;
      case 'ConversionError':
        return value is QudsConversionError;
      default:
        if (env != null) {
          final enc = _enclosingStaticClass(env);
          if (enc != null) {
            for (final tp in enc.declaration.typeParameters) {
              if (tp.name == base) {
                return tp.bound == null ? true : _matchesType(value, tp.bound!);
              }
            }
          }
        }
        if (value is QudsInstance) return value.qudsClass.isSubtypeOf(base);
        if (value is QudsUnitValue) return value.unitType.name == base;
        if (value is QudsFlagsValue) return value.flagsType.name == base;
        final resolvedTypeObj = (env ?? globalEnv).resolveSlot(base)?.value;
        if (resolvedTypeObj is QudsLiteralUnion) {
          return resolvedTypeObj.valueSet.contains(value);
        }
        return value.runtimeType.toString() == base;
    }
  }

  String _baseTypeName(String type) {
    var cleaned = type.trim();
    if (cleaned.startsWith('readonly ')) {
      cleaned = cleaned.substring('readonly '.length).trim();
    }
    if (cleaned.endsWith('?')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    final lt = cleaned.indexOf('<');
    return lt < 0 ? cleaned : cleaned.substring(0, lt).trim();
  }

  Object? _applyTypeTestSync(
      Object? v, String operator, String type, SourceSpan span,
      {QudsEnvironment? env}) {
    final matched = _matchesType(v, type, env: env);
    if (operator == 'is') return matched;
    if (operator == 'is!') return !matched;
    if (operator == 'as') {
      if (!matched) {
        throw QudsRuntimeException(
          'Type cast failed: `${qudsTypeName(v)}` is not `$type`.',
          span,
          code: 'R300',
        );
      }
      return v;
    }
    throw QudsRuntimeException('Unknown type operator `$operator`.', span);
  }

  FutureOr<Object?> _evalArgsThen(
    List<Argument> arguments,
    QudsEnvironment env,
    FutureOr<Object?> Function(List<Object?> pos, Map<String, Object?> named)
        action,
  ) {
    if (arguments.isEmpty) {
      return action(const <Object?>[], const <String, Object?>{});
    }
    final pos = <Object?>[];
    Map<String, Object?>? named;
    for (var i = 0; i < arguments.length; i++) {
      final arg = arguments[i];
      if (arg.value is SpreadElement) {
        return _evalArgsTailAsync(
            pos, named ?? <String, Object?>{}, arguments, i, env, action);
      }
      final v = _evalExprFast(arg.value, env);
      if (v is Future<Object?>) {
        return v.then((val) {
          if (arg.name != null) {
            (named ??= <String, Object?>{})[arg.name!] = val;
          } else {
            pos.add(val);
          }
          return _evalArgsTailAsync(
              pos, named ?? <String, Object?>{}, arguments, i + 1, env, action);
        });
      }
      if (arg.name != null) {
        (named ??= <String, Object?>{})[arg.name!] = v;
      } else {
        pos.add(v);
      }
    }
    return action(pos, named ?? const <String, Object?>{});
  }

  Future<Object?> _evalArgsTailAsync(
    List<Object?> pos,
    Map<String, Object?> named,
    List<Argument> arguments,
    int startIndex,
    QudsEnvironment env,
    FutureOr<Object?> Function(List<Object?> pos, Map<String, Object?> named)
        action,
  ) async {
    for (var i = startIndex; i < arguments.length; i++) {
      final arg = arguments[i];
      if (arg.name != null) {
        named[arg.name!] = await _evalExprFast(arg.value, env);
      } else if (arg.value is SpreadElement) {
        final spread = arg.value as SpreadElement;
        final seq = await _evalExprFast(spread.operand, env);
        if (seq is QudsRecord) {
          pos.addAll(seq.positional);
          named.addAll(seq.named);
        } else if (seq is Iterable) {
          pos.addAll(seq);
        } else if (seq == null && spread.nullAware) {
          continue;
        } else {
          throw QudsRuntimeException(
              'Spread argument must be Iterable or Record.', spread.span);
        }
      } else {
        pos.add(await _evalExprFast(arg.value, env));
      }
    }
    final res = action(pos, named);
    return res is Future<Object?> ? await res : res;
  }
}
