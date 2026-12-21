part of '../evaluator.dart';

mixin _ExpressionEvalMixin on _QudsEvaluatorBase {
  int get allocatedBytes => _allocatedBytes;

  /// Current immutable snapshot of the call stack.
  List<QudsStackFrame> get stackFrames => List.unmodifiable(_callStack);

  /// Requests immediate cooperative cancellation of the active execution.
  void stop() {
    _stopped = true;
  }

  /// Evaluates a single expression inside [env] (e.g. debugger watch / REPL).
  Future<Object?> evaluateExpression(
    Expression expr,
    QudsEnvironment env, {
    bool resetBudget = false,
  }) async {
    if (resetBudget) {
      _steps = 0;
      _nextCheckStep = yieldEveryNSteps > 0 ? yieldEveryNSteps : 4096;
      _lastYieldUs = 0;
      _stopped = false;
      _stopwatch = Stopwatch()..start();
    }
    try {
      final res = _evalExprFast(expr, env);
      return res is Future<Object?> ? await res : res;
    } finally {
      if (resetBudget) {
        _stopwatch?.stop();
      }
    }
  }

  /// Synchronous step/budget check. Returns `true` ONLY when a cooperative
  /// microtask yield is required (`yieldEveryNSteps`).
  bool _tickNeedsYield(SourceSpan span) {
    if (_stopped) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.stopped,
        'Execution stopped by host controller.',
        span,
        stackFrames: stackFrames,
      );
    }
    _steps++;
    if (maxSteps != null && _steps > maxSteps!) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.stepLimit,
        'Execution exceeded maximum step limit ($maxSteps steps).',
        span,
        stackFrames: stackFrames,
      );
    }
    if (timeout != null &&
        (_steps & 63) == 0 &&
        _stopwatch != null &&
        _stopwatch!.elapsed > timeout!) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.timeout,
        'Execution timed out after ${timeout!.inMilliseconds}ms.',
        span,
        stackFrames: stackFrames,
      );
    }
    return yieldEveryNSteps > 0 && _steps % yieldEveryNSteps == 0;
  }

  Future<void>? _tick(SourceSpan span) {
    if (_tickNeedsYield(span)) {
      onStepProgress?.call(_steps, span);
      return Future<void>.delayed(Duration.zero);
    }
    return null;
  }

  void _checkCollectionSize(int size, SourceSpan span, {int? deltaBytes}) {
    if (maxCollectionLength != null && size > maxCollectionLength!) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.collectionLimit,
        'Collection size ($size) exceeded maximum limit ($maxCollectionLength).',
        span,
        stackFrames: stackFrames,
      );
    }
    vmRecordAllocation(deltaBytes ?? 16, span);
  }

  void _checkStringLength(int length, SourceSpan span) {
    if (maxStringLength != null && length > maxStringLength!) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.stringLimit,
        'String length ($length) exceeded maximum limit ($maxStringLength).',
        span,
        stackFrames: stackFrames,
      );
    }
    vmRecordAllocation(length * 2, span);
  }

  bool _isCompileTimeAnnotation(Metadata note) {
    if (note.isQualified) return false;
    return _builtInCompileTimeAnnotations.contains(note.name) ||
        _declaredAnnotations.contains(note.name);
  }

  Future<List<(Object?, SourceSpan)>> _resolveRuntimeDecorators(
    List<Metadata> notes,
    QudsEnvironment env,
  ) async {
    final resolved = <(Object?, SourceSpan)>[];
    for (final note in notes) {
      if (_isCompileTimeAnnotation(note)) continue;
      final segments = note.segments;
      Object? target = env.get(segments.first, note.span);
      for (var i = 1; i < segments.length; i++) {
        target = await _evalMemberRead(target, segments[i], false, note.span);
      }
      if (!_isDecoratorCallable(target)) {
        throw QudsRuntimeException(
          '`@${note.name}` is not a runtime decorator. Declare it with '
          '`decorator ${segments.last}(...)` or `annotation ${segments.last}:`.',
          note.span,
          code: 'R210',
          stackFrames: stackFrames,
        );
      }
      if (note.hasCallParens) {
        final pos = <Object?>[];
        final named = <String, Object?>{};
        for (final arg in note.arguments) {
          if (arg.name != null) {
            named[arg.name!] = await _evalExpr(arg.value, env);
          } else if (arg.value is SpreadElement) {
            final spread = arg.value as SpreadElement;
            final seq = await _evalExpr(spread.operand, env);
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
            pos.add(await _evalExpr(arg.value, env));
          }
        }
        final produced = await invokeCallable(target, pos, named, note.span);
        resolved.add((produced, note.span));
      } else {
        resolved.add((target, note.span));
      }
    }
    return resolved;
  }

  Future<void> _notifyStateChanged() async {
    if (_computedCells.isEmpty && _watchers.isEmpty) return;
    if (_batchDepth > 0) {
      _watchersDirty = true;
      return;
    }
    await _flushReactive();
  }

  Future<void> _flushReactive() async {
    for (final cell in _computedCells) {
      final updated = await _evalExpr(cell.expr, cell.env);
      final slot = cell.env.localSlots[cell.name];
      if (slot != null) {
        slot.value = updated;
      }
    }
    for (final w in List<_QudsWatchEntry>.from(_watchers)) {
      final next = await _evalExpr(w.expr, w.env);
      if (!qudsEquals(next, w.lastValue)) {
        w.lastValue = next;
        await executeBlock(w.body, w.env.child(), hoistDeclarations: true);
      }
    }
  }

  Future<Object?> _evalDotShorthand(
    DotShorthand shorthand,
    String? declaredType,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    if (declaredType != null && declaredType.isNotEmpty) {
      final baseName = _baseTypeName(declaredType);
      final target = env.resolveSlot(baseName)?.value;
      if (target is QudsClass) {
        if (shorthand.arguments == null) {
          if (target.enumCases.containsKey(shorthand.name)) {
            return target.enumCases[shorthand.name];
          }
          if (target.staticFields.containsKey(shorthand.name)) {
            return target.staticFields[shorthand.name];
          }
        } else {
          final pos = <Object?>[];
          final named = <String, Object?>{};
          for (final arg in shorthand.arguments!) {
            final v = await _evalExpr(arg.value, env);
            if (arg.name != null) {
              named[arg.name!] = v;
            } else {
              pos.add(v);
            }
          }
          final ctor = shorthand.name == 'new'
              ? null
              : target.constructors[shorthand.name];
          return _instantiateClass(target, pos, named, span, ctor: ctor);
        }
      }
    }
    throw QudsRuntimeException(
      'Expression `DotShorthand` requires an explicit target type context.',
      span,
    );
  }

  Future<Object?> _execRepeat(
    RepeatStatement stmt,
    QudsEnvironment env, {
    String? label,
  }) async {
    var broke = false;
    Object? breakValue;

    if (stmt.count != null) {
      final total =
          _expectInt(await _evalExpr(stmt.count!, env), stmt.count!.span);
      for (var i = 0; i < total; i++) {
        await _tick(stmt.span);
        if (maxLoopIterations != null && i >= maxLoopIterations!) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.loopLimit,
            'Loop exceeded maximum iteration limit ($maxLoopIterations).',
            stmt.span,
            stackFrames: stackFrames,
          );
        }
        final iterEnv = env.child()
          ..define(
            r'$',
            QudsLoopContext(
              index: i,
              count: total,
              first: i == 0,
              last: i == total - 1,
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
    } else {
      var index = 0;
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
        final iterEnv = env.child()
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
        if (stmt.condition != null &&
            !_expectBool(
                await _evalExpr(stmt.condition!, env), stmt.condition!.span)) {
          break;
        }
        index++;
      }
    }

    if (!broke && stmt.elseBody.isNotEmpty) {
      await executeBlock(stmt.elseBody, env.child(), hoistDeclarations: true);
    }
    return broke ? breakValue : null;
  }

