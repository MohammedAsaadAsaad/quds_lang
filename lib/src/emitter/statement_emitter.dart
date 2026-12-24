part of '../emitter.dart';

mixin _StatementEmitter on _DartEmitterBase {
  void statement(Statement node) {
    _span = node.span;
    final walrusHoists = model.walrusHoists[node];
    if (walrusHoists != null &&
        walrusHoists.isNotEmpty &&
        _emittedWalrusHoists.add(node)) {
      for (final sym in walrusHoists) {
        _walrusHoistedSymbols.add(sym);
        line('late ${_dartType(sym.type)} ${sym.dartName};');
      }
    }
    final contextIndex = model.loopContextIndexes[node];
    if (contextIndex != null && _contextLoopEmitting.add(node)) {
      line('{');
      _depth++;
      line('var ${_contextCounter(contextIndex)} = -1;');
      try {
        statement(node);
      } finally {
        _contextLoopEmitting.remove(node);
      }
      _depth--;
      line('}');
      return;
    }
    switch (node) {
      case Binding():
        if (model.assignments.contains(node)) {
          if (_skipBindings.contains(node)) break;
          final symbol = model.references[node]!;
          final target =
              symbol.field ? 'this.${symbol.dartName}' : _cell(symbol);
          final customOp = model.operatorCalls[node];
          final customSym =
              customOp == null ? null : model.declarations[customOp];
          if (customOp != null &&
              customSym != null &&
              customSym.dartName != customOp.name) {
            line(
                '$target = ($target).${customSym.dartName}(${expression(node.value)});');
          } else if (node.operator == '**=') {
            final rhs = expression(node.value);
            line(
                '$target = ${_emitPowExpr(target, rhs, symbol.type, model.types[node.value], symbol.type)};');
          } else if (node.operator == '+=' &&
              symbol.type == 'String' &&
              model.types[node.value] != 'String') {
            line("$target += '\${${expression(node.value)}}';");
          } else {
            line('$target ${node.operator} ${expression(node.value)};');
          }
        } else {
          final symbol = model.declarations[node]!;
          if (symbol.reactive == 'state' || symbol.reactive == 'computed') {
            final computed = symbol.reactive == 'computed';
            if (computed) {
              _useComputed = true;
            } else {
              _useState = true;
            }
            final wrapper = computed ? '_QudsComputed' : '_QudsState';
            final type = _dartType(symbol.type);
            if (computed) {
              line('late $wrapper<$type> ${symbol.dartName};');
              line(
                  '${symbol.dartName} = $wrapper<$type>(() => ${expression(node.value)});');
            } else {
              line(
                  'final ${symbol.dartName} = $wrapper<$type>(${expression(node.value)});');
            }
            return;
          }
          final modifier = symbol.late
              ? (symbol.mutable ? 'late ' : 'late final ')
              : symbol.constant
                  ? 'const '
                  : symbol.mutable
                      ? ''
                      : 'final ';
          if (node.open) {
            line('$modifier${_dartType(symbol.type)} ${symbol.dartName};');
            return;
          }
          if (symbol.constant) {
            _constNames.add(symbol.dartName);
            if (_depth == 0) _topLevelConsts.add(symbol.dartName);
          }
          final initializer =
              expression(node.value, constantContext: symbol.constant);
          final declared = symbol.type == 'dynamic'
              ? (_externalConstructor(node.value) ?? _dartType(symbol.type))
              : _typeOf(symbol);
          if (_referencesDeferredPrefix(declared)) {
            final kw = modifier.isEmpty ? 'var ' : modifier;
            line('$kw${symbol.dartName} = $initializer;');
          } else {
            line('$modifier$declared ${symbol.dartName} = $initializer;');
          }
        }
      case ReturnStatement():
        if (_inDo) {
          _useReturn = true;
          line(node.value == null
              ? 'throw _QudsReturn(null);'
              : 'throw _QudsReturn(${_wrapReturn(expression(node.value!))});');
        } else if (_activeEnsures.isNotEmpty) {
          if (node.value == null) {
            _emitContractEnsures(_activeEnsures);
            line('return;');
          } else {
            final resVar = _activeEnsureResultName ?? '_qResult_${_temps++}';
            line('{');
            _depth++;
            line('final $resVar = ${_wrapReturn(expression(node.value!))};');
            _emitContractEnsures(_activeEnsures);
            line('return $resVar;');
            _depth--;
            line('}');
          }
        } else {
          line(node.value == null
              ? 'return;'
              : 'return ${_wrapReturn(expression(node.value!))};');
        }
      case ResultStatement():
        line('return ${expression(node.value)};');
      case CForStatement():
        _beginLoop(node.elseBody);
        final init = node.init as Binding;
        final symbol = model.declarations[init]!;
        final step = node.step == null ? '' : _runtimeStep(node.step!);
        final keyword = symbol.mutable ? '' : 'final ';
        line(
            'for ($keyword${_dartType(symbol.type)} ${symbol.dartName} = ${expression(init.value)}; ${expression(node.condition)}; $step) {');
        _depth++;
        _iterationStatements(node, node.body);
        _depth--;
        line('}');
        _endLoop(node.elseBody);
      case TryStatement():
        _emitTry(node);
      case ThrowStatement():
        line('throw ${expression(node.value)};');
      case RethrowStatement():
        line('rethrow;');
      case YieldStatement():
        final value = expression(node.value);
        final guarded = node.star && _returnView != null
            ? '($value).map((_qy) => ${_wrapReturn('_qy')})'
            : _wrapReturn(value);
        line('${node.star ? 'yield*' : 'yield'} $guarded;');
      case WatchStatement():
        _useState = true;
        _useWatch = true;
        line('${_watchList}.add(_qWatch(() {');
        _depth++;
        line(
            '(() { final watched = ${expression(node.value)}; return watched; })();');
        statements(node.body);
        _depth--;
        line('}));');
      case OnceStatement():
        final flag = _onceFlags[node]!;
        line('if (!$flag) {');
        _depth++;
        line('$flag = true;');
        statements(node.body);
        _depth--;
        line('}');
      case BatchStatement():
        _useState = true;
        _useBatch = true;
        line('_qBatch(() {');
        _depth++;
        statements(node.body);
        _depth--;
        line('});');
      case RepeatStatement():
        _beginLoop(node.elseBody);
        if (node.count != null) {
          final count = '_qn${_temps++}';
          final index = '_qi${_temps++}';
          final totalSym = model.loopContextTotals[node];
          line('{');
          _depth++;
          line('final $count = ${expression(node.count!)};');
          if (totalSym != null) {
            line('final int ${totalSym.dartName} = $count;');
          }
          line(
              'if ($count < 0) throw RangeError.range($count, 0, null, "count");');
          line('for (var $index = 0; $index < $count; $index = $index + 1) {');
          _depth++;
          _iterationStatements(node, node.body);
          _depth--;
          line('}');
          _depth--;
          line('}');
          _endLoop(node.elseBody);
          break;
        }
        line('do {');
        _depth++;
        _iterationStatements(node, node.body);
        _depth--;
        final index = model.loopContextIndexes[node];
        final condition = expression(node.condition!);
        final tested = index == null
            ? condition
            : '(switch (${_contextCounter(index)}) { final ${index.dartName} => $condition })';
        line('} while ($tested);');
        _endLoop(node.elseBody);
      case TestDeclaration():
        _useTests = true;
        final tested = model.declarations[node]!;
        final title = quote(node.title);
        final isGroup = node.kind == 'group';
        line('Future<void> ${tested.dartName}() async {');
        _depth++;
        line('if (_qTestFailFast && _qTestFailed > 0) return;');
        if (isGroup) {
          line('final _qBefore = _qTestFailed;');
          line('final _qBeforeMatched = _qTestMatched;');
          line('_qTestGroups.add($title);');
        } else {
          line(
              "final _qFullName = _qTestGroups.isEmpty ? $title : '\${_qTestGroups.join(' ')} ' + $title;");
          line(
              'if (_qTestFilter != null && !_qTestFilter!(_qFullName)) return;');
          line('_qTestMatched = _qTestMatched + 1;');
          line('final _qBefore = _qTestFailed;');
        }
        line('try {');
        _depth++;
        for (final child in node.body) {
          statement(child);
          if (child is TestDeclaration) {
            line('await ${model.declarations[child]!.dartName}();');
          }
        }
        _depth--;
        line('} on StateError catch (error, stackTrace) {');
        _depth++;
        line('_qTestFailed = _qTestFailed + 1;');
        line("print('FAIL ' + $title + ': ' + error.message);");
        line(
            "final _qFrames = stackTrace.toString().split('\\n').where((l) => l.contains('.dart:')).take(4).join('\\n');");
        line('if (_qFrames.isNotEmpty) print(_qFrames);');
        _depth--;
        line('} catch (error, stackTrace) {');
        _depth++;
        line('_qTestFailed = _qTestFailed + 1;');
        line("print('FAIL ' + $title + ': ' + error.toString());");
        line(
            "final _qFrames = stackTrace.toString().split('\\n').where((l) => l.contains('.dart:')).take(4).join('\\n');");
        line('if (_qFrames.isNotEmpty) print(_qFrames);');
        _depth--;
        if (isGroup) {
          line('} finally {');
          _depth++;
          line('_qTestGroups.removeLast();');
          _depth--;
          line('}');
          line(
              "if (_qTestFailed == _qBefore && (_qTestFilter == null || _qTestMatched > _qBeforeMatched)) print('ok ' + $title);");
        } else {
          line('}');
          line("if (_qTestFailed == _qBefore) print('ok ' + $title);");
        }
        _depth--;
        line('}');
      case ExpressionStatement():
        line('${expression(node.expression)};');
      case IfStatement():
        line('if (${expression(node.condition, opaqueBool: true)}) {');
        _depth++;
        statements(node.thenBody);
        _depth--;
        if (node.elseBody.isNotEmpty) {
          line('} else {');
          _depth++;
          statements(node.elseBody);
          _depth--;
        }
        line('}');
      case ForStatement():
        _beginLoop(node.elseBody);
        final symbol = model.declarations[node]!;
        final indexSymbol = model.loopIndexes[node];
        final snapshot = model.loopContextSnapshots[node];
        var iterable = _iterated(node);
        if (_bareType(model.types[node.iterable]) == 'String') {
          iterable = '($iterable).split(\'\')';
        }
        if (model.loopPairs.contains(node) && indexSymbol != null) {
          final iterType = _bareType(model.types[node.iterable]);
          if (iterType == 'Map' || iterType.startsWith('Map<')) {
            final entry = '_qe${_temps++}';
            if (snapshot != null) {
              final entriesVar = '_qm${_temps++}';
              line('{');
              _depth++;
              line('final $entriesVar = ($iterable).entries.toList();');
              line(
                  'final List<${_dartType(symbol.type)}> ${snapshot.dartName} = [for (final _qItem in $entriesVar) _qItem.value];');
              line(
                  '${node.awaiting ? 'await ' : ''}for (final $entry in $entriesVar) {');
              _depth++;
              line('final ${indexSymbol.dartName} = $entry.key;');
              line('final ${symbol.dartName} = $entry.value;');
              _iterationStatements(node, node.body);
              _depth--;
              line('}');
              _depth--;
              line('}');
              _endLoop(node.elseBody);
              break;
            }
            line(
                '${node.awaiting ? 'await ' : ''}for (final $entry in ($iterable).entries) {');
            _depth++;
            line('final ${indexSymbol.dartName} = $entry.key;');
            line('final ${symbol.dartName} = $entry.value;');
            _iterationStatements(node, node.body);
            _depth--;
            line('}');
            _endLoop(node.elseBody);
            break;
          }
          final record = '_qp${_temps++}';
          final element = '(${indexSymbol.type}, ${symbol.type})';
          if (snapshot != null) {
            final pairsVar = '_qps${_temps++}';
            line('{');
            _depth++;
            line('final $pairsVar = ($iterable).toList();');
            line(
                'final List<${_dartType(symbol.type)}> ${snapshot.dartName} = [for (final _qItem in $pairsVar) _qItem.\$2];');
            line(
                '${node.awaiting ? 'await ' : ''}for (final ${_dartType(element)} $record in $pairsVar) {');
            _depth++;
            line('final ${indexSymbol.dartName} = $record.\$1;');
            line('final ${symbol.dartName} = $record.\$2;');
            _iterationStatements(node, node.body);
            _depth--;
            line('}');
            _depth--;
            line('}');
            _endLoop(node.elseBody);
            break;
          }
          line(
              '${node.awaiting ? 'await ' : ''}for (final ${_dartType(element)} $record in $iterable) {');
          _depth++;
          line('final ${indexSymbol.dartName} = $record.\$1;');
          line('final ${symbol.dartName} = $record.\$2;');
          _iterationStatements(node, node.body);
          _depth--;
          line('}');
          _endLoop(node.elseBody);
          break;
        }
        if (snapshot != null) {
          line('{');
          _depth++;
          line(
              'final List<${_dartType(symbol.type)}> ${snapshot.dartName} = ($iterable).toList();');
          final snapHeader =
              '${node.awaiting ? 'await ' : ''}for (final ${_dartType(symbol.type)} ${symbol.dartName} in ${snapshot.dartName}) {';
          if (indexSymbol == null) {
            line(snapHeader);
            _depth++;
            _iterationStatements(node, node.body);
            _depth--;
            line('}');
          } else {
            final counter = '_qi${_temps++}';
            line('var $counter = 0;');
            line(snapHeader);
            _depth++;
            line('final ${indexSymbol.dartName} = $counter;');
            line('$counter = $counter + 1;');
            _iterationStatements(node, node.body);
            _depth--;
            line('}');
          }
          _depth--;
          line('}');
          _endLoop(node.elseBody);
          break;
        }
        final header =
            '${node.awaiting ? 'await ' : ''}for (final ${_dartType(symbol.type)} ${symbol.dartName} in $iterable) {';
        if (indexSymbol == null) {
          line(header);
          _depth++;
          _iterationStatements(node, node.body);
          _depth--;
          line('}');
          _endLoop(node.elseBody);
          break;
        }
        final counter = '_qi${_temps++}';
        line('{ var $counter = 0;');
        _depth++;
        line(header);
        _depth++;
        line('final ${indexSymbol.dartName} = $counter;');
        line('$counter = $counter + 1;');
        _iterationStatements(node, node.body);
        _depth--;
        line('}');
        _depth--;
        line('}');
        _endLoop(node.elseBody);
      case WhileStatement():
        _beginLoop(node.elseBody);
        if (node.letName != null) {
          final bound = model.declarations[node]!;
          final temp = '_qn${_temps++}';
          line('while (true) {');
          _depth++;
          _usePresent = true;
          line('final $temp = ${expression(node.condition)};');
          line('if (!_qPresent($temp)) break;');
          line(
              'final ${_dartType(bound.type)} ${bound.dartName} = _qSome<${_dartType(bound.type)}>($temp);');
          _iterationStatements(node, node.body);
          _depth--;
          line('}');
          _endLoop(node.elseBody);
          break;
        }
        if (node.pattern != null) {
          line('while (true) {');
          _depth++;
          _openPattern('if', node.condition, node.pattern!);
          _depth++;
          _iterationStatements(node, node.body);
          _depth--;
          line('} else {');
          line('  break;');
          line('}');
          _depth--;
          line('}');
          _endLoop(node.elseBody);
          break;
        }
        line('while (${expression(node.condition, opaqueBool: true)}) {');
        _depth++;
        _iterationStatements(node, node.body);
        _depth--;
        line('}');
        _endLoop(node.elseBody);
      case GuardedStatement():
        _emitGuarded(node);
      case ParallelAssignment():
        if (node.values.length == 1) {
          final temp = '_qt${_temps++}';
          final value = expression(node.values.single);
          final type = model.types[node.values.single] ?? '';
          final record = type.startsWith('(') &&
              type.endsWith(')') &&
              functionTypeParts(type) == null;
          final read = record ? value : '$value.${_deconstructName(type)}()';
          line('final $temp = $read;');
          for (var i = 0; i < node.targets.length; i++) {
            _writeTarget(node.targets[i], '$temp.\$${i + 1}');
          }
          break;
        }
        final temps = <String>[];
        for (final value in node.values) {
          final temp = '_qt${_temps++}';
          temps.add(temp);
          line('final $temp = ${expression(value)};');
        }
        for (var i = 0; i < node.targets.length; i++) {
          _writeTarget(node.targets[i], temps[i]);
        }
      case BreakStatement():
        if (node.value != null) {
          line('return ${expression(node.value!)};');
          break;
        }
        _markBreak(node.label);
        line(node.label == null ? 'break;' : 'break ${node.label};');
      case ContinueStatement():
        line(node.label == null ? 'continue;' : 'continue ${node.label};');
      case LabelStatement():
        if (node.statement is ForStatement ||
            node.statement is WhileStatement ||
            node.statement is RepeatStatement ||
            node.statement is CForStatement) {
          _pendingLabel = node.name;
          statement(node.statement);
        } else {
          line('${node.name}:');
          statement(node.statement);
        }
      case MatchStatement():
        final savedMatched = _matched;
        final rawMatched = model.types[node.value];
        _matched = rawMatched == null ? null : _resolveType(rawMatched);
        if (_matched != null && _matched!.contains(' | ')) _dartType(_matched!);
        line('switch (${expression(node.value)}) {');
        _depth++;
        for (final arm in node.arms) {
          if (arm.label != null) {
            line('${arm.label}:');
          }
          final guard =
              arm.guard == null ? '' : ' when ${expression(arm.guard!)}';
          line('case ${_pattern(arm.pattern)}$guard:');
          _depth++;
          final symbol =
              node.value is Identifier ? model.references[node.value] : null;
          final alreadyPromoted =
              symbol != null && _unionCaseBindings.contains(symbol);
          if (_matched != null &&
              _matched!.contains(' | ') &&
              arm.pattern is TypedPattern &&
              (arm.pattern as TypedPattern).name == null) {
            if (symbol != null) _unionCaseBindings.add(symbol);
          }
          statements(arm.body);
          if (symbol != null && !alreadyPromoted) {
            _unionCaseBindings.remove(symbol);
          }
          _depth--;
        }
        _matched = savedMatched;
        final warnedNonExhaustive = model.warnings.any((warning) =>
            warning.code == 'W001' && identical(warning.span, node.span));
        if (warnedNonExhaustive) {
          line('default:');
          line('  break;');
        } else if (rawMatched != null &&
            model.literalUnions
                .containsKey(nonNullableType(stripReadonlyType(rawMatched))) &&
            node.arms.every((a) =>
                a.guard != null ||
                (a.pattern is! WildcardPattern &&
                    a.pattern is! BindingPattern))) {
          line('default:');
          line('  throw StateError(\'Unreachable literal union value\');');
        }
        _depth--;
        line('}');
      case DestructureStatement():
        final temp = '_qt${_temps++}';
        line('final $temp = ${expression(node.value)};');
        _destructure(node.pattern, temp, 1);
      case GuardStatement():
        line('if (${_negatedCondition(node.condition)}) {');
        _depth++;
        statements(node.elseBody);
        _depth--;
        line('}');
      case IfLetStatement():
        final bound = model.declarations[node]!;
        final temp = '_qn${_temps++}';
        line('final $temp = ${expression(node.value)};');
        line('if ($temp != null) {');
        _depth++;
        line('final ${_dartType(bound.type)} ${bound.dartName} = $temp;');
        statements(node.thenBody);
        _depth--;
        if (node.elseBody.isNotEmpty) {
          line('} else {');
          _depth++;
          statements(node.elseBody);
          _depth--;
        }
        line('}');
      case DeferStatement():
        break;
      case IfCaseStatement():
        final scrutinee = expression(node.scrutinee);
        final symbol = node.scrutinee is Identifier
            ? model.references[node.scrutinee]
            : null;
        final storedUnion = symbol != null ? _resolveType(symbol.type) : null;
        final rawMatched = model.types[node.scrutinee];
        final matched = (storedUnion != null &&
                storedUnion.contains(' | ') &&
                functionTypeParts(storedUnion) == null)
            ? storedUnion
            : (rawMatched == null ? null : _resolveType(rawMatched));
        final savedMatched = _matched;
        if (matched != null && matched.contains(' | ')) _matched = matched;
        final typed =
            node.pattern is TypedPattern ? node.pattern as TypedPattern : null;
        final typeBindingRef = node.pattern is BindingPattern
            ? model.references[node.pattern]
            : null;
        final isBareTypeBinding = typeBindingRef != null &&
            typeBindingRef.classCase == null &&
            (typeBindingRef.classDeclaration != null ||
                typeBindingRef.nativeClass != null ||
                typeBindingRef.external);
        final guardSuffix =
            node.guard == null ? '' : ' when ${expression(node.guard!)}';
        if (node.guard == null &&
            typed != null &&
            typed.name == null &&
            (_matched == null || !_matched!.contains(' | '))) {
          line('if ($scrutinee is ${_dartType(typed.type)}) {');
        } else if (node.guard == null &&
            isBareTypeBinding &&
            (_matched == null || !_matched!.contains(' | '))) {
          line('if ($scrutinee is ${_dartType(typeBindingRef.dartName)}) {');
        } else {
          line('if ($scrutinee case ${_pattern(node.pattern)}$guardSuffix) {');
        }
        _matched = savedMatched;
        final alreadyPromoted =
            symbol != null && _unionCaseBindings.contains(symbol);
        if (matched != null &&
            matched.contains(' | ') &&
            ((typed != null && typed.name == null) || isBareTypeBinding)) {
          if (symbol != null) _unionCaseBindings.add(symbol);
        }
        _depth++;
        statements(node.body);
        _depth--;
        if (symbol != null && !alreadyPromoted) {
          _unionCaseBindings.remove(symbol);
        }
        if (node.elseBody.isNotEmpty) {
          line('} else {');
          _depth++;
          statements(node.elseBody);
          _depth--;
        }
        line('}');
      case WhenStatement():
        if (model.skipped.contains(node)) break;
        statements(node.body);
      case UsingStatement():
        final resource = model.declarations[node]!;
        if (model.contextManagerUsing.contains(node)) {
          final it = '_qcm${_temps++}';
          line('{');
          _depth++;
          line('final $it = (${expression(node.value)}).iterator;');
          line(
              'if (!$it.moveNext()) throw StateError(\'@contextmanager did not yield a value\');');
          line(
              'final ${_dartType(resource.type)} ${resource.dartName} = $it.current;');
          line('try {');
          _depth++;
          statements(node.body);
          _depth--;
          line('} finally { while ($it.moveNext()) {} }');
          _depth--;
          line('}');
          break;
        }
        final cleanup = model.usingCleanup[node];
        final method = cleanup?.method ?? 'dispose';
        final awaitCleanup = cleanup?.awaitCleanup ?? node.async;
        line('{');
        _depth++;
        line('final ${resource.dartName} = ${expression(node.value)};');
        line('try {');
        _depth++;
        statements(node.body);
        _depth--;
        line(awaitCleanup
            ? '} finally { await ${resource.dartName}.$method(); }'
            : '} finally { ${resource.dartName}.$method(); }');
        _depth--;
        line('}');
      case LockStatement():
        final mutex = '_qm${_temps++}';
        line('{');
        _depth++;
        line('final $mutex = ${expression(node.mutex)};');
        line('await $mutex.acquire();');
        line('try {');
        _depth++;
        statements(node.body);
        _depth--;
        line('} finally { $mutex.release(); }');
        _depth--;
        line('}');
      case IndexAssignment():
        _emitIndexAssignment(node);
      case MemberAssignment():
        if (_skipMemberAssignments.contains(node)) break;
        final dart = model.references[node]?.dartName ?? node.name;
        if (node.operator == '**=') {
          final recv = '_qo${_temps++}';
          final targetType = model.references[node]?.type;
          line('{');
          _depth++;
          line('final $recv = ${expression(node.object)};');
          line(
              '$recv.$dart = ${_emitPowExpr('$recv.$dart', expression(node.value), targetType, model.types[node.value], targetType)};');
          _depth--;
          line('}');
        } else {
          line(
              '${expression(node.object)}.$dart ${node.operator} ${expression(node.value)};');
        }
      case PartDirective():
      case SectionDeclaration():
        break;
      case FunctionDeclaration():
        emitFunction(node);
      case RequireStatement():
        final failure = switch (node.kind) {
          'assert' => null,
          'check' => 'StateError',
          _ => 'ArgumentError',
        };
        final message = node.message == null
            ? "'${_quote(node.source ?? '${node.kind} failed')}'"
            : expression(node.message!);
        if (node.kind == 'assert') {
          line(node.message == null
              ? 'assert(${expression(node.condition)});'
              : 'assert(${expression(node.condition)}, $message);');
        } else {
          line(
              'if (!(${expression(node.condition)})) throw $failure($message);');
        }
      case RaiseStatement():
        final symbol = model.references[node];
        final payload = symbol?.type ?? '() -> void';
        final dartType = _dartType(payload);
        final field = symbol?.dartName ?? node.name;
        final args = node.arguments
            .map((argument) => expression(argument.value))
            .join(', ');
        line('for (final _qHandler in List<$dartType>.of($field.handlers)) {');
        line('  _qHandler($args);');
        line('}');
      case TaskGroupStatement():
        _useTask = true;
        final arms = node.children.map(_taskStep).toList();
        line(
            'await _qTaskGroup(<Future<Object?> Function(_QudsCancel)>[${arms.join(', ')}]);');
      case AnnotationDeclaration():
      case ConfigDeclaration():
        break;
      case AliasDeclaration():
      case UnitDeclaration():
      case BijectionDeclaration():
      case FlagsDeclaration():
      case LiteralUnionDeclaration():
      case ClassDeclaration():
      case ExtensionDeclaration():
      case ImportDeclaration():
        break;
    }
  }

  String _constructed(CallExpression node, String ctor) {
    final type = model.types[node];
    if (type != null && type.startsWith('$ctor<') && type.endsWith('>')) {
      return _dartType(type);
    }
    return ctor;
  }

  String _awaitedType(String type) =>
      type.startsWith('Future<') && type.endsWith('>')
          ? type.substring(7, type.length - 1)
          : type;

  String _awaitAll(AwaitAllExpression node) {
    _useAwaitAll = true;
    final calls = node.arms.map(_cancelThunk).join(', ');
    final fields = [
      for (var i = 0; i < node.arms.length; i++)
        '_values[$i] as ${_dartType(_awaitedType(model.types[node.arms[i]] ?? 'Object'))}'
    ].join(', ');
    final record = node.arms.length == 1 ? '($fields,)' : '($fields)';
    return '(await (() async { final _values = await _qAwaitAll(<Future<Object?> Function(_QudsCancel)>[$calls]); return $record; })())';
  }

  String _awaitRace(AwaitRaceExpression node) {
    final resultType = _dartType(model.types[node] ?? 'Object?');
    final arms = [
      for (final arm in node.arms)
        'Future<$resultType>.sync(() => ${expression(arm)})',
    ].join(', ');
    return '(await Future.any<$resultType>(<Future<$resultType>>[$arms]))';
  }

  String _awaitSettled(AwaitSettledExpression node) {
    _useResult = true;
    final armTypes = [
      for (final arm in node.arms)
        _dartType(_awaitedType(model.types[arm] ?? 'Object?'))
    ];
    final futures = [
      for (var i = 0; i < node.arms.length; i++)
        '(() async { try { return Ok<${armTypes[i]}, Object>(await ${expression(node.arms[i])}); } catch (_qe) { return Error<${armTypes[i]}, Object>(_qe); } })()',
    ].join(', ');
    final fields = [
      for (var i = 0; i < node.arms.length; i++)
        '_values[$i] as Result<${armTypes[i]}, Object>'
    ].join(', ');
    final record = node.arms.length == 1 ? '($fields,)' : '($fields)';
    return '(await (() async { final _values = await Future.wait<Object?>(<Future<Object?>>[$futures]); return $record; })())';
  }

  /// A child that throws before returning is cancelled, and later children are
  /// not entered. An async child still starts immediately.
  String _taskStep(Node node) {
    if (node is! TaskGroupStatement) return _cancelThunk(node as Expression);
    final inner = node.children.map(_taskStep).join(', ');
    return '(_QudsCancel token) { if (token.cancelled) return Future<Object?>.value(null); return _qTaskGroup(<Future<Object?> Function(_QudsCancel)>[$inner], token); }';
  }

  String _cancelThunk(Expression spawn) {
    final value = expression(spawn);
    final type = model.types[spawn];
    final call = type == 'void' || type == 'Future<void>'
        ? '(() { $value; return null; })()'
        : value;
    return '(_QudsCancel token) { try { return Future<Object?>.value($call); } catch (error) { token.cancelled = true; return Future<Object?>.error(error); } }';
  }

  String _awaitIsolate(AwaitIsolateExpression node) {
    _useIsolate = true;
    final call = node.call;
    if (call is! CallExpression) {
      return '(await Isolate.run(() => ${expression(call)}))';
    }
    final retType = model.types[node] ?? 'dynamic';
    final dartRet = retType == 'void' ? 'void' : _dartType(retType);
    final fnName = '_qIso${_isolateCount++}';
    final typeParams =
        _openGenerics.isEmpty ? '' : '<${_openGenerics.join(', ')}>';
    final params = <String>[];
    final argExprs = <String>[];
    final overrides = <Expression, String>{};
    var argIdx = 0;
    for (final arg in call.arguments) {
      final rawExpr = arg.value;
      if (rawExpr is Identifier && rawExpr.name == 'missing') continue;
      final targetExpr = rawExpr is SpreadElement ? rawExpr.operand : rawExpr;
      final pName = '_qia${argIdx++}';
      final String argType;
      if (model.wrapAs[targetExpr] case final wrapped?) {
        argType = wrapped;
      } else if (model.implicitConversions[targetExpr]?.resultType
          case final conv?) {
        argType = conv;
      } else {
        argType = model.types[targetExpr] ?? 'Object?';
      }
      final dartArgType = argType == 'Never' ? 'Object?' : _dartType(argType);
      params.add('$dartArgType $pName');
      argExprs.add(expression(targetExpr));
      overrides[targetExpr] = pName;
    }
    final savedOverrides = Map<Expression, String>.from(_isolateArgOverrides);
    _isolateArgOverrides.addAll(overrides);
    final String bodyCall;
    try {
      bodyCall = expression(call);
    } finally {
      _isolateArgOverrides
        ..clear()
        ..addAll(savedOverrides);
    }
    _isolateDecls.add(
      'Future<$dartRet> $fnName$typeParams(${params.join(', ')}) => '
      'Isolate.run(() => $bodyCall);',
    );
    return '(await $fnName$typeParams(${argExprs.join(', ')}))';
  }

  String _symbol(String text) {
    if (RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(text)) return '#$text';
    return 'Symbol(${quote(text)})';
  }

  String _iterated(ForStatement node) {
    if (node.iterable is RangeExpression) {
      return _range(node.iterable as RangeExpression, step: node.step);
    }
    if (node.step != null && node.iterable is CallExpression) {
      final call = node.iterable as CallExpression;
      final symbol = model.references[call.callee];
      if (symbol != null &&
          symbol.name == 'range' &&
          symbol.function == null &&
          !symbol.external) {
        return _rangeCall(call, node.step!);
      }
    }
    return expression(node.iterable);
  }

  String _range(RangeExpression node, {Expression? step}) {
    final integer = model.types[node] == 'Range<int>';
    if (integer) {
      _useRange = true;
    } else {
      _useNumRange = true;
    }
    final name = integer ? '_qRange' : '_qNumRange';
    final start = expression(node.start);
    final end = expression(node.end);
    if (step == null) return '$name($start, $end, ${node.inclusive})';
    return '$name($start, $end, ${node.inclusive}, ${expression(step)})';
  }

  String _rangeCall(CallExpression node, Expression step) {
    final integer = model.types[node] == 'Range<int>';
    if (integer) {
      _useRange = true;
    } else {
      _useNumRange = true;
    }
    final helper = integer ? '_qRange' : '_qNumRange';
    if (node.arguments.length == 1) {
      return '$helper(0, ${expression(node.arguments.single.value)}, true, ${expression(step)})';
    }
    final start = expression(node.arguments[0].value);
    final end = expression(node.arguments[1].value);
    return '$helper($start, $end, true, ${expression(step)})';
  }

  String _pattern(Pattern pattern) {
    final matched = _matched;
    return switch (pattern) {
      WildcardPattern() => '_',
      TypedPattern() => matched != null && matched.contains(' | ')
          ? _unionPattern(matched, pattern)
          : pattern.name == null
              ? '${_dartType(pattern.type)} _'
              : '${_dartType(pattern.type)} ${model.declarations[pattern]!.dartName}',
      BindingPattern() => _bindingPattern(pattern),
      LiteralPattern() => expression(pattern.literal),
      ListPattern() => '[${pattern.elements.map(_pattern).join(', ')}]',
      MapPattern() => '{${[
          for (var i = 0; i < pattern.keys.length; i++)
            '${expression(pattern.keys[i])}: ${_pattern(pattern.values[i])}'
        ].join(', ')}}',
      RestPattern() => pattern.name == null
          ? '...'
          : '...final ${model.declarations[pattern]!.dartName}',
      OrPattern() =>
        '(${_pattern(pattern.left)} || ${_pattern(pattern.right)})',
      AndPattern() =>
        '(${_pattern(pattern.left)} && ${_pattern(pattern.right)})',
      RelationalPattern() => '${pattern.operator} ${expression(pattern.value)}',
      CastPattern() =>
        '${_pattern(pattern.inner)} as ${_dartType(pattern.type)}',
      NullCheckPattern() => '${_pattern(pattern.inner)}?',
      NullAssertPattern() => '${_pattern(pattern.inner)}!',
      ConstructorPattern() => pattern.typeName.isEmpty
          ? () {
              final items = [
                for (var i = 0; i < pattern.fields.length; i++)
                  i < pattern.names.length && pattern.names[i] != null
                      ? '${pattern.names[i]}: ${_pattern(pattern.fields[i])}'
                      : _pattern(pattern.fields[i])
              ];
              final trailing = items.length == 1 &&
                      (pattern.names.isEmpty || pattern.names[0] == null)
                  ? ','
                  : '';
              return '(${items.join(', ')}$trailing)';
            }()
          : '${_dartType(pattern.typeName)}(${[
              for (var i = 0; i < pattern.fields.length; i++)
                pattern.names[i] == null
                    ? _resultField(pattern, i)
                    : '${pattern.names[i]}: ${_pattern(pattern.fields[i])}'
            ].join(', ')})',
    };
  }

  String _resultField(ConstructorPattern pattern, int index) {
    final inner = _pattern(pattern.fields[index]);
    if (pattern.typeName == 'Ok' || pattern.typeName == 'Error') {
      _useResult = true;
      final field = pattern.typeName == 'Ok' ? 'value' : 'error';
      return '$field: $inner';
    }
    final sym = model.references[pattern];
    final fields = sym?.classCase?.fields ?? sym?.classDeclaration?.fields;
    if (fields != null && index < fields.length) {
      return '${fields[index].name}: $inner';
    }
    return inner;
  }

  void _openPattern(String keyword, Expression scrutinee, Pattern pattern) {
    final text = expression(scrutinee);
    final rawMatched = model.types[scrutinee];
    final matched = rawMatched == null ? null : _resolveType(rawMatched);
    final saved = _matched;
    if (matched != null && matched.contains(' | ')) _matched = matched;
    final typed = pattern is TypedPattern ? pattern : null;
    if (typed != null &&
        typed.name == null &&
        (_matched == null || !_matched!.contains(' | '))) {
      line('$keyword ($text is ${_dartType(typed.type)}) {');
    } else {
      line('$keyword ($text case ${_pattern(pattern)}) {');
    }
    _matched = saved;
  }

  String _bindingPattern(BindingPattern pattern) {
    final symbol = model.references[pattern];
    if (symbol != null &&
        (symbol.name == 'Ok' || symbol.name == 'Error') &&
        symbol.classCase == null) {
      _useResult = true;
      final field = symbol.name == 'Ok' ? 'value' : 'error';
      return '${symbol.name}($field: _)';
    }
    if (symbol?.classCase != null) {
      final owner = symbol!.classDeclaration!.name;
      if (model.enumNames.contains(owner)) return symbol.dartName;
      final fields = symbol.classCase!.fields;
      if (fields.isEmpty) return '${symbol.dartName}()';
      return '${symbol.dartName}(${fields.map((field) => '${field.name}: _').join(', ')})';
    }
    if (symbol != null &&
        symbol.classCase == null &&
        (symbol.classDeclaration != null ||
            symbol.nativeClass != null ||
            symbol.external)) {
      if (_matched != null && _matched!.contains(' | ')) {
        final cls =
            '${_dartType(_matched!)}_${_alt(_dartType(symbol.dartName))}';
        return '$cls()';
      }
      return '${_dartType(symbol.dartName)} _';
    }
    return 'final ${model.declarations[pattern]!.dartName}';
  }

  void _writeTarget(Pattern pattern, String source) {
    final String? name = switch (pattern) {
      BindingPattern(:final name) => name,
      RestPattern(:final name) => name,
      _ => null,
    };
    if (name == null) return;
    final declared = model.declarations[pattern];
    if (declared == null) return;
    if (model.rebinding.contains(pattern)) {
      line('${_cell(declared)} = $source;');
      return;
    }
    final prefix = declared.mutable ? '' : 'final ';
    line('$prefix${_dartType(declared.type)} ${declared.dartName} = $source;');
  }

  void _assignList(ListPattern pattern, String source) {
    final elements = pattern.elements;
    var restAt = -1;
    for (var i = 0; i < elements.length; i++) {
      if (elements[i] is RestPattern) restAt = i;
    }
    final prefix = restAt < 0 ? elements.length : restAt;
    final suffix = restAt < 0 ? 0 : elements.length - restAt - 1;
    if (restAt < 0) {
      line(
          'if ($source.length != ${elements.length}) throw StateError(\'Pattern did not match\');');
    } else {
      line(
          'if ($source.length < ${prefix + suffix}) throw StateError(\'Pattern did not match\');');
    }
    for (var i = 0; i < prefix; i++) {
      _destructure(elements[i], '$source[$i]', 1);
    }
    if (restAt < 0) return;
    final end = suffix == 0 ? '$source.length' : '$source.length - $suffix';
    _destructure(elements[restAt], '$source.sublist($prefix, $end)', 1);
    for (var j = 0; j < suffix; j++) {
      _destructure(elements[restAt + 1 + j],
          '$source[($source.length - $suffix) + $j]', 1);
    }
  }

  void _destructure(Pattern pattern, String source, int position) {
    switch (pattern) {
      case WildcardPattern():
      case TypedPattern():
        if (pattern is TypedPattern &&
            pattern.name != null &&
            model.declarations[pattern] != null) {
          final declared = model.declarations[pattern]!;
          final prefix = declared.mutable ? '' : 'final ';
          line(
              '$prefix${_dartType(declared.type)} ${declared.dartName} = $source;');
        }
        return;
      case BindingPattern():
        final declared = model.declarations[pattern];
        if (declared != null) {
          if (model.rebinding.contains(pattern)) {
            line('${_cell(declared)} = $source;');
          } else {
            final prefix = declared.mutable ? '' : 'final ';
            line(
                '$prefix${_dartType(declared.type)} ${declared.dartName} = $source;');
          }
        }
      case ListPattern():
        _assignList(pattern, source);
      case MapPattern():
        for (var i = 0; i < pattern.values.length; i++) {
          _destructure(pattern.values[i],
              '$source[${expression(pattern.keys[i])}]', position);
        }
      case RestPattern():
        _writeTarget(pattern, source);
      case OrPattern():
      case AndPattern():
        _destructure(
            pattern is OrPattern ? pattern.left : (pattern as AndPattern).left,
            source,
            position);
      case RelationalPattern():
      case CastPattern():
        if (pattern is CastPattern) {
          _destructure(pattern.inner, source, position);
        }
      case NullCheckPattern():
        _destructure(pattern.inner, source, position);
      case NullAssertPattern():
        _destructure(pattern.inner, source, position);
      case ConstructorPattern():
        var pos = 0;
        for (var i = 0; i < pattern.fields.length; i++) {
          final field = pattern.names[i];
          final child = field == null ? '$source.\$${++pos}' : '$source.$field';
          _destructure(pattern.fields[i], child, position);
        }
      case LiteralPattern():
        return;
    }
  }

  String quote(String value) => quoteDartString(value);
}
