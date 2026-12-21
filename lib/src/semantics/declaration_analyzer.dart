part of '../semantics.dart';

mixin _DeclarationAnalyzer on _AnalyzerBase {
  bool? compileTimeCondition(Expression node) => _constBool(node);

  String _resolveType(String type) => model.resolve(type,
      boundNames: _typeNames, lexicalTypes: _scope.lexicalTypes);

  Never fail(String message, Node node) => throw CompilerException(
      registryCode(message), model.displayType(message), node.span);

  Symbol create(String name, String type,
          {bool mutable = false,
          bool constant = false,
          ConstValue? constantValue,
          FunctionDeclaration? function,
          bool readonly = false,
          bool late = false,
          bool lateOpen = false,
          String reactive = '',
          bool field = false}) =>
      Symbol(
              name,
              (name == 'main' || (function != null && function.isExternal)) &&
                      function != null
                  ? name
                  : '$_namePrefix${_nextName++}',
              type,
              mutable: mutable,
              constant: constant,
              constantValue: constantValue,
              function: function,
              readonly: readonly,
              late: late,
              lateOpen: lateOpen,
              reactive: reactive,
              field: field,
              documentation: function?.documentation)
          .withFunction(function);

  Never error(String code, String message, Node node) =>
      throw CompilerException(code, model.displayType(message), node.span);

  void warn(String code, String message, Node node) {
    model.warnings.add(CompilerException(code, message, node.span));
  }

  Set<FunctionDeclaration> _exportedDefaultFunctions(
      Program program, String home, Set<Program> seen,
      {bool unions = false}) {
    if (seen.contains(program) ||
        _sdkDefaultFiles.contains(program.span.file)) {
      return {};
    }
    final next = {...seen, program};
    final result = program.statements
        .whereType<FunctionDeclaration>()
        .where(unions ? supportsUnionBoundary : supportsProviderDefaults)
        .toSet();
    for (final node in program.statements) {
      if (node is ImportDeclaration && node.export) {
        if (node.uri.startsWith('dart:')) continue;
        final path = _resolveLibrary(home, node.uri);
        final target = _libraries[path];
        if (target == null) continue;
        result.addAll(
            _exportedDefaultFunctions(target, path, next, unions: unions).where(
                (fn) =>
                    (node.show.isEmpty || node.show.contains(fn.name)) &&
                    !node.hide.contains(fn.name)));
      } else if (node is PartDirective && !node.of) {
        final path = _resolveLibrary(home, node.uri);
        final target = _libraries[path];
        if (target != null) {
          result.addAll(
              _exportedDefaultFunctions(target, path, next, unions: unions));
        }
      }
    }
    return result;
  }

  SemanticModel analyze(Program program,
      {Map<String, Program> libraries = const {}}) {
    model.library = library;
    _libraries = libraries;
    _sdkDefaultFiles.addAll(libraries.entries
        .where((entry) => entry.key.startsWith('quds:'))
        .map((entry) => entry.value.span.file));
    for (final source in [program, ...libraries.values]) {
      final sdk = _sdkDefaultFiles.contains(source.span.file);
      final localAliases = sdk
          ? const <String, String>{}
          : <String, String>{
              for (final alias
                  in source.statements.whereType<AliasDeclaration>())
                alias.name: alias.target,
            };
      if (!sdk) {
        model.providerUnionFunctions.addAll(source.statements
            .whereType<FunctionDeclaration>()
            .where((fn) => supportsUnionBoundary(fn, aliases: localAliases)));
      }
      model.providerDefaultFunctions.addAll(source.statements
          .whereType<FunctionDeclaration>()
          .where(supportsProviderDefaults));
      if (sdk) continue;
      for (final owner in source.statements.whereType<ClassDeclaration>()) {
        const bridgeOwners = {
          'class',
          'interface',
          'value',
          'mixin',
          'mixinClass',
        };
        if (!bridgeOwners.contains(owner.kind) || owner.name.startsWith('_')) {
          continue;
        }
        if (const {'class', 'value', 'interface'}.contains(owner.kind)) {
          final classTypeParams =
              owner.typeParameters.map((p) => p.name).toSet();
          for (final method in owner.methods) {
            if (supportsUnionBoundary(method,
                aliases: localAliases,
                classTypeParams:
                    method.isStatic ? const {} : classTypeParams)) {
              model.providerUnionFunctions.add(method);
              model.providerUnionMethods[method] = owner;
            }
          }
        }
        for (final method in owner.methods) {
          if (method.visibility == 'private' ||
              method.name.startsWith('_') ||
              !supportsProviderDefaults(method)) {
            continue;
          }
          if (owner.kind == 'interface' &&
              !supportsInterfaceDefaults(owner, method)) {
            continue;
          }
          if (owner.methods
                  .where((other) => other.name == method.name)
                  .length !=
              1) {
            continue;
          }
          model.providerDefaultMethods[method] = owner;
        }
      }
    }
    for (final source in [program, ...libraries.values]) {
      for (final directive
          in source.statements.whereType<ImportDeclaration>()) {
        if (directive.show.isEmpty && directive.hide.isEmpty) continue;
        if (directive.uri.startsWith('dart:')) continue;
        final path = _resolveLibrary(
            identical(source, program) ? _file : source.span.file,
            directive.uri);
        final target = libraries[path];
        if (target != null) {
          model.providerDefaultImports[directive] =
              _exportedDefaultFunctions(target, path, {});
          model.providerUnionImports[directive] =
              _exportedDefaultFunctions(target, path, {}, unions: true);
        }
      }
    }
    _installDartCore();
    _global.symbols['print'] = Symbol('print', 'print', 'void');
    _installChecks();
    _core.symbols['range'] = Symbol(
      'range',
      'range',
      'Range<num>',
      callable: true,
      signature: 'range(start: num, end: num) -> Range<num>',
      documentation:
          'Integers from start through end, including both ends. range(end) is range(0, end).',
    );
    for (final name in ['min', 'max']) {
      _core.symbols[name] = Symbol(
        name,
        name,
        'num',
        callable: true,
        signature: '$name(a: num, b: num) -> num',
        documentation: name == 'min'
            ? 'The smaller of two numbers of the same type.'
            : 'The larger of two numbers of the same type.',
      );
    }
    _global.symbols['missing'] =
        Symbol('missing', 'missing', 'Optional<Never>', constant: true);
    _global.symbols['present'] =
        Symbol('present', 'present', 'Optional', parameterTypes: const ['*']);
    _global.symbols['Ok'] =
        Symbol('Ok', 'Ok', 'Result', parameterTypes: const ['*']);
    _global.symbols['Error'] =
        Symbol('Error', 'Error', 'Result', parameterTypes: const ['*']);
    _global.symbols['ConversionError'] = Symbol(
        'ConversionError', 'ConversionError', 'ConversionError',
        parameterTypes: const ['String']);
    _installLog();
    final topLevel = _flattenTopLevel(program.statements);
    for (final f in topLevel.whereType<FunctionDeclaration>()) {
      if (f.conversionKind.isNotEmpty) _conversionDefinitions[f] = library;
    }
    for (final statement in topLevel) {
      if (statement is AliasDeclaration) {
        model.aliases[statement.name] = statement.target;
      }
      if (statement is ClassDeclaration) _pendingClasses.add(statement.name);
    }
    _bindParts(program);
    final functions = <FunctionDeclaration>[];
    final tests = <TestDeclaration>[];
    for (final statement in topLevel) {
      switch (statement) {
        case FunctionDeclaration():
          registerFunction(statement, _global, functions);
        case Binding(mode: BindingMode.constant):
          break;
        case ClassDeclaration():
          registerClass(statement);
        case ExtensionDeclaration():
          registerExtension(statement);
        case AnnotationDeclaration():
          registerAnnotation(statement);
        case ConfigDeclaration():
          registerConfig(statement);
        case AliasDeclaration():
          break;
        case UnitDeclaration():
          registerUnit(statement);
        case BijectionDeclaration():
          registerBijection(statement);
        case FlagsDeclaration():
          registerFlags(statement);
        case LiteralUnionDeclaration():
          registerLiteralUnion(statement);
        case ImportDeclaration():
          registerImport(statement);
        case PartDirective():
          model.parts.add(statement);
        case SectionDeclaration():
          break;
        case TestDeclaration():
          tests.add(statement);
        default:
          fail(
              'Module scope permits functions, classes, imports, and const bindings',
              statement);
      }
    }
    _checkDeferredTypeUsage(program);
    // Initializers run in source order and see only consts already evaluated.
    // Function bodies then see every top-level const, same as other functions.
    for (final statement in topLevel) {
      if (statement is Binding && statement.mode == BindingMode.constant) {
        check(statement);
      }
    }
    for (final statement in topLevel) {
      switch (statement) {
        case ClassDeclaration():
          _checkMetadata(statement.annotations, owner: statement);
          for (final field in statement.fields) {
            _checkMetadata(field.annotations, owner: field);
          }
          for (final prop in statement.properties) {
            _checkMetadata(prop.annotations, owner: prop);
          }
          for (final method in statement.methods) {
            _checkMetadata(method.annotations, owner: method);
          }
        case FunctionDeclaration():
          _checkMetadata(statement.annotations, owner: statement);
        case ExtensionDeclaration():
          for (final method in statement.methods) {
            _checkMetadata(method.annotations, owner: method);
          }
        case AnnotationDeclaration():
          for (final parameter in statement.parameters) {
            final value = parameter.defaultValue;
            if (value == null) continue;
            final type = expression(value);
            if (!compatible(type, parameter.type)) {
              fail('Cannot initialize ${parameter.type} with $type', value);
            }
            _rejectConstantConversion(value);
            _constants.ensureConstant(value);
          }
        default:
          break;
      }
    }
    _validateConversionDefinitions();
    _expandInterfaceDelegations(topLevel);
    _checkJsonClasses(topLevel);
    _assignAllMethodOverloadNames();
    for (final statement in functions) {
      analyzeFunction(statement);
    }
    for (final statement in tests) {
      check(statement);
    }
    for (final statement in topLevel) {
      if (statement is ClassDeclaration) {
        checkShape(statement);
        checkRequirements(statement);
        for (final method in statement.methods) {
          if (model.jsonSynthesizedMethods.contains(method)) continue;
          analyzeMethod(statement, method);
        }
        for (final constructor in statement.constructors) {
          analyzeConstructor(statement, constructor);
        }
        for (final property in statement.properties) {
          analyzeProperty(statement, property);
        }
        for (final field in statement.fields) {
          if (field.lazyBody != null) analyzeLazy(statement, field);
          if (!field.isStatic && field.initializer != null) {
            analyzeInstanceField(statement, field);
          }
        }
      }
      if (statement is ExtensionDeclaration) {
        for (final method in statement.methods) {
          analyzeExtension(statement, method);
        }
        for (final property in statement.properties) {
          analyzeExtensionProperty(statement, property);
        }
      }
    }
    if (model.parts.any((part) => part.of) &&
        model.parts.any((part) => !part.of)) {
      final mismatched = model.parts.firstWhere((part) => part.of);
      error('E903', 'part of does not match the library', mismatched);
    }
    _checkSingletonCycles();
    if (model.providerDefaultMethods.values
        .any((owner) => owner.kind == 'interface')) {
      for (final implementation in model.classes.values.toSet()) {
        if (_sdkDefaultFiles.contains(implementation.span.file) ||
            implementation.kind == 'interface') {
          continue;
        }
        final saved = _scope;
        final home = model.libraryOf[implementation] ?? '';
        try {
          _scope =
              home.isEmpty || home == library ? _global : _libraryScope(home);
          final plans = <FunctionDeclaration, InterfaceForwardingPlan>{};
          final seen = <ClassDeclaration, String>{};
          void collect(String type, Set<ClassDeclaration> path) {
            final owner = _typeSymbol(_genericHead(type))?.classDeclaration;
            if (owner == null || path.contains(owner)) return;
            final previous = seen[owner];
            if (previous != null) {
              if (previous != type) {
                error(
                    'E300',
                    'Conflicting interface instantiations: $previous and $type',
                    implementation);
              }
              return;
            }
            seen[owner] = type;
            final substitution = _genericSubstitution(type, owner);
            for (final method in owner.methods) {
              if (model.providerDefaultMethods[method] != owner ||
                  owner.kind != 'interface') {
                continue;
              }
              final methodSub = {...substitution};
              for (var i = 0; i < method.typeParameters.length; i++) {
                methodSub[method.typeParameters[i].name] =
                    r'$qInterfaceMethod' + '$i';
              }
              String specialize(String value) => _substitute(
                  _qualifiedMethodType(value, owner, method), methodSub);
              plans[method] = InterfaceForwardingPlan(
                  owner,
                  method,
                  [
                    for (final p in owner.typeParameters)
                      substitution[p.name] ?? p.name
                  ],
                  [for (final p in method.parameters) specialize(p.type)],
                  specialize(model.declarations[method]!.type),
                  [
                    for (final p in method.typeParameters)
                      TypeParameter(methodSub[p.name]!, p.span,
                          bound: p.bound == null ? null : specialize(p.bound!),
                          variance: p.variance)
                  ]);
            }
            for (final edge in [
              ...owner.interfaces,
              if (owner.kind == 'interface' && owner.superclass != null)
                owner.superclass!
            ]) {
              collect(_substitute(_classMemberType(edge, owner), substitution),
                  {...path, owner});
            }
          }

          for (final edge in implementation.interfaces) {
            collect(_classMemberType(edge, implementation), {});
          }
          model.interfaceForwardingPlans[implementation] =
              plans.values.toList();
        } finally {
          _scope = saved;
        }
      }
    }
    model.moduleSymbols
      ..addAll(_core.symbols)
      ..addAll(_global.symbols);
    _checkEntryPoint();
    return model;
  }

  void _installDartCore() {
    DartSurface? surface;
    try {
      surface = readDartLibrary('dart:core');
    } catch (_) {
      surface = null;
    }
    if (surface == null) return;
    model.dartShapes.addAll(surface.types);
    for (final entry in surface.names.entries) {
      _core.symbols[entry.key] =
          symbolForDart(entry.value, surface.types[entry.key]);
    }
  }

  Symbol? _lookupNonCore(String name) {
    final found = _scope.lookup(name);
    if (found != null && identical(found, _core.symbols[name])) return null;
    return found;
  }

  /// Dart launches `main()` or `main(List<String> args)`.
  void _checkEntryPoint() {
    final entry = _global.symbols['main'];
    final functions = entry?.overloads ?? const <FunctionDeclaration>[];
    if (functions.isEmpty) return;
    final main = functions.length == 1 ? functions.single : null;
    final returned = main == null ? '' : model.declarations[main]!.type;
    final parameter = main != null && main.parameters.length == 1
        ? main.parameters.single
        : null;
    final parameterType = parameter == null
        ? ''
        : _resolveType(model.declarations[parameter]?.type ??
            (parameter.variadic ? 'List<${parameter.type}>' : parameter.type));
    final arguments = main != null &&
        main.typeParameters.isEmpty &&
        (main.parameters.isEmpty || parameterType == 'List<String>');
    if (main == null ||
        !arguments ||
        !{'void', 'Future<void>'}.contains(returned)) {
      fail(
          'main returns void or Future<void> and takes no arguments or one List<String> argument',
          main ?? functions.first);
    }
  }

  bool sameSignature(FunctionDeclaration a, FunctionDeclaration b) {
    if (a.parameters.length != b.parameters.length) return false;
    for (var i = 0; i < a.parameters.length; i++) {
      if (a.parameters[i].kind != b.parameters[i].kind ||
          a.parameters[i].isNamed &&
              a.parameters[i].name != b.parameters[i].name ||
          a.parameters[i].variadic != b.parameters[i].variadic) {
        return false;
      }
      if (a.parameters[i].type != b.parameters[i].type) return false;
    }
    return true;
  }

  void _checkBoundCycles(List<TypeParameter> parameters, Node node) {
    final names = parameters.map((p) => p.name).toSet();
    final edges = {
      for (final p in parameters)
        if (p.bound != null && names.contains(unwrap(p.bound!)))
          p.name: unwrap(p.bound!)
    };
    for (final name in names) {
      final visited = <String>{};
      String? current = name;
      while (current != null) {
        if (!visited.add(current)) {
          error('E300', 'Cyclic type parameter bounds', node);
        }
        current = edges[current];
      }
    }
  }

  void registerFunction(FunctionDeclaration statement, _Scope scope,
      [List<FunctionDeclaration>? functions]) {
    if (statement.isDecorator) {
      model.decorators.add(statement.name);
    }
    _checkBoundCycles(statement.typeParameters, statement);
    final type = statement.returnType ??
        (statement.expressionBody == null
            ? (statement.generator == 'sync'
                ? 'void'
                : statement.generator == 'async' || statement.isAsync
                    ? 'void'
                    : 'void')
            : '<infer>');
    final effective = statement.generator == 'sync'
        ? (statement.returnType == null
            ? '<infer>'
            : 'Iterable<${statement.returnType}>')
        : statement.generator == 'async'
            ? (statement.returnType == null
                ? '<infer>'
                : 'Stream<${statement.returnType}>')
            : statement.isAsync &&
                    statement.returnType != null &&
                    !stripReadonlyType(statement.returnType!)
                        .startsWith('Future<')
                ? 'Future<${statement.returnType}>'
                : type;
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    for (final parameter in statement.typeParameters) {
      _typeBounds.remove(parameter.name);
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    _typeNames.addAll(statement.typeParameters.map((item) => item.name));
    if (effective != '<infer>') validateType(effective, statement);
    for (final parameter in statement.typeParameters) {
      if (parameter.bound != null) {
        validateType(parameter.bound!, parameter, allowVoid: false);
      }
    }
    _typeNames
      ..clear()
      ..addAll(savedTypes);
    _typeBounds
      ..clear()
      ..addAll(savedBounds);
    final symbol = create(statement.name, effective, function: statement);
    model.declarations[statement] = symbol;
    final existing = scope.symbols[statement.name];
    if (existing == null) {
      scope.symbols[statement.name] = symbol;
    } else if (existing.overloads.isEmpty ||
        existing.classDeclaration != null) {
      fail('Duplicate name: ${statement.name}', statement);
    } else if (existing.overloads
        .any((other) => sameSignature(other, statement))) {
      fail('Duplicate function or unsupported overload: ${statement.name}',
          statement);
    } else {
      existing.overloads.add(statement);
    }
    functions?.add(statement);
  }

  void registerClass(ClassDeclaration statement,
      {String? library, String? scopeName}) {
    _checkBoundCycles(statement.typeParameters, statement);
    final key = scopeName ?? statement.name;
    final owner = library ?? this.library;
    final existing = _global.symbols[key];
    if (existing?.classDeclaration == statement) {
      model.libraryOf[statement] = owner;
      return;
    }
    if (_global.symbols.containsKey(key)) {
      fail('Duplicate name: $key', statement);
    }
    final symbol = Symbol(key, key, key,
        classDeclaration: statement,
        library: owner,
        documentation: statement.documentation);
    model.libraryOf[statement] = owner;
    if (statement.kind == 'enum') model.enumNames.add(key);
    _global.symbols[key] = symbol;
    model.declarations[statement] = symbol;
    model.classes[key] = statement;
    for (final item in statement.cases) {
      final dartName =
          statement.kind == 'enum' ? '$key.${item.name}' : item.name;
      final caseSymbol = Symbol(item.name, dartName, key,
          classDeclaration: statement, classCase: item, library: owner);
      if (statement.kind != 'enum') {
        final existingCase = _global.symbols[item.name];
        if (existingCase != null) {
          final sameCase = identical(existingCase.classCase, item) ||
              (existingCase.library == owner &&
                  existingCase.classDeclaration?.name == statement.name &&
                  existingCase.classCase?.span.file == item.span.file &&
                  existingCase.classCase?.span.offset == item.span.offset);
          if (!sameCase) {
            fail('Duplicate case: ${item.name}', item);
          }
          model.declarations[item] = existingCase;
          continue;
        }
        _global.symbols[item.name] = caseSymbol;
      }
      model.declarations[item] = caseSymbol;
    }
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    for (final parameter in statement.typeParameters) {
      _typeBounds.remove(parameter.name);
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    _typeNames.addAll(statement.typeParameters.map((item) => item.name));
    for (final parameter in statement.typeParameters) {
      if (parameter.bound != null) {
        validateType(parameter.bound!, parameter, allowVoid: false);
      }
    }
    for (final field in statement.fields) {
      if (field.type == '<infer>') continue;
      validateType(field.type, field, allowVoid: false);
    }
    _checkVariance(statement);
    if (hasAnnotation(statement.annotations, 'Reflectable')) {
      model.reflectable.add(statement);
    }
    if (hasAnnotation(statement.annotations, 'Json')) {
      _registerJsonClass(statement);
    }
    for (final field in statement.fields.where((item) => item.isStatic)) {
      if (field.lazyBody != null) continue;
      analyzeStaticField(field);
    }
    final seenOperatorArities = <String, int>{};
    final seenOperatorSigs = <String>{};
    for (final method in statement.methods) {
      _methodOwners[method] = statement;
      _checkBoundCycles(method.typeParameters, method);
      if (hasAnnotation(statement.annotations, 'macro') &&
          method.name == 'define') {
        continue;
      }
      final declared = method.isOperator && method.returnType == null
          ? (const {'==', '<', '<=', '>', '>='}.contains(method.name)
              ? 'bool'
              : statement.name)
          : method.returnType;
      final type = declared ??
          (method.expressionBody == null
              ? (method.isAsync ? 'Future<void>' : 'void')
              : '<infer>');
      final effective = method.generator == 'sync'
          ? (method.returnType == null
              ? '<infer>'
              : 'Iterable<${method.returnType}>')
          : method.generator == 'async'
              ? (method.returnType == null
                  ? '<infer>'
                  : 'Stream<${method.returnType}>')
              : method.isAsync &&
                      method.returnType != null &&
                      !stripReadonlyType(method.returnType!)
                          .startsWith('Future<')
                  ? 'Future<${method.returnType}>'
                  : type;
      final added = method.typeParameters
          .map((item) => item.name)
          .where((name) => !_typeNames.contains(name))
          .toList();
      _typeNames.addAll(added);
      final savedMethodBounds = {..._typeBounds};
      for (final parameter in method.typeParameters) {
        _typeBounds.remove(parameter.name);
        if (parameter.bound != null) {
          _typeBounds[parameter.name] = parameter.bound!;
        }
      }
      if (effective != '<infer>') validateType(effective, method);
      _typeBounds
        ..clear()
        ..addAll(savedMethodBounds);
      _typeNames.removeAll(added);
      late final String dartName;
      if (method.isOperator) {
        if (method.name == '==') {
          if (method.parameters.length != 1) {
            fail('operator == requires exactly one parameter', method);
          }
          if (effective != '<infer>' && effective != 'bool') {
            fail('operator == must return bool', method);
          }
        }
        final sigKey =
            '${method.name}(${method.parameters.map((p) => p.type.trim()).join(",")})';
        if (!seenOperatorSigs.add(sigKey)) {
          error('E201', 'Duplicate operator overload: ${method.name}', method);
        }
        final isUnary = method.parameters.isEmpty;
        final arityKey = '${method.name}/${method.parameters.length}';
        final idx = seenOperatorArities[arityKey] ?? 0;
        seenOperatorArities[arityKey] = idx + 1;
        final isDartNativeOp =
            method.name != '**' && !(method.name == '+' && isUnary);
        dartName = idx == 0 && isDartNativeOp
            ? method.name
            : _mangledOperatorName(method.name, idx, unary: isUnary);
      } else {
        dartName =
            method.visibility == 'private' && !method.name.startsWith('_')
                ? '_${method.name}'
                : method.name;
      }
      final symbol = Symbol(method.name, dartName, effective, function: method)
          .withFunction(method);
      model.declarations[method] = symbol;
    }
    _typeNames
      ..clear()
      ..addAll(savedTypes);
    _typeBounds
      ..clear()
      ..addAll(savedBounds);
  }

  String _mangledOperatorName(String op, int index,
      {bool unary = false, String? prefix}) {
    final tag = switch (op) {
      '+' => unary ? 'uplus' : 'add',
      '-' => unary ? 'uneg' : 'sub',
      '*' => 'mul',
      '/' => 'div',
      '~/' => 'idiv',
      '%' => 'mod',
      '**' => 'pow',
      '==' => 'eq',
      '<' => 'lt',
      '<=' => 'lte',
      '>' => 'gt',
      '>=' => 'gte',
      '&' => 'band',
      '|' => 'bor',
      '^' => 'bxor',
      '~' => unary ? 'ubnot' : 'bnot',
      '<<' => 'shl',
      '>>' => 'shr',
      '>>>' => 'ushr',
      '[]' => 'idxGet',
      '[]=' => 'idxSet',
      _ => 'op',
    };
    if (prefix != null && prefix.isNotEmpty) {
      final safe = prefix.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
      return '\$qudsOp_${safe}_${tag}_$index';
    }
    return '\$qudsOp_${tag}_$index';
  }

  void registerExtension(ExtensionDeclaration statement,
      {String library = ''}) {
    model.extensions.add(statement);
    final savedTypes = {..._typeNames};
    _typeNames.addAll(statement.typeParameters.map((item) => item.name));
    final seenExtArities = <String, int>{};
    for (final method in statement.methods) {
      final added = method.typeParameters.map((item) => item.name).toList();
      _typeNames.addAll(added);
      final declared = method.isOperator &&
              method.returnType == null &&
              method.expressionBody == null
          ? (const {'==', '<', '<=', '>', '>='}.contains(method.name)
              ? 'bool'
              : statement.target)
          : method.returnType;
      final type =
          declared ?? (method.expressionBody == null ? 'void' : '<infer>');
      if (type != '<infer>') validateType(type, method);
      for (final parameter in method.parameters) {
        validateType(
            parameter.variadic ? 'List<${parameter.type}>' : parameter.type,
            parameter,
            allowVoid: false);
      }
      _typeNames.removeAll(added);
      final String dartName;
      if (method.isOperator) {
        final isUnary = method.parameters.isEmpty;
        final extName = statement.name;
        if (extName != null && extName.isNotEmpty) {
          final arityKey = '${method.name}/${method.parameters.length}';
          final idx = seenExtArities[arityKey] ?? 0;
          seenExtArities[arityKey] = idx + 1;
          dartName = _mangledOperatorName(method.name, idx,
              unary: isUnary, prefix: extName);
        } else {
          dartName = _mangledOperatorName(method.name, _extOpCounter++,
              unary: isUnary);
        }
      } else {
        dartName = method.name;
      }
      final symbol = Symbol(method.name, dartName, type,
              function: method,
              library: library,
              documentation: method.documentation)
          .withFunction(method);
      model.declarations[method] = symbol;
    }
    _typeNames
      ..clear()
      ..addAll(savedTypes);
  }

  void _registerJsonClass(ClassDeclaration statement) {
    const allowedKinds = {'class', 'value', 'enum', 'sealedType'};
    if (!allowedKinds.contains(statement.kind) ||
        statement.typeParameters.isNotEmpty ||
        statement.modifiers.contains('abstract')) {
      fail(
          '@Json is only supported on concrete non-generic classes, value classes, enums, and sealed types',
          statement);
    }
    model.jsonClasses.add(statement);
    final span = statement.span;
    void addSynth(
      String name,
      List<Parameter> params,
      String returnType, {
      bool isStatic = false,
      bool readonlyMethod = false,
    }) {
      if (statement.methods.any((m) => m.name == name)) return;
      final fn = FunctionDeclaration(
        name,
        params,
        returnType,
        const [],
        null,
        span,
        isStatic: isStatic,
        readonlyMethod: readonlyMethod,
      );
      statement.methods.add(fn);
      model.jsonSynthesizedMethods.add(fn);
    }

    if (statement.kind == 'enum') {
      addSynth('toJson', const [], 'String', readonlyMethod: true);
      addSynth(
        'fromJson',
        [Parameter('value', 'Object?', false, span)],
        statement.name,
        isStatic: true,
      );
      addSynth(
        'tryFromJson',
        [Parameter('value', 'Object?', false, span)],
        'Result<${statement.name}, String>',
        isStatic: true,
      );
      return;
    }

    addSynth('toJson', const [], 'Map<String, Object?>', readonlyMethod: true);
    addSynth('toJsonString', const [], 'String', readonlyMethod: true);
    addSynth(
      'fromJson',
      [Parameter('data', 'Map<String, Object?>', false, span)],
      statement.name,
      isStatic: true,
    );
    addSynth(
      'tryFromJson',
      [Parameter('data', 'Map<String, Object?>', false, span)],
      'Result<${statement.name}, String>',
      isStatic: true,
    );
    addSynth(
      'fromJsonString',
      [Parameter('source', 'String', false, span)],
      statement.name,
      isStatic: true,
    );
    addSynth(
      'tryFromJsonString',
      [Parameter('source', 'String', false, span)],
      'Result<${statement.name}, String>',
      isStatic: true,
    );
  }

  void _checkJsonClasses(List<Statement> topLevel) {
    for (final statement in topLevel) {
      if (statement is! ClassDeclaration) continue;
      if (!model.jsonClasses.contains(statement)) continue;
      if (statement.kind == 'enum') continue;
      if (statement.kind == 'sealedType') {
        final disc = jsonDiscriminator(statement);
        for (final item in statement.cases) {
          for (final field in item.fields) {
            if (field.name == disc) {
              fail(
                  '@Json sealed case field "${field.name}" collides with discriminator "$disc"',
                  field);
            }
            _validateJsonFieldType(field.type, field);
          }
        }
        continue;
      }
      final seenKeys = <String>{};
      for (final field in statement.fields) {
        if (field.isStatic || field.isEvent || field.lazyBody != null) continue;
        if (jsonFieldIgnored(field)) {
          if (field.initializer == null && !isNullableType(field.type)) {
            fail(
                '@JsonKey(ignore: true) requires a default value or nullable type',
                field);
          }
          continue;
        }
        final key = jsonFieldKey(field);
        if (!seenKeys.add(key)) {
          fail('Duplicate @Json key "$key" in ${statement.name}', field);
        }
        _validateJsonFieldType(field.type, field);
      }
    }
  }

  void _validateJsonFieldType(String rawType, Node node) {
    final resolved = _resolveType(rawType);
    final bare = nonNullableType(stripReadonlyType(resolved));
    const primitives = {
      'String',
      'int',
      'double',
      'num',
      'bool',
      'Object',
      'dynamic',
      'DateTime',
      'Duration',
    };
    if (primitives.contains(bare)) return;
    if ((bare.startsWith('List<') || bare.startsWith('Set<')) &&
        bare.endsWith('>')) {
      final inner = bare.substring(bare.indexOf('<') + 1, bare.length - 1);
      _validateJsonFieldType(inner, node);
      return;
    }
    if (bare.startsWith('Map<') && bare.endsWith('>')) {
      final parts = splitTypeList(bare.substring(4, bare.length - 1));
      if (parts.length == 2) {
        if (_resolveType(parts[0]) != 'String') {
          fail(
              '@Json only supports Map with String keys, found $rawType', node);
        }
        _validateJsonFieldType(parts[1], node);
        return;
      }
    }
    final decl = _typeSymbol(bare)?.classDeclaration;
    if (decl != null &&
        (model.jsonClasses.contains(decl) ||
            hasAnnotation(decl.annotations, 'Json'))) {
      return;
    }
    fail(
        'Type $rawType is not supported by @Json; annotate nested models with @Json or mark field @JsonKey(ignore: true)',
        node);
  }

  void _expandInterfaceDelegations(List<Statement> topLevel) {
    for (final statement in topLevel) {
      if (statement is! ClassDeclaration) continue;
      if (statement.interfaceDelegates.isEmpty) continue;
      final savedTypes = {..._typeNames};
      final savedBounds = {..._typeBounds};
      _typeNames.addAll(statement.typeParameters.map((p) => p.name));
      for (final p in statement.typeParameters) {
        _typeBounds.remove(p.name);
        if (p.bound != null) _typeBounds[p.name] = p.bound!;
      }
      try {
        for (final entry in statement.interfaceDelegates.entries) {
          _expandOneDelegation(statement, entry.key, entry.value);
        }
      } finally {
        _typeNames
          ..clear()
          ..addAll(savedTypes);
        _typeBounds
          ..clear()
          ..addAll(savedBounds);
      }
    }
  }

  void _expandOneDelegation(
      ClassDeclaration cls, String ifaceType, String fieldName) {
    final delegateField = _fieldsOf(cls)
        .where((f) => f.name == fieldName && !f.isStatic)
        .firstOrNull;
    if (delegateField == null) {
      error('E700', 'Delegate field $fieldName is not defined on ${cls.name}',
          cls);
    }
    validateType(ifaceType, cls, allowVoid: false);
    final ifaceHead = _genericHead(ifaceType);
    final ifaceDecl = _typeSymbol(ifaceHead)?.classDeclaration;
    if (ifaceDecl == null || ifaceDecl.kind != 'interface') {
      error('E700', 'implements expects an interface', cls);
    }
    final fieldType =
        model.declarations[delegateField]?.type ?? delegateField.type;
    if (!compatible(fieldType, ifaceType)) {
      error(
          'E300',
          'Delegate field $fieldName of type $fieldType does not implement $ifaceType',
          delegateField);
    }

    bool hasConcreteFieldOrProp(ClassDeclaration cur, String name,
        [Set<ClassDeclaration>? seen]) {
      final visitedCls = seen ?? <ClassDeclaration>{};
      if (!visitedCls.add(cur)) return false;
      if (cur.fields.any((x) => !x.isStatic && x.name == name) ||
          cur.properties.any((x) => x.name == name)) {
        return true;
      }
      for (final m in cur.mixins) {
        final d = _typeSymbol(_genericHead(m))?.classDeclaration;
        if (d != null && hasConcreteFieldOrProp(d, name, visitedCls)) {
          return true;
        }
      }
      if (cur.superclass != null) {
        final d = _typeSymbol(_genericHead(cur.superclass!))?.classDeclaration;
        if (d != null &&
            d.kind != 'interface' &&
            hasConcreteFieldOrProp(d, name, visitedCls)) {
          return true;
        }
      }
      return false;
    }

    bool hasConcreteMethod(ClassDeclaration cur, String name,
        [Set<ClassDeclaration>? seen]) {
      final visitedCls = seen ?? <ClassDeclaration>{};
      if (!visitedCls.add(cur)) return false;
      if (cur.methods.any((x) => !x.isStatic && x.name == name)) return true;
      for (final m in cur.mixins) {
        final d = _typeSymbol(_genericHead(m))?.classDeclaration;
        if (d != null && hasConcreteMethod(d, name, visitedCls)) return true;
      }
      if (cur.superclass != null) {
        final d = _typeSymbol(_genericHead(cur.superclass!))?.classDeclaration;
        if (d != null &&
            d.kind != 'interface' &&
            hasConcreteMethod(d, name, visitedCls)) {
          return true;
        }
      }
      return false;
    }

    final visited = <String>{};
    void delegateFace(ClassDeclaration face, Map<String, String> subst) {
      if (!visited.add(face.name)) return;
      String sub(String raw) => _substitute(_classMemberType(raw, face), subst);

      // 1. Abstract getters (`name: Type` in interface)
      for (final f in face.fields) {
        if (hasConcreteFieldOrProp(cls, f.name)) continue;
        final propType = sub(f.type);
        cls.properties.add(PropertyDeclaration(
          f.name,
          propType,
          MemberAccess(
              Identifier(fieldName, cls.span), f.name, false, cls.span),
          null,
          null,
          null,
          cls.span,
        ));
      }

      // 2. Properties (`property name: Type: get / set`)
      for (final p in face.properties) {
        if (hasConcreteFieldOrProp(cls, p.name)) continue;
        final propType = sub(p.type);
        final hasGetter = p.getter != null || p.getterBody != null;
        final hasSetter = p.setterBody != null;
        cls.properties.add(PropertyDeclaration(
          p.name,
          propType,
          hasGetter
              ? MemberAccess(
                  Identifier(fieldName, cls.span), p.name, false, cls.span)
              : null,
          null,
          hasSetter ? 'value' : null,
          hasSetter
              ? [
                  MemberAssignment(
                    Identifier(fieldName, cls.span),
                    p.name,
                    '=',
                    Identifier('value', cls.span),
                    cls.span,
                  )
                ]
              : null,
          cls.span,
        ));
      }

      // 3. Methods
      for (final m in face.methods) {
        if (m.isStatic) continue;
        if (hasConcreteMethod(cls, m.name)) continue;
        final retRaw = m.returnType ?? 'void';
        final retType = sub(retRaw);
        final params = <Parameter>[
          for (final p in m.parameters)
            Parameter(
              p.name,
              sub(p.type),
              p.mutable,
              cls.span,
              defaultValue: p.defaultValue,
              variadic: p.variadic,
              kind: p.kind,
            ),
        ];
        final callArgs = <Argument>[
          for (final p in params)
            if (p.kind == ParameterKind.requiredNamed ||
                p.kind == ParameterKind.optionalNamed)
              Argument(p.name, Identifier(p.name, cls.span), cls.span)
            else if (p.variadic)
              Argument(
                  null,
                  SpreadElement(Identifier(p.name, cls.span), false, cls.span),
                  cls.span)
            else
              Argument(null, Identifier(p.name, cls.span), cls.span),
        ];
        final Expression memberTarget = MemberAccess(
            Identifier(fieldName, cls.span), m.name, false, cls.span);
        final Expression callCallee = m.typeParameters.isEmpty
            ? memberTarget
            : TypeApplication(
                memberTarget,
                [for (final tp in m.typeParameters) tp.name],
                cls.span,
              );
        final Expression callExpr = CallExpression(
          callCallee,
          callArgs,
          cls.span,
        );
        final Expression forwarded =
            m.isAsync ? AwaitExpression(callExpr, cls.span) : callExpr;
        final isVoid = retType == 'void' ||
            (m.isAsync && (retType == 'void' || retType == 'Future<void>'));
        final synthesized = FunctionDeclaration(
          m.name,
          params,
          m.returnType == null ? null : retType,
          isVoid ? [ExpressionStatement(forwarded, cls.span)] : null,
          isVoid ? null : forwarded,
          cls.span,
          isAsync: m.isAsync,
          generator: m.generator,
          isOperator: m.isOperator,
          readonlyMethod: m.readonlyMethod,
          typeParameters: m.typeParameters,
        );
        cls.methods.add(synthesized);
        final declaredReturn = synthesized.isAsync
            ? (retType.startsWith('Future<') ? retType : 'Future<$retType>')
            : retType;
        model.declarations[synthesized] = Symbol(
          synthesized.name,
          synthesized.name,
          declaredReturn,
          function: synthesized,
          library: library,
        ).withFunction(synthesized);
      }

      // 4. Transitive super-interface delegation (`interface Sub extends Base:`)
      if (face.superclass != null) {
        final superType = sub(face.superclass!);
        final superDecl =
            _typeSymbol(_genericHead(superType))?.classDeclaration;
        if (superDecl != null && superDecl.kind == 'interface') {
          delegateFace(superDecl, _genericSubstitution(superType, superDecl));
        }
      }
    }

    delegateFace(ifaceDecl, _genericSubstitution(ifaceType, ifaceDecl));
  }

  void checkShape(ClassDeclaration type) {
    final names = {..._typeNames};
    final bounds = {..._typeBounds};
    _typeNames.addAll(type.typeParameters.map((p) => p.name));
    for (final p in type.typeParameters) {
      _typeBounds.remove(p.name);
      if (p.bound != null) _typeBounds[p.name] = p.bound!;
    }
    try {
      _checkShape(type);
    } finally {
      _typeNames
        ..clear()
        ..addAll(names);
      _typeBounds
        ..clear()
        ..addAll(bounds);
    }
  }

  void _checkShape(ClassDeclaration type) {
    _fieldsOf(type);
    if (type.modifiers.contains('singleton')) {
      for (final field in type.fields) {
        if (field.initializer == null && field.lazyBody == null) {
          error('E704', 'A singleton field is not initialized', field);
        }
      }
    }
    if (type.kind == 'value' || type.modifiers.contains('value')) {
      for (final field in type.fields) {
        if (field.mutable) {
          error('E706', 'A value class field cannot be var', field);
        }
      }
    }
    if (type.kind == 'enum') {
      for (final field in type.fields) {
        if (!field.isStatic && field.mutable) {
          error('E706', 'An enum field cannot be var', field);
        }
      }
      _checkEnumCases(type);
    }
    for (final field in type.fields) {
      if (field.isCovariant && (field.isStatic || !field.mutable)) {
        error('E300',
            'covariant can only be applied to mutable instance fields', field);
      }
    }
    if (type.constructors.isNotEmpty &&
        !type.modifiers.contains('abstract') &&
        type.kind != 'interface') {
      for (final field in type.fields) {
        if (field.isStatic ||
            field.mutable ||
            field.isExternal ||
            field.initializer != null ||
            field.lazyBody != null) {
          continue;
        }
        for (final constructor in type.constructors
            .where((item) => !item.factory && !item.isExternal)) {
          if (constructor.superCall?.isRedirect == true) continue;
          final initialized = constructor.parameters.any((parameter) =>
              parameter.initializing == 'this' && parameter.name == field.name);
          if (!initialized && !_bodyAssigns(constructor.body, field.name)) {
            error('E704', 'A final field is not initialized', field);
          }
        }
      }
    }
    final parentName = type.superclass;
    final parent = parentName == null
        ? null
        : _typeSymbol(_genericHead(parentName))?.classDeclaration;
    if (parentName != null) validateType(parentName, type, allowVoid: false);
    for (final constructor in type.constructors) {
      final sc = constructor.superCall;
      if (sc == null) continue;
      if (sc.isRedirect) {
        if (constructor.factory) {
          error('E700', 'A factory constructor cannot redirect with this', sc);
        }
        if (constructor.body != null && constructor.body!.isNotEmpty) {
          error('E700', 'A redirecting constructor cannot have a body', sc);
        }
        if (sc.name == constructor.name) {
          error('E700', 'A constructor cannot redirect to itself', sc);
        }
        final target = type.constructors
            .where((c) => c.name == sc.name && !c.factory)
            .toList();
        if (target.isEmpty) {
          final targetDesc = sc.name == null ? 'unnamed' : sc.name!;
          error(
              'E700', 'Class ${type.name} has no constructor $targetDesc', sc);
        } else {
          _checkSuperCallArgs(
              constructor, sc, _ctorParameters(type, target.first));
        }
        continue;
      }
      if (type.superclass == null) {
        error('E700', 'A super constructor call requires a superclass', sc);
      }
      if (constructor.factory) {
        error('E700', 'A factory constructor cannot call super', sc);
      }
    }
    if (parent != null && parent.kind != 'interface') {
      if (type.constructors.isEmpty &&
          parent.constructors.isNotEmpty &&
          _synthesizedParentConstructor(type) == null) {
        error(
            'E910',
            'Synthesizing a constructor over explicit parent constructors needs further conformance',
            type);
      }
      for (final constructor in type.constructors.where((c) => !c.factory)) {
        final sc = constructor.superCall;
        if (sc != null && sc.isRedirect) continue;
        if (sc != null) {
          if (sc.name != null) {
            final target = parent.constructors
                .where((c) => c.name == sc.name && !c.factory)
                .toList();
            if (target.isEmpty) {
              error(
                  'E700',
                  'Superclass ${parent.name} has no constructor ${sc.name}',
                  sc);
            } else {
              _checkSuperCallArgs(constructor, sc, target.first.parameters);
            }
          } else if (parent.constructors.isEmpty) {
            final synthParams = _fieldsOf(parent)
                .where((f) => !f.isStatic && f.lazyBody == null)
                .map((f) => Parameter(
                      f.name,
                      f.type,
                      false,
                      f.span,
                      defaultValue: f.initializer,
                      kind: f.requiredField && f.initializer == null
                          ? ParameterKind.requiredNamed
                          : ParameterKind.optionalNamed,
                    ))
                .toList();
            _checkSuperCallArgs(constructor, sc, synthParams);
          } else {
            final unnamed =
                parent.constructors.where((c) => c.name == null && !c.factory);
            if (unnamed.isEmpty) {
              error('E700',
                  'A superclass needs an unnamed generative constructor', sc);
            } else {
              _checkSuperCallArgs(constructor, sc, unnamed.first.parameters);
            }
          }
          continue;
        }
        final unnamed =
            parent.constructors.where((c) => c.name == null && !c.factory);
        if (parent.constructors.isNotEmpty && unnamed.isEmpty) {
          error('E700', 'A superclass needs an unnamed generative constructor',
              constructor);
        }
        final required = parent.constructors.isEmpty
            ? _fieldsOf(parent)
                .where((f) =>
                    f.requiredField &&
                    f.initializer == null &&
                    !f.isStatic &&
                    f.lazyBody == null)
                .map((f) => f.name)
            : unnamed.first.parameters
                .where((p) => p.defaultValue == null)
                .map((p) => p.name);
        for (final name in required) {
          if (!constructor.parameters
              .any((p) => p.initializing == 'super' && p.name == name)) {
            error('E704', 'Superclass parameter $name is not initialized',
                constructor);
          }
        }
      }
    }
    if (parent != null &&
        (parent.modifiers.contains('final') || parent.kind == 'final')) {
      error('E720', 'A final class cannot be extended', type);
    }
    if (parent != null) _rejectSealedOutside(type, parent);
    for (final name in type.interfaces) {
      final face = _typeSymbol(_genericHead(name))?.classDeclaration;
      if (face != null) _rejectSealedOutside(type, face);
    }
    if (parent != null && parent.modifiers.contains('base')) {
      final allowed = type.modifiers.contains('base') ||
          type.modifiers.contains('final') ||
          type.modifiers.contains('sealed') ||
          type.kind == 'sealed';
      if (!allowed) {
        error('E720',
            'A subtype of a base class must be base, final, or sealed', type);
      }
    }
    for (final name in type.interfaces) {
      _checkInterface(type, name, {});
    }
    if (type.kind == 'interface') {
      final seen = <ClassDeclaration>{};
      ClassDeclaration? current = type;
      while (current != null) {
        if (!seen.add(current)) {
          error('E700', 'Cyclic interface inheritance', type);
        }
        final edge = current.superclass;
        if (edge == null) break;
        final next = _typeSymbol(_genericHead(edge))?.classDeclaration;
        if (next?.kind != 'interface') {
          error('E700', 'An interface extends an interface', type);
        }
        current = next;
      }
      if (type.superclass != null) {
        validateType(type.superclass!, type, allowVoid: false);
      }
    }
    for (final name in type.mixins) {
      final head = _genericHead(name);
      final sym = _typeSymbol(head);
      if ((sym != null && (sym.external || sym.nativeClass != null)) ||
          _nativeShape(head) != null) {
        validateType(name, type, allowVoid: false);
        continue;
      }
      final mixin = sym?.classDeclaration;
      if (mixin == null ||
          (mixin.kind != 'mixin' && mixin.kind != 'mixinClass')) {
        error('E702', 'with expects a mixin', type);
      }
      final onType = mixin.onType;
      if (onType != null && !_satisfiesOn(type, onType)) {
        error('E702', 'mixin $name requires $onType', type);
      }
    }
    for (final constructor in type.constructors) {
      for (final parameter in constructor.parameters) {
        if (parameter.initializing != 'this') continue;
        final lazy = type.fields.where(
            (field) => field.name == parameter.name && field.lazyBody != null);
        if (lazy.isNotEmpty) {
          fail('by lazy is not a constructor parameter', parameter);
        }
      }
    }
    _checkMixinChain(type);
  }

  void _checkMixinChain(ClassDeclaration type) {
    if (type.mixins.isEmpty) return;
    final members = <String, (List<String>, String, String)>{};
    void add(String owner, String name, List<String> parameters, String returns,
        bool fromMixin) {
      final previous = members[name];
      if (fromMixin &&
          previous != null &&
          !_overrideFits(previous.$1, previous.$2, parameters, returns)) {
        error('E300', '$owner.$name does not override ${previous.$3}.$name',
            type);
      }
      members[name] = (parameters, returns, owner);
    }

    void take(ClassDeclaration source, bool fromMixin) {
      for (final field in source.fields) {
        if (field.isStatic) continue;
        add(source.name, field.name, const [], field.type, fromMixin);
      }
      for (final method in source.methods) {
        if (method.isStatic || method.isOperator) continue;
        final returns =
            model.declarations[method]?.type ?? method.returnType ?? 'void';
        add(
            source.name,
            method.name,
            [for (final parameter in method.parameters) parameter.type],
            returns,
            fromMixin);
      }
    }

    var parentName = type.superclass;
    final parents = <ClassDeclaration>[];
    while (parentName != null) {
      final parent = _global.symbols[parentName]?.classDeclaration;
      if (parent == null) break;
      parents.add(parent);
      parentName = parent.superclass;
    }
    for (final parent in parents.reversed) {
      take(parent, false);
    }
    for (final name in type.mixins) {
      final mixin = _global.symbols[name]?.classDeclaration;
      if (mixin != null) take(mixin, true);
    }
  }

  bool _overrideFits(List<String> baseParameters, String baseReturns,
      List<String> nextParameters, String nextReturns) {
    if (baseParameters.length != nextParameters.length) return false;
    if (baseReturns == '<infer>' || nextReturns == '<infer>') return true;
    if (baseReturns == 'void' || nextReturns == 'void') {
      if (baseReturns != nextReturns) return false;
    } else if (!compatible(nextReturns, baseReturns)) {
      return false;
    }
    for (var i = 0; i < baseParameters.length; i++) {
      if (!compatible(baseParameters[i], nextParameters[i])) return false;
    }
    return true;
  }

  void _checkSingletonCycles() {
    final nodes = <String, ClassDeclaration>{};
    final edges = <String, Set<String>>{};
    for (final type in model.classes.values) {
      if (!type.modifiers.contains('singleton')) continue;
      nodes[type.name] = type;
      final refs = <String>{};
      for (final field in type.fields) {
        final initial = field.initializer;
        if (initial == null) continue;
        walkAst(initial, (node) {
          if (node is MemberAccess &&
              node.name == 'instance' &&
              node.object is Identifier) {
            refs.add((node.object as Identifier).name);
          }
        });
      }
      edges[type.name] = refs;
    }
    final state = <String, int>{};
    void visit(String name) {
      final mark = state[name] ?? 0;
      if (mark == 1) {
        error('E707', 'Singleton initialization cycles', nodes[name]!);
      }
      if (mark != 0) return;
      state[name] = 1;
      for (final next in edges[name] ?? const <String>{}) {
        if (nodes.containsKey(next)) visit(next);
      }
      state[name] = 2;
    }

    for (final name in nodes.keys) {
      visit(name);
    }
  }

  bool _satisfiesOn(ClassDeclaration type, String onType) {
    var name = type.superclass;
    while (name != null) {
      if (name == onType) return true;
      name = _global.symbols[name]?.classDeclaration?.superclass;
    }
    return false;
  }

  void analyzeExtension(ExtensionDeclaration type, FunctionDeclaration method) {
    final saved = _scope;
    final savedThis = _thisType;
    final savedReadonly = _readonlyMethod;
    final home = model.libraryOf[type] ?? '';
    _readonlyMethod = isReadonlyMethod(method);
    _scope = _Scope(
        home.isNotEmpty && home != library ? _libraryScope(home) : _global);
    _thisType = type.target;
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    _typeNames.addAll(type.typeParameters.map((item) => item.name));
    for (final parameter in type.typeParameters) {
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    try {
      analyzeFunction(method);
    } finally {
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _readonlyMethod = savedReadonly;
      _thisType = savedThis;
      _scope = saved;
    }
  }

  void analyzeLazy(ClassDeclaration type, FieldDeclaration field) {
    if (!_analyzedLazy.add(field)) return;
    if (type.kind == 'interface') fail('by lazy needs a class', field);
    final saved = _scope;
    final savedThis = _thisType;
    final savedDepth = _doDepth;
    final savedResult = _doType;
    _scope = _Scope(_global);
    _doDepth++;
    _doType = null;
    if (field.isStatic) {
      _thisType = null;
    } else {
      _thisType = type.name;
      _installFields(type);
    }
    String? produced;
    try {
      statements(field.lazyBody!);
      produced = _doType;
    } finally {
      _doDepth = savedDepth;
      _doType = savedResult;
      _thisType = savedThis;
      _scope = saved;
    }
    if (produced == null) {
      error('E109', 'by lazy must finish with result', field);
    }
    final declared = field.type == '<infer>' ? produced : field.type;
    if (field.type != '<infer>') {
      validateType(field.type, field, allowVoid: false);
      if (!compatible(produced, declared)) {
        fail('Cannot initialize $declared with $produced', field);
      }
    }
    final dart = field.visibility == 'private' && !field.name.startsWith('_')
        ? '_${field.name}'
        : field.name;
    model.declarations[field] =
        Symbol(field.name, dart, declared, field: !field.isStatic);
  }

  void analyzeExtensionProperty(
      ExtensionDeclaration type, PropertyDeclaration property) {
    final saved = _scope;
    final savedThis = _thisType;
    _scope = _Scope(_global);
    _thisType = type.target;
    final savedTypes = {..._typeNames};
    _typeNames.addAll(type.typeParameters.map((item) => item.name));
    if (property.getter case final getter?) {
      final savedExpected = _expected;
      _expected = property.type;
      final String returned;
      try {
        returned = expression(getter);
      } finally {
        _expected = savedExpected;
      }
      if (!compatible(returned, property.type)) {
        fail('Getter type $returned is incompatible with ${property.type}',
            getter);
      }
    } else if (property.getterBody case final body?) {
      statements(body);
    }
    if (property.setterBody case final body?) {
      final nested = _scope;
      _scope = _Scope(nested);
      final param = property.setter ?? 'value';
      _scope.symbols[param] = Symbol(param, param, property.type);
      statements(body);
      _scope = nested;
    }
    _typeNames
      ..clear()
      ..addAll(savedTypes);
    _thisType = savedThis;
    _scope = saved;
  }

  void checkRequirements(ClassDeclaration type) {
    if (type.requirements.isEmpty) return;
    final saved = _scope;
    final savedThis = _thisType;
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    final home = model.libraryOf[type] ?? '';
    final savedMethodLibrary = _methodLibrary;
    _methodLibrary = home.isEmpty ? library : home;
    _scope = _Scope(
        home.isNotEmpty && home != library ? _libraryScope(home) : _global);
    _thisType = type.name;
    _typeNames.addAll(type.typeParameters.map((item) => item.name));
    for (final parameter in type.typeParameters) {
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    try {
      _installFields(type);
      for (final requirement in type.requirements) {
        final condition = expression(requirement);
        if (condition != 'bool') {
          fail(
              type.kind == 'extensionType'
                  ? 'require condition must be bool'
                  : 'where invariant condition must be bool',
              requirement);
        }
      }
    } finally {
      _methodLibrary = savedMethodLibrary;
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
      _thisType = savedThis;
      _scope = saved;
    }
  }

  void analyzeMethod(ClassDeclaration type, FunctionDeclaration method) {
    if (hasAnnotation(type.annotations, 'macro') && method.name == 'define') {
      return;
    }
    final saved = _scope;
    final savedThis = _thisType;
    final savedReadonly = _readonlyMethod;
    final home = model.libraryOf[type] ?? '';
    final savedMethodLibrary = _methodLibrary;
    _methodLibrary = home.isEmpty ? library : home;
    _scope = _Scope(
        home.isNotEmpty && home != library ? _libraryScope(home) : _global);
    _thisType = method.isStatic ? null : (type.onType ?? type.name);
    final savedTypes = {..._typeNames};
    _typeNames
      ..addAll(type.typeParameters.map((item) => item.name))
      ..addAll(method.typeParameters.map((item) => item.name));
    final savedBounds = {..._typeBounds};
    for (final parameter in [
      ...type.typeParameters,
      ...method.typeParameters
    ]) {
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    try {
      _readonlyMethod = isReadonlyMethod(method);
      if (!method.isStatic) _installFields(type);
      analyzeFunction(method);
      _checkOverride(type, method);
    } finally {
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
      _readonlyMethod = savedReadonly;
      _thisType = savedThis;
      _scope = saved;
      _methodLibrary = savedMethodLibrary;
    }
  }

  /// Default expressions are checked in the class scope, including `T` in
  /// `Box<T>`. A later call substitutes the constructed type arguments.
  void _typeConstructorDefaults(
      ClassDeclaration type, ConstructorDeclaration constructor) {
    if (!_typedConstructorDefaults.add(constructor)) return;
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    final savedExpected = _expected;
    final savedScope = _scope;
    final home = model.libraryOf[type] ?? library;
    _typeNames.addAll(type.typeParameters.map((parameter) => parameter.name));
    for (final parameter in type.typeParameters) {
      _typeBounds.remove(parameter.name);
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    _scope = _Scope(home.isEmpty ? _global : _libraryScope(home));
    try {
      for (final parameter in constructor.parameters) {
        final declared = model.declarations[parameter]?.type ?? parameter.type;
        final symbol = Symbol(parameter.name, parameter.name, declared);
        _scope.symbols[parameter.name] = symbol;
        final value = parameter.defaultValue;
        if (value == null || model.types.containsKey(value)) continue;
        _expected = declared;
        expression(value);
      }
    } finally {
      _expected = savedExpected;
      _scope = savedScope;
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
    }
  }

  void analyzeConstructor(
      ClassDeclaration type, ConstructorDeclaration constructor) {
    if (constructor.annotations.isNotEmpty) {
      _checkMetadata(constructor.annotations, owner: constructor);
    }
    if (constructor.constant && constructor.body != null) {
      final ownFields = type.fields
          .where((f) => !f.isStatic && f.lazyBody == null)
          .map((f) => f.name)
          .toSet();
      final hasRuntimeStmt = constructor.body!.any((stmt) {
        if (stmt is RequireStatement && stmt.kind == 'assert') return false;
        if (stmt is Binding &&
            stmt.mode == BindingMode.inferred &&
            stmt.operator == '=' &&
            ownFields.contains(stmt.name)) {
          return false;
        }
        if (stmt is MemberAssignment &&
            stmt.object is ThisExpression &&
            stmt.operator == '=' &&
            ownFields.contains(stmt.name)) {
          return false;
        }
        return true;
      });
      if (hasRuntimeStmt) {
        error('E401', 'A const constructor cannot have a body', constructor);
      }
    }
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    _typeNames.addAll(type.typeParameters.map((p) => p.name));
    for (final p in type.typeParameters) {
      _typeBounds.remove(p.name);
      if (p.bound != null) _typeBounds[p.name] = p.bound!;
    }
    final saved = _scope;
    final savedThis = _thisType;
    _scope = _Scope(_global);
    _thisType = type.name;
    _installFields(type, assignable: true);
    for (final parameter in _ctorParameters(type, constructor)) {
      final symbol =
          Symbol(parameter.name, parameter.name, _resolveType(parameter.type));
      _scope.symbols[parameter.name] = symbol;
      model.declarations[parameter] = symbol;
      final original = constructor.parameters
          .where((item) => item.name == parameter.name)
          .firstOrNull;
      if (original != null) model.declarations[original] = symbol;
    }
    final parameterNames = <String>[];
    for (final parameter in constructor.parameters) {
      if (parameter.defaultValue case final value?) {
        restrictDefault(value, parameterNames.toSet(),
            constructor.parameters.map((item) => item.name).toSet());
        final savedExpected = _expected;
        final expectedType =
            model.declarations[parameter]?.type ?? parameter.type;
        _expected = expectedType;
        final String actual;
        try {
          actual = expression(value);
        } finally {
          _expected = savedExpected;
        }
        if (!_acceptExpected(value, actual, expectedType)) {
          error('E200',
              'Default type $actual is incompatible with $expectedType', value);
        }
      }
      parameterNames.add(parameter.name);
    }
    if (!constructor.isExternal) {
      if (constructor.superCall case final sc?) {
        List<Parameter>? parentParams;
        Map<String, String> subs = const <String, String>{};
        if (sc.isRedirect) {
          final target = type.constructors
              .where((c) => c.name == sc.name && !c.factory)
              .firstOrNull;
          if (target != null) parentParams = _ctorParameters(type, target);
        } else {
          final parentName = type.superclass;
          final parent = parentName == null
              ? null
              : _typeSymbol(_genericHead(parentName))?.classDeclaration;
          subs = parent != null && parentName != null
              ? _genericSubstitution(parentName, parent, rawToBounds: true)
              : const <String, String>{};
          if (parent != null) {
            if (sc.name != null) {
              final target = parent.constructors
                  .where((c) => c.name == sc.name && !c.factory)
                  .firstOrNull;
              if (target != null) {
                parentParams = _ctorParameters(parent, target);
              }
            } else if (parent.constructors.isEmpty) {
              parentParams = _fieldsOf(parent)
                  .where(
                      (f) => !f.isStatic && !f.isExternal && f.lazyBody == null)
                  .map((f) => Parameter(f.name, f.type, false, f.span,
                      defaultValue: f.initializer,
                      kind: f.requiredField && f.initializer == null
                          ? ParameterKind.requiredNamed
                          : ParameterKind.optionalNamed))
                  .toList();
            } else {
              final target = parent.constructors
                  .where((c) => c.name == null && !c.factory)
                  .firstOrNull;
              if (target != null) {
                parentParams = _ctorParameters(parent, target);
              }
            }
          }
        }
        var pos = 0;
        for (final arg in sc.arguments) {
          String? expectedType;
          if (parentParams != null) {
            Parameter? param;
            if (arg.name != null) {
              param = parentParams.where((p) => p.name == arg.name).firstOrNull;
            } else {
              final positional = sc.isRedirect
                  ? parentParams
                  : parentParams
                      .where((p) => !constructor.parameters.any((cp) =>
                          cp.initializing == 'super' && cp.name == p.name))
                      .toList();
              if (pos < positional.length) param = positional[pos];
              pos++;
            }
            if (param != null) {
              expectedType = _substitute(param.type, subs);
            }
          }
          final savedExpected = _expected;
          _expected = expectedType;
          final String actual;
          try {
            actual = expression(arg.value);
          } finally {
            _expected = savedExpected;
          }
          if (expectedType != null &&
              !_acceptExpected(arg.value, actual, expectedType)) {
            error(
                'E300',
                '${sc.isRedirect ? 'Redirecting' : 'Super'} argument type $actual is incompatible with $expectedType',
                arg.value);
          }
        }
      }
      if (constructor.expressionBody case final value?) {
        final returned = expression(value);
        if (!compatible(returned, type.name) && !constructor.factory) {
          final target = _redirectName(value);
          if (target == null ||
              !type.constructors.any((item) => item.name == target)) {
            fail('A redirecting constructor must target a constructor', value);
          }
        }
      } else if (constructor.body != null) {
        final savedInCtor = _inConstructor;
        _inConstructor = true;
        try {
          statements(constructor.body!);
        } finally {
          _inConstructor = savedInCtor;
        }
      }
    }
    _thisType = savedThis;
    _scope = saved;
    _typeNames
      ..clear()
      ..addAll(savedTypes);
    _typeBounds
      ..clear()
      ..addAll(savedBounds);
  }

  void _checkSuperCallArgs(ConstructorDeclaration constructor,
      SuperConstructorCall sc, List<Parameter> parentParams) {
    final superFormals = constructor.parameters
        .where((p) => p.initializing == 'super')
        .map((p) => p.name)
        .toSet();
    final namedSupplied =
        sc.arguments.where((a) => a.name != null).map((a) => a.name!).toSet();
    final positionalCount = sc.arguments.where((a) => a.name == null).length;
    var posUsed = 0;
    for (final param in parentParams) {
      if (superFormals.contains(param.name)) continue;
      if (namedSupplied.contains(param.name)) continue;
      if (posUsed < positionalCount) {
        posUsed++;
        continue;
      }
      if (param.defaultValue == null &&
          param.kind != ParameterKind.optionalPositional) {
        error('E704', 'Superclass parameter ${param.name} is not initialized',
            sc);
      }
    }
  }

  void _checkEnumCases(ClassDeclaration type) {
    final instanceFields =
        type.fields.where((f) => !f.isStatic && f.lazyBody == null).toList();
    for (final item in type.cases) {
      if (item.arguments.isEmpty &&
          item.constructorName == null &&
          instanceFields.isEmpty &&
          type.constructors.isEmpty) {
        continue;
      }
      List<Parameter> targetParams;
      if (type.constructors.isEmpty) {
        targetParams = instanceFields
            .map((f) => Parameter(f.name, f.type, false, f.span,
                defaultValue: f.initializer,
                kind: f.requiredField && f.initializer == null
                    ? ParameterKind.requiredNamed
                    : ParameterKind.optionalNamed))
            .toList();
      } else {
        final ctor = type.constructors
            .where((c) => c.name == item.constructorName && !c.factory)
            .firstOrNull;
        if (ctor == null) {
          error(
              'E700',
              'Enum ${type.name} has no constructor ${item.constructorName ?? '(unnamed)'}',
              item);
        }
        targetParams = _ctorParameters(type, ctor);
      }
      final subs = <String, String>{};
      for (var i = 0;
          i < type.typeParameters.length && i < item.typeArguments.length;
          i++) {
        subs[type.typeParameters[i].name] = item.typeArguments[i];
      }
      var pos = 0;
      final namedSupplied = <String>{};
      for (final arg in item.arguments) {
        Parameter? param;
        if (arg.name != null) {
          namedSupplied.add(arg.name!);
          param = targetParams.where((p) => p.name == arg.name).firstOrNull;
        } else {
          if (pos < targetParams.length) param = targetParams[pos];
          pos++;
        }
        final expectedType =
            param == null ? null : _substitute(param.type, subs);
        final savedExpected = _expected;
        _expected = expectedType;
        final String actual;
        try {
          actual = expression(arg.value);
        } finally {
          _expected = savedExpected;
        }
        if (expectedType != null &&
            !_acceptExpected(arg.value, actual, expectedType)) {
          error(
              'E300',
              'Enum case ${item.name} argument type $actual is incompatible with $expectedType',
              arg.value);
        }
      }
      var posRemaining = pos;
      for (final param in targetParams) {
        if (namedSupplied.contains(param.name)) continue;
        if (posRemaining > 0) {
          posRemaining--;
          continue;
        }
        if (param.defaultValue == null &&
            param.kind != ParameterKind.optionalPositional) {
          error(
              'E704',
              'Enum case ${item.name} is missing required argument ${param.name}',
              item);
        }
      }
    }
  }

  void analyzeProperty(ClassDeclaration type, PropertyDeclaration property) {
    if (property.isExternal) {
      final savedTypes = {..._typeNames};
      final savedBounds = {..._typeBounds};
      _typeNames.addAll(type.typeParameters.map((p) => p.name));
      for (final p in type.typeParameters) {
        _typeBounds.remove(p.name);
        if (p.bound != null) _typeBounds[p.name] = p.bound!;
      }
      try {
        validateType(property.type, property, allowVoid: false);
        if (property.annotations.isNotEmpty) {
          _checkMetadata(property.annotations, owner: property);
        }
      } finally {
        _typeNames
          ..clear()
          ..addAll(savedTypes);
        _typeBounds
          ..clear()
          ..addAll(savedBounds);
      }
      return;
    }
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    _typeNames.addAll(type.typeParameters.map((p) => p.name));
    for (final p in type.typeParameters) {
      _typeBounds.remove(p.name);
      if (p.bound != null) _typeBounds[p.name] = p.bound!;
    }
    final saved = _scope;
    final savedThis = _thisType;
    final savedFunction = _function;
    final savedReturn = _returnType;
    _function = FunctionDeclaration(property.name, const [], property.type,
        property.getterBody, property.getter, property.span);
    _returnType = property.type;
    _scope = _Scope(_global);
    _thisType = type.name;
    _installFields(type);
    if (property.getter case final getter?) {
      final savedExpected = _expected;
      _expected = property.type;
      final String returned;
      try {
        returned = expression(getter);
      } finally {
        _expected = savedExpected;
      }
      if (!compatible(returned, property.type)) {
        fail('Getter type $returned is incompatible with ${property.type}',
            getter);
      }
    } else if (property.getterBody case final body?) {
      statements(body);
      if (!returns(body)) {
        fail('A getter must explicitly return on every path', property);
      }
    }
    if (property.setterBody case final body?) {
      _returnType = 'void';
      final nested = _scope;
      _scope = _Scope(nested);
      final param = property.setter ?? 'value';
      _scope.symbols[param] = Symbol(param, param, property.type);
      statements(body);
      _scope = nested;
    }
    _thisType = savedThis;
    _scope = saved;
    _function = savedFunction;
    _returnType = savedReturn;
    _typeNames
      ..clear()
      ..addAll(savedTypes);
    _typeBounds
      ..clear()
      ..addAll(savedBounds);
  }

  void analyzeStaticField(FieldDeclaration field) {
    final value = field.initializer;
    if (value == null) fail('A static field needs an initializer', field);
    final String type;
    if (field.isConst) {
      _rejectConstantConversion(value);
      final constant = _constants.evaluate(value);
      type = switch (constant) {
        ConstInt() => 'int',
        ConstDouble() => 'double',
        ConstBool() => 'bool',
        ConstString() => 'String',
        _ => 'Object',
      };
    } else {
      final savedExpected = _expected;
      _expected = field.type == '<infer>' ? null : field.type;
      try {
        type = expression(value);
      } finally {
        _expected = savedExpected;
      }
    }
    final declared = field.type == '<infer>' ? type : field.type;
    if (field.type != '<infer>') {
      validateType(field.type, field, allowVoid: false);
    }
    if (!compatible(type, declared)) {
      fail('Cannot initialize $declared with $type', value);
    }
    model.declarations[field] = Symbol(field.name, field.name, declared);
  }

  void analyzeInstanceField(ClassDeclaration owner, FieldDeclaration field) {
    final value = field.initializer;
    if (value == null || model.types.containsKey(value)) return;
    final savedTypes = {..._typeNames};
    final savedBounds = {..._typeBounds};
    final savedExpected = _expected;
    final savedScope = _scope;
    final home = model.libraryOf[owner] ?? library;
    for (final parameter in owner.typeParameters) {
      _typeBounds.remove(parameter.name);
      if (parameter.bound != null) {
        _typeBounds[parameter.name] = parameter.bound!;
      }
    }
    _typeNames.addAll(owner.typeParameters.map((item) => item.name));
    _scope = _Scope(
        home.isEmpty || home == _activeLibrary ? _global : _libraryScope(home));
    try {
      final declared =
          field.type == '<infer>' ? null : _resolveType(field.type);
      _expected = declared;
      final actual = expression(value);
      if (declared != null && !compatible(actual, declared)) {
        fail('Cannot initialize $declared with $actual', value);
      }
    } finally {
      _expected = savedExpected;
      _scope = savedScope;
      _typeNames
        ..clear()
        ..addAll(savedTypes);
      _typeBounds
        ..clear()
        ..addAll(savedBounds);
    }
  }

  void _installFields(ClassDeclaration type, {bool assignable = false}) {
    for (final field in _fieldsOf(type)) {
      if (field.isStatic) continue;
      final dart = field.visibility == 'private' && !field.name.startsWith('_')
          ? '_${field.name}'
          : field.name;
      final symbol = Symbol(field.name, dart, _resolveType(field.type),
          mutable: assignable || field.mutable, field: true);
      if (assignable) {
        _scope.symbols[field.name] = symbol;
      } else {
        model.declarations[field] ??= symbol;
        _scope.symbols[field.name] = model.declarations[field]!;
        _fieldSymbols.add(model.declarations[field]!);
      }
    }
    if (type.kind == 'enum') {
      _scope.symbols.putIfAbsent(
          'name', () => Symbol('name', 'name', 'String', field: true));
      _scope.symbols.putIfAbsent(
          'index', () => Symbol('index', 'index', 'int', field: true));
    }
  }

  List<Parameter> _ctorParameters(
      ClassDeclaration type, ConstructorDeclaration constructor) {
    final result = <Parameter>[];
    for (final parameter in constructor.parameters) {
      if (parameter.initializing.isEmpty) {
        result.add(parameter);
        continue;
      }
      if (parameter.initializing == 'this' &&
          !type.fields.any((f) => f.name == parameter.name)) {
        error(
            'E704',
            'this.${parameter.name} must initialize a field declared by ${type.name}',
            parameter);
      }
      if (parameter.initializing == 'super' &&
          (type.superclass == null ||
              type.fields.any((f) => f.name == parameter.name))) {
        error(
            'E200',
            'super.${parameter.name} must refer to a superclass field',
            parameter);
      }
      result.add(Parameter(
          parameter.name,
          _fieldType(type, parameter.name, parameter.span),
          parameter.mutable,
          parameter.span,
          initializing: parameter.initializing,
          kind: parameter.kind,
          defaultValue: parameter.defaultValue,
          variadic: parameter.variadic));
    }
    return result;
  }

  String _fieldType(ClassDeclaration type, String name, SourceSpan span) {
    final found = _fieldsOf(type).where((field) => field.name == name);
    if (found.isEmpty) {
      throw CompilerException(
          'E200', 'No field $name for an initializing formal', span);
    }
    return _resolveType(found.first.type);
  }

  bool _bodyAssigns(List<Statement>? body, String name) {
    if (body == null) return false;
    for (final statement in body) {
      if (statement is Binding &&
          statement.name == name &&
          statement.operator == '=') {
        return true;
      }
      if (statement is MemberAssignment &&
          statement.object is ThisExpression &&
          statement.name == name) {
        return true;
      }
      if (statement is IfStatement &&
          _bodyAssigns(statement.thenBody, name) &&
          _bodyAssigns(statement.elseBody, name)) {
        return true;
      }
    }
    return false;
  }

  String? _redirectName(Expression node) {
    if (node is Identifier) return node.name;
    if (node is CallExpression && node.callee is Identifier) {
      return (node.callee as Identifier).name;
    }
    return null;
  }

  List<Statement> _flattenTopLevel(List<Statement> statements) {
    final result = <Statement>[];
    for (final statement in statements) {
      if (statement is WhenStatement) {
        final selected = _constBool(statement.condition);
        if (selected == null) {
          error('E902', 'A when condition is not a constant boolean',
              statement.condition);
        }
        if (!selected) {
          model.skipped.add(statement);
          continue;
        }
        result.addAll(_flattenTopLevel(statement.body));
      } else {
        result.add(statement);
      }
    }
    return result;
  }

  bool? _constBool(Expression node) {
    if (node is Literal && node.value is bool) return node.value as bool;
    if (node is Identifier && node.name == 'test') return testing;
    final flag = _libraryFlag(node);
    if (flag != null) return flag;
    if (node is UnaryExpression &&
        (node.operator == 'not' || node.operator == '!')) {
      final inner = _constBool(node.operand);
      if (inner != null) return !inner;
    }
    if (node is BinaryExpression &&
        (node.operator == 'and' || node.operator == 'or')) {
      final left = _constBool(node.left);
      final right = _constBool(node.right);
      if (left == null || right == null) return null;
      return node.operator == 'and' ? left && right : left || right;
    }
    if (node is BinaryExpression &&
        (node.operator == '==' || node.operator == '!=')) {
      final left = _constText(node.left);
      final right = _constText(node.right);
      if (left == null || right == null) return null;
      final same = left == right;
      return node.operator == '==' ? same : !same;
    }
    return null;
  }

  String? _constText(Expression node) {
    if (node is Literal && node.value is String) return node.value as String;
    if (node is Identifier && node.name == 'platform') return targetPlatform;
    return null;
  }

  bool? _libraryFlag(Expression node) {
    final path = _memberPath(node);
    if (path == null || !path.startsWith('dart.library.')) return null;
    const enabled = {
      'dart.library.core',
      'dart.library.async',
      'dart.library.collection',
      'dart.library.convert',
      'dart.library.typed_data',
    };
    if (path == 'dart.library.io') return targetPlatform != 'web';
    if (path == 'dart.library.html' || path == 'dart.library.js_interop') {
      return targetPlatform == 'web';
    }
    if (path == 'dart.library.ui') {
      return flutter || targetPlatform == 'flutter';
    }
    return enabled.contains(path);
  }

  String? _memberPath(Expression node) {
    if (node is Identifier) return node.name;
    if (node is MemberAccess && !node.nullAware) {
      final parent = _memberPath(node.object);
      if (parent == null) return null;
      return '$parent.${node.name}';
    }
    return null;
  }

  void registerImport(ImportDeclaration node) {
    if (node.condition != null) {
      final selected = _constBool(node.condition!);
      if (selected == null) {
        error('E902', 'A when condition is not a constant boolean',
            node.condition!);
      }
      if (!selected) {
        model.skipped.add(node);
        return;
      }
    }
    model.imports.add(node);
    if (node.uri.startsWith('quds:')) {
      _bindQuds(node);
      return;
    }
    if (_isLocalDart(node)) {
      final surface = _localDartSurface(node);
      if (surface == null) fail('Unknown import: ${node.uri}', node);
      _bindSurface(node, surface);
      return;
    }
    if (node.uri == 'dart:ffi') _ffi = true;
    if (node.uri == 'dart:js_interop') _jsInterop = true;
    if (node.uri.startsWith('dart:')) {
      _bindDart(node);
      return;
    }
    if (node.uri.startsWith('package:') && node.uri.endsWith('.dart')) {
      final quds = resolveLibraryPath(_file, node.uri,
          packageConfigFrom: _packageConfigFrom);
      if (quds != null && File(quds).existsSync()) {
        _bindPackage(node);
        return;
      }
      _bindExternalDartPackage(node, node.uri);
      return;
    }
    if (node.uri.startsWith('package:') || node.uri.startsWith('generated:')) {
      _bindPackage(node);
      return;
    }
    if (!libraryTarget(node.uri).endsWith('.quds')) {
      fail('Unknown import: ${node.uri}', node);
    }
    if (_file == '<input>') return;
    final path = _resolveLibrary(_file, node.uri);
    if (path == _file) return;
    final imported = _libraries[path];
    if (imported == null) fail('Unknown import: ${node.uri}', node);
    _checkInternalLibraryAccess(_file, path, node);
    model.importSynthetics[node] = _librarySynthetics(path);
    final filtered = _filteredImport(node, imported, path);
    if (filtered.empty) return;
    if (node.export) {
      _importLibrary(imported, path,
          filter: filtered.filter ?? node, bind: false);
      return;
    }
    _importLibrary(imported, path,
        filter: filtered.filter, qualify: node.prefix);
  }

  void _bindExternalDartPackage(ImportDeclaration node, String dartUri) {
    final library =
        packageDartFile(_file, dartUri, packageConfigFrom: _packageConfigFrom);
    var resolvedClosed = false;
    if (library != null) {
      try {
        final surface = readDartFile(library, from: _file);
        if (surface != null) {
          _bindSurface(node, surface);
          resolvedClosed = !surface.hasUnresolvedExports;
        }
      } catch (_) {
        resolvedClosed = false;
      }
    }
    if (!resolvedClosed) {
      _externalDart = true;
      warn(
        'W301',
        'Foreign Dart package $dartUri has unresolved metadata; unknown symbols fall back to dynamic',
        node,
      );
      if (node.prefix != null) {
        final space = _space(node.prefix!, node);
        final current = _global.symbols[node.prefix!]!;
        if (!current.external) {
          _global.symbols[node.prefix!] = Symbol(
              current.name, current.dartName, current.type,
              namespace: space, external: true);
        }
      }
    }
  }

  void _bindQuds(ImportDeclaration node) {
    final libraryName = sdkLibraryName(node.uri);
    final prelude = node.uri == 'quds:core';
    final imported = libraryName == null ? null : _libraries[node.uri];
    if (libraryName == null || (imported == null && !prelude)) {
      fail('Unknown import: ${node.uri}', node);
    }
    if (imported != null) {
      model.importSynthetics[node] = _librarySynthetics(node.uri);
    }
    var dartNames = imported == null ? <String>{} : _sdkDartNames(imported);
    var aliasNames = imported == null ? <String>{} : _sdkAliasNames(imported);
    final section = sdkImport(node.uri)?.section;
    if (section != null) {
      if (imported == null) fail('Unknown import: ${node.uri}', node);
      final selected = _namesInSection(imported, section);
      if (selected == null) fail('Unknown import: ${node.uri}', node);
      dartNames = selected.$1;
      aliasNames = selected.$2;
    }
    if (node.show.isNotEmpty) {
      for (final name in node.show) {
        final inPrelude = prelude && _preludeNames.contains(name);
        if (!inPrelude &&
            !dartNames.contains(name) &&
            !aliasNames.contains(name)) {
          error('E200', 'Name $name is not defined', node);
        }
      }
    }
    if (prelude) _bindPrelude(node, allowOther: imported != null);
    if (imported == null) return;
    model.resolvedImports[node] = sdkDartFileName(libraryName);
    var filter = _sdkFilter(node, {...dartNames, ...aliasNames});
    if (section != null) {
      final visible = <String>[
        ...dartNames,
        for (final name in aliasNames)
          if (!dartNames.contains(name)) name,
      ];
      final shown = node.show.isNotEmpty
          ? [
              for (final name in node.show)
                if (visible.contains(name)) name,
            ]
          : [
              for (final name in visible)
                if (!node.hide.contains(name)) name,
            ];
      model.sdkDartNames[node.uri] = shown.toSet();
      if (shown.isEmpty) return;
      filter = ImportDeclaration(node.uri, node.prefix, node.span,
          export: node.export, show: shown);
    } else {
      model.sdkDartNames[node.uri] = dartNames;
    }
    if (node.show.isNotEmpty &&
        !node.show.any(
            (name) => dartNames.contains(name) || aliasNames.contains(name))) {
      return;
    }
    final previous = _suppressSdkUse;
    _suppressSdkUse = true;
    if (node.prefix != null) {
      for (final name in dartNames) {
        _importedTypes[name] = '${node.prefix}.$name';
      }
    }
    try {
      if (node.export) {
        _importLibrary(imported, node.uri,
            filter: filter, bind: false, check: false);
        return;
      }
      _importLibrary(imported, node.uri,
          filter: filter, qualify: node.prefix, check: false);
    } finally {
      if (node.prefix != null) {
        for (final name in dartNames) {
          _importedTypes.remove(name);
        }
      }
      _suppressSdkUse = previous;
    }
  }

  /// Public names whose section is [section] or a section under it.
  ///
  /// Null when the library has no such header. A parent section includes
  /// `section::child` because that child is part of the parent.
  (Set<String>, Set<String>)? _namesInSection(Program program, String section) {
    var current = '';
    var exists = false;
    final dartNames = <String>{};
    final aliases = <String>{};
    for (final statement in program.statements) {
      if (statement is SectionDeclaration) {
        current = statement.path;
        if (current == section || current.startsWith('$section::')) {
          exists = true;
        }
        continue;
      }
      if (current != section && !current.startsWith('$section::')) continue;
      switch (statement) {
        case ClassDeclaration() when !statement.name.startsWith('_'):
          dartNames.add(statement.name);
        case FunctionDeclaration()
            when statement.name != 'main' && !statement.name.startsWith('_'):
          dartNames.add(statement.name);
        case ExtensionDeclaration()
            when statement.name != null && !statement.name!.startsWith('_'):
          dartNames.add(statement.name!);
        case UnitDeclaration() when !statement.name.startsWith('_'):
          dartNames.add(statement.name);
        case BijectionDeclaration() when !statement.name.startsWith('_'):
          dartNames.add(statement.name);
        case FlagsDeclaration() when !statement.name.startsWith('_'):
          dartNames.add(statement.name);
        case LiteralUnionDeclaration() when !statement.name.startsWith('_'):
          dartNames.add(statement.name);
        case AliasDeclaration() when !statement.name.startsWith('_'):
          aliases.add(statement.name);
        case ImportDeclaration() when statement.export:
          dartNames.addAll(_exportedDartNames(statement));
        default:
          break;
      }
    }
    if (!exists) return null;
    return (dartNames, aliases);
  }

  Set<String> _sdkDartNames(Program program) {
    final names = <String>{};
    for (final statement in program.statements) {
      switch (statement) {
        case ClassDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case FunctionDeclaration()
            when statement.name != 'main' && !statement.name.startsWith('_'):
          names.add(statement.name);
        case ExtensionDeclaration()
            when statement.name != null && !statement.name!.startsWith('_'):
          names.add(statement.name!);
        case UnitDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case BijectionDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case FlagsDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case LiteralUnionDeclaration() when !statement.name.startsWith('_'):
          names.add(statement.name);
        case ImportDeclaration() when statement.export:
          names.addAll(_exportedDartNames(statement));
        default:
          break;
      }
    }
    return names;
  }

  /// Public names of a `dart:` library re-exported by [node], or empty when
  /// [node] exports something else.
  Set<String> _exportedDartNames(ImportDeclaration node) {
    if (!node.uri.startsWith('dart:')) return const {};
    final surface = readDartLibrary(node.uri);
    if (surface == null) fail('Unknown import: ${node.uri}', node);
    return {
      for (final name in surface.names.keys)
        if (_keeps(name, node)) name,
    };
  }

  /// Binds names from `export dart:...` into the library that imported the
  /// exporter. A name already in scope, such as prelude `min`, stays as it is.
  void _importDartExport(ImportDeclaration statement,
      {required String home, ImportDeclaration? filter, String? qualify}) {
    final rawSurface = readDartLibrary(statement.uri);
    if (rawSurface == null) fail('Unknown import: ${statement.uri}', statement);
    final surface = _nativeSurface(statement.uri, rawSurface);
    model.dartShapes.addAll(surface.types);
    final target =
        qualify == null ? _global.symbols : _space(qualify, statement);
    for (final entry in surface.names.entries) {
      if (!_keeps(entry.key, statement) || !_keeps(entry.key, filter)) continue;
      if (target.containsKey(entry.key) ||
          (qualify == null && _core.symbols.containsKey(entry.key))) {
        if (qualify != null) {
          error('E204', 'Two imports define ${entry.key}', statement);
        }
        continue;
      }
      final shape = surface.types[entry.key];
      if (shape != null) model.dartShapes[entry.key] = shape;
      _bindNativeAlias(entry.key, entry.value, qualify);
      target[entry.key] = symbolForDart(entry.value, shape, home);
    }
  }

  Set<String> _sdkAliasNames(Program program) => {
        for (final statement in program.statements)
          if (statement is AliasDeclaration && !statement.name.startsWith('_'))
            statement.name,
      };

  ImportDeclaration? _sdkFilter(ImportDeclaration node, Set<String> names) {
    if (node.show.isNotEmpty) {
      final shown = [
        for (final name in node.show)
          if (names.contains(name)) name,
      ];
      if (shown.isEmpty) return node;
      return ImportDeclaration(node.uri, node.prefix, node.span, show: shown);
    }
    if (node.hide.isNotEmpty) return node;
    return null;
  }

  void _bindPrelude(ImportDeclaration node, {bool allowOther = false}) {
    if (node.show.isNotEmpty) {
      for (final name in node.show) {
        if (_preludeNames.contains(name)) continue;
        if (allowOther) continue;
        error('E200', 'Name $name is not defined', node);
      }
    }
    final selected = node.show.isNotEmpty
        ? node.show.toSet()
        : _preludeNames.where((name) => !node.hide.contains(name)).toSet();
    if (node.prefix == null) {
      for (final name in _preludeNames) {
        if (selected.contains(name)) continue;
        _global.symbols.remove(name);
        model.hiddenTypes.add(name);
      }
      return;
    }
    final space = _space(node.prefix!, node);
    for (final name in _preludeNames) {
      final symbol = _global.symbols.remove(name);
      if (!selected.contains(name)) {
        model.hiddenTypes.add(name);
        continue;
      }
      if (symbol != null) space[name] = symbol;
    }
  }

  void registerUnit(UnitDeclaration node) {
    if (node.underlyingType != 'double' && node.underlyingType != 'int') {
      error(
        'E300',
        'unit ${node.name} may only wrap int or double, got ${node.underlyingType}',
        node,
      );
    }
    if (node.scales.isEmpty) {
      error('E300', 'unit ${node.name} must declare at least one scale', node);
    }
    final isInt = node.underlyingType == 'int';
    final factors = <String, num>{};
    String? baseScaleName;
    for (final scale in node.scales) {
      if (factors.containsKey(scale.name)) {
        error(
          'E300',
          'Duplicate scale "${scale.name}" in unit ${node.name}',
          scale.factorExpr,
        );
      }
      final raw = _evalUnitFactor(scale.factorExpr, factors, isInt, node.name);
      if (!raw.isFinite || raw <= 0) {
        error(
          'E300',
          'Unit scale "${scale.name}" factor must be positive and finite',
          scale.factorExpr,
        );
      }
      final num factor;
      if (isInt) {
        if (raw is! int) {
          error(
            'E300',
            'Unit ${node.name} wraps int; scale "${scale.name}" factor must be an integer',
            scale.factorExpr,
          );
        }
        factor = raw;
        if (factor == 1) baseScaleName ??= scale.name;
      } else {
        factor = raw.toDouble();
        if (factor == 1.0) baseScaleName ??= scale.name;
      }
      factors[scale.name] = factor;
    }
    if (baseScaleName == null) {
      error(
        'E300',
        'Unit ${node.name} must declare a base scale with factor 1',
        node,
      );
    }
    final info = UnitInfo(
      declaration: node,
      name: node.name,
      underlyingType: node.underlyingType,
      baseScaleName: baseScaleName,
      factors: factors,
      formulaLeft: node.formulaLeft,
      formulaOp: node.formulaOp,
      formulaRight: node.formulaRight,
    );
    model.units[node.name] = info;
    final sym = Symbol(node.name, node.name, node.name,
        documentation: node.documentation);
    _global.symbols[node.name] = sym;
    model.declarations[node] = sym;

    if (node.formulaLeft != null &&
        node.formulaOp != null &&
        node.formulaRight != null) {
      final leftName = node.formulaLeft!;
      final op = node.formulaOp!;
      final rightName = node.formulaRight!;
      final leftValid =
          leftName == 'Duration' || model.units.containsKey(leftName);
      final rightValid =
          rightName == 'Duration' || model.units.containsKey(rightName);
      if (!leftValid) {
        error(
          'E300',
          'Unknown unit "$leftName" in compound unit ${node.name} = $leftName $op $rightName',
          node,
        );
      }
      if (!rightValid) {
        error(
          'E300',
          'Unknown unit "$rightName" in compound unit ${node.name} = $leftName $op $rightName',
          node,
        );
      }
      if (op == '/' && leftName == rightName) {
        error(
          'E300',
          '$leftName / $rightName is already a dimensionless ratio (double)',
          node,
        );
      }
      if (isInt) {
        if (op == '/') {
          error(
            'E300',
            'Division compound unit ${node.name} = $leftName / $rightName must wrap double',
            node,
          );
        }
        final leftIsInt =
            leftName != 'Duration' && (model.units[leftName]?.isInt ?? false);
        final rightIsInt =
            rightName != 'Duration' && (model.units[rightName]?.isInt ?? false);
        if (!leftIsInt || !rightIsInt) {
          error(
            'E300',
            'Compound unit ${node.name} wraps int and requires int-backed operand units',
            node,
          );
        }
      }

      void addRule(String l, String o, String r, String result) {
        final existing = model.compoundUnitRules[(l, o, r)];
        if (existing != null && existing != result) {
          error(
            'E300',
            'Compound unit rule $l $o $r is already defined as $existing (conflicts with ${node.name})',
            node,
          );
        }
        model.compoundUnitRules[(l, o, r)] = result;
      }

      if (op == '/') {
        addRule(leftName, '/', rightName, node.name);
        addRule(node.name, '*', rightName, leftName);
        addRule(rightName, '*', node.name, leftName);
        addRule(leftName, '/', node.name, rightName);
      } else {
        addRule(leftName, '*', rightName, node.name);
        if (leftName != rightName) {
          addRule(rightName, '*', leftName, node.name);
        }
        final divOp = isInt ? '~/' : '/';
        addRule(node.name, divOp, leftName, rightName);
        if (leftName != rightName) {
          addRule(node.name, divOp, rightName, leftName);
        }
      }
    }
  }

  num _evalUnitFactor(
      Expression expr, Map<String, num> env, bool isInt, String unitName) {
    switch (expr) {
      case Literal(:final value):
        if (value is int) return value;
        if (value is double) {
          if (isInt) {
            error(
              'E300',
              'Unit $unitName wraps int; floating-point factor $value is not allowed',
              expr,
            );
          }
          return value;
        }
        error('E300', 'Unit scale factor must be a numeric constant', expr);
      case Identifier(:final name):
        final found = env[name];
        if (found == null) {
          error(
            'E300',
            'Unknown unit scale "$name" in factor expression (must be declared earlier in unit $unitName)',
            expr,
          );
        }
        return found;
      case UnaryExpression(:final operator, :final operand):
        final v = _evalUnitFactor(operand, env, isInt, unitName);
        if (operator == '+') return v;
        if (operator == '-') return -v;
        error('E300', 'Unsupported operator $operator in unit factor', expr);
      case BinaryExpression(:final left, :final operator, :final right):
        final l = _evalUnitFactor(left, env, isInt, unitName);
        final r = _evalUnitFactor(right, env, isInt, unitName);
        if (operator == '*') {
          return (isInt && l is int && r is int)
              ? l * r
              : l.toDouble() * r.toDouble();
        }
        if (operator == '/') {
          if (r == 0) error('E300', 'Division by zero in unit factor', expr);
          if (isInt) {
            error(
              'E300',
              'Use integer ~/ division or integer factors in unit $unitName wrapping int',
              expr,
            );
          }
          return l.toDouble() / r.toDouble();
        }
        if (operator == '~/') {
          if (r == 0) error('E300', 'Division by zero in unit factor', expr);
          return l ~/ r;
        }
        if (operator == '+') {
          return (isInt && l is int && r is int)
              ? l + r
              : l.toDouble() + r.toDouble();
        }
        if (operator == '-') {
          return (isInt && l is int && r is int)
              ? l - r
              : l.toDouble() - r.toDouble();
        }
        error('E300', 'Unsupported operator $operator in unit factor', expr);
      default:
        error(
          'E300',
          'Unit scale factor must be a compile-time numeric expression',
          expr,
        );
    }
  }

  static String _capitalizeIdent(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  void registerBijection(BijectionDeclaration node) {
    if (node.entries.isEmpty) {
      error('E300', 'bijection ${node.name} must declare at least one entry',
          node);
    }
    if (node.leftName != null &&
        node.rightName != null &&
        node.leftName == node.rightName) {
      error(
        'E300',
        'Bijection ${node.name} side names must be distinct (got "${node.leftName}" on both sides)',
        node,
      );
    }
    String? leftType = node.leftTypeHint;
    String? rightType = node.rightTypeHint;
    if (leftType != null) validateType(leftType, node, allowVoid: false);
    if (rightType != null) validateType(rightType, node, allowVoid: false);

    final seenLeft = <Object>{};
    final seenRight = <Object>{};
    final resolvedEntries = <(Object, Object)>[];
    for (final entry in node.entries) {
      final (lVal, lType) = _evalBijectionConst(entry.left, node.name);
      final (rVal, rType) = _evalBijectionConst(entry.right, node.name);
      if (leftType == null) {
        leftType = lType;
      } else if (leftType != lType) {
        if ((leftType == 'int' && lType == 'double') ||
            (leftType == 'double' && lType == 'int')) {
          leftType = 'num';
        } else {
          error(
            'E300',
            'Bijection ${node.name} left value has type $lType, expected $leftType',
            entry.left,
          );
        }
      }
      if (rightType == null) {
        rightType = rType;
      } else if (rightType != rType) {
        if ((rightType == 'int' && rType == 'double') ||
            (rightType == 'double' && rType == 'int')) {
          rightType = 'num';
        } else {
          error(
            'E300',
            'Bijection ${node.name} right value has type $rType, expected $rightType',
            entry.right,
          );
        }
      }
      if (!seenLeft.add(lVal)) {
        error(
          'E300',
          'Duplicate left value "$lVal" in bijection ${node.name} (bijection must be 1-to-1)',
          entry.left,
        );
      }
      if (!seenRight.add(rVal)) {
        error(
          'E300',
          'Duplicate right value "$rVal" in bijection ${node.name} (bijection must be 1-to-1)',
          entry.right,
        );
      }
      resolvedEntries.add((lVal, rVal));
    }
    final info = BijectionInfo(
      declaration: node,
      name: node.name,
      leftType: leftType!,
      rightType: rightType!,
      leftName: node.leftName,
      rightName: node.rightName,
      toRightAccessor: node.rightName == null
          ? null
          : 'to${_capitalizeIdent(node.rightName!)}',
      toLeftAccessor: node.leftName == null
          ? null
          : 'to${_capitalizeIdent(node.leftName!)}',
      entries: resolvedEntries,
    );
    model.bijections[node.name] = info;
    final sym = Symbol(node.name, node.name, node.name,
        documentation: node.documentation);
    _global.symbols[node.name] = sym;
    model.declarations[node] = sym;
  }

  (Object, String) _evalBijectionConst(Expression expr, String bijName) {
    switch (expr) {
      case Literal(:final value):
        if (value is int) return (value, 'int');
        if (value is double) return (value, 'double');
        if (value is String) return (value, 'String');
        if (value is bool) return (value, 'bool');
        error(
          'E300',
          'Bijection $bijName entries must be non-null constant literals (int, double, String, bool)',
          expr,
        );
      case UnaryExpression(:final operator, :final operand):
        final (v, t) = _evalBijectionConst(operand, bijName);
        if (operator == '-' && v is int) return (-v, 'int');
        if (operator == '-' && v is double) return (-v, 'double');
        if (operator == '+' && v is num) return (v, t);
        error(
          'E300',
          'Unsupported unary operator $operator in bijection $bijName entry',
          expr,
        );
      default:
        error(
          'E300',
          'Bijection $bijName entries must be compile-time constant literals',
          expr,
        );
    }
  }

  static bool _isSingleBit(BigInt v) =>
      v > BigInt.zero && (v & (v - BigInt.one)) == BigInt.zero;

  static int _bitIndex(BigInt singleBit) => singleBit.bitLength - 1;

  void registerFlags(FlagsDeclaration node) {
    if (node.entries.isEmpty) {
      error('E300', 'flags ${node.name} must declare at least one entry', node);
    }
    const reserved = {
      'none',
      'all',
      'bits',
      'names',
      'isEmpty',
      'isNotEmpty',
      'contains',
      'fromNames',
      'toString',
    };
    final members = <String, BigInt>{};
    final baseFlags = <(String, BigInt)>[];
    final usedBits = <int, String>{};

    // First pass: register any explicitly pinned single-bit flags to know which bits are occupied?
    // Wait: entries may reference earlier entries in declaration order (e.g., `admin = read | write`),
    // while bare flags pick the lowest free bit not yet used by earlier entries!
    // To avoid collisions when an explicit bit comes AFTER bare flags (e.g. `read`, then `x = 1 << 0`),
    // we pre-collect explicitly pinned single-bit indices? Even cleaner:
    // Evaluate in declaration order, and if an explicit entry uses a bit already taken by an earlier flag,
    // emit a clear `Duplicate flag bit` E300 error!
    var nextAutoBit = 0;
    for (final entry in node.entries) {
      if (reserved.contains(entry.name)) {
        error(
          'E300',
          'Flag name "${entry.name}" is reserved in flags ${node.name}',
          node,
        );
      }
      if (members.containsKey(entry.name)) {
        error(
          'E300',
          'Duplicate flag "${entry.name}" in flags ${node.name}',
          node,
        );
      }
      if (entry.valueExpr == null) {
        while (usedBits.containsKey(nextAutoBit)) {
          nextAutoBit++;
        }
        final mask = BigInt.one << nextAutoBit;
        usedBits[nextAutoBit] = entry.name;
        members[entry.name] = mask;
        baseFlags.add((entry.name, mask));
        nextAutoBit++;
      } else {
        final (mask, referencesFlag) =
            _evalFlagExpr(entry.valueExpr!, members, node.name);
        if (mask.isNegative) {
          error(
            'E300',
            'Flag "${entry.name}" value must be non-negative in flags ${node.name}',
            entry.valueExpr!,
          );
        }
        members[entry.name] = mask;
        if (!referencesFlag && _isSingleBit(mask)) {
          final bit = _bitIndex(mask);
          final existing = usedBits[bit];
          if (existing != null) {
            error(
              'E300',
              'Duplicate flag bit $bit in flags ${node.name} (already used by "$existing")',
              entry.valueExpr!,
            );
          }
          usedBits[bit] = entry.name;
          baseFlags.add((entry.name, mask));
        }
      }
    }
    var allMask = BigInt.zero;
    for (final (_, mask) in baseFlags) {
      allMask |= mask;
    }
    for (final mask in members.values) {
      allMask |= mask;
    }
    final usesBigInt = allMask.bitLength > 31;
    final fullMembers = <String, BigInt>{
      'none': BigInt.zero,
      ...members,
      'all': allMask,
    };
    final info = FlagsInfo(
      declaration: node,
      name: node.name,
      usesBigInt: usesBigInt,
      baseFlags: baseFlags,
      members: fullMembers,
      allMask: allMask,
    );
    model.flags[node.name] = info;
    final sym = Symbol(node.name, node.name, node.name,
        documentation: node.documentation);
    _global.symbols[node.name] = sym;
    model.declarations[node] = sym;
  }

  (BigInt, bool) _evalFlagExpr(
      Expression expr, Map<String, BigInt> env, String flagsName) {
    switch (expr) {
      case Literal(:final value):
        if (value is int) return (BigInt.from(value), false);
        error('E300',
            'Flag value in $flagsName must be an integer bit expression', expr);
      case Identifier(:final name):
        final found = env[name];
        if (found == null) {
          error(
            'E300',
            'Unknown flag "$name" in flags $flagsName (must be declared earlier)',
            expr,
          );
        }
        return (found, true);
      case BinaryExpression(:final left, :final operator, :final right):
        final (l, lRef) = _evalFlagExpr(left, env, flagsName);
        final (r, rRef) = _evalFlagExpr(right, env, flagsName);
        final ref = lRef || rRef;
        switch (operator) {
          case '<<':
            if (r.isNegative || r > BigInt.from(1024)) {
              error(
                'E300',
                'Bit shift amount $r out of range (0..1024) in flags $flagsName',
                right,
              );
            }
            return (l << r.toInt(), ref);
          case '|':
            return (l | r, ref);
          case '&':
            return (l & r, ref);
          case '^':
            return (l ^ r, ref);
          case '-':
            return (l & ~r, ref);
          default:
            error(
              'E300',
              'Unsupported operator $operator in flags $flagsName expression',
              expr,
            );
        }
      default:
        error(
          'E300',
          'Flag value in $flagsName must be a compile-time bit expression',
          expr,
        );
    }
  }

  void registerLiteralUnion(LiteralUnionDeclaration node) {
    if (_global.symbols.containsKey(node.name) ||
        model.units.containsKey(node.name) ||
        model.bijections.containsKey(node.name) ||
        model.flags.containsKey(node.name) ||
        model.literalUnions.containsKey(node.name)) {
      error('E300', 'Duplicate declaration ${node.name}', node);
    }
    if (node.values.isEmpty) {
      error('E300',
          'Literal union ${node.name} must declare at least one literal', node);
    }
    String? baseType;
    final values = <Object>[];
    final seen = <Object>{};
    for (final expr in node.values) {
      final val = extractConstLiteralValue(expr);
      if (val == null) {
        error(
          'E300',
          'Literal union ${node.name} only supports String or int literals',
          expr,
        );
      }
      final kind = val is String ? 'String' : 'int';
      if (baseType == null) {
        baseType = kind;
      } else if (baseType != kind) {
        error(
          'E300',
          'Literal union ${node.name} cannot mix $baseType and $kind literals',
          expr,
        );
      }
      if (!seen.add(val)) {
        final shown = val is String ? '"$val"' : '$val';
        error(
          'E300',
          'Duplicate literal value $shown in literal union ${node.name}',
          expr,
        );
      }
      values.add(val);
    }
    final info = LiteralUnionInfo(
      declaration: node,
      name: node.name,
      baseType: baseType!,
      values: values,
      valueSet: seen,
    );
    model.literalUnions[node.name] = info;
    final sym = Symbol(node.name, node.name, node.name,
        documentation: node.documentation);
    _global.symbols[node.name] = sym;
    model.declarations[node] = sym;
  }
}
