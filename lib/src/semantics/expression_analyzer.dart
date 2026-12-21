part of '../semantics.dart';

mixin _ExpressionAnalyzer on _AnalyzerBase {
  String expression(Expression node) {
    final type = switch (node) {
      Literal() => switch (node.value) {
          int() => 'int',
          double() => 'double',
          bool() => 'bool',
          String() => 'String',
          null => 'Null',
          _ => throw StateError('Unknown literal'),
        },
      DurationLiteral() => _resolveDurationOrUnit(node),
      UnitLiteral() => _resolveUnitLiteral(node),
      RadixLiteral() => _resolveRadixLiteral(node),
      DecimalLiteral() => _resolveDecimalLiteral(node),
      RegexLiteral() => _resolveRegexLiteral(node),
      Identifier() => identifier(node),
      UnaryExpression() => () {
          final savedExp = _expected;
          _expected = null;
          try {
            return unary(node);
          } finally {
            _expected = savedExp;
          }
        }(),
      BinaryExpression() => binary(node),
      TypeTestExpression() => typeTest(node),
      ListExpression() => list(node),
      CallExpression() => call(node),
      InterpolatedString() => interpolation(node),
      ShownExpression() => _shown(node),
      FormatSpecExpression() => _formatSpec(node),
      Lambda() => lambda(node),
      MemberAccess() => member(node),
      IndexExpression() => index(node),
      SliceExpression() => slice(node),
      MultiIndexExpression() => multiIndex(node),
      ChainComparison() => chain(node),
      MapExpression() => mapLiteral(node),
      SetExpression() => setLiteral(node),
      RecordExpression() => record(node),
      RangeExpression() => range(node),
      AwaitExpression() => awaitExpression(node),
      PropagateExpression() => propagate(node),
      DoExpression() => doExpression(node),
      RetryExpression() => retryExpression(node),
      TimeoutExpression() => timeoutExpression(node),
      CaptureExpression() => captureExpression(node),
      ConversionExpression() => conversion(node),
      WithExpression() => withExpression(node),
      NullSafePipeExpression() => nullSafePipe(node),
      DotShorthand() => dotShorthand(node),
      AssignExpression() => assignExpression(node),
      NullAwareElement() => elementTypeOf(node.value, true),
      CollectionIf() => collectionIfType(node),
      CollectionFor() => collectionForType(node),
      WalrusExpression() => _walrus(node),
      GeneratorExpression() => _generatorExpr(node),
      SpreadElement() => spreadElementType(node),
      MapComprehension() => mapControlType(node),
      IfExpression() => ifExpression(node),
      MatchExpression() => matchExpression(node),
      TryExpression() => tryExpression(node),
      LoopExpression() => loopExpression(node),
      WhereExpression() => whereExpression(node),
      ThisExpression() => thisExpression(node),
      TypeApplication() => typeApplication(node),
      AwaitAllExpression() => awaitAll(node),
      AwaitRaceExpression() => awaitRace(node),
      AwaitSettledExpression() => awaitSettled(node),
      AwaitIsolateExpression() => awaitIsolate(node),
      SymbolExpression() => 'Symbol',
      NameofExpression() => _nameof(node),
    };
    var resolved = _resolveType(type);
    if (_expected != null) {
      final litVal = extractConstLiteralValue(node);
      if (litVal != null) {
        var expBase = unwrap(stripReadonlyType(_resolveType(_expected!)));
        if (expBase.startsWith('Optional<') && expBase.endsWith('>')) {
          expBase = unwrap(expBase.substring(9, expBase.length - 1));
        }
        final litUnion = model.literalUnions[expBase];
        if (litUnion != null) {
          final valBase = litVal is String ? 'String' : 'int';
          if (valBase == litUnion.baseType) {
            if (litUnion.valueSet.contains(litVal)) {
              resolved = litUnion.name;
            } else {
              error(
                'E300',
                'Value ${litUnion.formatValue(litVal)} is not a valid ${litUnion.name} '
                    '(expected one of: ${litUnion.values.map(litUnion.formatValue).join(', ')})',
                node,
              );
            }
          }
        }
      }
    }
    model.types[node] = resolved;
    if (node is CallExpression) _markConsumedCall(node);
    return resolved;
  }

  void _markConsumedCall(CallExpression node) {
    final callee = node.callee is TypeApplication
        ? (node.callee as TypeApplication).callee
        : node.callee;
    if (callee is! MemberAccess || callee.object is! Identifier) return;
    final target = callee.object as Identifier;
    final symbol = model.references[target];
    if (symbol == null ||
        symbol.classDeclaration != null ||
        symbol.namespace != null ||
        symbol.function != null) {
      return;
    }
    final resolvedMethod = model.references[callee]?.function ??
        model.references[node.callee]?.function;
    final targetType = model.types[target];
    if ((resolvedMethod != null &&
            hasAnnotation(resolvedMethod.annotations, 'consumes')) ||
        (targetType != null && _isConsumingMethod(targetType, callee.name))) {
      final already = _consumed[symbol];
      if (already != null) {
        error(
            'E315',
            'Value ${symbol.name} was already consumed at line ${already.line}',
            node);
      }
      _consumed[symbol] = node.span;
    }
  }

  bool _isConsumingMethod(String rawType, String methodName,
      {Set<String>? visited}) {
    final seen = visited ?? <String>{};
    final unwrapped = unwrap(stripReadonlyType(rawType));
    final head = _genericHead(unwrapped);
    if (!seen.add(head)) return false;
    final bound = _typeBounds[head];
    if (bound != null && _isConsumingMethod(bound, methodName, visited: seen)) {
      return true;
    }
    final cls = _typeSymbol(head)?.classDeclaration;
    if (cls != null) {
      for (final method in cls.methods) {
        if (!method.isStatic &&
            method.name == methodName &&
            hasAnnotation(method.annotations, 'consumes')) {
          return true;
        }
      }
      if (cls.superclass != null &&
          _isConsumingMethod(cls.superclass!, methodName, visited: seen)) {
        return true;
      }
      for (final iface in cls.interfaces) {
        if (_isConsumingMethod(iface, methodName, visited: seen)) return true;
      }
      for (final mixin in cls.mixins) {
        if (_isConsumingMethod(mixin, methodName, visited: seen)) return true;
      }
    }
    for (final extension in model.extensions) {
      if (_extensionMatch(extension, unwrapped) == null &&
          _extensionMatch(extension, head) == null) {
        continue;
      }
      for (final extMethod in extension.methods) {
        if (extMethod.name == methodName &&
            hasAnnotation(extMethod.annotations, 'consumes')) {
          return true;
        }
      }
    }
    return false;
  }

  String _hinted(String message, String name, Iterable<String> candidates) {
    final suggestion = _nearestName(name, candidates);
    if (suggestion == null) return message;
    return '$message. Did you mean $suggestion?';
  }

  String? _nearestName(String name, Iterable<String> candidates) {
    final limit = name.length <= 3 ? 1 : 2;
    String? best;
    var ties = 0;
    var bestDistance = limit + 1;
    final seen = <String>{};
    for (final candidate in candidates) {
      if (candidate == name || candidate.isEmpty || !seen.add(candidate)) {
        continue;
      }
      final distance = _editDistance(name, candidate);
      if (distance == 0 || distance > limit) continue;
      if (distance < bestDistance) {
        best = candidate;
        bestDistance = distance;
        ties = 1;
      } else if (distance == bestDistance) {
        ties++;
      }
    }
    if (ties != 1) return null;
    return best;
  }

  int _editDistance(String left, String right) {
    if (left == right) return 0;
    if (left.toLowerCase() == right.toLowerCase()) return 1;
    final rows = left.length + 1;
    final cols = right.length + 1;
    var previous = List<int>.generate(cols, (index) => index);
    var current = List<int>.filled(cols, 0);
    for (var i = 1; i < rows; i++) {
      current[0] = i;
      for (var j = 1; j < cols; j++) {
        final cost = left[i - 1] == right[j - 1] ? 0 : 1;
        final insert = current[j - 1] + 1;
        final delete = previous[j] + 1;
        final replace = previous[j - 1] + cost;
        var best = insert < delete ? insert : delete;
        if (replace < best) best = replace;
        current[j] = best;
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[cols - 1];
  }

  Iterable<String> _visibleNames() sync* {
    final seen = <String>{};
    _Scope? scope = _scope;
    while (scope != null) {
      for (final entry in scope.symbols.entries) {
        if (!seen.add(entry.key) ||
            entry.value.function?.conversionKind.isNotEmpty == true) {
          continue;
        }
        if (entry.key.startsWith('_') && entry.value.library.isNotEmpty) {
          continue;
        }
        yield entry.key;
      }
      scope = scope.parent;
    }
  }

  Iterable<String> _memberCandidates(String type) sync* {
    var bare = type.startsWith('readonly ') ? type.substring(9) : type;
    bare = unwrap(bare);
    final head = _genericHead(bare);
    final declaration = _global.symbols[head]?.classDeclaration;
    if (declaration != null) yield* _classMembers(declaration, <String>{});
    if (head == 'String') yield* _stringMembers;
    if (head == 'List') yield* _listMembers;
    if (head == 'Set') yield* _setMembers;
    if (head == 'Map') yield* _mapMembers;
    if (head == 'Iterable' || head == 'List' || head == 'Set') {
      yield* _iterableMembers;
    }
    if (head == 'int') yield 'pad';
    if (head == 'int' || head == 'double' || head == 'num') {
      yield* _numberMembers;
    }
    for (final extension in model.extensions) {
      if (_extensionMatch(extension, bare) == null &&
          _extensionMatch(extension, head) == null) {
        continue;
      }
      for (final method in extension.methods) {
        yield method.name;
      }
      for (final property in extension.properties) {
        yield property.name;
      }
    }
  }

  Iterable<String> _classMembers(
      ClassDeclaration type, Set<String> seen) sync* {
    if (!seen.add(type.name)) return;
    final owner = model.libraryOf[type] ?? '';
    bool visible(String name) =>
        !name.startsWith('_') || owner.isEmpty || owner == library;
    for (final field in type.fields) {
      if (visible(field.name)) yield field.name;
    }
    for (final property in type.properties) {
      if (visible(property.name)) yield property.name;
    }
    for (final method in type.methods) {
      if (visible(method.name)) yield method.name;
    }
    for (final item in type.cases) {
      if (visible(item.name)) yield item.name;
    }
    for (final mixin in type.mixins) {
      final parent = _global.symbols[mixin]?.classDeclaration;
      if (parent != null) yield* _classMembers(parent, seen);
    }
    final superName = type.superclass;
    if (superName != null) {
      final parent = _typeSymbol(_genericHead(superName))?.classDeclaration;
      if (parent != null) yield* _classMembers(parent, seen);
    }
  }

  String identifier(Identifier node) {
    if (node.name == r'$') {
      error('E300', 'Use a loop context property such as \$.index', node);
    }
    if (node.name == 'super') {
      if (_thisType == null) {
        fail('super is only valid inside a subclass or mixin method', node);
      }
      final current = _typeSymbol(_genericHead(_thisType!))?.classDeclaration;
      final superType = current?.superclass ?? current?.onType;
      if (superType == null) {
        fail('Class ${_thisType!} has no superclass for super', node);
      }
      model.references[node] = Symbol('super', 'super', superType);
      return _readonlyMethod ? 'readonly $superType' : superType;
    }
    final symbol = _scope.lookup(node.name);
    if (symbol == null && _thisType != null) {
      final current = _thisType!;
      if (node.name == 'length' &&
          (current == 'String' ||
              current.startsWith('List<') ||
              current.startsWith('Set<') ||
              current.startsWith('Map<'))) {
        model.implicitThis.add(node);
        model.references[node] = Symbol('length', 'length', 'int');
        return 'int';
      }
      final member = memberType(_thisType!, node.name);
      if (member != null) {
        final current = _typeSymbol(_genericHead(_thisType!))?.classDeclaration;
        if (current != null) _checkMember(current, node.name, node);
        final methods = current == null
            ? const <FunctionDeclaration>[]
            : _methods(current, node.name)
                .where((method) => !method.isStatic)
                .toList();
        if (methods.length == 1 &&
            current != null &&
            (_valueNeedsLowering(methods.single) ||
                methods.single.typeParameters.isNotEmpty)) {
          model.implicitThis.add(node);
          final raw = _readonlyMethod ? 'readonly $_thisType' : _thisType!;
          return _qudsMethodValue(
              node, raw, _thisType!, current, methods.single)!;
        }
        if (methods.length > 1) {
          final selected = _selectMethodValue(node, methods);
          model.implicitThis.add(node);
          model.references[node] = model.declarations[selected]!;
          return _readonlyMethod
              ? _readonlyView('readonly this', functionType(selected))
              : functionType(selected);
        }
        model.implicitThis.add(node);
        model.references[node] =
            Symbol(node.name, _dartMember(_thisType!, node.name), member);
        return _readonlyMethod
            ? _readonlyView('readonly this', member)
            : member;
      }
    }
    if (symbol == null) {
      if (_blockedInternalNames.contains(node.name)) {
        error('E209',
            'An internal name ${node.name} is used outside its package', node);
      }
      if (!_externalDart) {
        fail(
            _hinted(
                'Undefined symbol: ${node.name}', node.name, _visibleNames()),
            node);
      }
      model.references[node] =
          Symbol(node.name, node.name, 'dynamic', external: true);
      return 'dynamic';
    }
    if (symbol.namespace != null && symbol.type == 'prefix') {
      fail('A prefix is not a value', node);
    }
    if (symbol.field && _thisType != null) {
      final current = _typeSymbol(_genericHead(_thisType!))?.classDeclaration;
      if (current != null) _checkMember(current, node.name, node);
    }
    final consumedAt = _consumed[symbol];
    if (consumedAt != null) {
      error(
          'E315',
          'Value ${symbol.name} was already consumed at line ${consumedAt.line}',
          node);
    }
    final qudsValue = _qudsFunctionValue(symbol, node);
    if (qudsValue != null) return qudsValue;
    model.references[node] = symbol;
    _touch(symbol);
    if (symbol.function != null) return functionType(symbol.function!);
    final nativeValue = _nativeFunctionValue(symbol, node);
    if (nativeValue != null) return nativeValue;
    if (symbol.parameterTypes.isNotEmpty) {
      return '(${symbol.parameterTypes.join(', ')}) -> ${symbol.type}';
    }
    final visible = _promoted[symbol.name] ?? symbol.type;
    if (_readonlyMethod && symbol.field) {
      return _readonlyView('readonly this', visible);
    }
    return symbol.readonly ? 'readonly $visible' : visible;
  }

  String? _qudsFunctionValue(Symbol symbol, Expression node) {
    final candidates = symbol.overloads;
    if (candidates.isEmpty) return null;
    final explicit = identical(node, _nativeInstantiationTarget)
        ? _nativeInstantiationArguments
        : null;
    if (candidates.length == 1 &&
        candidates.single.typeParameters.isEmpty &&
        explicit == null &&
        symbol.library.isEmpty &&
        !_valueNeedsLowering(candidates.single)) {
      return null;
    }
    if (candidates.any(_methodOwners.containsKey)) {
      error(
          'E910',
          'These Quds function values need a method/default/variadic adapter',
          node);
    }
    final expected =
        _expected == null ? null : nonNullableType(_resolveType(_expected!));
    final contextual = expected != null && functionTypeParts(expected) != null;
    final polymorphicExpected =
        expected != null && genericFunctionTypeParts(expected) != null;
    if (candidates.length > 1 &&
        explicit == null &&
        !contextual &&
        !polymorphicExpected) {
      error('E311', 'An overload value needs one expected function signature',
          node);
    }
    final matches = <(Symbol, String, List<String>, List<String>)>[];
    for (final candidate in candidates) {
      if (explicit != null &&
          candidate.typeParameters.length != explicit.length &&
          candidates.length > 1) {
        continue;
      }
      final home = (model.declarations[candidate] ?? symbol).library;
      if (home.isNotEmpty && home != _activeLibrary) _libraryScope(home);
      if (model.declarations[candidate]?.type == '<infer>') {
        analyzeFunction(candidate);
      }
      final declaration = model.declarations[candidate] ?? symbol;
      final binders = candidate.typeParameters.map((p) => p.name).toSet();
      String lexical(String type) => home.isEmpty || home == _activeLibrary
          ? type
          : _libraryType(type, home, shadows: binders);
      final returned = lexical(declaration.type);
      List<String> arguments;
      try {
        if (explicit == null &&
            polymorphicExpected &&
            candidate.typeParameters.isNotEmpty &&
            !_valueNeedsLowering(candidate)) {
          final paramTypes = [
            for (final parameter in candidate.parameters)
              lexical(parameter.type)
          ];
          final monoSig =
              _callableSignature(candidate.parameters, paramTypes, returned);
          final monoParts = functionTypeParts(monoSig)!;
          final polySig = formatGenericFunctionType([
            for (final tp in candidate.typeParameters)
              (tp.name, tp.bound == null ? null : lexical(tp.bound!))
          ], monoParts.$1, monoParts.$2);
          if (!compatible(polySig, expected)) {
            if (candidates.length == 1) {
              fail('Function value $polySig is incompatible with $expected',
                  node);
            }
            continue;
          }
          final selected = Symbol(
                  symbol.name,
                  symbol.library.isEmpty
                      ? declaration.dartName
                      : model.declarations[candidate]?.dartName ??
                          symbol.dartName,
                  returned,
                  function: candidate,
                  library: symbol.library,
                  documentation: candidate.documentation)
              .withFunction(candidate);
          matches.add((selected, polySig, const [], paramTypes));
          continue;
        }
        if (explicit != null) {
          arguments = explicit;
        } else if (candidate.typeParameters.isEmpty) {
          arguments = const [];
        } else {
          if (!contextual) {
            error(
                'E302',
                'A generic Quds function value needs type arguments or a function context',
                node);
          }
          arguments = _inferNativeFunctionValue(
              Symbol(candidate.name, declaration.dartName, returned), node, [
            for (final p in candidate.parameters)
              (p.name, p.variadic ? '...${lexical(p.type)}' : lexical(p.type))
          ], {
            for (final p in candidate.parameters)
              if (p.isNamed) p.name
          }, {
            for (final p in candidate.parameters)
              if (p.defaultValue != null) p.name
          }, {
            for (final p in candidate.typeParameters)
              p.name: lexical(p.bound ?? 'Object?')
          });
        }
        final substitution = _checkTypeArguments(
            candidate.name, candidate.typeParameters, arguments, node);
        final specialized = [
          for (final parameter in candidate.parameters)
            _substitute(lexical(parameter.type), substitution)
        ];
        final signature = _callableSignature(candidate.parameters, specialized,
            _substitute(returned, substitution));
        if (contextual && !compatible(signature, expected)) {
          if (candidates.length == 1) {
            fail('Function value $signature is incompatible with $expected',
                node);
          }
          continue;
        }
        final selected = Symbol(
                symbol.name,
                symbol.library.isEmpty
                    ? declaration.dartName
                    : model.declarations[candidate]?.dartName ??
                        symbol.dartName,
                returned,
                function: candidate,
                library: symbol.library,
                documentation: candidate.documentation)
            .withFunction(candidate);
        matches.add((selected, signature, arguments, specialized));
      } on CompilerException {
        if (candidates.length == 1) rethrow;
      }
    }
    if (matches.length != 1) {
      error('E311', 'The function context does not select exactly one overload',
          node);
    }
    final selected = matches.single;
    model.references[node] = selected.$1;
    model.validatedQudsFunctionValues.add(node);
    _touch(selected.$1);
    _rememberValueLowering(
        node, selected.$1.function!, selected.$3, selected.$4);
    if (selected.$1.function!.parameters.any((p) => p.defaultValue != null) &&
        !_checking.contains(selected.$1.function)) {
      analyzeFunction(selected.$1.function!);
    }
    if (explicit == null && selected.$3.isNotEmpty) {
      model.contextualFunctionArguments[node] = selected.$3;
    }
    return selected.$2;
  }

  bool _valueNeedsLowering(FunctionDeclaration function) =>
      function.parameters.any((parameter) =>
          parameter.needsAdapter ||
          parameter.variadic ||
          parameter.type.contains(' & '));

  String _callableSignature(
      List<Parameter> parameters, List<String> types, String returned) {
    final parts = <String>[];
    final named = <String>[];
    for (var i = 0; i < parameters.length; i++) {
      final parameter = parameters[i];
      final type = types[i];
      if (parameter.variadic) {
        parts.add('...${parameter.name}: $type');
      } else if (parameter.kind == ParameterKind.requiredNamed) {
        named.add('${parameter.name}: $type required');
      } else if (parameter.kind == ParameterKind.optionalPositional) {
        parts.add('[${parameter.name}: $type]');
      } else if (parameter.defaultValue != null) {
        named.add('${parameter.name}: $type = missing');
      } else {
        parts.add('${parameter.name}: $type');
      }
    }
    return '(${[...parts, ...named].join(', ')}) -> $returned';
  }

  void _rememberValueLowering(Expression node, FunctionDeclaration function,
      List<String> typeArguments, List<String> parameterTypes,
      {String? staticOwner}) {
    _checkUnionBoundary(function, node);
    final adapt = model.providerUnionFunctions.contains(function) ||
        function.parameters.any((parameter) =>
            parameter.needsAdapter || parameter.type.contains(' & ')) ||
        model.qudsValueResultGuards.containsKey(node);
    if (!adapt) return;
    if (model.providerDefaultFunctions.contains(function)) {
      model.providerBridgeImports.add(function);
    }
    model.qudsValueLowerings[node] = QudsValueLowering(
        function, typeArguments, parameterTypes,
        staticOwner: staticOwner);
  }

  String? _nativeFunctionValue(Symbol symbol, Node node) {
    final top = symbol.nativeTop;
    final method = symbol.nativeMember;
    if (top != null && (!top.callable || top.isType)) return null;
    if (method != null && method.getter) return null;
    if (top == null && method == null) return null;
    final formals = top?.typeParameters ?? method!.typeParameters;
    final named = top?.namedParameters ?? method!.namedParameters;
    final optional = top?.optionalNames ?? method!.optionalNames;
    final parameters = top?.parameters ?? method!.parameters;
    var explicit = identical(node, _nativeInstantiationTarget)
        ? _nativeInstantiationArguments
        : null;
    if (symbol.type.contains('@unsupported.') ||
        parameters.any((p) => p.$2.contains('@unsupported.'))) {
      error('E910', 'This native function value needs additional conformance',
          node);
    }
    final expectedResolved =
        _expected == null ? null : nonNullableType(_resolveType(_expected!));
    final contextual = explicit == null &&
        formals.isNotEmpty &&
        expectedResolved != null &&
        functionTypeParts(expectedResolved) != null;
    if (contextual) {
      explicit = _inferNativeFunctionValue(
          symbol, node, parameters, named, optional, formals);
    }
    if (formals.isNotEmpty && explicit == null) {
      final polyType = formatGenericFunctionType([
        for (final entry in formals.entries)
          (entry.key, entry.value == 'Object?' ? null : entry.value)
      ], nativeFunctionParameters(parameters, named, optional), symbol.type);
      if (expectedResolved != null &&
          genericFunctionTypeParts(expectedResolved) != null &&
          !compatible(polyType, expectedResolved)) {
        fail('Function value $polyType is incompatible with $expectedResolved',
            node);
      }
      return polyType;
    }
    final substitution = explicit == null
        ? <String, String>{}
        : _checkTypeArguments(
            symbol.name,
            [
              for (final p in formals.entries)
                TypeParameter(p.key, node.span, bound: p.value)
            ],
            explicit,
            node);
    final specialized = [
      for (final p in parameters) (p.$1, _substitute(p.$2, substitution))
    ];
    final type =
        '(${nativeFunctionParameters(specialized, named, optional)}) -> ${_substitute(symbol.type, substitution)}';
    if (contextual) {
      final expected = expectedResolved;
      if (!compatible(type, expected)) {
        fail('Inferred function type $type is incompatible with $expected',
            node);
      }
      model.contextualFunctionArguments[node as Expression] = explicit!;
    }
    return type;
  }

  List<String> _inferNativeFunctionValue(
      Symbol symbol,
      Node node,
      List<(String, String)> parameters,
      Set<String> named,
      Set<String> optional,
      Map<String, String> formals) {
    final expected =
        functionTypeParts(nonNullableType(_resolveType(_expected!)))!;
    final encoded = nativeFunctionParameters(parameters, named, optional);
    if (!functionParametersCompatible(
        encoded, expected.$1, (_source, _target) => true)) {
      fail(
          'Function parameter forms do not match the expected signature', node);
    }
    final source = functionParameters(encoded);
    final target = functionParameters(expected.$1);
    final positions = source.where((p) => !p.named).toList();
    final labels = {for (final p in source.where((p) => p.named)) p.name: p};
    final fresh = <String, String>{};
    var freshIndex = 0;
    for (final name in formals.keys) {
      String key;
      do {
        key = '_QudsContext${freshIndex++}';
      } while (model.aliases.containsKey(key) ||
          _scope.lookup(key) != null ||
          formals.containsKey(key));
      fresh[name] = key;
    }
    final typeParameters = [
      for (final name in fresh.values) TypeParameter(name, node.span)
    ];
    final inferred = <String, String>{};
    var position = 0;
    void infer(String pattern, String actual, {bool fromReturn = false}) {
      pattern = _substitute(pattern, fresh);
      // Parameter positions supply lower constraints. A wider result context
      // must not widen an already inferred input type; it is checked afterward.
      if (fromReturn) pattern = _substitute(pattern, inferred);
      if (!fresh.values.any(
          (name) => RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(pattern))) {
        return;
      }
      if (!_inferGeneric(pattern, actual, inferred, typeParameters)) {
        fail('Conflicting contextual types for ${symbol.name}', node);
      }
    }

    for (final parameter in target) {
      final original =
          parameter.named ? labels[parameter.name]! : positions[position++];
      infer(original.type, parameter.type);
    }
    if (expected.$2 != 'void') {
      infer(symbol.type, expected.$2, fromReturn: true);
    }
    if (fresh.values.any((name) => !inferred.containsKey(name))) {
      error(
          'E302',
          'The expected signature does not determine every type argument',
          node);
    }
    return [for (final name in formals.keys) inferred[fresh[name]]!];
  }

  String functionType(FunctionDeclaration function) {
    final returns =
        model.declarations[function]?.type ?? function.returnType ?? 'void';
    if (!function.parameters.any((p) => p.needsAdapter)) {
      return '(${function.parameters.map((p) => p.type).join(', ')}) -> $returns';
    }
    return _callableSignature(function.parameters,
        function.parameters.map((p) => p.type).toList(), returns);
  }

  String? _listUnaryElementType(String type) {
    final bare =
        type.startsWith('readonly ') ? type.substring(9).trim() : type.trim();
    if (bare == 'List') return 'dynamic';
    if (bare.startsWith('List<') && bare.endsWith('>')) {
      return bare.substring(5, bare.length - 1).trim();
    }
    return null;
  }

  /// Resolves a unary `-`, `+`, or `~` on a non-nullable [type], returning
  /// `(resultType, leafOperator, nestedElementTypes, leafDynamic)` or `null`
  /// when [type] does not support [op].
  (String, FunctionDeclaration?, List<String>, bool)? _resolveUnaryOp(
      String op, String type) {
    if (isNullableType(type)) return null;
    final owner = _typeSymbol(_genericHead(unwrap(type)))?.classDeclaration;
    if (owner != null) {
      final method = _selectClassOperator(owner, type, op, const []);
      if (method != null) {
        final returned =
            model.declarations[method]?.type ?? method.returnType ?? owner.name;
        final result =
            _qualifyType(_genericHead(unwrap(type)), returned, owner.name);
        return (result, method, const [], false);
      }
    }
    final extOp = _selectExtensionOperator(type, op, const []);
    if (extOp != null) {
      return (extOp.$2, extOp.$1, const [], false);
    }
    if (op == '-' || op == '~') {
      final native = _sdkMember(type, op == '-' ? 'unary-' : op);
      if (native != null && !native.getter && native.parameters.isEmpty) {
        return (native.type, null, const [], false);
      }
    }
    final listElem = _listUnaryElementType(type);
    if (listElem != null) {
      if (listElem == 'Never') {
        return ('List<Never>', null, const ['Never'], false);
      }
      if (listElem == 'dynamic') {
        return ('List<dynamic>', null, const ['dynamic'], true);
      }
      final inner = _resolveUnaryOp(op, listElem);
      if (inner == null) return null;
      final (innerResult, leafOp, innerLevels, leafDynamic) = inner;
      return (
        'List<$innerResult>',
        leafOp,
        [innerResult, ...innerLevels],
        leafDynamic
      );
    }
    if (op == '~') {
      if (type == 'int' || type == 'dynamic') {
        return (type, null, const [], type == 'dynamic');
      }
      return null;
    }
    if (numeric(type) || type == 'dynamic') {
      return (type, null, const [], type == 'dynamic');
    }
    return null;
  }

  String unary(UnaryExpression node) {
    final type = expression(node.operand);
    if (node.operator == '-' || node.operator == '+' || node.operator == '~') {
      if (isNullableType(type)) {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            node);
      }
      if ((node.operator == '-' || node.operator == '+') &&
          model.units.containsKey(type)) {
        return type;
      }
      final resolved = _resolveUnaryOp(node.operator, type);
      if (resolved != null) {
        final (resultType, leafOp, levelElementTypes, leafDynamic) = resolved;
        if (levelElementTypes.isNotEmpty) {
          model.unaryListPlans[node] = UnaryListPlan(
            levelElementTypes: levelElementTypes,
            leafDynamic: leafDynamic,
            leafOperator: leafOp,
          );
        } else if (leafOp != null) {
          model.operatorCalls[node] = leafOp;
        }
        return resultType;
      }
      fail('Invalid unary operator ${node.operator} for $type', node);
    }
    if (node.operator == '!') {
      if (type == 'dynamic') return 'dynamic';
      if (isNullableType(type)) return unwrap(type);
      final op = node.operand;
      if (op is Identifier && _promoted.containsKey(op.name)) {
        final sym = _scope.lookup(op.name);
        if (sym != null && isNullableType(sym.type)) return type;
      }
    }
    if (node.operator == 'not' && (type == 'bool' || type == 'dynamic')) {
      return 'bool';
    }
    fail('Invalid unary operator ${node.operator} for $type', node);
  }

  /// A Dart library type this file did not declare. Different ones can share a list.
  bool _externalNominal(String type) {
    if (type == 'dynamic') return true;
    if (isNullableType(type)) return _externalNominal(unwrap(type));
    const known = {
      'int',
      'double',
      'num',
      'String',
      'bool',
      'Null',
      'Object',
      'Never',
      'void',
    };
    if (known.contains(type)) return false;
    if (type.startsWith('List<') ||
        type.startsWith('Set<') ||
        type.startsWith('Map<') ||
        type.startsWith('Iterable<') ||
        type.startsWith('Future<') ||
        type.startsWith('Stream<') ||
        type.startsWith('Range<') ||
        type.startsWith('Optional<') ||
        type.startsWith('Result<') ||
        type.contains('->') ||
        type.startsWith('(')) {
      return false;
    }
    final head = _genericHead(type);
    if (_global.symbols[head]?.classDeclaration != null) return false;
    return RegExp(r'^[A-Za-z_]').hasMatch(head);
  }

  String list(ListExpression node) {
    final bareExpected = _expected == null ? null : unwrap(_expected!);
    final wanted = bareExpected != null && bareExpected.endsWith('>')
        ? (bareExpected.startsWith('List<')
            ? bareExpected.substring(5, bareExpected.length - 1)
            : bareExpected.startsWith('Iterable<')
                ? bareExpected.substring(9, bareExpected.length - 1)
                : null)
        : null;
    if (node.elements.isEmpty) {
      if (wanted != null) {
        return 'List<$wanted>';
      }
      error('E302', 'Empty lists require a contextual List<T> type', node);
    }
    final elements = <String>[];
    for (var i = 0; i < node.elements.length; i++) {
      final saved = _expected;
      _expected = node.elements[i] is SpreadElement ? bareExpected : wanted;
      try {
        elements.add(elementTypeOf(node.elements[i], aware(node.nullAware, i)));
      } finally {
        _expected = saved;
      }
    }
    if (wanted != null && elements.every((type) => compatible(type, wanted))) {
      for (var i = 0; i < node.elements.length; i++) {
        final item = node.elements[i];
        if (item is! SpreadElement &&
            item is! CollectionIf &&
            item is! CollectionFor &&
            item is! NullAwareElement) {
          _noteUnionWrap(item, elements[i], wanted, null);
        }
      }
      return 'List<$wanted>';
    }
    var type = elements.first;
    for (var i = 1; i < elements.length; i++) {
      final next = elements[i];
      if (numeric(type) && numeric(next) && type != next) {
        type = 'num';
      } else if (type != next && compatible(next, type)) {
        // Keep the broader element type.
      } else if (type != next && compatible(type, next)) {
        type = next;
      } else if (type != next &&
          _externalNominal(type) &&
          _externalNominal(next)) {
        type = 'dynamic';
      } else if (type != next) {
        final common = tryJoinTypes(type, next);
        if (common != null) {
          type = common;
        } else {
          fail('List elements must have a common supported static type',
              node.elements[i]);
        }
      }
    }
    return _widenCollection('List<$type>', 'List<');
  }

  /// A non-empty collection keeps the expected type when every element fits it.
  String _widenCollection(String inferred, String prefix) {
    final expected = _expected == null ? null : unwrap(_expected!);
    if (expected == null ||
        !expected.startsWith(prefix) ||
        !expected.endsWith('>')) {
      return inferred;
    }
    final wanted = expected.substring(prefix.length, expected.length - 1);
    final got = inferred.substring(prefix.length, inferred.length - 1);
    if (got == wanted || compatible(got, wanted)) return expected;
    return inferred;
  }

  bool aware(List<bool> flags, int index) =>
      index < flags.length && flags[index];

  String elementTypeOf(Expression element, bool nullAware) {
    if (element is NullAwareElement) {
      return elementTypeOf(element.value, true);
    }
    if (element is SpreadElement) return spreadElementType(element);
    if (element is CollectionIf) return collectionIfType(element);
    if (element is CollectionFor) return collectionForType(element);
    final type = expression(element);
    if (type == 'void') fail('List elements cannot be void', element);
    if (!nullAware) return type;
    if (type == 'Null') {
      final expected = _expected;
      if (expected != null &&
          expected.startsWith('List<') &&
          expected.endsWith('>')) {
        return expected.substring(5, expected.length - 1);
      }
      error('E302', 'A null-aware element needs an expected element type',
          element);
    }
    return isNullableType(type) ? unwrap(type) : type;
  }

  String interpolation(InterpolatedString node) {
    for (final part in node.parts) {
      if (expression(part) == 'void') {
        fail('Cannot interpolate a void expression', part);
      }
    }
    return 'String';
  }

  String _shown(ShownExpression node) {
    if (expression(node.value) == 'void') {
      fail('Cannot interpolate a void expression', node.value);
    }
    return 'String';
  }

  String _formatSpec(FormatSpecExpression node) {
    final valType = expression(node.value);
    if (valType == 'void') {
      fail('Cannot interpolate a void expression', node.value);
    }
    final parsed = parseFormatSpec(node.spec);
    final raw =
        valType.startsWith('readonly ') ? valType.substring(9) : valType;
    final bare = unwrap(raw);
    if (parsed.expectsNum && isNullableType(raw)) {
      error(
          'E308',
          'A nullable value is used where a non-null numeric value is required for format ":${node.spec}"',
          node);
    }
    if (parsed.expectsInt &&
        bare != 'dynamic' &&
        bare != 'int' &&
        bare != 'BigInt' &&
        bare != 'num') {
      error(
          'E300',
          'Format specifier ":${node.spec}" expects an integer value, got $valType',
          node);
    } else if (parsed.expectsNum &&
        bare != 'dynamic' &&
        bare != 'int' &&
        bare != 'double' &&
        bare != 'num' &&
        bare != 'BigInt') {
      error(
          'E300',
          'Format specifier ":${node.spec}" expects a numeric value, got $valType',
          node);
    }
    return 'String';
  }

  String _walrus(WalrusExpression node) {
    final valType = expression(node.value);
    if (valType == 'void') {
      fail('Cannot bind a void expression with :=', node.value);
    }
    final existing = _scope.lookup(node.name);
    if (existing != null) {
      if (!existing.mutable) {
        error(
          'E202',
          'Cannot assign immutable binding ${node.name} with :=',
          node,
        );
      }
      if (!compatible(valType, existing.type)) {
        fail('Cannot assign $valType to ${existing.type}', node.value);
      }
      model.references[node] = existing;
      _afterAssignment(node.name, existing.type,
          model.implicitConversions[node.value]?.resultType ?? valType, '=');
      return existing.type;
    }
    final sym = create(node.name, valType, late: true);
    _scope.symbols[node.name] = sym;
    model.declarations[node] = sym;
    if (_walrusStack.isNotEmpty) {
      _walrusStack.last.add(sym);
    }
    return valType;
  }

  String _generatorExpr(GeneratorExpression node) {
    final elem = collectionForType(node.body);
    return 'Iterable<$elem>';
  }

  bool isHole(Expression node) => node is Identifier && node.name == '_';

  bool variadicArgument(Argument argument, Parameter parameter) {
    if (argument.value is SpreadElement) {
      final spread = argument.value as SpreadElement;
      final type = expression(spread.operand);
      final bare = spread.nullAware ? unwrap(type) : type;
      if (spread.nullAware && !isNullableType(type)) return false;
      final element = _collectionElement(bare);
      return element != null && compatible(element, parameter.type);
    }
    final saved = _expected;
    _expected = parameter.type;
    final type = expression(argument.value);
    _expected = saved;
    return compatible(type, parameter.type);
  }

  String? _collectionElement(String type) {
    for (final prefix in ['List<', 'Set<', 'Iterable<', 'Range<']) {
      if (type.startsWith(prefix) && type.endsWith('>')) {
        return type.substring(prefix.length, type.length - 1);
      }
    }
    return null;
  }

  String _qualifyType(String dartName, String returned, String className) {
    if (!dartName.contains('.')) return returned;
    if (returned == className) return dartName;
    if (returned.startsWith('$className<')) {
      return '$dartName${returned.substring(className.length)}';
    }
    return returned;
  }

  void _qualifyConstConstructor(CallExpression node, String type) {
    final constructor = model.constCalls[node];
    if (constructor != null && constructor.type != type) {
      model.constCalls[node] = ConstConstructor(type, constructor.parameters,
          requirements: constructor.requirements);
    }
  }

  /// A call whose target is a Dart library. Arguments stay in source order.
  String _passExternal(CallExpression node, Symbol symbol) {
    model.references[node.callee] = symbol;
    _touch(symbol);
    if (symbol.nativeTop != null || symbol.nativeMember != null) {
      return _nativeCall(node, symbol);
    }
    for (final argument in node.arguments) {
      _checkReadonlyEscape(expression(argument.value), argument);
    }
    if (symbol.type.isEmpty || symbol.type == 'dynamic') return 'dynamic';
    return symbol.type;
  }

  String _callPrefixed(CallExpression node, MemberAccess callee, Symbol owner) {
    _touch(owner);
    final id = callee.object as Identifier;
    model.references[id] = owner;
    model.types[id] = owner.type == 'prefix' ? 'prefix' : owner.type;
    if (callee.name == 'loadLibrary') {
      if (!_deferredPrefix(owner.name)) {
        error('E300', 'loadLibrary requires a deferred import', callee);
      }
      if (node.arguments.isNotEmpty) {
        fail('loadLibrary takes no arguments', node);
      }
      model.references[callee] =
          Symbol('loadLibrary', 'loadLibrary', 'Future<void>');
      model.types[callee] = '() -> Future<void>';
      model.functionValueCalls.add(node);
      model.nativeArguments[node] = const [];
      model.argumentOrder[node] = const [];
      return 'Future<void>';
    }
    final found = owner.namespace![callee.name];
    if (found == null) {
      if (owner.type == 'prefix' &&
          _blockedInternalByPrefix[owner.name]?.contains(callee.name) == true) {
        error(
            'E209',
            'An internal name ${callee.name} is used outside its package',
            callee);
      }
      if (owner.nativeTop?.isType == true &&
          _nativeShape(owner.type)?.members.containsKey(callee.name) == true) {
        fail('Instance member ${callee.name} is used on the type', callee);
      }
      if (!owner.external) {
        fail(
            _hinted('Name ${callee.name} is not defined', callee.name,
                owner.namespace!.keys.where((name) => !name.startsWith('_'))),
            callee);
      }
      return _passExternal(
          node, Symbol(callee.name, callee.name, 'dynamic', external: true));
    }
    _touch(found);
    if (found.overloads.length > 1) {
      FunctionDeclaration? selected;
      var selectedVariadic = false;
      for (final candidate in found.overloads) {
        if (!argumentsMatch(node, candidate.parameters,
            commit: false, function: candidate)) {
          continue;
        }
        final variadic =
            candidate.parameters.any((parameter) => parameter.variadic);
        if (selected != null && selectedVariadic == variadic) {
          fail('Ambiguous overload: ${callee.name}', node);
        }
        if (selected == null || (selectedVariadic && !variadic)) {
          selected = candidate;
          selectedVariadic = variadic;
        }
      }
      if (selected == null) {
        for (final candidate in found.overloads) {
          final trial = _CheckedArguments();
          if (!argumentsMatch(node, candidate.parameters,
              commit: false,
              allowConversions: true,
              function: candidate,
              checked: trial)) {
            continue;
          }
          if (selected != null) {
            fail('Ambiguous overload: ${callee.name}', node);
          }
          selected = candidate;
        }
      }
      if (selected == null) fail('No overload matches this call', node);
      final symbol = model.declarations[selected]!;
      model.references[callee] = symbol;
      return applyArguments(node, selected.parameters, selected);
    }
    if (found.classDeclaration != null) {
      final declaration = found.classDeclaration!;
      final returned = constructClass(node, declaration);
      final qualified =
          _qualifyType(found.dartName, returned, declaration.name);
      _qualifyConstConstructor(node, qualified);
      final previous = model.references[node.callee];
      if (previous == null || previous.classDeclaration != null) {
        model.references[node.callee] = Symbol(
            found.dartName, found.dartName, qualified,
            classDeclaration: previous?.classDeclaration ?? declaration);
      } else {
        final rebuilt = Symbol(declaration.name, declaration.name, qualified);
        if (previous.function != null) rebuilt.withFunction(previous.function);
        model.references[node.callee] = rebuilt;
      }
      return qualified;
    }
    if (found.function != null) {
      final home = found.library;
      if (home.isNotEmpty) _libraryScope(home);
      final parameters = [
        for (final parameter in found.function!.parameters)
          Parameter(parameter.name, _libraryType(parameter.type, home),
              parameter.mutable, parameter.span,
              kind: parameter.kind,
              defaultValue: parameter.defaultValue,
              variadic: parameter.variadic,
              initializing: parameter.initializing)
      ];
      final type =
          _libraryType(applyArguments(node, parameters, found.function), home);
      model.references[callee] =
          Symbol(found.name, found.dartName, type).withFunction(found.function);
      return type;
    }
    if (found.parameterTypes.isNotEmpty || found.callable) {
      model.references[callee] = found;
      return externalCall(node, found);
    }
    fail('${callee.name} is not callable', callee);
  }

  String _resolveDurationOrUnit(DurationLiteral node) {
    final match =
        RegExp(r'^([0-9][0-9_]*(?:\.[0-9_]+)?(?:[eE][+-]?[0-9_]+)?)(.+)$')
            .firstMatch(node.raw);
    if (match == null) return 'Duration';
    final numPart = match.group(1)!.replaceAll('_', '');
    final suffix = match.group(2)!;
    final isFloat =
        numPart.contains('.') || numPart.contains('e') || numPart.contains('E');
    return _resolveSuffixedLiteral(
      node,
      numPart,
      suffix,
      isFloat,
      isBuiltinDuration: true,
    );
  }

  String _resolveUnitLiteral(UnitLiteral node) => _resolveSuffixedLiteral(
        node,
        node.numberText,
        node.suffix,
        node.isFloat,
        isBuiltinDuration: false,
      );

  String _resolveSuffixedLiteral(
    Expression node,
    String numberText,
    String suffix,
    bool isFloat, {
    required bool isBuiltinDuration,
  }) {
    final matchingUnits = <UnitInfo>[
      for (final unit in model.units.values)
        if (unit.factors.containsKey(suffix)) unit,
    ];
    final candidates = <String>[
      for (final u in matchingUnits) u.name,
      if (isBuiltinDuration) 'Duration',
    ];
    if (candidates.isEmpty) {
      error('E300', 'Unknown unit suffix "$suffix"', node);
    }
    String chosen;
    if (candidates.length == 1) {
      chosen = candidates.single;
    } else {
      String? resolvedByExpected;
      if (_expected != null) {
        final expBare = unwrap(stripReadonlyType(_resolveType(_expected!)));
        if (candidates.contains(expBare)) {
          resolvedByExpected = expBare;
        }
      }
      if (resolvedByExpected == null) {
        final hint = matchingUnits.isNotEmpty
            ? '${matchingUnits.first.name}.$suffix($numberText)'
            : 'Duration';
        error(
          'E300',
          'Ambiguous unit suffix "$suffix": matches ${candidates.join(' and ')}. Add a type annotation or use $hint',
          node,
        );
      }
      chosen = resolvedByExpected;
    }
    if (chosen == 'Duration') {
      return 'Duration';
    }
    final unit = model.units[chosen]!;
    if (unit.isInt && isFloat) {
      error(
        'E300',
        'Unit ${unit.name} wraps int and cannot use fractional literal $numberText$suffix',
        node,
      );
    }
    final factor = unit.factors[suffix]!;
    final num baseValue = unit.isInt
        ? int.parse(numberText) * (factor as int)
        : double.parse(numberText) * factor.toDouble();
    model.resolvedUnitLiterals[node] =
        (unit: unit, scale: suffix, baseValue: baseValue);
    return unit.name;
  }

  String _resolveRegexLiteral(RegexLiteral node) {
    try {
      final info = analyzeRegexLiteral(node.pattern, node.flags);
      model.regexLiterals[node] = info;
      return info.qudsType;
    } on FormatException catch (e) {
      error('E300', 'Invalid regex literal: ${e.message}', node);
    }
  }

  String _resolveRadixLiteral(RadixLiteral node) {
    try {
      final info = parseRadixLiteralText(node.raw);
      model.radixLiterals[node] = info;
      _ensureExactMathType('RadixNumber', node);
      return 'RadixNumber';
    } on FormatException catch (e) {
      error('E006', e.message, node);
    }
  }

  String _resolveDecimalLiteral(DecimalLiteral node) {
    try {
      final info = parseDecimalLiteralText(node.raw);
      model.decimalLiterals[node] = info;
      _ensureExactMathType('Decimal', node);
      return 'Decimal';
    } on FormatException catch (e) {
      error('E006', e.message, node);
    }
  }

  void _ensureExactMathType(String typeName, Node node) {
    final existing = _global.symbols[typeName];
    if (existing != null) {
      _touch(existing);
      return;
    }
    const home = 'quds:math::exact::decimal';
    final mathProgram = _libraries[home] ?? _libraries['quds:math'];
    if (mathProgram == null) {
      fail('Exact numeric literals require quds:math::exact::decimal', node);
    }
    for (final stmt in mathProgram.statements) {
      if (stmt is ClassDeclaration && stmt.name == typeName) {
        _importClass(stmt, home: home);
        model.autoImportedExactMath.add(typeName);
        final sym = _global.symbols[typeName];
        if (sym != null) _touch(sym);
        return;
      }
    }
    fail('Could not locate $typeName in quds:math::exact::decimal', node);
  }
}
