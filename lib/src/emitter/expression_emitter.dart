part of '../emitter.dart';

mixin _ExpressionEmitter on _DartEmitterBase {
  String expression(Expression node,
      {bool constantContext = false, bool opaqueBool = false}) {
    if (_callReceiverNames[node] case final receiver?) return receiver;
    if (_isolateArgOverrides[node] case final isoArg?) return isoArg;
    if (identical(node, _replace) && _replaceWith != null) {
      final replacement = _replaceWith!;
      _replace = null;
      _replaceWith = null;
      return expression(replacement,
          constantContext: constantContext, opaqueBool: opaqueBool);
    }
    final conversion = model.implicitConversions[node];
    if (conversion != null && _emittingConversions.add(node)) {
      if (constantContext) {
        throw CompilerException(
            'E401', 'Custom conversion in const context', node.span);
      }
      try {
        return '${_conversionTarget(conversion)}(${expression(node, opaqueBool: opaqueBool)})';
      } finally {
        _emittingConversions.remove(node);
      }
    }
    if (model.qudsValueLowerings.containsKey(node) &&
        _emittingValueLowering.add(node)) {
      try {
        return _finishValue(node, _emitQudsValueLowering(node));
      } finally {
        _emittingValueLowering.remove(node);
      }
    }
    final functionArguments = model.contextualFunctionArguments[node];
    if (functionArguments != null && _emittingContextualFunction.add(node)) {
      try {
        return _instantiateNativeValue(node, functionArguments);
      } finally {
        _emittingContextualFunction.remove(node);
      }
    }
    // Folding only logical const operators avoids Dart's dead_code warning
    // while leaving other const operations for Dart to evaluate again.
    if (constantContext &&
        node is BinaryExpression &&
        (node.operator == 'and' || node.operator == 'or')) {
      final value = model.constants[node];
      if (value is! ConstBool) {
        throw StateError('Logical const was not evaluated');
      }
      return value.dartSource;
    }
    // A const or literal bool is reachable to Dart's analyzer when it is
    // hidden behind an identity call. The operand is still read once.
    if (model.reboxAs.remove(node) case final union?) {
      try {
        return _unionFrom(union, '(${expression(node)}).value');
      } finally {
        model.reboxAs[node] = union;
      }
    }
    if (model.wrapAs[node] case final union?) {
      // A second emit, used by quds test, must see the same wrap. Remove it
      // only while the inner expression is rendered so this does not recurse.
      model.wrapAs.remove(node);
      try {
        final innerType = model.types[node]!;
        final inner = expression(node,
            constantContext: constantContext, opaqueBool: opaqueBool);
        final prefix = model.unionWrapPrefixes[node];
        if (prefix == null && !constantContext) return _unionFrom(union, inner);
        if (prefix == null) _unions.add(union);
        final owner = prefix ?? '';
        return '$owner${_unionClass(union)}_${_alt(innerType)}($inner)';
      } finally {
        model.wrapAs[node] = union;
      }
    }
    if (opaqueBool && !constantContext && _opaqueBoolLeaf(node)) {
      _useBoolHelper = true;
      return '_qBool(${expression(node, constantContext: constantContext)})';
    }
    if (!constantContext && node is CallExpression) {
      final declaration = model.references[node.callee]?.classDeclaration;
      if (declaration != null &&
          declaration.typeParameters.isNotEmpty &&
          supportsReadonlyClass(model, declaration) &&
          _registeringReadonly.add(node)) {
        try {
          final value = expression(node,
              constantContext: constantContext, opaqueBool: opaqueBool);
          final type = model.types[node]!;
          return '$_readonlyRuntime.registerGuards<${_dartType(type)}>($value, [${_guardDescriptor(type, includeKnown: false)}])';
        } finally {
          _registeringReadonly.remove(node);
        }
      }
    }
    final typedReadonly = model.types[node];
    if (!constantContext &&
        typedReadonly != null &&
        _readonlyBoundary(typedReadonly) != null &&
        _typedReadonlyEmitting.add(node)) {
      try {
        final value = expression(node,
            constantContext: constantContext, opaqueBool: opaqueBool);
        return _readonlyGuard(typedReadonly, value);
      } finally {
        _typedReadonlyEmitting.remove(node);
      }
    }
    final logic = node is BinaryExpression &&
        (node.operator == 'and' || node.operator == 'or');
    final childOpaque = !constantContext && (opaqueBool || logic);
    return _finishValue(
        node,
        switch (node) {
          Literal() => node.value is String
              ? quote(node.value as String)
              : '${node.value}',
          DurationLiteral() => _emitDurationOrUnit(node),
          UnitLiteral() => _emitUnitLiteral(node),
          RadixLiteral() => _emitRadixLiteral(node),
          DecimalLiteral() => _emitDecimalLiteral(node),
          RegexLiteral() => _emitRegexLiteral(node),
          Identifier() => _identifier(node),
          UnaryExpression() => _unary(node,
              constantContext: constantContext, childOpaque: childOpaque),
          BinaryExpression() => _binary(node,
              constantContext: constantContext, childOpaque: childOpaque),
          ChainComparison() => _chain(node),
          SliceExpression() => _slice(node),
          MultiIndexExpression() => _multiIndex(node),
          TypeTestExpression() => _unionTypeTest(node, constantContext),
          ListExpression() => _list(node),
          CallExpression() => call(node, constantContext: constantContext),
          InterpolatedString() =>
            '[${node.parts.map((part) => expression(part, constantContext: constantContext)).join(', ')}].join()',
          ShownExpression() =>
            "('${_quote(node.text)}=' + (${expression(node.value, constantContext: constantContext)}).toString())",
          FormatSpecExpression() =>
            _formatSpec(node, constantContext: constantContext),
          Lambda() => _lambda(node),
          MemberAccess() => _member(node, constantContext: constantContext),
          IndexExpression() => _index(node, constantContext: constantContext),
          MapExpression() => _map(node),
          SetExpression() => _set(node),
          RecordExpression() => _recordLiteral(node),
          RangeExpression() => _range(node),
          AwaitExpression() =>
            '(await ${expression(node.operand, constantContext: constantContext)})',
          PropagateExpression() => _propagate(node),
          DoExpression() => _do(node),
          CaptureExpression() => _capture(node),
          ConversionExpression() => _convert(node),
          WithExpression() => _with(node),
          NullSafePipeExpression() =>
            _nullSafePipe(node, constantContext: constantContext),
          DotShorthand() => _dot(node),
          AssignExpression() => node.operator == '**='
              ? '(${_cell(model.references[node]!)} = ${_emitPowExpr(_cell(model.references[node]!), expression(node.value, constantContext: constantContext), model.references[node]!.type, model.types[node.value], model.references[node]!.type)})'
              : '${_cell(model.references[node]!)} ${node.operator} ${expression(node.value, constantContext: constantContext)}',
          ThisExpression() => _defaultReceiver ?? 'this',
          SpreadElement() =>
            '${node.nullAware ? '...?' : '...'}${expression(node.operand, constantContext: constantContext)}',
          IfExpression() => _if(node),
          MatchExpression() => _match(node),
          TryExpression() =>
            '(() { try { return ${expression(node.operand)}; } catch (error) { return ${expression(node.fallback)}; } })()',
          LoopExpression() => _loopValue(node),
          WhereExpression() => _where(node),
          MapComprehension() => _mapEntry(node, node, 'Object', 'Object'),
          NullAwareElement() => '?(${expression(node.value)})',
          CollectionIf() => _piece(node, 'Object', false),
          CollectionFor() => _piece(node, 'Object', false),
          WalrusExpression() => _walrus(node, constantContext: constantContext),
          GeneratorExpression() => _generatorExpr(node),
          TypeApplication() => _functionInstantiation(node),
          AwaitAllExpression() => _awaitAll(node),
          AwaitRaceExpression() => _awaitRace(node),
          AwaitSettledExpression() => _awaitSettled(node),
          AwaitIsolateExpression() => _awaitIsolate(node),
          SymbolExpression() => _symbol(node.text),
          NameofExpression() => "'${_quote(node.text)}'",
          RetryExpression() => _retry(node),
          TimeoutExpression() => _timeout(node),
        });
  }

  String _recordLiteral(RecordExpression node) {
    if (node.fields.isEmpty) return '()';
    var hasNamed = false;
    final parts = <String>[];
    for (var i = 0; i < node.fields.length; i++) {
      final fieldName = i < node.names.length ? node.names[i] : null;
      if (fieldName != null) {
        hasNamed = true;
        parts.add('$fieldName: ${expression(node.fields[i])}');
      } else {
        parts.add(expression(node.fields[i]));
      }
    }
    if (parts.length == 1 && !hasNamed) {
      return '(${parts.single},)';
    }
    return '(${parts.join(', ')})';
  }

  bool _opaqueBoolLeaf(Expression node) {
    if (node is Literal) return node.value is bool;
    if (node is Identifier) {
      final symbol = model.references[node];
      return symbol != null && symbol.type == 'bool' && symbol.function == null;
    }
    return false;
  }

  String _bareType(String? type) {
    if (type == null) return '';
    var value = type.startsWith('readonly ') ? type.substring(9) : type;
    if (value.endsWith('?')) value = value.substring(0, value.length - 1);
    return value;
  }

  String _emitUnaryList(
    String op,
    String sourceExpr,
    UnaryListPlan plan,
    int level,
  ) {
    final elemType = plan.levelElementTypes[level];
    final dartElem = _dartType(elemType);
    final varName = '_qu${_temps++}';
    final String body;
    if (level + 1 < plan.levelElementTypes.length) {
      body = _emitUnaryList(op, varName, plan, level + 1);
    } else if (elemType == 'Never') {
      body = varName;
    } else if (plan.leafDynamic) {
      _useUnaryApply = true;
      body = "_qUnary('$op', $varName)";
    } else if (plan.leafOperator != null) {
      final sym = model.declarations[plan.leafOperator];
      if (sym != null && sym.dartName != plan.leafOperator!.name) {
        body = '($varName).${sym.dartName}()';
      } else if (op == '+') {
        body = varName;
      } else {
        body = '($op($varName))';
      }
    } else if (op == '+') {
      body = varName;
    } else {
      body = '($op($varName))';
    }
    return '<$dartElem>[for (final $varName in ($sourceExpr)) $body]';
  }

  String _unary(UnaryExpression node,
      {required bool constantContext, required bool childOpaque}) {
    if (constantContext && model.constants[node] is ConstList) {
      return model.constants[node]!.dartSource;
    }
    final listPlan = model.unaryListPlans[node];
    if (listPlan != null) {
      final operandCode =
          expression(node.operand, constantContext: constantContext);
      return _emitUnaryList(node.operator, operandCode, listPlan, 0);
    }
    final customOp = model.operatorCalls[node];
    final customSym = customOp == null ? null : model.declarations[customOp];
    if (customOp != null &&
        customSym != null &&
        customSym.dartName != customOp.name) {
      return '(${expression(node.operand, constantContext: constantContext)}).${customSym.dartName}()';
    }
    if (!constantContext &&
        model.types[node.operand] == 'dynamic' &&
        (node.operator == '-' ||
            node.operator == '+' ||
            node.operator == '~')) {
      _useUnaryApply = true;
      return "_qUnary('${node.operator}', ${expression(node.operand, constantContext: false)})";
    }
    // Dart has no prefix +. Quds unary + is numeric identity.
    return switch (node.operator) {
      'not' =>
        '(!${expression(node.operand, constantContext: constantContext, opaqueBool: childOpaque)})',
      '+' => expression(node.operand, constantContext: constantContext),
      '!' => '(${expression(node.operand, constantContext: constantContext)}!)',
      '-'
          when node.operand is DurationLiteral &&
              !model.resolvedUnitLiterals.containsKey(node.operand) =>
        formatDartDuration(-(node.operand as DurationLiteral).microseconds),
      _ =>
        '(${node.operator}${expression(node.operand, constantContext: constantContext)})',
    };
  }

  String _binary(BinaryExpression node,
      {required bool constantContext, required bool childOpaque}) {
    final maskOp = model.broadcastMaskOps[node];
    if (maskOp != null) {
      final l = expression(node.left, constantContext: constantContext);
      final r = expression(node.right, constantContext: constantContext);
      final lv = '_qml${_temps++}';
      final rv = '_qmr${_temps++}';
      if (maskOp.depth == 1) {
        final ev = '_qme${_temps++}';
        return '(() { final $lv = $l; final $rv = $r; return <bool>[for (final $ev in $lv) $ev ${maskOp.op} $rv]; })()';
      }
      final rowv = '_qmrow${_temps++}';
      final ev = '_qme${_temps++}';
      return '(() { final $lv = $l; final $rv = $r; return <List<bool>>[for (final $rowv in $lv) <bool>[for (final $ev in $rowv) $ev ${maskOp.op} $rv]]; })()';
    }
    final flagIn = model.flagMembershipOps[node];
    if (flagIn != null) {
      final l = expression(node.left, constantContext: constantContext);
      final r = expression(node.right, constantContext: constantContext);
      return flagIn ? '(($r).contains($l))' : '(!($r).contains($l))';
    }
    final compound = model.unitCompoundOps[node];
    if (compound != null) {
      final l = expression(node.left, constantContext: constantContext);
      final r = expression(node.right, constantContext: constantContext);
      final lVal = compound.leftType == 'Duration'
          ? '(($l).inMicroseconds / 1000000.0)'
          : '(($l).value)';
      final rVal = compound.rightType == 'Duration'
          ? '(($r).inMicroseconds / 1000000.0)'
          : '(($r).value)';
      final raw = '($lVal ${compound.op} $rVal)';
      if (compound.resultType == 'Duration') {
        return 'Duration(microseconds: (($raw) * 1000000.0).round())';
      }
      if (compound.resultIsInt) {
        return '${compound.resultType}($raw)';
      }
      return '${compound.resultType}(($raw).toDouble())';
    }
    if (model.unitRatioOps.contains(node)) {
      final l = expression(node.left, constantContext: constantContext);
      final r = expression(node.right, constantContext: constantContext);
      return '(($l).value / ($r).value)';
    }
    if (model.unitScalarMulSwapped.contains(node)) {
      final l = expression(node.left, constantContext: constantContext);
      final r = expression(node.right, constantContext: constantContext);
      return '(($r) * ($l))';
    }
    final leftType = model.types[node.left];
    final rightType = model.types[node.right];
    final customOp = model.operatorCalls[node];
    final customSym = customOp == null ? null : model.declarations[customOp];
    if (customOp != null &&
        customSym != null &&
        customSym.dartName != customOp.name) {
      final leftCode = expression(node.left, constantContext: constantContext);
      final rightCode =
          expression(node.right, constantContext: constantContext);
      return '($leftCode).${customSym.dartName}($rightCode)';
    }
    if (!constantContext &&
        (node.operator == '==' || node.operator == '!=') &&
        ((leftType?.startsWith('readonly ') ?? false) ||
            (rightType?.startsWith('readonly ') ?? false))) {
      _requireReadonlyRuntime();
      final code =
          '$_readonlyRuntime.readonlyEquals(${expression(node.left)}, ${expression(node.right)})';
      return node.operator == '!=' ? '(!$code)' : code;
    }
    if (node.operator == '+') {
      if (leftType == 'String' && rightType != 'String') {
        if (constantContext && model.constants[node] is ConstString) {
          return model.constants[node]!.dartSource;
        }
        final leftCode =
            expression(node.left, constantContext: constantContext);
        final rightCode =
            expression(node.right, constantContext: constantContext);
        return "'\${$leftCode}\${$rightCode}'";
      }
      final result = model.types[node];
      if (result != null &&
          (result.startsWith('List<') || result.startsWith('Map<'))) {
        final left = '_ql${_temps++}';
        final right = '_qr${_temps++}';
        final leftCode =
            expression(node.left, constantContext: constantContext);
        final rightCode =
            expression(node.right, constantContext: constantContext);
        final built = result.startsWith('List<')
            ? '<${_dartType(result.substring(5, result.length - 1))}>[...$left, ...$right]'
            : '<${result.substring(4, result.length - 1)}>{...$left, ...$right}';
        return '(() { final $left = $leftCode; final $right = $rightCode; return $built; })()';
      }
    }
    if (node.operator == 'in' || node.operator == 'not in') {
      final left = '_ql${_temps++}';
      final right = '_qr${_temps++}';
      final collection = _bareType(rightType);
      final test = collection.startsWith('Map<')
          ? '$right.containsKey($left)'
          : '$right.contains($left)';
      final result = node.operator == 'not in' ? '!$test' : test;
      return '(() { final $left = ${expression(node.left, constantContext: constantContext)}; final $right = ${expression(node.right, constantContext: constantContext)}; return $result; })()';
    }
    if (constantContext &&
        node.operator == '*' &&
        model.constants[node] is ConstString) {
      return model.constants[node]!.dartSource;
    }
    if (node.operator == '**') {
      final leftCode = expression(node.left, constantContext: constantContext);
      final rightCode =
          expression(node.right, constantContext: constantContext);
      return _emitPowExpr(
          leftCode, rightCode, leftType, rightType, model.types[node]);
    }
    if (node.operator == '*' && leftType == 'int' && rightType == 'String') {
      final count = '_qn${_temps++}';
      final text = '_qn${_temps++}';
      return '((int $count, String $text) => $text * $count)(${expression(node.left)}, ${expression(node.right)})';
    }
    final op = switch (node.operator) {
      'and' => '&&',
      'or' => '||',
      _ => node.operator,
    };
    final code =
        '(${expression(node.left, constantContext: constantContext, opaqueBool: childOpaque)} $op ${expression(node.right, constantContext: constantContext, opaqueBool: childOpaque)})';
    final result = model.types[node];
    if (result != null &&
        result == leftType &&
        result == rightType &&
        const {'+', '-', '*', '~/', '%'}.contains(node.operator) &&
        _openGenerics.contains(result)) {
      return '($code as $result)';
    }
    return code;
  }

  String _formatSpec(FormatSpecExpression node,
      {bool constantContext = false}) {
    _useFmt = true;
    final val = expression(node.value, constantContext: constantContext);
    final formatted = "_qFmt($val, '${_quote(node.spec)}')";
    if (node.shownText != null) {
      return "('${_quote(node.shownText!)}=' + $formatted)";
    }
    return formatted;
  }

  @override
  String _emitPowExpr(String leftCode, String rightCode, String? leftType,
      String? rightType, String? resultType) {
    if (leftType == 'BigInt') {
      return '($leftCode).pow($rightCode)';
    }
    if (resultType == 'int') {
      _usePowInt = true;
      return '_qPowInt($leftCode, $rightCode)';
    }
    if (resultType == 'double') {
      _usePowMath = true;
      return '_qmath.pow($leftCode, $rightCode).toDouble()';
    }
    _usePowNum = true;
    _usePowInt = true;
    _usePowMath = true;
    return '_qPowNum($leftCode, $rightCode)';
  }

  String _quote(String text) =>
      text.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  String _deconstructName(String type) {
    var bare = type.startsWith('readonly ') ? type.substring(9) : type;
    if (bare.endsWith('?')) bare = bare.substring(0, bare.length - 1);
    final declaration = model.classes[bare];
    final method = declaration?.methods
        .where((item) => item.name == 'deconstruct' && item.parameters.isEmpty)
        .firstOrNull;
    return model.declarations[method]?.dartName ?? 'deconstruct';
  }

  /// Every operand runs, left to right, before any comparison is combined.
  String _chain(ChainComparison node) {
    final names = <String>[];
    final bindings = <String>[];
    for (final operand in node.operands) {
      final name = '_qc${_temps++}';
      names.add(name);
      bindings.add('final $name = ${expression(operand)};');
    }
    final checks = <String>[];
    for (var i = 0; i < node.operators.length; i++) {
      final op = node.operators[i];
      final lt = model.types[node.operands[i]];
      final rt = model.types[node.operands[i + 1]];
      if (op == '==' || op == '!=') {
        if ((lt?.startsWith('readonly ') ?? false) ||
            (rt?.startsWith('readonly ') ?? false)) {
          _useReadonlyRuntime = true;
          final eq =
              '$_readonlyRuntime.readonlyEquals(${names[i]}, ${names[i + 1]})';
          checks.add(op == '!=' ? '(!$eq)' : eq);
        } else {
          checks.add('${names[i]} $op ${names[i + 1]}');
        }
      } else if (lt == 'String') {
        checks.add('${names[i]}.compareTo(${names[i + 1]}) $op 0');
      } else {
        checks.add('${names[i]} $op ${names[i + 1]}');
      }
    }
    return '(() { ${bindings.join(' ')} return ${checks.join(' && ')}; })()';
  }

  String _nullableDartType(String? qudsType) {
    final dart = _dartType(qudsType ?? 'Object?');
    if (dart == 'dynamic' || dart.endsWith('?')) return dart;
    return '$dart?';
  }

  String _slice(SliceExpression node) {
    final objType = model.types[node.object] ?? '';
    final text = _bareType(objType) == 'String';
    if (node.step != null) {
      final obj = expression(node.object);
      final s = node.start == null ? 'null' : expression(node.start!);
      final e = node.end == null ? 'null' : expression(node.end!);
      final st = expression(node.step!);
      String makeCall(String target) {
        if (text) {
          _useSliceString = true;
          return '_qSliceString($target, $s, $e, ${node.inclusive}, $st)';
        }
        _useSliceList = true;
        final resultType = _bareType(model.types[node]);
        final elem = resultType.startsWith('List<') && resultType.endsWith('>')
            ? '<${_dartType(resultType.substring(5, resultType.length - 1))}>'
            : '';
        return '_qSliceList$elem($target, $s, $e, ${node.inclusive}, $st)';
      }

      if (node.nullAware) {
        final object = '_qo${_temps++}';
        final inner = makeCall(object);
        final recvParam = _nullableDartType(objType);
        return '(($recvParam $object) { if ($object == null) return null; return $inner; })($obj)';
      }
      return makeCall(obj);
    }
    final object = '_qo${_temps++}';
    final start = '_qa${_temps++}';
    final end = '_qb${_temps++}';
    final method = text ? 'substring' : 'sublist';
    final lines = <String>[];
    if (node.nullAware) {
      lines.add('if ($object == null) return null;');
    } else {
      lines.add('final $object = ${expression(node.object)};');
    }
    if (node.start == null) {
      lines.add('final $start = 0;');
    } else {
      final raw = '_qs${_temps++}';
      lines.add('final $raw = ${expression(node.start!)};');
      lines.add('final $start = $raw < 0 ? $object.length + $raw : $raw;');
    }
    if (node.end == null) {
      lines.add('final $end = $object.length;');
    } else {
      final raw = '_qe${_temps++}';
      final norm = '$raw < 0 ? $object.length + $raw : $raw';
      final value = node.inclusive ? '($norm) + 1' : norm;
      lines.add('final $raw = ${expression(node.end!)};');
      lines.add('final $end = $value;');
    }
    if (node.nullAware) {
      final recvParam = _nullableDartType(objType);
      return '(($recvParam $object) { ${lines.join(' ')} return $object.$method($start, $end); })(${expression(node.object)})';
    }
    return '(() { ${lines.join(' ')} return $object.$method($start, $end); })()';
  }

  String _multiIndex(MultiIndexExpression node) {
    final objType = model.types[node.object] ?? '';
    final decls = <String>[];
    final objVar = '_qm${_temps++}';
    if (node.nullAware) {
      decls.add('if ($objVar == null) return null;');
    } else {
      decls.add('final $objVar = ${expression(node.object)};');
    }
    final axisVars = <({
      bool isSlice,
      bool inclusive,
      String? startVar,
      String? endVar,
      String? stepVar,
    })>[];
    for (final axis in node.axes) {
      String? sVar;
      String? eVar;
      String? stVar;
      if (axis.start != null) {
        sVar = '_qms${_temps++}';
        decls.add('final $sVar = ${expression(axis.start!)};');
      }
      if (axis.end != null) {
        eVar = '_qme${_temps++}';
        decls.add('final $eVar = ${expression(axis.end!)};');
      }
      if (axis.step != null) {
        stVar = '_qmst${_temps++}';
        decls.add('final $stVar = ${expression(axis.step!)};');
      }
      axisVars.add((
        isSlice: axis.isSlice,
        inclusive: axis.inclusive,
        startVar: sVar,
        endVar: eVar,
        stepVar: stVar,
      ));
    }

    String emitAxis(String curExpr, int depth) {
      if (depth == axisVars.length) return curExpr;
      final a = axisVars[depth];
      if (!a.isSlice) {
        _useMultiIndex = true;
        return emitAxis('_qListAt($curExpr, ${a.startVar!})', depth + 1);
      }
      _useSliceList = true;
      final sliced =
          '_qSliceList($curExpr, ${a.startVar ?? 'null'}, ${a.endVar ?? 'null'}, ${a.inclusive}, ${a.stepVar ?? '1'})';
      if (depth == axisVars.length - 1) return sliced;
      final itemVar = '_qmi${_temps++}';
      final inner = emitAxis(itemVar, depth + 1);
      return '[for (final $itemVar in $sliced) $inner]';
    }

    final body = emitAxis(objVar, 0);
    if (node.nullAware) {
      final recvParam = _nullableDartType(objType);
      return '(($recvParam $objVar) { ${decls.join(' ')} return $body; })(${expression(node.object)})';
    }
    return '(() { ${decls.join(' ')} return $body; })()';
  }

  String _functionInstantiation(TypeApplication node) {
    if (!model.instantiatedFunctionValues.contains(node)) {
      final symbol = model.references[node.callee];
      if (symbol != null &&
          (symbol.nativeTop?.isType == true ||
              symbol.classDeclaration != null)) {
        return '${expression(node.callee)}<${node.arguments.map(_dartType).join(', ')}>';
      }
      return expression(node.callee);
    }
    if (model.qudsValueLowerings.containsKey(node.callee)) {
      return expression(node.callee);
    }
    return _instantiateNativeValue(node.callee, node.arguments);
  }

  String _finishValue(Expression node, String value) {
    final guard = model.qudsValueResultGuards[node];
    final parameters = model.qudsValueLowerings[node]?.function.parameters;
    if (parameters != null) return value;
    if (guard == null || !_emittingValueGuard.add(node)) return value;
    try {
      final call = '($value)()';
      return '(() => ${_readonlyGuard(guard, call)})';
    } finally {
      _emittingValueGuard.remove(node);
    }
  }

  String _emitQudsValueLowering(Expression node) {
    final lowering = model.qudsValueLowerings[node]!;
    final function = lowering.function;
    if (_usesUnionBridge(function)) {
      return _emitUnionValue(node, lowering);
    }
    if (packetValueLayout(function.parameters)) {
      return _emitPacketTearoff(node, lowering);
    }
    final declared = model.declarations[function]!;
    final implementation = _defaultBridges.contains(function)
        ? _defaultBridgeName(function)
        : declared.dartName;
    String target;
    if (model.providerDefaultFunctions.contains(function)) {
      if (node is MemberAccess) {
        target = '${expression(node.object)}.$implementation';
      } else {
        final original = model.references[node]?.dartName ?? declared.dartName;
        final dot = original.lastIndexOf('.');
        target =
            '${dot < 0 ? '' : original.substring(0, dot + 1)}$implementation';
      }
    } else if (node is Identifier && model.implicitThis.contains(node)) {
      target = 'this.$implementation';
    } else if (node is MemberAccess) {
      final method = implementation;
      if (function.isStatic) {
        final owner = lowering.staticOwner == null
            ? expression(node.object)
            : _dartType(lowering.staticOwner!);
        target = '$owner.$method';
      } else if (node.nullAware) {
        return _memberValue(node, function, lowering, method, nullAware: true);
      } else {
        return _memberValue(node, function, lowering, method, nullAware: false);
      }
    } else {
      target = _defaultBridges.contains(function)
          ? implementation
          : node is Identifier
              ? _identifier(node)
              : expression(node is TypeApplication ? node.callee : node);
    }
    if (_cacheLowering(function, node)) {
      _useValueCache = true;
      final key = _dartString(_valueCacheKey(function, lowering,
          guard: model.qudsValueResultGuards[node]));
      final slot = '_qslot${_temps++}';
      final arguments = [
        ...lowering.typeArguments,
        for (var i = 0; i < function.parameters.length; i++)
          if (function.parameters[i].type.contains(' & '))
            lowering.parameterTypes[i].split(' & ').first.trim()
      ];
      final applied = arguments.isEmpty
          ? target
          : '$target<${arguments.map(_dartType).join(', ')}>';
      final returned = _dartType(functionTypeParts(model.types[node]!)!.$2);
      final sourceType = _defaultBridges.contains(function)
          ? _dartType(model.types[node]!)
          : '$returned Function(${[
              for (var i = 0; i < function.parameters.length; i++)
                function.parameters[i].variadic
                    ? _variadicListType(lowering.parameterTypes[i])
                    : _dartType(lowering.parameterTypes[i])
            ].join(', ')})';
      final held = '($slot.target as $sourceType)';
      final value = _attachGap(
          _valueAdapter(held, lowering,
              forceClosure: true,
              instantiated: true,
              resultGuard: model.qudsValueResultGuards[node]),
          function,
          held);
      return '\$QudsCachedValue($target, $key, ${_valueCacheTypes(node, lowering)}, ($slot) { $slot.target = $applied; return $value; }, functionKey: true) as ${_dartType(model.types[node]!)}';
    }
    return _attachGap(
        _valueAdapter(target, lowering,
            resultGuard: model.qudsValueResultGuards[node]),
        function,
        target);
  }

  String _unionTarget(Expression node, FunctionDeclaration function,
      {List<String>? typeArgs}) {
    final resolvedArgs = typeArgs ??
        (node is TypeApplication
            ? node.arguments
            : model.contextualFunctionArguments[node]);
    final suffix = resolvedArgs == null || resolvedArgs.isEmpty
        ? ''
        : '<${resolvedArgs.map(_dartType).join(', ')}>';
    if (node is TypeApplication) {
      return '${_unionTarget(node.callee, function, typeArgs: const [])}$suffix';
    }
    if (node is MemberAccess) {
      return '${expression(node.object)}.${providerUnionBridgeName(function)}$suffix';
    }
    final original = model.references[node]?.dartName ?? function.name;
    final dot = original.lastIndexOf('.');
    return '${dot < 0 ? '' : original.substring(0, dot + 1)}${providerUnionBridgeName(function)}$suffix';
  }

  String _emitUnionValue(Expression node, QudsValueLowering lowering) {
    final function = lowering.function;
    final signature = functionTypeParts(model.types[node]!)!;
    final returnedType = signature.$2;
    final isAsync = function.isAsync;
    final innerRet = _unwrapAsyncType(returnedType, isAsync);
    final hasUnionRet = _containsUnion(innerRet);
    final returned = isAsync
        ? (hasUnionRet
            ? 'Future<${_unionWireType(innerRet)}>'
            : _dartType(returnedType))
        : (hasUnionRet ? _unionWireType(innerRet) : _dartType(returnedType));
    final target = _unionTarget(node, function,
        typeArgs:
            lowering.typeArguments.isEmpty ? null : lowering.typeArguments);
    final slot = '_qUnionSlot${_temps++}';
    final held =
        '($slot.target as $returned Function(List<Object?>, List<bool>))';
    final required = <String>[];
    final named = <String>[];
    final optional = <String>[];
    final payloads = <Parameter, String>{};
    final presence = <Parameter, String>{};
    for (var i = 0; i < function.parameters.length; i++) {
      final parameter = function.parameters[i];
      final type = lowering.parameterTypes[i];
      final name = parameter.name;
      final hasDefault = parameter.defaultValue != null;
      final present =
          hasDefault ? '!identical($name, $_defaultOmitted)' : 'true';
      if (hasDefault) {
        _useDefaultOmitted = true;
        (parameter.kind == ParameterKind.optionalPositional ? optional : named)
            .add('Object? $name = $_defaultOmitted');
      } else if (parameter.kind == ParameterKind.requiredNamed) {
        named.add('required ${_dartType(type)} $name');
      } else {
        required.add('${_dartType(type)} $name');
      }
      final typedName = hasDefault ? '($name as ${_dartType(type)})' : name;
      final value = _containsUnion(type)
          ? _packUnionWire(type, typedName, bareDirect: true)
          : name;
      payloads[parameter] = hasDefault ? '$present ? $value : null' : value;
      presence[parameter] = present;
    }
    final parameters = [
      ...required,
      if (named.isNotEmpty) '{${named.join(', ')}}',
      if (optional.isNotEmpty) '[${optional.join(', ')}]',
    ].join(', ');
    final slots = packetSlots(function.parameters);
    final invoke =
        '$held(<Object?>[${slots.map((p) => payloads[p]).join(', ')}], '
        '<bool>[${slots.map((p) => presence[p]).join(', ')}])';
    var result = hasUnionRet
        ? (isAsync
            ? '($invoke).then((_quv) => ${_unpackUnionWire(innerRet, '_quv', fromObject: false)})'
            : _unpackUnionWire(returnedType, invoke, fromObject: false))
        : invoke;
    final guard = model.qudsValueResultGuards[node];
    if (guard != null) result = _readonlyGuard(guard, result);
    final body =
        '($parameters) { ${returnedType == 'void' ? '' : 'return '}$result; }';
    _useValueCache = true;
    final key = _dartString(
        'union:${providerUnionBridgeName(function)}:${model.types[node]}:${guard ?? ''}');
    return '\$QudsCachedValue($target, $key, <Type>[], ($slot) { $slot.target = $target; return $body; }, functionKey: true) as ${_dartType(model.types[node]!)}';
  }

  String _emitUnionPartial(CallExpression node, FunctionDeclaration function) {
    final unionTypeArgs = node.callee is TypeApplication
        ? (node.callee as TypeApplication).arguments
        : model.inferredTypeArguments[node];
    final target = _unionTarget(node.callee, function, typeArgs: unionTypeArgs);
    final order = model.argumentOrder[node] ?? const <int>[];
    final slots = packetSlots(function.parameters);
    final signature = functionTypeParts(model.types[node]!)!;
    final returnedType = signature.$2;
    final isAsync = function.isAsync;
    final innerRet = _unwrapAsyncType(returnedType, isAsync);
    final hasUnionRet = _containsUnion(innerRet);

    final preEval = <String>[];
    final holeNames = <int, String>{};
    final holeParams = <String>[];
    var holeIndex = 0;
    for (var i = 0; i < node.arguments.length; i++) {
      final arg = node.arguments[i].value;
      if (_isHole(arg)) {
        final declIdx = order.indexOf(i);
        final pType = declIdx >= 0 && declIdx < function.parameters.length
            ? (model.instantiatedParameterTypes[node]?[declIdx] ??
                model.declarations[function.parameters[declIdx]]?.type ??
                function.parameters[declIdx].type)
            : 'Object?';
        final holeName = '_qh${holeIndex++}';
        holeNames[i] = holeName;
        holeParams.add('${_dartType(pType)} $holeName');
      } else {
        preEval.add('final _qa$i = ${expression(arg)};');
      }
    }

    final payloads = <String>[];
    final presence = <String>[];
    for (final p in slots) {
      final declIdx = function.parameters.indexOf(p);
      final argIdx = declIdx < order.length ? order[declIdx] : -1;
      if (argIdx < 0) {
        payloads.add('null');
        presence.add('false');
      } else if (holeNames.containsKey(argIdx)) {
        final hName = holeNames[argIdx]!;
        final pType = model.instantiatedParameterTypes[node]?[declIdx] ??
            model.declarations[p]?.type ??
            p.type;
        payloads
            .add(_containsUnion(pType) ? _packUnionWire(pType, hName) : hName);
        presence.add('true');
      } else {
        final argType = model.types[node.arguments[argIdx].value] ?? '';
        final pType = model.instantiatedParameterTypes[node]?[declIdx] ??
            model.declarations[p]?.type ??
            p.type;
        if (_isUnionType(argType) ||
            (_isUnionType(pType) &&
                (model.wrapAs.containsKey(node.arguments[argIdx].value) ||
                    model.reboxAs.containsKey(node.arguments[argIdx].value)))) {
          payloads.add('(_qa$argIdx).value');
        } else if (_containsUnion(pType)) {
          payloads.add(_packUnionWire(pType, '_qa$argIdx'));
        } else {
          payloads.add('_qa$argIdx');
        }
        presence.add('true');
      }
    }

    final invoke =
        '$target(<Object?>[${payloads.join(', ')}], <bool>[${presence.join(', ')}])';
    final result = hasUnionRet
        ? (isAsync
            ? '($invoke).then((_quv) => ${_unpackUnionWire(innerRet, '_quv', fromObject: false)})'
            : _unpackUnionWire(returnedType, invoke, fromObject: false))
        : invoke;
    final closure =
        '(${holeParams.join(', ')}) { ${returnedType == 'void' ? '' : 'return '}$result; }';
    if (preEval.isEmpty) return closure;
    return '(() { ${preEval.join(' ')} return $closure; })()';
  }

  bool _cacheLowering(FunctionDeclaration function, Expression node) =>
      model.extensions
          .any((extension) => extension.methods.contains(function)) ||
      function.parameters.any((parameter) => parameter.type.contains(' & ')) ||
      model.qudsValueResultGuards.containsKey(node);

  String _dartString(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

  String _valueCacheKey(
      FunctionDeclaration function, QudsValueLowering lowering,
      {String? guard}) {
    final owner = model.providerDefaultMethods[function];
    final slash = function.span.file.lastIndexOf('/');
    final base = slash < 0
        ? function.span.file
        : function.span.file.substring(slash + 1);
    final name = owner == null
        ? '$base:${function.span.offset}:${function.name}'
        : providerMethodDefaultBridgeName(owner, function);
    return '$name:${guard ?? ''}';
  }

  String _valueCacheTypes(Expression node, QudsValueLowering lowering) =>
      '<Type>[\$QudsValueType<${_dartType(nonNullableType(model.types[node]!))}>(), '
      '${lowering.typeArguments.map((type) => '\$QudsValueType<${_dartType(type)}>()').join(', ')}]';

  String _memberValue(MemberAccess node, FunctionDeclaration function,
      QudsValueLowering lowering, String method,
      {required bool nullAware}) {
    final receiver = '_qrecv${_temps++}';
    final rawType = model.types[node.object]!;
    final objectType = _dartType(nullAware ? nullableType(rawType) : rawType);
    final cache = _cacheLowering(function, node);
    if (!cache) {
      final body = _attachGap(
          _valueAdapter('$receiver.$method', lowering,
              resultGuard: model.qudsValueResultGuards[node]),
          function,
          '$receiver.$method');
      return '(($objectType $receiver) => ${nullAware ? '$receiver == null ? null : ' : ''}$body)(${expression(node.object)})';
    }
    _useValueCache = true;
    final slot = '_qslot${_temps++}';
    final held = '($slot.receiver as ${_dartType(nonNullableType(rawType))})';
    final target = '$held.$method';
    final savedReceiver = _defaultReceiver;
    if (model.extensions.any((item) => item.methods.contains(function))) {
      _defaultReceiver = held;
    }
    late String body;
    try {
      body = _attachGap(
          _valueAdapter(target, lowering,
              forceClosure: true,
              resultGuard: model.qudsValueResultGuards[node]),
          function,
          target);
    } finally {
      _defaultReceiver = savedReceiver;
    }
    final key = _dartString(_valueCacheKey(function, lowering,
        guard: model.qudsValueResultGuards[node]));
    final cached =
        '\$QudsCachedValue($receiver, $key, ${_valueCacheTypes(node, lowering)}, ($slot) => $body) as ${_dartType(model.types[node]!)}';
    return '(($objectType $receiver) => ${nullAware ? '$receiver == null ? null : ' : ''}$cached)(${expression(node.object)})';
  }

  String _attachGap(
      String value, FunctionDeclaration function, String implementation) {
    if (!positionalGapPossible(function.parameters)) return value;
    _useGap = true;
    final held = '_qgapv${_temps++}';
    final gap = _defaultBridges.contains(function)
        ? value
            .replaceFirst(r'$QudsMethodDefault', r'$QudsMethodGap')
            .replaceFirst(r'$QudsDefault', r'$QudsGap')
        : _localGapClosure(function, implementation);
    return '(() { final $held = $value; _\$qudsBindGap($held, $gap); return $held; })()';
  }

  String _localGapClosure(FunctionDeclaration function, String target) {
    final saved = _names;
    _names = {..._names};
    final statements = <String>[];
    final arguments = <String>[];
    try {
      for (var i = 0; i < function.parameters.length; i++) {
        final parameter = function.parameters[i];
        final declared = model.declarations[parameter]!;
        final dartType = _dartType(declared.type);
        final slot = '_qlocal$i${_temps++}';
        final input = '\$qInputs[$i]';
        final supplied =
            declared.type == 'Object?' || declared.type == 'dynamic'
                ? input
                : '$input as $dartType';
        final resolved = parameter.defaultValue == null
            ? supplied
            : '\$qPresent[$i] ? $supplied : ${expression(parameter.defaultValue!)}';
        statements.add('final $dartType $slot = $resolved;');
        _names[declared.dartName] = slot;
        arguments.add(parameter.isNamed ? '${parameter.name}: $slot' : slot);
      }
    } finally {
      _names = saved;
    }
    final returned = _dartType(model.declarations[function]!.type);
    final invocation = '$target(${arguments.join(', ')})';
    final tail = returned == 'void'
        ? '$invocation; return null;'
        : 'return $invocation;';
    return '((List<Object?> \$qInputs, List<bool> \$qPresent) { ${statements.join(' ')} $tail })';
  }

  String _valueAdapter(String target, QudsValueLowering lowering,
      {bool declaration = false,
      bool forceClosure = false,
      bool instantiated = false,
      String? resultGuard}) {
    final function = lowering.function;
    final hidden = <String>[];
    for (var i = 0; i < function.parameters.length; i++) {
      if (!function.parameters[i].type.contains(' & ')) continue;
      hidden.add(lowering.parameterTypes[i].split(' & ').first.trim());
    }
    final arguments = [...lowering.typeArguments, ...hidden];
    if (!instantiated && arguments.isNotEmpty) {
      target = '$target<${arguments.map(_dartType).join(', ')}>';
    }
    if (!declaration &&
        !forceClosure &&
        _defaultBridges.contains(function) &&
        resultGuard == null) {
      return target;
    }
    if (!forceClosure &&
        resultGuard == null &&
        function.parameters.every((parameter) => !parameter.needsAdapter)) {
      return target;
    }
    final required = <String>[];
    final optional = <String>[];
    final optionalPositional = <String>[];
    final passed = <String>[];
    final statements = <String>[];
    final savedNames = _names;
    _names = {..._names};
    try {
      for (var i = 0; i < function.parameters.length; i++) {
        final parameter = function.parameters[i];
        final dartName = model.declarations[parameter]!.dartName;
        final raw = lowering.parameterTypes[i];
        final type = raw.contains(' & ') ? raw.split(' & ').first.trim() : raw;
        final dartType = _dartType(type);
        if (parameter.variadic) {
          required.add('List<$dartType> $dartName');
          passed.add(dartName);
        } else if (parameter.kind == ParameterKind.requiredNamed) {
          optional.add('required $dartType ${parameter.name}');
          passed.add(parameter.name);
          _names[dartName] = parameter.name;
        } else if (parameter.defaultValue != null) {
          _useDefaultOmitted = true;
          final suppliedName = parameter.name;
          (parameter.kind == ParameterKind.optionalPositional
                  ? optionalPositional
                  : optional)
              .add('Object? $suppliedName = $_defaultOmitted');
          final fallback = expression(parameter.defaultValue!);
          final resolved = '_qdefault${_temps++}';
          final supplied = type == 'Object?' || type == 'dynamic'
              ? suppliedName
              : '$suppliedName as $dartType';
          statements.add('final $dartType $resolved = '
              'identical($suppliedName, $_defaultOmitted) ? $fallback : $supplied;');
          _names[dartName] = resolved;
          final bridgeCall = !declaration &&
              _defaultBridges.contains(function) &&
              parameter.kind != ParameterKind.optionalPositional;
          passed.add(bridgeCall ? '${parameter.name}: $resolved' : resolved);
        } else {
          required.add('$dartType $dartName');
          passed.add(dartName);
        }
      }
      final signature = [
        ...required,
        if (optional.isNotEmpty) '{${optional.join(', ')}}',
        if (optionalPositional.isNotEmpty) '[${optionalPositional.join(', ')}]',
      ].join(', ');
      final invocation = '$target(${passed.join(', ')})';
      final guarded = resultGuard == null
          ? invocation
          : _readonlyGuard(resultGuard, invocation);
      return '($signature) { ${statements.join(' ')} return $guarded; }';
    } finally {
      _names = savedNames;
    }
  }

  String _instantiateNativeValue(Expression callee, List<String> arguments) {
    final types = arguments.map(_dartType).join(', ');
    if (callee case MemberAccess member when member.nullAware) {
      // Dart cannot instantiate a nullable generic function value. Capture the
      // receiver once, then instantiate the non-null bound method in its arm.
      final receiver = '_qgi${_temps++}';
      final type = _dartType(nullableType(model.types[member.object]!));
      final name = model.references[member]?.dartName ?? member.name;
      return '(($type $receiver) => $receiver == null ? null : $receiver.$name<$types>)(${expression(member.object)})';
    }
    return '${expression(callee)}<$types>';
  }

  String _member(MemberAccess node, {bool constantContext = false}) {
    final context = model.loopContextMembers[node];
    if (context != null) {
      final name = context.$1.dartName;
      if (context.$2 == 'isLast') {
        final owner = model.loopContextOwners[node]!;
        final snap = model.loopContextSnapshots[owner];
        if (snap != null) {
          return '($name == ${snap.dartName}.length - 1)';
        }
        final total = model.loopContextTotals[owner]!;
        return '($name == ${total.dartName} - 1)';
      }
      if (context.$2 == 'prev') {
        final owner = model.loopContextOwners[node]!;
        final snap = model.loopContextSnapshots[owner]!;
        return '($name > 0 ? ${snap.dartName}[$name - 1] : null)';
      }
      if (context.$2 == 'next') {
        final owner = model.loopContextOwners[node]!;
        final snap = model.loopContextSnapshots[owner]!;
        return '($name + 1 < ${snap.dartName}.length ? ${snap.dartName}[$name + 1] : null)';
      }
      return switch (context.$2) {
        'iteration' => '($name + 1)',
        'isFirst' => '($name == 0)',
        _ => name,
      };
    }

    final dart = model.references[node]?.dartName ?? node.name;
    if (node.object is Identifier &&
        model.literalUnions.containsKey((node.object as Identifier).name) &&
        node.name == 'values') {
      return '\$qudsLitUnionValues_${(node.object as Identifier).name}';
    }
    if (model.staticValueOwners[node] case final owner?) {
      return '${_dartType(owner)}.$dart';
    }
    final access = node.nullAware ? '?.' : '.';
    var object = expression(node.object, constantContext: constantContext);
    final referenced = model.references[node];
    if (model.types[node.object] == 'prefix' &&
        referenced?.classDeclaration != null &&
        referenced?.classCase == null) {
      // Imported Quds type symbols may already carry their namespace. The
      // expression's receiver supplies that prefix, including escaped aliases.
      return '$object.${dart.split('.').last}';
    }
    final type = model.types[node.object];
    final bare = _bareType(type);
    final builtin = model.references[node]?.dartName == node.name;
    final nullAware = node.nullAware || (type != null && isNullableType(type));
    if (builtin && node.name == 'chars' && bare == 'String') {
      return nullAware ? "$object?.split('')" : "$object.split('')";
    }
    if (builtin && node.name == 'lines' && bare == 'String') {
      final text = '_qt${_temps++}';
      final split =
          "$text.replaceAll('\\r\\n', '\\n').replaceAll('\\r', '\\n').split('\\n')";
      if (nullAware) {
        return '(() { final $text = $object; return $text == null ? null : $split; })()';
      }
      return '(() { final $text = $object; return $split; })()';
    }
    if (builtin &&
        node.name == 'abs' &&
        (bare == 'int' || bare == 'double' || bare == 'num')) {
      return nullAware ? '$object?.abs()' : '$object.abs()';
    }
    if (builtin &&
        (node.name == 'round' || node.name == 'floor' || node.name == 'ceil') &&
        (bare == 'int' || bare == 'double' || bare == 'num')) {
      if (bare == 'int') return object;
      final call = '${node.name}()';
      return nullAware ? '$object?.$call' : '$object.$call';
    }
    if (builtin &&
        node.name == 'plain' &&
        (bare == 'int' || bare == 'double' || bare == 'num')) {
      _usePlain = true;
      if (!nullAware) return '_qPlain($object)';
      final value = '_qn${_temps++}';
      return '(() { final $value = $object; return $value == null ? null : _qPlain($value); })()';
    }
    final castTarget = model.intersectionCasts[node];
    if (castTarget != null) {
      object = '($object as ${_dartType(castTarget)})';
    } else if (type != null && type.contains(' & ')) {
      final parts = type.split(' & ').map((part) => part.trim()).toList();
      final owner = parts.cast<String?>().firstWhere(
          (part) => _declaresMember(part!, node.name),
          orElse: () => null);
      if (owner != null && owner != parts.first) {
        object = '($object as ${_dartType(owner)})';
      }
    }
    return '$object$access$dart';
  }

  bool _declaresMember(String type, String name) {
    final declaration = _classes[_genericHead(type)];
    if (declaration == null) return false;
    return declaration.fields.any((field) => field.name == name) ||
        declaration.methods.any((method) => method.name == name) ||
        declaration.properties.any((property) => property.name == name);
  }

  String _genericHead(String type) {
    final open = type.indexOf('<');
    return open < 0 ? type : type.substring(0, open);
  }

  String _identifier(Identifier node) =>
      _unwrapPromotedUnion(node, _renderIdentifier(node));

  String _renderIdentifier(Identifier node) {
    if (_defaultReceiver != null &&
        (model.implicitThis.contains(node) ||
            model.references[node]?.field == true)) {
      return '$_defaultReceiver.${model.references[node]?.dartName ?? node.name}';
    }
    if (model.implicitThis.contains(node)) {
      final dart = model.references[node]?.dartName ?? node.name;
      return 'this.$dart';
    }
    final symbol = model.references[node];
    if (symbol?.library == 'check') _useChecks = true;
    if (symbol?.name == 'log' && symbol?.dartName == 'log') _useLog = true;
    if (symbol?.name == 'missing') _useOptional = true;
    if (symbol != null &&
        (symbol.reactive == 'state' || symbol.reactive == 'computed')) {
      return _cell(symbol);
    }
    final dart = _use(node);
    if (symbol?.namespace != null && symbol?.type == 'prefix') {
      return _dartImportPrefix(dart);
    }
    return _names[dart] ?? dart;
  }

  String _cell(Symbol symbol) {
    if (symbol.reactive == 'state' || symbol.reactive == 'computed') {
      if (symbol.reactive == 'state') {
        _useState = true;
      } else {
        _useComputed = true;
      }
      return '${symbol.dartName}.value';
    }
    return symbol.dartName;
  }

  String _use(Identifier node) {
    final name = model.references[node]!.dartName;
    _usedNames.add(name);
    return name;
  }

  String _emitPacketTearoff(Expression node, QudsValueLowering lowering) {
    final function = lowering.function;
    final owner = model.providerDefaultMethods[function] ??
        model.classes.values
            .where((item) => item.methods.contains(function))
            .firstOrNull;
    final bridge = owner == null
        ? providerPacketBridgeName(function)
        : providerMethodPacketBridgeName(owner, function);
    final arguments = [...lowering.typeArguments];
    final suffix =
        arguments.isEmpty ? '' : '<${arguments.map(_dartType).join(', ')}>';
    if (node is MemberAccess) {
      if (owner == null && model.types[node.object] == 'prefix') {
        return '${expression(node.object)}.$bridge$suffix';
      }
      if (function.isStatic) {
        final ownerType = lowering.staticOwner == null
            ? expression(node.object)
            : _dartType(lowering.staticOwner!);
        return '$ownerType.$bridge$suffix';
      }
      final receiver = '_qrecv${_temps++}';
      final body = '$receiver.$bridge$suffix';
      if (node.nullAware) {
        final type = _dartType(nullableType(model.types[node.object]!));
        return '(($type $receiver) => $receiver == null ? null : $body)(${expression(node.object)})';
      }
      final type = _dartType(model.types[node.object]!);
      return '(($type $receiver) => $body)(${expression(node.object)})';
    }
    final declared = model.declarations[function]!;
    final original = model.references[node]?.dartName ?? declared.dartName;
    final dot = original.lastIndexOf('.');
    final prefix = dot < 0 ? '' : original.substring(0, dot + 1);
    return '$prefix$bridge$suffix';
  }

  String _lambdaModifier(Lambda node) => node.generator == 'sync'
      ? 'sync* '
      : node.generator == 'async'
          ? 'async* '
          : model.asyncLambdas.contains(node)
              ? 'async '
              : '';

  String _lambda(Lambda node) {
    final savedReturn = _returnView;
    final savedEnsures = _activeEnsures;
    final savedEnsureName = _activeEnsureResultName;
    _returnView = null;
    _activeEnsures = const [];
    _activeEnsureResultName = null;
    try {
      if (packetValueLayout(node.parameters)) {
        return _packetLambda(node);
      }
      if (node.parameters.any((parameter) => parameter.needsAdapter)) {
        return _shapedLambda(node, savedReturn);
      }
      final parameters = node.parameters
          .map((p) =>
              '${_dartType(model.declarations[p]!.type)} ${model.declarations[p]!.dartName}')
          .join(', ');
      final async = _lambdaModifier(node);
      if (node.expressionBody case final value?) {
        return '(($parameters) $async=> ${expression(value)})';
      }
      final savedDepth = _depth;
      _depth = 0;
      final body = _captureBlock(() {
        _hoistOnce(node.body);
        statements(node.body!);
      });
      _depth = savedDepth;
      return '(($parameters) $async{\n$body})';
    } finally {
      _returnView = savedReturn;
      _activeEnsures = savedEnsures;
      _activeEnsureResultName = savedEnsureName;
    }
  }

  String _packetLambda(Lambda node) {
    final saved = _names;
    _names = {..._names};
    final bindings = <String>[];
    try {
      final slots = packetSlots(node.parameters);
      for (var i = 0; i < slots.length; i++) {
        final parameter = slots[i];
        final declared = model.declarations[parameter]!;
        final element = _dartType(declared.type);
        final slot = '_qslot$i';
        final input = '\$qInputs[$i]';
        if (parameter.variadic) {
          final listType = _variadicListType(declared.type);
          final elementType = listType.substring(5, listType.length - 1);
          bindings.add(
              'final $listType $slot = \$qPresent[$i] ? $input as $listType : <$elementType>[]');
        } else {
          final supplied =
              declared.type == 'Object?' || declared.type == 'dynamic'
                  ? input
                  : '$input as $element';
          final resolved = parameter.defaultValue == null
              ? supplied
              : '\$qPresent[$i] ? $supplied : ${expression(parameter.defaultValue!)}';
          bindings.add('final $element $slot = $resolved');
        }
        _names[declared.dartName] = slot;
      }
      final async = _lambdaModifier(node);
      final setup = bindings.join('; ');
      if (node.expressionBody case final value?) {
        return '((List<Object?> \$qInputs, List<bool> \$qPresent) $async{ $setup; return ${expression(value)}; })';
      }
      final savedDepth = _depth;
      _depth = 0;
      final body = _captureBlock(() {
        _hoistOnce(node.body);
        statements(node.body!);
      });
      _depth = savedDepth;
      return '((List<Object?> \$qInputs, List<bool> \$qPresent) $async{ $setup;\n$body})';
    } finally {
      _names = saved;
    }
  }

  String _shapedLambda(Lambda node, String? savedReturn) {
    try {
      final required = <String>[];
      final optional = <String>[];
      final optionalPositional = <String>[];
      final setup = <String>[];
      final savedNames = _names;
      _names = {..._names};
      try {
        for (final parameter in node.parameters) {
          final symbol = model.declarations[parameter]!;
          final dartType = _dartType(symbol.type);
          final dartName = symbol.dartName;
          if (parameter.kind == ParameterKind.requiredNamed) {
            optional.add('required $dartType ${parameter.name}');
            _names[dartName] = parameter.name;
          } else if (parameter.kind == ParameterKind.optionalNamed ||
              parameter.kind == ParameterKind.optionalPositional) {
            _useDefaultOmitted = true;
            final slot = parameter.name;
            (parameter.kind == ParameterKind.optionalPositional
                    ? optionalPositional
                    : optional)
                .add('Object? $slot = $_defaultOmitted');
            final resolved = '_qdefault${_temps++}';
            final fallback = parameter.defaultValue == null
                ? 'null'
                : expression(parameter.defaultValue!);
            final supplied =
                symbol.type == 'Object?' || symbol.type == 'dynamic'
                    ? slot
                    : '$slot as $dartType';
            setup.add(
                'final $dartType $resolved = identical($slot, $_defaultOmitted) ? $fallback : $supplied');
            _names[dartName] = resolved;
          } else {
            required.add('$dartType $dartName');
            _names[dartName] = dartName;
          }
        }
        final signature = [
          ...required,
          if (optional.isNotEmpty) '{${optional.join(', ')}}',
          if (optionalPositional.isNotEmpty)
            '[${optionalPositional.join(', ')}]',
        ].join(', ');
        final async = _lambdaModifier(node);
        if (node.expressionBody case final value?) {
          final text = expression(value);
          final prelude = setup.isEmpty ? '' : '${setup.join('; ')}; ';
          return '(($signature) $async{ $prelude return $text; })';
        }
        final savedDepth = _depth;
        _depth = 0;
        final body = _captureBlock(() {
          for (final statement in setup) {
            line('$statement;');
          }
          _hoistOnce(node.body);
          statements(node.body!);
        });
        _depth = savedDepth;
        return '(($signature) $async{\n$body})';
      } finally {
        _names = savedNames;
      }
    } finally {
      _returnView = savedReturn;
    }
  }

  String _map(MapExpression node) {
    final type = model.types[node]!;
    final inner = type.substring(4, type.length - 1);
    final splitAt = inner.indexOf(',');
    final keyType = _dartType(inner.substring(0, splitAt).trim());
    final valueType = _dartType(inner.substring(splitAt + 1).trim());
    return '<$keyType, $valueType>{${_mapEntries(node, keyType, valueType)}}';
  }

  String _mapEntries(MapExpression node, String keyType, String valueType) => [
        for (var i = 0; i < node.keys.length; i++)
          _mapEntry(node.keys[i], node.values[i], keyType, valueType)
      ].join(', ');

  String _mapEntry(
      Expression key, Expression value, String keyType, String valueType) {
    if (key is SpreadElement) {
      final text = expression(key.operand);
      return key.nullAware ? '...?$text' : '...$text';
    }
    if (key is MapComprehension) {
      if (key.name != null) {
        final symbol = model.declarations[key]!;
        final contextIndex = model.loopContextIndexes[key];
        final snapshot = model.loopContextSnapshots[key];
        if (contextIndex != null) {
          var iterable = expression(key.iterable!);
          if (_bareType(model.types[key.iterable!]) == 'String') {
            iterable = '($iterable).split(\'\')';
          }
          if (snapshot != null) {
            return '...(() { final List<${_dartType(symbol.type)}> ${snapshot.dartName} = ($iterable).toList(); '
                'return <$keyType, $valueType>{ for (final (${contextIndex.dartName}, ${symbol.dartName}) in (${snapshot.dartName}).indexed) '
                '...<$keyType, $valueType>{${_mapEntries(key.thenMap, keyType, valueType)}} }; })()';
          }
          return 'for (final (${contextIndex.dartName}, ${symbol.dartName}) in ($iterable).indexed) '
              '...<$keyType, $valueType>{${_mapEntries(key.thenMap, keyType, valueType)}}';
        }
        return 'for (final ${_dartType(symbol.type)} ${symbol.dartName} in ${expression(key.iterable!)}) ...<$keyType, $valueType>{${_mapEntries(key.thenMap, keyType, valueType)}}';
      }
      final tail = key.elseMap == null
          ? ''
          : ' else ...<$keyType, $valueType>{${_mapEntries(key.elseMap!, keyType, valueType)}}';
      return 'if (${expression(key.condition!, opaqueBool: true)}) ...<$keyType, $valueType>{${_mapEntries(key.thenMap, keyType, valueType)}}$tail';
    }
    return '${expression(key)}: ${expression(value)}';
  }

  String _if(IfExpression node) {
    String chain(Expression branch) {
      if (branch is IfExpression) {
        return ' else if (${expression(branch.condition, opaqueBool: true)}) { return ${expression(branch.thenValue)}; }${chain(branch.elseValue)}';
      }
      return ' else { return ${expression(branch)}; }';
    }

    return '(() { if (${expression(node.condition, opaqueBool: true)}) { return ${expression(node.thenValue)}; }${chain(node.elseValue)} })()';
  }

  String _match(MatchExpression node) {
    final saved = _matched;
    final rawMatched = model.types[node.value];
    _matched = rawMatched == null ? null : _resolveType(rawMatched);
    if (_matched != null && _matched!.contains(' | ')) _dartType(_matched!);
    final arms = node.arms.map((arm) {
      final guard = arm.guard == null ? '' : ' when ${expression(arm.guard!)}';
      return 'case ${_pattern(arm.pattern)}$guard: return ${expression(arm.result)};';
    }).join(' ');
    final needsDefault = rawMatched != null &&
        model.literalUnions
            .containsKey(nonNullableType(stripReadonlyType(rawMatched))) &&
        node.arms.every((a) =>
            a.guard != null ||
            (a.pattern is! WildcardPattern && a.pattern is! BindingPattern));
    final fallback = needsDefault
        ? ' default: throw StateError(\'Unreachable literal union value\');'
        : '';
    _matched = saved;
    return '(() { switch (${expression(node.value)}) { $arms$fallback } })()';
  }

  String _runtimeStep(Expression step) {
    if (step is AssignExpression &&
        (step.operator == '+=' || step.operator == '-=') &&
        step.value is! Literal) {
      final target = model.references[step]!.dartName;
      final temp = '_qs${_temps++}';
      final op = step.operator == '+=' ? '+=' : '-=';
      return '(() { final $temp = ${expression(step.value)}; if ($temp == 0) throw StateError(\'A loop step cannot be zero\'); $target $op $temp; })()';
    }
    return expression(step);
  }

  String _propagate(PropagateExpression node) {
    _useResult = true;
    _usePropagate = true;
    final temp = '_qr${_temps++}';
    final value = expression(node.operand);
    return '(() { final $temp = $value; if ($temp is Error) throw _QudsPropagate($temp); return ($temp as Ok).value; })()';
  }

  void _emitIndexAssignment(IndexAssignment node) {
    final receiver = '_qo${_temps++}';
    final key = '_qi${_temps++}';
    final at = '_qi${_temps++}';
    final base = _bareType(model.types[node.target.object]);
    final list =
        base.startsWith('List<') || model.dartShapes[base]?.listElement != null;
    line('{');
    _depth++;
    line('final $receiver = ${expression(node.target.object)};');
    line('final $key = ${expression(node.target.index)};');
    if (list) line('final $at = $key < 0 ? $receiver.length + $key : $key;');
    final slot = '$receiver[${list ? at : key}]';
    final targetType = model.types[node.target]!;
    final customSet = model.operatorCalls[node];
    final customSetSym =
        customSet == null ? null : model.declarations[customSet];
    if (customSet != null &&
        customSetSym != null &&
        customSetSym.dartName != customSet.name) {
      if (node.operator == '=') {
        line(
            '$receiver.${customSetSym.dartName}($key, ${expression(node.value)});');
      } else {
        final readOp = model.operatorCalls[node.target];
        final readSym = readOp == null ? null : model.declarations[readOp];
        final readExpr =
            readOp != null && readSym != null && readSym.dartName != readOp.name
                ? '$receiver.${readSym.dartName}($key)'
                : '$receiver[$key]';
        final op = node.operator.substring(0, node.operator.length - 1);
        final rhsCode = expression(node.value);
        final nextVal = op == '**'
            ? _emitPowExpr(readExpr, rhsCode, targetType,
                model.types[node.value], targetType)
            : '($readExpr) $op ($rhsCode)';
        line('$receiver.${customSetSym.dartName}($key, $nextVal);');
      }
    } else if (node.operator == '**=') {
      line(
          '$slot = ${_emitPowExpr(slot, expression(node.value), targetType, model.types[node.value], targetType)};');
    } else if (node.operator == '+=' && targetType.startsWith('Map<')) {
      final old = '_qv${_temps++}';
      final added = '_qv${_temps++}';
      line('final $old = $slot;');
      line('final $added = ${expression(node.value)};');
      line(
          '$slot = <${_dartType(targetType.substring(4, targetType.length - 1))}>{...$old, ...$added};');
    } else if (node.operator == '+=' &&
        targetType == 'String' &&
        model.types[node.value] != 'String') {
      line("$slot += '\${${expression(node.value)}}';");
    } else {
      line('$slot ${node.operator} ${expression(node.value)};');
    }
    _depth--;
    line('}');
  }

  String _index(IndexExpression node, {bool constantContext = false}) {
    final object = expression(node.object, constantContext: constantContext);
    final index = expression(node.index, constantContext: constantContext);
    final objType = model.types[node.object] ?? '';

    String emitInner(String target) {
      final bijForward = model.bijectionIndexForward[node];
      if (bijForward != null) {
        return '$target.${bijForward ? 'forward' : 'backward'}[$index]';
      }
      final customOp = model.operatorCalls[node];
      final customSym = customOp == null ? null : model.declarations[customOp];
      if (customOp != null &&
          customSym != null &&
          customSym.dartName != customOp.name) {
        return '($target).${customSym.dartName}($index)';
      }
      final maskDepth = model.booleanMaskIndexes[node];
      if (maskDepth != null) {
        if (maskDepth == 1) {
          _useMaskFilter1D = true;
          return '_qMaskFilter1D($target, $index)';
        }
        _useMaskFilter2D = true;
        return '_qMaskFilter2D($target, $index)';
      }
      final bare = _bareType(objType);
      if (bare == 'String') {
        _useAt = true;
        return '_qAt($target, $index)';
      }
      if (bare.startsWith('List<') ||
          model.dartShapes[bare]?.listElement != null) {
        if (node.nullAware) {
          final at = '_qi${_temps++}';
          return '(() { final $at = $index; return $target[$at < 0 ? $target.length + $at : $at]; })()';
        }
        final items = '_qo${_temps++}';
        final at = '_qi${_temps++}';
        return '(() { final $items = $target; final $at = $index; return $items[$at < 0 ? $items.length + $at : $at]; })()';
      }
      return '$target[$index]';
    }

    if (node.nullAware) {
      final recv = '_qo${_temps++}';
      final inner = emitInner(recv);
      final recvParam = _nullableDartType(objType);
      return '(($recvParam $recv) { if ($recv == null) return null; return $inner; })($object)';
    }
    return emitInner(object);
  }

  String? _lowerCollection(
      CallExpression node, MemberAccess member, String dartName,
      {bool constantContext = false}) {
    final recv =
        '(${expression(member.object, constantContext: constantContext)})';
    String arg(int parameter) {
      final order = model.argumentOrder[node];
      final index = order != null && parameter < order.length
          ? order[parameter]
          : parameter;
      return expression(node.arguments[index].value,
          constantContext: constantContext);
    }

    switch (dartName) {
      case '_qmap':
        return '$recv.map(${arg(0)}).toList()';
      case '_qfold':
        final seed = model.types[node] ?? 'Object';
        return '$recv.fold<${_dartType(seed)}>(${arg(0)}, ${arg(1)})';
      case '_qreduce':
        return '$recv.reduce(${arg(0)})';
      case '_qsum':
        final type = model.types[node] ?? 'num';
        final zero = type == 'double' ? '0.0' : '0';
        return '$recv.fold<${_dartType(type)}>($zero, (a, b) => a + b)';
      case '_qmin' || '_qmax':
        _useLeast = true;
        return '_qLeast($recv, ${dartName == '_qmax'})';
      case '_qcount':
        return '$recv.length';
      case '_qcountWhere':
        return '$recv.where(${arg(0)}).length';
      case '_qfind':
        return '$recv.where(${arg(0)}).firstOrNull';
      case '_qfindLast':
        return '$recv.where(${arg(0)}).lastOrNull';
      case '_qtake':
        return '$recv.take(${arg(0)}).toList()';
      case '_qskip' || '_qdrop':
        return '$recv.skip(${arg(0)}).toList()';
      case '_qtakeLast' || '_qdropLast':
        final items = '_qi${_temps++}';
        final count = '_qn${_temps++}';
        final kept = dartName == '_qtakeLast'
            ? 'if ($count >= $items.length) return $items; return $items.sublist($items.length - $count);'
            : 'if ($count >= $items.length) return $items.sublist(0, 0); return $items.sublist(0, $items.length - $count);';
        return '(() { final $items = $recv.toList(); final $count = ${arg(0)}; if ($count < 0) throw RangeError.range($count, 0, null, "count"); $kept })()';
      case '_qtakeText' || '_qdropText' || '_qtakeLastText' || '_qdropLastText':
        final text = '_qt${_temps++}';
        final count = '_qn${_temps++}';
        final kept = switch (dartName) {
          '_qtakeText' =>
            'return $count >= $text.length ? $text : $text.substring(0, $count);',
          '_qdropText' =>
            'return $count >= $text.length ? "" : $text.substring($count);',
          '_qtakeLastText' =>
            'return $count >= $text.length ? $text : $text.substring($text.length - $count);',
          _ =>
            'return $count >= $text.length ? "" : $text.substring(0, $text.length - $count);',
        };
        return '(() { final $text = $recv; final $count = ${arg(0)}; if ($count < 0) throw RangeError.range($count, 0, null, "count"); $kept })()';
      case '_qclamp':
        final bare = _bareType(model.types[member.object]);
        final call = '$recv.clamp(${arg(0)}, ${arg(1)})';
        if (bare == 'int') return call;
        return '($call as ${_dartType(bare.isEmpty ? 'num' : bare)})';
      case '_qzip':
        final left = '_qa${_temps++}';
        final right = '_qb${_temps++}';
        final count = '_qn${_temps++}';
        final index = '_qi${_temps++}';
        final returned = model.types[node] ?? 'List<(Object, Object)>';
        final pair = returned.startsWith('List<') && returned.endsWith('>')
            ? returned.substring(5, returned.length - 1)
            : '(Object, Object)';
        return '(() { final $left = $recv.toList(); final $right = (${arg(0)}).toList(); final $count = $left.length < $right.length ? $left.length : $right.length; return <${_dartType(pair)}>[for (var $index = 0; $index < $count; $index = $index + 1) ($left[$index], $right[$index])]; })()';
      case '_qpadStart' || '_qpadEnd':
        final method = dartName == '_qpadStart' ? 'padLeft' : 'padRight';
        final text = '_qt${_temps++}';
        final width = '_qw${_temps++}';
        final fill = '_qf${_temps++}';
        final order = model.argumentOrder[node];
        final fillAt = order != null && order.length > 1 ? order[1] : -1;
        final fillCode = fillAt >= 0
            ? expression(node.arguments[fillAt].value,
                constantContext: constantContext)
            : '" "';
        return '(() { final $text = $recv; final $width = ${arg(0)}; final $fill = $fillCode; if ($width < 0) throw RangeError.range($width, 0, null, "width"); return $text.$method($width, $fill); })()';
      case '_qtrimIndent':
        final raw = '_qt${_temps++}';
        final lines = '_ql${_temps++}';
        final min = '_qm${_temps++}';
        final cur = '_qc${_temps++}';
        final lead = '_qk${_temps++}';
        final cut = '_qn${_temps++}';
        return '(() { final $raw = $recv; final $lines = $raw.replaceAll("\\r\\n", "\\n").split("\\n"); if ($lines.isNotEmpty && $lines.first.trim().isEmpty) $lines.removeAt(0); if ($lines.isNotEmpty && $lines.last.trim().isEmpty) $lines.removeLast(); int? $min; for (final $cur in $lines) { if ($cur.trim().isEmpty) continue; final $lead = $cur.length - $cur.trimLeft().length; if ($min == null || $lead < $min) $min = $lead; } final $cut = $min ?? 0; return $lines.map(($cur) => $cur.trim().isEmpty ? "" : ($cur.length >= $cut ? $cur.substring($cut) : $cur.trimLeft())).join("\\n"); })()';
      case '_qfixed':
        final value = '_qv${_temps++}';
        final digits = '_qd${_temps++}';
        return '(() { final $value = $recv; final $digits = ${arg(0)}; if ($digits < 0) throw RangeError.range($digits, 0, 20, "digits"); return $value.toDouble().toStringAsFixed($digits); })()';
      case '_qpad':
        final value = '_qv${_temps++}';
        final width = '_qw${_temps++}';
        final negative = '_ng${_temps++}';
        final digits = '_qd${_temps++}';
        final room = '_kr${_temps++}';
        final body = '_kb${_temps++}';
        return '(() { final $value = $recv; final $width = ${arg(0)}; if ($width < 0) throw RangeError.range($width, 0, null, "width"); final $negative = $value < 0; final $digits = ($negative ? -$value : $value).toString(); final $room = $negative ? $width - 1 : $width; final $body = $digits.padLeft($room < 0 ? 0 : $room, "0"); return $negative ? "-" + $body : $body; })()';
      case '_qsorted' || '_qsortedBy':
        final returned = model.types[node] ?? 'List<Object>';
        final inner = returned.startsWith('List<') && returned.endsWith('>')
            ? returned.substring(5, returned.length - 1)
            : 'Object';
        final list = 'List<${_dartType(inner)}>.of($recv)';
        final compare = dartName == '_qsortedBy' ? arg(0) : '';
        return '($list..sort($compare))';
      case '_qunique':
        return '$recv.toSet().toList()';
      case '_qflat':
        return '$recv.expand((item) => item).toList()';
      case '_qgroup':
        _useGroup = true;
        return '_qGroup($recv, ${arg(0)})';
      case '_qjoin':
        return '$recv.join()';
      case '_qjoinSep':
        return '$recv.join(${arg(0)})';
      case '_qsubstring':
        final end = node.arguments.length == 2 ? ', ${arg(1)}' : '';
        return '$recv.substring(${arg(0)}$end)';
      default:
        return null;
    }
  }

  /// `expect(actual, matcher)` uses Dart's matchers. Named `reason` and `skip`
  /// stay named. Both sides are read once, in source order.
  String _expect(CallExpression node) {
    _useChecks = true;
    final positional = <String>[];
    final named = <String>[];
    for (final argument in node.arguments) {
      final value = expression(argument.value);
      if (argument.name == null) {
        positional.add(value);
      } else {
        named.add('${argument.name}: $value');
      }
    }
    final helper = model.references[node.callee]?.dartName ?? '_qrun.qExpect';
    return '$helper(${[...positional, ...named].join(', ')})';
  }

  String? _functionValueVariadicList(
      CallExpression node, String Function(int) value) {
    final element = model.functionValueVariadicElements[node];
    if (element == null) return null;
    final pieces = [
      for (final index in model.variadicArguments[node] ?? const <int>[])
        value(index)
    ];
    return '<${_dartType(element)}>[${pieces.join(', ')}]';
  }

  String _nativeInvocation(CallExpression node, String target,
      MemberAccess? member, bool constantContext) {
    final layout = model.nativeArguments[node]!;
    final reordered =
        List.generate(layout.length, (i) => layout[i].$2 != i).any((v) => v);
    String arguments(String Function(int) value) {
      final head = layout
          .map((slot) =>
              '${slot.$1 == null ? '' : '${slot.$1}: '}${value(slot.$2)}')
          .join(', ');
      final tail = _functionValueVariadicList(node, value);
      if (tail == null) return head;
      return [if (head.isNotEmpty) head, tail].join(', ');
    }

    if (!reordered || constantContext) {
      return '$target(${arguments((i) => expression(node.arguments[i].value, constantContext: constantContext))})';
    }
    // Invocation operands remain outside the closure: await stays in its
    // original async scope and a Future result is not accidentally flattened.
    final parameters = <String>[];
    final inputs = <String>[];
    if (model.functionValueCalls.contains(node)) {
      final callable = '_qnf${_temps++}';
      parameters.add('${_dartType(model.types[node.callee]!)} $callable');
      inputs.add(target);
      target = callable;
      member = null;
    }
    if (member != null &&
        model.types[member.object] != 'prefix' &&
        model.references[member.object]?.namespace == null &&
        model.references[member.object]?.classDeclaration == null) {
      final receiver = '_qnr${_temps++}';
      parameters.add('${_dartType(model.types[member.object]!)} $receiver');
      inputs.add(expression(member.object));
      final generic = model.inferredTypeArguments[node];
      final suffix =
          generic == null ? '' : '<${generic.map(_dartType).join(', ')}>';
      target = '$receiver.${member.name}$suffix';
    }
    final values = <String>[];
    for (var i = 0; i < node.arguments.length; i++) {
      final value = '_qna${_temps++}';
      values.add(value);
      parameters.add(
          '${_dartType(model.implicitConversions[node.arguments[i].value]?.resultType ?? model.types[node.arguments[i].value]!)} $value');
      inputs.add(expression(node.arguments[i].value));
    }
    return '((${parameters.join(', ')}) => $target(${arguments((i) => values[i])}))(${inputs.join(', ')})';
  }

  String _packetCall(
      CallExpression node, String target, List<int> order, String returned,
      {required bool gap, int? variadicIndex, bool unionPayloads = false}) {
    final parameters = <String>[
      '${gap ? 'Object' : '$returned Function(List<Object?>, List<bool>)'} \$qPacketTarget'
    ];
    final operands = <String>[target];
    final temps = <String>[];
    for (var i = 0; i < node.arguments.length; i++) {
      final temp = '_qpk${_temps++}';
      temps.add(temp);
      final value = node.arguments[i].value;
      final wrap = unionPayloads ? model.wrapAs.remove(value) : null;
      final rebox = unionPayloads ? model.reboxAs.remove(value) : null;
      final String text;
      try {
        text = value is SpreadElement
            ? expression(value.operand)
            : expression(value);
      } finally {
        if (wrap != null) model.wrapAs[value] = wrap;
        if (rebox != null) model.reboxAs[value] = rebox;
      }
      final operand = value is SpreadElement ? value.operand : value;
      final type = model.implicitConversions[operand]?.resultType ??
          model.types[operand]!;
      parameters.add('${unionPayloads ? 'Object?' : _dartType(type)} $temp');
      operands.add(unionPayloads && _containsUnion(type)
          ? _packUnionWire(type, text)
          : text);
    }
    final inputs = <String>[];
    final present = <String>[];
    for (var i = 0; i < order.length; i++) {
      final index = order[i];
      if (i == variadicIndex) {
        inputs.add(_packetVariadicList(node, temps));
        present.add('true');
      } else if (index < 0) {
        inputs.add('null');
        present.add('false');
      } else {
        inputs.add(temps[index]);
        present.add('true');
      }
    }
    final call = gap
        ? '_\$qudsCallGap<$returned>(\$qPacketTarget, <Object?>[${inputs.join(', ')}], <bool>[${present.join(', ')}])'
        : '\$qPacketTarget(<Object?>[${inputs.join(', ')}], <bool>[${present.join(', ')}])';
    if (gap) _useGap = true;
    final result = returned == 'void' ? call : 'return $call';
    return '((${parameters.join(', ')}) { $result; })(${operands.join(', ')})';
  }

  String _variadicListType(String declared) {
    final rendered = _dartType(declared);
    if (rendered.startsWith('List<') && rendered.endsWith('>')) return rendered;
    return 'List<$rendered>';
  }

  String _packetVariadicList(CallExpression node, List<String> temps) {
    final element =
        _dartType(model.functionValueVariadicElements[node] ?? 'Object?');
    final pieces = <String>[];
    for (final index in model.variadicArguments[node] ?? const <int>[]) {
      final value = node.arguments[index].value;
      pieces.add(value is SpreadElement
          ? (value.nullAware ? '...?${temps[index]}' : '...${temps[index]}')
          : temps[index]);
    }
    return '<$element>[${pieces.join(', ')}]';
  }

  String _providerGapCall(
      CallExpression node,
      String target,
      MemberAccess? member,
      FunctionDeclaration function,
      List<Parameter> parameters,
      List<int> order) {
    final owner = model.providerDefaultMethods[function];
    final gapName = owner == null
        ? providerGapBridgeName(function)
        : providerMethodGapBridgeName(owner, function);
    final typeStart = target.indexOf('<');
    final plain = typeStart < 0 ? target : target.substring(0, typeStart);
    final suffix = typeStart < 0 ? '' : target.substring(typeStart);
    final dot = plain.lastIndexOf('.');
    final prefix = dot < 0 ? '' : plain.substring(0, dot + 1);
    final bridge = '$prefix$gapName$suffix';
    return _packetCall(
        node, bridge, order, _dartType(model.types[node] ?? 'Object?'),
        gap: false);
  }

  String _constructorGapCall(
      CallExpression node, ClassDeclaration type, bool constantContext) {
    final constructor = model.constructorGapDeclarations[node] ??
        type.constructors
            .where((item) => item.name == null && !item.factory)
            .firstOrNull;
    final parent =
        constructor == null ? _synthesizedParentConstructor(type) : null;
    final name = constructor == null
        ? providerSynthesizedConstructorBridgeName(type)
        : providerConstructorBridgeName(type, constructor);
    String owner;
    var suffix = '';
    var source = node.callee;
    if (constructor?.name != null && source is MemberAccess) {
      source = source.object;
    }
    if (source is TypeApplication) {
      owner = expression(source.callee, constantContext: constantContext);
    } else {
      owner = expression(source, constantContext: constantContext);
    }
    final substitution = model.constructorSubstitutions[node];
    if (substitution != null && type.typeParameters.isNotEmpty) {
      suffix =
          '<${type.typeParameters.map((p) => _dartType(substitution[p.name]!)).join(', ')}>';
    } else if (source is TypeApplication) {
      suffix = '<${source.arguments.map(_dartType).join(', ')}>';
    }
    final count = constructor?.parameters.length ??
        (parent?.parameters.length ?? 0) +
            type.fields
                .where((field) =>
                    !field.isStatic &&
                    !field.isEvent &&
                    field.lazyBody == null &&
                    !_isInternalStateField(field))
                .length;
    final order = model.argumentOrder[node] ?? List<int>.filled(count, -1);
    return _packetCall(node, '$owner.$name$suffix', order,
        _dartType(model.types[node] ?? type.name),
        gap: false);
  }

  bool _suspendingArguments(CallExpression node) {
    var suspending = false;
    for (final argument in node.arguments) {
      walkAst(argument.value, (part) {
        if (part is AwaitExpression) suspending = true;
      });
    }
    return suspending;
  }

  String _operandType(Expression value) => _dartType(
      model.implicitConversions[value]?.resultType ?? model.types[value]!);

  String call(CallExpression node, {bool constantContext = false}) {
    final unitCall = model.unitCalls[node];
    if (unitCall != null) {
      final arg = expression(node.arguments.single.value,
          constantContext: constantContext);
      if (unitCall.scale != null) {
        return '${unitCall.unit.name}.${unitCall.scale}($arg)';
      }
      return unitCall.unit.isInt
          ? '${unitCall.unit.name}($arg)'
          : '${unitCall.unit.name}(($arg).toDouble())';
    }
    final source = node.callee is TypeApplication
        ? (node.callee as TypeApplication).callee
        : node.callee;
    if (!constantContext &&
        source is MemberAccess &&
        source.nullAware &&
        model.references[node.callee]?.function != null &&
        !node.arguments.any((argument) => _isHole(argument.value)) &&
        _nullAwareCalls.add(node)) {
      // Pattern capture preserves exactly-once receiver evaluation without
      // moving await into another function or eagerly evaluating null operands.
      final receiver = expression(source.object);
      final name = '\$qCallReceiver${_temps++}';
      final previous = _callReceiverNames[source.object];
      _callReceiverNames[source.object] = name;
      try {
        final invocation = call(node);
        return '(switch ($receiver) { final $name? => $invocation, _ => null })';
      } finally {
        if (previous == null) {
          _callReceiverNames.remove(source.object);
        } else {
          _callReceiverNames[source.object] = previous;
        }
        _nullAwareCalls.remove(node);
      }
    }
    final unionFunction = model.references[node.callee]?.function;
    if (unionFunction != null && _usesUnionBridge(unionFunction)) {
      if (node.arguments.any((argument) => _isHole(argument.value))) {
        return _emitUnionPartial(node, unionFunction);
      }
      final type = model.types[node]!;
      final isAsync = unionFunction.isAsync;
      final innerRet = _unwrapAsyncType(type, isAsync);
      final hasUnionRet = _containsUnion(innerRet);
      final bridgeRet = isAsync
          ? (hasUnionRet
              ? 'Future<${_unionWireType(innerRet)}>'
              : _dartType(type))
          : (hasUnionRet ? _unionWireType(innerRet) : _dartType(type));
      final unionTypeArgs = node.callee is TypeApplication
          ? (node.callee as TypeApplication).arguments
          : model.inferredTypeArguments[node];
      final result = _packetCall(
          node,
          _unionTarget(node.callee, unionFunction, typeArgs: unionTypeArgs),
          [
            for (final p in packetSlots(unionFunction.parameters))
              (model.argumentOrder[node] ??
                  const <int>[])[unionFunction.parameters.indexOf(p)]
          ],
          bridgeRet,
          gap: false,
          unionPayloads: true);
      if (!hasUnionRet) return result;
      return isAsync
          ? '($result).then((_quv) => ${_unpackUnionWire(innerRet, '_quv', fromObject: false)})'
          : _unpackUnionWire(type, result, fromObject: false);
    }
    if (model.packetValueCalls.contains(node)) {
      return _packetCall(
          node,
          expression(node.callee),
          model.argumentOrder[node] ?? const <int>[],
          _dartType(model.types[node] ?? 'Object?'),
          gap: false,
          variadicIndex: model.functionValueVariadicIndex[node]);
    }
    if (model.functionValueGapCalls.contains(node)) {
      return _packetCall(
          node,
          expression(node.callee),
          model.argumentOrder[node] ?? const <int>[],
          _dartType(model.types[node] ?? 'Object?'),
          gap: true);
    }
    if (model.constructorGapTargets[node] case final type?
        when !constantContext) {
      return _constructorGapCall(node, type, constantContext);
    }
    if (model.functionValueCalls.contains(node)) {
      final base = expression(node.callee);
      final wrapped = node.callee is Identifier ? base : '($base)';
      final inferred = node.callee is TypeApplication
          ? null
          : model.inferredTypeArguments[node];
      final target = inferred == null || inferred.isEmpty
          ? wrapped
          : '$wrapped<${inferred.map(_dartType).join(', ')}>';
      return _nativeInvocation(node, target, null, constantContext);
    }
    if (model.references[node.callee] == null) {
      final callee = expression(node.callee, constantContext: constantContext);
      final arguments = node.arguments.map((argument) {
        final value =
            expression(argument.value, constantContext: constantContext);
        return argument.name == null ? value : '${argument.name}: $value';
      }).join(', ');
      return '($callee)($arguments)';
    }
    final targetSymbol = model.references[node.callee]!;
    if (targetSymbol.name == 'ConversionError' &&
        targetSymbol.function == null) {
      _requireReadonlyRuntime();
      return '$_readonlyRuntime.ConversionError(${expression(node.arguments.single.value)})';
    }
    if (targetSymbol.library == 'check') _useChecks = true;
    if (targetSymbol.name == 'missing') _useOptional = true;
    if (targetSymbol.library == 'check' &&
        (targetSymbol.name == 'expect' || targetSymbol.name == 'expectLater')) {
      return _expect(node);
    }
    if (targetSymbol.library == 'check' &&
        (targetSymbol.name == 'isA' || targetSymbol.name == 'isSorted') &&
        node.callee is TypeApplication) {
      final types =
          (node.callee as TypeApplication).arguments.map(_dartType).join(', ');
      return '${targetSymbol.dartName}<$types>()';
    }
    if (targetSymbol.name == 'present') {
      _useOptional = true;
      return 'Optional.present(${expression(node.arguments.single.value, constantContext: constantContext)})';
    }
    if (targetSymbol.name == 'Ok' || targetSymbol.name == 'Error') {
      _useResult = true;
      final value = expression(node.arguments.single.value,
          constantContext: constantContext);
      final type = model.types[node] ?? 'Result<Object, Object>';
      final inner = type.startsWith('Result<')
          ? type.substring(7, type.length - 1)
          : 'Object, Object';
      final splitAt = inner.indexOf(',');
      final success = inner.substring(0, splitAt).trim();
      final error = inner.substring(splitAt + 1).trim();
      return '${targetSymbol.name}<$success, $error>($value)';
    }
    if (targetSymbol.classDeclaration != null) {
      if (targetSymbol.classDeclaration!.kind == 'extensionType') {
        final value = node.arguments.isEmpty
            ? ''
            : expression(node.arguments.first.value,
                constantContext: constantContext);
        final checked = targetSymbol.classDeclaration!.requirements.isNotEmpty;
        final ctor = model.constants.containsKey(node) && checked
            ? '${targetSymbol.name}._'
            : targetSymbol.name;
        return '$ctor($value)';
      }
      final fields = targetSymbol.classCase?.fields ??
          [
            ..._inherited(targetSymbol.classDeclaration!).where((field) =>
                !field.isStatic &&
                !field.isEvent &&
                field.lazyBody == null &&
                !_isInternalStateField(field)),
            ...targetSymbol.classDeclaration!.fields.where((field) =>
                !field.isStatic &&
                !field.isEvent &&
                field.lazyBody == null &&
                !_isInternalStateField(field))
          ];
      final declared = targetSymbol.classDeclaration!.name;
      final ctor = targetSymbol.classCase?.name ??
          (targetSymbol.dartName.contains('.')
              ? targetSymbol.dartName
              : declared);
      final order = model.argumentOrder[node] ?? const <int>[];
      final ctorSplats = model.recordSplats[node];
      final ctorSplatArgs = model.recordSplatArgs[node];
      final hasCtorSplats = ctorSplats != null && ctorSplats.isNotEmpty;
      final rendered = _constructed(node, ctor);
      if (node.arguments.length <= 1 && !hasCtorSplats) {
        final parts = <String>[];
        for (var i = 0; i < fields.length && i < order.length; i++) {
          final index = order[i];
          if (index < 0) continue;
          parts.add(
              '${fields[i].name}: ${expression(node.arguments[index].value, constantContext: constantContext)}');
        }
        return '$rendered(${parts.join(', ')})';
      }
      if (constantContext) {
        final parts = <String>[];
        for (var i = 0; i < fields.length && i < order.length; i++) {
          final index = order[i];
          final splat = ctorSplats?[i];
          if (splat != null) {
            final sp = node.arguments[splat.$1].value as SpreadElement;
            parts.add(
                '${fields[i].name}: (${expression(sp.operand, constantContext: true)}).${splat.$2}');
          } else if (index >= 0) {
            parts.add(
                '${fields[i].name}: ${expression(node.arguments[index].value, constantContext: true)}');
          }
        }
        return '$rendered(${parts.join(', ')})';
      }
      final declarations = <String>[];
      final capture = _suspendingArguments(node);
      final formals = <String>[];
      final inputs = <String>[];
      final named = <String>[];
      for (var i = 0; i < node.arguments.length; i++) {
        final argExpr = (ctorSplatArgs?.contains(i) ?? false) &&
                node.arguments[i].value is SpreadElement
            ? (node.arguments[i].value as SpreadElement).operand
            : node.arguments[i].value;
        if (capture) {
          formals.add('${_operandType(argExpr)} _qa$i');
          inputs.add(expression(argExpr));
        } else {
          declarations.add(
              'final _qa$i = ${expression(argExpr, constantContext: constantContext)};');
        }
      }
      for (var i = 0; i < fields.length && i < order.length; i++) {
        final index = order[i];
        final splat = ctorSplats?[i];
        if (splat != null) {
          named.add('${fields[i].name}: _qa${splat.$1}.${splat.$2}');
        } else if (index >= 0) {
          named.add('${fields[i].name}: _qa$index');
        }
      }
      return capture
          ? '((${formals.join(', ')}) => $rendered(${named.join(', ')}))(${inputs.join(', ')})'
          : '(() { ${declarations.join(' ')} return $rendered(${named.join(', ')}); })()';
    }
    final sourceCallee = node.callee is TypeApplication
        ? (node.callee as TypeApplication).callee
        : node.callee;
    final member = sourceCallee is MemberAccess ? sourceCallee : null;
    if (member != null && targetSymbol.dartName.startsWith('_q')) {
      final lowered = _lowerCollection(node, member, targetSymbol.dartName,
          constantContext: constantContext);
      if (lowered != null) return lowered;
    }
    if (member != null &&
        member.name == 'copyWith' &&
        !targetSymbol.external &&
        targetSymbol.function == null &&
        targetSymbol.classDeclaration == null) {
      _useOptional = true;
      final args = node.arguments
          .map((argument) =>
              '${argument.name}: ${expression(argument.value, constantContext: constantContext)}')
          .join(', ');
      return '${expression(member.object, constantContext: constantContext)}.copyWith($args)';
    }
    final constructed = targetSymbol.nativeConstructor &&
            (node.callee is Identifier ||
                node.callee is TypeApplication &&
                    (node.callee as TypeApplication).callee is Identifier)
        ? _dartType(model.types[node]!)
        : _constructed(node, targetSymbol.name);
    final inheritedStatic =
        member == null ? null : model.staticValueOwners[member];
    final memberReceiver = member == null
        ? ''
        : () {
            final base = inheritedStatic == null
                ? expression(member.object, constantContext: constantContext)
                : _dartType(inheritedStatic);
            final cast = model.intersectionCasts[member];
            return cast == null ? base : '($base as ${_dartType(cast)})';
          }();
    var target = member != null
        ? '$memberReceiver.${model.references[member]?.dartName ?? member.name}'
        : node.callee is Identifier &&
                model.implicitThis.contains(node.callee as Identifier)
            ? 'this.${targetSymbol.dartName}'
            : constructed != targetSymbol.name &&
                    (node.callee is Identifier ||
                        node.callee is TypeApplication)
                ? constructed
                : targetSymbol.dartName;
    if (targetSymbol.nativeConstructor &&
        member != null &&
        model.references[member.object]?.type != 'prefix') {
      if (member.object is! TypeApplication &&
          model.inferredTypeArguments[node] != null) {
        final args =
            model.inferredTypeArguments[node]!.map(_dartType).join(', ');
        target =
            '${expression(member.object, constantContext: constantContext)}<$args>.${model.references[member]?.dartName ?? member.name}';
      }
    } else if (node.callee case TypeApplication applied) {
      final original = model.references[applied.callee];
      final explicitQudsConstructor =
          original?.classDeclaration != null && targetSymbol.function != null;
      if (explicitQudsConstructor) {
        target = member == null
            ? original!.dartName
            : '${expression(member.object, constantContext: constantContext)}.${original!.classDeclaration!.name}';
      }
      if (explicitQudsConstructor ||
          original?.function != null && original?.classDeclaration == null ||
          targetSymbol.external &&
              model.nativeArguments.containsKey(node) &&
              (!targetSymbol.nativeConstructor || member != null)) {
        target += '<${applied.arguments.map(_dartType).join(', ')}>';
      }
    } else if (model.inferredTypeArguments[node] case final arguments?) {
      if (!targetSymbol.nativeConstructor || member != null) {
        target += '<${arguments.map(_dartType).join(', ')}>';
      }
    }
    if ((targetSymbol.dartName == 'min' || targetSymbol.dartName == 'max') &&
        !targetSymbol.external &&
        targetSymbol.function == null) {
      final left = '_qa${_temps++}';
      final right = '_qb${_temps++}';
      final op = targetSymbol.dartName == 'min' ? '<=' : '>=';
      return '(() { final $left = ${expression(node.arguments[0].value, constantContext: constantContext)}; final $right = ${expression(node.arguments[1].value, constantContext: constantContext)}; return $left $op $right ? $left : $right; })()';
    }
    if (targetSymbol.dartName == 'range' && !targetSymbol.external) {
      final integer = model.types[node] == 'Range<int>';
      if (integer) {
        _useRange = true;
      } else {
        _useNumRange = true;
      }
      final helper = integer ? '_qRange' : '_qNumRange';
      if (node.arguments.length == 1) {
        return '$helper(0, ${expression(node.arguments.single.value, constantContext: constantContext)}, true)';
      }
      return '$helper(${expression(node.arguments[0].value, constantContext: constantContext)}, ${expression(node.arguments[1].value, constantContext: constantContext)}, true)';
    }
    if (targetSymbol.external) {
      if (model.nativeArguments.containsKey(node)) {
        return _nativeInvocation(node, target, member, constantContext);
      }
      final parts = [
        for (final argument in node.arguments)
          argument.name == null
              ? expression(argument.value, constantContext: constantContext)
              : '${argument.name}: ${expression(argument.value, constantContext: constantContext)}'
      ];
      return '$target(${parts.join(', ')})';
    }
    final parameters = targetSymbol.function?.parameters ?? const <Parameter>[];
    final providerFunction = targetSymbol.function;
    final providerOrder = model.argumentOrder[node];
    if (!constantContext &&
        model.providerGapCalls.contains(node) &&
        providerFunction != null &&
        providerOrder != null) {
      return _providerGapCall(
          node, target, member, providerFunction, parameters, providerOrder);
    }
    if (!constantContext &&
        providerFunction != null &&
        (model.providerDefaultFunctions.contains(providerFunction) ||
            model.providerDefaultMethods.containsKey(providerFunction)) &&
        providerOrder != null &&
        !parameters.asMap().entries.any((entry) =>
            entry.value.kind == ParameterKind.optionalPositional &&
            providerOrder[entry.key] == -1 &&
            providerOrder.skip(entry.key + 1).any((index) => index >= 0)) &&
        (providerOrder.contains(-1) ||
            (model.providerDefaultMethods.containsKey(providerFunction) &&
                member?.nullAware == true)) &&
        !node.arguments.any((argument) => _isHole(argument.value))) {
      // Capture all written arguments in source order before the provider
      // resolves omitted defaults. Its private symbols never enter this scope.
      final supplied = <String>[];
      final resolved = <String>[];
      final capture = _suspendingArguments(node);
      final formals = <String>[];
      final inputs = <String>[];
      final methodOwner = model.providerDefaultMethods[providerFunction];
      String? methodReceiver;
      if (methodOwner != null && !providerFunction.isStatic && member != null) {
        methodReceiver = '_qreceiver${_temps++}';
        if (capture) {
          final type = _nullAwareCalls.contains(node)
              ? nonNullableType(model.types[member.object]!)
              : model.types[member.object]!;
          formals.add('${_dartType(type)} $methodReceiver');
          inputs.add(expression(member.object));
        } else {
          resolved.add('final $methodReceiver = ${expression(member.object)};');
        }
        if (member.nullAware && !_nullAwareCalls.contains(node)) {
          resolved.add('if ($methodReceiver == null) return null;');
        }
      }
      final bridgeSplats = model.recordSplats[node];
      final bridgeSplatArgs = model.recordSplatArgs[node];
      for (var i = 0; i < node.arguments.length; i++) {
        final temporary = '_qprovided${_temps++}';
        supplied.add(temporary);
        final argExpr = (bridgeSplatArgs?.contains(i) ?? false) &&
                node.arguments[i].value is SpreadElement
            ? (node.arguments[i].value as SpreadElement).operand
            : node.arguments[i].value;
        if (capture) {
          formals.add('${_operandType(argExpr)} $temporary');
          inputs.add(expression(argExpr));
        } else {
          resolved.add('final $temporary = ${expression(argExpr)};');
        }
      }
      final passed = <String>[];
      for (var i = 0; i < parameters.length; i++) {
        final index = providerOrder[i];
        final splat = bridgeSplats?[i];
        if (splat != null) {
          passed.add(
              '${parameters[i].isNamed ? '${parameters[i].name}: ' : ''}${supplied[splat.$1]}.${splat.$2}');
        } else if (index >= 0) {
          passed.add(
              '${parameters[i].isNamed ? '${parameters[i].name}: ' : ''}${supplied[index]}');
        }
      }
      final typeStart = target.indexOf('<');
      final plain = typeStart < 0 ? target : target.substring(0, typeStart);
      final typeArguments = node.callee is TypeApplication
          ? (node.callee as TypeApplication).arguments
          : model.inferredTypeArguments[node];
      final suffix = typeArguments == null
          ? ''
          : '<${typeArguments.map(_dartType).join(', ')}>';
      final dot = plain.lastIndexOf('.');
      final receiverPrefix = methodReceiver == null
          ? (dot < 0 ? '' : plain.substring(0, dot + 1))
          : '$methodReceiver.';
      final bridgeName = methodOwner == null
          ? providerDefaultBridgeName(providerFunction)
          : providerMethodDefaultBridgeName(methodOwner, providerFunction);
      final bridge = '$receiverPrefix$bridgeName$suffix';
      final invoke = '$bridge(${passed.join(', ')})';
      final body =
          '${resolved.join(' ')} ${targetSymbol.type == 'void' ? '' : 'return '}$invoke;';
      return capture
          ? '((${formals.join(', ')}) { $body })(${inputs.join(', ')})'
          : '(() { $body })()';
    }
    final variadic = parameters.indexWhere((parameter) => parameter.variadic);
    if (variadic >= 0) {
      final order = model.argumentOrder[node] ?? const <int>[];
      final fixed = <String>[];
      for (var i = 0; i < variadic; i++) {
        final index = i < order.length ? order[i] : -1;
        if (index >= 0) {
          fixed.add(expression(node.arguments[index].value,
              constantContext: constantContext));
        }
      }
      final pieces = <String>[];
      for (final index in model.variadicArguments[node] ?? const <int>[]) {
        final value = node.arguments[index].value;
        if (value is SpreadElement) {
          final text =
              expression(value.operand, constantContext: constantContext);
          pieces.add(value.nullAware ? '...?$text' : '...$text');
        } else {
          pieces.add(expression(value, constantContext: constantContext));
        }
      }
      final list =
          '<${_dartType(model.instantiatedParameterTypes[node]?[variadic] ?? parameters[variadic].type)}>[${pieces.join(', ')}]';
      return '$target(${[...fixed, list].join(', ')})';
    }
    final order = model.argumentOrder[node];
    final splats = model.recordSplats[node];
    final splatArgs = model.recordSplatArgs[node];
    final holes = node.arguments.where((a) => _isHole(a.value)).length;
    final simple = holes == 0 &&
        (splats == null || splats.isEmpty) &&
        (order == null || !order.contains(-1)) &&
        node.arguments.every((a) => a.name == null);
    if (simple) {
      return '$target(${node.arguments.map((a) => expression(a.value, constantContext: constantContext)).join(', ')})';
    }
    if (constantContext && holes == 0) {
      final values = <String>[];
      final arranged = order ?? List.generate(parameters.length, (i) => i);
      for (var i = 0; i < arranged.length; i++) {
        final index = arranged[i];
        final splat = splats?[i];
        if (splat != null) {
          final sp = node.arguments[splat.$1].value as SpreadElement;
          values.add(
              '(${expression(sp.operand, constantContext: true)}).${splat.$2}');
        } else if (index >= 0) {
          values.add(
              expression(node.arguments[index].value, constantContext: true));
        } else if (i < parameters.length &&
            parameters[i].defaultValue != null) {
          values.add(
              expression(parameters[i].defaultValue!, constantContext: true));
        }
      }
      return '$target(${values.join(', ')})';
    }
    // Evaluate written arguments exactly once, left to right, before arranging
    // them in declaration order for Dart's positional ABI.
    final declarations = <String>[];
    final capture = holes == 0 && _suspendingArguments(node);
    final formals = <String>[];
    final inputs = <String>[];
    String? defaultReceiver;
    if (member != null &&
        targetSymbol.function?.isStatic == false &&
        model.types[member.object] != 'prefix' &&
        model.references[member.object]?.namespace == null &&
        model.references[member.object]?.classDeclaration == null) {
      final receiver = '_qr${_temps++}';
      if (capture) {
        final type = _nullAwareCalls.contains(node)
            ? nonNullableType(model.types[member.object]!)
            : model.types[member.object]!;
        formals.add('${_dartType(type)} $receiver');
        inputs.add(expression(member.object));
      } else {
        declarations.add(
            'final $receiver = ${expression(member.object, constantContext: constantContext)};');
      }
      final method = model.references[member]?.dartName ?? member.name;
      final typeArguments = node.callee is TypeApplication
          ? (node.callee as TypeApplication).arguments
          : model.inferredTypeArguments[node];
      final suffix = typeArguments == null
          ? ''
          : '<${typeArguments.map(_dartType).join(', ')}>';
      target = '$receiver.$method$suffix';
      defaultReceiver = receiver;
    }
    final values = <String>[];
    final holeNames = <String>[];
    final holeTypes = <String>[];
    final subst = <String, String>{};
    for (var i = 0; i < node.arguments.length; i++) {
      if (_isHole(node.arguments[i].value)) continue;
      final argExpr = (splatArgs?.contains(i) ?? false) &&
              node.arguments[i].value is SpreadElement
          ? (node.arguments[i].value as SpreadElement).operand
          : node.arguments[i].value;
      if (capture) {
        formals.add('${_operandType(argExpr)} _qa$i');
        inputs.add(expression(argExpr));
      } else {
        declarations.add(
            'final _qa$i = ${expression(argExpr, constantContext: constantContext)};');
      }
    }
    final arranged = order ?? List.generate(node.arguments.length, (i) => i);
    for (var i = 0; i < arranged.length; i++) {
      final index = arranged[i];
      final splat = splats?[i];
      if (splat != null) {
        final val = '_qa${splat.$1}.${splat.$2}';
        values.add(val);
        if (i < parameters.length) {
          subst[model.declarations[parameters[i]]!.dartName] = val;
        }
      } else if (index >= 0 && !_isHole(node.arguments[index].value)) {
        values.add('_qa$index');
        if (i < parameters.length) {
          subst[model.declarations[parameters[i]]!.dartName] = '_qa$index';
        }
      } else if (index >= 0 && _isHole(node.arguments[index].value)) {
        final hole = '_qh${holeNames.length}';
        holeNames.add(hole);
        holeTypes.add(i < parameters.length
            ? (model.instantiatedParameterTypes[node]?[i] ?? parameters[i].type)
            : 'Object');
        values.add(hole);
      } else if (i < parameters.length && parameters[i].defaultValue != null) {
        final saved = _names;
        _names = subst;
        final savedReceiver = _defaultReceiver;
        _defaultReceiver = defaultReceiver ?? savedReceiver;
        final savedBindings = _interfaceTypeBindings;
        final substitution = model.constructorSubstitutions[node];
        if (substitution != null) {
          _interfaceTypeBindings = {..._interfaceTypeBindings, ...substitution};
        }
        late String value;
        try {
          value = expression(parameters[i].defaultValue!);
        } finally {
          _names = saved;
          _defaultReceiver = savedReceiver;
          _interfaceTypeBindings = savedBindings;
        }
        declarations.add('final _qd$i = $value;');
        values.add('_qd$i');
        subst[model.declarations[parameters[i]]!.dartName] = '_qd$i';
      }
    }
    final invocation = '$target(${values.join(', ')})';
    final returnsVoid = targetSymbol.type == 'void';
    final body = returnsVoid ? '$invocation;' : 'return $invocation;';
    if (holeNames.isNotEmpty) {
      final signature = [
        for (var i = 0; i < holeNames.length; i++)
          '${holeTypes[i]} ${holeNames[i]}'
      ].join(', ');
      return '(($signature) { ${declarations.join(' ')} $body })';
    }
    return capture
        ? '((${formals.join(', ')}) { ${declarations.join(' ')} $body })(${inputs.join(', ')})'
        : '(() { ${declarations.join(' ')} $body })()';
  }

  bool _isHole(Expression node) => node is Identifier && node.name == '_';

  bool _containsDoReturn(List<Statement> body) {
    for (final statement in body) {
      if (_doReturns(statement)) return true;
    }
    return false;
  }

  bool _doReturns(Statement node) => switch (node) {
        IfStatement() =>
          node.thenBody.any(_doReturns) || node.elseBody.any(_doReturns),
        ForStatement() =>
          node.body.any(_doReturns) || node.elseBody.any(_doReturns),
        WhileStatement() =>
          node.body.any(_doReturns) || node.elseBody.any(_doReturns),
        GuardedStatement() => _doReturns(node.statement),
        IfCaseStatement() =>
          node.body.any(_doReturns) || node.elseBody.any(_doReturns),
        IfLetStatement() =>
          node.thenBody.any(_doReturns) || node.elseBody.any(_doReturns),
        WhenStatement() => node.body.any(_doReturns),
        UsingStatement() => node.body.any(_doReturns),
        LockStatement() => node.body.any(_doReturns),
        RepeatStatement() =>
          node.body.any(_doReturns) || node.elseBody.any(_doReturns),
        CForStatement() =>
          node.body.any(_doReturns) || node.elseBody.any(_doReturns),
        LabelStatement() => _doReturns(node.statement),
        MatchStatement() => node.arms.any((arm) => arm.body.any(_doReturns)),
        DestructureStatement() =>
          node.elseBody != null && node.elseBody!.any(_doReturns),
        GuardStatement() => node.elseBody.any(_doReturns),
        ExpressionStatement() => _exprReturns(node.expression),
        Binding() => _exprReturns(node.value),
        ReturnStatement() => node.value != null && _exprReturns(node.value!),
        _ => false,
      };

  String _negatedCondition(Expression cond) {
    if (cond is UnaryExpression && cond.operator == 'not') {
      return expression(cond.operand);
    }
    if (cond is BinaryExpression &&
        (cond.operator == '!=' || cond.operator == '==') &&
        ((cond.right is Literal && (cond.right as Literal).value == null) ||
            (cond.left is Literal && (cond.left as Literal).value == null))) {
      final op = cond.operator == '!=' ? '==' : '!=';
      return '${expression(cond.left)} $op ${expression(cond.right)}';
    }
    if (cond is TypeTestExpression &&
        (cond.operator == 'is' || cond.operator == 'is!')) {
      final rawType = model.types[cond.operand];
      final resolvedType = rawType == null ? null : _resolveType(rawType);
      if (!(resolvedType?.contains(' | ') ?? false)) {
        final op = cond.operator == 'is!' ? 'is' : 'is!';
        return '${expression(cond.operand)} $op ${_dartType(cond.type)}';
      }
    }
    return '!(${expression(cond)})';
  }

  bool _exprReturns(Expression node) {
    if (node is DoExpression) return _containsFunctionReturn(node.body);
    if (node is LoopExpression) return _loopReturns(node.loop);
    if (node is WhereExpression) return _exprReturns(node.value);
    if (node is RetryExpression) {
      return (node.bodyExpr != null && _exprReturns(node.bodyExpr!)) ||
          (node.bodyStmts != null && _containsFunctionReturn(node.bodyStmts!));
    }
    if (node is TimeoutExpression) {
      return (node.bodyExpr != null && _exprReturns(node.bodyExpr!)) ||
          (node.bodyStmts != null &&
              _containsFunctionReturn(node.bodyStmts!)) ||
          (node.fallbackExpr != null && _exprReturns(node.fallbackExpr!)) ||
          (node.fallbackStmts != null &&
              _containsFunctionReturn(node.fallbackStmts!));
    }
    return false;
  }

  bool _loopReturns(Statement node) {
    final body = switch (node) {
      ForStatement() => node.body,
      WhileStatement() => node.body,
      RepeatStatement() => node.body,
      CForStatement() => node.body,
      _ => const <Statement>[],
    };
    return _containsFunctionReturn(body);
  }

  bool _containsFunctionReturn(List<Statement> body) =>
      body.any(_functionReturns);

  bool _functionReturns(Statement node) => switch (node) {
        ReturnStatement() => true,
        IfStatement() => node.thenBody.any(_functionReturns) ||
            node.elseBody.any(_functionReturns),
        ForStatement() => node.body.any(_functionReturns) ||
            node.elseBody.any(_functionReturns),
        WhileStatement() => node.body.any(_functionReturns) ||
            node.elseBody.any(_functionReturns),
        RepeatStatement() => node.body.any(_functionReturns),
        CForStatement() => node.body.any(_functionReturns),
        GuardedStatement() => _functionReturns(node.statement),
        LabelStatement() => _functionReturns(node.statement),
        MatchStatement() =>
          node.arms.any((arm) => arm.body.any(_functionReturns)),
        _ => false,
      };

  void _beginLoop(List<Statement> elseBody) {
    final label = _pendingLabel;
    _pendingLabel = null;
    final braced = label != null && elseBody.isNotEmpty;
    if (braced) {
      line('$label: {');
      _depth++;
    } else if (label != null) {
      line('$label:');
    }
    String? hit;
    if (elseBody.isNotEmpty) {
      hit = '_qHit${_temps++}';
      line('var $hit = false;');
    }
    _emitLoops.add(_LoopEmit(hit, label, braced));
  }

  void _emitTry(TryStatement node) {
    final flag = node.elseBody.isEmpty ? null : '_qe${_temps++}';
    if (flag != null) line('var $flag = true;');
    final wrap = flag != null && node.finallyBody.isNotEmpty;
    if (wrap) {
      line('try {');
      _depth++;
    }
    line('try {');
    _depth++;
    statements(node.body);
    _depth--;
    for (final clause in node.catches) {
      final caught = model.declarations[clause]!;
      final trace = model.traces[clause];
      final names = trace == null
          ? caught.dartName
          : '${caught.dartName}, ${trace.dartName}';
      line(clause.type == null
          ? '} catch ($names) {'
          : '} on ${_dartType(clause.type!)} catch ($names) {');
      _depth++;
      if (flag != null) line('$flag = false;');
      statements(clause.body);
      _depth--;
    }
    if (flag == null && node.finallyBody.isNotEmpty) {
      line('} finally {');
      _depth++;
      statements(node.finallyBody);
      _depth--;
      line('}');
      return;
    }
    line('}');
    if (flag != null) {
      line('if ($flag) {');
      _depth++;
      statements(node.elseBody);
      _depth--;
      line('}');
    }
    if (wrap) {
      _depth--;
      line('} finally {');
      _depth++;
      statements(node.finallyBody);
      _depth--;
      line('}');
    }
  }

  void _endLoop(List<Statement> elseBody) {
    final frame = _emitLoops.removeLast();
    if (elseBody.isNotEmpty) {
      line('if (!${frame.hit}) {');
      _depth++;
      statements(elseBody);
      _depth--;
      line('}');
    }
    if (frame.braced) {
      _depth--;
      line('}');
    }
  }

  void _markBreak(String? label) {
    if (label == null) {
      if (_emitLoops.isNotEmpty && _emitLoops.last.hit != null) {
        line('${_emitLoops.last.hit} = true;');
      }
      return;
    }
    for (var i = _emitLoops.length - 1; i >= 0; i--) {
      final frame = _emitLoops[i];
      if (frame.label != label) continue;
      if (frame.hit != null) line('${frame.hit} = true;');
      return;
    }
  }

  void _emitGuarded(GuardedStatement node) {
    final binding =
        node.statement is Binding ? node.statement as Binding : null;
    final hoisted = binding != null &&
        node.alternate != null &&
        !model.assignments.contains(binding);
    if (hoisted) {
      final symbol = model.declarations[binding]!;
      final modifier = symbol.mutable ? '' : 'final ';
      line('$modifier${_dartType(symbol.type)} ${symbol.dartName};');
    }
    void emitChosen(Expression? replacement) {
      if (hoisted) {
        final symbol = model.declarations[binding]!;
        final target = symbol.field ? 'this.${symbol.dartName}' : _cell(symbol);
        final value = replacement ?? binding.value;
        line('$target ${binding.operator} ${expression(value)};');
        return;
      }
      if (replacement != null) {
        _replace = _slot(node.statement);
        _replaceWith = replacement;
      }
      statement(node.statement);
      _replace = null;
      _replaceWith = null;
    }

    void emitBody() {
      emitChosen(null);
      if (node.alternate == null) return;
      _depth--;
      line('} else {');
      _depth++;
      emitChosen(node.alternate);
    }

    if (node.letName != null) {
      final bound = model.declarations[node]!;
      final temp = '_qn${_temps++}';
      _usePresent = true;
      line('final $temp = ${expression(node.condition)};');
      line('if (_qPresent($temp)) {');
      _depth++;
      line(
          'final ${_dartType(bound.type)} ${bound.dartName} = _qSome<${_dartType(bound.type)}>($temp);');
      emitBody();
      _depth--;
      line('}');
      return;
    }
    if (node.pattern != null) {
      _openPattern('if', node.condition, node.pattern!);
      _depth++;
      emitBody();
      _depth--;
      line('}');
      return;
    }
    line('if (${expression(node.condition, opaqueBool: true)}) {');
    _depth++;
    emitBody();
    _depth--;
    line('}');
  }

  Expression? _slot(Statement statement) => switch (statement) {
        ReturnStatement(:final value) => value,
        Binding(:final value) => value,
        IndexAssignment(:final value) => value,
        MemberAssignment(:final value) => value,
        ThrowStatement(:final value) => value,
        YieldStatement(:final value) => value,
        ResultStatement(:final value) => value,
        ExpressionStatement(:final expression) => _callSlot(expression),
        _ => null,
      };

  Expression? _callSlot(Expression expression) {
    if (expression is! CallExpression || expression.arguments.length != 1) {
      return null;
    }
    final argument = expression.arguments.single;
    if (argument.name != null || argument.value is SpreadElement) return null;
    return argument.value;
  }

  String _loopValue(LoopExpression node) {
    final saved = _inDo;
    _inDo = true;
    final (body, bodyMappings) = _captureBlockWithMappings(() {
      statement(node.loop);
      if (node.fallback != null) {
        line('return ${expression(node.fallback!)};');
      } else {
        line('return null;');
      }
    });
    _inDo = saved;
    _recordNestedMappings(1, bodyMappings);
    return '(() {\n$body})()';
  }

  String _where(WhereExpression node) {
    final body = _captureBlock(() {
      for (final binding in node.bindings) {
        statement(binding);
      }
      line('return ${expression(node.value)};');
    });
    return '(() {\n$body})()';
  }

  (String, List<(int, SourceSpan)>) _captureBlockWithMappings(
      void Function() emit) {
    final saved = _redirect;
    final savedMappings = _redirectMappings;
    final savedLine = _redirectLine;
    final savedSpan = _span;
    final buffer = StringBuffer();
    final captured = <(int, SourceSpan)>[];
    _redirect = buffer;
    _redirectMappings = captured;
    _redirectLine = 0;
    emit();
    _redirect = saved;
    _redirectMappings = savedMappings;
    _redirectLine = savedLine;
    _span = savedSpan;
    return (buffer.toString(), captured);
  }

  void _recordNestedMappings(int lineOffset, List<(int, SourceSpan)> nested) {
    for (final entry in nested) {
      _exprMappings.add((lineOffset + entry.$1, entry.$2));
    }
  }

  String _captureBlock(void Function() emit) =>
      _captureBlockWithMappings(emit).$1;

  String _do(DoExpression node) {
    final saved = _inDo;
    _inDo = true;
    final (body, bodyMappings) = _captureBlockWithMappings(() {
      for (final statement in node.body) {
        this.statement(statement);
      }
    });
    _inDo = saved;
    _recordNestedMappings(1, bodyMappings);
    return '(() {\n$body})()';
  }

  (String, List<(int, SourceSpan)>) _retryTimeoutBodyWithMappings(
    Expression? bodyExpr,
    List<Statement>? bodyStmts, {
    required bool isVoid,
    required bool trailingReturn,
  }) {
    final saved = _inDo;
    _inDo = true;
    final result = _captureBlockWithMappings(() {
      if (bodyExpr != null) {
        final savedSpan = _span;
        _span = bodyExpr.span;
        if (isVoid) {
          line('${expression(bodyExpr)};');
          _span = null;
          if (trailingReturn) line('return;');
        } else {
          line('return ${expression(bodyExpr)};');
        }
        _span = savedSpan;
      } else {
        for (final stmt in bodyStmts!) {
          statement(stmt);
        }
        if (isVoid && trailingReturn) {
          final savedSpan = _span;
          _span = null;
          line('return;');
          _span = savedSpan;
        }
      }
    });
    _inDo = saved;
    return result;
  }

  String _retryTimeoutBody(
    Expression? bodyExpr,
    List<Statement>? bodyStmts, {
    required bool isVoid,
    required bool trailingReturn,
  }) =>
      _retryTimeoutBodyWithMappings(
        bodyExpr,
        bodyStmts,
        isVoid: isVoid,
        trailingReturn: trailingReturn,
      ).$1;

  String _retry(RetryExpression node) {
    final isAsync = model.asyncRetries.contains(node);
    final resultType = model.types[node] ?? 'dynamic';
    final isVoid = resultType == 'void';
    final attemptsVar = '_qra${_temps++}';
    final indexVar = '_qri${_temps++}';
    final delayVar = node.delay == null ? null : '_qrd${_temps++}';
    final backoffVar = node.backoff == null ? null : '_qrb${_temps++}';
    final attemptsExpr = expression(node.attempts);
    final delayExpr = node.delay == null ? null : expression(node.delay!);
    final backoffExpr = node.backoff == null ? null : expression(node.backoff!);
    final whenSym = model.retryWhenSymbols[node];
    final whenIsFunc = node.whenCondition != null &&
        whenSym == null &&
        (model.types[node.whenCondition!]?.contains('->') ?? false);
    final contextIndex = model.loopContextIndexes[node];
    var whenUsesContext = false;
    if (contextIndex != null && node.whenCondition != null) {
      walkAst(node.whenCondition!, (child) {
        if (child is MemberAccess &&
            model.loopContextMembers[child]?.$1 == contextIndex) {
          whenUsesContext = true;
        }
      });
    }
    final whenFnVar = whenIsFunc ? '_qrw${_temps++}' : null;
    final whenFnExpr = whenIsFunc ? expression(node.whenCondition!) : null;
    final (body, bodyMappings) = _retryTimeoutBodyWithMappings(
      node.bodyExpr,
      node.bodyStmts,
      isVoid: isVoid,
      trailingReturn: true,
    );
    final rethrowsReturn = _exprReturns(node);
    final rethrowsPropagate =
        (node.bodyExpr != null && _expressionPropagates(node.bodyExpr!)) ||
            (node.bodyStmts != null && _containsPropagate(node.bodyStmts!));
    final buf = StringBuffer();
    buf.writeln('final $attemptsVar = $attemptsExpr;');
    final totalSym = model.loopContextTotals[node];
    if (totalSym != null) {
      buf.writeln('final int ${totalSym.dartName} = $attemptsVar;');
    }
    if (delayVar != null) {
      final keyword = backoffVar != null ? 'var' : 'final';
      buf.writeln('$keyword $delayVar = $delayExpr;');
    }
    if (backoffVar != null) {
      buf.writeln('final $backoffVar = $backoffExpr;');
      buf.writeln(
          "if ($backoffVar <= 0 || !$backoffVar.isFinite) throw ArgumentError('retry backoff must be positive finite');");
    }
    if (whenFnVar != null && !whenUsesContext) {
      buf.writeln('final $whenFnVar = $whenFnExpr;');
    }
    buf.writeln(
        "if ($attemptsVar < 1) throw ArgumentError('retry attempts must be at least 1');");
    buf.writeln('for (var $indexVar = 0; ; $indexVar++) {');
    if (contextIndex != null) {
      buf.writeln('final ${contextIndex.dartName} = $indexVar;');
    }
    buf.writeln('try {');
    final bodyOffset = 1 + '\n'.allMatches(buf.toString()).length;
    _recordNestedMappings(bodyOffset, bodyMappings);
    buf.write(body);
    buf.write('}');
    if (rethrowsReturn) {
      buf.write(' on _QudsReturn { rethrow; }');
    }
    if (rethrowsPropagate) {
      buf.write(' on _QudsPropagate { rethrow; }');
    }
    final catchVar = whenSym != null
        ? whenSym.dartName
        : (whenFnVar != null ? '_qre${_temps++}' : '_');
    buf.writeln(' catch ($catchVar) {');
    if (node.whenCondition != null) {
      if (whenFnVar != null) {
        if (whenUsesContext) {
          buf.writeln('final $whenFnVar = $whenFnExpr;');
        }
        buf.writeln('if (!($whenFnVar($catchVar))) rethrow;');
      } else {
        buf.writeln('if (!(${expression(node.whenCondition!)})) rethrow;');
      }
    }
    buf.writeln('if ($indexVar + 1 >= $attemptsVar) rethrow;');
    if (delayVar != null) {
      buf.writeln('await Future<void>.delayed($delayVar);');
      if (backoffVar != null) {
        buf.writeln(
            '$delayVar = Duration(microseconds: ($delayVar.inMicroseconds * $backoffVar).round());');
      }
    }
    buf.writeln('}');
    buf.writeln('}');
    if (isAsync) {
      final dartType = _dartType(resultType);
      return '(await Future<$dartType>.sync(() async {\n$buf}))';
    }
    return '(() {\n$buf})()';
  }

  String _timeout(TimeoutExpression node) {
    final resultType = model.types[node] ?? 'dynamic';
    final isVoid = resultType == 'void';
    final dartType = _dartType(resultType);
    final durationExpr = expression(node.duration);
    final body = _retryTimeoutBody(
      node.bodyExpr,
      node.bodyStmts,
      isVoid: isVoid,
      trailingReturn: false,
    );
    final hasFallback = node.fallbackExpr != null || node.fallbackStmts != null;
    var onTimeoutArg = '';
    if (hasFallback) {
      final fallbackAsync = model.asyncTimeoutFallbacks.contains(node);
      final fallbackBody = _retryTimeoutBody(
        node.fallbackExpr,
        node.fallbackStmts,
        isVoid: isVoid,
        trailingReturn: false,
      );
      final asyncMod = fallbackAsync ? ' async' : '';
      onTimeoutArg = ', onTimeout: ()$asyncMod {\n$fallbackBody}';
    }
    final durVar = '_qtd${_temps++}';
    final bodyFn = '_qtb${_temps++}';
    final call = '$bodyFn().timeout($durVar$onTimeoutArg)';
    final tail = isVoid ? 'await $call;' : 'return await $call;';
    return '(await (() async {\n'
        'final $durVar = $durationExpr;\n'
        'Future<$dartType> $bodyFn() async {\n$body}\n'
        '$tail\n'
        '})())';
  }

  String _capture(CaptureExpression node) {
    final copies = model.captures[node] ?? const [];
    final saved = copies
        .map((copy) =>
            'final ${_dartType(copy.$2.type)} ${copy.$2.dartName} = ${copy.$1.dartName};')
        .join(' ');
    return '(() { $saved return () => (${expression(node.body)}); })()';
  }

  String _conversionTarget(ConversionPlan plan) {
    var target = model.declarations[plan.function]!.dartName;
    // Root converters have generated private implementation names. Imported
    // providers expose stable public tear-offs from their original library.
    if (plan.library.isNotEmpty && plan.library != model.library) {
      final prefix =
          '_qCast${sha256Hex(utf8.encode(plan.library)).substring(0, 10)}';
      final sdk = sdkLibraryName(plan.library);
      final uri = model.backendTypeImports[prefix] ??
          (sdk == null
              ? Uri.file(plan.library.replaceFirst(RegExp(r'\.quds$'), '.dart'))
                  .toString()
              : sdkDartFileName(sdk));
      _imports.add("import '$uri' as $prefix;");
      target = '$prefix.${plan.function.name}';
      for (final directive in model.imports) {
        if (directive.export ||
            directive.uri.startsWith('quds:') ||
            directive.show.isNotEmpty ||
            librarySection(directive.uri) != null) {
          continue;
        }
        final home = resolveLibraryPath(directive.span.file, directive.uri);
        if (home != plan.library) continue;
        _imports.remove("import '$uri' as $prefix;");
        target = directive.prefix == null
            ? plan.function.name
            : '${_dartImportPrefix(directive.prefix!)}.${plan.function.name}';
        break;
      }
    }
    final types = plan.typeArguments.isEmpty
        ? ''
        : '<${plan.typeArguments.map(_dartType).join(', ')}>';
    return '$target$types';
  }

  String _emitDurationOrUnit(DurationLiteral node) {
    final resolved = model.resolvedUnitLiterals[node];
    if (resolved != null) {
      return _emitResolvedUnit(resolved.unit, resolved.baseValue);
    }
    return formatDartDuration(node.microseconds);
  }

  String _emitUnitLiteral(UnitLiteral node) {
    final resolved = model.resolvedUnitLiterals[node]!;
    return _emitResolvedUnit(resolved.unit, resolved.baseValue);
  }

  String _emitResolvedUnit(UnitInfo unit, num baseValue) {
    final val = unit.isInt ? '${baseValue as int}' : '${baseValue.toDouble()}';
    return 'const ${unit.name}($val)';
  }

  String _convert(ConversionExpression node) {
    final unitConv = model.unitConversions[node];
    if (unitConv != null) {
      final operand = expression(node.operand);
      final sourceType = model.types[node.operand]!;
      final sourceNullable = isNullableType(stripReadonlyType(sourceType));
      final target = nonNullableType(stripReadonlyType(node.type));
      if (unitConv.toUnderlying) {
        final toDoubleSuffix =
            unitConv.unit.isInt && target == 'double' ? '.toDouble()' : '';
        if (sourceNullable) {
          if (node.safe || isNullableType(node.type)) {
            return '($operand)?.value$toDoubleSuffix';
          }
          _requireReadonlyRuntime();
          final tmp = '_qu${_temps++}';
          return '(() { final $tmp = $operand; if ($tmp == null) throw $_readonlyRuntime.ConversionError(\'null to ${node.type}\'); return $tmp.value$toDoubleSuffix; })()';
        }
        return '($operand).value$toDoubleSuffix';
      }
      final factor = unitConv.unit.factors[unitConv.scale!]!.toDouble();
      if (sourceNullable) {
        final tmp = '_qu${_temps++}';
        return '(() { final $tmp = $operand; return $tmp == null ? null : $tmp.value / $factor; })()';
      }
      return '(($operand).value / $factor)';
    }
    final flagConv = model.flagConversions[node];
    if (flagConv != null) {
      final operand = expression(node.operand);
      final sourceType = model.types[node.operand]!;
      final sourceNullable = isNullableType(stripReadonlyType(sourceType));
      final flagsName = flagConv.flags.name;
      if (flagConv.toBits) {
        if (sourceNullable) {
          if (node.safe || isNullableType(node.type)) {
            return '($operand)?.bits';
          }
          _requireReadonlyRuntime();
          final tmp = '_qf${_temps++}';
          return '(() { final $tmp = $operand; if ($tmp == null) throw $_readonlyRuntime.ConversionError(\'null to ${node.type}\'); return $tmp.bits; })()';
        }
        return '($operand).bits';
      }
      if (node.safe || isNullableType(node.type)) {
        if (sourceNullable) {
          final tmp = '_qf${_temps++}';
          return '(() { final $tmp = $operand; return $tmp == null ? null : $flagsName.\$qudsFromBits($tmp); })()';
        }
        return '$flagsName.\$qudsFromBits($operand)';
      }
      _requireReadonlyRuntime();
      final tmp = '_qf${_temps++}';
      final wrapped = '_qw${_temps++}';
      if (sourceNullable) {
        return '(() { final $tmp = $operand; final $wrapped = $tmp == null ? null : $flagsName.\$qudsFromBits($tmp); if ($wrapped == null) throw $_readonlyRuntime.ConversionError(\'\$$tmp to $flagsName\'); return $wrapped; })()';
      }
      return '(() { final $tmp = $operand; final $wrapped = $flagsName.\$qudsFromBits($tmp); if ($wrapped == null) throw $_readonlyRuntime.ConversionError(\'\$$tmp to $flagsName\'); return $wrapped; })()';
    }
    final litConv = model.literalUnionConversions[node];
    if (litConv != null) {
      final operand = expression(node.operand);
      final sourceType = model.types[node.operand]!;
      final sourceNullable = isNullableType(stripReadonlyType(sourceType));
      final unionName = litConv.union.name;
      final base = litConv.union.baseType;
      if (litConv.toBase) {
        if (sourceNullable && !node.safe && !isNullableType(node.type)) {
          _requireReadonlyRuntime();
          final tmp = '_ql${_temps++}';
          return '(() { final $tmp = $operand; if ($tmp == null) throw $_readonlyRuntime.ConversionError(\'null to $base\'); return $tmp; })()';
        }
        return operand;
      }
      final setName = '\$qudsLitUnionSet_$unionName';
      final tmp = '_ql${_temps++}';
      if (node.safe || isNullableType(node.type)) {
        return '(() { final $tmp = $operand; return $tmp != null && $setName.contains($tmp) ? ($tmp as $unionName) : null; })()';
      }
      _requireReadonlyRuntime();
      return '(() { final $tmp = $operand; if ($tmp == null || !$setName.contains($tmp)) throw $_readonlyRuntime.ConversionError(\'\$$tmp to $unionName\'); return $tmp as $unionName; })()';
    }
    final custom = model.explicitConversions[node];
    if (custom != null) {
      final target = _conversionTarget(custom);
      final operand = expression(node.operand);
      if (!node.safe) return '$target($operand)';
      _requireReadonlyRuntime();
      return '$_readonlyRuntime.safeConvert($operand, $target)';
    }
    final wrapped = model.wrappedConversions[node];
    if (wrapped != null) {
      final operand = expression(node.operand);
      final sourceType = model.types[node.operand]!;
      final sourceNullable = isNullableType(stripReadonlyType(sourceType));
      final targetNullable = isNullableType(node.type);
      if (wrapped.toWrapped) {
        final decl = wrapped.declaration;
        final typeDart = _dartType(nonNullableType(node.type));
        final hasReq = decl.requirements.isNotEmpty;
        final tmp = '_qw${_temps++}';
        if (node.safe) {
          if (sourceNullable) {
            return hasReq
                ? '(() { final $tmp = $operand; return $tmp == null ? null : $typeDart.\$qudsTryWrap($tmp); })()'
                : '(() { final $tmp = $operand; return $tmp == null ? null : $typeDart($tmp); })()';
          }
          return hasReq
              ? '$typeDart.\$qudsTryWrap($operand)'
              : '$typeDart($operand)';
        }
        _requireReadonlyRuntime();
        final out = '_qr${_temps++}';
        if (sourceNullable) {
          if (targetNullable) {
            return hasReq
                ? '(() { final $tmp = $operand; if ($tmp == null) return null; final $out = $typeDart.\$qudsTryWrap($tmp); if ($out == null) throw $_readonlyRuntime.ConversionError(\'\$$tmp to ${decl.name}\'); return $out; })()'
                : '(() { final $tmp = $operand; return $tmp == null ? null : $typeDart($tmp); })()';
          }
          return hasReq
              ? '(() { final $tmp = $operand; if ($tmp == null) throw $_readonlyRuntime.ConversionError(\'null to ${decl.name}\'); final $out = $typeDart.\$qudsTryWrap($tmp); if ($out == null) throw $_readonlyRuntime.ConversionError(\'\$$tmp to ${decl.name}\'); return $out; })()'
              : '(() { final $tmp = $operand; if ($tmp == null) throw $_readonlyRuntime.ConversionError(\'null to ${decl.name}\'); return $typeDart($tmp); })()';
        }
        return hasReq
            ? '(() { final $tmp = $operand; final $out = $typeDart.\$qudsTryWrap($tmp); if ($out == null) throw $_readonlyRuntime.ConversionError(\'\$$tmp to ${decl.name}\'); return $out; })()'
            : '$typeDart($operand)';
      } else {
        if (sourceNullable) {
          if (node.safe || targetNullable) {
            return '($operand)?.value';
          }
          _requireReadonlyRuntime();
          final tmp = '_qw${_temps++}';
          return '(() { final $tmp = $operand; if ($tmp == null) throw $_readonlyRuntime.ConversionError(\'null to ${node.type}\'); return $tmp.value; })()';
        }
        return '($operand).value';
      }
    }
    final sourceType = model.types[node.operand]!;
    final bareSource = nonNullableType(stripReadonlyType(sourceType));
    final bareTarget = nonNullableType(stripReadonlyType(node.type));
    if (bareSource == bareTarget &&
        !const {'int', 'double', 'num', 'String', 'bool'}
            .contains(bareSource)) {
      final cast = node.safe ? nullableType(node.type) : node.type;
      return '(${expression(node.operand)} as ${_dartType(cast)})';
    }
    _useConversion = true;
    final target = node.type.endsWith('?')
        ? node.type.substring(0, node.type.length - 1)
        : node.type;
    final cast = node.safe
        ? (node.type.endsWith('?') ? node.type : '${node.type}?')
        : node.type;
    return '(_qConvert(${expression(node.operand)}, ${quote(target)}, ${node.safe}) as ${_dartType(cast)})';
  }

  String _with(WithExpression node) {
    final type = model.types[node.receiver]!;
    final bare = type.endsWith('?') ? type.substring(0, type.length - 1) : type;
    final plan = model.withPlans[node];
    final receiver = '_qw${_temps++}';
    final value = expression(node.receiver);
    final nullable = node.nullAware && type.endsWith('?');
    final String body;
    if (plan != null) {
      body = _emitWithNode(receiver, plan);
    } else {
      final names = model.shapes[node] ?? node.fields;
      final written = {
        for (var i = 0; i < node.fields.length; i++)
          node.fields[i]: node.values[i]
      };
      final arguments = names.map((name) {
        final v = written[name];
        return v == null ? '$name: $receiver.$name' : '$name: ${expression(v)}';
      }).join(', ');
      body = '$bare($arguments)';
    }
    if (!nullable) {
      return '(() { final $receiver = $value; return $body; })()';
    }
    return '(() { final $receiver = $value; if ($receiver != null) return $body; return $receiver; })()';
  }

  String _emitWithNode(String receiverExpr, WithUpdateNode plan) {
    if (plan.useCopyWith) {
      final args = <String>[];
      for (final entry in plan.directValues.entries) {
        args.add('${entry.key}: ${expression(entry.value)}');
      }
      for (final entry in plan.nested.entries) {
        args.add(
            '${entry.key}: ${_emitWithNode('$receiverExpr.${entry.key}', entry.value)}');
      }
      return '($receiverExpr).copyWith(${args.join(', ')})';
    }
    final args = plan.allFields.map((name) {
      final direct = plan.directValues[name];
      if (direct != null) return '$name: ${expression(direct)}';
      final child = plan.nested[name];
      if (child != null) {
        return '$name: ${_emitWithNode('$receiverExpr.$name', child)}';
      }
      return '$name: $receiverExpr.$name';
    }).join(', ');
    return '${_dartType(plan.className)}($args)';
  }

  String _nullSafePipe(NullSafePipeExpression node,
      {bool constantContext = false}) {
    final bound = model.declarations[node]!;
    final name = bound.dartName;
    final leftCode = expression(node.left, constantContext: constantContext);
    final callCode = call(node.call, constantContext: constantContext);
    var hasAwait = false;
    walkAst(node.call, (child) {
      if (child is AwaitExpression ||
          child is AwaitAllExpression ||
          child is AwaitRaceExpression ||
          child is AwaitSettledExpression ||
          child is AwaitIsolateExpression) {
        hasAwait = true;
      }
    });
    if (hasAwait) {
      return '(await (() async { final $name = $leftCode; if ($name == null) return null; return $callCode; })())';
    }
    return '(() { final $name = $leftCode; if ($name == null) return null; return $callCode; })()';
  }

  String _dot(DotShorthand node) {
    final type = model.types[node]!;
    if (node.name == 'new') {
      final arguments = node.arguments ?? const <Argument>[];
      return '$type(${arguments.map((argument) => '${argument.name}: ${expression(argument.value)}').join(', ')})';
    }
    if (model.enumNames.contains(type)) return '$type.${node.name}';
    return '${node.name}()';
  }

  String _list(ListExpression node) {
    final type = model.types[node]!;
    final element = _dartType(type.substring(5, type.length - 1));
    final parts = <String>[];
    for (var i = 0; i < node.elements.length; i++) {
      final aware = i < node.nullAware.length && node.nullAware[i];
      parts.add(_piece(node.elements[i], element, aware));
    }
    final body = parts.join(', ');
    if (element == 'dynamic') return '[$body]';
    return '<$element>[$body]';
  }

  /// `Column(...)` is a Dart constructor. The binding keeps that type so a
  /// later list can use Dart's inference instead of `List<dynamic>`.
  String? _externalConstructor(Expression value) {
    if (value is! CallExpression || value.callee is! Identifier) return null;
    final name = (value.callee as Identifier).name;
    final symbol = model.references[value.callee];
    if (symbol == null || !symbol.external || name.isEmpty) return null;
    final unit = name.codeUnitAt(0);
    if (unit < 65 || unit > 90) return null;
    return name;
  }

  String _pieces(List<Expression> elements, String type) =>
      elements.map((element) => _piece(element, type, false)).join(', ');

  String _piece(Expression element, String type, bool aware) {
    if (element is SpreadElement) {
      final text = expression(element.operand);
      return element.nullAware ? '...?$text' : '...$text';
    }
    if (element is NullAwareElement) {
      return '?(${expression(element.value)})';
    }
    if (element is CollectionIf) {
      final thenList = _pieces(element.thenElements, type);
      final tail = element.elseElements.isEmpty
          ? ''
          : ' else ...<$type>[${_pieces(element.elseElements, type)}]';
      if (element.pattern case final pattern?) {
        final guardPart =
            element.guard == null ? '' : ' when ${expression(element.guard!)}';
        return 'if (${expression(element.condition)} case ${_pattern(pattern)}$guardPart) ...<$type>[$thenList]$tail';
      }
      return 'if (${expression(element.condition, opaqueBool: true)}) ...<$type>[$thenList]$tail';
    }
    if (element is CollectionFor) {
      if (_collectionForHasWalrus(element)) {
        final outVar = '_qw${_temps++}';
        final buf = StringBuffer();
        _emitCollectionForLoop(element, buf,
            yieldMode: false, outVar: outVar, elemType: type);
        return '...(() { final $outVar = <$type>[]; $buf return $outVar; })()';
      }
      final symbol = model.declarations[element]!;
      final indexSymbol = model.loopIndexes[element];
      final contextIndex = model.loopContextIndexes[element];
      final snapshot = model.loopContextSnapshots[element];
      var iterable = expression(element.iterable);
      if (_bareType(model.types[element.iterable]) == 'String') {
        iterable = '($iterable).split(\'\')';
      }
      if (contextIndex != null) {
        final paired = model.loopPairs.contains(element);
        final binding = paired
            ? '(${indexSymbol!.dartName}, ${symbol.dartName})'
            : symbol.dartName;
        final savedNames = _names;
        _names = {..._names};
        if (indexSymbol != null && !paired) {
          _names[indexSymbol.dartName] = contextIndex.dartName;
        }
        try {
          final filter = element.filter == null
              ? ''
              : ' if (${expression(element.filter!, opaqueBool: true)})';
          if (snapshot != null) {
            if (paired) {
              final pairsVar = '_qps${_temps++}';
              return '...(() { final $pairsVar = ($iterable).toList(); '
                  'final List<${_dartType(symbol.type)}> ${snapshot.dartName} = [for (final _qItem in $pairsVar) _qItem.\$2]; '
                  'return <$type>[ for (final (${contextIndex.dartName}, $binding) in $pairsVar.indexed)$filter ...<$type>[${_pieces(element.body, type)}] ]; })()';
            }
            return '...(() { final List<${_dartType(symbol.type)}> ${snapshot.dartName} = ($iterable).toList(); '
                'return <$type>[ for (final (${contextIndex.dartName}, $binding) in (${snapshot.dartName}).indexed)$filter ...<$type>[${_pieces(element.body, type)}] ]; })()';
          }
          return 'for (final (${contextIndex.dartName}, $binding) in ($iterable).indexed)$filter ...<$type>[${_pieces(element.body, type)}]';
        } finally {
          _names = savedNames;
        }
      }
      if (indexSymbol == null) {
        final guard = element.filter == null
            ? ''
            : ' if (${expression(element.filter!, opaqueBool: true)})';
        return 'for (final ${_dartType(symbol.type)} ${symbol.dartName} in $iterable)$guard ...<$type>[${_pieces(element.body, type)}]';
      }
      final record = '_qp${_temps++}';
      final body = _pieces(element.body, type);
      final filter = element.filter == null
          ? ''
          : 'if (!(${expression(element.filter!, opaqueBool: true)})) return <$type>[]; ';
      final bindings =
          'final ${indexSymbol.dartName} = $record.\$1; final ${symbol.dartName} = $record.\$2;';
      final source = model.loopPairs.contains(element)
          ? 'for (final ${_dartType('(${indexSymbol.type}, ${symbol.type})')} $record in $iterable)'
          : 'for (final $record in ($iterable).indexed)';
      return '$source ...(() { $bindings $filter return <$type>[$body]; })()';
    }
    final text = expression(element);
    return aware ? '?($text)' : text;
  }

  String _set(SetExpression node) {
    final type = model.types[node]!;
    final element = _dartType(type.substring(4, type.length - 1));
    final parts = <String>[];
    for (var i = 0; i < node.elements.length; i++) {
      final aware = i < node.nullAware.length && node.nullAware[i];
      parts.add(_piece(node.elements[i], element, aware));
    }
    return '<$element>{${parts.join(', ')}}';
  }

  String _typeOf(Symbol symbol) {
    if (!model.unionPrefixes.containsKey(symbol)) return _dartType(symbol.type);
    final saved = _importedUnionPrefix;
    _importedUnionPrefix = model.unionPrefixes[symbol];
    try {
      return _dartType(symbol.type);
    } finally {
      _importedUnionPrefix = saved;
    }
  }

  String _unwrapPromotedUnion(Identifier node, String rendered) {
    final symbol = model.references[node];
    if (symbol == null) return rendered;
    final stored = _resolveType(symbol.type);
    final rawUsed = model.types[node];
    final used = rawUsed == null ? null : _resolveType(rawUsed);
    if (_walrusHoistedSymbols.contains(symbol) &&
        used != null &&
        used != stored &&
        !used.contains(' | ') &&
        !stored.contains(' | ')) {
      _usePromoted = true;
      return '_qPromoted<${_dartType(used)}>($rendered)';
    }
    if (!stored.contains(' | ') || functionTypeParts(stored) != null) {
      return rendered;
    }
    if (used == null || used == stored || used.contains(' | ')) return rendered;
    final arms = stored.split(' | ').map((part) => part.trim());
    if (!arms.contains(used)) return rendered;
    if (_unionCaseBindings.contains(symbol)) return '($rendered).value';
    final cast = '${_typeOf(symbol)}_${_alt(_dartType(used))}';
    return '($rendered as $cast).value';
  }

  String _unionClass(String type) =>
      'QudsUnion_${type.split(' | ').map((part) => _alt(part.trim())).join('_or_')}';

  String _alt(String type) => type.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_');

  String _unionPattern(String matched, TypedPattern pattern) {
    final cls = '${_dartType(matched)}_${_alt(_dartType(pattern.type))}';
    if (pattern.name == null) return '$cls()';
    return '$cls(value: final ${model.declarations[pattern]!.dartName})';
  }

  String _emitRegexLiteral(RegexLiteral node) {
    final info = model.regexLiterals[node]!;
    _useRegex = true;
    final varName = '_qRx${_regexCount++}';
    final pat = quote(info.pattern);
    final regArgs = <String>[
      pat,
      if (info.multiLine) 'multiLine: true',
      if (!info.caseSensitive) 'caseSensitive: false',
      if (info.unicode) 'unicode: true',
      if (info.dotAll) 'dotAll: true',
    ];
    final regExpr = 'RegExp(${regArgs.join(', ')})';
    final String extractExpr;
    if (info.groups.isEmpty) {
      extractExpr = '(RegExpMatch _qm) => _qm.group(0)!';
    } else {
      final fields = info.groups
          .map((g) =>
              "${g.name}: _qm.namedGroup('${g.name}')${g.nullable ? '' : '!'}")
          .join(', ');
      extractExpr = '(RegExpMatch _qm) => ($fields)';
    }
    final matchDartType = _dartType(info.matchType);
    _regexDecls.add(
        'final $varName = QudsRegex<$matchDartType>($regExpr, $extractExpr);');
    return varName;
  }

  String _emitBigIntLiteral(BigInt value) {
    if (value == BigInt.zero) return 'BigInt.zero';
    if (value == BigInt.one) return 'BigInt.one';
    if (value >= BigInt.from(-9007199254740991) &&
        value <= BigInt.from(9007199254740991)) {
      return 'BigInt.from($value)';
    }
    return "BigInt.parse('$value')";
  }

  String _emitRadixLiteral(RadixLiteral node) {
    final info = model.radixLiterals[node]!;
    return 'RadixNumber(digits: ${_emitBigIntLiteral(info.digits)}, scale: ${info.scale}, base: ${info.base})';
  }

  String _emitDecimalLiteral(DecimalLiteral node) {
    final info = model.decimalLiterals[node]!;
    return 'Decimal(digits: ${_emitBigIntLiteral(info.digits)}, scale: ${info.scale})';
  }

  String _walrus(WalrusExpression node, {bool constantContext = false}) {
    final sym = model.declarations[node] ?? model.references[node]!;
    final target = model.declarations.containsKey(node)
        ? sym.dartName
        : (sym.field ? 'this.${sym.dartName}' : _cell(sym));
    return '($target = ${expression(node.value, constantContext: constantContext)})';
  }

  bool _collectionForHasWalrus(CollectionFor cf) {
    if (model.walrusHoists[cf]?.isNotEmpty ?? false) return true;
    for (final item in cf.body) {
      if (item is CollectionFor && _collectionForHasWalrus(item)) return true;
    }
    return false;
  }

  String _generatorExpr(GeneratorExpression node) {
    final fullType = model.types[node] ?? 'Iterable<Object?>';
    final dartType = _dartType(fullType);
    final fnName = '_qg${_temps++}';
    final buf = StringBuffer();
    _emitCollectionForLoop(node.body, buf, yieldMode: true);
    return '(() { $dartType $fnName() sync* { $buf } return $fnName(); })()';
  }

  void _emitCollectionForLoop(
    CollectionFor cf,
    StringBuffer buf, {
    required bool yieldMode,
    String? outVar,
    String? elemType,
  }) {
    final symbol = model.declarations[cf]!;
    final indexSymbol = model.loopIndexes[cf];
    var iterable = expression(cf.iterable);
    if (_bareType(model.types[cf.iterable]) == 'String') {
      iterable = '($iterable).split(\'\')';
    }
    final paired = model.loopPairs.contains(cf);
    if (indexSymbol != null && !paired) {
      final counter = '_qi${_temps++}';
      buf.write('var $counter = 0; ');
      buf.write(
          'for (final ${_dartType(symbol.type)} ${symbol.dartName} in $iterable) { ');
      buf.write('final ${indexSymbol.dartName} = $counter++; ');
    } else if (indexSymbol != null && paired) {
      final rec = '_qp${_temps++}';
      buf.write(
          'for (final (${_dartType(indexSymbol.type)}, ${_dartType(symbol.type)}) $rec in $iterable) { ');
      buf.write(
          'final ${indexSymbol.dartName} = $rec.\$1; final ${symbol.dartName} = $rec.\$2; ');
    } else {
      buf.write(
          'for (final ${_dartType(symbol.type)} ${symbol.dartName} in $iterable) { ');
    }
    final hoists = model.walrusHoists[cf];
    if (hoists != null) {
      for (final h in hoists) {
        _walrusHoistedSymbols.add(h);
        buf.write('late ${_dartType(h.type)} ${h.dartName}; ');
      }
    }
    if (cf.filter != null) {
      buf.write('if (${expression(cf.filter!, opaqueBool: true)}) { ');
    }
    for (final item in cf.body) {
      if (item is CollectionFor) {
        _emitCollectionForLoop(item, buf,
            yieldMode: yieldMode, outVar: outVar, elemType: elemType);
      } else if (yieldMode) {
        buf.write('yield ${expression(item)}; ');
      } else {
        buf.write('$outVar.add(${expression(item)}); ');
      }
    }
    if (cf.filter != null) {
      buf.write('} ');
    }
    buf.write('} ');
  }
}