// -------------------------------------------------------------------------
  // Expressions
  // -------------------------------------------------------------------------

  Future<Object?> _evalExpr(Expression expr, QudsEnvironment env) async {
    switch (expr) {
      case Literal(:final value):
        return value;

      case DurationLiteral(:final microseconds, :final raw):
        return _evalDurationOrUnit(microseconds, raw, expr.span);

      case UnitLiteral(:final numberText, :final suffix, :final isFloat):
        return _evalUnitLiteral(numberText, suffix, isFloat, expr.span);

      case RadixLiteral(:final raw):
        return _evalRadixLiteral(raw, expr.span, env);

      case DecimalLiteral(:final raw):
        return _evalDecimalLiteral(raw, expr.span, env);

      case RegexLiteral(:final pattern, :final flags):
        try {
          return QudsRegexValue(analyzeRegexLiteral(pattern, flags));
        } on FormatException catch (e) {
          throw QudsRuntimeException(
              'Invalid regex literal: ${e.message}', expr.span);
        }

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

      case InterpolatedString(:final parts):
        final buffer = StringBuffer();
        for (final part in parts) {
          final v = await _evalExpr(part, env);
          final formatted = formatValueForOutput(v, expr.span);
          buffer
              .write(formatted is Future<String> ? await formatted : formatted);
          _checkStringLength(buffer.length, expr.span);
        }
        return buffer.toString();

      case ShownExpression(:final value, :final text):
        final v = await _evalExpr(value, env);
        return '$text = ${qudsFormatValue(v)}';

      case FormatSpecExpression(:final value, :final spec, :final shownText):
        final v = await _evalExpr(value, env);
        try {
          final formatted = formatQudsValue(v, spec);
          return shownText == null ? formatted : '$shownText=$formatted';
        } on Object catch (e) {
          throw QudsRuntimeException('$e', expr.span);
        }

      case UnaryExpression(:final operator, :final operand):
        final v = await _evalExpr(operand, env);
        return _applyUnaryOp(operator, v, expr.span);

      case BinaryExpression(:final left, :final operator, :final right):
        return _evalBinary(left, operator, right, env, expr.span);

      case ChainComparison(:final operands, :final operators):
        final values = <Object?>[];
        for (final opnd in operands) {
          values.add(await _evalExpr(opnd, env));
        }
        for (var i = 0; i < operators.length; i++) {
          final ok = await _applyBinaryOp(
              values[i], operators[i], values[i + 1], expr.span);
          if (ok != true) return false;
        }
        return true;

      case TypeTestExpression(:final operand, :final operator, :final type):
        final v = await _evalExpr(operand, env);
        final matched = _matchesType(v, type, env: env);
        if (operator == 'is') return matched;
        if (operator == 'is!') return !matched;
        if (operator == 'as') {
          if (!matched) {
            throw QudsRuntimeException(
              'Type cast failed: `${qudsTypeName(v)}` is not `$type`.',
              expr.span,
              code: 'R300',
            );
          }
          return v;
        }
        throw QudsRuntimeException(
            'Unknown type operator `$operator`.', expr.span);

      case ConversionExpression(:final operand, :final type, :final safe):
        final v = await _evalExpr(operand, env);
        return _applyConversion(v, type, safe, expr.span, env: env);

      case ListExpression(:final elements, :final nullAware):
        if (elements.isEmpty) return QudsTypedFloatList.empty();
        final out = <Object?>[];
        for (var i = 0; i < elements.length; i++) {
          await _collectElement(
            elements[i],
            out,
            env,
            isNullAware: i < nullAware.length && nullAware[i],
          );
          _checkCollectionSize(out.length, expr.span);
        }
        return out;

      case SetExpression(:final elements, :final nullAware):
        final out = <Object?>{};
        final tmp = <Object?>[];
        for (var i = 0; i < elements.length; i++) {
          tmp.clear();
          await _collectElement(
            elements[i],
            tmp,
            env,
            isNullAware: i < nullAware.length && nullAware[i],
          );
          out.addAll(tmp);
          _checkCollectionSize(out.length, expr.span);
        }
        return out;

      case MapExpression(:final keys, :final values):
        final out = <Object?, Object?>{};
        for (var i = 0; i < keys.length; i++) {
          final keyExpr = keys[i];
          if (keyExpr is SpreadElement) {
            final spreadVal = await _evalExpr(keyExpr.operand, env);
            if (spreadVal == null) {
              if (!keyExpr.nullAware) {
                throw QudsRuntimeException(
                    'Cannot spread `null` into map.', keyExpr.span);
              }
            } else if (spreadVal is Map) {
              out.addAll(spreadVal);
            } else {
              throw QudsRuntimeException(
                  'Expected Map in map spread.', keyExpr.span);
            }
          } else if (keyExpr is MapComprehension) {
            final sub = await _evalExpr(keyExpr, env);
            if (sub is Map) out.addAll(sub);
          } else {
            final k = await _evalExpr(keyExpr, env);
            final v = await _evalExpr(values[i], env);
            out[k] = v;
          }
          _checkCollectionSize(out.length, expr.span);
        }
        return out;

      case MapComprehension(
          :final condition,
          :final name,
          :final iterable,
          :final thenMap,
          :final elseMap
        ):
        final out = <Object?, Object?>{};
        if (iterable != null && name != null) {
          final seq = await _evalExpr(iterable, env);
          final List<Object?> material;
          if (seq is String) {
            material = seq.split('');
          } else if (seq is Iterable) {
            material = seq.toList();
          } else {
            throw QudsRuntimeException(
                'Expected iterable in map comprehension.', expr.span);
          }
          for (var i = 0; i < material.length; i++) {
            final item = material[i];
            final child = env.child()
              ..define(name, item)
              ..define(
                r'$',
                QudsLoopContext(
                  index: i,
                  count: material.length,
                  first: i == 0,
                  last: i == material.length - 1,
                  item: item,
                  hasItem: true,
                  prev: i > 0 ? material[i - 1] : null,
                  next: i + 1 < material.length ? material[i + 1] : null,
                ),
              );
            if (condition != null &&
                !_expectBool(
                    await _evalExpr(condition, child), condition.span)) {
              continue;
            }
            final sub = await _evalExpr(thenMap, child);
            if (sub is Map) out.addAll(sub);
            _checkCollectionSize(out.length, expr.span);
          }
        } else if (condition != null) {
          if (_expectBool(await _evalExpr(condition, env), condition.span)) {
            final sub = await _evalExpr(thenMap, env);
            if (sub is Map) out.addAll(sub);
          } else if (elseMap != null) {
            final sub = await _evalExpr(elseMap, env);
            if (sub is Map) out.addAll(sub);
          }
        }
        return out;

      case RecordExpression(:final fields, :final names):
        final pos = <Object?>[];
        final named = <String, Object?>{};
        for (var i = 0; i < fields.length; i++) {
          final v = await _evalExpr(fields[i], env);
          final fieldName = i < names.length ? names[i] : null;
          if (fieldName != null) {
            named[fieldName] = v;
          } else {
            pos.add(v);
          }
        }
        return QudsRecord(pos, named);

      case RangeExpression(:final start, :final end, :final inclusive):
        final s = _expectInt(await _evalExpr(start, env), start.span);
        final e = _expectInt(await _evalExpr(end, env), end.span);
        return QudsRange(s, e, inclusive: inclusive);

      case IndexExpression(:final object, :final index, :final nullAware):
        final container = await _evalExpr(object, env);
        if (nullAware && container == null) return null;
        final idx = await _evalExpr(index, env);
        return _evalIndexRead(container, idx, expr.span);

      case SliceExpression(
          :final object,
          :final start,
          :final end,
          :final inclusive,
          :final step,
          :final nullAware
        ):
        final container = await _evalExpr(object, env);
        if (nullAware && container == null) return null;
        final s = start == null
            ? null
            : _expectInt(await _evalExpr(start, env), start.span);
        final e = end == null
            ? null
            : _expectInt(await _evalExpr(end, env), end.span);
        final st = step == null
            ? null
            : _expectInt(await _evalExpr(step, env), step.span);
        return _evalSlice(container, s, e, inclusive, expr.span, step: st);

      case MultiIndexExpression(:final object, :final axes, :final nullAware):
        final container = await _evalExpr(object, env);
        if (nullAware && container == null) return null;
        final evaluated = <({
          bool isSlice,
          bool inclusive,
          int? start,
          int? end,
          int? step,
          SourceSpan span,
        })>[];
        for (final axis in axes) {
          final s = axis.start == null
              ? null
              : _expectInt(await _evalExpr(axis.start!, env), axis.start!.span);
          final e = axis.end == null
              ? null
              : _expectInt(await _evalExpr(axis.end!, env), axis.end!.span);
          final st = axis.step == null
              ? null
              : _expectInt(await _evalExpr(axis.step!, env), axis.step!.span);
          evaluated.add((
            isSlice: axis.isSlice,
            inclusive: axis.inclusive,
            start: s,
            end: e,
            step: st,
            span: axis.span,
          ));
        }
        Object? applyAxis(Object? cur, int depth) {
          if (depth == evaluated.length) return cur;
          final a = evaluated[depth];
          if (cur is! List) {
            throw QudsRuntimeException(
                'Cannot index dimension ${depth + 1} of `${qudsTypeName(cur)}`.',
                a.span);
          }
          if (!a.isSlice) {
            final idx = a.start!;
            final resolved = idx < 0 ? cur.length + idx : idx;
            if (resolved < 0 || resolved >= cur.length) {
              throw QudsRuntimeException(
                  'List index $idx out of range (length ${cur.length}).',
                  a.span);
            }
            return applyAxis(cur[resolved], depth + 1);
          }
          final sliced =
              _evalSlice(cur, a.start, a.end, a.inclusive, a.span, step: a.step)
                  as List;
          if (depth == evaluated.length - 1) return sliced;
          return <Object?>[
            for (final elem in sliced) applyAxis(elem, depth + 1)
          ];
        }
        return applyAxis(container, 0);

      case MemberAccess(:final object, :final name, :final nullAware):
        final receiver = await _evalExpr(object, env);
        return _evalMemberRead(receiver, name, nullAware, expr.span);

      case CallExpression(:final callee, :final arguments):
        return _evalCall(callee, arguments, env, expr.span);

      case TypeApplication(:final callee):
        // Type arguments are erased at runtime in the dynamic evaluator.
        return _evalExpr(callee, env);

      case Lambda(
          :final parameters,
          :final expressionBody,
          :final body,
          :final isAsync,
          :final generator
        ):
        return QudsUserFunction(
          name: '<lambda>',
          parameters: parameters,
          body: body,
          expressionBody: expressionBody,
          closure: env,
          isAsync: isAsync,
          generator: generator,
          span: expr.span,
        );

      case CaptureExpression(:final names, :final body):
        final snapEnv = env.captureSnapshot(names, expr.span);
        return QudsUserFunction(
          name: '<capture>',
          parameters: const [],
          expressionBody: body,
          closure: snapEnv,
          span: expr.span,
        );

      case IfExpression(:final condition, :final thenValue, :final elseValue):
        final cond =
            _expectBool(await _evalExpr(condition, env), condition.span);
        return cond
            ? await _evalExpr(thenValue, env)
            : await _evalExpr(elseValue, env);

      case WhereExpression(:final value, :final bindings):
        final localEnv = env.child();
        for (final b in bindings) {
          await _execBinding(b, localEnv);
        }
        return _evalExpr(value, localEnv);

      case DoExpression(:final body):
        try {
          await executeBlock(body, env.child(), hoistDeclarations: true);
          return null;
        } on ResultSignal catch (res) {
          return res.value;
        }

      case LoopExpression(:final loop, :final fallback):
        final res = await switch (loop) {
          ForStatement() => _execFor(loop, env),
          WhileStatement() => _execWhile(loop, env),
          CForStatement() => _execCFor(loop, env),
          RepeatStatement() => _execRepeat(loop, env),
          LabelStatement(:final name, :final statement) => switch (statement) {
              ForStatement() => _execFor(statement, env, label: name),
              WhileStatement() => _execWhile(statement, env, label: name),
              CForStatement() => _execCFor(statement, env, label: name),
              RepeatStatement() => _execRepeat(statement, env, label: name),
              _ => Future<Object?>.value(null),
            },
          _ => Future<Object?>.value(null),
        };
        if (res != null) return res;
        return fallback == null ? null : await _evalExpr(fallback, env);

      case AssignExpression(:final name, :final operator, :final value):
        if (operator == '=') {
          final v = await _evalExpr(value, env);
          env.assignExisting(name, v, expr.span, allowMutation: allowMutation);
          return v;
        }
        final current = env.get(name, expr.span);
        if (operator == '??=') {
          if (current != null) return current;
          final rhs = await _evalExpr(value, env);
          env.assignExisting(name, rhs, expr.span,
              allowMutation: allowMutation);
          return rhs;
        }
        final rhs = await _evalExpr(value, env);
        final baseOp = operator.substring(0, operator.length - 1);
        final updated = await _applyBinaryOp(current, baseOp, rhs, expr.span);
        env.assignExisting(name, updated, expr.span,
            allowMutation: allowMutation);
        return updated;

      case MatchExpression(:final value, :final arms):
        final scrutinee = await _evalExpr(value, env);
        for (final arm in arms) {
          final armEnv = env.child();
          if (await _matchPattern(arm.pattern, scrutinee, armEnv, expr.span)) {
            if (arm.guard != null &&
                !_expectBool(
                    await _evalExpr(arm.guard!, armEnv), arm.guard!.span)) {
              continue;
            }
            return _evalExpr(arm.result, armEnv);
          }
        }
        throw QudsRuntimeException(
          'Non-exhaustive match for value `${qudsFormatValue(scrutinee)}`.',
          expr.span,
        );

      case TryExpression(:final operand, :final fallback):
        try {
          return await _evalExpr(operand, env);
        } on QudsPolicyViolationException {
          rethrow;
        } catch (_) {
          return _evalExpr(fallback, env);
        }

      case PropagateExpression(:final operand):
        final val = await _evalExpr(operand, env);
        if (val is QudsResult) {
          if (val.isOk) return val.value;
          throw PropagateErrorSignal(val);
        }
        throw QudsRuntimeException(
          'Operator `?` requires a `Result` value, got `${qudsTypeName(val)}`.',
          expr.span,
        );

      case AwaitExpression(:final operand):
        if (!allowAsync) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            '`await` is disabled by the active execution policy.',
            expr.span,
            stackFrames: stackFrames,
          );
        }
        final v = await _evalExpr(operand, env);
        if (v is QudsFuture) return await v.future;
        return v is Future ? await v : v;

      case AwaitAllExpression(:final arms):
        if (!allowAsync) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            '`await all` is disabled by the active execution policy.',
            expr.span,
            stackFrames: stackFrames,
          );
        }
        final futures = <Future<Object?>>[];
        for (final arm in arms) {
          final v = await _evalExpr(arm, env);
          if (v is QudsFuture) {
            futures.add(v.future);
          } else {
            futures.add(v is Future ? v : Future.value(v));
          }
        }
        final results = await Future.wait(futures);
        return QudsRecord(results, const {});

      case AwaitRaceExpression(:final arms):
        if (!allowAsync) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            '`await race` is disabled by the active execution policy.',
            expr.span,
            stackFrames: stackFrames,
          );
        }
        final futures = <Future<Object?>>[];
        for (final arm in arms) {
          try {
            final v = await _evalExpr(arm, env);
            final Future<Object?> f;
            if (v is QudsFuture) {
              f = v.future;
            } else {
              f = v is Future ? v : Future<Object?>.value(v);
            }
            f.ignore();
            futures.add(f);
          } catch (err, st) {
            final f = Future<Object?>.error(err, st);
            f.ignore();
            futures.add(f);
          }
        }
        return await Future.any<Object?>(futures);

      case AwaitSettledExpression(:final arms):
        if (!allowAsync) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            '`await settled` is disabled by the active execution policy.',
            expr.span,
            stackFrames: stackFrames,
          );
        }
        final futures = <Future<QudsResult>>[];
        for (final arm in arms) {
          Future<QudsResult> settled;
          try {
            final v = await _evalExpr(arm, env);
            final Future<Object?> rawFuture;
            if (v is QudsFuture) {
              rawFuture = v.future;
            } else {
              rawFuture = v is Future ? v : Future<Object?>.value(v);
            }
            settled = rawFuture.then<QudsResult>(
              (val) => QudsResult.ok(val),
              onError: (Object err) => QudsResult.error(
                err is QudsThrownValue ? err.value : err,
              ),
            );
          } catch (err) {
            settled = Future<QudsResult>.value(
              QudsResult.error(err is QudsThrownValue ? err.value : err),
            );
          }
          futures.add(settled);
        }
        final results = await Future.wait<QudsResult>(futures);
        return QudsRecord(results, const {});

      case AwaitIsolateExpression(:final call):
        if (!allowAsync) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.featureDisabled,
            '`await isolate` is disabled by the active execution policy.',
            expr.span,
            stackFrames: stackFrames,
          );
        }
        final v = await _evalExpr(call, env);
        if (v is QudsFuture) return await v.future;
        return v is Future ? await v : v;

      case WithExpression(
          :final receiver,
          :final fields,
          :final values,
          :final nullAware
        ):
        final target = await _evalExpr(receiver, env);
        if (nullAware && target == null) return null;
        if (target is! QudsInstance) {
          throw QudsRuntimeException(
              '`with` requires a class instance, got `${qudsTypeName(target)}`.',
              expr.span);
        }
        final current = QudsInstance(
            target.qudsClass, Map<String, Object?>.from(target.fields));
        final clonedByPath = <String, QudsInstance>{};
        for (var i = 0; i < fields.length; i++) {
          final val = await _evalExpr(values[i], env);
          final segments = fields[i].split('.');
          _applyDeepWithPath(
            current,
            segments,
            0,
            val,
            values[i].span,
            clonedByPath,
            '',
          );
        }
        if (clonedByPath.isNotEmpty) {
          final nestedEntries = clonedByPath.entries.toList()
            ..sort((a, b) =>
                b.key.split('.').length.compareTo(a.key.split('.').length));
          for (final entry in nestedEntries) {
            if (_hasClassInvariants(entry.value.qudsClass)) {
              await _checkClassInvariants(entry.value, expr.span);
            }
          }
        }
        if (_hasClassInvariants(current.qudsClass)) {
          await _checkClassInvariants(current, expr.span);
        }
        return current;

      case NullSafePipeExpression(:final left, :final tempName, :final call):
        final leftVal = await _evalExpr(left, env);
        if (leftVal == null) return null;
        final childEnv = env.child()..define(tempName, leftVal, mutable: false);
        return await _evalExpr(call, childEnv);

      case NameofExpression(:final text):
        return text;

      case SymbolExpression(:final text):
        return Symbol(text);

      case TimeoutExpression(
          :final duration,
          :final bodyExpr,
          :final bodyStmts,
          :final fallbackExpr,
          :final fallbackStmts
        ):
        final dVal = await _evalExpr(duration, env);
        if (dVal is! Duration) {
          throw QudsRuntimeException(
              '`timeout` expects a Duration.', duration.span);
        }
        try {
          Future<Object?> run() async {
            if (bodyExpr != null) return _evalExpr(bodyExpr, env);
            if (bodyStmts != null) {
              return executeBlock(bodyStmts, env.child(),
                  returnLastExpression: true);
            }
            return null;
          }

          return await run().timeout(dVal);
        } on TimeoutException {
          if (fallbackExpr != null) return _evalExpr(fallbackExpr, env);
          if (fallbackStmts != null) {
            return executeBlock(fallbackStmts, env.child(),
                returnLastExpression: true);
          }
          rethrow;
        }

      case RetryExpression(
          :final attempts,
          :final delay,
          :final bodyExpr,
          :final bodyStmts,
          :final whenErrorName,
          :final whenCondition
        ):
        final maxAttempts =
            _expectInt(await _evalExpr(attempts, env), attempts.span);
        final delayDur = delay == null ? null : await _evalExpr(delay, env);
        Object? lastErr;
        for (var attempt = 1; attempt <= maxAttempts; attempt++) {
          final attemptEnv = env.child()
            ..define(
              r'$',
              QudsLoopContext(
                index: attempt - 1,
                count: maxAttempts,
                first: attempt == 1,
                last: attempt == maxAttempts,
              ),
            );
          try {
            if (bodyExpr != null) return await _evalExpr(bodyExpr, attemptEnv);
            if (bodyStmts != null) {
              return await executeBlock(bodyStmts, attemptEnv,
                  returnLastExpression: true);
            }
            return null;
          } on QudsPolicyViolationException {
            rethrow;
          } catch (err) {
            lastErr = err is QudsThrownValue ? err.value : err;
            if (whenCondition != null && whenErrorName != null) {
              final condEnv = attemptEnv.child()
                ..define(whenErrorName, lastErr);
              if (!_expectBool(await _evalExpr(whenCondition, condEnv),
                  whenCondition.span)) {
                rethrow;
              }
            }
            if (attempt == maxAttempts) rethrow;
            if (delayDur is Duration && delayDur > Duration.zero) {
              await Future<void>.delayed(delayDur);
            }
          }
        }
        throw QudsThrownValue(lastErr, expr.span, stackFrames);

      case WalrusExpression(:final name, :final value):
        final v = await _evalExpr(value, env);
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

      case GeneratorExpression(:final body):
        if (!_containsCallOrAwait(body)) {
          return _buildLazyGeneratorSync(body, env);
        }
        final out = <Object?>[];
        await _collectElement(body, out, env);
        return out;

      case SpreadElement():
      case NullAwareElement():
      case CollectionIf():
      case CollectionFor():
      case DotShorthand():
        throw QudsRuntimeException(
          'Expression `${expr.runtimeType}` cannot be evaluated standalone.',
          expr.span,
        );
    }
  }

  bool _containsCallOrAwait(Expression expr) {
    switch (expr) {
      case CallExpression():
      case AwaitExpression():
      case AwaitAllExpression():
      case AwaitRaceExpression():
      case AwaitSettledExpression():
      case AwaitIsolateExpression():
      case RetryExpression():
      case TimeoutExpression():
      case DoExpression():
      case LoopExpression():
      case Lambda():
        return true;
      case UnaryExpression(:final operand):
      case TypeTestExpression(:final operand):
      case ConversionExpression(:final operand):
      case PropagateExpression(:final operand):
      case SpreadElement(:final operand):
        return _containsCallOrAwait(operand);
      case BinaryExpression(:final left, :final right):
        return _containsCallOrAwait(left) || _containsCallOrAwait(right);
      case ChainComparison(:final operands):
        return operands.any(_containsCallOrAwait);
      case MemberAccess(:final object):
        return _containsCallOrAwait(object);
      case IndexExpression(:final object, :final index):
        return _containsCallOrAwait(object) || _containsCallOrAwait(index);
      case SliceExpression(
          :final object,
          :final start,
          :final end,
          :final step
        ):
        return _containsCallOrAwait(object) ||
            (start != null && _containsCallOrAwait(start)) ||
            (end != null && _containsCallOrAwait(end)) ||
            (step != null && _containsCallOrAwait(step));
      case MultiIndexExpression(:final object, :final axes):
        return _containsCallOrAwait(object) ||
            axes.any((a) =>
                (a.start != null && _containsCallOrAwait(a.start!)) ||
                (a.end != null && _containsCallOrAwait(a.end!)) ||
                (a.step != null && _containsCallOrAwait(a.step!)));
      case RangeExpression(:final start, :final end):
        return _containsCallOrAwait(start) || _containsCallOrAwait(end);
      case WalrusExpression(:final value):
      case ShownExpression(:final value):
      case FormatSpecExpression(:final value):
      case NullAwareElement(:final value):
        return _containsCallOrAwait(value);
      case InterpolatedString(:final parts):
        return parts.any(_containsCallOrAwait);
      case ListExpression(:final elements):
      case SetExpression(:final elements):
        return elements.any(_containsCallOrAwait);
      case RecordExpression(:final fields):
        return fields.any(_containsCallOrAwait);
      case CollectionFor(:final iterable, :final filter, :final body):
        return _containsCallOrAwait(iterable) ||
            (filter != null && _containsCallOrAwait(filter)) ||
            body.any(_containsCallOrAwait);
      case GeneratorExpression(:final body):
        return _containsCallOrAwait(body);
      case IfExpression(:final condition, :final thenValue, :final elseValue):
        return _containsCallOrAwait(condition) ||
            _containsCallOrAwait(thenValue) ||
            _containsCallOrAwait(elseValue);
      default:
        return false;
    }
  }

  Iterable<Object?> _buildLazyGeneratorSync(
      CollectionFor cf, QudsEnvironment env) sync* {
    final seq = _evalExprFast(cf.iterable, env);
    final Iterable<Object?> items;
    if (seq is String) {
      items = seq.split('');
    } else if (seq is Iterable) {
      items = seq;
    } else {
      throw QudsRuntimeException(
          'Expected Iterable in generator expression.', cf.iterable.span);
    }
    var idx = 0;
    for (final raw in items) {
      final child = env.child();
      if (cf.index != null) {
        if (raw is QudsRecord && raw.positional.length >= 2) {
          child.define(cf.index!, raw.positional[0]);
          child.define(cf.name, raw.positional[1]);
        } else {
          child.define(cf.index!, idx);
          child.define(cf.name, raw);
        }
      } else {
        child.define(cf.name, raw);
      }
      idx++;
      if (cf.filter != null) {
        final ok = _evalExprFast(cf.filter!, child);
        if (!_expectBool(ok, cf.filter!.span)) continue;
      }
      for (final item in cf.body) {
        if (item is CollectionFor) {
          yield* _buildLazyGeneratorSync(item, child);
        } else {
          yield _evalExprFast(item, child);
        }
      }
    }
  }

  Future<void> _collectElement(
    Expression element,
    List<Object?> out,
    QudsEnvironment env, {
    bool isNullAware = false,
  }) async {
    if (element is SpreadElement) {
      final seq = await _evalExpr(element.operand, env);
      if (seq == null) {
        if (element.nullAware) return;
        throw QudsRuntimeException('Cannot spread `null`.', element.span);
      }
      if (seq is Iterable) {
        out.addAll(seq);
        return;
      }
      throw QudsRuntimeException(
          'Spread target must be Iterable, got `${qudsTypeName(seq)}`.',
          element.span);
    }
    if (element is NullAwareElement) {
      final v = await _evalExpr(element.value, env);
      if (v != null) out.add(v);
      return;
    }
    if (element is CollectionIf) {
      final condVal = await _evalExpr(element.condition, env);
      if (element.pattern != null) {
        final child = env.child();
        final ok = await _matchPattern(
                element.pattern!, condVal, child, element.span) &&
            (element.guard == null ||
                _expectBool(await _evalExpr(element.guard!, child),
                    element.guard!.span));
        if (ok) {
          for (final e in element.thenElements) {
            await _collectElement(e, out, child);
          }
        } else {
          for (final e in element.elseElements) {
            await _collectElement(e, out, env);
          }
        }
        return;
      }
      if (_expectBool(condVal, element.condition.span)) {
        for (final e in element.thenElements) {
          await _collectElement(e, out, env);
        }
      } else {
        for (final e in element.elseElements) {
          await _collectElement(e, out, env);
        }
      }
      return;
    }
    if (element is CollectionFor) {
      final seq = await _evalExpr(element.iterable, env);
      final List<Object?> material;
      if (seq is String) {
        material = seq.split('');
      } else if (seq is Iterable) {
        material = seq.toList();
      } else {
        throw QudsRuntimeException(
            'Expected Iterable in collection-for.', element.iterable.span);
      }
      Object? extractItem(Object? raw) {
        if (element.index != null &&
            raw is QudsRecord &&
            raw.positional.length >= 2) {
          return raw.positional[1];
        }
        return raw;
      }

      for (var i = 0; i < material.length; i++) {
        await _tick(element.span);
        final raw = material[i];
        final child = env.child();
        if (element.index != null) {
          if (raw is QudsRecord && raw.positional.length >= 2) {
            child.define(element.index!, raw.positional[0]);
            child.define(element.name, raw.positional[1]);
          } else {
            child.define(element.index!, i);
            child.define(element.name, raw);
          }
        } else {
          child.define(element.name, raw);
        }
        child.define(
          r'$',
          QudsLoopContext(
            index: i,
            count: material.length,
            first: i == 0,
            last: i == material.length - 1,
            item: extractItem(raw),
            hasItem: true,
            prev: i > 0 ? extractItem(material[i - 1]) : null,
            next: i + 1 < material.length ? extractItem(material[i + 1]) : null,
          ),
        );
        if (element.filter != null &&
            !_expectBool(await _evalExpr(element.filter!, child),
                element.filter!.span)) {
          continue;
        }
        for (final b in element.body) {
          await _collectElement(b, out, child);
        }
      }
      return;
    }
    final v = await _evalExpr(element, env);
    if (isNullAware && v == null) return;
    out.add(v);
  }

