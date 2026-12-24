part of '../evaluator.dart';

mixin _ClassInstanceEvalMixin on _QudsEvaluatorBase {
  /// Registers extension methods, properties & operator overloads (from `extend Target:` or `augment Target:`).
  void registerExtension(ExtensionDeclaration ext, QudsEnvironment env) {
    final targetKey = _baseTypeName(ext.target);
    final bucket = _extensions.putIfAbsent(targetKey, () => {});
    for (final method in ext.methods) {
      final fn = QudsUserFunction(
        name: method.name,
        parameters: method.parameters,
        body: method.body,
        expressionBody: method.expressionBody,
        isAsync: method.isAsync,
        generator: method.generator,
        returnType: method.returnType ?? '',
        closure: env,
        span: method.span,
        requires: method.requires,
        ensures: method.ensures,
      );
      if (method.conversionKind.isNotEmpty) {
        _customConversions.add(fn);
      } else if (method.isOperator) {
        final opBucket = _extensionOperators.putIfAbsent(targetKey, () => {});
        opBucket.putIfAbsent(method.name, () => []).add((ext.target, fn));
      } else {
        bucket[method.name] = fn;
      }
    }
    if (ext.properties.isNotEmpty) {
      final propBucket = _extensionProperties.putIfAbsent(targetKey, () => {});
      for (final prop in ext.properties) {
        propBucket[prop.name] = (prop, env);
      }
    }
  }

  bool _hasRuntimeDecorators(List<Metadata> notes) {
    for (final note in notes) {
      if (!_isCompileTimeAnnotation(note)) return true;
    }
    return false;
  }

  bool _isDecoratorCallable(Object? value) =>
      (value is QudsUserFunction && value.isDecorator) ||
      (value is QudsNativeFunction && value.isDecorator);

  Future<Object?> _applyCallableDecorators(
    List<(Object?, SourceSpan)> wrappers,
    Object target,
  ) async {
    Object? current = target;
    for (var i = wrappers.length - 1; i >= 0; i--) {
      final (wrapper, span) = wrappers[i];
      if (wrapper is! QudsCallable) {
        throw QudsRuntimeException(
          'Runtime decorator must produce a callable wrapper, got `${qudsTypeName(wrapper)}`.',
          span,
          code: 'R210',
          stackFrames: stackFrames,
        );
      }
      current = await invokeCallable(wrapper, [current], const {}, span);
    }
    return current;
  }

  QudsFieldHook _toFieldHook(Object? raw, SourceSpan span) {
    if (raw is QudsFieldHook) return raw;
    if (raw is QudsCallable) return QudsFieldHook(setter: raw);
    if (raw is Map) {
      final getFn = raw['get'];
      final setFn = raw['set'];
      final onChangeFn = raw['onChange'];
      if ((getFn != null && getFn is! QudsCallable) ||
          (setFn != null && setFn is! QudsCallable) ||
          (onChangeFn != null && onChangeFn is! QudsCallable)) {
        throw QudsRuntimeException(
          'Field decorator descriptor hooks (`get`, `set`, `onChange`) must be callable.',
          span,
          code: 'R210',
          stackFrames: stackFrames,
        );
      }
      return QudsFieldHook(
        getter: getFn as QudsCallable?,
        setter: setFn as QudsCallable?,
        onChange: onChangeFn as QudsCallable?,
      );
    }
    if (raw is QudsNamespace) {
      final getFn = raw.members['get'];
      final setFn = raw.members['set'];
      final onChangeFn = raw.members['onChange'];
      return QudsFieldHook(
        getter: getFn is QudsCallable ? getFn : null,
        setter: setFn is QudsCallable ? setFn : null,
        onChange: onChangeFn is QudsCallable ? onChangeFn : null,
      );
    }
    throw QudsRuntimeException(
      'Field decorator must return a transform function or a `{get, set, onChange}` descriptor, '
      'got `${qudsTypeName(raw)}`.',
      span,
      code: 'R210',
      stackFrames: stackFrames,
    );
  }

  Future<Object?> _applyFieldReadHooks(
    QudsInstance instance,
    String fieldName,
    Object? rawValue,
    SourceSpan span,
  ) async {
    final hooks = instance.qudsClass.lookupFieldHooks(fieldName);
    if (hooks.isEmpty) return rawValue;
    var current = rawValue;
    for (var i = hooks.length - 1; i >= 0; i--) {
      final getter = hooks[i].getter;
      if (getter != null) {
        final cap = _positionalParamCapacity(getter);
        final args = cap >= 2 ? [current, instance] : [current];
        current = await invokeCallable(getter, args, const {}, span);
      }
    }
    return current;
  }

  Future<Object?> _applyFieldWriteHooks(
    QudsInstance instance,
    String fieldName,
    Object? oldValue,
    Object? newValue,
    SourceSpan span, {
    bool fireOnChange = true,
  }) async {
    final hooks = instance.qudsClass.lookupFieldHooks(fieldName);
    if (hooks.isEmpty) return newValue;
    var current = newValue;
    for (var i = hooks.length - 1; i >= 0; i--) {
      final setter = hooks[i].setter;
      if (setter != null) {
        final List<Object?> args;
        if (setter is QudsNativeFunction) {
          args = [current, oldValue, instance];
        } else {
          final cap = _positionalParamCapacity(setter);
          args = cap >= 3
              ? [current, oldValue, instance]
              : (cap >= 2 ? [current, oldValue] : [current]);
        }
        current = await invokeCallable(setter, args, const {}, span);
      }
    }
    if (fireOnChange && !qudsEquals(oldValue, current)) {
      for (var i = hooks.length - 1; i >= 0; i--) {
        final onChange = hooks[i].onChange;
        if (onChange != null) {
          final List<Object?> args;
          if (onChange is QudsNativeFunction) {
            args = [oldValue, current, instance];
          } else {
            final cap = _positionalParamCapacity(onChange);
            args = cap >= 3
                ? [oldValue, current, instance]
                : (cap == 1 ? [current] : [oldValue, current]);
          }
          await invokeCallable(onChange, args, const {}, span);
        }
      }
    }
    return current;
  }

  Future<QudsCallable> _getOrWrapInstanceMethod(
    QudsInstance instance,
    String name,
    QudsUserFunction rawMethod,
    SourceSpan span,
  ) async {
    final cached = instance.decoratedMethods[name];
    if (cached != null) return cached;
    final bound = rawMethod.bind(instance);
    final decorators = instance.qudsClass.lookupMethodDecorators(name);
    if (decorators.isEmpty) return bound;
    Object? current = bound;
    for (var i = decorators.length - 1; i >= 0; i--) {
      current = await invokeCallable(decorators[i], [current], const {}, span);
    }
    if (current is! QudsCallable) {
      throw QudsRuntimeException(
        'Method decorator on `${instance.qudsClass.name}.$name` must return a callable.',
        span,
        code: 'R210',
        stackFrames: stackFrames,
      );
    }
    instance.decoratedMethods[name] = current;
    return current;
  }

  Future<void> _execMemberAssignment(
    Expression objectExpr,
    String name,
    String operator,
    Expression valueExpr,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    if (!allowMutation) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.featureDisabled,
        'Member mutation (`.$name`) is disabled by the active execution policy.',
        span,
        stackFrames: stackFrames,
      );
    }
    final receiver = await _evalExpr(objectExpr, env);
    Object? newValue;
    if (operator == '=') {
      newValue = await _evalExpr(valueExpr, env);
    } else {
      final current = await _evalMemberRead(receiver, name, false, span);
      if (operator == '??=' && current != null) return;
      final rhs = await _evalExpr(valueExpr, env);
      if (operator == '??=') {
        newValue = rhs;
      } else {
        final baseOp = operator.substring(0, operator.length - 1);
        newValue = await _applyBinaryOp(current, baseOp, rhs, span);
      }
    }

    if (receiver is QudsInstance) {
      await _assignInstanceField(receiver, name, newValue, env, span);
      return;
    }
    if (receiver is QudsClass) {
      final staticProp = receiver.properties[name];
      if (staticProp != null &&
          staticProp.isStatic &&
          staticProp.setterBody != null) {
        final propEnv = QudsEnvironment(parent: receiver.definingEnv);
        propEnv.define('__quds_static_class__', receiver);
        propEnv.define(staticProp.setter ?? 'value', newValue);
        try {
          await executeBlock(staticProp.setterBody!, propEnv);
        } on ReturnSignal {
          // ignore early return
        }
        await _notifyStateChanged();
        return;
      }
      var finalValue = newValue;
      final staticHooks = receiver.fieldHooks[name];
      if (staticHooks != null && staticHooks.isNotEmpty) {
        final oldVal = receiver.staticFields[name];
        for (var i = staticHooks.length - 1; i >= 0; i--) {
          final setter = staticHooks[i].setter;
          if (setter != null) {
            finalValue =
                await invokeCallable(setter, [finalValue], const {}, span);
          }
        }
        if (!qudsEquals(oldVal, finalValue)) {
          for (var i = staticHooks.length - 1; i >= 0; i--) {
            final onChange = staticHooks[i].onChange;
            if (onChange != null) {
              await invokeCallable(
                  onChange, [oldVal, finalValue], const {}, span);
            }
          }
        }
      }
      receiver.staticFields[name] = finalValue;
      await _notifyStateChanged();
      return;
    }
    if (receiver is List && name == 'length') {
      final newLen = _expectInt(newValue, span);
      _checkCollectionSize(newLen, span);
      receiver.length = newLen;
      await _notifyStateChanged();
      return;
    }
    if (receiver is QudsNamespace && receiver.onSetMember != null) {
      receiver.onSetMember!(name, newValue, span);
      await _notifyStateChanged();
      return;
    }
    throw QudsRuntimeException(
        'Cannot assign member `$name` on `${qudsTypeName(receiver)}`.', span);
  }

  Future<void> _assignInstanceField(
    QudsInstance receiver,
    String name,
    Object? newValue,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    final prop = receiver.qudsClass.lookupProperty(name);
    if (prop != null && prop.setter != null && prop.setterBody != null) {
      var propValue = newValue;
      final oldVal = receiver.fields[name];
      if (receiver.qudsClass.hasAnyFieldHooks) {
        propValue = await _applyFieldWriteHooks(
          receiver,
          name,
          oldVal,
          propValue,
          span,
          fireOnChange: true,
        );
      }
      final setterEnv =
          receiver.qudsClass.definingEnv.child(isFunctionBoundary: true)
            ..define('this', receiver)
            ..define(prop.setter!, propValue);
      _exposeInstanceFields(receiver, setterEnv);
      await executeBlock(prop.setterBody!, setterEnv);
      await _syncInstanceFieldsBackAsync(receiver, setterEnv, span);
      await _notifyStateChanged();
      return;
    }
    final fieldDecl = _findFieldDecl(receiver.qudsClass, name);
    if (fieldDecl != null &&
        !fieldDecl.mutable &&
        !_initializingInstances.contains(receiver)) {
      throw QudsRuntimeException(
          'Cannot assign to immutable field `${receiver.qudsClass.name}.$name`.',
          span,
          code: 'E202');
    }
    final oldValue = receiver.fields[name];
    var finalValue = newValue;
    if (receiver.qudsClass.hasAnyFieldHooks) {
      finalValue = await _applyFieldWriteHooks(
        receiver,
        name,
        oldValue,
        newValue,
        span,
        fireOnChange: !_initializingInstances.contains(receiver),
      );
    }
    receiver.fields[name] = finalValue;
    // Keep exposed hooked-field mirror slot in sync so `_syncInstanceFieldsBack` does not clobber `this.field = ...`.
    // Plain fields use `QudsFieldSlot` (already backed by `receiver.fields`) and must NOT overwrite shadowing parameters/locals.
    if (receiver.qudsClass.lookupFieldHooks(name).isNotEmpty &&
        identical(env.resolveSlot('this')?.value, receiver)) {
      final fieldSlot = env.resolveSlot(name);
      if (fieldSlot != null && fieldSlot is! QudsFieldSlot) {
        fieldSlot.value = finalValue;
      }
    }
    await _notifyStateChanged();
  }

  Future<void> _execClassDeclaration(
      ClassDeclaration decl, QudsEnvironment env) async {
    if (decl.kind == 'augment') {
      final existing = env.resolveSlot(decl.name)?.value;
      if (existing is QudsClass) {
        for (final field in decl.fields) {
          if (field.isStatic) {
            existing.staticFields[field.name] = field.initializer == null
                ? null
                : await _evalExpr(field.initializer!, env);
          }
        }
        for (final prop in decl.properties) {
          existing.properties[prop.name] = prop;
        }
        for (final ctor in decl.constructors) {
          existing.constructors[ctor.name ?? ''] = ctor;
        }
        for (final m in decl.methods) {
          final fn = QudsUserFunction(
            name: m.name,
            parameters: m.parameters,
            body: m.body,
            expressionBody: m.expressionBody,
            isAsync: m.isAsync,
            generator: m.generator,
            returnType: m.returnType ?? '',
            closure: env,
            span: m.span,
            definingClass: existing,
            requires: m.requires,
            ensures: m.ensures,
          );
          if (m.conversionKind.isNotEmpty) {
            existing.conversions.add(fn);
            _customConversions.add(fn);
          } else if (m.isStatic) {
            existing.staticMethods[m.name] = fn;
          } else if (m.isOperator) {
            existing.operators.putIfAbsent(m.name, () => []).add(fn);
            existing.methods[m.name] ??= fn;
          } else {
            existing.methods[m.name] = fn;
          }
        }
        return;
      }

      // Augmenting a built-in or external type (e.g., `augment String:`, `augment int:`)
      final targetKey = _baseTypeName(decl.name);
      final bucket = _extensions.putIfAbsent(targetKey, () => {});
      for (final m in decl.methods) {
        final fn = QudsUserFunction(
          name: m.name,
          parameters: m.parameters,
          body: m.body,
          expressionBody: m.expressionBody,
          isAsync: m.isAsync,
          generator: m.generator,
          returnType: m.returnType ?? '',
          closure: env,
          span: m.span,
          requires: m.requires,
          ensures: m.ensures,
        );
        if (m.conversionKind.isNotEmpty) {
          _customConversions.add(fn);
        } else if (m.isOperator) {
          final opBucket = _extensionOperators.putIfAbsent(targetKey, () => {});
          opBucket.putIfAbsent(m.name, () => []).add((decl.name, fn));
        } else {
          bucket[m.name] = fn;
        }
      }
      return;
    }

    QudsClass? superclass;
    if (decl.superclass != null) {
      final supVal = env.resolveSlot(_baseTypeName(decl.superclass!))?.value;
      if (supVal is QudsClass) superclass = supVal;
    }

    final mixins = <QudsClass>[];
    for (final mixinName in decl.mixins) {
      final mVal = env.resolveSlot(_baseTypeName(mixinName))?.value;
      if (mVal is QudsClass) mixins.add(mVal);
    }

    final methods = <String, QudsUserFunction>{};
    final operators = <String, List<QudsUserFunction>>{};
    final staticMethods = <String, QudsCallable>{};
    final staticFields = <String, Object?>{};
    final constructors = <String, ConstructorDeclaration>{};
    final properties = <String, PropertyDeclaration>{};
    final enumCases = <String, QudsInstance>{};
    final conversions = <QudsUserFunction>[];

    final klass = QudsClass(
      name: decl.name,
      kind: decl.kind,
      declaration: decl,
      definingEnv: env,
      superclass: superclass,
      mixins: mixins,
      methods: methods,
      operators: operators,
      staticMethods: staticMethods,
      staticFields: staticFields,
      constructors: constructors,
      properties: properties,
      enumCases: enumCases,
      conversions: conversions,
    );
    env.define(decl.name, klass);

    for (final prop in decl.properties) {
      properties[prop.name] = prop;
      if (_hasRuntimeDecorators(prop.annotations)) {
        final resolved = await _resolveRuntimeDecorators(prop.annotations, env);
        klass.fieldHooks[prop.name] = [
          for (final (raw, span) in resolved) _toFieldHook(raw, span),
        ];
      }
    }

    for (final ctor in decl.constructors) {
      constructors[ctor.name ?? ''] = ctor;
    }

    for (final m in decl.methods) {
      final fn = QudsUserFunction(
        name: m.name,
        parameters: m.parameters,
        body: m.body,
        expressionBody: m.expressionBody,
        isAsync: m.isAsync,
        generator: m.generator,
        returnType: m.returnType ?? '',
        closure: env,
        span: m.span,
        definingClass: klass,
        memoizeMaxSize: parseMemoizeMaxSize(m.annotations),
        requires: m.requires,
        ensures: m.ensures,
      );
      final hasMethodDecs = _hasRuntimeDecorators(m.annotations);
      if (m.conversionKind.isNotEmpty) {
        conversions.add(fn);
        _customConversions.add(fn);
      } else if (m.isStatic) {
        if (hasMethodDecs) {
          final wrappers = await _resolveRuntimeDecorators(m.annotations, env);
          final wrapped = await _applyCallableDecorators(wrappers, fn);
          if (wrapped is! QudsCallable) {
            throw QudsRuntimeException(
              'Static method decorator on `${decl.name}.${m.name}` must return a callable.',
              m.span,
              code: 'R210',
              stackFrames: stackFrames,
            );
          }
          staticMethods[m.name] = wrapped;
        } else {
          staticMethods[m.name] = fn;
        }
      } else if (m.isOperator) {
        operators.putIfAbsent(m.name, () => []).add(fn);
        methods[m.name] ??= fn;
      } else {
        methods[m.name] = fn;
        if (hasMethodDecs) {
          final resolved = await _resolveRuntimeDecorators(m.annotations, env);
          final wrappers = <QudsCallable>[];
          for (final (raw, span) in resolved) {
            if (raw is! QudsCallable) {
              throw QudsRuntimeException(
                'Method decorator on `${decl.name}.${m.name}` must produce a callable wrapper.',
                span,
                code: 'R210',
                stackFrames: stackFrames,
              );
            }
            wrappers.add(raw);
          }
          klass.methodDecorators[m.name] = wrappers;
        }
      }
    }

    for (final field in decl.fields) {
      List<QudsFieldHook>? hooks;
      if (_hasRuntimeDecorators(field.annotations)) {
        final resolved =
            await _resolveRuntimeDecorators(field.annotations, env);
        hooks = [
          for (final (raw, span) in resolved) _toFieldHook(raw, span),
        ];
        klass.fieldHooks[field.name] = hooks;
      }
      if (field.isStatic) {
        var initVal = field.initializer == null
            ? null
            : await _evalExpr(field.initializer!, env);
        if (hooks != null) {
          for (var i = hooks.length - 1; i >= 0; i--) {
            final setter = hooks[i].setter;
            if (setter != null) {
              initVal =
                  await invokeCallable(setter, [initVal], const {}, field.span);
            }
          }
        }
        staticFields[field.name] = initVal;
      }
    }

    if (decl.interfaceDelegates.isNotEmpty) {
      _installInterfaceDelegates(klass, env);
    }

    if (decl.kind == 'enum') {
      for (var i = 0; i < decl.cases.length; i++) {
        final c = decl.cases[i];
        final fields = <String, Object?>{'name': c.name, 'index': i};
        final instance =
            QudsInstance(klass, fields, enumCaseName: c.name, enumIndex: i);
        enumCases[c.name] = instance;
      }
      staticFields['values'] = enumCases.values.toList();
    } else if (decl.cases.isNotEmpty) {
      // Sealed class cases -> register each case as a subclass of `klass`!
      for (final c in decl.cases) {
        final caseDecl = ClassDeclaration(
          c.name,
          'value',
          c.fields,
          const [],
          const [],
          const [],
          c.span,
          superclass: decl.name,
        );
        final caseClass = QudsClass(
          name: c.name,
          kind: 'value',
          declaration: caseDecl,
          definingEnv: env,
          superclass: klass,
        );
        env.define(c.name, caseClass);
        staticFields[c.name] = caseClass;
      }
    }

    if (_hasRuntimeDecorators(decl.annotations)) {
      final wrappers = await _resolveRuntimeDecorators(decl.annotations, env);
      final decorated = await _applyCallableDecorators(wrappers, klass);
      if (!identical(decorated, klass)) {
        if (decorated is QudsClass) {
          env.define(decl.name, decorated);
        } else if (decorated is QudsCallable) {
          klass.classFactory = decorated;
        } else {
          env.define(decl.name, decorated);
        }
      }
    }
  }

  void _installInterfaceDelegates(QudsClass klass, QudsEnvironment env) {
    final decl = klass.declaration;
    final allFields = _collectAllInstanceFields(klass);
    bool hasFieldOrProp(String name) =>
        allFields.any((f) => f.name == name) ||
        klass.lookupProperty(name) != null;

    for (final entry in decl.interfaceDelegates.entries) {
      final ifaceVal = env.resolveSlot(_baseTypeName(entry.key))?.value;
      if (ifaceVal is! QudsClass) continue;
      final fieldName = entry.value;
      final visited = <String>{};

      void delegateFace(QudsClass face) {
        if (!visited.add(face.name)) return;
        final span = decl.span;
        // 1. Abstract interface fields -> forwarding getter properties
        for (final f in face.declaration.fields) {
          if (hasFieldOrProp(f.name)) continue;
          klass.properties[f.name] = PropertyDeclaration(
            f.name,
            f.type,
            MemberAccess(Identifier(fieldName, span), f.name, false, span),
            null,
            null,
            null,
            span,
          );
        }
        // 2. Interface properties (getter and/or setter)
        for (final p in face.declaration.properties) {
          if (hasFieldOrProp(p.name)) continue;
          final hasGetter = p.getter != null || p.getterBody != null;
          final hasSetter = p.setterBody != null;
          klass.properties[p.name] = PropertyDeclaration(
            p.name,
            p.type,
            hasGetter
                ? MemberAccess(Identifier(fieldName, span), p.name, false, span)
                : null,
            null,
            hasSetter ? 'value' : null,
            hasSetter
                ? [
                    MemberAssignment(
                      Identifier(fieldName, span),
                      p.name,
                      '=',
                      Identifier('value', span),
                      span,
                    ),
                  ]
                : null,
            span,
          );
        }
        // 3. Interface methods
        for (final m in face.declaration.methods) {
          if (m.isStatic) continue;
          if (klass.lookupMethod(m.name) != null) continue;
          final callArgs = <Argument>[
            for (final p in m.parameters)
              if (p.kind == ParameterKind.requiredNamed ||
                  p.kind == ParameterKind.optionalNamed)
                Argument(p.name, Identifier(p.name, span), span)
              else if (p.variadic)
                Argument(null,
                    SpreadElement(Identifier(p.name, span), false, span), span)
              else
                Argument(null, Identifier(p.name, span), span),
          ];
          final Expression callExpr = CallExpression(
            MemberAccess(Identifier(fieldName, span), m.name, false, span),
            callArgs,
            span,
          );
          final Expression forwarded =
              m.isAsync ? AwaitExpression(callExpr, span) : callExpr;
          final isVoid = m.returnType == null ||
              m.returnType == 'void' ||
              (m.isAsync && m.returnType == 'Future<void>');
          klass.methods[m.name] = QudsUserFunction(
            name: m.name,
            parameters: m.parameters,
            body: isVoid ? [ExpressionStatement(forwarded, span)] : null,
            expressionBody: isVoid ? null : forwarded,
            isAsync: m.isAsync,
            generator: m.generator,
            returnType: m.returnType ?? '',
            closure: env,
            span: span,
            definingClass: klass,
          );
        }
        // 4. Transitive super-interfaces
        if (face.superclass != null && face.superclass!.kind == 'interface') {
          delegateFace(face.superclass!);
        }
      }

      delegateFace(ifaceVal);
    }
  }

  bool _matchesExtensionTarget(Object? value, String targetType) {
    final trimmed = targetType.trim();
    final nonNull = trimmed.endsWith('?')
        ? trimmed.substring(0, trimmed.length - 1).trim()
        : trimmed;
    final bare =
        nonNull.startsWith('readonly ') ? nonNull.substring(9).trim() : nonNull;
    if (bare.startsWith('List<') && bare.endsWith('>')) {
      if (value is! List) return false;
      final elemType = bare.substring(5, bare.length - 1).trim();
      if (elemType == 'double' && value is List<double>) return true;
      if (elemType == 'int' && value is List<int>) return true;
      if (elemType == 'List<double>' && value is List<List<double>>) {
        return true;
      }
      if (value.isEmpty) return true;
      return value.every((item) => _matchesExtensionTarget(item, elemType));
    }
    if (bare.startsWith('Point<') && bare.endsWith('>')) {
      if (value is! math.Point) return false;
      final coordType = bare.substring(6, bare.length - 1).trim();
      return _matchesType(value.x, coordType) &&
          _matchesType(value.y, coordType);
    }
    if (bare == 'Point') {
      return value is math.Point || _matchesType(value, bare);
    }
    return _matchesType(value, bare);
  }

  bool get hasExtensionOperators => _extensionOperators.isNotEmpty;

  /// True only when an extension registers an operator on primitive numeric or
  /// boolean types (or universal `Object`/`dynamic`). Built-in `quds:math`
  /// matrix/vector operators never target `int`/`double`/`bool`.
  bool get hasPrimitiveExtensionOperators =>
      _extensionOperators.isNotEmpty &&
      (_extensionOperators.containsKey('int') ||
          _extensionOperators.containsKey('double') ||
          _extensionOperators.containsKey('num') ||
          _extensionOperators.containsKey('bool') ||
          _extensionOperators.containsKey('Object') ||
          _extensionOperators.containsKey('dynamic'));

  QudsClass? _enclosingStaticClass(QudsEnvironment env) {
    final st = env.resolveSlot('__quds_static_class__')?.value;
    if (st is QudsClass) return st;
    final self = env.resolveSlot('this')?.value;
    if (self is QudsInstance) return self.qudsClass;
    return null;
  }

  bool _hasInstanceMember(QudsInstance inst, String name) {
    if (inst.fields.containsKey(name)) return true;
    if (inst.qudsClass.lookupProperty(name) != null) return true;
    if (inst.qudsClass.lookupMethod(name) != null) return true;
    if (_findFieldDecl(inst.qudsClass, name) != null) return true;
    return false;
  }

  bool _hasStaticMember(QudsClass cls, String name) {
    if (cls.staticFields.containsKey(name) ||
        cls.staticMethods.containsKey(name) ||
        cls.enumCases.containsKey(name)) {
      return true;
    }
    final prop = cls.properties[name];
    return prop != null && prop.isStatic;
  }

  Future<void> _runConstructorChain(
    QudsClass ownerClass,
    ConstructorDeclaration ctor,
    QudsInstance instance,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) async {
    final ctorEnv = ownerClass.definingEnv.child(isFunctionBoundary: true)
      ..define('this', instance);
    await _bindParameters(ctor.parameters, positional, named, ctorEnv, span);
    final superPosForward = <Object?>[];
    final superNamedForward = <String, Object?>{};
    for (final p in ctor.parameters) {
      if (p.initializing == 'this') {
        instance.fields[p.name] = ctorEnv.get(p.name, p.span);
      } else if (p.initializing == 'super') {
        final v = ctorEnv.get(p.name, p.span);
        instance.fields[p.name] = v;
        superNamedForward[p.name] = v;
      }
    }

    final sc = ctor.superCall;
    if (sc != null) {
      final (scPos, scNamed) = await _evalArguments(sc.arguments, ctorEnv);
      final targetClass = sc.isRedirect ? ownerClass : ownerClass.superclass;
      if (targetClass != null) {
        final targetCtor = targetClass.constructors[sc.name ?? ''];
        if (targetCtor != null) {
          final mergedPos = [...superPosForward, ...scPos];
          final mergedNamed = <String, Object?>{
            ...superNamedForward,
            ...scNamed,
          };
          await _runConstructorChain(targetClass, targetCtor, instance,
              mergedPos, mergedNamed, sc.span);
        }
      }
    } else if (ownerClass.superclass != null) {
      final sup = ownerClass.superclass!;
      final supCtor = sup.constructors[''];
      if (supCtor != null &&
          (superPosForward.isNotEmpty || superNamedForward.isNotEmpty)) {
        await _runConstructorChain(
            sup, supCtor, instance, superPosForward, superNamedForward, span);
      }
    }

    _exposeInstanceFields(instance, ctorEnv, allowImmutableWrite: true);
    if (ctor.body != null) {
      _initializingInstances.add(instance);
      try {
        await executeBlock(ctor.body!, ctorEnv, hoistDeclarations: true);
      } finally {
        _initializingInstances.remove(instance);
      }
    }
    _syncInstanceFieldsBack(instance, ctorEnv);
  }

  Future<QudsInstance> _instantiateClass(
    QudsClass klass,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span, {
    ConstructorDeclaration? ctor,
  }) async {
    final effectiveCtor = ctor ?? klass.constructors[''];

    // Factory constructor runs its body and returns an instance directly.
    if (effectiveCtor != null && effectiveCtor.factory) {
      final ctorEnv = klass.definingEnv.child(isFunctionBoundary: true)
        ..define('__quds_static_class__', klass);
      await _bindParameters(
          effectiveCtor.parameters, positional, named, ctorEnv, span);
      Object? result;
      if (effectiveCtor.expressionBody != null) {
        result = await _evalExpr(effectiveCtor.expressionBody!, ctorEnv);
      } else if (effectiveCtor.body != null) {
        try {
          await executeBlock(effectiveCtor.body!, ctorEnv,
              hoistDeclarations: true);
        } on ReturnSignal catch (ret) {
          result = ret.value;
        }
      }
      if (result is QudsInstance) return result;
      throw QudsRuntimeException(
          'Factory constructor `${klass.name}` must return an instance.', span);
    }

    final fields = <String, Object?>{};
    final allFields = _collectAllInstanceFields(klass);

    // Initialize default field initializers and event channels first.
    for (final f in allFields) {
      if (f.isEvent) {
        fields[f.name] = QudsEventChannel(f.name);
      } else if (f.initializer != null) {
        fields[f.name] = await _evalExpr(f.initializer!, klass.definingEnv);
      } else if (!f.requiredField && f.lazyBody == null) {
        fields[f.name] = null;
      }
    }

    final instance = QudsInstance(klass, fields);
    vmRecordAllocation(64 + fields.length * 16, span);

    if (effectiveCtor != null) {
      for (final f in allFields) {
        if (!f.isStatic &&
            !f.isEvent &&
            f.lazyBody == null &&
            !f.isConst &&
            !instance.fields.containsKey(f.name)) {
          instance.fields[f.name] = null;
        }
      }
      await _runConstructorChain(
          klass, effectiveCtor, instance, positional, named, span);
    } else {
      // Default field-based constructor (positional or named).
      final ctorFields = allFields
          .where((f) =>
              !f.isStatic && !f.isEvent && f.lazyBody == null && !f.isConst)
          .toList();
      var posIdx = 0;
      for (final f in ctorFields) {
        if (named.containsKey(f.name)) {
          instance.fields[f.name] = named[f.name];
        } else if (posIdx < positional.length &&
            (f.requiredField || f.initializer == null || named.isEmpty)) {
          instance.fields[f.name] = positional[posIdx++];
        } else if (f.requiredField && !instance.fields.containsKey(f.name)) {
          throw QudsRuntimeException(
            'Missing required field `${f.name}` for `${klass.name}`.',
            span,
            code: 'E500',
          );
        }
      }
    }

    // Apply field decorator setter transforms to initial field values.
    if (klass.hasAnyFieldHooks) {
      for (final fieldName in instance.fields.keys.toList()) {
        if (klass.lookupFieldHooks(fieldName).isNotEmpty) {
          instance.fields[fieldName] = await _applyFieldWriteHooks(
            instance,
            fieldName,
            null,
            instance.fields[fieldName],
            span,
            fireOnChange: false,
          );
        }
      }
    }

    // Check class and superclass `where`/`require` invariants.
    if (_hasClassInvariants(klass)) {
      await _checkClassInvariants(instance, span);
    }

    return instance;
  }

  @override
  bool _hasClassInvariants(QudsClass klass) {
    QudsClass? cur = klass;
    while (cur != null) {
      if (cur.declaration.requirements.isNotEmpty) return true;
      cur = cur.superclass;
    }
    return false;
  }

  @override
  Future<void> _checkClassInvariants(
      QudsInstance instance, SourceSpan span) async {
    final chain = <QudsClass>[];
    QudsClass? cur = instance.qudsClass;
    while (cur != null) {
      if (cur.declaration.requirements.isNotEmpty) chain.add(cur);
      cur = cur.superclass;
    }
    if (chain.isEmpty) return;
    for (final cls in chain.reversed) {
      final reqEnv = cls.definingEnv.child()..define('this', instance);
      _exposeInstanceFields(instance, reqEnv);
      for (final req in cls.declaration.requirements) {
        if (!_expectBool(await _evalExpr(req, reqEnv), req.span)) {
          throw QudsThrownValue(
            ArgumentError('Invariant failed for `${cls.name}`.'),
            req.span,
            stackFrames,
          );
        }
      }
    }
  }

  List<FieldDeclaration> _collectAllInstanceFields(QudsClass klass) {
    final result = <FieldDeclaration>[];
    if (klass.superclass != null) {
      result.addAll(_collectAllInstanceFields(klass.superclass!));
    }
    for (final m in klass.mixins) {
      result.addAll(_collectAllInstanceFields(m));
    }
    for (final f in klass.declaration.fields) {
      if (!f.isStatic) result.add(f);
    }
    return result;
  }

  FieldDeclaration? _findFieldDecl(QudsClass klass, String name) {
    for (final f in klass.declaration.fields) {
      if (!f.isStatic && f.name == name) return f;
    }
    for (final m in klass.mixins.reversed) {
      final hit = _findFieldDecl(m, name);
      if (hit != null) return hit;
    }
    return klass.superclass == null
        ? null
        : _findFieldDecl(klass.superclass!, name);
  }

  void _exposeInstanceFields(
    QudsInstance instance,
    QudsEnvironment env, {
    bool allowImmutableWrite = false,
  }) {
    final cls = instance.qudsClass;
    for (final entry in instance.fields.entries) {
      if (!env.containsLocal(entry.key)) {
        if (cls.lookupFieldHooks(entry.key).isEmpty) {
          env.attachSlot(
            entry.key,
            QudsFieldSlot(
              fields: instance.fields,
              name: entry.key,
              mutable: allowImmutableWrite || cls.isFieldMutable(entry.key),
            ),
          );
        } else {
          env.define(
            entry.key,
            entry.value,
            mutable: allowImmutableWrite || cls.isFieldMutable(entry.key),
          );
        }
      }
    }
    // Only pre-bind instance methods that shadow a binding in an enclosing
    // scope; non-shadowed bare method calls resolve lazily through `this`.
    for (final m in cls.allHierarchyMethods) {
      if (!env.containsLocal(m.key) && env.resolveOuterSlot(m.key) != null) {
        env.define(m.key, m.value.bind(instance));
      }
    }
  }

  Future<void> _exposeInstanceFieldsAsync(
    QudsInstance instance,
    QudsEnvironment env,
    SourceSpan span, {
    bool allowImmutableWrite = false,
  }) async {
    final cls = instance.qudsClass;
    for (final entry in instance.fields.entries) {
      if (!env.containsLocal(entry.key)) {
        if (cls.lookupFieldHooks(entry.key).isEmpty) {
          env.attachSlot(
            entry.key,
            QudsFieldSlot(
              fields: instance.fields,
              name: entry.key,
              mutable: allowImmutableWrite || cls.isFieldMutable(entry.key),
            ),
          );
        } else {
          env.define(
            entry.key,
            entry.value,
            mutable: allowImmutableWrite || cls.isFieldMutable(entry.key),
          );
        }
      }
    }
    for (final m in cls.allHierarchyMethods) {
      if (!env.containsLocal(m.key)) {
        final bound =
            await _getOrWrapInstanceMethod(instance, m.key, m.value, span);
        env.define(m.key, bound);
      }
    }
  }

  void _syncInstanceFieldsBack(QudsInstance instance, QudsEnvironment env) {
    final fields = instance.fields;
    for (final key in fields.keys) {
      final slot = env.getLocalSlot(key);
      if (slot != null &&
          slot is! QudsFieldSlot &&
          instance.qudsClass.lookupFieldHooks(key).isNotEmpty) {
        fields[key] = slot.value;
      }
    }
  }

  Future<void> _syncInstanceFieldsBackAsync(
    QudsInstance instance,
    QudsEnvironment env,
    SourceSpan span,
  ) async {
    for (final key in instance.fields.keys.toList()) {
      final slot = env.localSlots[key];
      if (slot != null &&
          slot is! QudsFieldSlot &&
          instance.qudsClass.lookupFieldHooks(key).isNotEmpty) {
        final prev = instance.fields[key];
        if (!qudsEquals(prev, slot.value)) {
          final updated = await _applyFieldWriteHooks(
            instance,
            key,
            prev,
            slot.value,
            span,
            fireOnChange: !_initializingInstances.contains(instance),
          );
          instance.fields[key] = updated;
          slot.value = updated;
        }
      }
    }
  }

  Future<Object?> _evalMemberRead(
    Object? receiver,
    String name,
    bool nullAware,
    SourceSpan span,
  ) async {
    if (receiver == null) {
      if (nullAware) return null;
      throw QudsRuntimeException('Cannot access `.$name` on `null`.', span,
          code: 'R301');
    }

    if (receiver is QudsCallable && name == 'name') {
      return receiver.name;
    }
    if (receiver is QudsCallable && name == 'call') {
      return receiver;
    }

    if (receiver is QudsNamespace) {
      return receiver.getMember(name, span);
    }

    if (receiver is QudsCallableNamespace) {
      return receiver.getMember(name, span);
    }

    if (receiver is QudsLoopContext) {
      return receiver.getMember(name, span);
    }

    if (receiver is QudsRecord) {
      return receiver.getField(name, span);
    }

    if (receiver is QudsSuperProxy) {
      final prop = receiver.superclass.lookupProperty(name);
      if (prop != null) {
        final propEnv = receiver.superclass.definingEnv
            .child(isFunctionBoundary: true)
          ..define('this', receiver.instance);
        _exposeInstanceFields(receiver.instance, propEnv);
        if (prop.getter != null) return _evalExpr(prop.getter!, propEnv);
        if (prop.getterBody != null) {
          try {
            return await executeBlock(prop.getterBody!, propEnv,
                returnLastExpression: true);
          } on ReturnSignal catch (ret) {
            return ret.value;
          }
        }
      }
      final method = receiver.superclass.lookupMethod(name);
      if (method != null) return method.bind(receiver.instance);
      if (receiver.instance.fields.containsKey(name)) {
        return receiver.instance.fields[name];
      }
      throw QudsRuntimeException(
          'Superclass `${receiver.superclass.name}` has no member `$name`.',
          span);
    }

    if (receiver is QudsEventChannel) {
      if (name == 'listen' || name == 'add') {
        return QudsNativeFunction(
          name,
          (pos, named, ctx) {
            if (pos.isNotEmpty && pos[0] is QudsCallable) {
              receiver.listeners.add(pos[0] as QudsCallable);
            }
            return null;
          },
          isSync: true,
        );
      }
      if (name == 'clear') {
        return QudsNativeFunction(
          'clear',
          (pos, named, ctx) {
            receiver.listeners.clear();
            return null;
          },
          isSync: true,
        );
      }
      throw QudsRuntimeException(
          'Event `${receiver.name}` has no member `$name`.', span);
    }

    if (receiver is QudsClass) {
      if (name == 'instance' && receiver.isSingleton) {
        return receiver.singletonInstance ??=
            await _instantiateClass(receiver, const [], const {}, span);
      }
      if (receiver.enumCases.containsKey(name)) return receiver.enumCases[name];
      if (receiver.staticFields.containsKey(name)) {
        var val = receiver.staticFields[name];
        final staticHooks = receiver.fieldHooks[name];
        if (staticHooks != null && staticHooks.isNotEmpty) {
          for (var i = staticHooks.length - 1; i >= 0; i--) {
            final getter = staticHooks[i].getter;
            if (getter != null) {
              val = await invokeCallable(getter, [val], const {}, span);
            }
          }
        }
        return val;
      }
      if (receiver.staticMethods.containsKey(name)) {
        return receiver.staticMethods[name];
      }
      final staticProp = receiver.properties[name];
      if (staticProp != null && staticProp.isStatic) {
        final propEnv = QudsEnvironment(parent: receiver.definingEnv)
          ..define('__quds_static_class__', receiver);
        if (staticProp.getter != null) {
          return _evalExpr(staticProp.getter!, propEnv);
        }
        if (staticProp.getterBody != null) {
          try {
            return await executeBlock(staticProp.getterBody!, propEnv);
          } on ReturnSignal catch (r) {
            return r.value;
          }
        }
      }
      throw QudsRuntimeException(
          'Class `${receiver.name}` has no static member `$name`.', span);
    }

    if (receiver is QudsInstance) {
      if (receiver.fields.containsKey(name)) {
        final raw = receiver.fields[name];
        if (receiver.qudsClass.hasAnyFieldHooks) {
          return _applyFieldReadHooks(receiver, name, raw, span);
        }
        return raw;
      }

      // Lazy field evaluation on first access (uncomputed lazy fields are absent from `fields`)
      final fieldDecl = _findFieldDecl(receiver.qudsClass, name);
      if (fieldDecl != null && fieldDecl.lazyBody != null) {
        if (!receiver.isLazyComputed(name)) {
          final lazyEnv = receiver.qudsClass.definingEnv
              .child(isFunctionBoundary: true)
            ..define('this', receiver);
          _exposeInstanceFields(receiver, lazyEnv);
          Object? val;
          try {
            val = await executeBlock(fieldDecl.lazyBody!, lazyEnv,
                returnLastExpression: true);
          } on ReturnSignal catch (ret) {
            val = ret.value;
          } on ResultSignal catch (res) {
            val = res.value;
          }
          receiver.fields[name] = val;
          receiver.markLazyComputed(name);
        }
        final raw = receiver.fields[name];
        if (receiver.qudsClass.hasAnyFieldHooks) {
          return _applyFieldReadHooks(receiver, name, raw, span);
        }
        return raw;
      }

      final prop = receiver.qudsClass.lookupProperty(name);
      if (prop != null) {
        final propEnv = receiver.qudsClass.definingEnv
            .child(isFunctionBoundary: true)
          ..define('this', receiver);
        _exposeInstanceFields(receiver, propEnv);
        Object? propVal;
        if (prop.getter != null) {
          propVal = await _evalExpr(prop.getter!, propEnv);
        } else if (prop.getterBody != null) {
          try {
            propVal = await executeBlock(prop.getterBody!, propEnv,
                returnLastExpression: true);
          } on ReturnSignal catch (ret) {
            propVal = ret.value;
          }
        }
        if (receiver.qudsClass.hasAnyFieldHooks) {
          return _applyFieldReadHooks(receiver, name, propVal, span);
        }
        return propVal;
      }

      final method = receiver.qudsClass.lookupMethod(name);
      if (method != null) {
        if (receiver.qudsClass.hasAnyMethodDecorators) {
          return _getOrWrapInstanceMethod(receiver, name, method, span);
        }
        return method.bind(receiver);
      }

      if (name == 'copyWith' && receiver.qudsClass.isValueClass) {
        final hasInvariants = _hasClassInvariants(receiver.qudsClass);
        return QudsNativeFunction(
          'copyWith',
          (pos, named, ctx) {
            final copied = QudsInstance(
                receiver.qudsClass, {...receiver.fields, ...named});
            if (!hasInvariants) return copied;
            return _checkClassInvariants(copied, span).then((_) => copied);
          },
          isSync: !hasInvariants,
        );
      }
    }

    // Check user-defined extensions (`extend Type:` / `augment Type:`).
    final extProp = _lookupExtensionProperty(receiver, name);
    if (extProp != null) {
      return _invokeExtensionProperty(extProp.$1, extProp.$2, receiver, span);
    }
    final extMethod = _lookupExtension(receiver, name);
    if (extMethod != null) {
      return QudsNativeFunction(
        name,
        (pos, named, ctx) =>
            _invokeExtension(extMethod, receiver, pos, named, span),
      );
    }

    if (receiver is QudsTypedBuffer) {
      return receiver.resolveMember(name, span);
    }
    if (receiver is QudsMemberObject) {
      return receiver.resolveMember(name, span);
    }

    // Core built-in members on standard Dart / Quds values.
    final builtin = _lookupBuiltinMember(receiver, name, span);
    if (builtin != _noMember) return builtin;

    final candidates = <String>[
      if (receiver is QudsInstance) ...[
        ...receiver.fields.keys,
        ...receiver.qudsClass.methods.keys,
        ...receiver.qudsClass.properties.keys,
      ] else if (receiver is List) ...const [
        'length',
        'isEmpty',
        'isNotEmpty',
        'first',
        'last',
        'add',
        'addAll',
        'insert',
        'remove',
        'removeAt',
        'removeLast',
        'contains',
        'indexOf',
        'map',
        'where',
        'filter',
        'fold',
        'reduce',
        'sort',
        'join',
        'reversed',
        'clear',
      ] else if (receiver is Map) ...const [
        'length',
        'isEmpty',
        'isNotEmpty',
        'keys',
        'values',
        'entries',
        'containsKey',
        'containsValue',
        'remove',
        'clear',
        'putIfAbsent',
      ] else if (receiver is String) ...const [
        'length',
        'isEmpty',
        'isNotEmpty',
        'toLowerCase',
        'toUpperCase',
        'trim',
        'split',
        'contains',
        'startsWith',
        'endsWith',
        'replaceAll',
        'substring',
        'indexOf',
      ] else if (receiver is QudsTypedBuffer) ...const [
        'length',
        'byteLength',
        'fill',
        'sum',
        'mean',
        'min',
        'max',
        'norm',
        'dot',
        'scale',
        'addInPlace',
        'subInPlace',
        'mulInPlace',
        'sin',
        'cos',
        'tan',
        'sqrt',
        'abs',
        'exp',
        'log',
        'pow',
        'clamp',
        'slice',
        'copy',
        'toList',
      ],
    ];
    final hints = qudsSuggestSimilar(name, candidates);
    final suffix = hints.isEmpty
        ? ''
        : ' Did you mean ${hints.map((h) => '`$h`').join(' or ')}?';
    throw QudsRuntimeException(
      'Type `${qudsTypeName(receiver)}` has no member `$name`.$suffix',
      span,
      stackFrames: stackFrames,
      suggestions: hints,
    );
  }

  Future<Object?> _invokeExtensionProperty(
    PropertyDeclaration prop,
    QudsEnvironment closure,
    Object? receiver,
    SourceSpan span,
  ) async {
    final propEnv = closure.child(isFunctionBoundary: true)
      ..define('this', receiver);
    if (receiver is QudsInstance) {
      _exposeInstanceFields(receiver, propEnv);
    }
    try {
      if (prop.getter != null) {
        return await _evalExpr(prop.getter!, propEnv);
      }
      if (prop.getterBody != null) {
        await executeBlock(prop.getterBody!, propEnv, hoistDeclarations: true);
      }
      return null;
    } on ReturnSignal catch (ret) {
      return ret.value;
    } finally {
      if (receiver is QudsInstance) {
        _syncInstanceFieldsBack(receiver, propEnv);
      }
    }
  }

  Future<Object?> _invokeExtension(
    QudsUserFunction fn,
    Object? receiver,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) async {
    final callEnv = fn.closure.child(isFunctionBoundary: true)
      ..define('this', receiver);
    if (receiver is QudsInstance) {
      _exposeInstanceFields(receiver, callEnv);
    }
    await _bindParameters(fn.parameters, positional, named, callEnv, span);
    try {
      if (fn.expressionBody != null) {
        return await _evalExpr(fn.expressionBody!, callEnv);
      }
      if (fn.body != null) {
        await executeBlock(fn.body!, callEnv, hoistDeclarations: true);
      }
      return null;
    } on ReturnSignal catch (ret) {
      return ret.value;
    } finally {
      if (receiver is QudsInstance) {
        _syncInstanceFieldsBack(receiver, callEnv);
      }
    }
  }

  QudsUserFunction? _lookupExtension(Object receiver, String name) {
    for (final k in _extensionKeysFor(receiver)) {
      final hit = _extensions[k]?[name];
      if (hit != null) return hit;
    }
    return null;
  }

  Object? _lookupBuiltinMember(Object receiver, String name, SourceSpan span) {
    if (name == 'toString') {
      return QudsNativeFunction(
          'toString', (p, n, ctx) => qudsFormatValue(receiver));
    }
    if (name == 'hashCode') return receiver.hashCode;
    if (name == 'runtimeType') return qudsTypeName(receiver);

    // Result<T, E>
    if (receiver is QudsResult) {
      return switch (name) {
        'isOk' => receiver.isOk,
        'isError' => receiver.isError,
        'value' => receiver.value,
        'error' => receiver.error,
        'valueOrNull' => receiver.valueOrNull,
        'errorOrNull' => receiver.errorOrNull,
        'unwrap' =>
          QudsNativeFunction('unwrap', (p, n, c) => receiver.unwrap()),
        'unwrapOr' => QudsNativeFunction('unwrapOr',
            (p, n, c) => receiver.unwrapOr(p.isNotEmpty ? p[0] : null)),
        _ => _noMember,
      };
    }

    // Optional<T> and `missing` (Optional<Never>)
    if (receiver is QudsOptional) {
      return switch (name) {
        'isPresent' => receiver.isPresent,
        'isMissing' => receiver.isMissing,
        'value' => receiver.value,
        'valueOrNull' => receiver.valueOrNull,
        'orElse' => QudsNativeFunction(
            'orElse', (p, n, c) => receiver.orElse(p.isNotEmpty ? p[0] : null)),
        _ => _noMember,
      };
    }
    if (receiver is QudsMissing) {
      return switch (name) {
        'isPresent' => false,
        'isMissing' => true,
        'value' => null,
        'valueOrNull' => null,
        'orElse' =>
          QudsNativeFunction('orElse', (p, n, c) => p.isNotEmpty ? p[0] : null),
        _ => _noMember,
      };
    }

    // String
    if (receiver is String) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'codeUnits' => receiver.codeUnits.toList(),
        'runes' => receiver.runes.toList(),
        'toLowerCase' => QudsNativeFunction(
            'toLowerCase', (p, n, c) => receiver.toLowerCase()),
        'toUpperCase' => QudsNativeFunction(
            'toUpperCase', (p, n, c) => receiver.toUpperCase()),
        'trim' => QudsNativeFunction('trim', (p, n, c) => receiver.trim()),
        'trimLeft' =>
          QudsNativeFunction('trimLeft', (p, n, c) => receiver.trimLeft()),
        'trimRight' =>
          QudsNativeFunction('trimRight', (p, n, c) => receiver.trimRight()),
        'trimIndent' => QudsNativeFunction('trimIndent', (p, n, c) {
            final lines = receiver.replaceAll('\r\n', '\n').split('\n');
            if (lines.isNotEmpty && lines.first.trim().isEmpty) {
              lines.removeAt(0);
            }
            if (lines.isNotEmpty && lines.last.trim().isEmpty) {
              lines.removeLast();
            }
            int? minIndent;
            for (final line in lines) {
              if (line.trim().isEmpty) continue;
              final lead = line.length - line.trimLeft().length;
              if (minIndent == null || lead < minIndent) minIndent = lead;
            }
            final cut = minIndent ?? 0;
            return lines
                .map((l) => l.trim().isEmpty
                    ? ''
                    : (l.length >= cut ? l.substring(cut) : l.trimLeft()))
                .join('\n');
          }),
        'split' => QudsNativeFunction('split', (p, n, c) {
            final sep = p[0];
            if (sep is core.Pattern) return receiver.split(sep);
            return receiver.split('$sep');
          }),
        'contains' => QudsNativeFunction('contains', (p, n, c) {
            final pat = p[0];
            return receiver.contains(pat is core.Pattern ? pat : '$pat');
          }),
        'startsWith' => QudsNativeFunction('startsWith', (p, n, c) {
            final pat = p[0];
            return receiver.startsWith(pat is core.Pattern ? pat : '$pat');
          }),
        'endsWith' => QudsNativeFunction(
            'endsWith', (p, n, c) => receiver.endsWith('${p[0]}')),
        'indexOf' => QudsNativeFunction('indexOf', (p, n, c) {
            final pat = p[0];
            final start = p.length > 1 ? (p[1] as int) : 0;
            return receiver.indexOf(pat is core.Pattern ? pat : '$pat', start);
          }),
        'lastIndexOf' => QudsNativeFunction('lastIndexOf', (p, n, c) {
            final pat = p[0];
            return receiver.lastIndexOf(pat is core.Pattern ? pat : '$pat');
          }),
        'substring' => QudsNativeFunction('substring', (p, n, c) {
            final s = p[0] as int;
            final e = p.length > 1 ? p[1] as int? : null;
            return receiver.substring(s, e);
          }),
        'replaceAll' => QudsNativeFunction('replaceAll', (p, n, c) {
            final from = p[0];
            return receiver.replaceAll(
                from is core.Pattern ? from : '$from', '${p[1]}');
          }),
        'replaceFirst' => QudsNativeFunction('replaceFirst', (p, n, c) {
            final from = p[0];
            return receiver.replaceFirst(
                from is core.Pattern ? from : '$from', '${p[1]}');
          }),
        'padLeft' => QudsNativeFunction(
            'padLeft',
            (p, n, c) =>
                receiver.padLeft(p[0] as int, p.length > 1 ? '${p[1]}' : ' ')),
        'padRight' => QudsNativeFunction(
            'padRight',
            (p, n, c) =>
                receiver.padRight(p[0] as int, p.length > 1 ? '${p[1]}' : ' ')),
        'codeUnitAt' => QudsNativeFunction(
            'codeUnitAt', (p, n, c) => receiver.codeUnitAt(p[0] as int)),
        'compareTo' => QudsNativeFunction(
            'compareTo', (p, n, c) => receiver.compareTo('${p[0]}')),
        _ => _noMember,
      };
    }

    // num / int / double
    if (receiver is num) {
      return switch (name) {
        'isNaN' => receiver.isNaN,
        'isInfinite' => receiver.isInfinite,
        'isFinite' => receiver.isFinite,
        'isNegative' => receiver.isNegative,
        'sign' => receiver.sign,
        'isEven' => receiver is int ? receiver.isEven : _noMember,
        'isOdd' => receiver is int ? receiver.isOdd : _noMember,
        'bitLength' => receiver is int ? receiver.bitLength : _noMember,
        'abs' => QudsNativeFunction('abs', (p, n, c) => receiver.abs()),
        'floor' => QudsNativeFunction('floor', (p, n, c) => receiver.floor()),
        'floorToDouble' => QudsNativeFunction(
            'floorToDouble', (p, n, c) => receiver.floorToDouble()),
        'ceil' => QudsNativeFunction('ceil', (p, n, c) => receiver.ceil()),
        'ceilToDouble' => QudsNativeFunction(
            'ceilToDouble', (p, n, c) => receiver.ceilToDouble()),
        'round' => QudsNativeFunction('round', (p, n, c) => receiver.round()),
        'roundToDouble' => QudsNativeFunction(
            'roundToDouble', (p, n, c) => receiver.roundToDouble()),
        'truncate' =>
          QudsNativeFunction('truncate', (p, n, c) => receiver.truncate()),
        'truncateToDouble' => QudsNativeFunction(
            'truncateToDouble', (p, n, c) => receiver.truncateToDouble()),
        'remainder' => QudsNativeFunction(
            'remainder', (p, n, c) => receiver.remainder(p[0] as num)),
        'toDouble' =>
          QudsNativeFunction('toDouble', (p, n, c) => receiver.toDouble()),
        'toInt' => QudsNativeFunction('toInt', (p, n, c) => receiver.toInt()),
        'clamp' => QudsNativeFunction(
            'clamp', (p, n, c) => receiver.clamp(p[0] as num, p[1] as num)),
        'compareTo' => QudsNativeFunction(
            'compareTo', (p, n, c) => receiver.compareTo(p[0] as num)),
        'toStringAsFixed' => QudsNativeFunction('toStringAsFixed',
            (p, n, c) => receiver.toStringAsFixed(p[0] as int)),
        'toStringAsPrecision' => QudsNativeFunction('toStringAsPrecision',
            (p, n, c) => receiver.toStringAsPrecision(p[0] as int)),
        'toRadixString' => receiver is int
            ? QudsNativeFunction('toRadixString',
                (p, n, c) => receiver.toRadixString(p[0] as int))
            : _noMember,
        'gcd' => receiver is int
            ? QudsNativeFunction('gcd', (p, n, c) => receiver.gcd(p[0] as int))
            : _noMember,
        _ => _noMember,
      };
    }

    // BigInt
    if (receiver is BigInt) {
      return switch (name) {
        'isEven' => receiver.isEven,
        'isOdd' => receiver.isOdd,
        'isNegative' => receiver.isNegative,
        'sign' => receiver.sign,
        'bitLength' => receiver.bitLength,
        'abs' => QudsNativeFunction('abs', (p, n, c) => receiver.abs()),
        'toInt' => QudsNativeFunction('toInt', (p, n, c) => receiver.toInt()),
        'toDouble' =>
          QudsNativeFunction('toDouble', (p, n, c) => receiver.toDouble()),
        'pow' =>
          QudsNativeFunction('pow', (p, n, c) => receiver.pow(p[0] as int)),
        'gcd' =>
          QudsNativeFunction('gcd', (p, n, c) => receiver.gcd(p[0] as BigInt)),
        'modPow' => QudsNativeFunction('modPow',
            (p, n, c) => receiver.modPow(p[0] as BigInt, p[1] as BigInt)),
        'modInverse' => QudsNativeFunction(
            'modInverse', (p, n, c) => receiver.modInverse(p[0] as BigInt)),
        'compareTo' => QudsNativeFunction(
            'compareTo', (p, n, c) => receiver.compareTo(p[0] as BigInt)),
        'toRadixString' => QudsNativeFunction(
            'toRadixString', (p, n, c) => receiver.toRadixString(p[0] as int)),
        _ => _noMember,
      };
    }

    // List
    if (receiver is List) {
      final listMember = switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'first' => receiver.first,
        'last' => receiver.last,
        'firstOrNull' => receiver.isEmpty ? null : receiver.first,
        'lastOrNull' => receiver.isEmpty ? null : receiver.last,
        'reversed' => receiver.reversed.toList(),
        'add' => QudsNativeFunction('add', (p, n, c) {
            _requireMutation('List.add', span);
            receiver.add(_coerceForList(receiver, p[0]));
            _checkCollectionSize(receiver.length, span);
            return null;
          }),
        'addAll' => QudsNativeFunction('addAll', (p, n, c) {
            _requireMutation('List.addAll', span);
            final src = p[0] as Iterable;
            if (receiver is List<double>) {
              receiver.addAll(
                  src.map((e) => e is int ? e.toDouble() : e as double));
            } else {
              receiver.addAll(src);
            }
            _checkCollectionSize(receiver.length, span);
            return null;
          }),
        'insert' => QudsNativeFunction('insert', (p, n, c) {
            _requireMutation('List.insert', span);
            receiver.insert(p[0] as int, _coerceForList(receiver, p[1]));
            _checkCollectionSize(receiver.length, span);
            return null;
          }),
        'remove' => QudsNativeFunction('remove', (p, n, c) {
            _requireMutation('List.remove', span);
            return receiver.remove(p[0]);
          }),
        'removeAt' => QudsNativeFunction('removeAt', (p, n, c) {
            _requireMutation('List.removeAt', span);
            return receiver.removeAt(p[0] as int);
          }),
        'removeLast' => QudsNativeFunction('removeLast', (p, n, c) {
            _requireMutation('List.removeLast', span);
            return receiver.removeLast();
          }),
        'clear' => QudsNativeFunction('clear', (p, n, c) {
            _requireMutation('List.clear', span);
            receiver.clear();
            return null;
          }),
        'sublist' => QudsNativeFunction('sublist', (p, n, c) {
            final s = p[0] as int;
            final e = p.length > 1 ? p[1] as int? : null;
            return receiver.sublist(s, e);
          }),
        'indexOf' => QudsNativeFunction('indexOf', (p, n, c) {
            final start = p.length > 1 ? p[1] as int : 0;
            for (var i = start; i < receiver.length; i++) {
              if (qudsEquals(receiver[i], p[0])) return i;
            }
            return -1;
          }),
        'sort' => QudsNativeFunction('sort', (p, n, c) async {
            _requireMutation('List.sort', span);
            if (p.isEmpty) {
              receiver.sort((a, b) => _compare(a, b, span));
              return null;
            }
            // Custom comparator (async-safe merge sort)
            final cmp = p[0];
            final sorted = await _mergeSort(receiver.toList(), cmp, span);
            receiver
              ..clear()
              ..addAll(sorted);
            return null;
          }),
        'fillRange' => QudsNativeFunction('fillRange', (p, n, c) {
            _requireMutation('List.fillRange', span);
            receiver.fillRange(p[0] as int, p[1] as int,
                p.length > 2 ? _coerceForList(receiver, p[2]) : null);
            return null;
          }),
        'asMap' => QudsNativeFunction(
            'asMap', (p, n, c) => Map<int, Object?>.from(receiver.asMap())),
        _ => _noMember,
      };
      if (listMember != _noMember) return listMember;
    }

    // Set
    if (receiver is Set) {
      final setMember = switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'first' => receiver.first,
        'last' => receiver.last,
        'add' => QudsNativeFunction('add', (p, n, c) {
            _requireMutation('Set.add', span);
            final added = receiver.add(p[0]);
            _checkCollectionSize(receiver.length, span);
            return added;
          }),
        'addAll' => QudsNativeFunction('addAll', (p, n, c) {
            _requireMutation('Set.addAll', span);
            receiver.addAll(p[0] as Iterable);
            _checkCollectionSize(receiver.length, span);
            return null;
          }),
        'remove' => QudsNativeFunction('remove', (p, n, c) {
            _requireMutation('Set.remove', span);
            return receiver.remove(p[0]);
          }),
        'clear' => QudsNativeFunction('clear', (p, n, c) {
            _requireMutation('Set.clear', span);
            receiver.clear();
            return null;
          }),
        'union' => QudsNativeFunction(
            'union', (p, n, c) => receiver.union((p[0] as Iterable).toSet())),
        'intersection' => QudsNativeFunction('intersection',
            (p, n, c) => receiver.intersection((p[0] as Iterable).toSet())),
        'difference' => QudsNativeFunction('difference',
            (p, n, c) => receiver.difference((p[0] as Iterable).toSet())),
        _ => _noMember,
      };
      if (setMember != _noMember) return setMember;
    }

    final preStdlib =
        lookupStdlibInstanceMember(receiver, name, span, invokeCallable);
    if (preStdlib != null) return preStdlib;

    // Iterable common methods (List, Set, QudsRange, etc.)
    if (receiver is Iterable) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'first' => receiver.first,
        'last' => receiver.last,
        'toList' =>
          QudsNativeFunction('toList', (p, n, c) => receiver.toList()),
        'toSet' => QudsNativeFunction('toSet', (p, n, c) => receiver.toSet()),
        'contains' => QudsNativeFunction(
            'contains', (p, n, c) => receiver.any((e) => qudsEquals(e, p[0]))),
        'join' => QudsNativeFunction('join', (p, n, c) {
            final sep = p.isNotEmpty ? '${p[0]}' : '';
            final out = receiver.map(qudsFormatValue).join(sep);
            _checkStringLength(out.length, span);
            return out;
          }),
        'take' => QudsNativeFunction(
            'take', (p, n, c) => receiver.take(p[0] as int).toList()),
        'skip' => QudsNativeFunction(
            'skip', (p, n, c) => receiver.skip(p[0] as int).toList()),
        'map' => QudsNativeFunction('map', (p, n, c) async {
            final out = <Object?>[];
            for (final item in receiver) {
              out.add(await invokeCallable(p[0], [item], const {}, span));
            }
            return out;
          }),
        'where' => QudsNativeFunction('where', (p, n, c) async {
            final out = <Object?>[];
            for (final item in receiver) {
              final keep = await invokeCallable(p[0], [item], const {}, span);
              if (_expectBool(keep, span)) out.add(item);
            }
            return out;
          }),
        'any' => QudsNativeFunction('any', (p, n, c) async {
            for (final item in receiver) {
              if (_expectBool(
                  await invokeCallable(p[0], [item], const {}, span), span)) {
                return true;
              }
            }
            return false;
          }),
        'every' => QudsNativeFunction('every', (p, n, c) async {
            for (final item in receiver) {
              if (!_expectBool(
                  await invokeCallable(p[0], [item], const {}, span), span)) {
                return false;
              }
            }
            return true;
          }),
        'fold' => QudsNativeFunction('fold', (p, n, c) async {
            var acc = p[0];
            for (final item in receiver) {
              acc = await invokeCallable(p[1], [acc, item], const {}, span);
            }
            return acc;
          }),
        'reduce' => QudsNativeFunction('reduce', (p, n, c) async {
            final it = receiver.iterator;
            if (!it.moveNext()) {
              throw QudsRuntimeException(
                  'Cannot reduce an empty collection.', span);
            }
            var acc = it.current;
            while (it.moveNext()) {
              acc =
                  await invokeCallable(p[0], [acc, it.current], const {}, span);
            }
            return acc;
          }),
        'forEach' => QudsNativeFunction('forEach', (p, n, c) async {
            for (final item in receiver) {
              await invokeCallable(p[0], [item], const {}, span);
            }
            return null;
          }),
        'expand' => QudsNativeFunction('expand', (p, n, c) async {
            final out = <Object?>[];
            for (final item in receiver) {
              final sub = await invokeCallable(p[0], [item], const {}, span);
              if (sub is Iterable) out.addAll(sub);
            }
            return out;
          }),
        _ => _noMember,
      };
    }

    // Map
    if (receiver is Map) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'keys' => receiver.keys.toList(),
        'values' => receiver.values.toList(),
        'entries' => receiver.entries.toList(),
        'containsKey' => QudsNativeFunction(
            'containsKey', (p, n, c) => receiver.containsKey(p[0])),
        'containsValue' => QudsNativeFunction('containsValue',
            (p, n, c) => receiver.values.any((v) => qudsEquals(v, p[0]))),
        'remove' => QudsNativeFunction('remove', (p, n, c) {
            _requireMutation('Map.remove', span);
            return receiver.remove(p[0]);
          }),
        'clear' => QudsNativeFunction('clear', (p, n, c) {
            _requireMutation('Map.clear', span);
            receiver.clear();
            return null;
          }),
        'addAll' => QudsNativeFunction('addAll', (p, n, c) {
            _requireMutation('Map.addAll', span);
            receiver.addAll(p[0] as Map);
            _checkCollectionSize(receiver.length, span);
            return null;
          }),
        'putIfAbsent' => QudsNativeFunction('putIfAbsent', (p, n, c) async {
            _requireMutation('Map.putIfAbsent', span);
            if (receiver.containsKey(p[0])) return receiver[p[0]];
            final v = await invokeCallable(p[1], const [], const {}, span);
            receiver[p[0]] = v;
            return v;
          }),
        _ => _noMember,
      };
    }

    // MapEntry
    if (receiver is MapEntry) {
      return switch (name) {
        'key' => receiver.key,
        'value' => receiver.value,
        _ => _noMember,
      };
    }

    // Duration
    if (receiver is Duration) {
      return switch (name) {
        'inMicroseconds' => receiver.inMicroseconds,
        'inMilliseconds' => receiver.inMilliseconds,
        'inSeconds' => receiver.inSeconds,
        'inMinutes' => receiver.inMinutes,
        'inHours' => receiver.inHours,
        'inDays' => receiver.inDays,
        'isNegative' => receiver.isNegative,
        'abs' => QudsNativeFunction('abs', (p, n, c) => receiver.abs()),
        _ => _noMember,
      };
    }

    // DateTime
    if (receiver is DateTime) {
      return switch (name) {
        'year' => receiver.year,
        'month' => receiver.month,
        'day' => receiver.day,
        'hour' => receiver.hour,
        'minute' => receiver.minute,
        'second' => receiver.second,
        'millisecond' => receiver.millisecond,
        'microsecond' => receiver.microsecond,
        'weekday' => receiver.weekday,
        'isUtc' => receiver.isUtc,
        'millisecondsSinceEpoch' => receiver.millisecondsSinceEpoch,
        'microsecondsSinceEpoch' => receiver.microsecondsSinceEpoch,
        'toIso8601String' => QudsNativeFunction(
            'toIso8601String', (p, n, c) => receiver.toIso8601String()),
        'toUtc' => QudsNativeFunction('toUtc', (p, n, c) => receiver.toUtc()),
        'toLocal' =>
          QudsNativeFunction('toLocal', (p, n, c) => receiver.toLocal()),
        'add' => QudsNativeFunction(
            'add', (p, n, c) => receiver.add(p[0] as Duration)),
        'subtract' => QudsNativeFunction(
            'subtract', (p, n, c) => receiver.subtract(p[0] as Duration)),
        'difference' => QudsNativeFunction(
            'difference', (p, n, c) => receiver.difference(p[0] as DateTime)),
        'isBefore' => QudsNativeFunction(
            'isBefore', (p, n, c) => receiver.isBefore(p[0] as DateTime)),
        'isAfter' => QudsNativeFunction(
            'isAfter', (p, n, c) => receiver.isAfter(p[0] as DateTime)),
        _ => _noMember,
      };
    }

    // RegExp
    if (receiver is RegExp) {
      return switch (name) {
        'pattern' => receiver.pattern,
        'hasMatch' => QudsNativeFunction(
            'hasMatch', (p, n, c) => receiver.hasMatch('${p[0]}')),
        'firstMatch' => QudsNativeFunction(
            'firstMatch', (p, n, c) => receiver.firstMatch('${p[0]}')),
        'allMatches' => QudsNativeFunction(
            'allMatches', (p, n, c) => receiver.allMatches('${p[0]}').toList()),
        'stringMatch' => QudsNativeFunction(
            'stringMatch', (p, n, c) => receiver.stringMatch('${p[0]}')),
        _ => _noMember,
      };
    }

    if (receiver is RegExpMatch) {
      return switch (name) {
        'input' => receiver.input,
        'pattern' => receiver.pattern,
        'start' => receiver.start,
        'end' => receiver.end,
        'groupCount' => receiver.groupCount,
        'groupNames' => receiver.groupNames.toList(),
        'group' =>
          QudsNativeFunction('group', (p, n, c) => receiver.group(p[0] as int)),
        'namedGroup' => QudsNativeFunction(
            'namedGroup', (p, n, c) => receiver.namedGroup('${p[0]}')),
        'groups' => QudsNativeFunction(
            'groups',
            (p, n, c) =>
                receiver.groups((p[0] as Iterable).cast<int>().toList())),
        _ => _noMember,
      };
    }

    // StringBuffer
    if (receiver is StringBuffer) {
      return switch (name) {
        'length' => receiver.length,
        'isEmpty' => receiver.isEmpty,
        'isNotEmpty' => receiver.isNotEmpty,
        'write' => QudsNativeFunction('write', (p, n, c) {
            receiver.write(qudsFormatValue(p[0]));
            _checkStringLength(receiver.length, span);
            return null;
          }),
        'writeln' => QudsNativeFunction('writeln', (p, n, c) {
            receiver.writeln(p.isEmpty ? '' : qudsFormatValue(p[0]));
            _checkStringLength(receiver.length, span);
            return null;
          }),
        'clear' => QudsNativeFunction('clear', (p, n, c) {
            receiver.clear();
            return null;
          }),
        _ => _noMember,
      };
    }

    // Completer
    if (receiver is Completer) {
      return switch (name) {
        'future' => QudsFuture(receiver.future),
        'isCompleted' => receiver.isCompleted,
        'complete' => QudsNativeFunction('complete', (p, n, c) {
            if (!receiver.isCompleted) {
              final val = p.isEmpty ? null : p[0];
              receiver.complete(val is QudsFuture ? val.future : val);
            }
            return null;
          }),
        'completeError' => QudsNativeFunction('completeError', (p, n, c) {
            if (!receiver.isCompleted) {
              receiver.completeError(p[0]!);
            }
            return null;
          }),
        _ => _noMember,
      };
    }

    // Timer
    if (receiver is Timer) {
      return switch (name) {
        'isActive' => receiver.isActive,
        'tick' => receiver.tick,
        'cancel' => QudsNativeFunction('cancel', (p, n, c) {
            receiver.cancel();
            return null;
          }),
        _ => _noMember,
      };
    }

    // QudsFuture / Future
    if (receiver is QudsFuture || receiver is Future) {
      final fut = receiver is QudsFuture ? receiver.future : receiver as Future;
      return switch (name) {
        'then' => QudsNativeFunction('then', (p, n, c) {
            return QudsFuture(fut.then(
              (v) => invokeCallable(p[0], [v], const {}, span),
              onError: n['onError'] != null
                  ? (Object e) =>
                      invokeCallable(n['onError'], [e], const {}, span)
                  : null,
            ));
          }),
        'catchError' => QudsNativeFunction('catchError', (p, n, c) {
            return QudsFuture(fut.catchError(
                (Object e) => invokeCallable(p[0], [e], const {}, span)));
          }),
        'whenComplete' => QudsNativeFunction('whenComplete', (p, n, c) {
            return QudsFuture(fut.whenComplete(
                () => invokeCallable(p[0], const [], const {}, span)));
          }),
        _ => _noMember,
      };
    }

    final stdlibMember =
        lookupStdlibInstanceMember(receiver, name, span, invokeCallable);
    if (stdlibMember != null) return stdlibMember;

    return _noMember;
  }
}
