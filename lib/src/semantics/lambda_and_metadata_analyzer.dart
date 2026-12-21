part of '../semantics.dart';

mixin _LambdaAndMetadataAnalyzer on _AnalyzerBase {
  void _checkMetadata(List<Metadata> notes, {Node? owner}) {
    final runtimeDecs = <Metadata>[];
    for (final note in notes) {
      if (!note.isQualified &&
          (note.name == 'Reflectable' ||
              note.name == 'macro' ||
              note.name == 'consumes' ||
              note.name == 'contextmanager')) {
        if (note.arguments.isNotEmpty) {
          fail('${note.name} takes no arguments', note);
        }
        if (note.name == 'contextmanager' && owner is FunctionDeclaration) {
          model.contextManagerFunctions.add(owner);
        }
        continue;
      }
      if (!note.isQualified && note.name == 'memoize') {
        if (owner is! FunctionDeclaration) {
          fail('@memoize can only annotate functions or methods', note);
        }
        if (owner.generator.isNotEmpty) {
          fail('@memoize cannot annotate generator functions', note);
        }
        if (owner.returnType == 'void') {
          fail('@memoize cannot annotate void functions', note);
        }
        var maxSize = 256;
        if (note.arguments.length > 1) {
          fail('@memoize takes at most one argument (maxSize)', note);
        }
        if (note.arguments.length == 1) {
          final arg = note.arguments.single;
          if (arg.name != null && arg.name != 'maxSize') {
            fail('Unknown argument on @memoize: ${arg.name}', arg);
          }
          final type = expression(arg.value);
          final parsed = _constIntValue(arg.value);
          if (type != 'int' || parsed == null || parsed <= 0) {
            fail('@memoize maxSize must be a positive integer constant', arg);
          }
          maxSize = parsed;
        }
        model.memoizedFunctions[owner] = maxSize;
        continue;
      }
      if (!note.isQualified && note.name == 'Json') {
        final seen = <String>{};
        for (final arg in note.arguments) {
          final label = arg.name;
          if (label == null) {
            fail('Positional arguments are not allowed on @Json', arg);
          }
          if (!seen.add(label)) fail('Duplicate argument: $label', arg);
          if (label != 'discriminator') {
            fail('Unknown argument on @Json: $label', arg);
          }
          final type = expression(arg.value);
          if (type != 'String' ||
              arg.value is! Literal ||
              (arg.value as Literal).value is! String) {
            fail('@Json discriminator must be a String literal', arg);
          }
        }
        continue;
      }
      if (!note.isQualified && note.name == 'JsonKey') {
        final seen = <String>{};
        for (final arg in note.arguments) {
          final label = arg.name;
          if (label == null) {
            fail('Positional arguments are not allowed on @JsonKey', arg);
          }
          if (!seen.add(label)) fail('Duplicate argument: $label', arg);
          if (label == 'name') {
            final type = expression(arg.value);
            if (type != 'String' ||
                arg.value is! Literal ||
                (arg.value as Literal).value is! String) {
              fail('@JsonKey name must be a String literal', arg);
            }
          } else if (label == 'ignore') {
            final type = expression(arg.value);
            if (type != 'bool' ||
                arg.value is! Literal ||
                (arg.value as Literal).value is! bool) {
              fail('@JsonKey ignore must be a bool literal', arg);
            }
          } else {
            fail('Unknown argument on @JsonKey: $label', arg);
          }
        }
        continue;
      }
      if (!note.isQualified &&
          (note.name == 'deprecated' ||
              note.name == 'override' ||
              note.name == 'protected')) {
        continue;
      }
      final shape = note.isQualified ? null : model.annotationShapes[note.name];
      if (shape != null) {
        final seen = <String>{};
        for (final argument in note.arguments) {
          final label = argument.name;
          if (label == null) {
            fail('Positional arguments are not allowed on annotations',
                argument);
          }
          if (!seen.add(label)) fail('Duplicate argument: $label', argument);
          final parameter =
              shape.parameters.where((item) => item.name == label).firstOrNull;
          if (parameter == null) fail('Unknown argument: $label', argument);
          final type = expression(argument.value);
          if (!compatible(type, parameter.type)) {
            fail('Argument type $type is incompatible with ${parameter.type}',
                argument);
          }
          _rejectConstantConversion(argument.value);
          _constants.ensureConstant(argument.value);
        }
        for (final parameter in shape.parameters) {
          if (parameter.defaultValue == null &&
              !seen.contains(parameter.name)) {
            fail('Missing required argument ${parameter.name}', note);
          }
        }
        continue;
      }

      // Check for macro class annotation (`@MyMacro`).
      if (!note.isQualified) {
        final macroCls = model.classes[note.name];
        if (macroCls != null && hasAnnotation(macroCls.annotations, 'macro')) {
          continue;
        }
      }

      final isExternalOwner =
          (owner is FunctionDeclaration && owner.isExternal) ||
              (owner is FieldDeclaration && owner.isExternal) ||
              (owner is PropertyDeclaration && owner.isExternal) ||
              (owner is ConstructorDeclaration && owner.isExternal);
      if (isExternalOwner) {
        for (final arg in note.arguments) {
          expression(arg.value);
        }
        continue;
      }

      // QUDS-116 Runtime Decorators (`decorator foo(...)` or qualified `@mod.dec(...)`).
      if (note.isQualified || model.decorators.contains(note.name)) {
        for (final arg in note.arguments) {
          expression(arg.value);
        }
        runtimeDecs.add(note);
        continue;
      }

      // Reject plain non-decorator functions/variables used with `@`.
      final sym = _scope.lookup(note.name);
      if (sym != null &&
          !model.annotations.contains(note.name) &&
          !model.decorators.contains(note.name)) {
        error(
          'E210',
          "'@${note.name}' is not a runtime decorator. Declare it with "
              "'decorator ${note.name}(...)' or 'annotation ${note.name}:'.",
          note,
        );
      }
    }
    if (owner != null && runtimeDecs.isNotEmpty) {
      model.runtimeDecorators[owner] = runtimeDecs;
    }
  }

  void registerConfig(ConfigDeclaration node) {
    validateType(node.type, node, allowVoid: false);
    final sourceValue = node.value;
    if (node.secret && sourceValue != null) {
      if (sourceValue is Literal) {
        error(
            'E908', 'A secret configuration has a source literal', sourceValue);
      }
      fail('A secret configuration has no source initializer', sourceValue);
    }
    const readable = {'int', 'double', 'bool', 'String'};
    if (!readable.contains(node.type)) {
      fail('Configuration ${node.name} must be int, double, bool, or String',
          node);
    }
    if (!node.secret && sourceValue != null) {
      final value = expression(sourceValue);
      if (!compatible(value, node.type)) {
        fail('Cannot initialize ${node.type} with $value', sourceValue);
      }
    }
    _configType ??= ClassDeclaration('config', 'class', <FieldDeclaration>[],
        const [], const [], const [], node.span);
    final parts = node.name.split('.');
    var type = _configType!;
    for (var i = 0; i < parts.length - 1; i++) {
      type = _configChild(type, parts[i], node.span);
    }
    final leaf = parts.last;
    if (type.fields.any((field) => field.name == leaf)) {
      fail('Configuration ${node.name} is already declared', node);
    }
    final field = FieldDeclaration(
        leaf, node.type, false, false, node.value, node.span,
        isStatic: identical(type, _configType));
    type.fields.add(field);
    model.declarations[field] = Symbol(leaf, leaf, node.type);
    _global.symbols['config'] ??=
        Symbol('config', 'config', 'config', classDeclaration: _configType);
  }

  ClassDeclaration _configChild(
      ClassDeclaration parent, String part, SourceSpan span) {
    final existing = parent.fields.where((field) => field.name == part);
    if (existing.isNotEmpty) {
      final nested = _global.symbols[existing.first.type]?.classDeclaration;
      if (nested == null) {
        fail('Configuration $part is not a group', existing.first);
      }
      return nested;
    }
    final childName =
        parent.name == 'config' ? '_QudsConfig_$part' : '${parent.name}_$part';
    final child = ClassDeclaration(childName, 'class', <FieldDeclaration>[],
        const [], const [], const [], span);
    _global.symbols[childName] =
        Symbol(childName, childName, childName, classDeclaration: child);
    final field = FieldDeclaration(part, childName, false, false, null, span,
        isStatic: identical(parent, _configType));
    parent.fields.add(field);
    model.declarations[field] = Symbol(part, part, childName);
    return child;
  }

  FunctionDeclaration? _instanceCall(Symbol symbol) {
    if (symbol.function != null || symbol.classDeclaration != null) {
      return null;
    }
    return _callOnType(symbol.type);
  }

  /// The instance method `call` on a class value, including an inherited one.
  FunctionDeclaration? _callOnType(String type) {
    if (isNullableType(type) || type.contains('->')) return null;
    final declaration = model.classes[_classKey(type)];
    if (declaration == null) return null;
    final method = _method(declaration, 'call');
    if (method == null || method.isStatic) return null;
    return method;
  }

  String _applyCallMethod(
      CallExpression node, String type, FunctionDeclaration invoked) {
    final declaration = model.classes[_classKey(type)];
    final substitution = _genericSubstitution(type, declaration);
    final parameters = [
      for (final parameter in invoked.parameters)
        Parameter(parameter.name, _substitute(parameter.type, substitution),
            parameter.mutable, parameter.span,
            kind: parameter.kind,
            defaultValue: parameter.defaultValue,
            variadic: parameter.variadic,
            initializing: parameter.initializing)
    ];
    if (invoked.returnType == null &&
        model.declarations[invoked]?.type == '<infer>') {
      analyzeFunction(invoked);
    }
    return _substitute(applyArguments(node, parameters, invoked), substitution);
  }

  String _classKey(String type) {
    var name = type.startsWith('readonly ') ? type.substring(9) : type;
    if (name.endsWith('?')) name = name.substring(0, name.length - 1);
    final open = name.indexOf('<');
    return open < 0 ? name : name.substring(0, open);
  }

  String _substitute(String type, Map<String, String> substitution) =>
      substituteBridgeType(type, substitution);

  String _genericHead(String type) {
    final open = type.indexOf('<');
    return open < 0 ? type : type.substring(0, open);
  }

  Map<String, String> _instantiateToBounds(ClassDeclaration declaration) {
    final fallback = {
      for (final p in declaration.typeParameters) p.name: 'dynamic'
    };
    final result = <String, String>{};
    for (final p in declaration.typeParameters) {
      final bound = p.bound;
      result[p.name] = bound == null || bound.isEmpty
          ? 'dynamic'
          : _substitute(bound, {...fallback, ...result});
    }
    return result;
  }

  String _expandRawGenericEdge(String edge) {
    final open = edge.indexOf('<');
    if (open > 0 && edge.endsWith('>')) return edge;
    final decl = _typeSymbol(edge)?.classDeclaration;
    if (decl == null || decl.typeParameters.isEmpty) return edge;
    final sub = _instantiateToBounds(decl);
    final args = [
      for (final p in decl.typeParameters) sub[p.name] ?? 'dynamic'
    ];
    return '$edge<${args.join(', ')}>';
  }

  Map<String, String> _genericSubstitution(
      String type, ClassDeclaration? declaration,
      {bool rawToBounds = false}) {
    if (declaration == null || declaration.typeParameters.isEmpty) {
      return const {};
    }
    final head = _genericHead(type);
    final named =
        head == declaration.name || head.endsWith('.${declaration.name}');
    if (!named) return const {};
    if (!type.startsWith('$head<') || !type.endsWith('>')) {
      return rawToBounds ? _instantiateToBounds(declaration) : const {};
    }
    final inner = type.substring(head.length + 1, type.length - 1);
    final args = _splitTypes(inner);
    if (args.length != declaration.typeParameters.length) return const {};
    return {
      for (var i = 0; i < args.length; i++)
        declaration.typeParameters[i].name: args[i]
    };
  }

  List<String> _splitTypes(String inner) => splitTypeList(inner);

  Map<String, String>? _extensionMatch(
      ExtensionDeclaration extension, String type) {
    if (extension.typeParameters.isEmpty) {
      return extension.target == type ? const {} : null;
    }
    final names = extension.typeParameters.map((item) => item.name).toSet();
    final matched = _templateMatch(extension.target, type, names);
    if (matched == null) return null;
    for (final parameter in extension.typeParameters) {
      final bound = parameter.bound;
      if (bound == null) continue;
      final arg = matched[parameter.name];
      if (arg == null) return null;
      final expectedBound = _substitute(bound, matched);
      if (!compatible(arg, expectedBound)) return null;
    }
    return matched;
  }

  Map<String, String>? _templateMatch(
      String template, String type, Set<String> names) {
    if (names.contains(template)) return {template: type};
    final templateOpen = template.indexOf('<');
    final typeOpen = type.indexOf('<');
    if (templateOpen < 0 || typeOpen < 0) {
      return template == type ? const {} : null;
    }
    if (template.substring(0, templateOpen) != type.substring(0, typeOpen)) {
      return null;
    }
    if (!template.endsWith('>') || !type.endsWith('>')) return null;
    final left =
        _splitTypes(template.substring(templateOpen + 1, template.length - 1));
    final right = _splitTypes(type.substring(typeOpen + 1, type.length - 1));
    if (left.length != right.length) return null;
    final found = <String, String>{};
    for (var i = 0; i < left.length; i++) {
      final nested = _templateMatch(left[i], right[i], names);
      if (nested == null) return null;
      found.addAll(nested);
    }
    return found;
  }

  String unwrap(String type) => nonNullableType(type);

  bool numeric(String type) => {'int', 'double', 'num'}.contains(type);

  /// `int`, `double`, `num`, or a type parameter bounded by one of them.
  bool _numericOperand(String type) {
    if (numeric(type)) return true;
    final bound = _typeBounds[type];
    return bound != null && numeric(bound);
  }

  String? _eventPayload(String type) {
    if (type.startsWith('Event<') && type.endsWith('>')) {
      return type.substring(6, type.length - 1);
    }
    return null;
  }

  List<String>? _recordParts(String type) {
    if (!type.startsWith('(') ||
        !type.endsWith(')') ||
        functionTypeParts(type) != null) {
      return null;
    }
    return _splitTypes(type.substring(1, type.length - 1));
  }

  List<String>? _deconstructParts(String type) {
    final declaration = _global.symbols[unwrap(type)]?.classDeclaration;
    if (declaration == null) return null;
    final method = _method(declaration, 'deconstruct');
    if (method == null || method.parameters.isNotEmpty) return null;
    final returned = model.declarations[method]?.type ?? method.returnType;
    if (returned == null) return null;
    return _recordParts(returned);
  }

  String _nameof(NameofExpression node) {
    expression(node.target);
    return 'String';
  }

  void _raise(RaiseStatement node) {
    final owner = _thisType == null
        ? null
        : _global.symbols[_thisType!]?.classDeclaration;
    final field = owner?.fields
        .where((item) => item.isEvent && item.name == node.name)
        .firstOrNull;
    if (owner == null || field == null) {
      fail('raise ${node.name} is only valid in the class that declares it',
          node);
    }
    final payload = _eventPayload(field.type) ?? field.type;
    final (parameters, _) = _functionParts(payload);
    final expected =
        parameters.trim().isEmpty ? const <String>[] : _splitTypes(parameters);
    if (node.arguments.length != expected.length) {
      fail('raise ${node.name} expects ${expected.length} arguments', node);
    }
    for (var i = 0; i < expected.length; i++) {
      final argument = expression(node.arguments[i].value);
      final wanted = _parameterType(expected[i]);
      if (wanted.isNotEmpty && !compatible(argument, wanted)) {
        fail('Argument type $argument is incompatible with $wanted',
            node.arguments[i]);
      }
    }
    final symbol = _scope.lookup(node.name);
    model.references[node] =
        Symbol(node.name, symbol?.dartName ?? node.name, payload);
  }

  /// [element] `in` [collection]. A map matches its keys.
  bool _membership(String element, String collection) {
    var type = collection.startsWith('readonly ')
        ? collection.substring(9)
        : collection;
    if (isNullableType(type)) return false;
    type = unwrap(type);
    if (type == 'String') return compatible(element, 'String');
    bool matchesMember(String target) =>
        compatible(element, target) ||
        (model.literalUnions.containsKey(unwrap(target)) &&
            compatible(target, element));
    if (type.startsWith('Map<') && type.endsWith('>')) {
      final parts = _splitTypes(type.substring(4, type.length - 1));
      return parts.length == 2 && matchesMember(parts[0]);
    }
    final inner = _sequenceElement(type);
    return inner != null && matchesMember(inner);
  }

  /// The two positional fields of a record, when [type] is one.
  List<String>? _pairFields(String type) {
    if (!type.startsWith('(') ||
        !type.endsWith(')') ||
        functionTypeParts(type) != null) {
      return null;
    }
    final parts = _splitTypes(type.substring(1, type.length - 1));
    if (parts.length != 2 || parts.any((part) => part.contains(':'))) {
      return null;
    }
    return parts;
  }

  String? _sequenceElement(String type) {
    final native = _nativeShape(type)?.listElement;
    if (native != null) return native;
    if (type.startsWith('List<') && type.endsWith('>')) {
      return type.substring(5, type.length - 1);
    }
    if (type.startsWith('Set<') && type.endsWith('>')) {
      return type.substring(4, type.length - 1);
    }
    if (type.startsWith('Iterable<') && type.endsWith('>')) {
      return type.substring(9, type.length - 1);
    }
    if (type.startsWith('Range<') && type.endsWith('>')) {
      return type.substring(6, type.length - 1);
    }
    return null;
  }

  /// The key and value types of a `Map<K, V>`, preserving `readonly` views.
  List<String>? _mapPairTypes(String type) {
    final readonly = type.startsWith('readonly ');
    final bare = readonly ? type.substring(9) : type;
    if (bare == 'Map') {
      return [
        readonly ? _readonlyView(type, 'Object?') : 'Object?',
        readonly ? _readonlyView(type, 'Object?') : 'Object?',
      ];
    }
    if (!bare.startsWith('Map<') || !bare.endsWith('>')) return null;
    final parts = _splitTypes(bare.substring(4, bare.length - 1));
    if (parts.length != 2) return null;
    return [
      readonly ? _readonlyView(type, parts[0]) : parts[0],
      readonly ? _readonlyView(type, parts[1]) : parts[1],
    ];
  }

  String lambda(Lambda node) {
    final rawExpected = _expected;
    final expected = rawExpected == null
        ? null
        : nonNullableType(stripReadonlyType(rawExpected));
    final expectedParts = expected == null ? null : functionTypeParts(expected);
    final expectedParams = expectedParts != null
        ? _splitTypes(expectedParts.$1)
        : const <String>[];
    for (var i = 0; i < node.parameters.length; i++) {
      final parameter = node.parameters[i];
      if (parameter.type == '<infer>') {
        final fromExpected =
            i < expectedParams.length ? _parameterType(expectedParams[i]) : '';
        if (fromExpected.isNotEmpty) {
          parameterType(parameter, fromExpected);
        } else if (_numericUse(node, parameter.name)) {
          parameterType(parameter, 'int');
        } else {
          error('E302', 'A type cannot be inferred', parameter);
        }
      } else {
        validateType(parameter.type, parameter, allowVoid: false);
        parameterType(parameter, parameter.type);
      }
    }
    final saved = _scope;
    final savedPromoted = Map<String, String>.from(_promoted);
    final savedConsumed = Map<Symbol, SourceSpan>.from(_consumed);
    _promoted.clear();
    // Quds 1.3: preserve flow-narrowed non-null types for immutable outer locals
    // and parameters inside closures (cannot be mutated back to null).
    for (final entry in savedPromoted.entries) {
      final outer = saved.lookup(entry.key);
      if (outer != null &&
          !outer.mutable &&
          !outer.late &&
          !outer.field &&
          !outer.external &&
          outer.function == null &&
          outer.classDeclaration == null &&
          outer.namespace == null) {
        _promoted[entry.key] = entry.value;
      }
    }
    _scope = _Scope(saved);
    final parameterNames = <String>[];
    for (final parameter in node.parameters) {
      _promoted.remove(parameter.name);
      if (parameter.defaultValue case final value?) {
        restrictDefault(value, parameterNames.toSet(),
            node.parameters.map((item) => item.name).toSet());
        final savedDefaultExpected = _expected;
        _expected = model.declarations[parameter]!.type;
        final String actual;
        try {
          actual = expression(value);
        } finally {
          _expected = savedDefaultExpected;
        }
        if (!_acceptExpected(
            value, actual, model.declarations[parameter]!.type)) {
          error(
              'E200',
              'Default type $actual is incompatible with ${model.declarations[parameter]!.type}',
              value);
        }
      }
      _scope.symbols[parameter.name] = model.declarations[parameter]!;
      parameterNames.add(parameter.name);
    }
    final savedDepth = _lambdaDepth;
    final savedAwait = _lambdaAwait;
    final savedGenerator = _lambdaGenerator;
    _lambdaDepth++;
    _lambdaAwait = false;
    _lambdaGenerator = node.generator;
    final rawExpectedReturn = _expected != null
        ? functionTypeParts(nonNullableType(_resolveType(_expected!)))?.$2
        : null;
    final expectedReturn =
        rawExpectedReturn == '<infer>' ? null : rawExpectedReturn;
    final bodyExpectedReturn = (node.isAsync &&
            expectedReturn != null &&
            expectedReturn.startsWith('Future<') &&
            expectedReturn.endsWith('>'))
        ? expectedReturn.substring(7, expectedReturn.length - 1)
        : expectedReturn;
    String type;
    if (node.generator.isNotEmpty) {
      final savedReturn = _returnType;
      String? expectedElement;
      if (node.generator == 'sync' &&
          expectedReturn != null &&
          expectedReturn.startsWith('Iterable<') &&
          expectedReturn.endsWith('>')) {
        expectedElement =
            expectedReturn.substring(9, expectedReturn.length - 1);
      } else if (node.generator == 'async' &&
          expectedReturn != null &&
          expectedReturn.startsWith('Stream<') &&
          expectedReturn.endsWith('>')) {
        expectedElement =
            expectedReturn.substring(7, expectedReturn.length - 1);
      }
      _returnType = expectedElement ?? '<infer>';
      try {
        statements(node.body!);
      } finally {
        final inferred = _returnType;
        _returnType = savedReturn;
        final elem =
            (inferred == null || inferred == '<infer>') ? 'dynamic' : inferred;
        type = node.generator == 'sync' ? 'Iterable<$elem>' : 'Stream<$elem>';
      }
      if (node.generator == 'sync' && _lambdaAwait) {
        error('E803', 'await is not valid inside a sync* generator', node);
      }
    } else if (node.expressionBody case final value?) {
      final savedBodyExpected = _expected;
      _expected = bodyExpectedReturn;
      try {
        type = expression(value);
      } finally {
        _expected = savedBodyExpected;
      }
      if (expectedReturn != null &&
          expectedReturn != 'void' &&
          directUnionType(nonNullableType(_resolveType(expectedReturn))) &&
          _acceptExpected(value, type, expectedReturn)) {
        type = expectedReturn;
      }
    } else {
      final savedReturn = _returnType;
      _returnType = '<infer>';
      statements(node.body!);
      type = 'void';
      for (final statement in node.body!) {
        if (statement is ReturnStatement && statement.value != null) {
          type = model.types[statement.value!] ?? 'void';
          break;
        }
      }
      _returnType = savedReturn;
    }
    if (node.generator.isEmpty && (node.isAsync || _lambdaAwait)) {
      model.asyncLambdas.add(node);
      if (!type.startsWith('Future<')) type = 'Future<$type>';
    }
    _lambdaGenerator = savedGenerator;
    _lambdaAwait = savedAwait;
    _lambdaDepth = savedDepth;
    _scope = saved;
    _promoted
      ..clear()
      ..addAll(savedPromoted);
    _consumed
      ..clear()
      ..addAll(savedConsumed);
    final parts = <String>[];
    final named = <String>[];
    for (final parameter in node.parameters) {
      final declared = model.declarations[parameter]!.type;
      if (parameter.kind == ParameterKind.requiredNamed) {
        named.add('${parameter.name}: $declared required');
      } else if (parameter.kind == ParameterKind.optionalPositional) {
        parts.add('[${parameter.name}: $declared]');
      } else if (parameter.defaultValue != null) {
        named.add('${parameter.name}: $declared = missing');
      } else if (parameter.name == '_') {
        parts.add(declared);
      } else {
        parts.add('${parameter.name}: $declared');
      }
    }
    return '(${[...parts, ...named].join(', ')}) -> $type';
  }

  String _parameterType(String declared) => functionParameterType(declared);

  bool _numericUse(Node root, String name) {
    var found = false;
    walkAst(root, (node) {
      if (node is! BinaryExpression) return;
      if (!const {'+', '-', '*', '/', '~/', '%'}.contains(node.operator)) {
        return;
      }
      walkAst(node, (inner) {
        if (inner is Identifier && inner.name == name) found = true;
      });
    });
    return found;
  }

  void _checkOverride(ClassDeclaration type, FunctionDeclaration method) {
    if (method.isOperator) return;
    final candidates = _superclassMethods(type, method.name);
    if (candidates.isEmpty) return;
    for (final candidate in candidates) {
      final owner = _methodOwners[candidate];
      if (owner != null && model.declarations[candidate]?.type == '<infer>') {
        analyzeMethod(owner, candidate);
      }
    }
    if (_overrideMatch(type, method, candidates) == null) {
      error(
          'E300',
          'override method ${method.name} is incompatible with its superclass',
          method);
    }
  }

  List<FunctionDeclaration> _superclassMethods(
      ClassDeclaration type, String name) {
    final found = <FunctionDeclaration>[];
    void walk(String? raw, ClassDeclaration from) {
      if (raw == null) return;
      final declaration = _typeSymbol(_genericHead(_classMemberType(raw, from)))
          ?.classDeclaration;
      if (declaration == null) return;
      found.addAll([
        for (final method in declaration.methods)
          if (method.name == name && !method.isOperator) method
      ]);
      for (final mixin in declaration.mixins.reversed) {
        walk(mixin, declaration);
      }
      walk(declaration.superclass, declaration);
    }

    for (final mixin in type.mixins.reversed) {
      walk(mixin, type);
    }
    walk(type.superclass, type);
    return found;
  }

  String? _edgeTo(ClassDeclaration type, ClassDeclaration owner,
      [Set<ClassDeclaration>? seen]) {
    final visited = seen ?? <ClassDeclaration>{};
    if (!visited.add(type)) return null;
    String? step(String raw) {
      final declaration = _typeSymbol(_genericHead(_classMemberType(raw, type)))
          ?.classDeclaration;
      if (declaration == null) return null;
      if (identical(declaration, owner)) return raw;
      final nested = _edgeTo(declaration, owner, visited);
      if (nested == null) return null;
      return _substitute(nested, _genericSubstitution(raw, declaration));
    }

    for (final mixin in type.mixins.reversed) {
      final found = step(mixin);
      if (found != null) return found;
    }
    for (final face in type.interfaces) {
      final found = step(face);
      if (found != null) return found;
    }
    final parent = type.superclass;
    if (parent == null) return null;
    return step(parent);
  }

  FunctionDeclaration? _overrideMatch(ClassDeclaration type,
      FunctionDeclaration method, List<FunctionDeclaration> inherited,
      {bool ignoreReturn = false}) {
    for (final candidate in inherited) {
      final owner = _methodOwners[candidate];
      if (owner == null) continue;
      final edge = _edgeTo(type, owner);
      if (edge == null) continue;
      final receiver = _methodReceiver(_classMemberType(edge, type), candidate);
      if (receiver == null) continue;
      if (_methodContractCompatible(method, type, const {}, candidate,
          receiver.$2, _genericSubstitution(receiver.$1, receiver.$2),
          ignoreReturn: ignoreReturn &&
              (model.declarations[method]?.type == '<infer>' ||
                  model.declarations[candidate]?.type == '<infer>'))) {
        return candidate;
      }
    }
    return null;
  }

  (String, String) _functionParts(String type) =>
      functionTypeParts(unwrap(_resolveType(type)))!;

  void parameterType(Parameter parameter, String type) {
    final symbol = create(parameter.name, type, mutable: parameter.mutable);
    model.declarations[parameter] = symbol;
  }

  T _withIteration<T>(Node owner, Symbol? item, T Function() body) {
    _iterationContexts.add((owner, item));
    try {
      return body();
    } finally {
      _iterationContexts.removeLast();
    }
  }

  String _iterationMember(MemberAccess node) {
    final context = _iterationContexts.reversed.where((entry) {
      final span = entry.$1.span;
      return span.file == node.span.file &&
          node.span.offset >= span.offset &&
          node.span.offset < span.offset + span.length;
    }).firstOrNull;
    if (context == null) {
      error('E300', 'Loop context requires an enclosing loop body', node);
    }
    if (!{'index', 'iteration', 'item', 'isFirst', 'isLast', 'prev', 'next'}
        .contains(node.name)) {
      error('E300', 'Unknown loop context property: ${node.name}', node);
    }
    final owner = context.$1;
    final Symbol symbol;
    final String resultType;
    if (node.name == 'item') {
      if (context.$2 == null) {
        error('E300', 'This loop has no item; item requires for-in', node);
      }
      symbol = context.$2!;
      resultType = symbol.type;
    } else if (node.name == 'prev' || node.name == 'next') {
      if (context.$2 == null) {
        error('E300', 'This loop has no item; ${node.name} requires for-in',
            node);
      }
      if (owner is ForStatement && owner.awaiting) {
        error(
            'E300',
            'Loop context \$.${node.name} is not supported in await for loops',
            node);
      }
      symbol = model.loopContextIndexes
          .putIfAbsent(owner, () => create(r'$loopIndex', 'int'));
      model.loopContextBodyIndexes.add(owner);
      model.loopContextSnapshots.putIfAbsent(
          owner, () => create(r'$loopItems', 'List<${context.$2!.type}>'));
      model.loopContextOwners[node] = owner;
      final base = context.$2!.type;
      resultType = isNullableType(base) ? base : '$base?';
    } else if (node.name == 'isLast') {
      if (owner is ForStatement && owner.awaiting) {
        error('E300',
            'Loop context \$.isLast is not supported in await for loops', node);
      }
      final boundedIterable = owner is ForStatement ||
          owner is CollectionFor ||
          (owner is MapComprehension && owner.iterable != null);
      final boundedCount = (owner is RepeatStatement && owner.count != null) ||
          owner is RetryExpression;
      if (!boundedIterable && !boundedCount) {
        error(
          'E300',
          'Loop context \$.isLast requires a bounded loop (for-in, repeat count, comprehension, or retry)',
          node,
        );
      }
      symbol = model.loopContextIndexes
          .putIfAbsent(owner, () => create(r'$loopIndex', 'int'));
      model.loopContextBodyIndexes.add(owner);
      if (boundedIterable) {
        final elemType = context.$2?.type ?? 'dynamic';
        model.loopContextSnapshots
            .putIfAbsent(owner, () => create(r'$loopItems', 'List<$elemType>'));
      } else {
        model.loopContextTotals
            .putIfAbsent(owner, () => create(r'$loopTotal', 'int'));
      }
      model.loopContextOwners[node] = owner;
      resultType = 'bool';
    } else {
      symbol = model.loopContextIndexes
          .putIfAbsent(owner, () => create(r'$loopIndex', 'int'));
      if (!(owner is RepeatStatement &&
          owner.condition != null &&
          node.span.offset >= owner.condition!.span.offset &&
          node.span.offset <
              owner.condition!.span.offset + owner.condition!.span.length)) {
        model.loopContextBodyIndexes.add(owner);
      }
      resultType = node.name == 'isFirst' ? 'bool' : symbol.type;
    }
    model.loopContextMembers[node] = (symbol, node.name);
    // A contextual property is always read-only, even when its item is mutable.
    model.references[node] = Symbol(node.name, symbol.dartName, resultType);
    return resultType;
  }

  String member(MemberAccess node) {
    if (node.object is Identifier && (node.object as Identifier).name == r'$') {
      return _iterationMember(node);
    }
    if (node.object is Identifier) {
      final owner = _scope.lookup((node.object as Identifier).name);
      if (owner != null && owner.namespace != null) {
        _touch(owner);
        model.references[node.object] = owner;
        model.types[node.object] =
            owner.type == 'prefix' ? 'prefix' : owner.type;
        if (node.name == 'loadLibrary') {
          if (!_deferredPrefix((node.object as Identifier).name)) {
            error('E300', 'loadLibrary requires a deferred import', node);
          }
          final symbol = Symbol('loadLibrary', 'loadLibrary', 'Future<void>');
          model.references[node] = symbol;
          return '() -> Future<void>';
        }
        final found = owner.namespace![node.name];
        if (found == null) {
          if (owner.type == 'prefix' &&
              _blockedInternalByPrefix[owner.name]?.contains(node.name) ==
                  true) {
            error(
                'E209',
                'An internal name ${node.name} is used outside its package',
                node);
          }
          if (owner.nativeTop?.isType == true &&
              _nativeShape(owner.type)?.members.containsKey(node.name) ==
                  true) {
            fail('Instance member ${node.name} is used on the type', node);
          }
          if (!owner.external) {
            fail(
                _hinted(
                    'Name ${node.name} is not defined',
                    node.name,
                    owner.namespace!.keys
                        .where((name) => !name.startsWith('_'))),
                node);
          }
          final created =
              Symbol(node.name, node.name, 'dynamic', external: true);
          owner.namespace![node.name] = created;
          model.references[node] = created;
          return 'dynamic';
        }
        model.references[node] = found;
        _touch(found);
        final signature = _qudsFunctionValue(found, node) ??
            _nativeFunctionValue(found, node) ??
            found.type;
        if (signature.contains(' | ') &&
            node.object is Identifier &&
            !model.providerUnionFunctions.contains(found.function)) {
          model.unionExpressionPrefixes[node] =
              '${(node.object as Identifier).name}.';
        }
        return signature;
      }
    }
    final raw = expression(node.object);
    final nested = model.references[node.object]?.namespace?[node.name];
    final owner = model.references[node.object];
    if (nested != null && owner?.type != 'prefix') {
      if (owner != null) _touch(owner);
      model.references[node] = nested;
      return _qudsFunctionValue(nested, node) ??
          _nativeFunctionValue(nested, node) ??
          nested.type;
    }
    final type = raw.startsWith('readonly ') ? raw.substring(9) : raw;
    final nullableExtension = isNullableType(type) &&
        !node.nullAware &&
        _extensions(type, node.name).isNotEmpty;
    if (isNullableType(type) && !node.nullAware && !nullableExtension) {
      error('E308',
          'A nullable value is used where a non-null value is required', node);
    }
    var base = unwrap(type);
    final eventPayload = _eventPayload(base);
    if (eventPayload != null) {
      if (node.name != 'add') fail('No member ${node.name} on an event', node);
      final shown = '($eventPayload) -> void';
      model.references[node] = Symbol('add', 'add', shown);
      return node.nullAware || isNullableType(type)
          ? nullableType(shown)
          : shown;
    }
    final unitInfo = model.units[base];
    if (unitInfo != null) {
      if (node.name == 'value') {
        final valType = node.nullAware || isNullableType(type)
            ? nullableType(unitInfo.underlyingType)
            : unitInfo.underlyingType;
        model.references[node] = Symbol('value', 'value', valType);
        return _readonlyView(raw, valType);
      }
      if (node.name == 'toString') {
        const fnType = '() -> String';
        model.references[node] = Symbol('toString', 'toString', fnType);
        return node.nullAware || isNullableType(type)
            ? nullableType(fnType)
            : fnType;
      }
      error('E300', 'No member ${node.name} on unit $base', node);
    }
    final bijInfo = model.bijections[base];
    if (bijInfo != null) {
      if (node.name == 'forward') {
        final t = 'Map<${bijInfo.leftType}, ${bijInfo.rightType}>';
        model.references[node] = Symbol('forward', 'forward', t);
        return t;
      }
      if (node.name == 'backward') {
        final t = 'Map<${bijInfo.rightType}, ${bijInfo.leftType}>';
        model.references[node] = Symbol('backward', 'backward', t);
        return t;
      }
      if (node.name == 'lefts') {
        final t = 'List<${bijInfo.leftType}>';
        model.references[node] = Symbol('lefts', 'lefts', t);
        return t;
      }
      if (node.name == 'rights') {
        final t = 'List<${bijInfo.rightType}>';
        model.references[node] = Symbol('rights', 'rights', t);
        return t;
      }
      if (node.name == 'length') {
        model.references[node] = Symbol('length', 'length', 'int');
        return 'int';
      }
      if (node.name == 'containsLeft') {
        final t = '(${bijInfo.leftType}) -> bool';
        model.references[node] = Symbol('containsLeft', 'containsLeft', t);
        return t;
      }
      if (node.name == 'containsRight') {
        final t = '(${bijInfo.rightType}) -> bool';
        model.references[node] = Symbol('containsRight', 'containsRight', t);
        return t;
      }
      if (bijInfo.toRightAccessor != null &&
          node.name == bijInfo.toRightAccessor) {
        final t = '(${bijInfo.leftType}) -> ${nullableType(bijInfo.rightType)}';
        model.references[node] = Symbol(node.name, node.name, t);
        return t;
      }
      if (bijInfo.toLeftAccessor != null &&
          node.name == bijInfo.toLeftAccessor) {
        final t = '(${bijInfo.rightType}) -> ${nullableType(bijInfo.leftType)}';
        model.references[node] = Symbol(node.name, node.name, t);
        return t;
      }
      error('E300', 'No member ${node.name} on bijection $base', node);
    }
    final flagsInfo = model.flags[base];
    if (flagsInfo != null) {
      final isStaticRef = node.object is Identifier &&
          (node.object as Identifier).name == flagsInfo.name;
      if (isStaticRef && flagsInfo.members.containsKey(node.name)) {
        model.references[node] = Symbol(node.name, node.name, flagsInfo.name);
        return flagsInfo.name;
      }
      if (isStaticRef && node.name == 'fromNames') {
        final t = '(List<String>) -> ${flagsInfo.name}';
        model.references[node] = Symbol('fromNames', 'fromNames', t);
        return t;
      }
      if (!isStaticRef) {
        if (node.name == 'bits') {
          final t = node.nullAware || isNullableType(type)
              ? nullableType(flagsInfo.bitsType)
              : flagsInfo.bitsType;
          model.references[node] = Symbol('bits', 'bits', t);
          return t;
        }
        if (node.name == 'isEmpty' || node.name == 'isNotEmpty') {
          final t = node.nullAware || isNullableType(type) ? 'bool?' : 'bool';
          model.references[node] = Symbol(node.name, node.name, t);
          return t;
        }
        if (node.name == 'names') {
          final t = node.nullAware || isNullableType(type)
              ? 'List<String>?'
              : 'List<String>';
          model.references[node] = Symbol('names', 'names', t);
          return t;
        }
        if (node.name == 'contains') {
          final t = '(${flagsInfo.name}) -> bool';
          model.references[node] = Symbol('contains', 'contains', t);
          return node.nullAware || isNullableType(type) ? nullableType(t) : t;
        }
        if (node.name == 'toString') {
          const t = '() -> String';
          model.references[node] = Symbol('toString', 'toString', t);
          return node.nullAware || isNullableType(type) ? nullableType(t) : t;
        }
      }
      error('E300', 'No member ${node.name} on flags $base', node);
    }
    final litUnionInfo = model.literalUnions[base];
    if (litUnionInfo != null) {
      final isStaticRef = node.object is Identifier &&
          (node.object as Identifier).name == litUnionInfo.name;
      if (isStaticRef) {
        if (node.name == 'values') {
          final t = 'List<${litUnionInfo.name}>';
          model.references[node] = Symbol('values', 'values', t);
          return t;
        }
        error('E300', 'No static member ${node.name} on literal union $base',
            node);
      }
      base = litUnionInfo.baseType;
    }
    if (base.startsWith('QudsRegex<') && base.endsWith('>')) {
      final inner = base.substring(10, base.length - 1).trim();
      final isNull = node.nullAware || isNullableType(type);
      String? mType;
      switch (node.name) {
        case 'pattern':
          mType = isNull ? 'String?' : 'String';
        case 'raw':
          mType = isNull ? 'RegExp?' : 'RegExp';
        case 'matches' || 'exactMatch':
          mType = isNull ? '((String) -> bool)?' : '(String) -> bool';
        case 'parse':
          final fn = '(String) -> ${nullableType(inner)}';
          mType = isNull ? '($fn)?' : fn;
        case 'parseAll':
          final fn = '(String) -> List<$inner>';
          mType = isNull ? '($fn)?' : fn;
        case 'replaceAll' || 'replaceFirst':
          mType = isNull
              ? '((String, String) -> String)?'
              : '(String, String) -> String';
        case 'split':
          mType = isNull
              ? '((String) -> List<String>)?'
              : '(String) -> List<String>';
        case 'toString':
          mType = isNull ? '(() -> String)?' : '() -> String';
      }
      if (mType != null) {
        model.references[node] = Symbol(node.name, node.name, mType);
        return _readonlyView(raw, mType);
      }
      error('E300', 'No member ${node.name} on $base', node);
    }
    if (node.name == 'length' &&
        (base == 'String' ||
            base.startsWith('List<') ||
            base.startsWith('Set<') ||
            base.startsWith('Map<'))) {
      final lengthType =
          node.nullAware || isNullableType(type) ? 'int?' : 'int';
      return _readonlyView(raw, lengthType);
    }
    if (base == 'dynamic') return _readonlyView(raw, 'dynamic');
    if (base.startsWith('(') &&
        base.endsWith(')') &&
        functionTypeParts(base) == null) {
      final positional = <String>[];
      final named = <String, String>{};
      for (final field in splitRecordTypeFields(base)) {
        if (field.$1 != null) {
          named[field.$1!] = field.$2;
        } else {
          positional.add(field.$2);
        }
      }
      String? fieldType;
      if (node.name.startsWith(r'$')) {
        final idx = int.tryParse(node.name.substring(1));
        if (idx != null && idx >= 1 && idx <= positional.length) {
          fieldType = positional[idx - 1];
        }
      } else if (named.containsKey(node.name)) {
        fieldType = named[node.name];
      }
      if (fieldType != null) {
        model.references[node] = Symbol(node.name, node.name, fieldType);
        final resolvedField = node.nullAware || isNullableType(type)
            ? nullableType(fieldType)
            : fieldType;
        return _readonlyView(raw, resolvedField);
      }
    }
    final look = nullableExtension ? type : (_typeBounds[base] ?? base);
    if (look.contains(' & ')) {
      final parts = look.split(' & ').map((p) => p.trim()).toList();
      for (final part in parts) {
        final found = memberType(part, node.name);
        if (found == null) continue;
        if (part != parts.first) {
          model.intersectionCasts[node] = part;
        }
        model.references[node] =
            Symbol(node.name, _dartMember(part, node.name), found);
        final foundType = node.nullAware || isNullableType(type)
            ? nullableType(found)
            : found;
        return _readonlyView(raw, foundType);
      }
    }
    final declaration = _typeSymbol(_genericHead(look))?.classDeclaration;
    if (node.name == 'instance' &&
        declaration != null &&
        declaration.modifiers.contains('singleton')) {
      return declaration.name;
    }
    final onType = _isTypeReference(node.object);
    if (declaration != null && declaration.kind == 'enum') {
      if (onType) {
        if (node.name == 'values') {
          model.references[node] = Symbol('values', 'values', 'List<$look>');
          return 'List<$look>';
        }
        final matched =
            declaration.cases.where((item) => item.name == node.name).toList();
        if (matched.isNotEmpty) {
          final item = matched.single;
          model.references[node] = Symbol(item.name, item.name, look,
              classDeclaration: declaration, classCase: item);
          return look;
        }
      } else {
        if (node.name == 'name') {
          model.references[node] = Symbol('name', 'name', 'String');
          return node.nullAware || isNullableType(type) ? 'String?' : 'String';
        }
        if (node.name == 'index') {
          model.references[node] = Symbol('index', 'index', 'int');
          return node.nullAware || isNullableType(type) ? 'int?' : 'int';
        }
      }
    }
    if (declaration != null) {
      final field =
          _fieldsOf(declaration).where((item) => item.name == node.name);
      final namedMethods = field.isNotEmpty
          ? const <FunctionDeclaration>[]
          : _methods(declaration, node.name);
      final matching =
          namedMethods.where((method) => method.isStatic == onType).toList();
      if ((field.isNotEmpty || namedMethods.isNotEmpty) &&
          (field.isNotEmpty
              ? field.first.isStatic != onType
              : matching.isEmpty)) {
        final isStatic = field.isNotEmpty
            ? field.first.isStatic
            : namedMethods.first.isStatic;
        fail(
            isStatic
                ? 'Static member ${node.name} is used on an instance'
                : 'Instance member ${node.name} is used on the type',
            node);
      }
    }
    final found = memberType(look, node.name);
    if (found != null) {
      if (declaration != null) _checkMember(declaration, node.name, node);
      final substituted = _selfType(found, declaration, look);
      final classOwns = declaration != null &&
          (_method(declaration, node.name) != null ||
              _fieldsOf(declaration).any((item) => item.name == node.name));
      final extensions = classOwns
          ? const <FunctionDeclaration>[]
          : _extensions(look, node.name);
      final accessedMethods = declaration == null
          ? const <FunctionDeclaration>[]
          : _methods(declaration, node.name)
              .where((method) => method.isStatic == onType)
              .toList();
      final accessedMethod = accessedMethods.length > 1
          ? _selectMethodValue(node, accessedMethods)
          : (accessedMethods.length == 1 ? accessedMethods.single : null);
      final accessedExtension =
          extensions.length == 1 ? extensions.single : null;
      final readMethod = accessedMethod ?? accessedExtension;
      if (raw.startsWith('readonly ') &&
          readMethod != null &&
          !isReadonlyMethod(readMethod)) {
        error('E307', 'A readonly reference cannot expose a mutating method',
            node);
      }
      if (accessedMethod != null && declaration != null) {
        final methodValue =
            _qudsMethodValue(node, raw, look, declaration, accessedMethod);
        if (methodValue != null) return methodValue;
      }
      if (accessedExtension != null &&
          (accessedExtension.typeParameters.isNotEmpty ||
              _valueNeedsLowering(accessedExtension) ||
              identical(node, _nativeInstantiationTarget))) {
        final extensionValue =
            _qudsExtensionValue(node, raw, look, accessedExtension);
        if (extensionValue != null) return extensionValue;
      }
      final extensionSymbol =
          extensions.length == 1 ? model.declarations[extensions.single] : null;
      if (extensionSymbol != null) {
        model.references[node] = extensionSymbol;
        _touch(extensionSymbol);
      } else {
        final properties = classOwns
            ? const <PropertyDeclaration>[]
            : _extensionProperties(look, node.name);
        final property = properties.length == 1 ? properties.single : null;
        final dart = property == null
            ? _dartMember(_genericHead(look), node.name)
            : property.visibility == 'private' && !property.name.startsWith('_')
                ? '_${property.name}'
                : property.name;
        model.references[node] = Symbol(node.name, dart, substituted);
      }
      if (substituted.contains('->')) return substituted;
      final foundType = node.nullAware || isNullableType(type)
          ? nullableType(substituted)
          : substituted;
      return _readonlyView(raw, foundType);
    }
    final numberGetter = _numberGetter(base, node.name);
    if (numberGetter != null) {
      model.references[node] = Symbol(node.name, node.name, numberGetter);
      final foundType = node.nullAware || isNullableType(type)
          ? nullableType(numberGetter)
          : numberGetter;
      return _readonlyView(raw, foundType);
    }
    final builtin = _collectionGetter(base, node.name);
    if (builtin != null) {
      model.references[node] = Symbol(node.name, node.name, builtin);
      final foundType = node.nullAware || isNullableType(type)
          ? nullableType(builtin)
          : builtin;
      return _readonlyView(raw, foundType);
    }
    final sdk = _sdkMember(base, node.name);
    if (sdk != null &&
        model.references[node.object]?.nativeTop?.isType == true) {
      fail('Instance member ${node.name} is used on the type', node);
    }
    if (sdk != null && !sdk.getter) {
      if (raw.startsWith('readonly ')) {
        error(
            'E307',
            'A readonly reference cannot expose an unchecked native method',
            node);
      }
      final symbol = _dartMemberSymbol(sdk, sdk.type);
      model.references[node] = symbol;
      final value = _nativeFunctionValue(symbol, node)!;
      return node.nullAware ? nullableType(value) : value;
    }
    if (sdk != null && sdk.getter) {
      model.references[node] = _dartMemberSymbol(sdk, sdk.type);
      final dartGetter = sdk.type;
      final foundType = node.nullAware || isNullableType(type)
          ? nullableType(dartGetter)
          : dartGetter;
      return _readonlyView(raw, foundType);
    }
    if (_jsInterop) {
      final jsTarget = _dartHead(nonNullableType(base));
      final jsSimple = jsTarget.contains('.')
          ? jsTarget.substring(jsTarget.lastIndexOf('.') + 1)
          : jsTarget;
      String? jsType;
      if (node.name == 'toJS') {
        if (jsSimple == 'String') {
          jsType = _typeSymbol('JSString')?.type ?? 'JSString';
        } else if (jsSimple == 'int' ||
            jsSimple == 'double' ||
            jsSimple == 'num') {
          jsType = _typeSymbol('JSNumber')?.type ?? 'JSNumber';
        } else if (jsSimple == 'bool') {
          jsType = _typeSymbol('JSBoolean')?.type ?? 'JSBoolean';
        }
      } else if (node.name == 'toDart') {
        if (jsSimple == 'JSString') {
          jsType = 'String';
        } else if (jsSimple == 'JSBoolean') {
          jsType = 'bool';
        } else if (jsSimple == 'JSBoxedDartObject') {
          jsType = 'Object';
        }
      } else if (node.name == 'toDartInt' && jsSimple == 'JSNumber') {
        jsType = 'int';
      } else if (node.name == 'toDartDouble' && jsSimple == 'JSNumber') {
        jsType = 'double';
      } else if (node.name == 'toJSBox' && jsSimple != 'void') {
        jsType = _typeSymbol('JSBoxedDartObject')?.type ?? 'JSBoxedDartObject';
      } else if (node.name == 'isDefinedAndNotNull' ||
          node.name == 'isUndefinedOrNull') {
        jsType = 'bool';
      }
      if (jsType != null) {
        model.references[node] = Symbol(node.name, node.name, jsType);
        return node.nullAware || isNullableType(type)
            ? nullableType(jsType)
            : jsType;
      }
    }
    if (node.name == 'hashCode' && type != 'void') {
      model.references[node] = Symbol('hashCode', 'hashCode', 'int');
      return node.nullAware ? 'int?' : 'int';
    }
    fail(
        _hinted('No member ${node.name} on $type', node.name,
            _memberCandidates(type)),
        node);
  }

  String? _qudsMethodValue(Expression node, String raw, String receiverType,
      ClassDeclaration declaration, FunctionDeclaration method) {
    final explicit = identical(node, _nativeInstantiationTarget)
        ? _nativeInstantiationArguments
        : null;
    final owner = _methodReceiver(receiverType, method);
    if (owner == null || !owner.$2.methods.contains(method)) {
      error('E910', 'This method value needs unambiguous owner metadata', node);
    }
    final ownerDeclaration = owner.$2;
    if (method.isStatic && ownerDeclaration != declaration) {
      model.staticValueOwners[node] = _genericHead(owner.$1);
    }
    final classArguments = {
      ..._genericSubstitution(owner.$1, ownerDeclaration)
    }..removeWhere((key, _) => method.typeParameters.any((p) => p.name == key));
    final declared = model.declarations[method]!;
    if (declared.type == '<infer>' && !_checking.contains(method)) {
      analyzeMethod(ownerDeclaration, method);
    }
    if (declared.type == '<infer>') {
      error('E302', 'A method value needs an inferred or declared result type',
          node);
    }
    String specialize(String type) => _selfType(
        _substitute(_qualifiedMethodType(type, ownerDeclaration, method),
            classArguments),
        declaration,
        receiverType);
    final parameterTypes = [
      for (final p in method.parameters) specialize(p.type)
    ];
    final returned = specialize(declared.type);
    final bounds = {
      for (final p in method.typeParameters)
        if (p.bound != null) p.name: specialize(p.bound!)
    };
    final expected =
        _expected == null ? null : nonNullableType(_resolveType(_expected!));
    final contextual = expected != null && functionTypeParts(expected) != null;
    List<String> arguments;
    if (explicit != null) {
      arguments = explicit;
    } else if (method.typeParameters.isEmpty) {
      arguments = const [];
    } else {
      if (!contextual) {
        error(
            'E302',
            'A generic method value needs type arguments or a function context',
            node);
      }
      arguments = _inferNativeFunctionValue(
          Symbol(method.name, declared.dartName, returned), node, [
        for (var i = 0; i < method.parameters.length; i++)
          (
            method.parameters[i].name,
            method.parameters[i].variadic
                ? '...${parameterTypes[i]}'
                : parameterTypes[i]
          )
      ], {
        for (final parameter in method.parameters)
          if (parameter.isNamed) parameter.name
      }, {
        for (final parameter in method.parameters)
          if (parameter.isNamed) parameter.name
      }, {
        for (final p in method.typeParameters)
          p.name: bounds[p.name] ?? 'Object?'
      });
    }
    final substitution = _checkTypeArguments(
        method.name, method.typeParameters, arguments, node,
        bounds: bounds);
    final result = _substitute(returned, substitution);
    final specialized = [
      for (final type in parameterTypes) _substitute(type, substitution)
    ];
    final viewed = _readonlyView(raw, result);
    if (viewed != result) model.qudsValueResultGuards[node] = viewed;
    final exposed = viewed;
    final signature =
        _callableSignature(method.parameters, specialized, exposed);
    if (contextual && !compatible(signature, expected)) {
      fail('Method value $signature is incompatible with $expected', node);
    }
    model.references[node] = Symbol(method.name, declared.dartName, exposed,
            library: declared.library, documentation: method.documentation)
        .withFunction(method);
    model.validatedQudsFunctionValues.add(node);
    _rememberValueLowering(node, method, arguments, specialized,
        staticOwner: model.staticValueOwners[node]);
    if (explicit == null && arguments.isNotEmpty) {
      model.contextualFunctionArguments[node] = arguments;
    }
    if (method.parameters.any((p) => p.defaultValue != null) &&
        !_checking.contains(method)) {
      analyzeMethod(ownerDeclaration, method);
    }
    return node is MemberAccess && node.nullAware
        ? nullableType(signature)
        : signature;
  }

  String? _qudsExtensionValue(MemberAccess node, String raw,
      String receiverType, FunctionDeclaration method) {
    final explicit = identical(node, _nativeInstantiationTarget)
        ? _nativeInstantiationArguments
        : null;
    ExtensionDeclaration? extension;
    for (final item in model.extensions) {
      if (item.methods.contains(method)) extension = item;
    }
    if (extension != null &&
        method.parameters.any((parameter) => parameter.defaultValue != null) &&
        !_checking.contains(method)) {
      analyzeExtension(extension, method);
    }
    final declared = model.declarations[method]!;
    if (declared.type == '<infer>') {
      error('E302', 'A method value needs an inferred or declared result type',
          node);
    }
    final classArguments = _extensionSubstitution(receiverType, method);
    String specialize(String type) => _substitute(type, classArguments);
    final parameterTypes = [
      for (final parameter in method.parameters) specialize(parameter.type)
    ];
    final returned = specialize(declared.type);
    final bounds = {
      for (final parameter in method.typeParameters)
        if (parameter.bound != null)
          parameter.name: specialize(parameter.bound!)
    };
    final expected =
        _expected == null ? null : nonNullableType(_resolveType(_expected!));
    final contextual = expected != null && functionTypeParts(expected) != null;
    List<String> arguments;
    if (explicit != null) {
      arguments = explicit;
    } else if (method.typeParameters.isEmpty) {
      arguments = const [];
    } else {
      if (!contextual) {
        error(
            'E302',
            'A generic method value needs type arguments or a function context',
            node);
      }
      arguments = _inferNativeFunctionValue(
          Symbol(method.name, declared.dartName, returned), node, [
        for (var i = 0; i < method.parameters.length; i++)
          (
            method.parameters[i].name,
            method.parameters[i].variadic
                ? '...${parameterTypes[i]}'
                : parameterTypes[i]
          )
      ], {
        for (final parameter in method.parameters)
          if (parameter.isNamed) parameter.name
      }, {
        for (final parameter in method.parameters)
          if (parameter.isNamed) parameter.name
      }, {
        for (final parameter in method.typeParameters)
          parameter.name: bounds[parameter.name] ?? 'Object?'
      });
    }
    final substitution = _checkTypeArguments(
        method.name, method.typeParameters, arguments, node,
        bounds: bounds);
    final actualResult = _substitute(returned, substitution);
    final result = _readonlyView(raw, actualResult);
    if (result != actualResult) model.qudsValueResultGuards[node] = result;
    final specialized = [
      for (final type in parameterTypes) _substitute(type, substitution)
    ];
    final signature =
        _callableSignature(method.parameters, specialized, result);
    if (contextual && !compatible(signature, expected)) {
      fail('Method value $signature is incompatible with $expected', node);
    }
    if (raw.startsWith('readonly ') && !isReadonlyMethod(method)) {
      error(
          'E307', 'A readonly reference cannot expose a mutating method', node);
    }
    model.references[node] = Symbol(method.name, declared.dartName, result,
            library: declared.library, documentation: method.documentation)
        .withFunction(method);
    model.validatedQudsFunctionValues.add(node);
    _rememberValueLowering(node, method, arguments, specialized);
    if (explicit == null && arguments.isNotEmpty) {
      model.contextualFunctionArguments[node] = arguments;
    }
    return node.nullAware ? nullableType(signature) : signature;
  }

  bool _isTypeReference(Expression node) {
    if (node is! Identifier && node is! MemberAccess) return false;
    final symbol = model.references[node];
    return symbol?.classDeclaration != null && symbol!.classCase == null;
  }

  bool _containsAwait(Expression node) => switch (node) {
        AwaitExpression() ||
        AwaitAllExpression() ||
        AwaitRaceExpression() ||
        AwaitSettledExpression() ||
        AwaitIsolateExpression() ||
        TimeoutExpression() =>
          true,
        RetryExpression(
          :final attempts,
          :final delay,
          :final backoff,
          :final whenCondition,
          :final bodyExpr,
          :final bodyStmts
        ) =>
          delay != null ||
              _containsAwait(attempts) ||
              (backoff != null && _containsAwait(backoff)) ||
              (whenCondition != null && _containsAwait(whenCondition)) ||
              (bodyExpr != null && _containsAwait(bodyExpr)) ||
              (bodyStmts != null && _statementsContainAwait(bodyStmts)),
        UnaryExpression() => _containsAwait(node.operand),
        BinaryExpression() =>
          _containsAwait(node.left) || _containsAwait(node.right),
        CallExpression() => _containsAwait(node.callee) ||
            node.arguments.any((argument) => _containsAwait(argument.value)),
        MemberAccess() => _containsAwait(node.object),
        SliceExpression() => _containsAwait(node.object) ||
            (node.start != null && _containsAwait(node.start!)) ||
            (node.end != null && _containsAwait(node.end!)) ||
            (node.step != null && _containsAwait(node.step!)),
        MultiIndexExpression() => _containsAwait(node.object) ||
            node.axes.any((a) =>
                (a.start != null && _containsAwait(a.start!)) ||
                (a.end != null && _containsAwait(a.end!)) ||
                (a.step != null && _containsAwait(a.step!))),
        FormatSpecExpression() => _containsAwait(node.value),
        WalrusExpression() => _containsAwait(node.value),
        GeneratorExpression() => _containsAwait(node.body.iterable) ||
            (node.body.filter != null && _containsAwait(node.body.filter!)) ||
            node.body.body.any(_containsAwait),
        ChainComparison() => node.operands.any(_containsAwait),
        _ => false,
      };

  String _classMemberType(String type, ClassDeclaration owner) {
    final home = model.libraryOf[owner];
    if (home == null || home.isEmpty || home == _activeLibrary) return type;
    _libraryScope(home);
    return _libraryType(type, home,
        shadows: owner.typeParameters.map((item) => item.name).toSet());
  }

  String? memberType(String type, String name,
      [Set<String> visited = const {}, bool inheritedNative = false]) {
    if (type == 'ConversionError' && name == 'message') return 'String';
    if (type.startsWith('Optional<') && type.endsWith('>')) {
      final inner = type.substring(9, type.length - 1).trim();
      if (name == 'isPresent') return 'bool';
      if (name == 'value') return nullableType(inner);
    }
    if (type.startsWith('QudsRegex<') && type.endsWith('>')) {
      final inner = type.substring(10, type.length - 1).trim();
      switch (name) {
        case 'pattern':
          return 'String';
        case 'raw':
          return 'RegExp';
        case 'matches' || 'exactMatch':
          return '(String) -> bool';
        case 'parse':
          return '(String) -> ${nullableType(inner)}';
        case 'parseAll':
          return '(String) -> List<$inner>';
        case 'replaceAll' || 'replaceFirst':
          return '(String, String) -> String';
        case 'split':
          return '(String) -> List<String>';
        case 'toString':
          return '() -> String';
      }
    }
    final head = _genericHead(type);
    if (visited.contains(head)) return null;
    final nextVisited = {...visited, head};
    final declaration = _typeSymbol(_genericHead(type))?.classDeclaration;
    if (declaration != null) {
      final substitution = _genericSubstitution(type, declaration);
      String instantiate(String raw) =>
          _substitute(_classMemberType(raw, declaration), substitution);
      for (final field in declaration.fields) {
        if (field.name == name) {
          if (field.lazyBody != null && !_analyzedLazy.contains(field)) {
            analyzeLazy(declaration, field);
          }
          return instantiate(model.declarations[field]?.type ?? field.type);
        }
      }
      for (final property in declaration.properties) {
        if (property.name == name) return instantiate(property.type);
      }
      for (final method in declaration.methods) {
        if (method.name == name) return instantiate(functionType(method));
      }
      for (final mixin in declaration.mixins.reversed) {
        final inherited =
            memberType(instantiate(mixin), name, nextVisited, true);
        if (inherited != null) return inherited;
      }
      if (declaration.superclass != null) {
        final inherited = memberType(
            _expandRawGenericEdge(instantiate(declaration.superclass!)),
            name,
            nextVisited,
            true);
        if (inherited != null) return inherited;
      }
    }
    final native = inheritedNative ? _nativeShape(type)?.members[name] : null;
    if (native != null) {
      if (native.getter) return native.type;
      return '(${native.parameters.map((p) => p.$2).join(', ')}) -> ${native.type}';
    }
    final extensions = _extensions(type, name);
    final properties = _extensionProperties(type, name);
    if (extensions.length + properties.length > 1) {
      error('E205', 'Two extensions define $name and neither is more specific',
          extensions.isEmpty ? properties.first : extensions.first);
    }
    if (properties.length == 1) return properties.single.type;
    if (extensions.length == 1) return functionType(extensions.single);
    return null;
  }

  List<PropertyDeclaration> _propertiesOf(ClassDeclaration type) {
    final inherited = <PropertyDeclaration>[];
    final visited = <ClassDeclaration>{type};
    var name = type.superclass;
    while (name != null) {
      final parent = _typeSymbol(_genericHead(name))?.classDeclaration;
      if (parent == null || !visited.add(parent)) break;
      inherited.insertAll(0, parent.properties);
      name = parent.superclass;
    }
    return [...inherited, ...type.properties];
  }

  String _dartMember(String type, String name) {
    final declaration = _typeSymbol(_genericHead(type))?.classDeclaration;
    if (declaration == null) return name;
    for (final field in declaration.fields) {
      if (field.name == name) {
        return field.visibility == 'private' && !name.startsWith('_')
            ? '_$name'
            : name;
      }
    }
    for (final property in declaration.properties) {
      if (property.name == name) {
        return property.visibility == 'private' && !name.startsWith('_')
            ? '_$name'
            : name;
      }
    }
    for (final method in declaration.methods) {
      if (method.name == name) {
        return model.declarations[method]?.dartName ?? name;
      }
    }
    final parent = declaration.superclass;
    if (parent == null) return name;
    return _dartMember(parent, name);
  }

  List<FieldDeclaration> _fieldsOf(ClassDeclaration type,
      [Set<ClassDeclaration> visited = const {}]) {
    final cached = model.classFields[type];
    if (cached != null) return cached;
    if (visited.contains(type)) error('E700', 'Cyclic class inheritance', type);
    final inherited = <FieldDeclaration>[];
    final edge = type.superclass;
    if (edge != null) {
      final parent = _typeSymbol(_genericHead(_classMemberType(edge, type)))
          ?.classDeclaration;
      if (parent != null) {
        final substitution =
            _genericSubstitution(edge, parent, rawToBounds: true);
        for (final field in _fieldsOf(parent, {...visited, type})) {
          inherited.add(FieldDeclaration(
              field.name,
              _substitute(_classMemberType(field.type, parent), substitution),
              field.mutable,
              field.requiredField,
              field.initializer,
              field.span,
              visibility: field.visibility,
              isStatic: field.isStatic,
              isConst: field.isConst,
              isEvent: field.isEvent,
              lazyBody: field.lazyBody));
        }
      }
    }
    return model.classFields[type] = [...inherited, ...type.fields];
  }

  FunctionDeclaration? _method(ClassDeclaration type, String name,
      {int? arity, Set<ClassDeclaration> visited = const {}}) {
    if (arity != null) {
      if (visited.contains(type)) return null;
      final nextVisited = {...visited, type};
      for (final method in type.methods) {
        if (method.name == name && method.parameters.length == arity) {
          return method;
        }
      }
      for (final mixin in type.mixins.reversed) {
        final declaration =
            _typeSymbol(_genericHead(_classMemberType(mixin, type)))
                ?.classDeclaration;
        if (declaration == null) continue;
        final found =
            _method(declaration, name, arity: arity, visited: nextVisited);
        if (found != null) return found;
      }
      final parent = type.superclass == null
          ? null
          : _typeSymbol(_genericHead(_classMemberType(type.superclass!, type)))
              ?.classDeclaration;
      if (parent != null) {
        return _method(parent, name, arity: arity, visited: nextVisited);
      }
      return null;
    }
    return _methods(type, name, visited: visited).firstOrNull;
  }

  List<FunctionDeclaration> _operatorMethods(
    ClassDeclaration type,
    String name, {
    int? arity,
    Set<ClassDeclaration> visited = const {},
  }) {
    if (visited.contains(type)) return const [];
    final nextVisited = {...visited, type};
    final found = <FunctionDeclaration>[
      for (final method in type.methods)
        if (method.isOperator &&
            method.name == name &&
            (arity == null || method.parameters.length == arity))
          method,
    ];
    for (final mixin in type.mixins.reversed) {
      final declaration =
          _typeSymbol(_genericHead(_classMemberType(mixin, type)))
              ?.classDeclaration;
      if (declaration == null) continue;
      found.addAll(_operatorMethods(declaration, name,
          arity: arity, visited: nextVisited));
    }
    final parent = type.superclass == null
        ? null
        : _typeSymbol(_genericHead(_classMemberType(type.superclass!, type)))
            ?.classDeclaration;
    if (parent != null) {
      found.addAll(
          _operatorMethods(parent, name, arity: arity, visited: nextVisited));
    }
    return found;
  }

  FunctionDeclaration? _selectClassOperator(
    ClassDeclaration owner,
    String receiverType,
    String op,
    List<String> argTypes,
  ) {
    FunctionDeclaration? best;
    var bestScore = -1;
    final head = _genericHead(unwrap(receiverType));
    for (final method in _operatorMethods(owner, op, arity: argTypes.length)) {
      var score = 0;
      var matched = true;
      for (var i = 0; i < argTypes.length; i++) {
        final expected =
            _qualifyType(head, method.parameters[i].type, owner.name);
        if (expected != '<field>' && !compatible(argTypes[i], expected)) {
          matched = false;
          break;
        }
        if (expected == '<field>' || _sameType(argTypes[i], expected)) {
          score += 100;
        } else if (expected == 'Object' ||
            expected == 'Object?' ||
            expected == 'dynamic') {
          score += 10;
        } else {
          score += 50;
        }
      }
      if (matched && score > bestScore) {
        bestScore = score;
        best = method;
      }
    }
    return best;
  }

  (FunctionDeclaration, String)? _selectExtensionOperator(
    String receiverType,
    String op,
    List<String> argTypes,
  ) {
    final cleanReceiver = receiverType.startsWith('readonly ')
        ? receiverType.substring(9).trim()
        : receiverType;
    FunctionDeclaration? bestMethod;
    String? bestReturn;
    var bestScore = -1;
    for (final extension in model.extensions) {
      final sub = _extensionMatch(extension, cleanReceiver);
      if (sub == null) continue;
      final instantiatedTarget = _substitute(extension.target, sub);
      final receiverBonus =
          _sameType(cleanReceiver, instantiatedTarget) ? 20 : 5;
      for (final method in extension.methods) {
        if (!method.isOperator ||
            method.name != op ||
            method.parameters.length != argTypes.length) {
          continue;
        }
        var score = receiverBonus;
        var matched = true;
        for (var i = 0; i < argTypes.length; i++) {
          final expected = _substitute(method.parameters[i].type, sub);
          if (!compatible(argTypes[i], expected)) {
            matched = false;
            break;
          }
          if (_sameType(argTypes[i], expected)) {
            score += 100;
          } else if (expected == 'Object' ||
              expected == 'Object?' ||
              expected == 'dynamic') {
            score += 10;
          } else {
            score += 50;
          }
        }
        if (matched && score > bestScore) {
          bestScore = score;
          bestMethod = method;
          final rawRet = model.declarations[method]?.type ??
              method.returnType ??
              cleanReceiver;
          bestReturn =
              rawRet == '<infer>' ? cleanReceiver : _substitute(rawRet, sub);
        }
      }
    }
    if (bestMethod == null) return null;
    return (bestMethod, bestReturn!);
  }

  ({String method, bool awaitCleanup})? _resolveUsingCleanup(
    String rawType, {
    required bool asyncUsing,
    Set<String>? visited,
  }) {
    var type = rawType.trim();
    if (type.startsWith('readonly ')) type = type.substring(9).trim();
    if (type.endsWith('?')) return null;
    type = unwrap(type);
    final seen = visited ?? <String>{};
    if (type.endsWith('?') || !seen.add(type)) return null;
    final head = _genericHead(type);
    if (_typeBounds.containsKey(head)) {
      return _resolveUsingCleanup(_typeBounds[head]!,
          asyncUsing: asyncUsing, visited: seen);
    }
    final symbol = _typeSymbol(head);
    final declaration = symbol?.classDeclaration;
    if (declaration != null) {
      final found = _findQudsCleanup(declaration);
      if (found != null) {
        final canAwait = asyncUsing &&
            (found.isAsync ||
                (found.returnType != null &&
                    _isAwaitableType(found.returnType!)));
        return (method: found.name, awaitCleanup: canAwait);
      }
    }
    final shape = symbol?.nativeClass ?? model.dartShapes[head];
    if (shape != null) {
      final found = _findDartCleanup(shape);
      if (found != null) {
        final canAwait = asyncUsing && _isAwaitableType(found.member.type);
        return (method: found.name, awaitCleanup: canAwait);
      }
    }
    return null;
  }

  bool _supportsLock(String rawType, {Set<String>? visited}) {
    var type = rawType.trim();
    if (type.startsWith('readonly ')) return false;
    if (type.endsWith('?')) return false;
    type = unwrap(type);
    final seen = visited ?? <String>{};
    if (type.endsWith('?') || !seen.add(type)) return false;
    final head = _genericHead(type);
    if (_typeBounds.containsKey(head)) {
      return _supportsLock(_typeBounds[head]!, visited: seen);
    }
    final symbol = _typeSymbol(head);
    final declaration = symbol?.classDeclaration;
    if (declaration != null) {
      return _findQudsZeroArgMethod(
                  declaration, 'acquire', <ClassDeclaration>{}) !=
              null &&
          _findQudsZeroArgMethod(
                  declaration, 'release', <ClassDeclaration>{}) !=
              null;
    }
    final shape = symbol?.nativeClass ?? model.dartShapes[head];
    if (shape != null) {
      return _findDartZeroArgMember(shape, 'acquire', <String>{}) != null &&
          _findDartZeroArgMember(shape, 'release', <String>{}) != null;
    }
    return false;
  }

  FunctionDeclaration? _findQudsCleanup(ClassDeclaration type) {
    for (final name in const ['dispose', 'close']) {
      final found = _findQudsZeroArgMethod(type, name, <ClassDeclaration>{});
      if (found != null) return found;
    }
    return null;
  }

  FunctionDeclaration? _findQudsZeroArgMethod(
    ClassDeclaration type,
    String name,
    Set<ClassDeclaration> visited,
  ) {
    if (!visited.add(type)) return null;
    for (final method in type.methods) {
      if (method.name == name &&
          !method.isOperator &&
          method.parameters.isEmpty) {
        return method;
      }
    }
    for (final mixin in type.mixins.reversed) {
      final decl = _typeSymbol(_genericHead(_classMemberType(mixin, type)))
          ?.classDeclaration;
      if (decl != null) {
        final found = _findQudsZeroArgMethod(decl, name, visited);
        if (found != null) return found;
      }
    }
    if (type.superclass != null) {
      final parent =
          _typeSymbol(_genericHead(_classMemberType(type.superclass!, type)))
              ?.classDeclaration;
      if (parent != null) {
        final found = _findQudsZeroArgMethod(parent, name, visited);
        if (found != null) return found;
      }
    }
    for (final iface in type.interfaces) {
      final decl = _typeSymbol(_genericHead(_classMemberType(iface, type)))
          ?.classDeclaration;
      if (decl != null) {
        final found = _findQudsZeroArgMethod(decl, name, visited);
        if (found != null) return found;
      }
    }
    return null;
  }

  ({String name, DartMember member})? _findDartCleanup(DartShape shape) {
    for (final name in const ['dispose', 'close']) {
      final found = _findDartZeroArgMember(shape, name, <String>{});
      if (found != null) return (name: name, member: found);
    }
    return null;
  }

  DartMember? _findDartZeroArgMember(
    DartShape shape,
    String name,
    Set<String> visited,
  ) {
    final key = shape.name.isEmpty ? '${identityHashCode(shape)}' : shape.name;
    if (!visited.add(key)) return null;
    final direct = shape.members[name];
    if (direct != null && _dartCallableWithZeroArgs(direct)) {
      return direct;
    }
    for (final supertype in shape.supertypes) {
      final superHead = _genericHead(supertype);
      final superShape =
          model.dartShapes[superHead] ?? _typeSymbol(superHead)?.nativeClass;
      if (superShape != null) {
        final found = _findDartZeroArgMember(superShape, name, visited);
        if (found != null) return found;
      }
    }
    return null;
  }

  bool _dartCallableWithZeroArgs(DartMember member) {
    if (member.getter) return false;
    final positional = member.parameters
        .where((p) => !member.namedParameters.contains(p.$1))
        .length;
    final requiredNamed = member.namedParameters
        .where((n) => !member.optionalNames.contains(n))
        .length;
    return (positional - member.optional) <= 0 && requiredNamed == 0;
  }

  bool _isAwaitableType(String raw) {
    final type = raw.trim();
    return type == 'Future' ||
        type.startsWith('Future<') ||
        type == 'FutureOr' ||
        type.startsWith('FutureOr<') ||
        type == 'dynamic';
  }

  /// Visible methods of [name], with a same-signature child replacing a parent.
  List<FunctionDeclaration> _methods(ClassDeclaration type, String name,
      {Set<ClassDeclaration> visited = const {}}) {
    if (visited.contains(type)) return const [];
    final nextVisited = {...visited, type};
    final own = [
      for (final method in type.methods)
        if (method.name == name && !method.isOperator) method
    ];
    final inherited = <FunctionDeclaration>[];
    for (final mixin in type.mixins.reversed) {
      final declaration =
          _typeSymbol(_genericHead(_classMemberType(mixin, type)))
              ?.classDeclaration;
      if (declaration == null) continue;
      inherited.addAll(_methods(declaration, name, visited: nextVisited));
    }
    for (final face in type.interfaces) {
      final declaration =
          _typeSymbol(_genericHead(_classMemberType(face, type)))
              ?.classDeclaration;
      if (declaration == null) continue;
      inherited.addAll(_methods(declaration, name, visited: nextVisited));
    }
    final parent = type.superclass == null
        ? null
        : _typeSymbol(_genericHead(_classMemberType(type.superclass!, type)))
            ?.classDeclaration;
    if (parent != null) {
      inherited.addAll(_methods(parent, name, visited: nextVisited));
    }
    final visible = <FunctionDeclaration>[];
    for (final method in inherited) {
      if (own.any((item) =>
          sameSignature(item, method) ||
          _overrideMatch(type, item, [method]) != null)) {
        continue;
      }
      visible.removeWhere((item) =>
          _methodOwners[item]?.kind == 'interface' &&
          _overrideMatch(type, method, [item]) != null);
      if (visible.any((item) => sameSignature(item, method))) continue;
      visible.add(method);
    }
    visible.addAll(own);
    return visible;
  }

  void _assignAllMethodOverloadNames() {
    final pending = model.classes.values.toList();
    final done = <ClassDeclaration>{};
    void visit(ClassDeclaration type) {
      if (!done.add(type)) return;
      final parent = type.superclass == null
          ? null
          : _typeSymbol(_genericHead(type.superclass!))?.classDeclaration;
      if (parent != null) visit(parent);
      for (final face in type.interfaces) {
        final declaration = _typeSymbol(_genericHead(face))?.classDeclaration;
        if (declaration != null) visit(declaration);
      }
      for (final mixin in type.mixins) {
        final declaration = _typeSymbol(_genericHead(mixin))?.classDeclaration;
        if (declaration != null) visit(declaration);
      }
      _assignMethodOverloadNames(type);
    }

    for (final type in pending) {
      visit(type);
    }
  }

  List<FunctionDeclaration> _ancestorMethods(ClassDeclaration type, String name,
      [Set<ClassDeclaration>? visited]) {
    final seen = visited ?? <ClassDeclaration>{};
    if (!seen.add(type)) return const [];
    final found = <FunctionDeclaration>[];
    void walk(String raw) {
      final declaration = _typeSymbol(_genericHead(_classMemberType(raw, type)))
          ?.classDeclaration;
      if (declaration == null) return;
      found.addAll([
        for (final method in declaration.methods)
          if (method.name == name && !method.isOperator) method
      ]);
      found.addAll(_ancestorMethods(declaration, name, seen));
    }

    for (final mixin in type.mixins.reversed) {
      walk(mixin);
    }
    for (final face in type.interfaces) {
      walk(face);
    }
    final parent = type.superclass;
    if (parent != null) walk(parent);
    return found;
  }

  void _assignMethodOverloadNames(ClassDeclaration type) {
    final groups = <String, List<FunctionDeclaration>>{};
    for (final method in type.methods) {
      if (method.isOperator) continue;
      groups.putIfAbsent(method.name, () => []).add(method);
    }
    for (final entry in groups.entries) {
      final own = entry.value;
      for (var i = 0; i < own.length; i++) {
        for (var j = i + 1; j < own.length; j++) {
          if (sameSignature(own[i], own[j])) {
            fail('Duplicate function or unsupported overload: ${entry.key}',
                own[j]);
          }
        }
      }
      final inherited = _ancestorMethods(type, entry.key);
      final taken = <String>{
        for (final method in inherited) model.declarations[method]!.dartName,
      };
      final fresh = <FunctionDeclaration>[];
      for (final method in own) {
        // Backend names depend on parameter contracts. Resolve/check inferred
        // results after names are stable, so body references keep those names.
        final match =
            _overrideMatch(type, method, inherited, ignoreReturn: true);
        if (match != null) {
          final name = model.declarations[match]!.dartName;
          _setMethodDartName(method, name);
          taken.add(name);
          continue;
        }
        if (_superclassMethods(type, entry.key).isNotEmpty) {
          error(
              'E300',
              'override method ${method.name} is incompatible with its superclass',
              method);
        }
        fresh.add(method);
      }
      if (fresh.isEmpty) continue;
      if (fresh.length == 1 && own.length == 1 && inherited.isEmpty) continue;
      for (final method in fresh) {
        final base =
            method.visibility == 'private' && !method.name.startsWith('_')
                ? '_${method.name}'
                : method.name;
        if (fresh.length == 1 && own.length == 1 && !taken.contains(base)) {
          continue;
        }
        var index = 1;
        while (taken.contains('$base\$$index')) {
          index++;
        }
        final name = '$base\$$index';
        taken.add(name);
        _setMethodDartName(method, name);
      }
    }
  }

  void _setMethodDartName(FunctionDeclaration method, String dartName) {
    final previous = model.declarations[method]!;
    if (previous.dartName == dartName) return;
    model.declarations[method] = Symbol(method.name, dartName, previous.type,
            function: method,
            library: previous.library,
            documentation: previous.documentation)
        .withFunction(method);
  }

  List<Parameter> _substitutedParameters(
          FunctionDeclaration method, Map<String, String> substitution) =>
      [
        for (final parameter in method.parameters)
          Parameter(parameter.name, _substitute(parameter.type, substitution),
              parameter.mutable, parameter.span,
              kind: parameter.kind,
              defaultValue: parameter.defaultValue,
              variadic: parameter.variadic,
              initializing: parameter.initializing)
      ];

  FunctionDeclaration _selectOverload(
      CallExpression node, List<FunctionDeclaration> candidates, String name,
      {Map<String, String> Function(FunctionDeclaration method)?
          substitutionFor}) {
    List<Parameter> parametersOf(FunctionDeclaration method) {
      final substitution = substitutionFor?.call(method) ?? const {};
      return substitution.isEmpty
          ? method.parameters
          : _substitutedParameters(method, substitution);
    }

    FunctionDeclaration? selected;
    for (final candidate in candidates) {
      if (!argumentsMatch(node, parametersOf(candidate),
          commit: false, function: candidate)) {
        continue;
      }
      final selectedVariadic =
          selected != null && selected.parameters.any((p) => p.variadic);
      final candidateVariadic =
          candidate.parameters.any((parameter) => parameter.variadic);
      if (selected != null && selectedVariadic == candidateVariadic) {
        fail('Ambiguous overload: $name', node);
      }
      if (selected == null || (selectedVariadic && !candidateVariadic)) {
        selected = candidate;
      }
    }
    if (selected == null) {
      for (final candidate in candidates) {
        if (!argumentsMatch(node, parametersOf(candidate),
            commit: false, allowConversions: true, function: candidate)) {
          continue;
        }
        if (selected != null) fail('Ambiguous overload: $name', node);
        selected = candidate;
      }
    }
    if (selected == null) fail('No overload matches this call', node);
    return selected;
  }

  FunctionDeclaration _selectMethodValue(
      Expression node, List<FunctionDeclaration> methods) {
    final expected =
        _expected == null ? null : nonNullableType(_resolveType(_expected!));
    if (expected == null || functionTypeParts(expected) == null) {
      error('E311', 'An overload value needs one expected function signature',
          node);
    }
    final matches = <FunctionDeclaration>[];
    for (final method in methods) {
      final owner = _methodOwners[method];
      final declared = model.declarations[method];
      if (declared != null &&
          declared.type == '<infer>' &&
          owner != null &&
          !_checking.contains(method)) {
        analyzeMethod(owner, method);
      }
      final returned =
          model.declarations[method]?.type ?? method.returnType ?? 'void';
      final signature = _callableSignature(
          method.parameters,
          [for (final parameter in method.parameters) parameter.type],
          returned);
      if (compatible(signature, expected)) matches.add(method);
    }
    if (matches.length != 1) {
      error('E311', 'The function context does not select exactly one overload',
          node);
    }
    return matches.single;
  }

  Map<String, String> _methodClassSubstitution(String objectType,
      FunctionDeclaration method, ClassDeclaration fallback) {
    final owner = _methodReceiver(objectType, method);
    final ownerDeclaration = owner?.$2 ?? fallback;
    return {..._genericSubstitution(owner?.$1 ?? objectType, ownerDeclaration)}
      ..removeWhere((key, _) =>
          method.typeParameters.any((parameter) => parameter.name == key));
  }

  (String, ClassDeclaration)? _methodReceiver(
      String type, FunctionDeclaration method,
      [Set<String> visited = const {}]) {
    final head = _genericHead(type);
    if (visited.contains(head)) return null;
    final declaration = _typeSymbol(head)?.classDeclaration;
    if (declaration == null) return null;
    if (declaration.methods.contains(method)) return (type, declaration);
    final substitution = _genericSubstitution(type, declaration);
    for (final edge in [
      ...declaration.mixins.reversed,
      if (declaration.superclass != null) declaration.superclass!
    ]) {
      final found = _methodReceiver(
          _expandRawGenericEdge(
              _substitute(_classMemberType(edge, declaration), substitution)),
          method,
          {...visited, head});
      if (found != null) return found;
    }
    return null;
  }

  List<PropertyDeclaration> _extensionProperties(String type, String name) => [
        for (final extension in model.extensions)
          if (_extensionMatch(extension, type) != null)
            for (final property in extension.properties)
              if (property.name == name) property
      ];

  List<FunctionDeclaration> _extensions(String type, String name) => [
        for (final extension in model.extensions)
          if (_extensionMatch(extension, type) != null)
            for (final method in extension.methods)
              if (method.name == name) method
      ];

  Map<String, String> _extensionSubstitution(
      String type, FunctionDeclaration method) {
    for (final extension in model.extensions) {
      if (!extension.methods.contains(method)) continue;
      return _extensionMatch(extension, type) ?? const {};
    }
    return const {};
  }

  bool computedCycle(String name, Expression body) {
    bool walk(Expression node, Set<String> stack) {
      switch (node) {
        case Identifier():
          final symbol = model.references[node];
          if (symbol == null || symbol.reactive != 'computed') return false;
          if (stack.contains(symbol.name)) return true;
          return false;
        case UnaryExpression():
          return walk(node.operand, stack);
        case BinaryExpression():
          return walk(node.left, stack) || walk(node.right, stack);
        case SliceExpression():
          return walk(node.object, stack) ||
              (node.start != null && walk(node.start!, stack)) ||
              (node.end != null && walk(node.end!, stack)) ||
              (node.step != null && walk(node.step!, stack));
        case MultiIndexExpression():
          return walk(node.object, stack) ||
              node.axes.any((a) =>
                  (a.start != null && walk(a.start!, stack)) ||
                  (a.end != null && walk(a.end!, stack)) ||
                  (a.step != null && walk(a.step!, stack)));
        case FormatSpecExpression():
          return walk(node.value, stack);
        case WalrusExpression():
          return walk(node.value, stack);
        case GeneratorExpression():
          return walk(node.body.iterable, stack) ||
              (node.body.filter != null && walk(node.body.filter!, stack)) ||
              node.body.body.any((e) => walk(e, stack));
        case ChainComparison():
          return node.operands.any((operand) => walk(operand, stack));
        case CallExpression():
          return walk(node.callee, stack) ||
              node.arguments.any((argument) => walk(argument.value, stack));
        default:
          return false;
      }
    }

    return walk(body, {name});
  }

  String index(IndexExpression node) {
    final raw = expression(node.object);
    if (isNullableType(raw) && !node.nullAware) {
      error('E308',
          'A nullable value is used where a non-null value is required', node);
    }
    String finish(String result) => node.nullAware
        ? _readonlyView(raw, nullableType(stripReadonlyType(result)))
        : result;
    final type = unwrap(raw.startsWith('readonly ') ? raw.substring(9) : raw);
    final savedIdxExp = _expected;
    if (type.startsWith('Map<') && type.endsWith('>')) {
      final parts = _splitTypes(type.substring(4, type.length - 1));
      if (parts.length == 2) _expected = parts[0];
    }
    final String indexType;
    try {
      indexType = expression(node.index);
    } finally {
      _expected = savedIdxExp;
    }
    final bij = model.bijections[type];
    if (bij != null) {
      if (bij.leftType == bij.rightType) {
        final hint = bij.toRightAccessor != null && bij.toLeftAccessor != null
            ? '${bij.name}.${bij.toRightAccessor}(...) / ${bij.name}.${bij.toLeftAccessor}(...) or ${bij.name}.forward[...] / ${bij.name}.backward[...]'
            : '${bij.name}.forward[...] or ${bij.name}.backward[...]';
        error(
          'E300',
          'Ambiguous bijection lookup on ${bij.name} (both sides are ${bij.leftType}); use $hint',
          node,
        );
      }
      final matchesLeft = compatible(indexType, bij.leftType);
      final matchesRight = compatible(indexType, bij.rightType);
      if (matchesLeft && !matchesRight) {
        model.bijectionIndexForward[node] = true;
        return finish(nullableType(bij.rightType));
      }
      if (matchesRight && !matchesLeft) {
        model.bijectionIndexForward[node] = false;
        return finish(nullableType(bij.leftType));
      }
      if (matchesLeft && matchesRight) {
        error(
          'E300',
          'Ambiguous bijection lookup on ${bij.name} for argument of type $indexType; use ${bij.name}.forward[...] or ${bij.name}.backward[...]',
          node,
        );
      }
      error(
        'E300',
        'Bijection ${bij.name} expects ${bij.leftType} or ${bij.rightType}, got $indexType',
        node.index,
      );
    }
    final owner = _typeSymbol(_genericHead(type))?.classDeclaration;
    if (owner != null) {
      final classOp = _selectClassOperator(owner, type, '[]', [indexType]);
      if (classOp != null) {
        model.operatorCalls[node] = classOp;
        final returned = model.declarations[classOp]?.type ??
            classOp.returnType ??
            'dynamic';
        return finish(_readonlyView(
            raw, _qualifyType(_genericHead(type), returned, owner.name)));
      }
    }
    final extOp = _selectExtensionOperator(type, '[]', [indexType]);
    if (extOp != null) {
      model.operatorCalls[node] = extOp.$1;
      return finish(_readonlyView(raw, extOp.$2));
    }
    final listElement = _listElement(type);
    if (listElement != null) {
      if (compatible(indexType, 'List<bool>')) {
        model.booleanMaskIndexes[node] = 1;
        return finish(_readonlyView(raw, 'List<$listElement>'));
      }
      final nestedElement = _listElement(listElement);
      if (nestedElement != null && compatible(indexType, 'List<List<bool>>')) {
        model.booleanMaskIndexes[node] = 2;
        return finish(_readonlyView(raw, 'List<$nestedElement>'));
      }
      if (!compatible(indexType, 'int')) {
        fail('List index must be int', node.index);
      }
      return finish(_readonlyView(raw, listElement));
    }
    if (type.startsWith('Map<')) {
      final inner = type.substring(4, type.length - 1);
      final parts = _splitTypes(inner);
      final key = parts[0];
      final value = parts[1];
      if (!compatible(indexType, key) &&
          !(indexType.startsWith('readonly ') &&
              compatible(indexType, 'readonly $key'))) {
        fail('Map key type is $key', node.index);
      }
      final lookup = nullableType(value);
      return finish(_readonlyView(raw, lookup));
    }
    if (type == 'dynamic' || type == 'Map') {
      return finish(_readonlyView(raw, 'dynamic'));
    }
    if (type == 'String') {
      if (!compatible(indexType, 'int')) {
        fail('String index must be int', node.index);
      }
      return finish('String');
    }
    fail('Cannot index $type', node);
  }

  String slice(SliceExpression node) {
    final raw = expression(node.object);
    if (isNullableType(raw) && !node.nullAware) {
      error('E308',
          'A nullable value is used where a non-null value is required', node);
    }
    String finish(String result) =>
        node.nullAware ? nullableType(result) : result;
    final type = unwrap(raw.startsWith('readonly ') ? raw.substring(9) : raw);
    void bound(Expression? value, {String label = 'Slice bound'}) {
      if (value == null) return;
      final boundType = expression(value);
      if (!compatible(boundType, 'int')) fail('$label must be int', value);
    }

    bound(node.start);
    bound(node.end);
    bound(node.step, label: 'Slice step');
    if (node.step != null && _constIntValue(node.step!) == 0) {
      error('E300', 'Slice step cannot be zero', node.step!);
    }
    if (type == 'String') return finish('String');
    if (type.startsWith('List<') && type.endsWith('>')) return finish(type);
    final native = _nativeShape(type);
    if (native?.listElement != null) {
      return finish(
          native!.members['sublist']?.type ?? 'List<${native.listElement}>');
    }
    fail('Cannot slice $type', node);
  }

  String multiIndex(MultiIndexExpression node) {
    final raw = expression(node.object);
    if (isNullableType(raw) && !node.nullAware) {
      error('E308',
          'A nullable value is used where a non-null value is required', node);
    }
    final type = unwrap(raw.startsWith('readonly ') ? raw.substring(9) : raw);
    void bound(Expression? value, {String label = 'Index'}) {
      if (value == null) return;
      final boundType = expression(value);
      if (!compatible(boundType, 'int')) fail('$label must be int', value);
    }

    for (final axis in node.axes) {
      if (axis.isSlice) {
        bound(axis.start, label: 'Slice bound');
        bound(axis.end, label: 'Slice bound');
        bound(axis.step, label: 'Slice step');
        if (axis.step != null && _constIntValue(axis.step!) == 0) {
          error('E300', 'Slice step cannot be zero', axis.step!);
        }
      } else {
        bound(axis.start, label: 'List index');
      }
    }

    String peel(String current, int depth) {
      if (depth == node.axes.length) return current;
      final inner = _listElement(current);
      if (inner == null) {
        if (current == 'dynamic') return 'dynamic';
        fail('Cannot index dimension ${depth + 1} of $current', node);
      }
      final sub = peel(inner, depth + 1);
      return node.axes[depth].isSlice ? 'List<$sub>' : sub;
    }

    final result = peel(type, 0);
    return _readonlyView(raw, node.nullAware ? nullableType(result) : result);
  }

  String chain(ChainComparison node) {
    final types = [for (final operand in node.operands) expression(operand)];
    for (var i = 0; i < node.operators.length; i++) {
      final op = node.operators[i];
      final lt = types[i];
      final rt = types[i + 1];
      if (op == '==' || op == '!=') {
        binaryType(lt, op, rt, node);
      } else if (lt == 'String' && rt == 'String') {
        continue;
      } else if (lt == 'String' || rt == 'String') {
        fail('A chained comparison needs strings', node);
      } else if ((lt == 'int' && rt == 'double') ||
          (lt == 'double' && rt == 'int')) {
        fail('A chained comparison needs one numeric type', node);
      } else {
        binaryType(lt, op, rt, node);
      }
    }
    return 'bool';
  }

  String mapLiteral(MapExpression node) {
    if (node.keys.isEmpty) {
      final expected = _expected;
      if (expected != null &&
          expected.startsWith('Map<') &&
          expected.endsWith('>')) {
        return expected;
      }
      error('E302', 'Empty maps require a type annotation', node);
    }
    final context = _expected;
    final wanted =
        context != null && context.startsWith('Map<') && context.endsWith('>')
            ? _splitTypes(context.substring(4, context.length - 1))
            : null;
    String infer(Expression expressionNode, String? expected) {
      final saved = _expected;
      _expected = expected;
      try {
        return expression(expressionNode);
      } finally {
        _expected = saved;
      }
    }

    String? key;
    String? value;
    void unify(String nextKey, String nextValue, Node at) {
      if (wanted != null && wanted.length == 2) {
        if (compatible(nextKey, wanted[0])) nextKey = wanted[0];
        if (compatible(nextValue, wanted[1])) nextValue = wanted[1];
      }
      if (key == null) {
        key = nextKey;
        value = nextValue;
        return;
      }
      if (nextKey != key || nextValue != value) {
        fail('Map entries must share key and value types', at);
      }
    }

    for (var i = 0; i < node.keys.length; i++) {
      final entry = node.keys[i];
      if (entry is SpreadElement) {
        var spread = expression(entry.operand);
        if (entry.nullAware) {
          if (!isNullableType(spread)) {
            fail('...? requires a nullable map', entry);
          }
          spread = unwrap(spread);
        }
        if (!spread.startsWith('Map<') || !spread.endsWith('>')) {
          fail('A map spread requires a map', entry);
        }
        final inner = spread.substring(4, spread.length - 1);
        final pair = _splitTypes(inner);
        unify(pair[0], pair[1], entry);
      } else if (entry is MapComprehension) {
        final shaped = mapControl(entry);
        unify(shaped.$1, shaped.$2, entry);
      } else {
        final kType = infer(entry, wanted?[0]);
        final vType = infer(node.values[i], wanted?[1]);
        if (wanted != null && wanted.length == 2) {
          if (compatible(kType, wanted[0])) {
            _noteUnionWrap(entry, kType, wanted[0], null);
          }
          if (compatible(vType, wanted[1])) {
            _noteUnionWrap(node.values[i], vType, wanted[1], null);
          }
        }
        unify(kType, vType, node.values[i]);
      }
    }
    final inferred = 'Map<$key, $value>';
    final expected = _expected;
    if (expected != null &&
        expected.startsWith('Map<') &&
        expected.endsWith('>')) {
      final parts = _splitTypes(expected.substring(4, expected.length - 1));
      if (parts.length == 2 &&
          compatible(key!, parts[0]) &&
          compatible(value!, parts[1])) {
        return expected;
      }
    }
    return inferred;
  }

  String mapControlType(MapComprehension node) {
    final shaped = mapControl(node);
    return 'Map<${shaped.$1}, ${shaped.$2}>';
  }

  (String, String) mapControl(MapComprehension node) {
    if (node.name != null) {
      final iterable = expression(node.iterable!);
      final element = elementType(iterable, node.iterable!);
      if (_lookupNonCore(node.name!) != null) {
        fail('Loop binding would shadow ${node.name}', node);
      }
      final symbol = create(node.name!, element);
      model.declarations[node] = symbol;
      final saved = _scope;
      _scope = _Scope(saved);
      _scope.symbols[node.name!] = symbol;
      final shaped =
          _withIteration(node, symbol, () => mapLiteral(node.thenMap));
      model.types[node.thenMap] = shaped;
      _scope = saved;
      final inner = shaped.substring(4, shaped.length - 1);
      final splitAt = inner.indexOf(',');
      return (
        inner.substring(0, splitAt).trim(),
        inner.substring(splitAt + 1).trim()
      );
    }
    if (expression(node.condition!) != 'bool') {
      fail('collection if condition must be bool', node.condition!);
    }
    final thenType = mapLiteral(node.thenMap);
    model.types[node.thenMap] = thenType;
    if (node.elseMap != null) {
      final elseType = mapLiteral(node.elseMap!);
      model.types[node.elseMap!] = elseType;
      if (elseType != thenType) {
        fail('Map entries must share key and value types', node);
      }
    }
    final inner = thenType.substring(4, thenType.length - 1);
    final splitAt = inner.indexOf(',');
    return (
      inner.substring(0, splitAt).trim(),
      inner.substring(splitAt + 1).trim()
    );
  }

  String spreadElementType(SpreadElement element) {
    var type = expression(element.operand);
    if (element.nullAware) {
      if (!isNullableType(type)) {
        fail('...? requires a nullable collection', element);
      }
      type = unwrap(type);
    }
    return elementType(type, element);
  }

  String setLiteral(SetExpression node) {
    final bareExpected = _expected == null ? null : unwrap(_expected!);
    final wanted = bareExpected != null &&
            bareExpected.startsWith('Set<') &&
            bareExpected.endsWith('>')
        ? bareExpected.substring(4, bareExpected.length - 1)
        : null;
    if (node.elements.isEmpty) {
      if (wanted != null) {
        return 'Set<$wanted>';
      }
      error('E302', 'Empty sets require a type annotation', node);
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
      return 'Set<$wanted>';
    }
    var type = elements.first;
    for (var i = 1; i < elements.length; i++) {
      final next = elements[i];
      if (next != type) {
        fail('Set elements must share a type', node.elements[i]);
      }
    }
    return _widenCollection('Set<$type>', 'Set<');
  }

  String record(RecordExpression node) {
    final bareExpected = _expected == null
        ? null
        : unwrap(stripReadonlyType(_resolveType(_expected!)));
    final expectedPos = <String>[];
    final expectedNamed = <String, String>{};
    if (bareExpected != null &&
        bareExpected.startsWith('(') &&
        bareExpected.endsWith(')') &&
        functionTypeParts(bareExpected) == null) {
      for (final field in splitRecordTypeFields(bareExpected)) {
        if (field.$1 != null) {
          expectedNamed[field.$1!] = field.$2;
        } else {
          expectedPos.add(field.$2);
        }
      }
    }
    final positional = <String>[];
    final named = <String>[];
    var posIdx = 0;
    for (var i = 0; i < node.fields.length; i++) {
      final fieldName = i < node.names.length ? node.names[i] : null;
      final wanted = fieldName != null
          ? expectedNamed[fieldName]
          : (posIdx < expectedPos.length ? expectedPos[posIdx] : null);
      if (fieldName == null) posIdx++;
      final saved = _expected;
      _expected = wanted;
      final String t;
      try {
        t = expression(node.fields[i]);
      } finally {
        _expected = saved;
      }
      if (fieldName != null) {
        named.add('$t $fieldName');
      } else {
        positional.add(t);
      }
    }
    if (named.isEmpty) {
      return '(${positional.join(', ')})';
    }
    final namedPart = '{${named.join(', ')}}';
    if (positional.isEmpty) {
      return '($namedPart)';
    }
    return '(${positional.join(', ')}, $namedPart)';
  }

  String range(RangeExpression node) {
    final start = expression(node.start);
    final end = expression(node.end);
    if (!numeric(start) || !numeric(end)) {
      fail('Range bounds must be numeric', node);
    }
    final type = start == 'int' && end == 'int' ? 'int' : 'num';
    return 'Range<$type>';
  }

  String awaitExpression(AwaitExpression node) {
    if (_lambdaDepth > 0) {
      _lambdaAwait = true;
    } else if (_function == null || !_function!.isAsync) {
      fail('await is only valid inside async', node);
    }
    final raw = expression(node.operand);
    final type = stripReadonlyType(raw);
    if (type.startsWith('Future<') && type.endsWith('>')) {
      return _readonlyView(raw, type.substring(7, type.length - 1));
    }
    return type;
  }

  String propagate(PropagateExpression node) {
    final type = expression(node.operand);
    if (!type.startsWith('Result<')) fail('? expects a Result', node);
    final parts = _splitTypes(type.substring(7, type.length - 1));
    if (parts.length != 2) fail('? expects a Result', node);
    final value = parts[0];
    final failure = parts[1];
    final returned = _resultReturn(_returnType ?? '');
    if (returned == null) {
      error('E600', 'Postfix ? has no compatible Result function', node);
    }
    final expectedParts =
        _splitTypes(returned.substring(7, returned.length - 1));
    final expectedError = expectedParts.length == 2 ? expectedParts[1] : '';
    if (expectedError != failure &&
        expectedError != 'Object' &&
        !compatible(failure, expectedError)) {
      error('E601', 'A Result error type does not fit the function', node);
    }
    return value;
  }

  String? _resultReturn(String type) {
    if (type.startsWith('Result<') && type.endsWith('>')) return type;
    if (type.startsWith('Future<Result<') && type.endsWith('>')) {
      return type.substring(7, type.length - 1);
    }
    return null;
  }

  void _requireBool(Expression condition, String message) {
    final type = expression(condition);
    if (type == 'bool?') {
      error(
          'E308',
          'A nullable value is used where a non-null value is required',
          condition);
    }
    if (type != 'bool' && type != 'dynamic') fail(message, condition);
  }

  void _withPromotions(Map<String, String> extra, void Function() body) {
    final saved = Map<String, String>.from(_promoted);
    if (extra.isNotEmpty) {
      _promoted.addAll(extra);
    }
    try {
      body();
    } finally {
      final after = Map<String, String>.from(_promoted);
      _promoted.clear();
      for (final entry in saved.entries) {
        if (after.containsKey(entry.key) || extra.containsKey(entry.key)) {
          _promoted[entry.key] = entry.value;
        }
      }
    }
  }

  T _withPromoted<T>(Map<String, String> extra, T Function() body) {
    final saved = Map<String, String>.from(_promoted);
    if (extra.isNotEmpty) {
      _promoted.addAll(extra);
    }
    try {
      return body();
    } finally {
      final after = Map<String, String>.from(_promoted);
      _promoted.clear();
      for (final entry in saved.entries) {
        if (after.containsKey(entry.key) || extra.containsKey(entry.key)) {
          _promoted[entry.key] = entry.value;
        }
      }
    }
  }

  Map<String, String> _promotions(Expression node, {required bool whenTrue}) {
    if (node is UnaryExpression && node.operator == 'not') {
      return _promotions(node.operand, whenTrue: !whenTrue);
    }
    if (node is BinaryExpression && node.operator == 'and') {
      if (!whenTrue) return const {};
      return {
        ..._promotions(node.left, whenTrue: true),
        ..._promotions(node.right, whenTrue: true),
      };
    }
    if (node is BinaryExpression && node.operator == 'or') {
      if (whenTrue) return const {};
      return {
        ..._promotions(node.left, whenTrue: false),
        ..._promotions(node.right, whenTrue: false),
      };
    }
    if (node is BinaryExpression &&
        (node.operator == '==' || node.operator == '!=')) {
      final name = _comparedName(node);
      if (name == null) return const {};
      final symbol = _scope.lookup(name);
      if (symbol == null || symbol.field) return const {};
      final current = _resolveType(_promoted[name] ?? symbol.type);
      if (!isNullableType(current)) return const {};
      final unequal = node.operator == '!=';
      if (unequal != whenTrue) return const {};
      return {name: unwrap(current)};
    }
    if (node is TypeTestExpression &&
        (node.operator == 'is' || node.operator == 'is!') &&
        (node.operand is Identifier || node.operand is WalrusExpression)) {
      final isPositive = node.operator == 'is';
      final name = node.operand is Identifier
          ? (node.operand as Identifier).name
          : (node.operand as WalrusExpression).name;
      final symbol = _scope.lookup(name);
      if (symbol == null || symbol.field) return const {};
      final tested = _resolveType(node.type);
      if (isPositive == whenTrue) {
        return {name: tested};
      }
      final current = _resolveType(_promoted[name] ?? symbol.type);
      if (directUnionType(current)) {
        final remaining = current
            .split(' | ')
            .map((arm) => arm.trim())
            .where((arm) => !_sameType(arm, tested))
            .toList();
        if (remaining.isNotEmpty) {
          return {name: remaining.join(' | ')};
        }
      }
      return const {};
    }
    return const {};
  }

  String? _comparedName(BinaryExpression node) {
    final rightNull =
        node.right is Literal && (node.right as Literal).value == null;
    final leftNull =
        node.left is Literal && (node.left as Literal).value == null;
    if (rightNull && node.left is Identifier) {
      return (node.left as Identifier).name;
    }
    if (rightNull && node.left is WalrusExpression) {
      return (node.left as WalrusExpression).name;
    }
    if (leftNull && node.right is Identifier) {
      return (node.right as Identifier).name;
    }
    if (leftNull && node.right is WalrusExpression) {
      return (node.right as WalrusExpression).name;
    }
    return null;
  }

  void _checkIfNull(String target, String value, Node node) {
    target = _resolveType(target);
    if (!isNullableType(target) && target != 'Null') {
      fail('??= requires a nullable binding', node);
    }
    final inner = unwrap(target);
    final expression = switch (node) {
      Binding() => node.value,
      MemberAssignment() => node.value,
      IndexAssignment() => node.value,
      AssignExpression() => node.value,
      _ => null,
    };
    if (!(expression == null
        ? compatible(value, inner)
        : _acceptExpected(expression, value, inner))) {
      fail('Cannot assign $value to $inner', node);
    }
  }

  void _afterAssignment(
      String name, String target, String value, String operator) {
    final symbol = _scope.lookup(name);
    if (symbol != null && symbol.field) {
      _promoted.remove(name);
      return;
    }
    target = _resolveType(target);
    if ((operator == '=' || operator == '??=') &&
        isNullableType(target) &&
        !isNullableType(value) &&
        value != 'Null') {
      _promoted[name] = value;
      return;
    }
    _promoted.remove(name);
  }

// Only these shapes have a runtime view that can cross an erased boundary.
  bool _readonlyBoundarySafe(String type, [Set<String> seen = const {}]) {
    type = stripReadonlyType(_resolveType(type));
    if (isNullableType(type)) return _readonlyBoundarySafe(unwrap(type), seen);
    if (const {
      'int',
      'double',
      'num',
      'bool',
      'String',
      'Null',
      'Never',
      'BigInt',
      'DateTime',
      'Duration',
      'Uri',
      'RegExp',
      'Type',
      'Symbol',
      'StackTrace',
      'Runes',
    }.contains(type)) {
      return true;
    }
    if (functionTypeParts(type) != null ||
        genericFunctionTypeParts(type) != null) {
      return true;
    }
    if (_typedStorage(type)) return true;
    if (type.startsWith('(') && type.endsWith(')')) {
      final fields = splitRecordTypeFields(type);
      return fields.every((f) => _readonlyBoundarySafe(f.$2, seen));
    }
    final declaration = readonlyClassFor(model, type);
    if (declaration != null) {
      if (declaration.kind == 'enum') return true;
      if (supportsReadonlyClass(model, declaration)) return true;
      if (declaration.kind == 'extensionType' &&
          declaration.fields.isNotEmpty) {
        if (seen.contains(declaration.name)) return false;
        return _readonlyBoundarySafe(
            declaration.fields.single.type, {...seen, declaration.name});
      }
      if (declaration.kind == 'sealedType') {
        if (seen.contains(declaration.name)) return false;
        final next = {...seen, declaration.name};
        return declaration.cases.every((c) => c.fields
            .every((f) => _isDeeplyImmutableReadonlyType(f.type, next)));
      }
      return false;
    }
    final head = _genericHead(type);
    if (head == type || !type.endsWith('>')) return false;
    final args = _splitTypes(type.substring(head.length + 1, type.length - 1));
    if (head == 'List' ||
        head == 'Iterable' ||
        head == 'Future' ||
        head == 'Stream' ||
        head == 'Set' ||
        head == 'Optional' ||
        head == 'Range') {
      return args.length == 1 && _readonlyBoundarySafe(args[0], seen);
    }
    if (head == 'Map' || head == 'Result' || head == 'MapEntry') {
      return args.length == 2 &&
          _readonlyBoundarySafe(args[0], seen) &&
          _readonlyBoundarySafe(args[1], seen);
    }
    return false;
  }

  bool _isDeeplyImmutableReadonlyType(String type, Set<String> seen) {
    type = stripReadonlyType(_resolveType(type));
    if (isNullableType(type)) {
      return _isDeeplyImmutableReadonlyType(unwrap(type), seen);
    }
    if (const {
      'int',
      'double',
      'num',
      'bool',
      'String',
      'Null',
      'Never',
      'BigInt',
      'DateTime',
      'Duration',
      'Uri',
      'RegExp',
      'Type',
      'Symbol',
      'StackTrace',
      'Runes',
    }.contains(type)) {
      return true;
    }
    if (functionTypeParts(type) != null) return true;
    if (type.startsWith('(') && type.endsWith(')')) {
      return splitRecordTypeFields(type)
          .every((f) => _isDeeplyImmutableReadonlyType(f.$2, seen));
    }
    final declaration = readonlyClassFor(model, type);
    if (declaration != null) {
      if (declaration.kind == 'enum') return true;
      if (declaration.kind == 'extensionType' &&
          declaration.fields.isNotEmpty) {
        if (seen.contains(declaration.name)) return false;
        return _isDeeplyImmutableReadonlyType(
            declaration.fields.single.type, {...seen, declaration.name});
      }
      if (declaration.kind == 'sealedType') {
        if (seen.contains(declaration.name)) return false;
        final next = {...seen, declaration.name};
        return declaration.cases.every((c) => c.fields
            .every((f) => _isDeeplyImmutableReadonlyType(f.type, next)));
      }
    }
    return false;
  }

  void _checkReadonlyEscape(String type, Node node) {
    if (type.startsWith('readonly ') && !_readonlyBoundarySafe(type)) {
      error(
          'E910',
          'This readonly shape has no runtime guard for an erased or Dart boundary',
          node);
    }
  }

  String _readonlyView(String receiver, String memberType) {
    if (!receiver.startsWith('readonly ') ||
        memberType.startsWith('readonly ')) {
      return memberType;
    }
    if (isNullableType(memberType)) {
      final inner = _readonlyView(receiver, unwrap(memberType));
      return inner == unwrap(memberType) ? memberType : '$inner?';
    }
    const plain = {
      'int',
      'double',
      'num',
      'bool',
      'String',
      'void',
      'Null',
      'Never',
      'BigInt',
      'DateTime',
      'Duration',
      'Uri',
      'RegExp',
      'Type',
      'Symbol',
      'StackTrace',
      'Runes',
    };
    if (plain.contains(memberType) || memberType.contains('->')) {
      return memberType;
    }
    if (memberType.startsWith('List<') ||
        memberType.startsWith('Map<') ||
        memberType.startsWith('Set<') ||
        memberType.startsWith('Iterable<') ||
        _global.symbols[_genericHead(memberType)]?.classDeclaration != null ||
        _typedStorage(memberType)) {
      return 'readonly $memberType';
    }
    return 'readonly $memberType';
  }

  String typeTest(TypeTestExpression node) {
    final value = expression(node.operand);
    if (value == 'void') fail('Void expressions cannot be operands', node);
    validateType(node.type, node, allowVoid: false);
    final targetLitUnion = model.literalUnions[unwrap(node.type)];
    if (targetLitUnion != null) {
      model.literalUnionTypeTests[node] = targetLitUnion;
    }
    if (node.operator == 'as') return _readonlyView(value, node.type);
    return 'bool';
  }

  String binary(BinaryExpression node) {
    if (node.operator == 'and' || node.operator == 'or') {
      final left = expression(node.left);
      final facts = _promotions(node.left, whenTrue: node.operator == 'and');
      final right = _withPromoted(facts, () => expression(node.right));
      return binaryType(left, node.operator, right, node);
    }
    final clearExpected = const {
      '==',
      '!=',
      '<',
      '<=',
      '>',
      '>=',
      'in',
      'not in',
    }.contains(node.operator);
    final savedExpected = _expected;
    if (clearExpected) _expected = null;
    final String left, right;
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
      final unit = model.units[typeName];
      if (unit == null) return false;
      final suffix = literalSuffixOf(e);
      return suffix != null && unit.factors.containsKey(suffix);
    }

    try {
      // Target-type ambiguous left literal from right literal / compound rules.
      final outerExp = _expected == null
          ? null
          : unwrap(stripReadonlyType(_resolveType(_expected!)));
      final expectedAcceptsLeft =
          outerExp != null && literalCanBeType(node.left, outerExp);
      if (!expectedAcceptsLeft &&
          (node.left is DurationLiteral || node.left is UnitLiteral)) {
        if (node.right is UnitLiteral) {
          final rSuffix = (node.right as UnitLiteral).suffix;
          final rMatches = [
            for (final u in model.units.values)
              if (u.factors.containsKey(rSuffix)) u.name,
          ];
          if (rMatches.length == 1) {
            final rUnit = rMatches.single;
            if (node.operator == '*' ||
                node.operator == '/' ||
                node.operator == '~/') {
              final compoundLefts = <String>{};
              for (final entry in model.compoundUnitRules.entries) {
                final (lType, opKey, rType) = entry.key;
                if (opKey == node.operator &&
                    rType == rUnit &&
                    literalCanBeType(node.left, lType) &&
                    (outerExp == null || entry.value == outerExp)) {
                  compoundLefts.add(lType);
                }
              }
              if (node.operator == '/' &&
                  literalCanBeType(node.left, rUnit) &&
                  (outerExp == null || outerExp == 'double')) {
                compoundLefts.add(rUnit);
              }
              if (compoundLefts.length == 1) {
                _expected = compoundLefts.single;
              }
            } else {
              _expected = rUnit;
            }
          }
        } else if (node.right is DurationLiteral &&
            (node.operator == '/' || node.operator == '*')) {
          final compoundLefts = <String>{};
          for (final entry in model.compoundUnitRules.entries) {
            final (lType, opKey, rType) = entry.key;
            if (opKey == node.operator &&
                literalCanBeType(node.left, lType) &&
                literalCanBeType(node.right, rType) &&
                (outerExp == null || entry.value == outerExp)) {
              compoundLefts.add(lType);
            }
          }
          if (compoundLefts.length == 1) {
            _expected = compoundLefts.single;
          }
        } else if (node.right is Identifier) {
          final rSym = _scope.lookup((node.right as Identifier).name);
          if (rSym != null) {
            final rTypeName =
                unwrap(stripReadonlyType(_resolveType(rSym.type)));
            if (node.operator == '*' ||
                node.operator == '/' ||
                node.operator == '~/') {
              final compoundLefts = <String>{};
              for (final entry in model.compoundUnitRules.entries) {
                final (lType, opKey, rType) = entry.key;
                if (opKey == node.operator &&
                    rType == rTypeName &&
                    literalCanBeType(node.left, lType) &&
                    (outerExp == null || entry.value == outerExp)) {
                  compoundLefts.add(lType);
                }
              }
              if (node.operator == '/' &&
                  model.units.containsKey(rTypeName) &&
                  literalCanBeType(node.left, rTypeName) &&
                  (outerExp == null || outerExp == 'double')) {
                compoundLefts.add(rTypeName);
              }
              if (compoundLefts.length == 1) {
                _expected = compoundLefts.single;
              }
            } else if (model.units.containsKey(rTypeName) &&
                literalCanBeType(node.left, rTypeName)) {
              _expected = rTypeName;
            }
          }
        }
      }
      left = expression(node.left);
      final afterLeftExpected = _expected;
      final leftBare = unwrap(stripReadonlyType(left));
      if (node.right is UnitLiteral || node.right is DurationLiteral) {
        if (node.operator == '*' ||
            node.operator == '/' ||
            node.operator == '~/') {
          final candidates = <String>{};
          final outerTarget = savedExpected == null
              ? null
              : unwrap(stripReadonlyType(savedExpected));
          for (final entry in model.compoundUnitRules.entries) {
            final (lType, opKey, rType) = entry.key;
            if (lType == leftBare &&
                opKey == node.operator &&
                literalCanBeType(node.right, rType)) {
              if (outerTarget == null || entry.value == outerTarget) {
                candidates.add(rType);
              }
            }
          }
          if (node.operator == '/' &&
              model.units.containsKey(leftBare) &&
              literalCanBeType(node.right, leftBare)) {
            if (outerTarget == null || outerTarget == 'double') {
              candidates.add(leftBare);
            }
          }
          if (candidates.length == 1) {
            _expected = candidates.single;
          } else if (model.units.containsKey(leftBare) &&
              node.operator != '*' &&
              candidates.isEmpty) {
            _expected = leftBare;
          }
        } else if (model.units.containsKey(leftBare)) {
          _expected = leftBare;
        }
      } else if (node.operator == '??' &&
          model.literalUnions.containsKey(leftBare)) {
        _expected = leftBare;
      }
      try {
        right = expression(node.right);
      } finally {
        _expected = afterLeftExpected;
      }
    } finally {
      _expected = savedExpected;
    }
    if (const {'+', '-', '*'}.contains(node.operator) &&
        unwrap(stripReadonlyType(left)) == 'RadixNumber' &&
        unwrap(stripReadonlyType(right)) == 'RadixNumber') {
      final leftBase = _knownRadixBase(node.left);
      final rightBase = _knownRadixBase(node.right);
      if (leftBase != null && rightBase != null && leftBase != rightBase) {
        error(
          'E300',
          "Cannot apply '${node.operator}' to base-$leftBase and base-$rightBase radix numbers; convert explicitly with .toBase(...) or .toFraction()",
          node,
        );
      }
    }
    try {
      return binaryType(left, node.operator, right, node);
    } on CompilerException catch (failure) {
      if (failure.code != 'E300' ||
          !const {
            '+',
            '-',
            '*',
            '/',
            '~/',
            '%',
            '<',
            '<=',
            '>',
            '>=',
            '&',
            '|',
            '^',
            '<<',
            '>>',
            '>>>'
          }.contains(node.operator)) {
        rethrow;
      }
      final options = <(Expression, ConversionPlan, String)>[];
      final owner = _typeSymbol(_genericHead(unwrap(left)))?.classDeclaration;
      final method =
          owner == null ? null : _method(owner, node.operator, arity: 1);
      final native = _sdkMember(left, node.operator);
      final expected =
          method != null && method.isOperator && method.parameters.length == 1
              ? _qualifyType(_genericHead(unwrap(left)),
                  method.parameters.single.type, owner!.name)
              : numeric(left)
                  ? 'num'
                  : native?.parameters.length == 1
                      ? native!.parameters.single.$2
                      : null;
      if (expected != null) {
        final plan = _customConversion(right, expected, node.right);
        if (plan != null) {
          try {
            options.add((
              node.right,
              plan,
              binaryType(left, node.operator, plan.resultType, node)
            ));
          } on CompilerException catch (e) {
            if (e.code != 'E300') rethrow;
          }
        }
      }
      final other = _typeSymbol(_genericHead(unwrap(right)))?.classDeclaration;
      final otherMethod =
          other == null ? null : _method(other, node.operator, arity: 1);
      if (numeric(right) || otherMethod?.isOperator == true) {
        final plan =
            _customConversion(left, numeric(right) ? 'num' : right, node.left);
        if (plan != null) {
          try {
            options.add((
              node.left,
              plan,
              binaryType(plan.resultType, node.operator, right, node)
            ));
          } on CompilerException catch (e) {
            if (e.code != 'E300') rethrow;
          }
        }
      }
      if (options.isEmpty) rethrow;
      if (options.length != 1) {
        error('E310', 'Ambiguous implicit operator conversion', node);
      }
      model.implicitConversions[options.single.$1] = options.single.$2;
      return options.single.$3;
    }
  }

  String binaryType(String left, String op, String right, Node node) {
    final bitwise = {'&', '|', '^', '<<', '>>', '>>>'}.contains(op);
    if (left == 'void' || right == 'void') {
      fail('Void expressions cannot be operands', node);
    }
    if (op == '??') {
      final inner = unwrap(left);
      if (compatible(right, inner)) return inner;
      if (compatible(right, left)) return left;
    }
    if (op == 'in' || op == 'not in') {
      final leftFlags = !isNullableType(left) ? model.flags[left] : null;
      final rightFlags = !isNullableType(right) ? model.flags[right] : null;
      if (leftFlags != null || rightFlags != null) {
        if (leftFlags == null ||
            rightFlags == null ||
            leftFlags.name != rightFlags.name) {
          error(
            'E300',
            'Operator $op requires matching flags types, got $left and $right',
            node,
          );
        }
        model.flagMembershipOps[node] = op == 'in';
        return 'bool';
      }
      if (!_membership(left, right)) {
        fail('Operator $op is incompatible with $left and $right', node);
      }
      return 'bool';
    }
    final leftFlagsBase = model.flags[unwrap(left)];
    final rightFlagsBase = model.flags[unwrap(right)];
    if (leftFlagsBase != null || rightFlagsBase != null) {
      if (op == '==' || op == '!=') {
        if (leftFlagsBase != null &&
            rightFlagsBase != null &&
            leftFlagsBase.name != rightFlagsBase.name) {
          error(
            'E300',
            'Cannot compare different flags ${leftFlagsBase.name} and ${rightFlagsBase.name}',
            node,
          );
        }
        if ((leftFlagsBase != null &&
                right != 'Null' &&
                rightFlagsBase == null) ||
            (rightFlagsBase != null &&
                left != 'Null' &&
                leftFlagsBase == null)) {
          error(
            'E300',
            'Cannot compare flags with $left and $right',
            node,
          );
        }
        return 'bool';
      }
      final leftFlags = !isNullableType(left) ? leftFlagsBase : null;
      final rightFlags = !isNullableType(right) ? rightFlagsBase : null;
      if (leftFlags != null &&
          rightFlags != null &&
          leftFlags.name == rightFlags.name &&
          const {'|', '&', '^', '-'}.contains(op)) {
        return leftFlags.name;
      }
      error('E300', 'Operator $op is not defined for $left and $right', node);
    }
    final leftLitBase = model.literalUnions[unwrap(left)];
    final rightLitBase = model.literalUnions[unwrap(right)];
    if (leftLitBase != null) {
      left = isNullableType(left)
          ? nullableType(leftLitBase.baseType)
          : leftLitBase.baseType;
    }
    if (rightLitBase != null) {
      right = isNullableType(right)
          ? nullableType(rightLitBase.baseType)
          : rightLitBase.baseType;
    }
    if (op == 'and' || op == 'or') {
      if (left == 'bool?' || right == 'bool?') {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            node);
      }
      if ((left == 'bool' || left == 'dynamic') &&
          (right == 'bool' || right == 'dynamic')) {
        return 'bool';
      }
    }
    // Compound compile-time unit dimensional algebra (e.g. Distance / Duration -> Speed).
    if (!isNullableType(left) && !isNullableType(right)) {
      final compoundResult = model.compoundUnitRules[(left, op, right)];
      if (compoundResult != null) {
        final resultIsInt = compoundResult != 'Duration' &&
            (model.units[compoundResult]?.isInt ?? false);
        model.unitCompoundOps[node] = (
          op: op,
          leftType: left,
          rightType: right,
          resultType: compoundResult,
          resultIsInt: resultIsInt,
        );
        return compoundResult;
      }
    }
    // Compile-time unit arithmetic and comparisons.
    final leftUnit = !isNullableType(left) ? model.units[left] : null;
    final rightUnit = !isNullableType(right) ? model.units[right] : null;
    if (leftUnit != null || rightUnit != null) {
      if (op == '==' || op == '!=') {
        if (leftUnit != null &&
            rightUnit != null &&
            leftUnit.name != rightUnit.name) {
          error(
            'E300',
            'Cannot compare different units ${leftUnit.name} and ${rightUnit.name}',
            node,
          );
        }
        return 'bool';
      }
      if (leftUnit != null && rightUnit != null) {
        if (leftUnit.name != rightUnit.name) {
          error(
            'E300',
            'Cannot combine incompatible units ${leftUnit.name} and ${rightUnit.name} with $op',
            node,
          );
        }
        if (op == '+' || op == '-') return leftUnit.name;
        if ({'<', '<=', '>', '>='}.contains(op)) return 'bool';
        if (op == '/') {
          model.unitRatioOps.add(node);
          return 'double';
        }
        error('E300', 'Operator $op is not defined for unit ${leftUnit.name}',
            node);
      }
      if (leftUnit != null && _numericOperand(right)) {
        if (op == '*') {
          if (leftUnit.isInt && right != 'int') {
            error(
              'E300',
              'Unit ${leftUnit.name} wraps int and can only be scaled by int, got $right',
              node,
            );
          }
          return leftUnit.name;
        }
        if (op == '/' && !leftUnit.isInt) return leftUnit.name;
        if (op == '~/' && leftUnit.isInt && right == 'int') {
          return leftUnit.name;
        }
        error(
            'E300',
            'Operator $op is not defined for ${leftUnit.name} and $right',
            node);
      }
      if (rightUnit != null && _numericOperand(left) && op == '*') {
        if (rightUnit.isInt && left != 'int') {
          error(
            'E300',
            'Unit ${rightUnit.name} wraps int and can only be scaled by int, got $left',
            node,
          );
        }
        model.unitScalarMulSwapped.add(node);
        return rightUnit.name;
      }
      error('E300', 'Operator $op is not defined for $left and $right', node);
    }
    if (!isNullableType(left) && op != '??') {
      final owner = _typeSymbol(_genericHead(unwrap(left)))?.classDeclaration;
      if (owner != null) {
        final classOp = _selectClassOperator(owner, left, op, [right]);
        if (classOp != null) {
          model.operatorCalls[node] = classOp;
          final returned = model.declarations[classOp]?.type ??
              classOp.returnType ??
              owner.name;
          return _qualifyType(_genericHead(unwrap(left)), returned, owner.name);
        }
      }
      final extOp = _selectExtensionOperator(left, op, [right]);
      if (extOp != null) {
        model.operatorCalls[node] = extOp.$1;
        return extOp.$2;
      }
    }
    if (op == '**') {
      if (left == 'BigInt' && right == 'int') {
        return 'BigInt';
      }
      if (_numericOperand(left) && _numericOperand(right)) {
        if (left == 'double' || right == 'double') return 'double';
        if (left == 'int' && right == 'int') {
          final rhsExpr = switch (node) {
            BinaryExpression(:final right) => right,
            Binding(:final value) => value,
            MemberAssignment(:final value) => value,
            IndexAssignment(:final value) => value,
            AssignExpression(:final value) => value,
            _ => null,
          };
          final exp = rhsExpr == null ? null : _constIntValue(rhsExpr);
          if (exp != null) return exp >= 0 ? 'int' : 'double';
          return 'num';
        }
        return 'num';
      }
      if (left == 'dynamic' || right == 'dynamic') return 'dynamic';
      error('E300', 'Operator ** is not defined for $left and $right', node);
    }
    if (const {'<', '<=', '>', '>=', '==', '!='}.contains(op) &&
        !isNullableType(left) &&
        _numericOperand(right)) {
      final leftElem = _listElement(unwrap(stripReadonlyType(left)));
      if (leftElem != null) {
        if (_numericOperand(leftElem)) {
          model.broadcastMaskOps[node] = (depth: 1, op: op);
          return 'List<bool>';
        }
        final innerElem = _listElement(leftElem);
        if (innerElem != null && _numericOperand(innerElem)) {
          model.broadcastMaskOps[node] = (depth: 2, op: op);
          return 'List<List<bool>>';
        }
      }
    }
    if (op == '==' || op == '!=') return 'bool';
    if (op == '+' && left == 'String') {
      return 'String';
    } else if (op == '*' &&
        (left == 'String' && right == 'int' ||
            left == 'int' && right == 'String')) {
      return 'String';
    } else if (bitwise && left == 'int' && right == 'int') {
      return 'int';
    } else if ({'&', '|', '^'}.contains(op) &&
        left == 'bool' &&
        right == 'bool') {
      return 'bool';
    } else if (!bitwise && _numericOperand(left) && _numericOperand(right)) {
      if ({'<', '<=', '>', '>='}.contains(op)) return 'bool';
      if (op == '/') return 'double';
      if (left == right && _typeBounds.containsKey(left)) return left;
      if (left == 'num' || right == 'num') return 'num';
      if (_typeBounds.containsKey(left) || _typeBounds.containsKey(right)) {
        return 'num';
      }
      return left == 'double' || right == 'double' ? 'double' : 'int';
    }
    if (op == '+') {
      final joined = _joinedCollection(left, right);
      if (joined != null) return joined;
    }
    if (isNullableType(left) && op != '??') {
      error('E308',
          'A nullable value is used where a non-null value is required', node);
    }
    final native = _sdkMember(left, op);
    if (native != null &&
        !native.getter &&
        native.parameters.length == 1 &&
        compatible(right, native.parameters.single.$2)) {
      return native.type;
    }
    if (left == 'dynamic' || right == 'dynamic') {
      if ({'<', '<=', '>', '>='}.contains(op)) return 'bool';
      return 'dynamic';
    }
    error('E300', 'Operator $op is not defined for $left and $right', node);
  }

  int? _constIntValue(Expression expr) {
    if (expr is Literal && expr.value is int) return expr.value as int;
    if (expr is UnaryExpression) {
      final v = _constIntValue(expr.operand);
      if (v == null) return null;
      if (expr.operator == '-') return -v;
      if (expr.operator == '+') return v;
      if (expr.operator == '~') return ~v;
      return null;
    }
    if (expr is BinaryExpression) {
      final l = _constIntValue(expr.left);
      final r = _constIntValue(expr.right);
      if (l == null || r == null) return null;
      if (expr.operator == '+') return l + r;
      if (expr.operator == '-') return l - r;
      if (expr.operator == '*') return l * r;
      if (expr.operator == '~/' && r != 0) return l ~/ r;
      if (expr.operator == '%' && r != 0) return l % r;
      if (expr.operator == '**' && r >= 0 && r <= 62) {
        var res = 1;
        var base = l;
        var e = r;
        while (e > 0) {
          if ((e & 1) == 1) res *= base;
          e >>= 1;
          if (e > 0) base *= base;
        }
        return res;
      }
    }
    return null;
  }

  int? _knownRadixBase(Expression expr) {
    if (expr is RadixLiteral) return model.radixLiterals[expr]?.base;
    if (expr is UnaryExpression &&
        (expr.operator == '-' || expr.operator == '+')) {
      return _knownRadixBase(expr.operand);
    }
    if (expr is BinaryExpression &&
        const {'+', '-', '*'}.contains(expr.operator)) {
      final l = _knownRadixBase(expr.left);
      final r = _knownRadixBase(expr.right);
      if (l != null && l == r) return l;
    }
    return null;
  }
}
