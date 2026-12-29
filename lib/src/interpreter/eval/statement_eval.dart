part of '../evaluator.dart';

mixin _StatementEvalMixin on _QudsEvaluatorBase {
  /// Total AST steps executed in the current run.
  int get stepsExecuted => _steps;

  /// Executes a parsed Quds [Program] inside [env] (defaults to [globalEnv]).
  /// Returns the value of the final expression statement (if any).
  Future<Object?> executeProgram(
    Program program, {
    QudsEnvironment? env,
    bool resetBudget = true,
  }) async {
    final targetEnv = env ?? globalEnv;
    if (resetBudget) {
      _steps = 0;
      _nextCheckStep = yieldEveryNSteps > 0 ? yieldEveryNSteps : 4096;
      _lastYieldUs = 0;
      _stopped = false;
      _stopwatch = Stopwatch()..start();
    }
    try {
      return await executeBlock(
        program.statements,
        targetEnv,
        returnLastExpression: true,
        hoistDeclarations: true,
      );
    } on ReturnSignal catch (ret) {
      return ret.value;
    } on QudsThrownValue catch (thrown) {
      throw QudsRuntimeException(
        'Uncaught exception: ${qudsFormatValue(thrown.value)}',
        thrown.span,
        code: 'R200',
        stackFrames: thrown.stackFrames,
        cause: thrown.value,
      );
    } finally {
      if (resetBudget) {
        _stopwatch?.stop();
      }
    }
  }

  /// Executes a list of statements inside [env].
  Future<Object?> executeBlock(
    List<Statement> statements,
    QudsEnvironment env, {
    bool returnLastExpression = false,
    bool hoistDeclarations = false,
  }) async {
    if (onBeforeStatement == null &&
        (onBeforeCall == null || onBeforeCallRequiresCapabilityOnly) &&
        !statements.any((s) => s is DeferStatement)) {
      final res = _execBlockFast(
        statements,
        env,
        returnLastExpression: returnLastExpression,
        hoistDeclarations: hoistDeclarations,
      );
      return res is Future<Object?> ? await res : res;
    }

    if (hoistDeclarations) {
      _hoistFunctions(statements, env);
    }

    final deferred = <Expression>[];
    Object? lastValue;

    try {
      for (var i = 0; i < statements.length; i++) {
        final stmt = statements[i];
        final tickFut = _tick(stmt.span);
        if (tickFut != null) await tickFut;
        if (onBeforeStatement != null &&
            stmt is! FunctionDeclaration &&
            stmt is! SectionDeclaration) {
          await onBeforeStatement!(stmt, env);
        }

        if (stmt is DeferStatement) {
          deferred.add(stmt.expression);
          continue;
        }

        final val =
            await _execStatement(stmt, env, alreadyHoisted: hoistDeclarations);
        if (returnLastExpression && stmt is ExpressionStatement) {
          lastValue = val;
        }
      }
      return lastValue;
    } finally {
      for (final expr in deferred.reversed) {
        await _evalExpr(expr, env);
      }
    }
  }

// -------------------------------------------------------------------------
  // Statements
  // -------------------------------------------------------------------------

  Future<Object?> _execStatement(
    Statement stmt,
    QudsEnvironment env, {
    bool alreadyHoisted = false,
    String? activeLabel,
  }) async {
    switch (stmt) {
      case ExpressionStatement(:final expression):
        return _evalExpr(expression, env);

      case Binding():
        await _execBinding(stmt, env);
        return null;

      case FunctionDeclaration():
        if (_hasRuntimeDecorators(stmt.annotations)) {
          if (stmt.isAsync && !allowAsync) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.featureDisabled,
              'Async function `${stmt.name}` is disabled by the active execution policy.',
              stmt.span,
              stackFrames: stackFrames,
            );
          }
          final rawFn = QudsUserFunction(
            name: stmt.name,
            parameters: stmt.parameters,
            body: stmt.body,
            expressionBody: stmt.expressionBody,
            isAsync: stmt.isAsync,
            generator: stmt.generator,
            returnType: stmt.returnType ?? '',
            closure: env,
            span: stmt.span,
            isDecorator: stmt.isDecorator,
            memoizeMaxSize: parseMemoizeMaxSize(stmt.annotations),
            requires: stmt.requires,
            ensures: stmt.ensures,
          );
          final wrappers =
              await _resolveRuntimeDecorators(stmt.annotations, env);
          final wrapped = await _applyCallableDecorators(wrappers, rawFn);
          env.define(stmt.name, wrapped);
        } else if (!alreadyHoisted) {
          _registerFunctionDeclaration(stmt, env);
        }
        return null;

      case ReturnStatement(:final value):
        final result = value == null ? null : await _evalExpr(value, env);
        throw ReturnSignal(result);

      case ResultStatement(:final value):
        final result = await _evalExpr(value, env);
        throw ResultSignal(result);

      case IfStatement(:final condition, :final thenBody, :final elseBody):
        final cond =
            _expectBool(await _evalExpr(condition, env), condition.span);
        if (cond) {
          await executeBlock(thenBody, env.child(), hoistDeclarations: true);
        } else if (elseBody.isNotEmpty) {
          await executeBlock(elseBody, env.child(), hoistDeclarations: true);
        }
        return null;

      case IfLetStatement(
          :final name,
          :final value,
          :final thenBody,
          :final elseBody
        ):
        final v = await _evalExpr(value, env);
        if (v != null) {
          final child = env.child()..define(name, v);
          await executeBlock(thenBody, child, hoistDeclarations: true);
        } else if (elseBody.isNotEmpty) {
          await executeBlock(elseBody, env.child(), hoistDeclarations: true);
        }
        return null;

      case WhenStatement(:final condition, :final body):
        if (_expectBool(await _evalExpr(condition, env), condition.span)) {
          await executeBlock(body, env.child(), hoistDeclarations: true);
        }
        return null;

      case GuardStatement(:final condition, :final elseBody):
        if (!_expectBool(await _evalExpr(condition, env), condition.span)) {
          await executeBlock(elseBody, env.child(), hoistDeclarations: true);
        }
        return null;

      case GuardedStatement(
          :final statement,
          :final condition,
          :final letName,
          :final pattern,
          :final alternate
        ):
        Future<Object?> execAlternate() async {
          if (alternate == null) return null;
          return switch (statement) {
            ReturnStatement() =>
              throw ReturnSignal(await _evalExpr(alternate, env)),
            Binding() => _execStatement(
                Binding(
                  statement.name,
                  statement.mode,
                  statement.type,
                  statement.operator,
                  alternate,
                  statement.span,
                  open: statement.open,
                ),
                env,
                activeLabel: activeLabel,
              ),
            IndexAssignment(:final target, :final operator) => _execStatement(
                IndexAssignment(target, operator, alternate, statement.span),
                env,
                activeLabel: activeLabel,
              ),
            MemberAssignment(:final object, :final name, :final operator) =>
              _execStatement(
                MemberAssignment(
                    object, name, operator, alternate, statement.span),
                env,
                activeLabel: activeLabel,
              ),
            BreakStatement(:final label) => throw BreakSignal(
                label: label,
                value: await _evalExpr(alternate, env),
                hasValue: true,
              ),
            ThrowStatement() => _execStatement(
                ThrowStatement(alternate, statement.span),
                env,
                activeLabel: activeLabel,
              ),
            ExpressionStatement(
              expression: CallExpression(
                :final callee,
                :final arguments,
                :final span,
              )
            )
                when arguments.length == 1 &&
                    arguments.single.name == null &&
                    arguments.single.value is! SpreadElement =>
              _execStatement(
                ExpressionStatement(
                  CallExpression(
                    callee,
                    [Argument(null, alternate, alternate.span)],
                    span,
                  ),
                  statement.span,
                ),
                env,
                activeLabel: activeLabel,
              ),
            _ => null,
          };
        }

        if (letName != null) {
          final v = await _evalExpr(condition, env);
          if (v != null) {
            final child = env.child()..define(letName, v);
            return _execStatement(statement, child, activeLabel: activeLabel);
          }
          return execAlternate();
        }
        if (pattern != null) {
          final v = await _evalExpr(condition, env);
          final child = env.child();
          if (await _matchPattern(pattern, v, child, stmt.span)) {
            return _execStatement(statement, child, activeLabel: activeLabel);
          }
          return execAlternate();
        }
        if (_expectBool(await _evalExpr(condition, env), condition.span)) {
          return _execStatement(statement, env, activeLabel: activeLabel);
        }
        return execAlternate();

      case LabelStatement(:final name, :final statement):
        return _execStatement(statement, env, activeLabel: name);

      case WhileStatement():
        await _execWhile(stmt, env, label: activeLabel);
        return null;

      case ForStatement():
        await _execFor(stmt, env, label: activeLabel);
        return null;

      case CForStatement():
        await _execCFor(stmt, env, label: activeLabel);
        return null;

      case RepeatStatement():
        await _execRepeat(stmt, env, label: activeLabel);
        return null;

      case BreakStatement(:final label, :final value):
        final val = value == null ? null : await _evalExpr(value, env);
        throw BreakSignal(label: label, value: val, hasValue: value != null);

      case ContinueStatement(:final label):
        throw ContinueSignal(label: label);

      case IndexAssignment(:final target, :final operator, :final value):
        await _execIndexAssignment(target, operator, value, env, stmt.span);
        return null;

      case MemberAssignment(
          :final object,
          :final name,
          :final operator,
          :final value
        ):
        await _execMemberAssignment(
            object, name, operator, value, env, stmt.span);
        return null;

      case ParallelAssignment(:final targets, :final values):
        await _execParallelAssignment(targets, values, env, stmt.span);
        return null;

      case RequireStatement(
          :final condition,
          :final message,
          :final kind,
          :final source
        ):
        final ok = _expectBool(await _evalExpr(condition, env), condition.span);
        if (!ok) {
          final msg = message != null
              ? qudsFormatValue(await _evalExpr(message, env))
              : '$kind failed${source != null ? ': $source' : ''}';
          throw QudsThrownValue(
              kind == 'require' ? ArgumentError(msg) : StateError(msg),
              stmt.span,
              stackFrames);
        }
        return null;

      case ImportDeclaration():
        if (!allowImports) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            'Imports (`use ${stmt.uri}`) are disabled by the active execution policy.',
            stmt.span,
            stackFrames: stackFrames,
          );
        }
        if (onImport != null) {
          await onImport!(stmt, env);
        } else {
          throw QudsRuntimeException(
            'Import `${stmt.uri}` is not available in bare evaluator mode (use QudsSession).',
            stmt.span,
            code: 'E900',
            stackFrames: stackFrames,
          );
        }
        return null;

      case SectionDeclaration():
      case AliasDeclaration():
      case PartDirective():
      case AnnotationDeclaration():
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

      case ExtensionDeclaration():
        registerExtension(stmt, env);
        return null;

      case TryStatement():
        await _execTry(stmt, env);
        return null;

      case ThrowStatement(:final value):
        if (!allowExceptions) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            'Throwing exceptions is disabled by the active execution policy.',
            stmt.span,
            stackFrames: stackFrames,
          );
        }
        final v = await _evalExpr(value, env);
        throw QudsThrownValue(v, stmt.span, stackFrames);

      case RethrowStatement():
        if (_thrownStack.isEmpty) {
          throw QudsRuntimeException(
              '`rethrow` is only valid inside a `catch` block.', stmt.span);
        }
        throw QudsThrownValue(_thrownStack.last, stmt.span, stackFrames);

      case ClassDeclaration():
        if (!allowClasses) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            'Class declarations (`${stmt.name}`) are disabled by the active execution policy.',
            stmt.span,
            stackFrames: stackFrames,
          );
        }
        await _execClassDeclaration(stmt, env);
        return null;

      case MatchStatement(:final value, :final arms):
        final scrutinee = await _evalExpr(value, env);
        var matchedIdx = -1;
        QudsEnvironment? matchedEnv;
        for (var i = 0; i < arms.length; i++) {
          final arm = arms[i];
          final armEnv = env.child();
          if (await _matchPattern(arm.pattern, scrutinee, armEnv, stmt.span)) {
            if (arm.guard != null &&
                !_expectBool(
                    await _evalExpr(arm.guard!, armEnv), arm.guard!.span)) {
              continue;
            }
            matchedIdx = i;
            matchedEnv = armEnv;
            break;
          }
        }
        while (matchedIdx >= 0) {
          final arm = arms[matchedIdx];
          final armEnv = matchedEnv ?? env.child();
          matchedEnv = null;
          try {
            await executeBlock(arm.body, armEnv, hoistDeclarations: true);
            break;
          } on ContinueSignal catch (sig) {
            if (sig.label != null) {
              final targetIdx = arms.indexWhere((a) => a.label == sig.label);
              if (targetIdx >= 0) {
                matchedIdx = targetIdx;
                continue;
              }
            }
            rethrow;
          }
        }
        return null;

      case IfCaseStatement(
          :final scrutinee,
          :final pattern,
          :final guard,
          :final body,
          :final elseBody
        ):
        final v = await _evalExpr(scrutinee, env);
        final child = env.child();
        final matched = await _matchPattern(pattern, v, child, stmt.span) &&
            (guard == null ||
                _expectBool(await _evalExpr(guard, child), guard.span));
        if (matched) {
          await executeBlock(body, child, hoistDeclarations: true);
        } else if (elseBody.isNotEmpty) {
          await executeBlock(elseBody, env.child(), hoistDeclarations: true);
        }
        return null;

      case DestructureStatement(
          :final pattern,
          :final value,
          :final elseBody,
          :final mutable,
          :final declareNew,
        ):
        final v = await _evalExpr(value, env);
        final matched = await _matchPattern(pattern, v, env, stmt.span,
            mutableBindings: mutable,
            assignExisting: !declareNew && elseBody == null && !mutable);
        if (!matched) {
          if (elseBody != null && elseBody.isNotEmpty) {
            await executeBlock(elseBody, env.child(), hoistDeclarations: true);
          } else {
            throw QudsRuntimeException(
              'Destructuring pattern did not match value `${qudsFormatValue(v)}`.',
              stmt.span,
            );
          }
        }
        return null;

      case UsingStatement(:final name, :final value, :final body):
        final resource = await _evalExpr(value, env);
        if (resource is QudsContextManagerHandle) {
          final child = env.child()..define(name, resource.value);
          try {
            await executeBlock(body, child, hoistDeclarations: true);
          } finally {
            await resource.closeFn();
          }
          return null;
        }
        final child = env.child()..define(name, resource);
        try {
          await executeBlock(body, child, hoistDeclarations: true);
        } finally {
          await _tryCloseResource(resource, stmt.span);
        }
        return null;

      case DeferStatement():
        return null;

      case TestDeclaration(:final body):
        await executeBlock(body, env.child(), hoistDeclarations: true);
        return null;

      case ConfigDeclaration(:final name, :final value):
        final v = value == null ? null : await _evalExpr(value, env);
        final parts = name.split('.');
        if (parts.length == 1) {
          env.define(name, v);
        } else {
          final rootName = parts.first;
          QudsNamespace current;
          final existing = env.resolveSlot(rootName)?.value;
          if (existing is QudsNamespace) {
            current = existing;
          } else {
            current = QudsNamespace(rootName, {});
            env.define(rootName, current);
          }
          for (var i = 1; i < parts.length - 1; i++) {
            final seg = parts[i];
            final next = current.members[seg];
            if (next is QudsNamespace) {
              current = next;
            } else {
              final child = QudsNamespace(seg, {});
              current.members[seg] = child;
              current = child;
            }
          }
          current.members[parts.last] = v;
        }
        return null;

      case LockStatement(:final body):
        await executeBlock(body, env.child(), hoistDeclarations: true);
        return null;

      case OnceStatement(:final body):
        if (_executedOnceSites.add(identityHashCode(stmt))) {
          await executeBlock(body, env.child(), hoistDeclarations: true);
        }
        return null;

      case YieldStatement(:final value, :final star):
        if (_cmYieldStack.isNotEmpty) {
          final v = await _evalExpr(value, env);
          final (yielded, resume) = _cmYieldStack.last;
          if (!yielded.isCompleted) {
            yielded.complete(v);
            await resume.future;
          }
          return null;
        }
        if (_yieldStack.isEmpty) {
          throw QudsRuntimeException(
            '`yield` is only valid inside a `sync*` or `async*` generator.',
            stmt.span,
          );
        }
        final v = await _evalExpr(value, env);
        if (star && v is Iterable) {
          _yieldStack.last.addAll(v);
        } else {
          _yieldStack.last.add(v);
        }
        return null;

      case TaskGroupStatement(:final children):
        for (final child in children) {
          if (child is Statement) {
            await _execStatement(child, env);
          } else if (child is Expression) {
            final res = await _evalExpr(child, env);
            if (res is QudsFuture) {
              await res.future;
            }
          }
        }
        return null;

      case WatchStatement(:final value, :final body):
        final initial = await _evalExpr(value, env);
        _watchers.add(_QudsWatchEntry(value, body, env, initial));
        return null;

      case BatchStatement(:final body):
        _batchDepth++;
        try {
          await executeBlock(body, env, hoistDeclarations: true);
        } finally {
          _batchDepth--;
          if (_batchDepth == 0 && _watchersDirty) {
            _watchersDirty = false;
            await _flushReactive();
          }
        }
        return null;

      case RaiseStatement(:final name, :final arguments):
        Object? channel;
        final thisVal = env.resolveSlot('this')?.value;
        if (thisVal is QudsInstance && thisVal.fields.containsKey(name)) {
          channel = thisVal.fields[name];
        } else {
          channel = env.resolveSlot(name)?.value;
        }
        if (channel is! QudsEventChannel) {
          throw QudsRuntimeException('Undefined event `$name`.', stmt.span);
        }
        final pos = <Object?>[];
        final named = <String, Object?>{};
        for (final arg in arguments) {
          final v = await _evalExpr(arg.value, env);
          if (arg.name != null) {
            named[arg.name!] = v;
          } else {
            pos.add(v);
          }
        }
        for (final listener in List<QudsCallable>.from(channel.listeners)) {
          await invokeCallable(listener, pos, named, stmt.span);
        }
        return null;
    }
  }

  Future<Object?> _execWhile(
    WhileStatement stmt,
    QudsEnvironment env, {
    String? label,
  }) async {
    var index = 0;
    var broke = false;
    Object? breakValue;

    while (true) {
      await _tick(stmt.span);
      if (maxLoopIterations != null && index >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      final iterEnv = env.child();
      if (stmt.letName != null) {
        final v = await _evalExpr(stmt.condition, env);
        if (v == null) break;
        iterEnv.define(stmt.letName!, v);
      } else if (stmt.pattern != null) {
        final v = await _evalExpr(stmt.condition, env);
        if (!await _matchPattern(stmt.pattern!, v, iterEnv, stmt.span)) break;
      } else {
        final ok = _expectBool(
            await _evalExpr(stmt.condition, env), stmt.condition.span);
        if (!ok) break;
      }

      iterEnv.define(
        r'$',
        QudsLoopContext(index: index, first: index == 0, last: false),
      );
      try {
        await executeBlock(stmt.body, iterEnv, hoistDeclarations: true);
      } on ContinueSignal catch (sig) {
        if (sig.label != null && sig.label != label) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null && sig.label != label) rethrow;
        broke = true;
        breakValue = sig.value;
        break;
      }
      index++;
    }

    if (!broke && stmt.elseBody.isNotEmpty) {
      await executeBlock(stmt.elseBody, env.child(), hoistDeclarations: true);
    }
    return broke ? breakValue : null;
  }

  Future<Object?> _execFor(
    ForStatement stmt,
    QudsEnvironment env, {
    String? label,
  }) async {
    final iterableVal = await _evalExpr(stmt.iterable, env);
    Iterable<Object?> items;
    if (iterableVal is QudsRange) {
      if (stmt.step != null) {
        final stepVal =
            _expectInt(await _evalExpr(stmt.step!, env), stmt.step!.span);
        if (stepVal == 0) {
          throw QudsRuntimeException(
              'For-loop step cannot be 0.', stmt.step!.span);
        }
        items = iterableVal.withStep(stepVal);
      } else {
        items = iterableVal;
      }
    } else if (iterableVal is QudsTypedBuffer) {
      items = iterableVal.elements;
    } else if (iterableVal is Map) {
      items = iterableVal.entries;
    } else if (iterableVal is Iterable) {
      items = iterableVal;
    } else if (iterableVal is String) {
      items = iterableVal.split('');
    } else {
      throw QudsRuntimeException(
        'Cannot iterate over value of type `${qudsTypeName(iterableVal)}`.',
        stmt.iterable.span,
      );
    }

    final material = items.toList();
    _checkCollectionSize(material.length, stmt.iterable.span);

    var broke = false;
    Object? breakValue;
    for (var i = 0; i < material.length; i++) {
      await _tick(stmt.span);
      if (maxLoopIterations != null && i >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      final item = material[i];
      final iterEnv = env.child();
      if (stmt.index != null) {
        if (item is QudsRecord && item.positional.length >= 2) {
          iterEnv.define(stmt.index!, item.positional[0]);
          iterEnv.define(stmt.name, item.positional[1]);
        } else if (item is MapEntry) {
          iterEnv.define(stmt.index!, item.key);
          iterEnv.define(stmt.name, item.value);
        } else {
          iterEnv.define(stmt.index!, i);
          iterEnv.define(stmt.name, item);
        }
      } else {
        iterEnv.define(stmt.name, item);
      }
      final ctxItem = _loopContextItem(stmt, item);
      iterEnv.define(
        r'$',
        QudsLoopContext(
          index: i,
          count: material.length,
          first: i == 0,
          last: i == material.length - 1,
          item: ctxItem,
          hasItem: true,
          prev: i > 0 ? _loopContextItem(stmt, material[i - 1]) : null,
          next: i + 1 < material.length
              ? _loopContextItem(stmt, material[i + 1])
              : null,
        ),
      );
      try {
        await executeBlock(stmt.body, iterEnv, hoistDeclarations: true);
      } on ContinueSignal catch (sig) {
        if (sig.label != null && sig.label != label) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null && sig.label != label) rethrow;
        broke = true;
        breakValue = sig.value;
        break;
      }
    }

    if (!broke && stmt.elseBody.isNotEmpty) {
      await executeBlock(stmt.elseBody, env.child(), hoistDeclarations: true);
    }
    return broke ? breakValue : null;
  }

  Future<Object?> _execCFor(
    CForStatement stmt,
    QudsEnvironment env, {
    String? label,
  }) async {
    final loopEnv = env.child();
    await _execStatement(stmt.init, loopEnv);
    var index = 0;
    var broke = false;
    Object? breakValue;

    while (true) {
      await _tick(stmt.span);
      if (maxLoopIterations != null && index >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      if (!_expectBool(
          await _evalExpr(stmt.condition, loopEnv), stmt.condition.span)) {
        break;
      }
      final iterEnv = loopEnv.child()
        ..define(
          r'$',
          QudsLoopContext(index: index, first: index == 0, last: false),
        );
      try {
        await executeBlock(stmt.body, iterEnv, hoistDeclarations: true);
      } on ContinueSignal catch (sig) {
        if (sig.label != null && sig.label != label) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null && sig.label != label) rethrow;
        broke = true;
        breakValue = sig.value;
        break;
      }
      if (stmt.step != null) {
        await _evalExpr(stmt.step!, loopEnv);
      }
      index++;
    }

    if (!broke && stmt.elseBody.isNotEmpty) {
      await executeBlock(stmt.elseBody, env.child(), hoistDeclarations: true);
    }
    return broke ? breakValue : null;
  }

  Future<void> _execIndexAssignment(
    IndexExpression target,
    String operator,
    Expression valueExpr,
    QudsEnvironment env,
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
    final container = await _evalExpr(target.object, env);
    final index = await _evalExpr(target.index, env);
    Object? newValue;
    if (operator == '=') {
      newValue = await _evalExpr(valueExpr, env);
    } else if (operator == '??=') {
      final existing = await _evalIndexRead(container, index, span);
      if (existing != null) return;
      newValue = await _evalExpr(valueExpr, env);
    } else {
      final existing = await _evalIndexRead(container, index, span);
      final rhs = await _evalExpr(valueExpr, env);
      final baseOp = operator.substring(0, operator.length - 1);
      newValue = await _applyBinaryOp(existing, baseOp, rhs, span);
    }

    if (container is QudsTypedBuffer) {
      final idx = _expectInt(index, target.index.span);
      container.setAt(idx, newValue, span);
      return;
    }
    if (container is List) {
      final idx = _expectInt(index, target.index.span);
      final resolved = idx < 0 ? container.length + idx : idx;
      if (resolved < 0 || resolved >= container.length) {
        throw QudsRuntimeException(
            'List index $idx out of range (length ${container.length}).', span);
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
        'Cannot index-assign value of type `${qudsTypeName(container)}`.',
        span);
  }

  Future<void> _execParallelAssignment(
    List<Pattern> targets,
    List<Expression> values,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    // Evaluate ALL right-hand expressions left-to-right first!
    final evaluated = <Object?>[];
    for (final expr in values) {
      evaluated.add(await _evalExpr(expr, env));
    }
    List<Object?> items;
    if (evaluated.length == 1 && targets.length > 1) {
      final single = evaluated.first;
      if (single is QudsRecord) {
        items = single.positional;
      } else if (single is List) {
        items = single;
      } else {
        throw QudsRuntimeException(
            'Cannot unpack `${qudsTypeName(single)}` into ${targets.length} targets.',
            span);
      }
    } else {
      items = evaluated;
    }
    if (items.length < targets.length) {
      throw QudsRuntimeException(
          'Expected ${targets.length} values in parallel assignment, got ${items.length}.',
          span);
    }
    for (var i = 0; i < targets.length; i++) {
      final pat = targets[i];
      if (pat is BindingPattern) {
        final mode = pat.shadow ? BindingMode.shadow : BindingMode.inferred;
        env.bind(pat.name, mode, items[i], pat.span,
            allowMutation: allowMutation);
      } else {
        final ok = await _matchPattern(pat, items[i], env, span);
        if (!ok) {
          throw QudsRuntimeException(
              'Parallel assignment pattern did not match.', pat.span);
        }
      }
    }
  }

  Future<void> _execTry(TryStatement stmt, QudsEnvironment env) async {
    var threw = false;
    try {
      await executeBlock(stmt.body, env.child(), hoistDeclarations: true);
    } on QudsPolicyViolationException {
      rethrow; // Policy violations can NEVER be swallowed by user `catch`!
    } on ReturnSignal {
      rethrow;
    } on BreakSignal {
      rethrow;
    } on ContinueSignal {
      rethrow;
    } on ResultSignal {
      rethrow;
    } on PropagateErrorSignal {
      rethrow;
    } catch (err) {
      threw = true;
      final thrownObj = err is QudsThrownValue ? err.value : err;
      var handled = false;
      for (final clause in stmt.catches) {
        if (clause.type != null && !_matchesType(thrownObj, clause.type!)) {
          continue;
        }
        handled = true;
        final catchEnv = env.child()..define(clause.name, thrownObj);
        if (clause.trace != null) {
          final traceText = stackFrames.reversed.map((f) => '$f').join('\n');
          catchEnv.define(clause.trace!, traceText);
        }
        _thrownStack.add(thrownObj);
        try {
          await executeBlock(clause.body, catchEnv, hoistDeclarations: true);
        } finally {
          _thrownStack.removeLast();
        }
        break;
      }
      if (!handled) rethrow;
    } finally {
      if (stmt.finallyBody.isNotEmpty) {
        await executeBlock(stmt.finallyBody, env.child(),
            hoistDeclarations: true);
      }
    }
    if (!threw && stmt.elseBody.isNotEmpty) {
      await executeBlock(stmt.elseBody, env.child(), hoistDeclarations: true);
    }
  }

  /// Formats [value] for string output, invoking user-defined `toString()` on
  /// [QudsInstance] when present to match compiled Dart VM behavior.
  FutureOr<String> formatValueForOutput(Object? value, SourceSpan span) {
    if (value is String) return value;
    if (value is QudsInstance) {
      final toStr = value.qudsClass.lookupMethod('toString');
      if (toStr != null && toStr.parameters.isEmpty) {
        final res = _invokeUserFunctionFast(
            toStr.bind(value), const [], const {}, span);
        if (res is Future<Object?>) {
          return res.then(qudsFormatValue);
        }
        return qudsFormatValue(res);
      }
    }
    return qudsFormatValue(value);
  }

  List<String> _extensionKeysFor(Object receiver) {
    final keys = <String>[];
    if (receiver is QudsInstance) {
      QudsClass? cur = receiver.qudsClass;
      while (cur != null) {
        keys.add(cur.name);
        for (final m in cur.mixins) {
          keys.add(m.name);
        }
        for (final iface in cur.declaration.interfaces) {
          keys.add(_baseTypeName(iface));
        }
        cur = cur.superclass;
      }
    } else if (receiver is List) {
      keys.addAll(['List', 'Iterable']);
    } else if (receiver is Map) {
      keys.add('Map');
    } else if (receiver is Set) {
      keys.addAll(['Set', 'Iterable']);
    } else if (receiver is String) {
      keys.addAll(['String', 'Pattern']);
    } else if (receiver is int) {
      keys.addAll(['int', 'num']);
    } else if (receiver is double) {
      keys.addAll(['double', 'num']);
    } else if (receiver is RegExpMatch) {
      keys.addAll(['RegExpMatch', 'Match']);
    } else if (receiver is Match) {
      keys.add('Match');
    } else if (receiver is RegExp) {
      keys.addAll(['RegExp', 'Pattern']);
    } else if (receiver is Iterable) {
      keys.add('Iterable');
    }
    keys.addAll(['Object', 'dynamic']);
    return keys;
  }

  Future<Object?> _execBlockAsyncAfterStmt(
    Future<Object?> pending,
    Statement stmt,
    List<Statement> statements,
    int index,
    QudsEnvironment env, {
    required bool returnLastExpression,
    required bool hoistDeclarations,
    required Object? lastValue,
  }) async {
    final val = await pending;
    var nextLast = lastValue;
    if (returnLastExpression && stmt is ExpressionStatement) {
      nextLast = val;
    }
    return _execBlockAsyncTail(
      statements,
      index + 1,
      env,
      returnLastExpression: returnLastExpression,
      hoistDeclarations: hoistDeclarations,
      lastValue: nextLast,
      yieldFirst: false,
    );
  }

  Future<Object?> _execBlockAsyncTail(
    List<Statement> statements,
    int startIndex,
    QudsEnvironment env, {
    required bool returnLastExpression,
    required bool hoistDeclarations,
    required Object? lastValue,
    required bool yieldFirst,
  }) async {
    if (yieldFirst) {
      await Future<void>.delayed(Duration.zero);
    }
    var currentLast = lastValue;
    for (var i = startIndex; i < statements.length; i++) {
      final stmt = statements[i];
      if (i > startIndex || !yieldFirst) {
        final tickFut = _tick(stmt.span);
        if (tickFut != null) await tickFut;
      }
      final res =
          _execStatementFast(stmt, env, alreadyHoisted: hoistDeclarations);
      final val = res is Future<Object?> ? await res : res;
      if (returnLastExpression && stmt is ExpressionStatement) {
        currentLast = val;
      }
    }
    return currentLast;
  }

  @pragma('vm:prefer-inline')
  Object? _coerceForList(List container, Object? value) {
    if (container is List<double> && value is int) return value.toDouble();
    return value;
  }

  Future<Object?> _execWhileAsyncAfterCond(
    WhileStatement stmt,
    QudsEnvironment env,
    int index,
    Future<Object?> condFuture,
  ) async {
    final c = await condFuture;
    if (!_expectBool(c, stmt.condition.span)) {
      if (stmt.elseBody.isNotEmpty) {
        await executeBlock(stmt.elseBody, env.child(), hoistDeclarations: true);
      }
      return null;
    }
    final iterEnv = env.child()
      ..define(
        r'$',
        QudsLoopContext(
            index: index, count: -1, first: index == 0, last: false),
      );
    try {
      await executeBlock(stmt.body, iterEnv, hoistDeclarations: true);
    } on ContinueSignal catch (sig) {
      if (sig.label != null) rethrow;
    } on BreakSignal catch (sig) {
      if (sig.label != null) rethrow;
      return sig.value;
    }
    return _execWhileAsyncTail(stmt, env, index + 1, yieldFirst: false);
  }

  Future<Object?> _execWhileAsyncAfterBody(
    WhileStatement stmt,
    QudsEnvironment env,
    int index,
    Future<Object?> bodyFuture,
  ) async {
    try {
      await bodyFuture;
    } on ContinueSignal catch (sig) {
      if (sig.label != null) rethrow;
    } on BreakSignal catch (sig) {
      if (sig.label != null) rethrow;
      return sig.value;
    }
    return _execWhileAsyncTail(stmt, env, index + 1, yieldFirst: false);
  }

  Future<Object?> _execWhileAsyncTail(
    WhileStatement stmt,
    QudsEnvironment env,
    int startIndex, {
    required bool yieldFirst,
  }) async {
    if (yieldFirst) {
      await Future<void>.delayed(Duration.zero);
    }
    var index = startIndex;
    while (true) {
      if (index > startIndex || !yieldFirst) {
        final t = _tick(stmt.span);
        if (t != null) await t;
      }
      if (maxLoopIterations != null && index >= maxLoopIterations!) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.loopLimit,
          'Loop exceeded maximum iteration limit ($maxLoopIterations).',
          stmt.span,
          stackFrames: stackFrames,
        );
      }
      final cond = await _evalExprFast(stmt.condition, env);
      if (!_expectBool(cond, stmt.condition.span)) break;
      final iterEnv = env.child()
        ..define(
          r'$',
          QudsLoopContext(
              index: index, count: -1, first: index == 0, last: false),
        );
      try {
        final r = _execBlockFast(stmt.body, iterEnv, hoistDeclarations: true);
        if (r is Future<Object?>) await r;
      } on ContinueSignal catch (sig) {
        if (sig.label != null) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null) rethrow;
        return sig.value;
      }
      index++;
    }
    if (stmt.elseBody.isNotEmpty) {
      final r =
          _execBlockFast(stmt.elseBody, env.child(), hoistDeclarations: true);
      if (r is Future<Object?>) await r;
    }
    return null;
  }

  List<Object?> _materializeForIterable(
      Object? iterableVal, Object? stepVal, ForStatement stmt) {
    List<Object?> material;
    if (iterableVal is QudsRange) {
      if (stmt.step != null) {
        final stepInt = _expectInt(stepVal, stmt.step!.span);
        if (stepInt == 0) {
          throw QudsRuntimeException(
              'For-loop step cannot be 0.', stmt.step!.span);
        }
        material = iterableVal.withStep(stepInt).toList();
      } else {
        material = iterableVal.toList();
      }
    } else if (iterableVal is QudsTypedBuffer) {
      material = List<Object?>.from(iterableVal.elements);
    } else if (iterableVal is List) {
      material = List<Object?>.from(iterableVal);
    } else if (iterableVal is Map) {
      material = iterableVal.entries.toList();
    } else if (iterableVal is Iterable) {
      material = iterableVal.toList();
    } else if (iterableVal is String) {
      material = iterableVal.split('');
    } else {
      throw QudsRuntimeException(
        'Cannot iterate over value of type `${qudsTypeName(iterableVal)}`.',
        stmt.iterable.span,
      );
    }
    _checkCollectionSize(material.length, stmt.iterable.span);
    return material;
  }

  Object? _loopContextItem(ForStatement stmt, Object? raw) {
    if (stmt.index != null) {
      if (raw is QudsRecord && raw.positional.length >= 2) {
        return raw.positional[1];
      }
      if (raw is MapEntry) {
        return raw.value;
      }
    }
    return raw;
  }

  QudsEnvironment _buildForIterEnv(
    ForStatement stmt,
    QudsEnvironment env,
    List<Object?> material,
    int i,
  ) {
    final item = material[i];
    final iterEnv = env.child();
    if (stmt.index != null) {
      if (item is QudsRecord && item.positional.length >= 2) {
        iterEnv.define(stmt.index!, item.positional[0]);
        iterEnv.define(stmt.name, item.positional[1]);
      } else if (item is MapEntry) {
        iterEnv.define(stmt.index!, item.key);
        iterEnv.define(stmt.name, item.value);
      } else {
        iterEnv.define(stmt.index!, i);
        iterEnv.define(stmt.name, item);
      }
    } else {
      iterEnv.define(stmt.name, item);
    }
    final ctxItem = _loopContextItem(stmt, item);
    iterEnv.define(
      r'$',
      QudsLoopContext(
        index: i,
        count: material.length,
        first: i == 0,
        last: i == material.length - 1,
        item: ctxItem,
        hasItem: true,
        prev: i > 0 ? _loopContextItem(stmt, material[i - 1]) : null,
        next: i + 1 < material.length
            ? _loopContextItem(stmt, material[i + 1])
            : null,
      ),
    );
    return iterEnv;
  }

  Future<Object?> _execForAsyncAfterBody(
    ForStatement stmt,
    QudsEnvironment env,
    List<Object?> material,
    int index,
    Future<Object?> bodyFuture,
  ) async {
    try {
      await bodyFuture;
    } on ContinueSignal catch (sig) {
      if (sig.label != null) rethrow;
    } on BreakSignal catch (sig) {
      if (sig.label != null) rethrow;
      return sig.value;
    }
    return _execForAsyncTail(stmt, env, material, index + 1, yieldFirst: false);
  }

  Future<Object?> _execForAsyncTail(
    ForStatement stmt,
    QudsEnvironment env,
    List<Object?> material,
    int startIndex, {
    required bool yieldFirst,
  }) async {
    if (yieldFirst) {
      await Future<void>.delayed(Duration.zero);
    }
    for (var i = startIndex; i < material.length; i++) {
      if (i > startIndex || !yieldFirst) {
        final t = _tick(stmt.span);
        if (t != null) await t;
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
        if (r is Future<Object?>) await r;
      } on ContinueSignal catch (sig) {
        if (sig.label != null) rethrow;
      } on BreakSignal catch (sig) {
        if (sig.label != null) rethrow;
        return sig.value;
      }
    }
    if (stmt.elseBody.isNotEmpty) {
      final r =
          _execBlockFast(stmt.elseBody, env.child(), hoistDeclarations: true);
      if (r is Future<Object?>) await r;
    }
    return null;
  }

  void _registerUnit(UnitDeclaration stmt, QudsEnvironment env) {
    final isInt = stmt.underlyingType == 'int';
    final factors = <String, num>{};
    String? baseScaleName;

    num evalFactor(Expression expr) {
      switch (expr) {
        case Literal(:final value):
          if (value is num) return value;
          throw QudsRuntimeException(
              'Unit scale factor must be numeric.', expr.span);
        case Identifier(:final name):
          final found = factors[name];
          if (found == null) {
            throw QudsRuntimeException(
                'Unknown unit scale `$name` in factor.', expr.span);
          }
          return found;
        case UnaryExpression(:final operator, :final operand):
          final v = evalFactor(operand);
          return operator == '-' ? -v : v;
        case BinaryExpression(:final left, :final operator, :final right):
          final l = evalFactor(left);
          final r = evalFactor(right);
          return switch (operator) {
            '*' => (isInt && l is int && r is int)
                ? l * r
                : l.toDouble() * r.toDouble(),
            '/' => l.toDouble() / r.toDouble(),
            '~/' => l ~/ r,
            '+' => (isInt && l is int && r is int)
                ? l + r
                : l.toDouble() + r.toDouble(),
            '-' => (isInt && l is int && r is int)
                ? l - r
                : l.toDouble() - r.toDouble(),
            _ => throw QudsRuntimeException(
                'Unsupported operator `$operator` in unit factor.', expr.span),
          };
        default:
          throw QudsRuntimeException(
              'Unit scale factor must be a constant expression.', expr.span);
      }
    }

    for (final scale in stmt.scales) {
      final raw = evalFactor(scale.factorExpr);
      final num factor = isInt ? raw.toInt() : raw.toDouble();
      factors[scale.name] = factor;
      if (factor == 1) baseScaleName ??= scale.name;
    }
    final unitType = QudsUnitType(
      name: stmt.name,
      underlyingType: stmt.underlyingType,
      baseScaleName: baseScaleName ?? stmt.scales.first.name,
      factors: factors,
    );
    _units[stmt.name] = unitType;
    env.define(stmt.name, unitType);

    if (stmt.formulaLeft != null &&
        stmt.formulaOp != null &&
        stmt.formulaRight != null) {
      final l = stmt.formulaLeft!;
      final op = stmt.formulaOp!;
      final r = stmt.formulaRight!;
      if (op == '/') {
        _compoundUnitRules[(l, '/', r)] = stmt.name;
        _compoundUnitRules[(stmt.name, '*', r)] = l;
        _compoundUnitRules[(r, '*', stmt.name)] = l;
        _compoundUnitRules[(l, '/', stmt.name)] = r;
      } else {
        _compoundUnitRules[(l, '*', r)] = stmt.name;
        if (l != r) _compoundUnitRules[(r, '*', l)] = stmt.name;
        final divOp = isInt ? '~/' : '/';
        _compoundUnitRules[(stmt.name, divOp, l)] = r;
        if (l != r) _compoundUnitRules[(stmt.name, divOp, r)] = l;
      }
    }
  }

  @override
  void _registerBijection(BijectionDeclaration stmt, QudsEnvironment env) {
    (Object, String) evalConst(Expression expr) {
      switch (expr) {
        case Literal(:final value):
          if (value is int) return (value, 'int');
          if (value is double) return (value, 'double');
          if (value is String) return (value, 'String');
          if (value is bool) return (value, 'bool');
          throw QudsRuntimeException(
              'Bijection `${stmt.name}` entries must be constant literals.',
              expr.span);
        case UnaryExpression(:final operator, :final operand):
          final (v, t) = evalConst(operand);
          if (operator == '-' && v is int) return (-v, 'int');
          if (operator == '-' && v is double) return (-v, 'double');
          if (operator == '+' && v is num) return (v, t);
          throw QudsRuntimeException(
              'Unsupported operator `$operator` in bijection `${stmt.name}`.',
              expr.span);
        default:
          throw QudsRuntimeException(
              'Bijection `${stmt.name}` entries must be compile-time constants.',
              expr.span);
      }
    }

    String cap(String s) =>
        s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
    final forward = <Object?, Object?>{};
    final backward = <Object?, Object?>{};
    final lefts = <Object?>[];
    final rights = <Object?>[];
    String? leftType = stmt.leftTypeHint;
    String? rightType = stmt.rightTypeHint;
    for (final entry in stmt.entries) {
      final (lv, lt) = evalConst(entry.left);
      final (rv, rt) = evalConst(entry.right);
      leftType ??= lt;
      rightType ??= rt;
      if (forward.containsKey(lv)) {
        throw QudsRuntimeException(
          'Duplicate left value `$lv` in bijection `${stmt.name}` (must be 1-to-1).',
          entry.left.span,
        );
      }
      if (backward.containsKey(rv)) {
        throw QudsRuntimeException(
          'Duplicate right value `$rv` in bijection `${stmt.name}` (must be 1-to-1).',
          entry.right.span,
        );
      }
      forward[lv] = rv;
      backward[rv] = lv;
      lefts.add(lv);
      rights.add(rv);
    }
    final bij = QudsBijection(
      name: stmt.name,
      leftType: leftType ?? 'Object',
      rightType: rightType ?? 'Object',
      forward: forward,
      backward: backward,
      lefts: lefts,
      rights: rights,
      toRightAccessor:
          stmt.rightName == null ? null : 'to${cap(stmt.rightName!)}',
      toLeftAccessor: stmt.leftName == null ? null : 'to${cap(stmt.leftName!)}',
    );
    env.define(stmt.name, bij);
  }

  @override
  void _registerFlags(FlagsDeclaration stmt, QudsEnvironment env) {
    bool isSingleBit(BigInt v) =>
        v > BigInt.zero && (v & (v - BigInt.one)) == BigInt.zero;

    (BigInt, bool) evalFlag(Expression expr, Map<String, BigInt> map) {
      switch (expr) {
        case Literal(:final value):
          if (value is int) return (BigInt.from(value), false);
          throw QudsRuntimeException(
              'Flag value in `${stmt.name}` must be an integer.', expr.span);
        case Identifier(:final name):
          final hit = map[name];
          if (hit == null) {
            throw QudsRuntimeException(
                'Unknown flag `$name` in `${stmt.name}`.', expr.span);
          }
          return (hit, true);
        case BinaryExpression(:final left, :final operator, :final right):
          final (l, lr) = evalFlag(left, map);
          final (r, rr) = evalFlag(right, map);
          final ref = lr || rr;
          return switch (operator) {
            '<<' => (l << r.toInt(), ref),
            '|' => (l | r, ref),
            '&' => (l & r, ref),
            '^' => (l ^ r, ref),
            '-' => (l & ~r, ref),
            _ => throw QudsRuntimeException(
                'Unsupported operator `$operator` in flags `${stmt.name}`.',
                expr.span),
          };
        default:
          throw QudsRuntimeException(
              'Flag value in `${stmt.name}` must be constant.', expr.span);
      }
    }

    final members = <String, BigInt>{};
    final baseFlags = <(String, BigInt)>[];
    final usedBits = <int>{};
    var nextAutoBit = 0;
    for (final entry in stmt.entries) {
      if (entry.valueExpr == null) {
        while (usedBits.contains(nextAutoBit)) {
          nextAutoBit++;
        }
        final mask = BigInt.one << nextAutoBit;
        usedBits.add(nextAutoBit);
        members[entry.name] = mask;
        baseFlags.add((entry.name, mask));
        nextAutoBit++;
      } else {
        final (mask, ref) = evalFlag(entry.valueExpr!, members);
        members[entry.name] = mask;
        if (!ref && isSingleBit(mask)) {
          final bit = mask.bitLength - 1;
          if (!usedBits.add(bit)) {
            throw QudsRuntimeException(
              'Duplicate flag bit $bit in flags `${stmt.name}`.',
              entry.valueExpr!.span,
            );
          }
          baseFlags.add((entry.name, mask));
        }
      }
    }
    var allMask = BigInt.zero;
    for (final (_, m) in baseFlags) {
      allMask |= m;
    }
    for (final m in members.values) {
      allMask |= m;
    }
    final usesBigInt = allMask.bitLength > 31;
    final flagsType = QudsFlagsType(
      name: stmt.name,
      usesBigInt: usesBigInt,
      baseFlags: baseFlags,
      members: {'none': BigInt.zero, ...members, 'all': allMask},
      allMask: allMask,
    );
    env.define(stmt.name, flagsType);
  }

  void _registerLiteralUnion(
      LiteralUnionDeclaration stmt, QudsEnvironment env) {
    String? baseType;
    final values = <Object>[];
    final seen = <Object>{};
    for (final expr in stmt.values) {
      Object? val;
      if (expr is Literal && (expr.value is String || expr.value is int)) {
        val = expr.value;
      } else if (expr is UnaryExpression &&
          expr.operator == '-' &&
          expr.operand is Literal &&
          (expr.operand as Literal).value is int) {
        val = -((expr.operand as Literal).value as int);
      }
      if (val == null) {
        throw QudsRuntimeException(
          'Literal union `${stmt.name}` only supports String or int literals.',
          expr.span,
        );
      }
      baseType ??= val is String ? 'String' : 'int';
      if (seen.add(val)) values.add(val);
    }
    env.define(
      stmt.name,
      QudsLiteralUnion(
        name: stmt.name,
        baseType: baseType ?? 'Object',
        values: values,
        valueSet: seen,
      ),
    );
  }
}
