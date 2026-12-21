part of '../semantics.dart';

mixin _StatementAnalyzer on _AnalyzerBase {
  void statements(List<Statement> body, {bool nested = false}) {
    final saved = _scope;
    if (nested) _scope = _Scope(_scope);
    final savedPromoted = Map<String, String>.from(_promoted);
    final local = <String>[];
    for (final statement in body) {
      check(statement);
      final extra = _exitPromotion(statement);
      if (extra == null) continue;
      for (final entry in extra.entries) {
        _promoted[entry.key] = entry.value;
        local.add(entry.key);
      }
    }
    for (final name in local) {
      if (savedPromoted.containsKey(name)) {
        _promoted[name] = savedPromoted[name]!;
      } else {
        _promoted.remove(name);
      }
    }
    _scope = saved;
  }

  /// Extracts the matched arm type from an unguarded `if name is Arm` statement
  /// (covering both `TypedPattern` and bare nominal class `BindingPattern`).
  Map<String, String>? _remainingUnionArm(IfCaseStatement node) {
    if (node.guard != null) return null;
    final scrutinee = node.scrutinee;
    if (scrutinee is! Identifier) return null;
    final symbol = model.references[scrutinee];
    if (symbol == null) return null;
    String? rawArm;
    final pattern = node.pattern;
    if (pattern is TypedPattern) {
      rawArm = pattern.type;
    } else if (pattern is BindingPattern) {
      final ref = model.references[pattern];
      if (ref != null &&
          ref.classCase == null &&
          (ref.classDeclaration != null ||
              ref.nativeClass != null ||
              ref.external)) {
        rawArm = ref.type.isNotEmpty ? ref.type : ref.name;
      }
    }
    if (rawArm == null) return null;
    final visible = _resolveType(_promoted[scrutinee.name] ?? symbol.type);
    final arm = _resolveType(rawArm);
    if (!visible.contains(' | ') || functionTypeParts(visible) != null) {
      return null;
    }
    final parts = [for (final part in visible.split(' | ')) part.trim()];
    if (!parts.contains(arm)) return null;
    final rest = [
      for (final part in parts)
        if (part != arm) part
    ];
    if (rest.isEmpty) return null;
    return {scrutinee.name: rest.join(' | ')};
  }

  /// After `if name is Arm: return`, a two-arm union leaves the other arm.
  /// After `guard cond else: return`, the condition holds for the rest of the block.
  /// The fact belongs to this statement list, so a nested block cannot leak it.
  Map<String, String>? _exitPromotion(Statement node) {
    if (node is GuardStatement && _alwaysExits(node.elseBody)) {
      final promoted = _promotions(node.condition, whenTrue: true);
      return promoted.isEmpty ? null : promoted;
    }
    if (node is IfStatement &&
        node.elseBody.isEmpty &&
        _alwaysExits(node.thenBody)) {
      final promoted = _promotions(node.condition, whenTrue: false);
      return promoted.isEmpty ? null : promoted;
    }
    if (node is! IfCaseStatement ||
        node.guard != null ||
        node.elseBody.isNotEmpty ||
        !_alwaysExits(node.body)) {
      return null;
    }
    final remaining = _remainingUnionArm(node);
    if (remaining == null) return null;
    // Keep post-exit promotion conservative when multiple arms remain unless
    // further narrowed; single remaining arm promotes directly.
    if (remaining.values.single.contains(' | ')) return null;
    return remaining;
  }

  bool _alwaysExits(List<Statement> body) {
    for (final statement in body) {
      if (_statementExits(statement)) return true;
    }
    return false;
  }

  bool _statementExits(Statement node) => switch (node) {
        ReturnStatement() ||
        ThrowStatement() ||
        RethrowStatement() ||
        BreakStatement() ||
        ContinueStatement() =>
          true,
        UsingStatement() => _alwaysExits(node.body),
        LockStatement() => _alwaysExits(node.body),
        WhenStatement() =>
          !model.skipped.contains(node) && _alwaysExits(node.body),
        IfStatement() => node.elseBody.isNotEmpty &&
            _alwaysExits(node.thenBody) &&
            _alwaysExits(node.elseBody),
        IfLetStatement() => node.elseBody.isNotEmpty &&
            _alwaysExits(node.thenBody) &&
            _alwaysExits(node.elseBody),
        _ => false,
      };

  void check(Statement node) {
    final bucket = <Symbol>[];
    _walrusStack.add(bucket);
    try {
      _checkStatement(node);
    } finally {
      _walrusStack.removeLast();
    }
    if (bucket.isNotEmpty) {
      model.walrusHoists[node] = bucket;
    }
  }

  void _checkStatement(Statement node) {
    switch (node) {
      case Binding():
        if (node.mode == BindingMode.state ||
            node.mode == BindingMode.computed) {
          if (_lookupNonCore(node.name) != null) {
            fail(
                'Binding would shadow ${node.name}; use shadow in an inner scope',
                node);
          }
          if (node.operator != '=') {
            fail('state and computed require =', node);
          }
          final reactive =
              node.mode == BindingMode.state ? 'state' : 'computed';
          final symbol = create(node.name, node.type ?? '<infer>',
              mutable: node.mode == BindingMode.state, reactive: reactive);
          _scope.symbols[node.name] = symbol;
          model.declarations[node] = symbol;
          final savedExpected = _expected;
          if (node.type != null) _expected = _resolveType(node.type!);
          final type = expression(node.value);
          _expected = savedExpected;
          if (type == 'void') {
            fail('A void expression cannot initialize a binding', node);
          }
          final target = node.type ?? type;
          validateType(target, node, allowVoid: false);
          if (!_acceptExpected(node.value, type, target)) {
            fail('Cannot initialize $target with $type', node);
          }
          symbol.type = target;
          _rememberGapValue(symbol, node.value);
          if (reactive == 'computed' && computedCycle(node.name, node.value)) {
            warn('W007', 'computed dependency cycle', node);
          }
          return;
        }
        final existing = _lookupNonCore(node.name);
        final savedExpected = _expected;
        if (node.type != null) {
          _expected = _resolveType(node.type!);
        } else if (existing != null &&
            node.mode == BindingMode.inferred &&
            node.type == null) {
          _expected = _resolveType(existing.type);
        }
        if (node.open) {
          _expected = savedExpected;
          if (node.type == null) fail('late binding needs a type', node);
          validateType(node.type!, node, allowVoid: false);
          final stored = node.type!.startsWith('readonly ')
              ? node.type!.substring(9)
              : node.type!;
          final symbol = create(node.name, stored,
              mutable: node.mode == BindingMode.lateMutable,
              late: true,
              lateOpen: true,
              readonly: node.type!.startsWith('readonly '));
          _scope.symbols[node.name] = symbol;
          model.declarations[node] = symbol;
          return;
        }
        var type = expression(node.value);
        _expected = savedExpected;
        if (type == 'void') {
          fail('A void expression cannot initialize a binding', node);
        }
        if (existing != null &&
            node.mode == BindingMode.inferred &&
            node.type == null) {
          if (existing.readonly ||
              (_readonlyMethod && _fieldSymbols.contains(existing))) {
            error('E307', 'A readonly reference cannot be mutated', node);
          }
          if (!existing.mutable && !existing.lateOpen) {
            fail('Cannot assign immutable binding ${node.name}', node);
          }
          if (!existing.mutable && existing.lateOpen) {
            if (_lateAssigned.contains(existing)) {
              fail('Cannot reassign immutable late binding ${node.name}', node);
            }
            _lateAssigned.add(existing);
          }
          if (node.operator == '??=') {
            _checkIfNull(existing.type, type, node);
          } else {
            if (node.operator != '=' && node.operator != '??=') {
              final compoundOp =
                  node.operator.substring(0, node.operator.length - 1);
              final owner =
                  _typeSymbol(_genericHead(existing.type))?.classDeclaration;
              final method =
                  owner == null ? null : _method(owner, compoundOp, arity: 1);
              if (method != null &&
                  method.isOperator &&
                  method.parameters.isNotEmpty) {
                final expected = _qualifyType(_genericHead(existing.type),
                    method.parameters.first.type, owner!.name);
                if (_acceptExpected(node.value, type, expected)) {
                  type =
                      model.implicitConversions[node.value]?.resultType ?? type;
                }
              }
            }
            final result = node.operator == '='
                ? type
                : binaryType(
                    existing.type,
                    node.operator.substring(0, node.operator.length - 1),
                    type,
                    node);
            if (!(node.operator == '='
                ? _acceptExpected(node.value, result, existing.type)
                : compatible(result, existing.type))) {
              fail('Cannot assign $result to ${existing.type}', node);
            }
          }
          if (node.operator != '=') {
            final consumedAt = _consumed[existing];
            if (consumedAt != null) {
              error(
                  'E315',
                  'Value ${existing.name} was already consumed at line ${consumedAt.line}',
                  node);
            }
          } else {
            _consumed.remove(existing);
          }
          model.references[node] = existing;
          model.assignments.add(node);
          if (_valueHasGap(node.value)) {
            model.gapValues.add(existing);
          } else {
            model.gapValues.remove(existing);
          }
          _afterAssignment(
              node.name,
              existing.type,
              model.implicitConversions[node.value]?.resultType ?? type,
              node.operator);
          return;
        }
        if (node.operator != '=') {
          fail(
              'Compound assignment requires an existing mutable binding', node);
        }
        if (node.mode == BindingMode.shadow ||
            node.mode == BindingMode.shadowMutable) {
          if (existing == null || _scope.symbols.containsKey(node.name)) {
            fail('shadow requires a binding in an outer scope', node);
          }
        } else if (existing != null) {
          fail(
              'Binding would shadow ${node.name}; use shadow in an inner scope',
              node);
        }
        final target = node.type ?? type;
        validateType(target, node, allowVoid: false);
        if (!_acceptExpected(node.value, type, target)) {
          fail('Cannot initialize $target with $type', node);
        }
        var stored = target;
        var readonly = false;
        if (stored.startsWith('readonly ')) {
          readonly = true;
          stored = stored.substring(9);
        }
        if (stored.contains(' | ') && !type.contains(' | ')) {
          model.wrapAs[node.value] = stored;
        }
        ConstValue? constantValue;
        if (node.mode == BindingMode.constant) {
          _rejectConstantConversion(node.value);
          constantValue = _constants.evaluate(node.value);
          checkConstShape(target, constantValue);
        }
        final symbol = create(node.name, stored,
            mutable: node.mode == BindingMode.mutable ||
                node.mode == BindingMode.shadowMutable ||
                node.mode == BindingMode.lateMutable,
            constant: node.mode == BindingMode.constant,
            constantValue: constantValue,
            readonly: readonly,
            late: node.mode == BindingMode.lateFinal ||
                node.mode == BindingMode.lateMutable);
        _scope.symbols[node.name] = symbol;
        model.declarations[node] = symbol;
        _rememberUnionHome(symbol, node.value);
        _rememberGapValue(symbol, node.value);
      case IfStatement():
        _requireBool(node.condition, 'if condition must be bool');
        final beforeIf = Map<Symbol, SourceSpan>.from(_consumed);
        final beforeLate = Set<Symbol>.from(_lateAssigned);
        _withPromotions(_promotions(node.condition, whenTrue: true),
            () => statements(node.thenBody, nested: true));
        final afterThen = Map<Symbol, SourceSpan>.from(_consumed);
        final lateAfterThen = Set<Symbol>.from(_lateAssigned);
        final thenExits = _alwaysExits(node.thenBody);
        _consumed
          ..clear()
          ..addAll(beforeIf);
        _lateAssigned
          ..clear()
          ..addAll(beforeLate);
        _withPromotions(_promotions(node.condition, whenTrue: false),
            () => statements(node.elseBody, nested: true));
        final afterElse = Map<Symbol, SourceSpan>.from(_consumed);
        final lateAfterElse = Set<Symbol>.from(_lateAssigned);
        final elseExits =
            node.elseBody.isNotEmpty && _alwaysExits(node.elseBody);
        _consumed.clear();
        _lateAssigned.clear();
        if (thenExits && elseExits) {
          _consumed.addAll(beforeIf);
          _lateAssigned.addAll(beforeLate);
        } else if (thenExits) {
          _consumed.addAll(afterElse);
          _lateAssigned.addAll(lateAfterElse);
        } else if (elseExits) {
          _consumed.addAll(afterThen);
          _lateAssigned.addAll(lateAfterThen);
        } else {
          _consumed
            ..addAll(afterThen)
            ..addAll(afterElse);
          _lateAssigned.addAll(lateAfterThen.intersection(lateAfterElse));
        }
      case ForStatement():
        final asValue = _armValueLoop;
        _armValueLoop = false;
        final type = expression(node.iterable);
        if (node.step != null) {
          if (!_rangeIterable(node.iterable)) {
            fail('step follows a range', node.step!);
          }
          final stepType = expression(node.step!);
          final integer = model.types[node.iterable] == 'Range<int>';
          if (integer) {
            if (stepType != 'int') fail('step must be int', node.step!);
          } else if (!numeric(stepType)) {
            fail('step must be numeric', node.step!);
          }
          if (_zeroStep(node.step!)) {
            error('E801', 'A loop step cannot be zero', node.step!);
          }
        }
        if (node.awaiting) {
          final inAsyncFn = _function != null &&
              (_function!.isAsync || _function!.generator == 'async');
          if (_lambdaDepth > 0) {
            if (_lambdaGenerator == 'sync') {
              error('E803', 'await for is not valid inside a sync* generator',
                  node);
            }
            if (_lambdaGenerator != 'async') {
              _lambdaAwait = true;
            }
          } else if (!inAsyncFn) {
            error('E803', 'await for is only valid inside async', node);
          }
        }
        final mapPair =
            node.awaiting || node.index == null ? null : _mapPairTypes(type);
        final element = node.awaiting
            ? (stripReadonlyType(type).startsWith('Stream<') &&
                    type.endsWith('>')
                ? _readonlyView(
                    type,
                    stripReadonlyType(type)
                        .substring(7, stripReadonlyType(type).length - 1))
                : fail('await for requires a Stream', node.iterable))
            : (mapPair != null
                ? '(${mapPair[0]}, ${mapPair[1]})'
                : elementType(type, node.iterable));
        if (_lookupNonCore(node.name) != null) {
          fail('Loop binding would shadow ${node.name}', node);
        }
        if (node.index != null) {
          if (node.index == node.name) {
            fail('Loop bindings must have different names', node);
          }
          if (_lookupNonCore(node.index!) != null) {
            fail('Loop binding would shadow ${node.index}', node);
          }
        }
        final pair = node.index == null ? null : _pairFields(element);
        final symbol = create(node.name, pair == null ? element : pair[1]);
        model.declarations[node] = symbol;
        final saved = _scope;
        _scope = _Scope(saved);
        _scope.symbols[node.name] = symbol;
        if (node.index != null) {
          final index = create(node.index!, pair == null ? 'int' : pair[0]);
          model.loopIndexes[node] = index;
          _scope.symbols[node.index!] = index;
          if (pair != null) model.loopPairs.add(node);
        }
        final beforeFor = Map<Symbol, SourceSpan>.from(_consumed);
        final frame = _LoopFrame(asValue);
        _loops.add(frame);
        _loopDepth++;
        _withIteration(node, symbol, () => statements(node.body));
        _loopDepth--;
        _loops.removeLast();
        if (asValue) _valueBreakType = frame.breakType;
        _scope = saved;
        _checkLoopConsumed(node.body, saved, beforeFor);
        if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
      case WhileStatement():
        final asValue = _armValueLoop;
        _armValueLoop = false;
        final beforeWhile = Map<Symbol, SourceSpan>.from(_consumed);
        final outerWhileScope = _scope;
        if (node.letName != null) {
          final frame = _LoopFrame(asValue);
          _loops.add(frame);
          _loopDepth++;
          _withLet(node.letName!, node.condition, node, () {
            _withIteration(
                node, null, () => statements(node.body, nested: true));
          });
          _loopDepth--;
          _loops.removeLast();
          if (asValue) _valueBreakType = frame.breakType;
          _checkLoopConsumed(node.body, outerWhileScope, beforeWhile);
          if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
          break;
        }
        if (node.pattern != null) {
          final frame = _LoopFrame(asValue);
          _loops.add(frame);
          _loopDepth++;
          _withPattern(node.condition, node.pattern!, () {
            _withIteration(
                node, null, () => statements(node.body, nested: true));
          });
          _loopDepth--;
          _loops.removeLast();
          if (asValue) _valueBreakType = frame.breakType;
          _checkLoopConsumed(node.body, outerWhileScope, beforeWhile);
          if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
          break;
        }
        _requireBool(node.condition, 'while condition must be bool');
        final frame = _LoopFrame(asValue);
        _loops.add(frame);
        _loopDepth++;
        _withPromotions(
            _promotions(node.condition, whenTrue: true),
            () => _withIteration(
                node, null, () => statements(node.body, nested: true)));
        _loopDepth--;
        _loops.removeLast();
        if (asValue) _valueBreakType = frame.breakType;
        _checkLoopConsumed(node.body, outerWhileScope, beforeWhile);
        if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
      case GuardedStatement():
        final elseType =
            node.alternate == null ? null : expression(node.alternate!);
        if (node.alternate != null && _slot(node.statement) == null) {
          fail('else needs a value', node.alternate!);
        }
        final outer = _scope;
        if (node.letName != null) {
          _withLet(node.letName!, node.condition, node, () {
            check(node.statement);
            if (node.alternate != null) _liftExcept(outer, {node.letName!});
          });
        } else if (node.pattern != null) {
          _withPattern(node.condition, node.pattern!, () {
            check(node.statement);
            if (node.alternate != null) {
              _liftExcept(outer, _patternNames(node.pattern!));
            }
          });
        } else {
          _requireBool(node.condition, 'if condition must be bool');
          _withPromotions(_promotions(node.condition, whenTrue: true),
              () => check(node.statement));
        }
        if (elseType != null) _joinGuarded(node, elseType);
      case ParallelAssignment():
        if (node.targets.isEmpty) {
          fail('Parallel assignment needs a name', node);
        }
        if (node.values.length == 1) {
          final type = expression(node.values.single);
          final parts = _recordParts(type) ?? _deconstructParts(type);
          if (parts == null) {
            fail('Parallel assignment needs a record', node.values.single);
          }
          if (parts.length != node.targets.length) {
            fail('Record has ${parts.length} fields', node.values.single);
          }
          _assignPattern = true;
          for (var i = 0; i < node.targets.length; i++) {
            bindPattern(node.targets[i], parts[i], declare: true);
          }
          _assignPattern = false;
          break;
        }
        if (node.values.length != node.targets.length) {
          fail('Parallel assignment needs ${node.targets.length} values', node);
        }
        final types = [for (final value in node.values) expression(value)];
        _assignPattern = true;
        for (var i = 0; i < node.targets.length; i++) {
          bindPattern(node.targets[i], types[i], declare: true);
        }
        _assignPattern = false;
      case BreakStatement():
      case ContinueStatement():
        final label = node is BreakStatement
            ? node.label
            : (node as ContinueStatement).label;
        if (label == null && _loopDepth == 0) {
          fail(
              '${node is BreakStatement ? 'break' : 'continue'} is outside a loop',
              node);
        }
        final isSwitchLabel =
            label != null && _switchLabels.any((set) => set.contains(label));
        if (label != null &&
            !_labels.contains(label) &&
            !(node is ContinueStatement && isSwitchLabel)) {
          if (node is BreakStatement && isSwitchLabel) {
            fail('break cannot target a match arm label: $label', node);
          }
          fail('Unknown label: $label', node);
        }
        if (node is BreakStatement && node.value != null) {
          if (_loops.isEmpty || !_loops.last.value) {
            fail('break has a value outside a value loop', node);
          }
          final type = expression(node.value!);
          if (type == 'void') fail('break needs a value', node.value!);
          final frame = _loops.last;
          frame.breakType = frame.breakType == null
              ? type
              : joinTypes(frame.breakType!, type, node.value!);
        } else if (node is BreakStatement &&
            label == null &&
            _loops.isNotEmpty &&
            _loops.last.value) {
          fail('A value loop needs a break value', node);
        }
      case LabelStatement():
        if (node.statement is! ForStatement &&
            node.statement is! WhileStatement &&
            node.statement is! RepeatStatement &&
            node.statement is! CForStatement) {
          fail('A label must be attached to a loop', node);
        }
        _labels.add(node.name);
        check(node.statement);
        _labels.removeLast();
      case MatchStatement():
        final matched = expression(node.value);
        if (node.arms.isEmpty) fail('match needs at least one arm', node);
        final armLabels = <String>{};
        for (final arm in node.arms) {
          if (arm.label != null) {
            if (!armLabels.add(arm.label!)) {
              fail('Duplicate match arm label: ${arm.label}', arm);
            }
          }
        }
        final beforeMatch = Map<Symbol, SourceSpan>.from(_consumed);
        final mergedMatch = <Symbol, SourceSpan>{};
        var anyFallthrough = false;
        _switchLabels.add(armLabels);
        try {
          for (final arm in node.arms) {
            _consumed
              ..clear()
              ..addAll(beforeMatch);
            final saved = _scope;
            _scope = _Scope(saved);
            bindPattern(arm.pattern, matched);
            if (arm.guard != null && expression(arm.guard!) != 'bool') {
              fail('when guard must be bool', arm.guard!);
            }
            statements(arm.body);
            _scope = saved;
            if (!_alwaysExits(arm.body)) {
              anyFallthrough = true;
              mergedMatch.addAll(_consumed);
            }
          }
        } finally {
          _switchLabels.removeLast();
        }
        _consumed.clear();
        if (anyFallthrough) {
          _consumed.addAll(mergedMatch);
        } else {
          _consumed.addAll(beforeMatch);
        }
        checkExhaustive(node, matched, node.arms.map((arm) => arm.pattern),
            node.arms.map((arm) => arm.guard));
      case DestructureStatement():
        final type = expression(node.value);
        if (node.elseBody == null) {
          if (_refutable(node.pattern)) {
            error(
                'E100', 'A refutable pattern cannot be assigned', node.pattern);
          }
          final prevAssign = _assignPattern;
          final prevMutable = _mutablePattern;
          final prevDeclareNew = _declareNewPattern;
          _assignPattern = !node.mutable && !node.declareNew;
          _mutablePattern = node.mutable;
          _declareNewPattern = node.declareNew;
          try {
            bindPattern(node.pattern, type, declare: true);
          } finally {
            _assignPattern = prevAssign;
            _mutablePattern = prevMutable;
            _declareNewPattern = prevDeclareNew;
          }
        } else {
          final beforeElse = Map<Symbol, SourceSpan>.from(_consumed);
          statements(node.elseBody!, nested: true);
          if (!_alwaysExits(node.elseBody!)) {
            error(
                'E316',
                'Guard destructuring else branch must exit the enclosing scope (return, throw, break, or continue)',
                node);
          }
          // elseBody always exits, so any consumption inside it never reaches
          // the happy path after the guard destructuring statement.
          _consumed
            ..clear()
            ..addAll(beforeElse);
          bindPattern(node.pattern, type, declare: true);
        }
      case GuardStatement():
        _requireBool(node.condition, 'guard condition must be bool');
        final beforeGuard = Map<Symbol, SourceSpan>.from(_consumed);
        _withPromotions(_promotions(node.condition, whenTrue: false),
            () => statements(node.elseBody, nested: true));
        if (!_alwaysExits(node.elseBody)) {
          error(
              'E316',
              'guard else branch must exit the enclosing scope (return, throw, break, or continue)',
              node);
        }
        _consumed
          ..clear()
          ..addAll(beforeGuard);
      case ReturnStatement():
        if (_function == null &&
            _returnType != '<infer>' &&
            _lambdaDepth == 0) {
          fail('return is only valid inside a function', node);
        }
        final activeGen =
            _lambdaDepth > 0 ? _lambdaGenerator : (_function?.generator ?? '');
        if (activeGen.isNotEmpty) {
          if (node.value != null) {
            error('E300', 'A generator cannot return a value', node);
          }
          break;
        }
        final savedExpected = _expected;
        _expected = _returnType == '<infer>' ? null : _returnType;
        final String type;
        try {
          type = node.value == null ? 'void' : expression(node.value!);
        } finally {
          _expected = savedExpected;
        }
        if (_returnType == '<infer>') break;
        if (!(node.value == null
            ? compatible(type, _returnType!)
            : _acceptExpected(node.value!, type, _returnType!))) {
          fail('Return type $type is incompatible with $_returnType', node);
        }
      case ExpressionStatement():
        final valueType = expression(node.expression);
        if (node.expression is Identifier && valueType.contains('->')) {
          final name = (node.expression as Identifier).name;
          error('E110',
              'A zero-argument call has no parentheses; write $name()', node);
        }
        if (node.expression is! CallExpression &&
            node.expression is! AwaitExpression &&
            node.expression is! WithExpression &&
            node.expression is! DoExpression &&
            node.expression is! TryExpression &&
            node.expression is! MatchExpression &&
            node.expression is! IfExpression &&
            node.expression is! RetryExpression &&
            node.expression is! TimeoutExpression) {
          fail('Only calls may be used as expression statements', node);
        }
      case ResultStatement():
        if (_doDepth == 0) {
          error('E106', 'result is only valid inside do', node);
        }
        final type = expression(node.value);
        if (_doType != null && _doType != type) {
          error(
              'E300', 'result type $type is incompatible with $_doType', node);
        }
        _doType = type;
      case CForStatement():
        final asValue = _armValueLoop;
        _armValueLoop = false;
        final savedFor = _scope;
        _scope = _Scope(savedFor);
        check(node.init);
        if (expression(node.condition) != 'bool') {
          fail('for condition must be bool', node.condition);
        }
        if (node.step case final step?) {
          if (_zeroStep(step)) {
            error('E801', 'A loop step cannot be zero', step);
          }
          expression(step);
        }
        final beforeCFor = Map<Symbol, SourceSpan>.from(_consumed);
        final frame = _LoopFrame(asValue);
        _loops.add(frame);
        _loopDepth++;
        _withIteration(node, null, () => statements(node.body));
        _loopDepth--;
        _loops.removeLast();
        if (asValue) _valueBreakType = frame.breakType;
        _scope = savedFor;
        _checkLoopConsumed(node.body, savedFor, beforeCFor);
        if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
      case TryStatement():
        final beforeTry = Map<Symbol, SourceSpan>.from(_consumed);
        statements(node.body, nested: true);
        final mergedTry = Map<Symbol, SourceSpan>.from(_consumed);
        for (final clause in node.catches) {
          _consumed
            ..clear()
            ..addAll(beforeTry);
          final savedCatch = _scope;
          _scope = _Scope(savedCatch);
          final caught = clause.type ?? 'Object';
          validateType(caught, clause);
          final symbol = create(clause.name, caught);
          _scope.symbols[clause.name] = symbol;
          model.declarations[clause] = symbol;
          if (clause.trace != null) {
            final trace = create(clause.trace!, 'StackTrace');
            _scope.symbols[clause.trace!] = trace;
            model.traces[clause] = trace;
          }
          _catchDepth++;
          statements(clause.body);
          _catchDepth--;
          _scope = savedCatch;
          if (!_alwaysExits(clause.body)) {
            mergedTry.addAll(_consumed);
          }
        }
        _consumed
          ..clear()
          ..addAll(mergedTry);
        if (node.elseBody.isNotEmpty) {
          statements(node.elseBody, nested: true);
        }
        if (node.finallyBody.isNotEmpty) {
          statements(node.finallyBody, nested: true);
        }
      case ThrowStatement():
        if (expression(node.value) == 'void') {
          fail('throw needs a value', node.value);
        }
      case RethrowStatement():
        if (_catchDepth == 0) {
          error('E107', 'rethrow is only valid inside catch', node);
        }
      case YieldStatement():
        if (_loops.any((frame) => frame.value)) {
          fail('yield is not valid in a value loop', node);
        }
        final activeGen =
            _lambdaDepth > 0 ? _lambdaGenerator : (_function?.generator ?? '');
        if (activeGen.isEmpty) {
          error('E804', 'yield is only valid inside a generator', node);
        }
        final yielded = expression(node.value);
        if (node.star) {
          final stripped = stripReadonlyType(yielded);
          final inner = activeGen == 'async' &&
                  stripped.startsWith('Stream<') &&
                  stripped.endsWith('>')
              ? stripped.substring(7, stripped.length - 1)
              : elementType(yielded, node.value);
          if (_returnType == '<infer>') {
            _returnType = inner;
            if (_lambdaDepth == 0 && _function != null) {
              model.declarations[_function!]!.type =
                  activeGen == 'sync' ? 'Iterable<$inner>' : 'Stream<$inner>';
            }
          } else if (!compatible(inner, _returnType!)) {
            fail('yield* type $inner is incompatible with $_returnType', node);
          }
        } else if (_returnType == '<infer>') {
          _returnType = yielded;
          if (_lambdaDepth == 0 && _function != null) {
            model.declarations[_function!]!.type =
                activeGen == 'sync' ? 'Iterable<$yielded>' : 'Stream<$yielded>';
          }
        } else if (!compatible(yielded, _returnType!)) {
          fail('yield type $yielded is incompatible with $_returnType', node);
        }
      case RepeatStatement():
        final asValue = _armValueLoop;
        _armValueLoop = false;
        if (node.body.isEmpty) fail('repeat needs a body', node);
        final beforeRepeat = Map<Symbol, SourceSpan>.from(_consumed);
        final outerRepeatScope = _scope;
        if (node.count != null) {
          if (expression(node.count!) != 'int') {
            fail('repeat count must be int', node.count!);
          }
          final frame = _LoopFrame(asValue);
          _loops.add(frame);
          _loopDepth++;
          _withIteration(node, null, () => statements(node.body, nested: true));
          _loopDepth--;
          _loops.removeLast();
          if (asValue) _valueBreakType = frame.breakType;
          _checkLoopConsumed(node.body, outerRepeatScope, beforeRepeat);
          if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
          break;
        }
        final frame = _LoopFrame(asValue);
        _loops.add(frame);
        _loopDepth++;
        _withIteration(node, null, () => statements(node.body, nested: true));
        _loopDepth--;
        _loops.removeLast();
        if (asValue) _valueBreakType = frame.breakType;
        _checkLoopConsumed(node.body, outerRepeatScope, beforeRepeat);
        if (_withIteration(node, null, () => expression(node.condition!)) !=
            'bool') {
          fail('repeat condition must be bool', node.condition!);
        }
        if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
      case TestDeclaration():
        model.declarations[node] =
            create(node.title, node.isAsync ? 'Future<void>' : 'void');
        final savedFunction = _function;
        final savedPromoted = Map<String, String>.from(_promoted);
        final savedConsumed = Map<Symbol, SourceSpan>.from(_consumed);
        _promoted.clear();
        _consumed.clear();
        if (node.isAsync) {
          _function = FunctionDeclaration(
              node.title, const [], 'void', node.body, null, node.span,
              isAsync: true);
        }
        statements(node.body, nested: true);
        _function = savedFunction;
        _promoted
          ..clear()
          ..addAll(savedPromoted);
        _consumed
          ..clear()
          ..addAll(savedConsumed);
      case FunctionDeclaration():
        _checkMetadata(node.annotations, owner: node);
        registerFunction(node, _scope);
        analyzeFunction(node);
      case WatchStatement():
        expression(node.value);
        if (node.value is Identifier) {
          final sym = model.references[node.value];
          if (sym != null && sym.reactive.isEmpty) {
            fail('watch requires a state or computed binding', node.value);
          }
        }
        statements(node.body, nested: true);
      case BatchStatement():
        statements(node.body, nested: true);
      case OnceStatement():
        statements(node.body, nested: true);
      case RequireStatement():
        final condition = expression(node.condition);
        if (condition != 'bool') {
          fail('require condition must be bool', node.condition);
        }
        if (node.message != null) expression(node.message!);
      case RaiseStatement():
        _raise(node);
      case IfCaseStatement():
        final matched = expression(node.scrutinee);
        final beforeCase = Map<Symbol, SourceSpan>.from(_consumed);
        final savedCase = _scope;
        _scope = _Scope(savedCase);
        bindPattern(node.pattern, matched, declare: true);
        final facts = <String, String>{};
        if (node.scrutinee is Identifier) {
          if (node.pattern is TypedPattern) {
            facts[(node.scrutinee as Identifier).name] =
                (node.pattern as TypedPattern).type;
          } else if (node.pattern is BindingPattern) {
            final ref = model.references[node.pattern];
            if (ref != null && ref.classCase == null && ref.type.isNotEmpty) {
              facts[(node.scrutinee as Identifier).name] = ref.type;
            }
          }
        }
        _withPromotions(facts, () {
          if (node.guard case final guard?) {
            final guardType = expression(guard);
            if (guardType != 'bool' && guardType != 'dynamic') {
              fail('Guard must be bool', guard);
            }
          }
          statements(node.body);
        });
        _scope = savedCase;
        final afterCaseThen = Map<Symbol, SourceSpan>.from(_consumed);
        final caseThenExits = _alwaysExits(node.body);
        if (node.elseBody.isNotEmpty) {
          _consumed
            ..clear()
            ..addAll(beforeCase);
          final elseFacts = _remainingUnionArm(node);
          if (elseFacts != null) {
            _withPromotions(elseFacts, () {
              statements(node.elseBody, nested: true);
            });
          } else {
            statements(node.elseBody, nested: true);
          }
          final afterCaseElse = Map<Symbol, SourceSpan>.from(_consumed);
          final caseElseExits = _alwaysExits(node.elseBody);
          _consumed.clear();
          if (caseThenExits && !caseElseExits) {
            _consumed.addAll(afterCaseElse);
          } else if (!caseThenExits && caseElseExits) {
            _consumed.addAll(afterCaseThen);
          } else {
            _consumed
              ..addAll(afterCaseThen)
              ..addAll(afterCaseElse);
          }
        } else if (caseThenExits) {
          _consumed
            ..clear()
            ..addAll(beforeCase);
        } else {
          _consumed.addAll(beforeCase);
        }
      case WhenStatement():
        final selected = _constBool(node.condition);
        if (selected == null) {
          error('E902', 'A when condition is not a constant boolean',
              node.condition);
        }
        if (!selected) {
          model.skipped.add(node);
          break;
        }
        statements(node.body, nested: true);
      case IfLetStatement():
        final raw = expression(node.value);
        if (!isNullableType(raw) && raw != 'Null') {
          fail('if let requires a nullable value', node.value);
        }
        if (_lookupNonCore(node.name) != null) {
          fail(
              'Binding would shadow ${node.name}; use shadow in an inner scope',
              node);
        }
        final beforeLet = Map<Symbol, SourceSpan>.from(_consumed);
        final savedLet = _scope;
        _scope = _Scope(savedLet);
        final bound = create(node.name, unwrap(raw));
        _scope.symbols[node.name] = bound;
        model.declarations[node] = bound;
        statements(node.thenBody);
        _scope = savedLet;
        final afterLetThen = Map<Symbol, SourceSpan>.from(_consumed);
        final letThenExits = _alwaysExits(node.thenBody);
        _consumed
          ..clear()
          ..addAll(beforeLet);
        if (node.elseBody.isNotEmpty) statements(node.elseBody, nested: true);
        final afterLetElse = Map<Symbol, SourceSpan>.from(_consumed);
        final letElseExits =
            node.elseBody.isNotEmpty && _alwaysExits(node.elseBody);
        _consumed.clear();
        if (letThenExits && letElseExits) {
          _consumed.addAll(beforeLet);
        } else if (letThenExits) {
          _consumed.addAll(afterLetElse);
        } else if (letElseExits) {
          _consumed.addAll(afterLetThen);
        } else {
          _consumed
            ..addAll(afterLetThen)
            ..addAll(afterLetElse);
        }
      case DeferStatement():
        if (_containsAwait(node.expression)) {
          model.asyncDefers.add(node);
          if (_function?.isAsync != true) {
            error(
                'E803', 'async defer is only valid in an async function', node);
          }
        }
        expression(node.expression);
      case UsingStatement():
        if (node.async && _function?.isAsync != true) {
          error('E803', 'using async is only valid in an async function', node);
        }
        final used = expression(node.value);
        final usedType =
            unwrap(used.startsWith('readonly ') ? used.substring(9) : used);
        final cmFn = node.value is CallExpression
            ? (model.references[node.value]?.function ??
                model.references[(node.value as CallExpression).callee]
                    ?.function)
            : null;
        if (cmFn != null &&
            (model.contextManagerFunctions.contains(cmFn) ||
                hasAnnotation(cmFn.annotations, 'contextmanager'))) {
          if (!usedType.startsWith('Iterable<') || !usedType.endsWith('>')) {
            fail(
                '@contextmanager function must return Iterable<T>', node.value);
          }
          final innerType = usedType.substring(9, usedType.length - 1).trim();
          model.contextManagerUsing.add(node);
          final savedUsing = _scope;
          _scope = _Scope(savedUsing);
          final resource = create(node.name, innerType);
          _scope.symbols[node.name] = resource;
          model.declarations[node] = resource;
          statements(node.body);
          _scope = savedUsing;
          break;
        }
        final cleanup = _resolveUsingCleanup(used, asyncUsing: node.async);
        if (cleanup == null) {
          fail('using requires a value with dispose or close', node.value);
        }
        model.usingCleanup[node] = cleanup;
        final savedUsing = _scope;
        _scope = _Scope(savedUsing);
        final resource = create(node.name, usedType);
        _scope.symbols[node.name] = resource;
        model.declarations[node] = resource;
        statements(node.body);
        _scope = savedUsing;
      case LockStatement():
        if (_lambdaDepth > 0) {
          _lambdaAwait = true;
        } else if (_function?.isAsync != true) {
          error('E803', 'lock is only valid in an async function', node);
        }
        final lockType = expression(node.mutex);
        if (!_supportsLock(lockType)) {
          fail(
              'lock requires a value with acquire() and release()', node.mutex);
        }
        statements(node.body, nested: true);
      case IndexAssignment():
        _assignIndex(node);
      case MemberAssignment():
        _assignMember(node);
      case PartDirective():
        fail('part belongs at the top level', node);
      case SectionDeclaration():
        fail('A section header belongs at the top level', node);
      case AliasDeclaration():
      case UnitDeclaration():
      case BijectionDeclaration():
      case FlagsDeclaration():
      case LiteralUnionDeclaration():
      case ExtensionDeclaration():
      case ClassDeclaration():
      case ImportDeclaration():
        fail('Classes and imports belong at the top level', node);
      case TaskGroupStatement():
        if (_function == null || !_function!.isAsync) {
          error('E803', 'task group is only valid inside async', node);
        }
        for (final child in node.children) {
          if (child is TaskGroupStatement) {
            check(child);
          } else {
            expression(child as Expression);
          }
        }
      case AnnotationDeclaration():
      case ConfigDeclaration():
        fail('Classes and imports belong at the top level', node);
    }
  }

  String _awaitedType(String type) =>
      type.startsWith('Future<') && type.endsWith('>')
          ? type.substring(7, type.length - 1)
          : type;

  String typeApplication(TypeApplication node) {
    final previousTarget = _nativeInstantiationTarget;
    final previousArguments = _nativeInstantiationArguments;
    _nativeInstantiationTarget = node.callee;
    _nativeInstantiationArguments = node.arguments;
    late String type;
    try {
      type = expression(node.callee);
    } finally {
      _nativeInstantiationTarget = previousTarget;
      _nativeInstantiationArguments = previousArguments;
    }
    final symbol = model.references[node.callee];
    if (genericFunctionTypeParts(nonNullableType(type)) case final gen?) {
      if (isNullableType(type)) {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            node.callee);
      }
      final (tps, paramsText, returns) = gen;
      final substitution = _checkTypeArguments(
          symbol?.name ?? 'function',
          [
            for (final tp in tps)
              TypeParameter(tp.$1, node.span, bound: tp.$2 ?? 'Object?')
          ],
          node.arguments,
          node);
      final specialized =
          _substitute('($paramsText) -> $returns', substitution);
      if (symbol != null) model.references[node] = symbol;
      model.instantiatedFunctionValues.add(node);
      return specialized;
    }
    final top = symbol?.nativeTop;
    final method = symbol?.nativeMember;
    final nativeCallable = top != null && top.callable && !top.isType ||
        method != null && !method.getter;
    if ((!nativeCallable &&
            !model.validatedQudsFunctionValues.contains(node.callee)) ||
        functionTypeParts(nonNullableType(type)) == null) {
      error(
          'E910',
          'Explicit function values require a supported function or method',
          node);
    }
    model.references[node] = symbol!;
    model.instantiatedFunctionValues.add(node);
    return type;
  }

  String awaitAll(AwaitAllExpression node) {
    if (_function == null || !_function!.isAsync) {
      error('E803', 'await is only valid inside async', node);
    }
    if (node.arms.isEmpty) fail('await all needs a child', node);
    final types = [for (final arm in node.arms) _awaitedType(expression(arm))];
    return '(${types.join(', ')})';
  }

  String awaitRace(AwaitRaceExpression node) {
    if (_function == null || !_function!.isAsync) {
      error('E803', 'await is only valid inside async', node);
    }
    if (node.arms.isEmpty) fail('await race needs a child', node);
    final types = [for (final arm in node.arms) _awaitedType(expression(arm))];
    var result = types.first;
    for (var i = 1; i < types.length; i++) {
      result = joinTypes(result, types[i], node);
    }
    return result;
  }

  String awaitSettled(AwaitSettledExpression node) {
    if (_function == null || !_function!.isAsync) {
      error('E803', 'await is only valid inside async', node);
    }
    if (node.arms.isEmpty) fail('await settled needs a child', node);
    final types = [
      for (final arm in node.arms)
        'Result<${_awaitedType(expression(arm))}, Object>'
    ];
    return '(${types.join(', ')})';
  }

  String awaitIsolate(AwaitIsolateExpression node) {
    if (_function == null || !_function!.isAsync) {
      error('E803', 'await is only valid inside async', node);
    }
    final call = node.call;
    if (call is! CallExpression) {
      error('E805', 'await isolate needs a top-level or static call', node);
    }
    final type = expression(call);
    final callee = call.callee;
    final topLevel =
        callee is Identifier && _global.symbols[callee.name]?.function != null;
    final prefixedTopLevel = callee is MemberAccess &&
        callee.object is Identifier &&
        _scope
                .lookup((callee.object as Identifier).name)
                ?.namespace?[callee.name]
                ?.function !=
            null;
    final staticMember = callee is MemberAccess &&
        _isTypeReference(callee.object) &&
        () {
          final owner = model.references[callee.object]?.classDeclaration;
          final method = owner == null ? null : _method(owner, callee.name);
          return method != null && method.isStatic;
        }();
    if (!topLevel && !prefixedTopLevel && !staticMember) {
      error('E805', 'await isolate needs a top-level or static call', node);
    }
    for (final arg in call.arguments) {
      final rawExpr = arg.value;
      if (rawExpr is Identifier && rawExpr.name == 'missing') continue;
      final targetExpr = rawExpr is SpreadElement ? rawExpr.operand : rawExpr;
      final argType = model.types[targetExpr];
      if (argType != null) {
        final reason = _nonSendableIsolateType(argType);
        if (reason != null) {
          error(
            'E805',
            'Isolate argument of type $argType is not sendable across isolates ($reason)',
            arg,
          );
        }
      }
    }
    final resultType = type.startsWith('Future<') && type.endsWith('>')
        ? type.substring(7, type.length - 1)
        : type;
    if (resultType != 'void') {
      final reason = _nonSendableIsolateType(resultType);
      if (reason != null) {
        error(
          'E805',
          'Isolate return type $resultType is not sendable across isolates ($reason)',
          node,
        );
      }
    }
    return resultType;
  }

  static const _alwaysSendableTypes = {
    'int',
    'double',
    'num',
    'bool',
    'String',
    'Null',
    'BigInt',
    'Duration',
    'DateTime',
    'Uri',
    'RegExp',
    'Symbol',
    'Type',
    'void',
    'Never',
    'Object',
    'dynamic',
    'ConversionError',
    'SendPort',
    'TransferableTypedData',
    'Capability',
    'Uint8List',
    'Int8List',
    'Uint16List',
    'Int16List',
    'Uint32List',
    'Int32List',
    'Uint64List',
    'Int64List',
    'Float32List',
    'Float64List',
    'Uint8ClampedList',
    'Int32x4List',
    'Float32x4List',
    'Float64x2List',
    'ByteData',
    'ByteBuffer',
  };

  static const _nonSendableHeads = {
    'Function',
    'Completer',
    'Future',
    'Stream',
    'StreamController',
    'StreamSubscription',
    'StreamSink',
    'EventSink',
    'Timer',
    'ReceivePort',
    'RawReceivePort',
    'Isolate',
    'Socket',
    'RawSocket',
    'ServerSocket',
    'RawServerSocket',
    'HttpServer',
    'HttpClient',
    'IOSink',
    'RandomAccessFile',
    'Process',
    'Stdin',
    'Stdout',
    'Channel',
    'BroadcastChannel',
    'Semaphore',
    'AsyncGate',
    'CancellationSource',
    'CancellationToken',
    'Debouncer',
    'Throttler',
  };

  /// Returns null when [rawType] is statically sendable across Dart isolates,
  /// or a human-readable diagnostic reason otherwise.
  String? _nonSendableIsolateType(String rawType,
      [Set<String> visited = const {}]) {
    var t = _resolveType(rawType).trim();
    if (t.startsWith('readonly ')) t = t.substring(9).trim();
    if (isNullableType(t)) t = nonNullableType(t).trim();
    if (t.isEmpty || visited.contains(t)) return null;
    if (_alwaysSendableTypes.contains(t)) return null;
    if (model.units.containsKey(t) ||
        model.flags.containsKey(t) ||
        model.literalUnions.containsKey(t) ||
        model.enumNames.contains(t)) {
      return null;
    }
    if (functionTypeParts(t) != null || genericFunctionTypeParts(t) != null) {
      return 'function/closure values cannot be sent safely across isolates';
    }
    if (t.contains(' | ')) {
      final parts = splitTopLevelTypeOp(t, ' | ');
      if (parts.length > 1) {
        final nextVisited = {...visited, t};
        for (final part in parts) {
          final reason = _nonSendableIsolateType(part, nextVisited);
          if (reason != null) return reason;
        }
        return null;
      }
    }
    if (t.contains(' & ')) {
      final parts = splitTopLevelTypeOp(t, ' & ');
      if (parts.length > 1) {
        final nextVisited = {...visited, t};
        for (final part in parts) {
          final reason = _nonSendableIsolateType(part, nextVisited);
          if (reason != null) return reason;
        }
        return null;
      }
    }
    if (t.startsWith('(') && t.endsWith(')')) {
      final nextVisited = {...visited, t};
      for (final (_, fieldType) in splitRecordTypeFields(t)) {
        final reason = _nonSendableIsolateType(fieldType, nextVisited);
        if (reason != null) return reason;
      }
      return null;
    }
    final head = _genericHead(t);
    if (_nonSendableHeads.contains(head)) {
      return '$head holds isolate-local state or native handles';
    }
    if (const {
          'List',
          'Set',
          'Iterable',
          'Optional',
          'Map',
          'Result',
          'QudsRegex'
        }.contains(head) &&
        t.endsWith('>')) {
      final nextVisited = {...visited, t};
      final args = splitTypeList(t.substring(head.length + 1, t.length - 1));
      for (final arg in args) {
        final reason = _nonSendableIsolateType(arg, nextVisited);
        if (reason != null) return reason;
      }
      return null;
    }
    if (_typeBounds.containsKey(t)) {
      final bound = _typeBounds[t]!;
      return _nonSendableIsolateType(bound, {...visited, t});
    }
    final cls = _typeSymbol(head)?.classDeclaration;
    if (cls != null) {
      final nextVisited = {...visited, t};
      final sub = _genericSubstitution(t, cls);
      if (cls.superclass != null) {
        final sup = _substitute(cls.superclass!, sub);
        final reason = _nonSendableIsolateType(sup, nextVisited);
        if (reason != null) return reason;
      }
      for (final field in cls.fields) {
        if (field.isStatic) continue;
        final fType =
            _substitute(model.declarations[field]?.type ?? field.type, sub);
        final reason = _nonSendableIsolateType(fType, nextVisited);
        if (reason != null) {
          return 'class $head has non-sendable field ${field.name}: $fType ($reason)';
        }
      }
      return null;
    }
    return null;
  }

  void _rejectSealedOutside(ClassDeclaration type, ClassDeclaration other) {
    final sealed = other.kind == 'sealed' || other.modifiers.contains('sealed');
    if (!sealed || other.kind == 'sealedType') return;
    final home = model.libraryOf[other] ?? '';
    final here = model.libraryOf[type] ?? library;
    if (home.isNotEmpty && home != here) {
      error('E703', 'A sealed type is extended outside its library', type);
    }
  }

  void _assignIndex(IndexAssignment node) {
    final readType = expression(node.target);
    final raw = model.types[node.target.object]!;
    if (raw.startsWith('readonly ')) {
      error('E307', 'A readonly reference cannot be mutated', node.target);
    }
    if (raw == 'dynamic' || raw == 'Map') {
      final value = expression(node.value);
      if (node.operator != '=' && node.operator != '??=') {
        binaryType(readType,
            node.operator.substring(0, node.operator.length - 1), value, node);
      }
      return;
    }
    final isMap = raw.startsWith('Map<');
    if (!isMap && _listElement(raw) == null) {
      final indexType = model.types[node.target.index]!;
      final value = expression(node.value);
      final written = node.operator == '='
          ? value
          : binaryType(
              readType,
              node.operator.substring(0, node.operator.length - 1),
              value,
              node);
      final owner = _typeSymbol(_genericHead(unwrap(raw)))?.classDeclaration;
      if (owner != null) {
        final classOp =
            _selectClassOperator(owner, raw, '[]=', [indexType, written]);
        if (classOp != null) {
          model.operatorCalls[node] = classOp;
          return;
        }
      }
      final extOp = _selectExtensionOperator(raw, '[]=', [indexType, written]);
      if (extOp != null) {
        model.operatorCalls[node] = extOp.$1;
        return;
      }
      error('E300', 'Indexed assignment needs a List or Map', node.target);
    }
    final target = isMap
        ? _splitTypes(raw.substring(4, raw.length - 1))[1]
        : _listElement(raw)!;
    final saved = _expected;
    _expected = target;
    final value = expression(node.value);
    _expected = saved;
    if (node.operator == '??=') {
      if (isMap) {
        if (!_acceptExpected(node.value, value, target)) {
          fail('Cannot assign $value to $target', node.value);
        }
      } else {
        if (!isNullableType(target) && target != 'Null') {
          fail('??= requires a nullable binding', node);
        }
        if (!_acceptExpected(node.value, value, target)) {
          fail('Cannot assign $value to $target', node.value);
        }
      }
      return;
    }
    final written = node.operator == '='
        ? value
        : binaryType(readType,
            node.operator.substring(0, node.operator.length - 1), value, node);
    if (!(node.operator == '='
        ? _acceptExpected(node.value, written, target)
        : compatible(written, target))) {
      fail('Cannot assign $written to $target', node.value);
    }
  }

  void _assignMember(MemberAssignment node) {
    final raw = expression(node.object);
    if (raw.startsWith('readonly ') ||
        (_readonlyMethod &&
            (node.object is ThisExpression ||
                node.object is Identifier &&
                    model.implicitThis.contains(node.object)))) {
      error('E307', 'A readonly reference cannot be mutated', node);
    }
    final type = unwrap(raw);
    final declaration = _typeSymbol(_genericHead(type))?.classDeclaration;
    final qudsTargetType =
        declaration == null ? null : memberType(type, node.name);
    if (qudsTargetType == null) {
      if (_assignNativeMember(node, raw, type)) return;
      fail(
          _hinted('No member ${node.name} on $raw', node.name,
              _memberCandidates(raw)),
          node);
    }
    final targetType = qudsTargetType;
    final properties =
        _propertiesOf(declaration!).where((item) => item.name == node.name);
    if (properties.isNotEmpty) {
      final property = properties.first;
      if (property.setter == null &&
          property.setterBody == null &&
          !(property.isExternal && property.externalHasSetter)) {
        fail('Property ${node.name} is read-only', node);
      }
      final value = expression(node.value);
      final written = node.operator == '=' || node.operator == '??='
          ? value
          : binaryType(
              targetType,
              node.operator.substring(0, node.operator.length - 1),
              value,
              node);
      if (node.operator == '??=') _checkIfNull(targetType, value, node);
      if (!(node.operator == '=' || node.operator == '??='
          ? _acceptExpected(node.value, written, targetType)
          : compatible(written, targetType))) {
        fail('Cannot assign $value to ${targetType}', node);
      }
      _checkMember(declaration, node.name, node);
      model.references[node] =
          Symbol(property.name, _dartMember(type, property.name), targetType);
      return;
    }
    final fields =
        _fieldsOf(declaration).where((item) => item.name == node.name);
    if (fields.isEmpty) {
      if (_assignNativeMember(node, raw, type)) return;
      fail('Cannot assign immutable field ${node.name}', node);
    }
    if (!fields.first.mutable &&
        !(_inConstructor &&
            node.object is ThisExpression &&
            node.operator == '=')) {
      fail('Cannot assign immutable field ${node.name}', node);
    }
    _checkMember(declaration, node.name, node);
    if (fields.first.isStatic != _isTypeReference(node.object)) {
      fail(
          fields.first.isStatic
              ? 'Static member ${node.name} is used on an instance'
              : 'Instance member ${node.name} is used on the type',
          node);
    }
    final value = expression(node.value);
    if (node.operator == '??=') {
      _checkIfNull(targetType, value, node);
    } else if (node.operator == '='
        ? !_acceptExpected(node.value, value, targetType)
        : !compatible(
            node.operator == '='
                ? value
                : binaryType(
                    targetType,
                    node.operator.substring(0, node.operator.length - 1),
                    value,
                    node),
            targetType)) {
      fail('Cannot assign $value to ${targetType}', node);
    }
    if (type == '_QudsLog' && fields.first.name == 'minimum') {
      final written = node.value;
      if (written is Literal &&
          written.value is String &&
          !const {'debug', 'info', 'warning', 'error'}
              .contains(written.value)) {
        error('E300', 'Unknown log level ${written.value}', written);
      }
    }
    model.references[node] = Symbol(
        fields.first.name, _dartMember(type, fields.first.name), targetType);
  }

  DartMember? _lookupNativeWritableMember(String type, String name,
      [Set<String> visited = const {}]) {
    if (visited.contains(type)) return null;
    final nextVisited = {...visited, type};
    final direct = _nativeShape(type)?.members[name] ?? _sdkMember(type, name);
    if (direct != null) return direct;
    final declaration = _typeSymbol(_genericHead(type))?.classDeclaration;
    if (declaration == null) return null;
    final substitution = _genericSubstitution(type, declaration);
    String instantiate(String raw) =>
        _substitute(_classMemberType(raw, declaration), substitution);
    for (final mixin in declaration.mixins.reversed) {
      final found =
          _lookupNativeWritableMember(instantiate(mixin), name, nextVisited);
      if (found != null) return found;
    }
    if (declaration.superclass != null) {
      return _lookupNativeWritableMember(
          _expandRawGenericEdge(instantiate(declaration.superclass!)),
          name,
          nextVisited);
    }
    return null;
  }

  bool _assignNativeMember(MemberAssignment node, String raw, String type) {
    if (type == 'dynamic') {
      final value = expression(node.value);
      if (node.operator != '=' && node.operator != '??=') {
        binaryType(
          'dynamic',
          node.operator.substring(0, node.operator.length - 1),
          value,
          node,
        );
      }
      return true;
    }
    final isTypeRef = model.references[node.object]?.nativeTop?.isType == true;
    final shape = _nativeShape(type);
    final sdk = isTypeRef
        ? shape?.statics[node.name]
        : _lookupNativeWritableMember(type, node.name);
    if (sdk == null || !sdk.getter) return false;
    if (!isTypeRef && isNullableType(type)) {
      fail('Cannot assign member ${node.name} on nullable $raw', node);
    }
    if (!sdk.writable) {
      fail('Property ${node.name} on $raw is read-only', node);
    }
    final readType = sdk.type;
    final targetType = sdk.setterType ?? sdk.type;
    final savedExpected = _expected;
    _expected = targetType;
    final value = expression(node.value);
    _expected = savedExpected;
    final written = node.operator == '=' || node.operator == '??='
        ? value
        : binaryType(
            readType,
            node.operator.substring(0, node.operator.length - 1),
            value,
            node,
          );
    if (node.operator == '??=') {
      _checkIfNull(targetType, value, node);
    }
    if (!(node.operator == '=' || node.operator == '??='
        ? _acceptExpected(node.value, written, targetType)
        : compatible(written, targetType))) {
      fail('Cannot assign $value to $targetType', node);
    }
    model.references[node] = _dartMemberSymbol(sdk, targetType);
    return true;
  }

  void _installChecks() {
    const docs =
        'Same checker as Dart package:test. A value that is not a matcher is compared with equals.';
    void bind(String name, String dartName, String type,
        {List<String> parameters = const [],
        int optional = 0,
        String? signature}) {
      _global.symbols[name] = Symbol(
        name,
        dartName,
        type,
        library: 'check',
        parameterTypes: parameters,
        optionalParameters: optional,
        signature: signature,
        documentation: docs,
      );
    }

    bind(
      'expect',
      '_qrun.qExpect',
      'void',
      signature:
          'expect(actual: Object?, matcher: Object?, reason: String?, skip: Object?) -> void',
    );
    bind(
      'expectLater',
      '_qrun.qExpectLater',
      'Future<void>',
      signature:
          'expectLater(actual: Object?, matcher: Object?, reason: String?, skip: Object?) -> Future<void>',
    );
    bind('fail', '_qrun.qFail', 'void',
        parameters: const ['String'],
        signature: 'fail(message: String) -> void');
    for (final check in checks) {
      bind(check.name, '_qmatch.${check.name}', 'dynamic',
          parameters: check.parameters,
          optional: check.optional,
          signature: check.signature);
    }
  }

  void _installLog() {
    const span = SourceSpan(1, 1, 0);
    Parameter parameter(String name, {Expression? fallback}) =>
        Parameter(name, 'dynamic', false, span, defaultValue: fallback);
    final methods = <FunctionDeclaration>[
      for (final level in const ['debug', 'info', 'warning', 'error'])
        FunctionDeclaration(
            level,
            [
              parameter('message'),
              parameter('data', fallback: const Literal(null, span)),
            ],
            'void',
            const <Statement>[],
            null,
            span),
      FunctionDeclaration('sink', [parameter('writer')], 'void',
          const <Statement>[], null, span),
    ];
    final type = ClassDeclaration(
        '_QudsLog',
        'class',
        [
          const FieldDeclaration(
              'minimum', 'String', true, false, Literal('debug', span), span)
        ],
        methods,
        const <ClassCase>[],
        const <Metadata>[],
        span);
    final symbol =
        Symbol('_QudsLog', '_QudsLog', '_QudsLog', classDeclaration: type);
    _global.symbols['_QudsLog'] = symbol;
    model.declarations[type] = symbol;
    for (final method in methods) {
      model.declarations[method] =
          Symbol(method.name, method.name, 'void', function: method)
              .withFunction(method);
    }
    _core.symbols['log'] = Symbol('log', 'log', '_QudsLog');
  }

  String elementType(String type, Node node) {
    if (type.startsWith('readonly ')) {
      return _readonlyView(type, elementType(type.substring(9), node));
    }
    final typed = _nativeShape(type)?.listElement;
    if (typed != null) {
      if (isNullableType(type)) {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            node);
      }
      return typed;
    }
    if (type.startsWith('List<') && type.endsWith('>')) {
      return type.substring(5, type.length - 1);
    }
    if (type.startsWith('Set<') && type.endsWith('>')) {
      return type.substring(4, type.length - 1);
    }
    if (type.startsWith('Range<') && type.endsWith('>')) {
      return type.substring(6, type.length - 1);
    }
    if (type.startsWith('Iterable<') && type.endsWith('>')) {
      return type.substring(9, type.length - 1);
    }
    if (type.startsWith('Stream<') && type.endsWith('>')) {
      return type.substring(7, type.length - 1);
    }
    if (type == 'String') return 'String';
    if (type == 'dynamic' ||
        type == 'List' ||
        type == 'Set' ||
        type == 'Iterable' ||
        type == 'Stream') {
      return 'dynamic';
    }
    fail('for-in requires a List, Set, range, iterable, or String', node);
  }

  void _bindPatternName(String name, String type, Pattern node,
      {required bool declare, required bool shadow}) {
    final existing = _lookupNonCore(name);
    if (shadow) {
      if (existing == null || _scope.symbols.containsKey(name)) {
        fail('shadow requires a binding in an outer scope', node);
      }
    } else if (_declareNewPattern) {
      if (_scope.symbols.containsKey(name)) {
        fail('Duplicate pattern binding $name', node);
      }
    } else if (declare &&
        existing != null &&
        (_scope.symbols.containsKey(name) || _assignPattern)) {
      if (existing.readonly || !existing.mutable) {
        error('E202', 'An immutable binding is assigned', node);
      }
      if (!compatible(type, existing.type)) {
        fail('Cannot assign $type to ${existing.type}', node);
      }
      model.declarations[node] = existing;
      model.rebinding.add(node);
      return;
    } else if (declare && existing != null) {
      fail('Binding would shadow $name; use shadow in an inner scope', node);
    }
    final symbol = create(name, type, mutable: _mutablePattern);
    _scope.symbols[name] = symbol;
    model.declarations[node] = symbol;
  }

  bool _refutable(Pattern pattern) => switch (pattern) {
        WildcardPattern() || BindingPattern() || RestPattern() => false,
        LiteralPattern() ||
        RelationalPattern() ||
        TypedPattern() ||
        OrPattern() ||
        NullCheckPattern() ||
        NullAssertPattern() =>
          true,
        AndPattern(:final left, :final right) =>
          _refutable(left) || _refutable(right),
        CastPattern(:final inner) => _refutable(inner),
        ListPattern(:final elements) => elements.any(_refutable),
        MapPattern(:final values) => values.any(_refutable),
        ConstructorPattern(:final typeName, :final fields) =>
          typeName.isNotEmpty || fields.any(_refutable),
      };

  void _withLet(
      String name, Expression value, Node owner, void Function() body) {
    if (_lookupNonCore(name) != null) {
      fail('Binding would shadow $name; use shadow in an inner scope', owner);
    }
    final raw = expression(value);
    if (!isNullableType(raw) && raw != 'Null') {
      fail('let requires a nullable value', value);
    }
    final saved = _scope;
    _scope = _Scope(saved);
    final bound = create(name, unwrap(raw));
    _scope.symbols[name] = bound;
    model.declarations[owner] = bound;
    body();
    _scope = saved;
  }

  void _withPattern(
      Expression scrutinee, Pattern pattern, void Function() body) {
    final matched = expression(scrutinee);
    final saved = _scope;
    _scope = _Scope(saved);
    bindPattern(pattern, matched, declare: true);
    final facts = <String, String>{};
    if (scrutinee is Identifier && pattern is TypedPattern) {
      facts[scrutinee.name] = pattern.type;
    }
    _withPromotions(facts, body);
    _scope = saved;
  }

  void bindPattern(Pattern pattern, String type, {bool declare = false}) {
    switch (pattern) {
      case WildcardPattern():
        return;
      case TypedPattern():
        if (pattern.name != null) {
          if (declare) {
            _bindPatternName(pattern.name!, pattern.type, pattern,
                declare: true, shadow: pattern.shadow);
          } else {
            final symbol = create(pattern.name!, pattern.type);
            _scope.symbols[pattern.name!] = symbol;
            model.declarations[pattern] = symbol;
          }
        }
      case BindingPattern():
        final enumType = nonNullableType(type);
        final enumDecl = _typeSymbol(_genericHead(enumType))?.classDeclaration;
        if (enumDecl != null && enumDecl.kind == 'enum' && !pattern.shadow) {
          final enumCase =
              enumDecl.cases.where((c) => c.name == pattern.name).firstOrNull;
          if (enumCase != null) {
            model.references[pattern] = model.declarations[enumCase] ??
                Symbol(enumCase.name, '$enumType.${enumCase.name}', enumType,
                    classDeclaration: enumDecl, classCase: enumCase);
            return;
          }
        }
        final existing = _scope.lookup(pattern.name);
        if (existing?.classCase != null ||
            (existing != null &&
                (existing.name == 'Ok' || existing.name == 'Error') &&
                existing.parameterTypes.isNotEmpty &&
                !pattern.shadow)) {
          model.references[pattern] = existing!;
          return;
        }
        if (!pattern.shadow &&
            !_assignPattern &&
            !_mutablePattern &&
            !_declareNewPattern) {
          final typeSym = _typeSymbol(pattern.name);
          if (typeSym != null &&
              (typeSym.classDeclaration != null ||
                  typeSym.nativeClass != null ||
                  typeSym.external ||
                  model.aliases.containsKey(pattern.name))) {
            model.references[pattern] = typeSym;
            return;
          }
        }
        _bindPatternName(pattern.name, type, pattern,
            declare: declare, shadow: pattern.shadow);
      case LiteralPattern():
        final litUnion = model.literalUnions[unwrap(type)];
        final savedExp = _expected;
        _expected = null;
        try {
          expression(pattern.literal);
        } finally {
          _expected = savedExp;
        }
        if (litUnion != null) {
          final isNullLit = pattern.literal is Literal &&
              (pattern.literal as Literal).value == null;
          if (isNullLit && isNullableType(type)) {
            break;
          }
          final litVal = extractConstLiteralValue(pattern.literal);
          if (litVal == null || !litUnion.valueSet.contains(litVal)) {
            final shown = litVal == null
                ? pattern.literal.runtimeType.toString()
                : litUnion.formatValue(litVal);
            error(
              'E300',
              'Pattern $shown is not a valid ${litUnion.name} '
                  '(expected one of: ${litUnion.values.map(litUnion.formatValue).join(', ')})',
              pattern,
            );
          }
        }
      case ListPattern():
        final bareType = nonNullableType(stripReadonlyType(type));
        final isKnownCollection = bareType.startsWith('List<') ||
            bareType.startsWith('Set<') ||
            bareType.startsWith('Iterable<') ||
            bareType.startsWith('Range<') ||
            bareType == 'String';
        if (_assignPattern || _mutablePattern) {
          if (!type.startsWith('List<') || !type.endsWith('>')) {
            fail('A list pattern requires a List', pattern);
          }
          if (pattern.elements.whereType<RestPattern>().length > 1) {
            fail('A list pattern has one rest', pattern);
          }
        }
        final element =
            isKnownCollection ? elementType(type, pattern) : 'Object?';
        final restType = isKnownCollection ? type : 'List<Object?>';
        for (final item in pattern.elements) {
          bindPattern(item, item is RestPattern ? restType : element,
              declare: declare);
        }
      case ConstructorPattern():
        if (pattern.typeName == 'Ok' || pattern.typeName == 'Error') {
          final bareResult = stripReadonlyType(type);
          if (!bareResult.startsWith('Result<') || !bareResult.endsWith('>')) {
            fail('${pattern.typeName} matches a Result', pattern);
          }
          final parts =
              _splitTypes(bareResult.substring(7, bareResult.length - 1));
          if (parts.length != 2) {
            fail('Result needs two type arguments', pattern);
          }
          final rawFieldType = pattern.typeName == 'Ok' ? parts[0] : parts[1];
          final fieldType = _readonlyView(type, rawFieldType);
          if (pattern.fields.length > 1) {
            fail('${pattern.typeName} has one field', pattern);
          }
          if (pattern.fields.length == 1) {
            bindPattern(pattern.fields.single, fieldType, declare: declare);
          }
          return;
        }
        if (pattern.typeName.isEmpty &&
            type.startsWith('(') &&
            type.endsWith(')')) {
          final inner = type.substring(1, type.length - 1).trim();
          final parts = _splitTypes(inner);
          final positional = <String>[];
          final named = <String, String>{};
          for (final part in parts) {
            final p = part.trim();
            if (p.startsWith('{') && p.endsWith('}')) {
              for (final entry in _splitTypes(p.substring(1, p.length - 1))) {
                final e = entry.trim();
                final colon = e.indexOf(':');
                if (colon > 0) {
                  named[e.substring(0, colon).trim()] =
                      e.substring(colon + 1).trim();
                } else {
                  final space = e.lastIndexOf(' ');
                  if (space > 0) {
                    named[e.substring(space + 1).trim()] =
                        e.substring(0, space).trim();
                  }
                }
              }
            } else {
              positional.add(p);
            }
          }
          var posIdx = 0;
          var positionalCount = 0;
          for (var i = 0; i < pattern.fields.length; i++) {
            final fieldName =
                i < pattern.names.length ? pattern.names[i] : null;
            if (fieldName == null) positionalCount++;
          }
          if ((_assignPattern || _mutablePattern) &&
              positionalCount != positional.length) {
            fail(
                'Record pattern expects $positionalCount positional fields, but $type has ${positional.length}',
                pattern);
          }
          for (var i = 0; i < pattern.fields.length; i++) {
            final fieldName =
                i < pattern.names.length ? pattern.names[i] : null;
            if (fieldName != null &&
                (_assignPattern || _mutablePattern) &&
                !named.containsKey(fieldName)) {
              fail('Record type $type has no named field $fieldName', pattern);
            }
            final fieldType = fieldName != null
                ? (named[fieldName] ?? 'dynamic')
                : (posIdx < positional.length ? positional[posIdx++] : type);
            bindPattern(pattern.fields[i], fieldType, declare: declare);
          }
          return;
        }
        final head = _genericHead(pattern.typeName);
        final declaration =
            head.isEmpty ? null : (_typeSymbol(head) ?? _global.symbols[head]);
        if (declaration != null) model.references[pattern] = declaration;
        final declClass = declaration?.classDeclaration;
        final subs = declClass != null && pattern.typeName.contains('<')
            ? _genericSubstitution(pattern.typeName, declClass)
            : const <String, String>{};
        final fields = declaration?.classCase?.fields ??
            (declClass != null
                ? _fieldsOf(declClass)
                : const <FieldDeclaration>[]);
        for (var i = 0; i < pattern.fields.length; i++) {
          final explicitName =
              i < pattern.names.length ? pattern.names[i] : null;
          String? fieldType;
          if (explicitName != null) {
            final matchedField =
                fields.where((f) => f.name == explicitName).firstOrNull;
            if (matchedField != null) {
              fieldType = _substitute(matchedField.type, subs);
            } else {
              fieldType = memberType(pattern.typeName, explicitName);
            }
          } else if (i < fields.length) {
            fieldType = _substitute(fields[i].type, subs);
          }
          bindPattern(pattern.fields[i], fieldType ?? type, declare: declare);
        }
      case MapPattern():
        final bareMap = nonNullableType(stripReadonlyType(type));
        final valueType = bareMap.startsWith('Map<') && bareMap.endsWith('>')
            ? () {
                final parts =
                    _splitTypes(bareMap.substring(4, bareMap.length - 1));
                return parts.length == 2 ? parts[1] : 'Object?';
              }()
            : 'Object?';
        for (var i = 0; i < pattern.keys.length; i++) {
          expression(pattern.keys[i]);
          bindPattern(pattern.values[i], valueType, declare: declare);
        }
      case RestPattern():
        if (pattern.name != null) {
          _bindPatternName(pattern.name!, type, pattern,
              declare: declare, shadow: pattern.shadow);
        }
      case OrPattern():
        bindPattern(pattern.left, type, declare: declare);
        bindPattern(pattern.right, type, declare: declare);
      case AndPattern():
        bindPattern(pattern.left, type, declare: declare);
        bindPattern(pattern.right, type, declare: declare);
      case RelationalPattern():
        expression(pattern.value);
      case CastPattern():
        validateType(pattern.type, pattern, allowVoid: false);
        bindPattern(pattern.inner, pattern.type, declare: declare);
      case NullCheckPattern():
      case NullAssertPattern():
        bindPattern(
            pattern is NullCheckPattern
                ? pattern.inner
                : (pattern as NullAssertPattern).inner,
            unwrap(type),
            declare: declare);
    }
  }

  bool _sameType(String from, String to) {
    from = _resolveType(from);
    to = _resolveType(to);
    if (from == to) return true;
    final source = _typeSymbol(from)?.classDeclaration;
    final target = _typeSymbol(to)?.classDeclaration;
    if (source != null && identical(source, target)) return true;
    if (isNullableType(from) && isNullableType(to)) {
      return _sameType(unwrap(from), unwrap(to));
    }
    final left = _genericHead(from);
    final right = _genericHead(to);
    if ((left == right ||
            (_typeSymbol(left)?.classDeclaration != null &&
                identical(_typeSymbol(left)?.classDeclaration,
                    _typeSymbol(right)?.classDeclaration))) &&
        left != from &&
        right != to &&
        from.endsWith('>') &&
        to.endsWith('>')) {
      final a = _splitTypes(from.substring(left.length + 1, from.length - 1));
      final b = _splitTypes(to.substring(right.length + 1, to.length - 1));
      return a.length == b.length &&
          List.generate(a.length, (index) => _sameType(a[index], b[index]))
              .every((value) => value);
    }
    return false;
  }

  bool compatible(String from, String to) {
    from = _resolveType(from);
    to = _resolveType(to);
    if (from == to || from == '*') return true;
    if ((to == 'dynamic' || to == 'Object' || to == 'Object?') &&
        from.startsWith('readonly ') &&
        !_readonlyBoundarySafe(from)) {
      return false;
    }
    if (to == 'dynamic') return true;
    if (to == 'Object?' && from != 'void') return true;
    final variable = unwrap(from);
    if (_typeNames.contains(variable) &&
        !to.contains(' | ') &&
        !to.contains(' & ') &&
        !to.startsWith('readonly ')) {
      if (isNullableType(from) && !isNullableType(to)) return false;
      final pair = (from, to);
      if (!_checkingBounds.add(pair)) return false;
      try {
        final bound = _typeBounds[variable] ?? 'Object?';
        if (isNullableType(to)) {
          if (variable == unwrap(to)) return true;
          return compatible(unwrap(bound), unwrap(to));
        }
        return compatible(bound, to);
      } finally {
        _checkingBounds.remove(pair);
      }
    }
    if (from.startsWith('readonly ') && !to.startsWith('readonly ')) {
      return false;
    }
    if (_sameType(from, to)) return true;
    final fromClass = _typeSymbol(from)?.classDeclaration;
    final toClass = _typeSymbol(to)?.classDeclaration;
    if (fromClass != null && identical(fromClass, toClass)) return true;
    if (from == 'dynamic' && to != 'void') return true;
    final fromLitUnion = model.literalUnions[from];
    if (fromLitUnion != null && compatible(fromLitUnion.baseType, to)) {
      return true;
    }
    if (isNullableType(from) && isNullableType(to)) {
      final fromNullableLit = model.literalUnions[unwrap(from)];
      if (fromNullableLit != null &&
          compatible(fromNullableLit.baseType, unwrap(to))) {
        return true;
      }
    }
    if (to == 'Object' &&
        from != 'void' &&
        from != 'Null' &&
        !isNullableType(from)) {
      return true;
    }
    if (to.contains(' & ')) {
      return to.split(' & ').every((part) => compatible(from, part.trim()));
    }
    if (from.contains(' & ')) {
      return from.split(' & ').any((part) => compatible(part.trim(), to));
    }
    if (to.startsWith('FutureOr<') && to.endsWith('>')) {
      final inner = to.substring(9, to.length - 1);
      return compatible(from, inner) || compatible(from, 'Future<$inner>');
    }
    if (_implementsType(from, to)) return true;
    if (to.startsWith('readonly ')) {
      final source = from.startsWith('readonly ') ? from.substring(9) : from;
      return compatible(source, to.substring(9));
    }
    if (from.startsWith('readonly ')) return false;
    final fromHead = _genericHead(from);
    final toHead = _genericHead(to);
    final sourceOwner = _typeSymbol(fromHead)?.classDeclaration;
    final targetOwner = _typeSymbol(toHead)?.classDeclaration;
    if (sourceOwner != null &&
        identical(sourceOwner, targetOwner) &&
        from.endsWith('>') &&
        to.endsWith('>')) {
      final sourceArgs =
          splitTypeList(from.substring(fromHead.length + 1, from.length - 1));
      final targetArgs =
          splitTypeList(to.substring(toHead.length + 1, to.length - 1));
      return sourceArgs.length == targetArgs.length &&
          List.generate(sourceArgs.length, (i) {
            final variance = i < sourceOwner.typeParameters.length
                ? sourceOwner.typeParameters[i].variance
                : '';
            if (variance == 'out') {
              return compatible(sourceArgs[i], targetArgs[i]);
            }
            return _sameType(sourceArgs[i], targetArgs[i]);
          }).every((v) => v);
    }
    if (from == 'Optional<Never>' && toHead == 'Optional') return true;
    if ((fromHead == toHead ||
            toHead == 'Iterable' && const {'List', 'Set'}.contains(fromHead)) &&
        const {
          'List',
          'Set',
          'Iterable',
          'Map',
          'Future',
          'Stream',
          'Result',
          'Optional',
          'QudsRegex',
        }.contains(fromHead) &&
        from.endsWith('>') &&
        to.endsWith('>')) {
      final source =
          _splitTypes(from.substring(fromHead.length + 1, from.length - 1));
      final target =
          _splitTypes(to.substring(toHead.length + 1, to.length - 1));
      if (source.length == target.length) {
        return List.generate(
                source.length,
                (index) =>
                    ((toHead == 'Future' || toHead == 'Stream') &&
                        target[index] == 'void') ||
                    ((toHead == 'Iterable' ||
                            toHead == 'Optional' ||
                            toHead == 'Future' ||
                            toHead == 'Stream')
                        ? compatible(source[index], target[index])
                        : _sameType(source[index], target[index])))
            .every((value) => value);
      }
    }
    if (directUnionType(from)) {
      return from.split(' | ').every((arm) => compatible(arm.trim(), to));
    }
    if (directUnionType(to)) {
      return to.split(' | ').any((arm) => compatible(from, arm.trim()));
    }
    if (isNullableType(to)) {
      return from == 'Null' || compatible(unwrap(from), unwrap(to));
    }
    if (isNullableType(from) || from == 'Null') return false;
    final fromGen = genericFunctionTypeParts(from);
    final toGen = genericFunctionTypeParts(to);
    if (fromGen != null || toGen != null) {
      if (fromGen != null && toGen != null) {
        final (fromTps, fromParams, fromReturn) = fromGen;
        final (toTps, toParams, toReturn) = toGen;
        if (fromTps.length != toTps.length) return false;
        final rename = <String, String>{};
        for (var i = 0; i < fromTps.length; i++) {
          rename[fromTps[i].$1] = toTps[i].$1;
        }
        final savedBounds = Map<String, String>.from(_typeBounds);
        final savedNames = Set<String>.from(_typeNames);
        for (final tp in toTps) {
          _typeNames.add(tp.$1);
          _typeBounds.remove(tp.$1);
          if (tp.$2 != null) _typeBounds[tp.$1] = tp.$2!;
        }
        try {
          for (var i = 0; i < fromTps.length; i++) {
            final fb = _substitute(fromTps[i].$2 ?? 'Object?', rename);
            final tb = toTps[i].$2 ?? 'Object?';
            if (fb != tb && !(compatible(fb, tb) && compatible(tb, fb))) {
              return false;
            }
          }
          final renamedFrom =
              _substitute('($fromParams) -> $fromReturn', rename);
          return compatible(renamedFrom, '($toParams) -> $toReturn');
        } finally {
          _typeBounds
            ..clear()
            ..addAll(savedBounds);
          _typeNames
            ..clear()
            ..addAll(savedNames);
        }
      }
      if (fromGen != null && functionTypeParts(to) != null) {
        final (fromTps, fromParams, fromReturn) = fromGen;
        final (toParams, toReturn) = _functionParts(to);
        if (!functionParametersCompatible(
            fromParams, toParams, (_, __) => true)) {
          return false;
        }
        final sourceShapes = functionParameters(fromParams);
        final targetShapes = functionParameters(toParams);
        final positions = sourceShapes.where((p) => !p.named).toList();
        final labels = {
          for (final p in sourceShapes.where((p) => p.named)) p.name: p
        };
        final typeParams = [
          for (final tp in fromTps)
            TypeParameter(tp.$1, const SourceSpan(1, 1, 0, file: '<inferred>'),
                bound: tp.$2)
        ];
        final inferred = <String, String>{};
        var pos = 0;
        for (final target in targetShapes) {
          final original =
              target.named ? labels[target.name]! : positions[pos++];
          if (!_inferGeneric(
              original.type, target.type, inferred, typeParams)) {
            return false;
          }
        }
        if (toReturn != 'void') {
          final remReturn = _substitute(fromReturn, inferred);
          if (!_inferGeneric(remReturn, toReturn, inferred, typeParams)) {
            return false;
          }
        }
        final subst = <String, String>{};
        for (final tp in fromTps) {
          final resolved = inferred[tp.$1];
          if (resolved == null) return false;
          if (tp.$2 != null && !compatible(resolved, tp.$2!)) return false;
          subst[tp.$1] = resolved;
        }
        return compatible(
            _substitute('($fromParams) -> $fromReturn', subst), to);
      }
      return false;
    }
    if (functionTypeParts(from) != null || functionTypeParts(to) != null) {
      if (functionTypeParts(from) != null && functionTypeParts(to) != null) {
        final (fromParams, fromReturn) = _functionParts(from);
        final (toParams, toReturn) = _functionParts(to);
        return functionParametersCompatible(fromParams, toParams, compatible) &&
            (toReturn == 'void' || compatible(fromReturn, toReturn));
      }
      return false;
    }
    final native = _nativeShape(from);
    if (native != null &&
        !from.startsWith('readonly ') &&
        !isNullableType(from)) {
      if (native.instantiatedSupertypes
          .any((parent) => compatible(parent, to))) {
        return true;
      }
      if (!to.contains('<') && native.supertypes.contains(to)) return true;
      final element = native.listElement;
      for (final prefix in ['List<', 'Iterable<']) {
        if (element != null &&
            to.startsWith(prefix) &&
            to.endsWith('>') &&
            _sameType(element, to.substring(prefix.length, to.length - 1))) {
          return true;
        }
      }
    }
    if (to == 'num' && (from == 'int' || from == 'double')) return true;
    if (to == 'Pattern' && (from == 'String' || from == 'RegExp')) return true;
    if (to.startsWith('Comparable<') && to.endsWith('>')) {
      final arg = to.substring(11, to.length - 1).trim();
      if ((from == 'num' || from == 'int' || from == 'double') &&
          compatible('num', arg)) {
        return true;
      }
      if (from == 'String' && compatible('String', arg)) return true;
      if (from == 'DateTime' && compatible('DateTime', arg)) return true;
      if (from == 'Duration' && compatible('Duration', arg)) return true;
    }

    return false;
  }

  bool _implementsType(String from, String to,
      [Set<String> visited = const {}]) {
    if (isNullableType(from) ||
        isNullableType(to) ||
        visited.contains(_genericHead(from))) {
      return false;
    }
    final declaration = _typeSymbol(_genericHead(from))?.classDeclaration;
    if (declaration == null) return false;
    final substitution = _genericSubstitution(from, declaration);
    for (final edge in [
      if (declaration.superclass != null) declaration.superclass!,
      ...declaration.interfaces,
      ...declaration.mixins,
    ]) {
      final parent = _expandRawGenericEdge(
          _substitute(_classMemberType(edge, declaration), substitution));
      if (_sameType(parent, to) ||
          (_genericHead(parent) == _genericHead(to) &&
              compatible(parent, to)) ||
          (_nativeShape(parent) != null && compatible(parent, to)) ||
          _implementsType(parent, to, {...visited, _genericHead(from)})) {
        return true;
      }
    }
    return false;
  }

  void _checkInterface(
      ClassDeclaration implementation, String type, Set<String> visited) {
    final head = _genericHead(type);
    if (!visited.add(head)) {
      error('E700', 'Cyclic interface inheritance', implementation);
    }
    validateType(type, implementation, allowVoid: false);
    final face = _typeSymbol(head)?.classDeclaration;
    if (face == null) {
      const dartInterfaces = {
        'Comparable',
        'Exception',
        'Error',
        'Iterator',
        'Iterable',
        'Pattern',
        'Sink',
        'EventSink',
        'StreamSink',
        'Converter',
        'Codec',
        'Stream',
        'Future',
      };
      if (dartInterfaces.contains(head) || _nativeShape(head) != null) {
        return;
      }
      error('E700', 'implements expects an interface', implementation);
    }
    if (face.kind != 'interface') {
      error('E700', 'implements expects an interface', implementation);
    }
    final substitution = _genericSubstitution(type, face);
    void requireMember(String name, String expected, {bool getter = true}) {
      if (getter) {
        final field =
            _fieldsOf(implementation).where((f) => f.name == name).lastOrNull;
        final property = _propertiesOf(implementation)
            .where((p) => p.name == name)
            .lastOrNull;
        if (field == null &&
            (property == null ||
                property.getter == null && property.getterBody == null)) {
          error('E700', 'interface getter $name is not implemented',
              implementation);
        }
      }
      final field =
          _fieldsOf(implementation).where((f) => f.name == name).lastOrNull;
      if (field?.isStatic == true) {
        error('E700', 'interface member $name is static', implementation);
      }
      final actual = memberType(implementation.name, name);
      if (actual == null ||
          !compatible(actual,
              _substitute(_classMemberType(expected, face), substitution))) {
        error('E700', 'interface member $name is not implemented',
            implementation);
      }
    }

    for (final field in face.fields) {
      requireMember(field.name, field.type);
    }
    for (final property in face.properties) {
      requireMember(property.name, property.type,
          getter: property.getter != null || property.getterBody != null);
      if (property.setterBody != null) {
        final field = _fieldsOf(implementation)
            .where((f) => f.name == property.name)
            .firstOrNull;
        final actual = _propertiesOf(implementation)
            .where((p) => p.name == property.name)
            .firstOrNull;
        if ((field?.mutable != true && actual?.setterBody == null) ||
            !_sameType(memberType(implementation.name, property.name)!,
                _substitute(property.type, substitution))) {
          error('E700', 'interface setter ${property.name} is not implemented',
              implementation);
        }
      }
    }
    for (final method in face.methods) {
      final candidates = method.isOperator
          ? [
              if (_method(implementation, method.name) case final actual?)
                actual
            ]
          : _methods(implementation, method.name);
      final matched = candidates.where((candidate) {
        final owner = _methodReceiver(implementation.name, candidate);
        return owner != null &&
            _methodContractCompatible(
                candidate,
                owner.$2,
                _genericSubstitution(owner.$1, owner.$2),
                method,
                face,
                substitution);
      });
      if (matched.isEmpty) {
        error('E700', 'interface method ${method.name} is not implemented',
            implementation);
      }
    }
    if (face.superclass != null) {
      _checkInterface(
          implementation,
          _substitute(_classMemberType(face.superclass!, face), substitution),
          visited);
    }
  }

  String _qualifiedMethodType(
      String type, ClassDeclaration? owner, FunctionDeclaration method) {
    if (owner == null) return type;
    final home = model.libraryOf[owner];
    if (home == null || home.isEmpty || home == _activeLibrary) return type;
    _libraryScope(home);
    return _libraryType(type, home, shadows: {
      ...owner.typeParameters.map((p) => p.name),
      ...method.typeParameters.map((p) => p.name)
    });
  }

  bool _methodContractCompatible(
      FunctionDeclaration actual,
      ClassDeclaration actualOwner,
      Map<String, String> actualClass,
      FunctionDeclaration expected,
      ClassDeclaration expectedOwner,
      Map<String, String> expectedClass,
      {bool ignoreReturn = false}) {
    if (actual.typeParameters.length != expected.typeParameters.length ||
        actual.isStatic != expected.isStatic ||
        isReadonlyMethod(expected) && !isReadonlyMethod(actual) ||
        actual.parameters.length != expected.parameters.length) {
      return false;
    }
    final actualMap = {...actualClass};
    final expectedMap = {...expectedClass};
    final bounds = <String, String>{};
    for (var i = 0; i < actual.typeParameters.length; i++) {
      var name = '_QMethodType$i';
      while (_scope.lookup(name) != null ||
          model.aliases.containsKey(name) ||
          _typeNames.contains(name) ||
          bounds.containsKey(name)) {
        name += '_';
      }
      actualMap[actual.typeParameters[i].name] = name;
      expectedMap[expected.typeParameters[i].name] = name;
      bounds[name] = 'Object?';
    }
    String normalize(String type, ClassDeclaration owner,
            FunctionDeclaration method, Map<String, String> map) =>
        _substitute(_qualifiedMethodType(type, owner, method), map);
    for (var i = 0; i < actual.typeParameters.length; i++) {
      final left = normalize(actual.typeParameters[i].bound ?? 'Object?',
          actualOwner, actual, actualMap);
      final right = normalize(expected.typeParameters[i].bound ?? 'Object?',
          expectedOwner, expected, expectedMap);
      if (!_sameType(left, right)) return false;
      bounds[actualMap[actual.typeParameters[i].name]!] = right;
    }
    for (var i = 0; i < actual.parameters.length; i++) {
      if (!_parameterKindFits(expected.parameters[i], actual.parameters[i]) ||
          expected.parameters[i].isNamed &&
              actual.parameters[i].name != expected.parameters[i].name ||
          actual.parameters[i].variadic != expected.parameters[i].variadic ||
          expected.parameters[i].defaultValue != null &&
              actual.parameters[i].defaultValue == null) {
        return false;
      }
    }
    final hasCovariant = actual.parameters.any((p) => p.isCovariant) ||
        expected.parameters.any((p) => p.isCovariant);
    if (hasCovariant) {
      for (var i = 0; i < actual.parameters.length; i++) {
        final actualParam = normalize(
            actual.parameters[i].type, actualOwner, actual, actualMap);
        final expectedParam = normalize(
            expected.parameters[i].type, expectedOwner, expected, expectedMap);
        final isCov = actual.parameters[i].isCovariant ||
            expected.parameters[i].isCovariant;
        if (isCov) {
          if (!_contractTypeCompatible(actualParam, expectedParam, bounds) &&
              !_contractTypeCompatible(expectedParam, actualParam, bounds)) {
            return false;
          }
        } else if (!_contractTypeCompatible(
            expectedParam, actualParam, bounds)) {
          return false;
        }
      }
      if (ignoreReturn) return true;
      final actualRet = normalize(
          model.declarations[actual]?.type ?? actual.returnType ?? 'void',
          actualOwner,
          actual,
          actualMap);
      final expectedRet = normalize(
          model.declarations[expected]?.type ?? expected.returnType ?? 'void',
          expectedOwner,
          expected,
          expectedMap);
      return expectedRet == 'void' ||
          _contractTypeCompatible(actualRet, expectedRet, bounds);
    }
    String signature(FunctionDeclaration method) => ignoreReturn
        ? _callableSignature(method.parameters,
            method.parameters.map((p) => p.type).toList(), 'void')
        : functionType(method);
    return _contractTypeCompatible(
        normalize(signature(actual), actualOwner, actual, actualMap),
        normalize(signature(expected), expectedOwner, expected, expectedMap),
        bounds);
  }

  bool _contractTypeCompatible(
      String from, String to, Map<String, String> bounds,
      [Set<String> visited = const {}]) {
    if (from == to || to == 'dynamic' || to == 'Object?' && from != 'void') {
      return true;
    }
    final key = '$from -> $to';
    if (visited.contains(key)) return false;
    final next = {...visited, key};
    if (isNullableType(to)) {
      if (from == 'Null') return true;
      var source = unwrap(from);
      if (source == unwrap(to)) return true;
      if (bounds[source] case final bound?) source = unwrap(bound);
      return _contractTypeCompatible(source, unwrap(to), bounds, next);
    }
    if (isNullableType(from) || from == 'Null') return false;
    if (bounds[from] case final bound?) {
      return _contractTypeCompatible(bound, to, bounds, next);
    }
    if (bounds.containsKey(to)) return false;
    final left = functionTypeParts(from);
    final right = functionTypeParts(to);
    if (left != null && right != null) {
      if (!functionParametersCompatible(left.$1, right.$1,
          (a, b) => _contractTypeCompatible(a, b, bounds, next))) {
        return false;
      }
      return right.$2 == 'void' ||
          _contractTypeCompatible(left.$2, right.$2, bounds, next);
    }
    return compatible(from, to);
  }

  void _checkIntersection(List<String> parts, Node node) {
    const concrete = {'int', 'double', 'num', 'bool', 'String', 'Null'};
    for (var i = 0; i < parts.length; i++) {
      for (var j = i + 1; j < parts.length; j++) {
        final left = parts[i];
        final right = parts[j];
        if (compatible(left, right) || compatible(right, left)) continue;
        if (concrete.contains(left) && concrete.contains(right)) {
          error('E306', 'An intersection cannot be satisfied', node);
        }
      }
    }
  }

  void _checkVariance(ClassDeclaration type) {
    for (final parameter in type.typeParameters) {
      if (parameter.variance.isEmpty) continue;
      final want = parameter.variance == 'out' ? 1 : -1;
      void visit(String raw, int polarity) {
        final current = raw.trim();
        if (current.isEmpty || current == 'dynamic') return;
        if (current.startsWith('readonly ')) {
          visit(current.substring(9), polarity);
          return;
        }
        if (isNullableType(current)) {
          visit(current.substring(0, current.length - 1), polarity);
          return;
        }
        if (current.contains(' & ') || current.contains(' | ')) {
          for (final part in current.split(RegExp(' [&|] '))) {
            visit(part, polarity);
          }
          return;
        }
        if (functionTypeParts(current) != null) {
          final (parameters, returns) = _functionParts(current);
          for (final item in _splitTypes(parameters)) {
            visit(functionParameterType(item), -polarity);
          }
          visit(returns, polarity);
          return;
        }
        final open = current.indexOf('<');
        if (open > 0 && current.endsWith('>')) {
          final head = current.substring(0, open);
          final inner = current.substring(open + 1, current.length - 1);
          final parts = _splitTypes(inner);
          final target = _typeSymbol(head)?.classDeclaration;
          if (target != null && parts.length == target.typeParameters.length) {
            for (var i = 0; i < parts.length; i++) {
              final declared = target.typeParameters[i].variance;
              final nextPolarity = declared == 'out'
                  ? polarity
                  : declared == 'in'
                      ? -polarity
                      : 0;
              visit(parts[i], nextPolarity);
            }
            return;
          }
          final covariant = {
            'List',
            'Set',
            'Iterable',
            'Future',
            'Stream',
            'Optional'
          }.contains(head);
          if (head == 'Map' || head == 'Result') {
            if (parts.length == 2) {
              visit(parts[0], 0);
              visit(parts[1], polarity);
            }
          } else {
            for (final part in parts) {
              visit(part, covariant ? polarity : 0);
            }
          }
          return;
        }
        if (current == parameter.name && polarity != want) {
          error(
              'E304',
              'Variance ${parameter.variance} ${parameter.name} is not sound',
              parameter);
        }
      }

      if (type.superclass != null) visit(type.superclass!, 1);
      for (final face in type.interfaces) {
        visit(face, 1);
      }
      for (final mix in type.mixins) {
        visit(mix, 1);
      }
      for (final field in type.fields) {
        visit(field.type, field.mutable ? 0 : 1);
      }
      for (final property in type.properties) {
        if (property.getter != null || property.getterBody != null) {
          visit(property.type, 1);
        }
        if (property.setter != null || property.setterBody != null) {
          visit(property.type, -1);
        }
      }
      for (final method in type.methods) {
        if (method.returnType != null) visit(method.returnType!, 1);
        for (final item in method.parameters) {
          visit(item.type, -1);
        }
      }
    }
  }

  void registerAnnotation(AnnotationDeclaration node) {
    if (model.annotations.contains(node.name)) {
      fail('Annotation ${node.name} is already defined', node);
    }
    for (final parameter in node.parameters) {
      validateType(parameter.type, parameter, allowVoid: false);
    }
    model.annotations.add(node.name);
    model.annotationShapes[node.name] = node;
  }
}