// -------------------------------------------------------------------------
  // Operators
  // -------------------------------------------------------------------------

  List<String> _operatorReceiverKeys(Object? value) {
    if (value is QudsInstance) {
      final keys = <String>[];
      QudsClass? cursor = value.qudsClass;
      while (cursor != null) {
        keys.add(cursor.name);
        for (final m in cursor.mixins.reversed) {
          keys.add(m.name);
        }
        cursor = cursor.superclass;
      }
      keys.add('Object');
      return keys;
    }
    if (value is String) return const ['String', 'Object'];
    if (value is int) return const ['int', 'num', 'Object'];
    if (value is double) return const ['double', 'num', 'Object'];
    if (value is bool) return const ['bool', 'Object'];
    if (value is List) return const ['List', 'Iterable', 'Object'];
    if (value is Map) return const ['Map', 'Object'];
    if (value is Set) return const ['Set', 'Iterable', 'Object'];
    if (value is BigInt) return const ['BigInt', 'Object'];
    if (value is Duration) return const ['Duration', 'Object'];
    if (value is math.Point) return const ['Point', 'Object'];
    return const ['Object'];
  }

  (QudsUserFunction, bool)? _resolveOperatorOverload(
    Object? receiver,
    String op,
    List<Object?> args,
  ) {
    QudsUserFunction? bestFn;
    var bestIsExt = false;
    var bestScore = -1;

    void consider(QudsUserFunction fn, bool isExt, int receiverBonus) {
      if (fn.parameters.length != args.length) return;
      var score = receiverBonus;
      for (var i = 0; i < args.length; i++) {
        final s = _operatorArgSpecificity(args[i], fn.parameters[i].type);
        if (s < 0) return;
        score += s;
      }
      if (score > bestScore) {
        bestScore = score;
        bestFn = fn;
        bestIsExt = isExt;
      }
    }

    if (receiver is QudsInstance) {
      for (final fn in receiver.qudsClass.lookupOperators(op)) {
        consider(fn, false, 1000);
      }
    }

    if (_extensionOperators.isNotEmpty) {
      final keys = _operatorReceiverKeys(receiver);
      for (var i = 0; i < keys.length; i++) {
        final ops = _extensionOperators[keys[i]]?[op];
        if (ops == null) continue;
        final bonus = (keys.length - i) * 10;
        for (final (targetType, fn) in ops) {
          if (!_matchesExtensionTarget(receiver, targetType)) continue;
          final genericBonus = targetType.contains('<') ? 5 : 0;
          consider(fn, true, bonus + genericBonus);
        }
      }
    }

    if (bestFn == null) return null;
    return (bestFn!, bestIsExt);
  }

  FutureOr<Object?> _applyUnaryList(
      String op, List<Object?> items, SourceSpan span) {
    final result = <Object?>[];
    for (var i = 0; i < items.length; i++) {
      final mapped = _applyUnaryOp(op, items[i], span);
      if (mapped is Future<Object?>) {
        return _finishUnaryListAsync(op, items, i, result, mapped, span);
      }
      result.add(mapped);
    }
    return result;
  }

  Future<List<Object?>> _finishUnaryListAsync(
    String op,
    List<Object?> items,
    int index,
    List<Object?> result,
    Future<Object?> pending,
    SourceSpan span,
  ) async {
    result.add(await pending);
    for (var i = index + 1; i < items.length; i++) {
      result.add(await _applyUnaryOp(op, items[i], span));
    }
    return result;
  }

  FutureOr<Object?> _applyUnaryOp(String op, Object? v, SourceSpan span) {
    if ((op == '-' || op == '+' || op == '~') &&
        (v is QudsInstance || _extensionOperators.isNotEmpty)) {
      final overload = _resolveOperatorOverload(v, op, const []);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          return _invokeExtension(fn, v, const [], const {}, span);
        }
        return _invokeUserFunctionFast(
            fn.bind(v as QudsInstance), const [], const {}, span);
      }
    }
    if (v is QudsTypedBuffer && (op == '-' || op == '+')) {
      return QudsTypedBuffer.applyUnaryOp(op, v, span);
    }
    if (v is List && (op == '-' || op == '+' || op == '~')) {
      return _applyUnaryList(op, v, span);
    }
    switch (op) {
      case '-':
        if (v is num) return -v;
        if (v is BigInt) return -v;
        if (v is Duration) return -v;
        if (v is QudsUnitValue) return v.unitType.wrapBase(-v.value);
        if (v is math.Point) {
          final x = -v.x;
          final y = -v.y;
          if (x is int && y is int) return math.Point<int>(x, y);
          if (x is double && y is double) return math.Point<double>(x, y);
          return math.Point<num>(x, y);
        }
        throw QudsRuntimeException('Cannot negate `${qudsTypeName(v)}`.', span);
      case '+':
        if (v is num ||
            v is BigInt ||
            v is Duration ||
            v is QudsUnitValue ||
            v is math.Point) {
          return v;
        }
        throw QudsRuntimeException('Unary `+` requires a number.', span);
      case 'not':
        return !_expectBool(v, span);
      case '!':
        if (v == null) {
          throw QudsRuntimeException(
              'Null assertion (`!`) failed on null value.', span,
              code: 'R301');
        }
        return v;
      case '~':
        if (v is int) return ~v;
        if (v is BigInt) return ~v;
        throw QudsRuntimeException('Bitwise `~` requires an int.', span);
      default:
        throw QudsRuntimeException('Unknown unary operator `$op`.', span);
    }
  }

  Future<Object?> _evalBinary(
    Expression leftExpr,
    String op,
    Expression rightExpr,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    // Short-circuiting operators evaluate left-to-right!
    if (op == 'and' || op == '&&') {
      final l = _expectBool(await _evalExpr(leftExpr, env), leftExpr.span);
      if (!l) return false;
      return _expectBool(await _evalExpr(rightExpr, env), rightExpr.span);
    }
    if (op == 'or' || op == '||') {
      final l = _expectBool(await _evalExpr(leftExpr, env), leftExpr.span);
      if (l) return true;
      return _expectBool(await _evalExpr(rightExpr, env), rightExpr.span);
    }
    if (op == '??') {
      final l = await _evalExpr(leftExpr, env);
      return l ?? await _evalExpr(rightExpr, env);
    }

    String? literalSuffixOf(Expression e) {
      if (e is UnitLiteral) return e.suffix;
      if (e is DurationLiteral) {
        final m =
            RegExp(r'^[0-9][0-9_]*(?:\.[0-9_]+)?(?:[eE][+-]?[0-9_]+)?(.+)$')
                .firstMatch(e.raw);
        return m?.group(1);
      }
      return null;
    }

    bool literalCanBeType(Expression e, String typeName) {
      if (typeName == 'Duration') return e is DurationLiteral;
      final unit = _units[typeName];
      if (unit == null) return false;
      final suffix = literalSuffixOf(e);
      return suffix != null && unit.factors.containsKey(suffix);
    }

    final savedExpected = _expectedUnitName;
    if (_expectedUnitName == null &&
        (leftExpr is DurationLiteral || leftExpr is UnitLiteral)) {
      if (rightExpr is UnitLiteral) {
        final matches = [
          for (final u in _units.values)
            if (u.factors.containsKey(rightExpr.suffix)) u.name,
        ];
        if (matches.length == 1) {
          final rUnit = matches.single;
          if (op == '*' || op == '/' || op == '~/') {
            final compoundLefts = <String>{};
            for (final entry in _compoundUnitRules.entries) {
              final (lType, opKey, rType) = entry.key;
              if (opKey == op &&
                  rType == rUnit &&
                  literalCanBeType(leftExpr, lType)) {
                compoundLefts.add(lType);
              }
            }
            if (op == '/' && literalCanBeType(leftExpr, rUnit)) {
              compoundLefts.add(rUnit);
            }
            if (compoundLefts.length == 1) {
              _expectedUnitName = compoundLefts.single;
            }
          } else {
            _expectedUnitName = rUnit;
          }
        }
      } else if (rightExpr is DurationLiteral && (op == '/' || op == '*')) {
        final compoundLefts = <String>{};
        for (final entry in _compoundUnitRules.entries) {
          final (lType, opKey, rType) = entry.key;
          if (opKey == op &&
              literalCanBeType(leftExpr, lType) &&
              literalCanBeType(rightExpr, rType)) {
            compoundLefts.add(lType);
          }
        }
        if (compoundLefts.length == 1) {
          _expectedUnitName = compoundLefts.single;
        }
      } else if (rightExpr is Identifier) {
        final rVal = env.resolveSlot(rightExpr.name)?.value;
        final rTypeName = rVal is QudsUnitValue
            ? rVal.unitType.name
            : (rVal is Duration ? 'Duration' : null);
        if (rTypeName != null) {
          if (op == '*' || op == '/' || op == '~/') {
            final compoundLefts = <String>{};
            for (final entry in _compoundUnitRules.entries) {
              final (lType, opKey, rType) = entry.key;
              if (opKey == op &&
                  rType == rTypeName &&
                  literalCanBeType(leftExpr, lType)) {
                compoundLefts.add(lType);
              }
            }
            if (op == '/' &&
                _units.containsKey(rTypeName) &&
                literalCanBeType(leftExpr, rTypeName)) {
              compoundLefts.add(rTypeName);
            }
            if (compoundLefts.length == 1) {
              _expectedUnitName = compoundLefts.single;
            }
          } else if (_units.containsKey(rTypeName) &&
              literalCanBeType(leftExpr, rTypeName)) {
            _expectedUnitName = rTypeName;
          }
        }
      }
    }
    final Object? left;
    final Object? right;
    try {
      left = await _evalExpr(leftExpr, env);
      final leftTypeName = left is QudsUnitValue
          ? left.unitType.name
          : (left is Duration ? 'Duration' : null);
      if (leftTypeName != null &&
          (rightExpr is DurationLiteral || rightExpr is UnitLiteral)) {
        if (op == '*' || op == '/' || op == '~/') {
          final candidates = <String>{};
          for (final entry in _compoundUnitRules.entries) {
            final (lType, opKey, rType) = entry.key;
            if (lType == leftTypeName &&
                opKey == op &&
                literalCanBeType(rightExpr, rType)) {
              if (savedExpected == null || entry.value == savedExpected) {
                candidates.add(rType);
              }
            }
          }
          if (op == '/' &&
              left is QudsUnitValue &&
              literalCanBeType(rightExpr, leftTypeName)) {
            if (savedExpected == null || savedExpected == 'double') {
              candidates.add(leftTypeName);
            }
          }
          if (candidates.length == 1) {
            _expectedUnitName = candidates.single;
          } else if (left is QudsUnitValue && op != '*' && candidates.isEmpty) {
            _expectedUnitName = leftTypeName;
          } else {
            _expectedUnitName = savedExpected;
          }
        } else if (left is QudsUnitValue) {
          _expectedUnitName = leftTypeName;
        } else {
          _expectedUnitName = savedExpected;
        }
      } else {
        _expectedUnitName = savedExpected;
      }
      right = await _evalExpr(rightExpr, env);
    } finally {
      _expectedUnitName = savedExpected;
    }
    return _applyBinaryOp(left, op, right, span);
  }

  Future<Object?> _applyBinaryOp(
    Object? left,
    String op,
    Object? right,
    SourceSpan span,
  ) async {
    if (left is QudsTypedBuffer || right is QudsTypedBuffer) {
      return QudsTypedBuffer.applyBinaryOp(left, op, right, span);
    }
    // Type-safe `flags` bitflag operations (`|`, `&`, `^`, `-`, `in`, `not in`, `==`, `!=`).
    if (left is QudsFlagsValue || right is QudsFlagsValue) {
      if (op == '==') return qudsEquals(left, right);
      if (op == '!=') return !qudsEquals(left, right);
      if (left is QudsFlagsValue &&
          right is QudsFlagsValue &&
          left.flagsType.name == right.flagsType.name) {
        return switch (op) {
          '|' => left.flagsType.wrap(left.mask | right.mask),
          '&' => left.flagsType.wrap(left.mask & right.mask),
          '^' => left.flagsType.wrap(left.mask ^ right.mask),
          '-' => left.flagsType.wrap(left.mask & ~right.mask),
          'in' => right.containsFlag(left),
          'not in' => !right.containsFlag(left),
          _ => throw QudsRuntimeException(
              'Operator `$op` is not defined for flags `${left.flagsType.name}`.',
              span),
        };
      }
      throw QudsRuntimeException(
        'Operator `$op` is not defined for `${qudsTypeName(left)}` and `${qudsTypeName(right)}`.',
        span,
      );
    }
    // Compound compile-time unit algebra (including Duration <-> unit).
    if ((left is QudsUnitValue || left is Duration) &&
        (right is QudsUnitValue || right is Duration) &&
        (left is QudsUnitValue || right is QudsUnitValue)) {
      final lName = left is QudsUnitValue ? left.unitType.name : 'Duration';
      final rName = right is QudsUnitValue ? right.unitType.name : 'Duration';
      final compoundTarget = _compoundUnitRules[(lName, op, rName)];
      if (compoundTarget != null) {
        final num lVal = left is QudsUnitValue
            ? left.value
            : (left as Duration).inMicroseconds / 1000000.0;
        final num rVal = right is QudsUnitValue
            ? right.value
            : (right as Duration).inMicroseconds / 1000000.0;
        final num raw = switch (op) {
          '*' => (lVal is int &&
                  rVal is int &&
                  _units[compoundTarget]?.isInt == true)
              ? lVal * rVal
              : lVal.toDouble() * rVal.toDouble(),
          '/' => lVal.toDouble() / rVal.toDouble(),
          '~/' => lVal ~/ rVal,
          _ => throw QudsRuntimeException(
              'Unsupported compound unit operator `$op`.', span),
        };
        if (compoundTarget == 'Duration') {
          return Duration(microseconds: (raw.toDouble() * 1000000.0).round());
        }
        return _units[compoundTarget]!.wrapBase(raw);
      }
    }
    // Unit arithmetic and comparisons.
    if (left is QudsUnitValue || right is QudsUnitValue) {
      if (op == '==') return qudsEquals(left, right);
      if (op == '!=') return !qudsEquals(left, right);
      if (left is QudsUnitValue && right is QudsUnitValue) {
        if (left.unitType.name != right.unitType.name) {
          throw QudsRuntimeException(
            'Cannot combine incompatible units `${left.unitType.name}` and `${right.unitType.name}`.',
            span,
          );
        }
        return switch (op) {
          '+' => left.unitType.wrapBase(left.value + right.value),
          '-' => left.unitType.wrapBase(left.value - right.value),
          '/' => left.value.toDouble() / right.value.toDouble(),
          '<' => left.value < right.value,
          '<=' => left.value <= right.value,
          '>' => left.value > right.value,
          '>=' => left.value >= right.value,
          _ => throw QudsRuntimeException(
              'Operator `$op` is not defined for unit `${left.unitType.name}`.',
              span),
        };
      }
      if (left is QudsUnitValue && right is num) {
        return switch (op) {
          '*' => left.unitType.wrapBase(left.unitType.isInt
              ? (left.value as int) * (right as int)
              : left.value.toDouble() * right.toDouble()),
          '/' when !left.unitType.isInt =>
            left.unitType.wrapBase(left.value.toDouble() / right.toDouble()),
          '~/' when left.unitType.isInt =>
            left.unitType.wrapBase((left.value as int) ~/ (right as int)),
          _ => throw QudsRuntimeException(
              'Operator `$op` is not defined for `${left.unitType.name}` and `${qudsTypeName(right)}`.',
              span),
        };
      }
      if (left is num && right is QudsUnitValue && op == '*') {
        return right.unitType.wrapBase(right.unitType.isInt
            ? (left as int) * (right.value as int)
            : left.toDouble() * right.value.toDouble());
      }
      throw QudsRuntimeException(
        'Operator `$op` is not defined for `${qudsTypeName(left)}` and `${qudsTypeName(right)}`.',
        span,
      );
    }

    // Operator overloading on user-defined classes, augments, and extensions
    if (left is QudsInstance || _extensionOperators.isNotEmpty) {
      final overload = _resolveOperatorOverload(left, op, [right]);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          return _invokeExtension(fn, left, [right], const {}, span);
        }
        return invokeCallable(
            fn.bind(left as QudsInstance), [right], const {}, span);
      }
    }

    if (left is List &&
        right is num &&
        const {'<', '<=', '>', '>=', '==', '!='}.contains(op)) {
      bool cmpNum(num a) => switch (op) {
            '<' => a < right,
            '<=' => a <= right,
            '>' => a > right,
            '>=' => a >= right,
            '==' => a == right,
            '!=' => a != right,
            _ => false,
          };
      if (left.isEmpty) return <bool>[];
      if (left.first is num) {
        return <bool>[
          for (final e in left)
            if (e is num)
              cmpNum(e)
            else
              throw QudsRuntimeException(
                  'Expected numeric element in broadcast comparison.', span)
        ];
      }
      if (left.first is List) {
        return <List<bool>>[
          for (final row in left)
            if (row is List)
              <bool>[
                for (final e in row)
                  if (e is num)
                    cmpNum(e)
                  else
                    throw QudsRuntimeException(
                        'Expected numeric element in 2D broadcast comparison.',
                        span)
              ]
            else
              throw QudsRuntimeException(
                  'Expected List row in 2D broadcast comparison.', span)
        ];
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
          final rhs =
              right is String ? right : formatValueForOutput(right, span);
          final out = left + (rhs is Future<String> ? await rhs : rhs);
          _checkStringLength(out.length, span);
          return out;
        }
        if (left is List && right is List) {
          final out = [...left, ...right];
          _checkCollectionSize(out.length, span);
          return out;
        }
        if (left is Duration && right is Duration) return left + right;
        throw QudsRuntimeException(
            'Operator `+` not defined for `${qudsTypeName(left)}` and `${qudsTypeName(right)}`.',
            span);
      case '-':
        if (left is num && right is num) return left - right;
        if (left is BigInt && right is BigInt) return left - right;
        if (left is Duration && right is Duration) return left - right;
        throw QudsRuntimeException(
            'Operator `-` not defined for `${qudsTypeName(left)}` and `${qudsTypeName(right)}`.',
            span);
      case '*':
        if (left is num && right is num) return left * right;
        if (left is BigInt && right is BigInt) return left * right;
        if (left is String && right is int) {
          _checkStringLength(left.length * math.max(0, right), span);
          return left * right;
        }
        if (left is Duration && right is num) return left * right;
        throw QudsRuntimeException(
            'Operator `*` not defined for `${qudsTypeName(left)}` and `${qudsTypeName(right)}`.',
            span);
      case '/':
        if (left is num && right is num) return left / right;
        if (left is BigInt && right is BigInt) return left / right;
        throw QudsRuntimeException(
            'Operator `/` not defined for `${qudsTypeName(left)}` and `${qudsTypeName(right)}`.',
            span);
      case '~/':
        if (left is num && right is num) {
          if (right == 0) {
            throw QudsRuntimeException('Integer division by zero.', span);
          }
          return left ~/ right;
        }
        if (left is BigInt && right is BigInt) return left ~/ right;
        throw QudsRuntimeException(
            'Operator `~/` requires numeric operands.', span);
      case '%':
        if (left is num && right is num) {
          if (right == 0) {
            throw QudsRuntimeException('Remainder by zero.', span);
          }
          return left % right;
        }
        if (left is BigInt && right is BigInt) return left % right;
        throw QudsRuntimeException(
            'Operator `%` requires numeric operands.', span);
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
        throw QudsRuntimeException(
            'Operator `**` requires numeric operands.', span);
      case '<':
        return _compare(left, right, span) < 0;
      case '<=':
        return _compare(left, right, span) <= 0;
      case '>':
        return _compare(left, right, span) > 0;
      case '>=':
        return _compare(left, right, span) >= 0;
      case '&':
        if (left is int && right is int) return left & right;
        if (left is BigInt && right is BigInt) return left & right;
        throw QudsRuntimeException('Bitwise `&` requires integers.', span);
      case '|':
        if (left is int && right is int) return left | right;
        if (left is BigInt && right is BigInt) return left | right;
        throw QudsRuntimeException('Bitwise `|` requires integers.', span);
      case '^':
        if (left is int && right is int) return left ^ right;
        if (left is BigInt && right is BigInt) return left ^ right;
        throw QudsRuntimeException('Bitwise `^` requires integers.', span);
      case '<<':
        if (left is int && right is int) return left << right;
        if (left is BigInt && right is int) return left << right;
        throw QudsRuntimeException('Bitwise `<<` requires integers.', span);
      case '>>':
        if (left is int && right is int) return left >> right;
        if (left is BigInt && right is int) return left >> right;
        throw QudsRuntimeException('Bitwise `>>` requires integers.', span);
      case '>>>':
        if (left is int && right is int) return left >>> right;
        throw QudsRuntimeException('Bitwise `>>>` requires integers.', span);
      case 'in':
        return _contains(right, left, span);
      case 'not in':
        return !_contains(right, left, span);
      default:
        throw QudsRuntimeException('Unknown binary operator `$op`.', span);
    }
  }

  int _compare(Object? a, Object? b, SourceSpan span) {
    if (a is num && b is num) return a.compareTo(b);
    if (a is BigInt && b is BigInt) return a.compareTo(b);
    if (a is String && b is String) return a.compareTo(b);
    if (a is Duration && b is Duration) return a.compareTo(b);
    if (a is DateTime && b is DateTime) return a.compareTo(b);
    throw QudsRuntimeException(
        'Cannot compare `${qudsTypeName(a)}` and `${qudsTypeName(b)}`.', span);
  }

  bool _contains(Object? container, Object? item, SourceSpan span) {
    if (container is QudsRange) return container.containsValue(item);
    if (container is List) return container.any((e) => qudsEquals(e, item));
    if (container is Set) return container.any((e) => qudsEquals(e, item));
    if (container is Map) return container.containsKey(item);
    if (container is String && item is String) return container.contains(item);
    throw QudsRuntimeException(
        'Operator `in` is not supported on `${qudsTypeName(container)}`.',
        span);
  }

  Future<(List<Object?>, Map<String, Object?>)> _evalArguments(
    List<Argument> arguments,
    QudsEnvironment env,
  ) async {
    final pos = <Object?>[];
    final named = <String, Object?>{};
    for (final arg in arguments) {
      if (arg.name != null) {
        named[arg.name!] = await _evalExpr(arg.value, env);
      } else if (arg.value is SpreadElement) {
        final spread = arg.value as SpreadElement;
        final seq = await _evalExpr(spread.operand, env);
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
        pos.add(await _evalExpr(arg.value, env));
      }
    }
    return (pos, named);
  }

