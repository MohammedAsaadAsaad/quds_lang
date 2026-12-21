part of '../semantics.dart';

mixin _TypeSystemAnalyzer on _AnalyzerBase {
  String _conversionSignatureType(
      String raw, String home, Set<String> shadows) {
    final saved = {...model.activeAliasShadows};
    model.activeAliasShadows.addAll(shadows);
    try {
      if (home == library || home.isEmpty) return _resolveType(raw);
      _libraryScope(home);
      final aliases =
          _libraries[home]?.statements.whereType<AliasDeclaration>().toList() ??
              <AliasDeclaration>[];
      for (var pass = 0; pass <= aliases.length; pass++) {
        final previous = raw;
        for (final alias in aliases) {
          if (shadows.contains(alias.name)) continue;
          raw = raw.replaceAll(
              RegExp('(?<![\\w.])${RegExp.escape(alias.name)}\\b'),
              alias.target);
        }
        if (raw == previous) break;
      }
      // Resolve the provider's lexical names before caller aliases. Otherwise
      // a caller's `type Ticket = String` can steal an imported Ticket cast.
      return _resolveType(_libraryType(raw, home, shadows: shadows));
    } finally {
      model.activeAliasShadows
        ..clear()
        ..addAll(saved);
    }
  }

  ConversionPlan? _customConversion(String from, String to, Node at,
      {bool implicitOnly = true}) {
    final candidates = <(ConversionPlan, int)>[];
    for (final entry in _conversionDefinitions.entries.toList()) {
      final f = entry.key;
      if (implicitOnly && f.conversionKind != 'implicit') continue;
      final home = entry.value;
      if (home != library && home.isNotEmpty) _libraryScope(home);
      final shadows = f.typeParameters.map((p) => p.name).toSet();
      final source =
          _conversionSignatureType(f.parameters.single.type, home, shadows);
      final result = _conversionSignatureType(f.returnType!, home, shadows);
      final inferred = <String, String>{};
      if (!_inferGeneric(source, from, inferred, f.typeParameters)) continue;
      if (f.typeParameters.any((p) => !inferred.containsKey(p.name))) {
        if (!_inferGeneric(result, to, inferred, f.typeParameters)) continue;
      }
      if (f.typeParameters.any((p) => !inferred.containsKey(p.name))) continue;
      final instantiatedSource = _substitute(source, inferred);
      final instantiatedResult = _substitute(result, inferred);
      if (!compatible(from, instantiatedSource) ||
          !compatible(instantiatedResult, to)) {
        continue;
      }
      if (f.typeParameters.any((p) =>
          p.bound != null &&
          !_satisfiesTypeBound(
              inferred[p.name]!,
              _substitute(_conversionSignatureType(p.bound!, home, shadows),
                  inferred)))) {
        continue;
      }
      final score = (compatible(instantiatedSource, from) ? 2 : 0) +
          (compatible(to, instantiatedResult) ? 2 : 0) +
          (f.typeParameters.isEmpty ? 1 : 0);
      candidates.add((
        ConversionPlan(
            f,
            home,
            [for (final p in f.typeParameters) inferred[p.name]!],
            instantiatedResult),
        score
      ));
    }
    if (candidates.isEmpty) return null;
    final best = candidates.map((c) => c.$2).reduce((a, b) => a > b ? a : b);
    final winners = candidates.where((c) => c.$2 == best).toList();
    if (winners.length != 1) {
      error('E310', 'Ambiguous conversion from $from to $to', at);
    }
    final plan = winners.single.$1;
    if (plan.library.isNotEmpty && plan.library != library) {
      final prefix =
          '_qCast${sha256Hex(utf8.encode(plan.library)).substring(0, 10)}';
      final sdk = sdkLibraryName(plan.library);
      model.backendTypeImports[prefix] = sdk == null
          ? qudsBackendLibraryUri(_file, plan.library)
          : sdkDartFileName(sdk);
    }
    if (sdkLibraryName(plan.library) != null) {
      model.usedSdk.add(plan.library);
      model.usedSdkNames
          .putIfAbsent(plan.library, () => <String>{})
          .add(plan.function.name);
    }
    return plan;
  }

  bool _acceptExpected(Expression value, String actual, String expected) {
    if (compatible(actual, expected)) {
      _noteUnionWrap(value, actual, expected, null);
      return true;
    }
    final plan = _customConversion(actual, expected, value);
    if (plan == null) return false;
    model.implicitConversions[value] = plan;
    return true;
  }

  String conversion(ConversionExpression node) {
    final raw = expression(node.operand);
    final source = unwrap(stripReadonlyType(raw));
    final target = isNullableType(node.type)
        ? node.type.substring(0, node.type.length - 1)
        : node.type;
    final sourceUnit = model.units[source];
    if (sourceUnit != null) {
      String? scaleName;
      if (sourceUnit.factors.containsKey(target)) {
        scaleName = target;
      } else if (target.startsWith('${sourceUnit.name}.')) {
        final candidate = target.substring(sourceUnit.name.length + 1);
        if (sourceUnit.factors.containsKey(candidate)) {
          scaleName = candidate;
        }
      }
      if (scaleName != null) {
        model.unitConversions[node] =
            (unit: sourceUnit, scale: scaleName, toUnderlying: false);
        return (node.safe || isNullableType(node.type) || isNullableType(raw))
            ? 'double?'
            : 'double';
      }
      if (target == sourceUnit.underlyingType ||
          (sourceUnit.isInt && target == 'double')) {
        model.unitConversions[node] =
            (unit: sourceUnit, scale: null, toUnderlying: true);
        return node.safe ? nullableType(node.type) : node.type;
      }
    }
    final sourceFlags = model.flags[source];
    if (sourceFlags != null) {
      if (target == sourceFlags.bitsType) {
        model.flagConversions[node] = (flags: sourceFlags, toBits: true);
        return node.safe || isNullableType(raw) ? nullableType(target) : target;
      }
      error(
        'E300',
        'Cannot convert flags ${sourceFlags.name} to $target (expected ${sourceFlags.bitsType})',
        node,
      );
    }
    final targetFlags = model.flags[target];
    if (targetFlags != null) {
      if (!compatible(source, targetFlags.bitsType)) {
        error(
          'E300',
          'Cannot convert $source to flags ${targetFlags.name} (expected ${targetFlags.bitsType})',
          node,
        );
      }
      model.flagConversions[node] = (flags: targetFlags, toBits: false);
      return node.safe || isNullableType(raw) ? nullableType(target) : target;
    }
    final sourceLitUnion = model.literalUnions[source];
    if (sourceLitUnion != null && target == sourceLitUnion.baseType) {
      model.literalUnionConversions[node] =
          (union: sourceLitUnion, toBase: true);
      return node.safe || isNullableType(node.type)
          ? nullableType(target)
          : target;
    }
    final targetLitUnion = model.literalUnions[target];
    if (targetLitUnion != null) {
      if (source != targetLitUnion.baseType &&
          source != 'Object' &&
          source != 'dynamic' &&
          !compatible(source, targetLitUnion.baseType)) {
        error(
          'E300',
          'Cannot convert $source to literal union ${targetLitUnion.name} '
              '(expected ${targetLitUnion.baseType})',
          node,
        );
      }
      model.literalUnionConversions[node] =
          (union: targetLitUnion, toBase: false);
      return node.safe || isNullableType(node.type)
          ? nullableType(targetLitUnion.name)
          : targetLitUnion.name;
    }
    validateType(target, node, allowVoid: false);
    if (source != target) {
      final plan = _customConversion(raw, node.type, node, implicitOnly: false);
      if (plan != null) {
        model.explicitConversions[node] = plan;
      } else {
        final targetDecl = _typeSymbol(_genericHead(target))?.classDeclaration;
        final sourceDecl = _typeSymbol(_genericHead(source))?.classDeclaration;
        if (targetDecl != null &&
            targetDecl.kind == 'extensionType' &&
            targetDecl.fields.length == 1) {
          final repType = _resolveType(targetDecl.fields.single.type);
          if (source == repType || compatible(source, repType)) {
            model.wrappedConversions[node] =
                (declaration: targetDecl, toWrapped: true);
          } else {
            error('E300', 'Cannot convert $source to $target', node);
          }
        } else if (sourceDecl != null &&
            sourceDecl.kind == 'extensionType' &&
            sourceDecl.fields.length == 1) {
          final repType = _resolveType(sourceDecl.fields.single.type);
          if (target == repType || compatible(repType, target)) {
            model.wrappedConversions[node] =
                (declaration: sourceDecl, toWrapped: false);
          } else {
            error('E300', 'Cannot convert $source to $target', node);
          }
        } else if (!_convertible(source, target)) {
          error('E300', 'Cannot convert $source to $target', node);
        }
      }
    }
    final result = node.safe ? nullableType(node.type) : node.type;
    return source == target ? _readonlyView(raw, result) : result;
  }

  bool _convertible(String from, String to) {
    const kinds = {'int', 'double', 'num', 'String', 'bool'};
    return kinds.contains(from) && kinds.contains(to);
  }

  String withExpression(WithExpression node) {
    final type = expression(node.receiver);
    if (type.startsWith('readonly ')) {
      error('E307', 'A readonly reference cannot be mutated', node);
    }
    if (!node.nullAware && isNullableType(type)) {
      error('E308', 'Use with? for nullable receiver $type', node);
    }
    final bare = unwrap(type);
    final declaration = _typeSymbol(_genericHead(bare))?.classDeclaration;
    if (declaration == null) {
      error('E300', 'with requires a class value', node);
    }
    final allFields =
        _fieldsOf(declaration).where((field) => !field.isStatic).toList();
    model.shapes[node] = allFields.map((field) => field.name).toList();

    // Detect duplicate exact paths and conflicting ancestor/descendant updates.
    final seenPaths = <String>{};
    for (var i = 0; i < node.fields.length; i++) {
      final full = node.fields[i];
      if (!seenPaths.add(full)) {
        error('E300', 'Duplicate field update $full in with expression',
            node.values[i]);
      }
    }
    for (var i = 0; i < node.fields.length; i++) {
      final parts = node.fields[i].split('.');
      for (var len = 1; len < parts.length; len++) {
        final prefix = parts.sublist(0, len).join('.');
        if (seenPaths.contains(prefix)) {
          error(
            'E300',
            'Cannot update both $prefix and ${node.fields[i]} in the same with block',
            node.values[i],
          );
        }
      }
    }

    WithUpdateNode buildNode(
      String ownerType,
      ClassDeclaration decl,
      List<(List<String>, Expression)> entries,
    ) {
      final fields = _fieldsOf(decl).where((field) => !field.isStatic).toList();
      final direct = <String, Expression>{};
      final grouped = <String, List<(List<String>, Expression)>>{};
      final fieldMap = <String, FieldDeclaration>{
        for (final f in fields) f.name: f,
      };
      for (final (segments, valueExpr) in entries) {
        final head = segments.first;
        final field = fieldMap[head];
        if (field == null) {
          error('E300', 'No field $head on $ownerType', valueExpr);
        }
        if (segments.length == 1) {
          final savedWithExpected = _expected;
          _expected = field.type;
          final String valType;
          try {
            valType = expression(valueExpr);
          } finally {
            _expected = savedWithExpected;
          }
          if (!_acceptExpected(valueExpr, valType, field.type)) {
            error('E300', 'Cannot set $head from $valType', valueExpr);
          }
          direct[head] = valueExpr;
        } else {
          final fieldType = _resolveType(field.type);
          if (fieldType.startsWith('readonly ')) {
            error('E307', 'A readonly field $head cannot be updated with with',
                valueExpr);
          }
          if (isNullableType(fieldType)) {
            error(
              'E308',
              'Intermediate field $head of type $fieldType is nullable; cannot perform deep with update through nullable field',
              valueExpr,
            );
          }
          grouped
              .putIfAbsent(head, () => [])
              .add((segments.sublist(1), valueExpr));
        }
      }
      final nested = <String, WithUpdateNode>{};
      for (final entry in grouped.entries) {
        final field = fieldMap[entry.key]!;
        final childType = unwrap(_resolveType(field.type));
        final childDecl =
            _typeSymbol(_genericHead(childType))?.classDeclaration;
        if (childDecl == null) {
          error(
            'E300',
            'Field ${entry.key} of type $childType is not a class and cannot be updated deeply',
            entry.value.first.$2,
          );
        }
        nested[entry.key] = buildNode(childType, childDecl, entry.value);
      }
      final isValue = decl.kind == 'value' || decl.modifiers.contains('value');
      return WithUpdateNode(
        className: ownerType,
        allFields: fields.map((f) => f.name).toList(),
        directValues: direct,
        nested: nested,
        useCopyWith: isValue,
      );
    }

    final entries = <(List<String>, Expression)>[
      for (var i = 0; i < node.fields.length; i++)
        (node.fields[i].split('.'), node.values[i]),
    ];
    model.withPlans[node] = buildNode(bare, declaration, entries);
    return type;
  }

  @override
  String nullSafePipe(NullSafePipeExpression node) {
    final leftType = expression(node.left);
    final innerType = leftType == 'Null' ? 'dynamic' : unwrap(leftType);
    final saved = _scope;
    _scope = _Scope(saved);
    final bound = create(node.tempName, innerType);
    _scope.symbols[node.tempName] = bound;
    model.declarations[node] = bound;
    String resultType;
    try {
      resultType = expression(node.call);
    } finally {
      _scope = saved;
    }
    if (resultType == 'dynamic' ||
        resultType == 'void' ||
        resultType == 'Null') {
      return resultType;
    }
    return isNullableType(resultType) ? resultType : '$resultType?';
  }

  String dotShorthand(DotShorthand node) {
    final expected = _expected;
    if (expected == null) {
      error('E302', 'Dot shorthand needs one expected type', node);
    }
    var bare =
        expected.startsWith('readonly ') ? expected.substring(9) : expected;
    if (isNullableType(bare)) bare = bare.substring(0, bare.length - 1);
    final symbol = _global.symbols[bare];
    final declaration = symbol?.classDeclaration;
    if (declaration == null) {
      error('E302', 'No type $bare for .${node.name}', node);
    }
    if (node.name == 'new') {
      if (node.arguments != null) {
        for (final argument in node.arguments!) {
          if (argument.name == null) {
            error('E500', 'Dot shorthand constructor uses named fields',
                argument);
          }
          final field = declaration.fields
              .where((item) => item.name == argument.name)
              .toList();
          if (field.length != 1) {
            error('E500', 'Unknown field ${argument.name}', argument);
          }
          final saved = _expected;
          _expected = field.single.type;
          final type = expression(argument.value);
          _expected = saved;
          if (!compatible(type, field.single.type)) {
            error('E300', 'Cannot initialize ${argument.name} with $type',
                argument);
          }
        }
      }
      return bare;
    }
    final matched =
        declaration.cases.where((item) => item.name == node.name).toList();
    if (matched.length != 1) {
      error('E302', 'No member ${node.name} on $bare', node);
    }
    return bare;
  }

  String assignExpression(AssignExpression node) {
    final symbol = _scope.lookup(node.name);
    if (symbol == null) {
      fail(
          _hinted('Undefined symbol: ${node.name}', node.name, _visibleNames()),
          node);
    }
    if (symbol.readonly) {
      error('E307', 'A readonly reference cannot be mutated', node);
    }
    if (!symbol.mutable) {
      fail('Cannot assign immutable binding ${node.name}', node);
    }
    model.references[node] = symbol;
    final type = expression(node.value);
    if (node.operator == '??=') {
      _checkIfNull(symbol.type, type, node);
    } else {
      final result = node.operator == '='
          ? type
          : binaryType(symbol.type,
              node.operator.substring(0, node.operator.length - 1), type, node);
      if (!(node.operator == '='
          ? _acceptExpected(node.value, result, symbol.type)
          : compatible(result, symbol.type))) {
        fail('Cannot assign $result to ${symbol.type}', node);
      }
    }
    _afterAssignment(
        node.name,
        symbol.type,
        model.implicitConversions[node.value]?.resultType ?? type,
        node.operator);
    return _promoted[node.name] ?? symbol.type;
  }

  String collectionIfType(CollectionIf node) {
    if (node.pattern case final pattern?) {
      final matched = expression(node.condition);
      if (node.thenElements.isEmpty) {
        fail('collection if needs an element', node);
      }
      final savedScope = _scope;
      _scope = _Scope(savedScope);
      bindPattern(pattern, matched, declare: true);
      final facts = <String, String>{};
      if (node.condition is Identifier) {
        if (pattern is TypedPattern) {
          facts[(node.condition as Identifier).name] = pattern.type;
        } else if (pattern is BindingPattern) {
          final ref = model.references[pattern];
          if (ref != null && ref.classCase == null && ref.type.isNotEmpty) {
            facts[(node.condition as Identifier).name] = ref.type;
          }
        }
      }
      final type = _withPromoted(facts, () {
        if (node.guard case final guard?) {
          final guardType = expression(guard);
          if (guardType != 'bool' && guardType != 'dynamic') {
            fail('Guard must be bool', guard);
          }
        }
        return groupElementType(node.thenElements);
      });
      _scope = savedScope;
      if (node.elseElements.isNotEmpty) {
        final other = groupElementType(node.elseElements);
        if (other != type) {
          return joinTypes(type, other, node);
        }
      }
      return type;
    }
    if (expression(node.condition) != 'bool') {
      fail('collection if condition must be bool', node.condition);
    }
    if (node.thenElements.isEmpty) fail('collection if needs an element', node);
    final type = _withPromoted(
      _promotions(node.condition, whenTrue: true),
      () => groupElementType(node.thenElements),
    );
    if (node.elseElements.isNotEmpty) {
      final other = _withPromoted(
        _promotions(node.condition, whenTrue: false),
        () => groupElementType(node.elseElements),
      );
      if (other != type) {
        final common = tryJoinTypes(type, other);
        if (common != null) return common;
        if (_externalNominal(type) && _externalNominal(other)) {
          return 'dynamic';
        }
        fail('List elements must have a common supported static type', node);
      }
    }
    return type;
  }

  String collectionForType(CollectionFor node) {
    final iterable = expression(node.iterable);
    final element = elementType(iterable, node.iterable);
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
    if (node.body.isEmpty) fail('collection for needs an element', node);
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
    final walrusBucket = <Symbol>[];
    _walrusStack.add(walrusBucket);
    late final String type;
    try {
      type = _withIteration(node, symbol, () {
        if (node.filter != null) {
          if (expression(node.filter!) != 'bool') {
            fail('collection filter must be bool', node.filter!);
          }
          late String bodyType;
          _withPromotions(
            _promotions(node.filter!, whenTrue: true),
            () {
              bodyType = groupElementType(node.body);
            },
          );
          return bodyType;
        }
        return groupElementType(node.body);
      });
    } finally {
      _walrusStack.removeLast();
    }
    if (walrusBucket.isNotEmpty) {
      model.walrusHoists[node] = walrusBucket;
    }
    _scope = saved;
    return type;
  }

  bool _rangeIterable(Expression node) {
    if (node is RangeExpression) return true;
    if (node is! CallExpression || node.callee is! Identifier) return false;
    final symbol = model.references[node.callee];
    return symbol != null &&
        symbol.name == 'range' &&
        symbol.function == null &&
        !symbol.external;
  }

  String? _joinedCollection(String left, String right) {
    final a = _plainCollection(left);
    final b = _plainCollection(right);
    if (a == null || b == null) return null;
    if (a.startsWith('List<') && b.startsWith('List<')) {
      final element = _joinTypes(
          a.substring(5, a.length - 1), b.substring(5, b.length - 1));
      if (element == null) return null;
      return 'List<$element>';
    }
    if (a.startsWith('Map<') && b.startsWith('Map<')) {
      final leftParts = _mapArgs(a);
      final rightParts = _mapArgs(b);
      if (leftParts == null || rightParts == null) return null;
      final keys = leftParts.$1 == rightParts.$1 ||
          (compatible(leftParts.$1, rightParts.$1) &&
              compatible(rightParts.$1, leftParts.$1));
      if (!keys) return null;
      final value = _joinTypes(leftParts.$2, rightParts.$2);
      if (value == null) return null;
      return 'Map<${leftParts.$1}, $value>';
    }
    return null;
  }

  String? _plainCollection(String type) {
    final bare = type.startsWith('readonly ') ? type.substring(9) : type;
    if (isNullableType(bare)) return null;
    if (bare.startsWith('List<') && bare.endsWith('>')) return bare;
    if (bare.startsWith('Map<') && bare.endsWith('>')) return bare;
    return null;
  }

  (String, String)? _mapArgs(String type) {
    final parts = _splitTypes(type.substring(4, type.length - 1));
    if (parts.length != 2) return null;
    return (parts[0], parts[1]);
  }

  String? _joinTypes(String left, String right) {
    if (left == right) return left;
    if (numeric(left) && numeric(right)) return 'num';
    if (compatible(left, right)) return right;
    if (compatible(right, left)) return left;
    return null;
  }

  String groupElementType(List<Expression> elements) {
    var type = elementTypeOf(elements.first, false);
    for (var i = 1; i < elements.length; i++) {
      final next = elementTypeOf(elements[i], false);
      if (numeric(type) && numeric(next) && type != next) {
        type = 'num';
      } else if (type != next) {
        final common = tryJoinTypes(type, next);
        if (common != null) {
          type = common;
        } else if (_externalNominal(type) && _externalNominal(next)) {
          type = 'dynamic';
        } else {
          fail('List elements must have a common supported static type',
              elements[i]);
        }
      }
    }
    return type;
  }

  bool _zeroStep(Expression step) {
    if (step is Literal && (step.value == 0 || step.value == 0.0)) return true;
    if (step is AssignExpression &&
        (step.operator == '+=' || step.operator == '-=') &&
        step.value is Literal &&
        (step.value as Literal).value == 0) {
      return true;
    }
    return false;
  }

  Set<String>? _matchUniverse(String matched) {
    final resolved = _resolveType(matched);
    if (resolved == 'bool') return {'true', 'false'};
    if (isNullableType(resolved)) {
      final inner = _matchUniverse(unwrap(resolved));
      if (inner != null && inner.isNotEmpty) {
        return {...inner, 'null'};
      }
      return null;
    }
    final litUnion = model.literalUnions[resolved];
    if (litUnion != null) {
      return litUnion.values.map(litUnion.formatValue).toSet();
    }
    final unionParts = splitTopLevelTypeOp(resolved, ' | ');
    if (unionParts.length > 1) {
      return unionParts.map((part) => part.trim()).toSet();
    }
    final declaration =
        _global.symbols[_genericHead(resolved)]?.classDeclaration;
    final finite = declaration != null &&
        (declaration.kind == 'sealedType' || declaration.kind == 'enum');
    final result = resolved.startsWith('Result<') && resolved.endsWith('>');
    if (result) return {'Ok', 'Error'};
    if (finite) return declaration.cases.map((item) => item.name).toSet();
    return _sealedSubtypes(declaration);
  }

  bool _isMatchExhaustive(String matched, Iterable<Pattern> patterns,
      Iterable<Expression?> guards) {
    final universe = _matchUniverse(matched);
    if (universe == null || universe.isEmpty) return false;
    final covered = <String>{};
    final guardList = guards.toList();
    var index = 0;
    for (final pattern in patterns) {
      final names = _covered(pattern, universe);
      final guarded = index < guardList.length && guardList[index] != null;
      index++;
      if (guarded) continue;
      if (names == null) {
        covered.addAll(universe);
      } else {
        covered.addAll(names);
      }
    }
    return covered.containsAll(universe);
  }

  void checkExhaustive(Node node, String matched, Iterable<Pattern> patterns,
      Iterable<Expression?> guards,
      {bool expression = false}) {
    final universe = _matchUniverse(matched);
    if (universe == null || universe.isEmpty) return;
    final covered = <String>{};
    var closed = false;
    final guardList = guards.toList();
    var index = 0;
    for (final pattern in patterns) {
      if (closed) {
        error('E313', 'Unreachable match arm', pattern);
      }
      final names = _covered(pattern, universe);
      final guarded = index < guardList.length && guardList[index] != null;
      index++;
      if (guarded) continue;
      if (names == null) {
        covered.addAll(universe);
        closed = true;
      } else {
        covered.addAll(names);
        if (covered.containsAll(universe)) closed = true;
      }
    }
    if (!covered.containsAll(universe)) {
      final missing = universe.difference(covered).toList()..sort();
      final detail = missing.isEmpty ? '' : '; missing: ${missing.join(', ')}';
      if (expression) {
        error(
            'E314', 'match expression does not cover every case$detail', node);
      }
      warn('W001', 'match does not cover every case$detail', node);
    }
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

  void _liftExcept(_Scope outer, Set<String> local) {
    for (final entry in _scope.symbols.entries) {
      if (local.contains(entry.key)) continue;
      outer.symbols[entry.key] = entry.value;
    }
  }

  Set<String> _patternNames(Pattern pattern) {
    final names = <String>{};
    void walk(Pattern node) {
      switch (node) {
        case BindingPattern():
          names.add(node.name);
        case TypedPattern():
          if (node.name != null) names.add(node.name!);
        case RestPattern():
          if (node.name != null) names.add(node.name!);
        case ListPattern():
          for (final element in node.elements) {
            walk(element);
          }
        case ConstructorPattern():
          for (final field in node.fields) {
            walk(field);
          }
        case MapPattern():
          for (final value in node.values) {
            walk(value);
          }
        case OrPattern():
          walk(node.left);
          walk(node.right);
        case AndPattern():
          walk(node.left);
          walk(node.right);
        case CastPattern(:final inner):
        case NullCheckPattern(:final inner):
        case NullAssertPattern(:final inner):
          walk(inner);
        default:
          break;
      }
    }

    walk(pattern);
    return names;
  }

  void _joinGuarded(GuardedStatement node, String elseType) {
    final slot = _slot(node.statement);
    final slotType = slot == null ? null : model.types[slot];
    if (slot == null || slotType == null) {
      fail('else needs a value', node.alternate!);
    }
    final joined = joinTypes(slotType, elseType, node.alternate!);
    if (node.statement case Binding binding) {
      if (binding.mode == BindingMode.constant) {
        fail('A const binding cannot use else', node.alternate!);
      }
      final declared = model.declarations[binding];
      if (declared != null) declared.type = joined;
      final existing = model.references[binding];
      if (existing != null && !compatible(elseType, existing.type)) {
        fail('Cannot assign $elseType to ${existing.type}', node.alternate!);
      }
    }
    if (node.statement is ReturnStatement &&
        _returnType != null &&
        _returnType != '<infer>' &&
        !compatible(elseType, _returnType!)) {
      fail('Return type $elseType is incompatible with $_returnType',
          node.alternate!);
    }
  }

  String _nullable(String type) => nullableType(type);

  String loopExpression(LoopExpression node) {
    _armValueLoop = true;
    _valueBreakType = null;
    check(node.loop);
    final breakType = _valueBreakType;
    if (breakType == null) fail('A value loop needs a break value', node);
    final fallback = node.fallback;
    if (fallback == null) return _nullable(breakType);
    final elseType = expression(fallback);
    if (elseType == 'Null') return _nullable(breakType);
    if (elseType == breakType || elseType == '$breakType?') return elseType;
    if (breakType == '$elseType?') return breakType;
    return joinTypes(breakType, elseType, fallback);
  }

  String whereExpression(WhereExpression node) {
    if (node.bindings.isEmpty) fail('where needs a binding', node);
    final saved = _scope;
    _scope = _Scope(saved);
    for (final binding in node.bindings) {
      check(binding);
    }
    final type = expression(node.value);
    _scope = saved;
    return type;
  }

  String ifExpression(IfExpression node) {
    _requireBool(node.condition, 'if condition must be bool');
    final thenType = _withPromoted(
      _promotions(node.condition, whenTrue: true),
      () => expression(node.thenValue),
    );
    final elseType = _withPromoted(
      _promotions(node.condition, whenTrue: false),
      () => expression(node.elseValue),
    );
    final joined = joinTypes(thenType, elseType, node);
    _noteUnionWrap(node.thenValue, thenType, joined, null);
    _noteUnionWrap(node.elseValue, elseType, joined, null);
    return joined;
  }

  String matchExpression(MatchExpression node) {
    final matched = expression(node.value);
    if (node.arms.isEmpty) fail('match needs at least one arm', node);
    String? type;
    final armTypes = <String>[];
    for (final arm in node.arms) {
      final saved = _scope;
      _scope = _Scope(saved);
      bindPattern(arm.pattern, matched);
      if (arm.guard != null && expression(arm.guard!) != 'bool') {
        fail('when guard must be bool', arm.guard!);
      }
      final armType = expression(arm.result);
      armTypes.add(armType);
      _scope = saved;
      type = type == null ? armType : joinTypes(type, armType, arm.result);
    }
    for (var i = 0; i < node.arms.length; i++) {
      _noteUnionWrap(node.arms[i].result, armTypes[i], type!, null);
    }
    checkExhaustive(node, matched, node.arms.map((arm) => arm.pattern),
        node.arms.map((arm) => arm.guard),
        expression: true);
    return type!;
  }

  String thisExpression(ThisExpression node) {
    if (_thisType == null) fail('this is outside a type', node);
    return _readonlyMethod
        ? _readonlyView('readonly this', _thisType!)
        : _thisType!;
  }

  String tryExpression(TryExpression node) {
    final operandType = expression(node.operand);
    final fallbackType = expression(node.fallback);
    final joined = joinTypes(operandType, fallbackType, node);
    _noteUnionWrap(node.operand, operandType, joined, null);
    _noteUnionWrap(node.fallback, fallbackType, joined, null);
    return joined;
  }

  String? tryJoinTypes(String left, String right) {
    left = _resolveType(left);
    right = _resolveType(right);
    if (left == 'dynamic' || right == 'dynamic') return 'dynamic';
    if (left == 'Never') return right;
    if (right == 'Never') return left;
    if (left == 'Null') return nullableType(right);
    if (right == 'Null') return nullableType(left);
    if (left == right) return left;
    if (numeric(left) && numeric(right)) return 'num';
    if (left == '$right?') return left;
    if (right == '$left?') return right;
    if (compatible(left, right)) return right;
    if (compatible(right, left)) return left;
    final expected = _expected;
    if (expected != null &&
        compatible(left, expected) &&
        compatible(right, expected)) {
      return expected;
    }
    final pending = <String>[left];
    final seen = <String>{};
    while (pending.isNotEmpty) {
      final current = pending.removeAt(0);
      if (!seen.add(current)) continue;
      final declaration = _typeSymbol(_genericHead(current))?.classDeclaration;
      final parents = declaration == null
          ? (_nativeShape(current)?.instantiatedSupertypes ?? const <String>{})
          : <String>[
              if (declaration.superclass != null) declaration.superclass!,
              ...declaration.interfaces,
            ].map((parent) => _substitute(_classMemberType(parent, declaration),
              _genericSubstitution(current, declaration)));
      for (final parent in parents) {
        final candidate = _resolveType(parent);
        if (const {'Object', 'Object?', 'dynamic'}.contains(candidate)) {
          continue;
        }
        if (compatible(left, candidate) && compatible(right, candidate)) {
          return candidate;
        }
        pending.add(candidate);
      }
    }
    return null;
  }

  String joinTypes(String left, String right, Node node) =>
      tryJoinTypes(left, right) ?? fail('Branches must share a type', node);

  Set<String>? _sealedSubtypes(ClassDeclaration? declaration) {
    if (declaration == null) return null;
    final sealed = declaration.kind == 'sealed' ||
        declaration.modifiers.contains('sealed');
    if (!sealed || declaration.kind == 'sealedType') return null;
    final home = model.libraryOf[declaration] ?? '';
    final names = <String>{};
    for (final type in model.classes.values) {
      if (type.superclass != declaration.name) continue;
      final here = model.libraryOf[type] ?? '';
      if (home.isNotEmpty && here != home) continue;
      names.add(type.name);
    }
    return names;
  }

  Set<String>? _covered(Pattern pattern, Set<String> universe) {
    return switch (pattern) {
      WildcardPattern() => null,
      TypedPattern() => {pattern.type},
      BindingPattern() => model.references[pattern]?.classCase != null ||
              model.references[pattern]?.classDeclaration != null
          ? {pattern.name}
          : null,
      ConstructorPattern() =>
        pattern.typeName.isEmpty ? null : {pattern.typeName},
      LiteralPattern(:final literal) => () {
          if (literal is MemberAccess &&
              model.references[literal]?.classCase != null) {
            return {literal.name};
          }
          if (literal is Literal && literal.value is bool) {
            return {literal.value == true ? 'true' : 'false'};
          }
          if (literal is Literal && literal.value == null) {
            return {'null'};
          }
          final constVal = extractConstLiteralValue(literal);
          if (constVal != null) {
            return {constVal is String ? '"$constVal"' : '$constVal'};
          }
          return <String>{};
        }(),
      NullCheckPattern(:final inner) => () {
          final innerCov = _covered(inner, universe);
          if (innerCov == null) {
            return universe.where((c) => c != 'null').toSet();
          }
          return innerCov.where((c) => c != 'null').toSet();
        }(),
      ListPattern() ||
      MapPattern() ||
      RestPattern() ||
      RelationalPattern() ||
      CastPattern() ||
      NullAssertPattern() =>
        <String>{},
      OrPattern() => _unionCovered(pattern.left, pattern.right, universe),
      AndPattern() => _intersectCovered(pattern.left, pattern.right, universe),
    };
  }

  Set<String>? _unionCovered(
      Pattern left, Pattern right, Set<String> universe) {
    final first = _covered(left, universe);
    final second = _covered(right, universe);
    if (first == null || second == null) return null;
    return {...first, ...second};
  }

  Set<String>? _intersectCovered(
      Pattern left, Pattern right, Set<String> universe) {
    final first = _covered(left, universe);
    final second = _covered(right, universe);
    if (first == null) return second;
    if (second == null) return first;
    return first.intersection(second);
  }
}