// -------------------------------------------------------------------------
  // Index, Slice & Member Access
  // -------------------------------------------------------------------------

  Future<Object?> _evalIndexRead(
    Object? container,
    Object? index,
    SourceSpan span,
  ) async {
    if (_extensionOperators.isNotEmpty) {
      final overload = _resolveOperatorOverload(container, '[]', [index]);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          return _invokeExtension(fn, container, [index], const {}, span);
        }
        return invokeCallable(
            fn.bind(container as QudsInstance), [index], const {}, span);
      }
    }
    if (container is QudsBijection) {
      return container.lookupDirect(index, span);
    }
    if (container is List) {
      if (index is List) {
        if (index.isEmpty) {
          if (container.isNotEmpty) {
            throw QudsRuntimeException(
                'Boolean mask length 0 does not match list length ${container.length}.',
                span);
          }
          return <Object?>[];
        }
        if (index.first is bool) {
          if (index.length != container.length) {
            throw QudsRuntimeException(
                'Boolean mask length ${index.length} does not match list length ${container.length}.',
                span);
          }
          return <Object?>[
            for (var i = 0; i < container.length; i++)
              if (index[i] == true) container[i]
          ];
        }
        if (index.first is List) {
          if (index.length != container.length) {
            throw QudsRuntimeException(
                'Boolean mask row count ${index.length} does not match matrix row count ${container.length}.',
                span);
          }
          final out = <Object?>[];
          for (var r = 0; r < container.length; r++) {
            final row = container[r];
            final mrow = index[r];
            if (row is! List || mrow is! List) {
              throw QudsRuntimeException(
                  'Expected 2D list and 2D boolean mask.', span);
            }
            if (row.length != mrow.length) {
              throw QudsRuntimeException(
                  'Boolean mask row $r length ${mrow.length} does not match matrix row length ${row.length}.',
                  span);
            }
            for (var c = 0; c < row.length; c++) {
              if (mrow[c] == true) out.add(row[c]);
            }
          }
          return out;
        }
      }
      final idx = _expectInt(index, span);
      final resolved = idx < 0 ? container.length + idx : idx;
      if (resolved < 0 || resolved >= container.length) {
        throw QudsRuntimeException(
            'List index $idx out of range (length ${container.length}).', span);
      }
      return container[resolved];
    }
    if (container is Map) {
      return container[index];
    }
    if (container is QudsTypedBuffer) {
      final idx = _expectInt(index, span);
      return container.getAt(idx, span);
    }
    if (container is String) {
      final idx = _expectInt(index, span);
      final resolved = idx < 0 ? container.length + idx : idx;
      if (resolved < 0 || resolved >= container.length) {
        throw QudsRuntimeException(
            'String index $idx out of range (length ${container.length}).',
            span);
      }
      return container[resolved];
    }
    if (container is QudsInstance) {
      final overload = _resolveOperatorOverload(container, '[]', [index]);
      if (overload != null) {
        final (fn, isExt) = overload;
        if (isExt) {
          return _invokeExtension(fn, container, [index], const {}, span);
        }
        return invokeCallable(fn.bind(container), [index], const {}, span);
      }
    }
    throw QudsRuntimeException(
        'Cannot index value of type `${qudsTypeName(container)}`.', span);
  }

  Object? _evalSlice(
    Object? container,
    int? start,
    int? end,
    bool inclusive,
    SourceSpan span, {
    int? step,
  }) {
    int clamp(int val, int len) {
      var v = val < 0 ? len + val : val;
      if (v < 0) v = 0;
      if (v > len) v = len;
      return v;
    }

    if (step != null) {
      if (step == 0) {
        throw QudsRuntimeException('Slice step cannot be zero.', span);
      }
      if (container is List) {
        final len = container.length;
        final out = <Object?>[];
        if (step > 0) {
          var s = start == null ? 0 : (start < 0 ? len + start : start);
          if (s < 0) s = 0;
          if (s > len) s = len;
          var e = end == null
              ? len
              : (end < 0 ? len + end : end) + (inclusive ? 1 : 0);
          if (e < 0) e = 0;
          if (e > len) e = len;
          for (var i = s; i < e; i += step) {
            out.add(container[i]);
          }
        } else {
          var s = start == null ? len - 1 : (start < 0 ? len + start : start);
          if (s < -1) s = -1;
          if (s >= len) s = len - 1;
          var e = end == null
              ? -1
              : (end < 0 ? len + end : end) - (inclusive ? 1 : 0);
          if (e < -1) e = -1;
          if (e >= len) e = len - 1;
          for (var i = s; i > e; i += step) {
            out.add(container[i]);
          }
        }
        return out;
      }
      if (container is String) {
        final len = container.length;
        final out = StringBuffer();
        if (step > 0) {
          var s = start == null ? 0 : (start < 0 ? len + start : start);
          if (s < 0) s = 0;
          if (s > len) s = len;
          var e = end == null
              ? len
              : (end < 0 ? len + end : end) + (inclusive ? 1 : 0);
          if (e < 0) e = 0;
          if (e > len) e = len;
          for (var i = s; i < e; i += step) {
            out.writeCharCode(container.codeUnitAt(i));
          }
        } else {
          var s = start == null ? len - 1 : (start < 0 ? len + start : start);
          if (s < -1) s = -1;
          if (s >= len) s = len - 1;
          var e = end == null
              ? -1
              : (end < 0 ? len + end : end) - (inclusive ? 1 : 0);
          if (e < -1) e = -1;
          if (e >= len) e = len - 1;
          for (var i = s; i > e; i += step) {
            out.writeCharCode(container.codeUnitAt(i));
          }
        }
        return out.toString();
      }
      throw QudsRuntimeException(
          'Cannot slice value of type `${qudsTypeName(container)}`.', span);
    }

    if (container is List) {
      final len = container.length;
      final s = start == null ? 0 : clamp(start, len);
      final rawEnd =
          end == null ? len : (end < 0 ? len + end : end) + (inclusive ? 1 : 0);
      final e = rawEnd.clamp(s, len);
      return container.sublist(s, e);
    }
    if (container is String) {
      final len = container.length;
      final s = start == null ? 0 : clamp(start, len);
      final rawEnd =
          end == null ? len : (end < 0 ? len + end : end) + (inclusive ? 1 : 0);
      final e = rawEnd.clamp(s, len);
      return container.substring(s, e);
    }
    throw QudsRuntimeException(
        'Cannot slice value of type `${qudsTypeName(container)}`.', span);
  }

  (PropertyDeclaration, QudsEnvironment)? _lookupExtensionProperty(
      Object receiver, String name) {
    for (final k in _extensionKeysFor(receiver)) {
      final hit = _extensionProperties[k]?[name];
      if (hit != null) return hit;
    }
    return null;
  }

  Future<List<Object?>> _mergeSort(
      List<Object?> list, Object? cmp, SourceSpan span) async {
    if (list.length <= 1) return list;
    final mid = list.length ~/ 2;
    final left = await _mergeSort(list.sublist(0, mid), cmp, span);
    final right = await _mergeSort(list.sublist(mid), cmp, span);
    final merged = <Object?>[];
    var i = 0;
    var j = 0;
    while (i < left.length && j < right.length) {
      final res =
          await invokeCallable(cmp, [left[i], right[j]], const {}, span);
      if ((res as num) <= 0) {
        merged.add(left[i++]);
      } else {
        merged.add(right[j++]);
      }
    }
    while (i < left.length) {
      merged.add(left[i++]);
    }
    while (j < right.length) {
      merged.add(right[j++]);
    }
    return merged;
  }

  void _requireMutation(String operation, SourceSpan span) {
    if (!allowMutation) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.featureDisabled,
        'Mutation (`$operation`) is disabled by the active execution policy.',
        span,
        stackFrames: stackFrames,
      );
    }
  }

  FutureOr<Object?> _applyConversion(
      Object? value, String targetType, bool safe, SourceSpan span,
      {QudsEnvironment? env}) {
    final nullable = targetType.endsWith('?');
    final base = _baseTypeName(targetType);

    if (value == null) {
      if (nullable) return null;
      if (safe) return null;
      throw QudsThrownValue(
          QudsConversionError('Cannot convert `null` to `$targetType`.'),
          span,
          stackFrames);
    }

    if (_customConversions.isNotEmpty) {
      for (final conv in _customConversions) {
        if (conv.parameters.length == 1 &&
            _baseTypeName(conv.returnType) == base &&
            _matchesType(value, conv.parameters.first.type)) {
          return _invokeCustomConversion(conv, value, safe, span);
        }
      }
    }

    // Convert a QudsUnitValue to a scale (`d to km`, `d to Distance.km`)
    // or to its underlying numeric type (`d to double`, `size to int`).
    if (value is QudsUnitValue) {
      final unit = value.unitType;
      String? scaleName;
      if (unit.factors.containsKey(base)) {
        scaleName = base;
      } else if (base.startsWith('${unit.name}.')) {
        final candidate = base.substring(unit.name.length + 1);
        if (unit.factors.containsKey(candidate)) scaleName = candidate;
      }
      if (scaleName != null) {
        return value.value.toDouble() / unit.factors[scaleName]!.toDouble();
      }
      if (base == unit.underlyingType) return value.value;
      if (unit.isInt && base == 'double') return value.value.toDouble();
    }

    // Convert a QudsFlagsValue to its underlying bits (`perms to int` / `to BigInt`).
    if (value is QudsFlagsValue) {
      if (base == (value.flagsType.usesBigInt ? 'BigInt' : 'int')) {
        return value.bits;
      }
    }

    // Convert raw bits (`int` or `BigInt`) to a `flags` type (`raw to? Permission` / `raw to Permission`).
    final targetFlagsObj = (env ?? globalEnv).resolveSlot(base)?.value;
    if (targetFlagsObj is QudsFlagsType) {
      final wrapped = targetFlagsObj.tryFromBits(value);
      if (wrapped != null) return wrapped;
      if (safe || nullable) return null;
      throw QudsThrownValue(
        QudsConversionError('Cannot convert `$value` to `$base`.'),
        span,
        stackFrames,
      );
    }
    if (targetFlagsObj is QudsLiteralUnion) {
      if (targetFlagsObj.valueSet.contains(value)) return value;
      if (safe || nullable) return null;
      throw QudsThrownValue(
        QudsConversionError('Cannot convert `$value` to `$base`.'),
        span,
        stackFrames,
      );
    }

    // Unwrap an extensionType instance (`port to int` / `port to? int`).
    if (value is QudsInstance &&
        value.qudsClass.declaration.kind == 'extensionType' &&
        value.qudsClass.declaration.fields.length == 1) {
      final repType = value.qudsClass.declaration.fields.single.type;
      if (_baseTypeName(repType) == base) {
        return value.fields['value'];
      }
    }

    // Wrap into an extensionType (`8080 to Port` / `8080 to? Port`).
    final lookupEnv = env ?? globalEnv;
    Object? targetObj = lookupEnv.resolveSlot(base)?.value;
    if (targetObj == null && base.contains('.')) {
      final parts = base.split('.');
      Object? cur = lookupEnv.resolveSlot(parts.first)?.value;
      for (var i = 1; i < parts.length && cur != null; i++) {
        if (cur is QudsNamespace) {
          cur = cur.members[parts[i]];
        } else {
          cur = null;
        }
      }
      targetObj = cur;
    }
    if (targetObj is QudsClass &&
        targetObj.declaration.kind == 'extensionType' &&
        targetObj.declaration.fields.length == 1) {
      final repType = targetObj.declaration.fields.single.type;
      if (_matchesType(value, repType, env: lookupEnv)) {
        return _wrapExtensionType(targetObj, value, targetType, safe, span);
      }
    }

    try {
      switch (base) {
        case 'int':
          if (value is int) return value;
          if (value is double) return value.toInt();
          if (value is BigInt) return value.toInt();
          if (value is String) {
            final parsed = int.tryParse(value.trim());
            if (parsed != null) return parsed;
            if (safe) return null;
            throw QudsConversionError('Cannot convert "$value" to int.');
          }
          if (value is bool) return value ? 1 : 0;
          break;
        case 'double':
          if (value is double) return value;
          if (value is int) return value.toDouble();
          if (value is BigInt) return value.toDouble();
          if (value is String) {
            final parsed = double.tryParse(value.trim());
            if (parsed != null) return parsed;
            if (safe) return null;
            throw QudsConversionError('Cannot convert "$value" to double.');
          }
          break;
        case 'num':
          if (value is num) return value;
          if (value is String) {
            final parsed = num.tryParse(value.trim());
            if (parsed != null) return parsed;
            if (safe) return null;
            throw QudsConversionError('Cannot convert "$value" to num.');
          }
          break;
        case 'String':
          return qudsFormatValue(value);
        case 'bool':
          if (value is bool) return value;
          if (value is String) {
            final lower = value.trim().toLowerCase();
            if (lower == 'true') return true;
            if (lower == 'false') return false;
          }
          if (value is int) return value != 0;
          break;
        case 'BigInt':
          if (value is BigInt) return value;
          if (value is int) return BigInt.from(value);
          if (value is String) {
            final parsed = BigInt.tryParse(value.trim());
            if (parsed != null) return parsed;
          }
          break;
        case 'List':
          if (value is List) return value.toList();
          if (value is Iterable) return value.toList();
          break;
        case 'Set':
          if (value is Set) return value.toSet();
          if (value is Iterable) return value.toSet();
          break;
      }
      if (safe) return null;
      throw QudsConversionError(
          'Cannot convert `${qudsTypeName(value)}` to `$targetType`.');
    } on QudsConversionError catch (e) {
      if (safe) return null;
      throw QudsThrownValue(e, span, stackFrames);
    }
  }

  Future<Object?> _invokeCustomConversion(
    QudsUserFunction conv,
    Object? value,
    bool safe,
    SourceSpan span,
  ) async {
    try {
      return await invokeCallable(conv, [value], const {}, span);
    } on QudsPolicyViolationException {
      rethrow;
    } catch (_) {
      if (safe) return null;
      rethrow;
    }
  }

  Future<Object?> _evalRadixLiteral(
      String raw, SourceSpan span, QudsEnvironment env) async {
    final ParsedRadixLiteral info;
    try {
      info = parseRadixLiteralText(raw);
    } on FormatException catch (e) {
      throw QudsRuntimeException(e.message, span, code: 'E006');
    }
    final klass = await _ensureExactMathClass('RadixNumber', span, env);
    return _instantiateClass(
      klass,
      const [],
      {'digits': info.digits, 'scale': info.scale, 'base': info.base},
      span,
    );
  }

  Future<Object?> _evalDecimalLiteral(
      String raw, SourceSpan span, QudsEnvironment env) async {
    final ParsedDecimalLiteral info;
    try {
      info = parseDecimalLiteralText(raw);
    } on FormatException catch (e) {
      throw QudsRuntimeException(e.message, span, code: 'E006');
    }
    final klass = await _ensureExactMathClass('Decimal', span, env);
    return _instantiateClass(
      klass,
      const [],
      {'digits': info.digits, 'scale': info.scale},
      span,
    );
  }

  Future<QudsClass> _ensureExactMathClass(
      String name, SourceSpan span, QudsEnvironment env) async {
    final existing =
        env.resolveSlot(name)?.value ?? globalEnv.resolveSlot(name)?.value;
    if (existing is QudsClass) return existing;
    if (onImport != null) {
      await onImport!(
        ImportDeclaration('quds:math::exact::decimal', null, span,
            show: [name]),
        globalEnv,
      );
      final loaded =
          env.resolveSlot(name)?.value ?? globalEnv.resolveSlot(name)?.value;
      if (loaded is QudsClass) return loaded;
    }
    throw QudsRuntimeException(
      'Exact literal requires `$name` from `quds:math::exact::decimal`.',
      span,
      code: 'E900',
    );
  }

  Future<Object?> _wrapExtensionType(
    QudsClass klass,
    Object? value,
    String targetType,
    bool safe,
    SourceSpan span,
  ) async {
    try {
      return await _instantiateClass(klass, [value], const {}, span);
    } on QudsPolicyViolationException {
      rethrow;
    } on QudsThrownValue {
      if (safe) return null;
      throw QudsThrownValue(
        QudsConversionError('Cannot convert `$value` to `$targetType`.'),
        span,
        stackFrames,
      );
    }
  }

  void _applyDeepWithPath(
    QudsInstance target,
    List<String> segments,
    int depth,
    Object? value,
    SourceSpan span,
    Map<String, QudsInstance> clonedByPath,
    String prefix,
  ) {
    final key = segments[depth];
    if (depth == segments.length - 1) {
      target.fields[key] = value;
      return;
    }
    final nextPrefix = prefix.isEmpty ? key : '$prefix.$key';
    var nextInst = clonedByPath[nextPrefix];
    if (nextInst == null) {
      final nested = target.fields[key];
      if (nested is! QudsInstance) {
        throw QudsRuntimeException(
          'Deep `with` field `$key` is `${qudsTypeName(nested)}`, expected a class instance.',
          span,
        );
      }
      nextInst = QudsInstance(
          nested.qudsClass, Map<String, Object?>.from(nested.fields));
      clonedByPath[nextPrefix] = nextInst;
      target.fields[key] = nextInst;
    }
    _applyDeepWithPath(
      nextInst,
      segments,
      depth + 1,
      value,
      span,
      clonedByPath,
      nextPrefix,
    );
  }

  Object _evalDurationOrUnit(int microseconds, String raw, SourceSpan span) {
    if (_units.isNotEmpty) {
      final match =
          RegExp(r'^([0-9][0-9_]*(?:\.[0-9_]+)?(?:[eE][+-]?[0-9_]+)?)(.+)$')
              .firstMatch(raw);
      if (match != null) {
        final numPart = match.group(1)!.replaceAll('_', '');
        final suffix = match.group(2)!;
        final isFloat = numPart.contains('.') ||
            numPart.contains('e') ||
            numPart.contains('E');
        final matches = [
          for (final u in _units.values)
            if (u.factors.containsKey(suffix)) u,
        ];
        if (matches.isNotEmpty) {
          if (_expectedUnitName == 'Duration') {
            return Duration(microseconds: microseconds);
          }
          if (_expectedUnitName != null) {
            final exact =
                matches.where((u) => u.name == _expectedUnitName).firstOrNull;
            if (exact != null) {
              return _constructUnitLiteral(
                  exact, numPart, suffix, isFloat, span);
            }
          }
          throw QudsRuntimeException(
            'Ambiguous unit suffix `$suffix`: matches ${matches.map((u) => u.name).join(', ')} and Duration.',
            span,
          );
        }
      }
    }
    return Duration(microseconds: microseconds);
  }

  Object _evalUnitLiteral(
      String numberText, String suffix, bool isFloat, SourceSpan span) {
    final matches = [
      for (final u in _units.values)
        if (u.factors.containsKey(suffix)) u,
    ];
    if (matches.isEmpty) {
      throw QudsRuntimeException('Unknown unit suffix `$suffix`.', span);
    }
    QudsUnitType chosen;
    if (matches.length == 1) {
      chosen = matches.single;
    } else if (_expectedUnitName != null) {
      final exact =
          matches.where((u) => u.name == _expectedUnitName).firstOrNull;
      if (exact == null) {
        throw QudsRuntimeException('Ambiguous unit suffix `$suffix`.', span);
      }
      chosen = exact;
    } else {
      throw QudsRuntimeException(
        'Ambiguous unit suffix `$suffix`: matches ${matches.map((u) => u.name).join(' and ')}.',
        span,
      );
    }
    return _constructUnitLiteral(chosen, numberText, suffix, isFloat, span);
  }

  QudsUnitValue _constructUnitLiteral(
    QudsUnitType unit,
    String numberText,
    String suffix,
    bool isFloat,
    SourceSpan span,
  ) {
    if (unit.isInt && isFloat) {
      throw QudsRuntimeException(
        'Unit `${unit.name}` wraps int and cannot use fractional literal `$numberText$suffix`.',
        span,
      );
    }
    final num amount =
        unit.isInt ? int.parse(numberText) : double.parse(numberText);
    return unit.fromScale(suffix, amount, span);
  }

  Future<void> _tryCloseResource(Object? resource, SourceSpan span) async {
    if (resource is QudsInstance) {
      final close = resource.qudsClass.lookupMethod('close') ??
          resource.qudsClass.lookupMethod('dispose');
      if (close != null) {
        await invokeCallable(close.bind(resource), const [], const {}, span);
      }
    }
  }

  bool _expectBool(Object? v, SourceSpan span) {
    if (v is bool) return v;
    throw QudsRuntimeException(
        'Expected `bool`, got `${qudsTypeName(v)}` (${qudsFormatValue(v)}).',
        span,
        code: 'E300');
  }

  int _expectInt(Object? v, SourceSpan span) {
    if (v is int) return v;
    throw QudsRuntimeException(
        'Expected `int`, got `${qudsTypeName(v)}` (${qudsFormatValue(v)}).',
        span,
        code: 'E300');
  }

  void _assignIndexSync(
      Object? container, Object? idx, Object? rhs, SourceSpan span) {
    if (container is QudsTypedBuffer && idx is int) {
      container.setAt(idx, rhs, span);
      return;
    }
    if (container is List && idx is int) {
      if (idx < 0 || idx >= container.length) {
        throw QudsRuntimeException(
          'Index $idx out of bounds for List of length ${container.length}.',
          span,
          code: 'R302',
        );
      }
      container[idx] = _coerceForList(container, rhs);
      return;
    }
    if (container is Map) {
      container[idx] = rhs;
      return;
    }
    throw QudsRuntimeException(
      'Cannot index-assign on `${qudsTypeName(container)}`.',
      span,
    );
  }

  Future<List<Object?>> _evalListTailAsync(
    List<Object?> out,
    List<Expression> elements,
    int startIndex,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    for (var i = startIndex; i < elements.length; i++) {
      await _collectElement(elements[i], out, env);
      _checkCollectionSize(out.length, span);
    }
    return out;
  }

  Future<Map<Object?, Object?>> _evalMapTailAsync(
    Map<Object?, Object?> out,
    List<Expression> keys,
    List<Expression> values,
    int startIndex,
    Object? pendingKey,
    Future<Object?>? pendingVal,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    final k0 = pendingKey is Future<Object?> ? await pendingKey : pendingKey;
    final v0 = pendingVal != null
        ? await pendingVal
        : await _evalExprFast(values[startIndex], env);
    out[k0] = v0;
    for (var i = startIndex + 1; i < keys.length; i++) {
      final k = await _evalExprFast(keys[i], env);
      final v = await _evalExprFast(values[i], env);
      out[k] = v;
    }
    _checkCollectionSize(out.length, span);
    return out;
  }

  Future<Object?> _finishUserFnAsync(
    Future<Object?> pending,
    QudsUserFunction fn,
    QudsEnvironment callEnv, {
    QudsInstance? receiver,
    bool returnsDirectValue = false,
  }) async {
    final target = receiver ?? fn.receiver;
    try {
      final res = await pending;
      return (returnsDirectValue || fn.expressionBody != null) ? res : null;
    } on ReturnSignal catch (ret) {
      return ret.value;
    } on PropagateErrorSignal catch (prop) {
      return prop.errorResult;
    } finally {
      _callDepth--;
      if (target != null) {
        _syncInstanceFieldsBack(target, callEnv);
      }
    }
  }
}
