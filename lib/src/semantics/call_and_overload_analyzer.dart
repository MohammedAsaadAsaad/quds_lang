part of '../semantics.dart';

mixin _CallAndOverloadAnalyzer on _AnalyzerBase {
  String call(CallExpression node,
      {Expression? calleeOverride, List<String>? explicitMethodTypes}) {
    final callee = calleeOverride ?? node.callee;
    if (callee is TypeApplication) return callApplied(node, callee);
    if (callee is Identifier && model.units.containsKey(callee.name)) {
      final unit = model.units[callee.name]!;
      final sym = _scope.lookup(callee.name);
      if (sym != null) model.references[callee] = sym;
      if (node.arguments.length != 1 || node.arguments.single.name != null) {
        error(
            'E300',
            '${unit.name}(value) expects a single positional ${unit.underlyingType} argument',
            node);
      }
      final argExpr = node.arguments.single.value;
      final argType = expression(argExpr);
      final ok = unit.isInt
          ? argType == 'int'
          : (argType == 'int' || argType == 'double' || argType == 'num');
      if (!ok) {
        error(
            'E300',
            '${unit.name}(...) expects ${unit.isInt ? 'int' : 'num'}, got $argType',
            argExpr);
      }
      model.unitCalls[node] = (unit: unit, scale: null);
      return unit.name;
    }
    if (callee is MemberAccess && callee.object is Identifier) {
      final unitName = (callee.object as Identifier).name;
      final unit = model.units[unitName];
      if (unit != null) {
        final sym = _scope.lookup(unitName);
        if (sym != null) model.references[callee.object] = sym;
        model.types[callee.object] = unit.name;
        if (!unit.factors.containsKey(callee.name)) {
          error('E300', 'Unknown scale "${callee.name}" on unit ${unit.name}',
              callee);
        }
        if (node.arguments.length != 1 || node.arguments.single.name != null) {
          error(
              'E300',
              '${unit.name}.${callee.name}(value) expects a single positional ${unit.underlyingType} argument',
              node);
        }
        final argExpr = node.arguments.single.value;
        final argType = expression(argExpr);
        final ok = unit.isInt
            ? argType == 'int'
            : (argType == 'int' || argType == 'double' || argType == 'num');
        if (!ok) {
          error(
              'E300',
              '${unit.name}.${callee.name}(...) expects ${unit.isInt ? 'int' : 'num'}, got $argType',
              argExpr);
        }
        model.unitCalls[node] = (unit: unit, scale: callee.name);
        model.references[callee] = Symbol(callee.name, callee.name, unit.name);
        return unit.name;
      }
      final bij = model.bijections[unitName];
      if (bij != null) {
        final sym = _scope.lookup(unitName);
        if (sym != null) model.references[callee.object] = sym;
        model.types[callee.object] = bij.name;
        String? expectedArg;
        String? returnType;
        if (callee.name == 'containsLeft') {
          expectedArg = bij.leftType;
          returnType = 'bool';
        } else if (callee.name == 'containsRight') {
          expectedArg = bij.rightType;
          returnType = 'bool';
        } else if (bij.toRightAccessor != null &&
            callee.name == bij.toRightAccessor) {
          expectedArg = bij.leftType;
          returnType = nullableType(bij.rightType);
        } else if (bij.toLeftAccessor != null &&
            callee.name == bij.toLeftAccessor) {
          expectedArg = bij.rightType;
          returnType = nullableType(bij.leftType);
        }
        if (expectedArg == null || returnType == null) {
          error(
              'E300',
              'Unknown method "${callee.name}" on bijection ${bij.name}',
              callee);
        }
        if (node.arguments.length != 1 || node.arguments.single.name != null) {
          error(
              'E300',
              '${bij.name}.${callee.name}(...) expects a single positional $expectedArg argument',
              node);
        }
        final argType = expression(node.arguments.single.value);
        if (!compatible(argType, expectedArg)) {
          error(
              'E300',
              '${bij.name}.${callee.name}(...) expects $expectedArg, got $argType',
              node.arguments.single.value);
        }
        model.references[callee] =
            Symbol(callee.name, callee.name, '($expectedArg) -> $returnType');
        return returnType;
      }
      final flagsInfo = model.flags[unitName];
      if (flagsInfo != null) {
        final sym = _scope.lookup(unitName);
        if (sym != null) model.references[callee.object] = sym;
        model.types[callee.object] = flagsInfo.name;
        if (callee.name == 'fromNames') {
          if (node.arguments.length != 1 ||
              node.arguments.single.name != null) {
            error(
                'E300',
                '${flagsInfo.name}.fromNames(names) expects a single List<String> argument',
                node);
          }
          final argType = expression(node.arguments.single.value);
          if (!compatible(argType, 'List<String>')) {
            error(
                'E300',
                '${flagsInfo.name}.fromNames(...) expects List<String>, got $argType',
                node.arguments.single.value);
          }
          model.references[callee] = Symbol(
              'fromNames', 'fromNames', '(List<String>) -> ${flagsInfo.name}');
          return flagsInfo.name;
        }
        error(
            'E300',
            'Unknown static method "${callee.name}" on flags ${flagsInfo.name}',
            callee);
      }
      final owner = _scope.lookup(unitName);
      if (owner?.namespace != null) {
        return _callPrefixed(node, callee, owner!);
      }
      if (owner?.nativeTop?.isType == true &&
          _nativeShape(owner!.type)?.members.containsKey(callee.name) == true) {
        model.references[callee.object] = owner;
        fail('Instance member ${callee.name} is used on the type', callee);
      }
      final type = owner?.classDeclaration;
      final named = type?.constructors
          .where((constructor) => constructor.name == callee.name)
          .toList();
      if (type != null && named != null && named.isNotEmpty) {
        model.references[callee.object as Identifier] = owner!;
        model.types[callee.object] = owner.type;
        final home = model.libraryOf[type] ?? '';
        if (callee.name.startsWith('_') &&
            home.isNotEmpty &&
            home != _activeLibrary) {
          error('E204', 'Private constructor is not accessible', callee);
        }
        final returned = _finishConstruct(node, type,
            _ctorParameters(type, named.first), const [], named.first);
        final function = model.references[node.callee]?.function;
        model.references[callee] =
            Symbol(callee.name, callee.name, returned).withFunction(function);
        return returned;
      }
    }
    if (callee is MemberAccess && callee.object is TypeApplication) {
      final applied = callee.object as TypeApplication;
      Symbol? owner;
      if (applied.callee is Identifier) {
        owner = _scope.lookup((applied.callee as Identifier).name);
      } else if (applied.callee is MemberAccess &&
          (applied.callee as MemberAccess).object is Identifier) {
        final member = applied.callee as MemberAccess;
        final prefix = _scope.lookup((member.object as Identifier).name);
        if (prefix?.namespace != null) {
          model.references[member.object] = prefix!;
          model.types[member.object] = 'prefix';
          owner = prefix.namespace![member.name];
        }
      }
      if (owner != null && owner.nativeTop?.isType == true) {
        _touch(owner);
        model.references[applied.callee] = owner;
        model.references[applied] = owner;
        model.types[applied] = owner.type;
        final nested = owner.namespace?[callee.name];
        if (nested != null &&
            (nested.callable || nested.parameterTypes.isNotEmpty)) {
          model.references[callee] = nested;
          return _nativeCall(node, nested, explicitTypes: applied.arguments);
        }
        if (_nativeShape(owner.type)?.members.containsKey(callee.name) ==
            true) {
          fail('Instance member ${callee.name} is used on the type', callee);
        }
      }
      if (owner?.classDeclaration != null) {
        final type = owner!.classDeclaration!;
        final named = type.constructors
            .where((constructor) => constructor.name == callee.name)
            .toList();
        if (named.isNotEmpty) {
          _touch(owner);
          model.references[applied.callee] = owner;
          model.references[applied] = owner;
          model.types[applied] = owner.type;
          final home = model.libraryOf[type] ?? '';
          if (callee.name.startsWith('_') &&
              home.isNotEmpty &&
              home != _activeLibrary) {
            error('E204', 'Private constructor is not accessible', callee);
          }
          final returned = _finishConstruct(
              node,
              type,
              _ctorParameters(type, named.first),
              applied.arguments,
              named.first);
          final function = model.references[node.callee]?.function;
          final qualified = _qualifyType(owner.dartName, returned, type.name);
          model.references[callee] = Symbol(callee.name, callee.name, qualified)
              .withFunction(function);
          return qualified;
        }
      }
    }
    if (callee is MemberAccess) {
      final rawObject = expression(callee.object);
      final nested = model.references[callee.object]?.namespace?[callee.name];
      final owner = model.references[callee.object];
      final constructorOwner = owner?.classDeclaration;
      final namedConstructor = constructorOwner?.constructors
          .where((c) => c.name == callee.name)
          .firstOrNull;
      if (constructorOwner != null && namedConstructor != null) {
        final home = model.libraryOf[constructorOwner] ?? '';
        if (callee.name.startsWith('_') &&
            home.isNotEmpty &&
            home != _activeLibrary) {
          error('E204', 'Private constructor is not accessible', callee);
        }
        final returned = _finishConstruct(
            node,
            constructorOwner,
            _ctorParameters(constructorOwner, namedConstructor),
            const [],
            namedConstructor);
        final function = model.references[node.callee]?.function;
        final qualified =
            _qualifyType(owner!.dartName, returned, constructorOwner.name);
        model.references[callee] =
            Symbol(callee.name, callee.name, qualified).withFunction(function);
        return qualified;
      }
      if (nested != null && owner?.type != 'prefix') {
        model.references[callee] = nested;
        if (nested.parameterTypes.isNotEmpty || nested.callable) {
          return externalCall(node, nested);
        }
      }
      if (callee.name == 'copyWith') {
        final objectType = unwrap(rawObject.startsWith('readonly ')
            ? rawObject.substring(9)
            : rawObject);
        final declaration = _typeSymbol(objectType)?.classDeclaration;
        if (declaration != null &&
            (declaration.kind == 'value' ||
                declaration.modifiers.contains('value'))) {
          for (final argument in node.arguments) {
            if (argument.name == null) {
              fail('copyWith arguments are named', argument);
            }
            final fields = _fieldsOf(declaration)
                .where((field) => field.name == argument.name);
            if (fields.isEmpty) {
              fail('Unknown argument: ${argument.name}', argument);
            }
            if (argument.value is Identifier &&
                (argument.value as Identifier).name == 'missing') {
              continue;
            }
            final savedCopyExpected = _expected;
            _expected = fields.first.type;
            final String value;
            try {
              value = expression(argument.value);
            } finally {
              _expected = savedCopyExpected;
            }
            if (!compatible(value, fields.first.type)) {
              fail(
                  'Argument type $value is incompatible with ${fields.first.type}',
                  argument);
            }
          }
          model.references[callee] =
              Symbol('copyWith', 'copyWith', declaration.name);
          return _readonlyView(rawObject, objectType);
        }
      }
      final objectTypeRaw = rawObject.startsWith('readonly ')
          ? rawObject.substring(9)
          : rawObject;
      final nullableExtension = isNullableType(objectTypeRaw) &&
          !callee.nullAware &&
          _extensions(objectTypeRaw, callee.name).isNotEmpty;
      if (isNullableType(objectTypeRaw) &&
          !callee.nullAware &&
          !nullableExtension) {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            callee);
      }
      if (rawObject.startsWith('readonly ') &&
          _mutating.contains(callee.name)) {
        error('E307', 'A readonly reference cannot be mutated', callee);
      }
      final rawObjType =
          nullableExtension ? objectTypeRaw : unwrap(objectTypeRaw);
      final objectType =
          model.literalUnions[rawObjType]?.baseType ?? rawObjType;
      if (rawObject.startsWith('readonly ') && _typedStorage(objectType)) {
        final name = callee.name;
        final shape = _nativeShape(objectType)!;
        final safe = shape.listElement != null
            ? !_mutating.contains(name) &&
                !const {'setRange', 'setInt8', 'setUint8'}.contains(name)
            : name.startsWith('get') || name.startsWith('as');
        if (!safe) {
          error('E307', 'A readonly reference cannot be mutated', callee);
        }
      }

      final eventPayload = _eventPayload(objectType);
      if (eventPayload != null) {
        if (callee.name != 'add') {
          fail('No method ${callee.name} on an event', callee);
        }
        if (node.arguments.length != 1) fail('add expects one handler', node);
        final savedExpected = _expected;
        _expected = eventPayload;
        final argument = expression(node.arguments.single.value);
        _expected = savedExpected;
        if (!compatible(argument, eventPayload)) {
          fail('Argument type $argument is incompatible with $eventPayload',
              node.arguments.single);
        }
        model.references[callee] = Symbol('add', 'add', 'void');
        model.argumentOrder[node] = [0];
        return 'void';
      }
      final flagsTypeInfo = model.flags[objectType];
      if (flagsTypeInfo != null) {
        final nullResult = callee.nullAware || isNullableType(objectTypeRaw);
        if (callee.name == 'contains') {
          if (node.arguments.length != 1 ||
              node.arguments.single.name != null) {
            error(
                'E300',
                '${flagsTypeInfo.name}.contains(flag) expects one ${flagsTypeInfo.name} argument',
                node);
          }
          final argType = expression(node.arguments.single.value);
          if (!compatible(argType, flagsTypeInfo.name)) {
            error(
                'E300',
                '${flagsTypeInfo.name}.contains expects ${flagsTypeInfo.name}, got $argType',
                node.arguments.single.value);
          }
          model.references[callee] =
              Symbol('contains', 'contains', '(${flagsTypeInfo.name}) -> bool');
          model.argumentOrder[node] = [0];
          return nullResult ? 'bool?' : 'bool';
        }
        if (callee.name == 'toString') {
          if (node.arguments.isNotEmpty) {
            error('E300', '${flagsTypeInfo.name}.toString() takes no arguments',
                node);
          }
          model.references[callee] =
              Symbol('toString', 'toString', '() -> String');
          model.argumentOrder[node] = const [];
          return nullResult ? 'String?' : 'String';
        }
        error('E300', 'No method ${callee.name} on $objectType', callee);
      }
      if (objectType.startsWith('QudsRegex<') && objectType.endsWith('>')) {
        final inner = objectType.substring(10, objectType.length - 1).trim();
        final nullResult = callee.nullAware || isNullableType(objectTypeRaw);
        List<String>? paramTypes;
        String? returnType;
        switch (callee.name) {
          case 'matches' || 'exactMatch':
            paramTypes = const ['String'];
            returnType = 'bool';
          case 'parse':
            paramTypes = const ['String'];
            returnType = nullableType(inner);
          case 'parseAll':
            paramTypes = const ['String'];
            returnType = 'List<$inner>';
          case 'replaceAll' || 'replaceFirst':
            paramTypes = const ['String', 'String'];
            returnType = 'String';
          case 'split':
            paramTypes = const ['String'];
            returnType = 'List<String>';
          case 'toString':
            paramTypes = const [];
            returnType = 'String';
        }
        if (paramTypes == null || returnType == null) {
          error('E300', 'No method ${callee.name} on $objectType', callee);
        }
        if (node.arguments.length != paramTypes.length ||
            node.arguments.any((a) => a.name != null)) {
          error(
              'E300',
              '$objectType.${callee.name} expects ${paramTypes.length} positional argument(s)',
              node);
        }
        for (var i = 0; i < paramTypes.length; i++) {
          final argExpr = node.arguments[i].value;
          final savedExp = _expected;
          _expected = paramTypes[i];
          final argType = expression(argExpr);
          _expected = savedExp;
          if (!compatible(argType, paramTypes[i])) {
            error(
                'E300',
                'Argument type $argType is incompatible with ${paramTypes[i]}',
                node.arguments[i]);
          }
        }
        final finalRet = nullResult ? nullableType(returnType) : returnType;
        model.references[callee] = Symbol(callee.name, callee.name,
            '(${paramTypes.join(', ')}) -> $returnType');
        model.argumentOrder[node] = List.generate(paramTypes.length, (i) => i);
        return _readonlyView(rawObject, finalRet);
      }
      if (objectType == 'dynamic') {
        if (rawObject.startsWith('readonly ') && callee.name != 'toString') {
          error(
              'E307',
              'A readonly dynamic reference cannot call an unclassified method',
              callee);
        }
        return _passExternal(
            node, Symbol(callee.name, callee.name, 'dynamic', external: true));
      }
      final boundLook = _typeBounds[objectType] ?? objectType;
      String effectiveObjectType = boundLook;
      ClassDeclaration? declaration;
      if (boundLook.contains(' & ')) {
        final parts = boundLook.split(' & ').map((p) => p.trim()).toList();
        for (final part in parts) {
          final partDecl = _typeSymbol(_genericHead(part))?.classDeclaration;
          if (partDecl != null && _methods(partDecl, callee.name).isNotEmpty) {
            declaration = partDecl;
            effectiveObjectType = part;
            if (part != parts.first) {
              model.intersectionCasts[callee] = part;
            }
            break;
          }
        }
      } else {
        declaration = _typeSymbol(_genericHead(boundLook))?.classDeclaration;
      }
      final onType = _isTypeReference(callee.object);
      final visible = declaration == null
          ? const <FunctionDeclaration>[]
          : _methods(declaration, callee.name);
      if (visible.isNotEmpty &&
          visible.every((method) => method.isStatic != onType)) {
        fail(
            visible.first.isStatic
                ? 'Static member ${callee.name} is used on an instance'
                : 'Instance member ${callee.name} is used on the type',
            callee);
      }
      final candidates =
          visible.where((method) => method.isStatic == onType).toList();
      final function = candidates.length > 1
          ? _selectOverload(node, candidates, callee.name,
              substitutionFor: (method) => _methodClassSubstitution(
                  effectiveObjectType, method, declaration!))
          : (candidates.isEmpty ? null : candidates.single);
      final resolved = function ??
          () {
            final found = _extensions(objectType, callee.name);
            if (found.length > 1) {
              error(
                  'E205',
                  'Two extensions define ${callee.name} and neither is more specific',
                  callee);
            }
            return found.isEmpty ? null : found.single;
          }();
      if (resolved == null) {
        if (explicitMethodTypes != null) {
          final native = _dartCall(effectiveObjectType, callee.name, node,
              explicitTypes: explicitMethodTypes);
          if (native != null) {
            if (rawObject.startsWith('readonly ')) {
              error(
                  'E307',
                  'A readonly reference cannot call an unclassified Dart method',
                  callee);
            }
            return native;
          }
          error(
              'E910',
              'No supported generic native signature for ${callee.name}',
              callee);
        }
        if (_typedStorage(effectiveObjectType) &&
            _sdkMember(effectiveObjectType, callee.name) != null) {
          final result = _dartCall(effectiveObjectType, callee.name, node);
          if (result != null) {
            return rawObject.startsWith('readonly ') &&
                    callee.name.startsWith('as')
                ? _readonlyView(rawObject, result)
                : result;
          }
        }
        final builtin = _collectionCall(effectiveObjectType, callee.name, node,
            readonly: rawObject.startsWith('readonly '));
        if (builtin != null) return builtin;
        final number = _numberCall(effectiveObjectType, callee.name, node);
        if (number != null) return number;
        if (rawObject.startsWith('readonly ') &&
            !_typedStorage(effectiveObjectType) &&
            callee.name != 'toString') {
          error(
              'E307',
              'A readonly reference cannot call an unclassified Dart method',
              callee);
        }
        final dartCall = _dartCall(effectiveObjectType, callee.name, node);
        if (dartCall != null) {
          if (rawObject.startsWith('readonly ') &&
              _typedStorage(objectType) &&
              (callee.name.startsWith('as') || callee.name == 'sublistView')) {
            return _readonlyView(rawObject, dartCall);
          }
          return dartCall;
        }
        String? callableFieldType;
        Symbol? callableSymbol;
        if (declaration != null) {
          final found = memberType(objectType, callee.name);
          if (found != null) {
            callableFieldType = found;
            callableSymbol = Symbol(
                callee.name, _dartMember(objectType, callee.name), found);
          }
        } else {
          final sdkGetter = _sdkMember(objectType, callee.name);
          if (sdkGetter != null && sdkGetter.getter) {
            callableFieldType = sdkGetter.type;
            callableSymbol = _dartMemberSymbol(sdkGetter, sdkGetter.type);
          }
        }
        if (callableFieldType != null && callableSymbol != null) {
          final resolvedField = _resolveType(unwrap(callableFieldType));
          if (functionTypeParts(nonNullableType(resolvedField)) != null ||
              genericFunctionTypeParts(nonNullableType(resolvedField)) !=
                  null) {
            if (declaration != null) {
              _checkMember(declaration, callee.name, callee);
            }
            if (isNullableType(resolvedField)) {
              error(
                'E308',
                'A nullable value is used where a non-null value is required',
                callee,
              );
            }
            model.references[callee] = callableSymbol;
            final result =
                _functionValueCall(node, nonNullableType(resolvedField));
            return callee.nullAware || isNullableType(rawObject)
                ? nullableType(result)
                : result;
          }
          final invoked = _callOnType(resolvedField);
          if (invoked != null) {
            if (declaration != null) {
              _checkMember(declaration, callee.name, callee);
            }
            model.references[callee] = callableSymbol;
            final result = _applyCallMethod(node, resolvedField, invoked);
            return callee.nullAware || isNullableType(rawObject)
                ? nullableType(result)
                : result;
          }
        }
        fail(
            _hinted('No method ${callee.name} on $objectType', callee.name,
                _memberCandidates(objectType)),
            callee);
      }
      if (function != null && declaration != null) {
        _checkMember(declaration, callee.name, callee);
      }
      if (resolved.isStatic != _isTypeReference(callee.object)) {
        fail(
            resolved.isStatic
                ? 'Static member ${callee.name} is used on an instance'
                : 'Instance member ${callee.name} is used on the type',
            callee);
      }
      if (rawObject.startsWith('readonly ') && !isReadonlyMethod(resolved)) {
        error('E307', 'A readonly reference may only call readonly methods',
            callee);
      }
      final functionResolved = resolved;
      model.references[callee] = model.declarations[functionResolved]!;
      _touch(model.references[callee]!);
      final methodOwner = _methodReceiver(objectType, functionResolved);
      final ownerDeclaration = methodOwner?.$2 ?? declaration;
      if (functionResolved.isStatic &&
          declaration != null &&
          ownerDeclaration != null &&
          ownerDeclaration != declaration) {
        model.staticValueOwners[callee] = _genericHead(methodOwner!.$1);
      }
      final classArguments = {
        ..._genericSubstitution(
            methodOwner?.$1 ?? objectType, ownerDeclaration),
        ..._extensionSubstitution(objectType, functionResolved)
      }..removeWhere((key, _) =>
          functionResolved.typeParameters.any((p) => p.name == key));
      if (model.declarations[functionResolved]!.type == '<infer>' &&
          ownerDeclaration != null &&
          !_checking.contains(functionResolved)) {
        analyzeMethod(ownerDeclaration, functionResolved);
      }
      String specialize(String type) => _selfType(
          _substitute(
              _qualifiedMethodType(type, ownerDeclaration, functionResolved),
              classArguments),
          declaration,
          objectType);
      final methodBounds = {
        for (final parameter in functionResolved.typeParameters)
          if (parameter.bound != null)
            parameter.name: specialize(parameter.bound!)
      };
      final methodArguments = explicitMethodTypes == null
          ? const <String, String>{}
          : _checkTypeArguments(functionResolved.name,
              functionResolved.typeParameters, explicitMethodTypes, node,
              bounds: methodBounds);
      final parameters = [
        for (final parameter in functionResolved.parameters)
          Parameter(
              parameter.name,
              _substitute(specialize(parameter.type), methodArguments),
              parameter.mutable,
              parameter.span,
              kind: parameter.kind,
              defaultValue: parameter.defaultValue,
              variadic: parameter.variadic,
              initializing: parameter.initializing)
      ];
      model.references[node.callee] = model.references[callee]!;
      final result = applyArguments(node, parameters, functionResolved,
          typeArguments: methodArguments,
          defaultSubstitution: {...classArguments, ...methodArguments},
          parameterBounds: methodBounds,
          declaredReturnType:
              specialize(model.declarations[functionResolved]!.type));
      return callee.nullAware && result != 'void'
          ? nullableType(result)
          : result;
    }
    if (callee is! Identifier) {
      final type = expression(callee);
      final invoked = _callOnType(type);
      if (invoked != null) return _applyCallMethod(node, type, invoked);
      if (isNullableType(type)) {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            callee);
      }
      if (functionTypeParts(type) == null &&
          genericFunctionTypeParts(type) == null) {
        fail('Value is not callable', callee);
      }
      return _functionValueCall(node, type);
    }
    Symbol? localSymbol;
    for (_Scope? cur = _scope;
        cur != null &&
            !identical(cur, _global) &&
            !identical(cur, _core) &&
            !identical(cur.parent, _core);
        cur = cur.parent) {
      final hit = cur.symbols[callee.name];
      if (hit != null) {
        localSymbol = hit;
        break;
      }
    }
    final symbol = localSymbol ?? _scope.lookup(callee.name);
    if (localSymbol == null && _thisType != null) {
      final declaration = _global.symbols[_thisType!]?.classDeclaration;
      final candidates = declaration == null
          ? const <FunctionDeclaration>[]
          : _methods(declaration, callee.name)
              .where((method) => !method.isStatic)
              .toList();
      final method = candidates.length > 1
          ? _selectOverload(node, candidates, callee.name,
              substitutionFor: (item) =>
                  _methodClassSubstitution(_thisType!, item, declaration!))
          : (candidates.isEmpty ? null : candidates.single);
      final extensions = method == null && symbol == null
          ? _extensions(_thisType!, callee.name)
          : <FunctionDeclaration>[];
      final resolved =
          method ?? (extensions.length == 1 ? extensions.single : null);
      if (extensions.length > 1) {
        error('E205', 'Two extensions define ${callee.name}', callee);
      }
      if (resolved != null) {
        if (resolved.isStatic) {
          fail('Static member ${callee.name} is used on an instance', callee);
        }
        if (_readonlyMethod && !isReadonlyMethod(resolved)) {
          error('E307', 'A readonly method may only read this', callee);
        }
        model.implicitThis.add(callee);
        model.references[callee] = model.declarations[resolved]!;
        return applyArguments(node, resolved.parameters, resolved);
      }
      if (symbol == null) {
        final fieldType = memberType(_thisType!, callee.name);
        if (fieldType != null) {
          final resolvedField = _resolveType(unwrap(fieldType));
          if (functionTypeParts(nonNullableType(resolvedField)) != null ||
              genericFunctionTypeParts(nonNullableType(resolvedField)) !=
                  null) {
            if (isNullableType(resolvedField)) {
              error(
                'E308',
                'A nullable value is used where a non-null value is required',
                callee,
              );
            }
            model.implicitThis.add(callee);
            model.references[callee] = Symbol(
              callee.name,
              _dartMember(_thisType!, callee.name),
              fieldType,
            );
            return _functionValueCall(node, nonNullableType(resolvedField));
          }
          final invoked = _callOnType(resolvedField);
          if (invoked != null) {
            model.implicitThis.add(callee);
            model.references[callee] = Symbol(
              callee.name,
              _dartMember(_thisType!, callee.name),
              fieldType,
            );
            return _applyCallMethod(node, resolvedField, invoked);
          }
        }
      }
    }
    if (symbol != null && symbol.external) return _passExternal(node, symbol);
    if (symbol == null && _externalDart) {
      return _passExternal(
          node, Symbol(callee.name, callee.name, 'dynamic', external: true));
    }
    if (symbol == null) {
      if (_blockedInternalNames.contains(callee.name)) {
        error(
            'E209',
            'An internal name ${callee.name} is used outside its package',
            callee);
      }
      fail(
          _hinted('Undefined function: ${callee.name}', callee.name,
              _visibleNames()),
          callee);
    }
    model.references[callee] = symbol;
    _touch(symbol);
    if (symbol.type.startsWith('Event<')) {
      fail('An event is raised with raise, and listeners use add', callee);
    }
    final args = node.arguments;
    if (symbol.dartName == 'print') {
      if (args.length != 1 || args.single.name != null) {
        fail('print expects one positional argument', node);
      }
      if (expression(args.single.value) == 'void') {
        fail('Cannot print a void expression', node);
      }
      return 'void';
    }
    if (symbol.library == 'check' &&
        (symbol.name == 'expect' || symbol.name == 'expectLater')) {
      return _checkExpect(node, symbol);
    }
    if (symbol.library == 'check' && symbol.name == 'isA') {
      if (args.isNotEmpty) fail('isA expects no arguments', node);
      return 'dynamic';
    }
    if (symbol.library == 'check' && symbol.name == 'isSorted') {
      fail('isSorted expects one type argument', node);
    }
    if ((symbol.dartName == 'min' || symbol.dartName == 'max') &&
        !symbol.external &&
        symbol.function == null) {
      if (args.length != 2 || args.any((argument) => argument.name != null)) {
        fail('${symbol.name} expects two positional arguments', node);
      }
      final left = expression(args[0].value);
      final right = expression(args[1].value);
      if (!numeric(left) || !numeric(right)) {
        fail('${symbol.name} expects numbers', node);
      }
      if (left != right && left != 'num' && right != 'num') {
        fail('${symbol.name} needs a single numeric type', node);
      }
      return left == 'num' || right == 'num' ? 'num' : left;
    }
    if (symbol.dartName == 'range' && !symbol.external) {
      if (args.isEmpty ||
          args.length > 2 ||
          args.any((argument) => argument.name != null)) {
        fail('range expects one or two positional arguments', node);
      }
      final types = [for (final argument in args) expression(argument.value)];
      if (types.any((type) => !numeric(type))) {
        fail('range bounds must be numbers', node);
      }
      return types.every((type) => type == 'int') ? 'Range<int>' : 'Range<num>';
    }
    if (symbol.classCase != null) {
      return constructCase(node, symbol);
    }
    if (symbol.classDeclaration != null && symbol.classCase == null) {
      return constructClass(node, symbol.classDeclaration!);
    }
    if (symbol.parameterTypes.isNotEmpty && symbol.overloads.isEmpty) {
      return externalCall(node, symbol);
    }
    if (symbol.function == null &&
        symbol.overloads.isEmpty &&
        symbol.parameterTypes.isEmpty &&
        (functionTypeParts(unwrap(_resolveType(symbol.type))) != null ||
            genericFunctionTypeParts(unwrap(_resolveType(symbol.type))) !=
                null)) {
      final callable = _resolveType(_promoted[symbol.name] ?? symbol.type);
      if (isNullableType(callable)) {
        error(
            'E308',
            'A nullable value is used where a non-null value is required',
            callee);
      }
      return _functionValueCall(node, callable);
    }
    final invoked = _instanceCall(symbol);
    if (invoked != null) {
      return _applyCallMethod(node, symbol.type, invoked);
    }
    final candidates = symbol.overloads.isEmpty && symbol.function != null
        ? [symbol.function!]
        : symbol.overloads;
    if (candidates.isEmpty) fail('${callee.name} is not callable', callee);
    FunctionDeclaration? selected;
    // A single signature has no competing contextual inference. Reuse its
    // checked arguments instead of recursively analyzing the same tree again.
    final checked = candidates.length == 1 ? _CheckedArguments() : null;
    for (final candidate in candidates) {
      if (candidate.returnType == null &&
          model.declarations[candidate]?.type == '<infer>') {
        analyzeFunction(candidate);
      }
      if (argumentsMatch(node, candidate.parameters,
          commit: false, function: candidate, checked: checked)) {
        final current = selected;
        final selectedVariadic =
            current != null && current.parameters.any((p) => p.variadic);
        final candidateVariadic = candidate.parameters.any((p) => p.variadic);
        if (selected != null && selectedVariadic == candidateVariadic) {
          fail('Ambiguous overload: ${callee.name}', node);
        }
        if (selected == null || (selectedVariadic && !candidateVariadic)) {
          selected = candidate;
        }
      }
    }
    if (selected == null) {
      for (final candidate in candidates) {
        final trial = _CheckedArguments();
        if (!argumentsMatch(node, candidate.parameters,
            commit: false,
            allowConversions: true,
            function: candidate,
            checked: trial)) {
          continue;
        }
        if (selected != null) fail('Ambiguous overload: ${callee.name}', node);
        selected = candidate;
      }
      if (selected != null) {
        model.references[callee] = model.declarations[selected]!;
        return applyArguments(node, selected.parameters, selected);
      }
    }
    if (selected == null) fail('No overload matches this call', node);
    model.references[callee] = model.declarations[selected]!;
    return applyArguments(node, selected.parameters, selected,
        checked: checked);
  }

  String _checkExpect(CallExpression node, Symbol symbol) {
    final positional = <Argument>[];
    for (final argument in node.arguments) {
      final name = argument.name;
      if (name == null) {
        positional.add(argument);
        continue;
      }
      if (name == 'reason') {
        final type = expression(argument.value);
        if (!compatible(type, 'String')) {
          fail('reason must be a String', argument);
        }
        continue;
      }
      if (name == 'skip') {
        final type = expression(argument.value);
        if (type != 'bool' &&
            type != 'String' &&
            type != 'dynamic' &&
            type != 'Object' &&
            type != 'Object?') {
          fail('skip must be a bool or a String', argument);
        }
        continue;
      }
      fail('${symbol.name} has no parameter $name', argument);
    }
    if (positional.length != 2) {
      fail('${symbol.name} expects the value and the matcher', node);
    }
    for (final argument in positional) {
      if (expression(argument.value) == 'void') {
        fail('${symbol.name} cannot check a void expression', argument);
      }
    }
    return symbol.type;
  }

  String _functionValueCall(CallExpression node, String type,
      {List<String>? precomputedArgs}) {
    if (genericFunctionTypeParts(type) case final gen?) {
      final (tps, rawParamsText, rawReturns) = gen;
      final rawParams = functionParameters(rawParamsText);
      final positional = [
        for (var i = 0; i < rawParams.length; i++)
          if (!rawParams[i].named && !rawParams[i].variadic) i
      ];
      final variadicAt = rawParams.indexWhere((p) => p.variadic);
      final tpNodes = [
        for (final tp in tps)
          TypeParameter(tp.$1, node.span, bound: tp.$2 ?? 'Object?')
      ];
      final argTypes = <String>[];
      final inferred = <String, String>{};
      var pos = 0;
      for (var i = 0; i < node.arguments.length; i++) {
        final arg = node.arguments[i];
        final actual = arg.value is SpreadElement
            ? expression((arg.value as SpreadElement).operand)
            : expression(arg.value);
        argTypes.add(actual);
        if (arg.value is SpreadElement) {
          if (variadicAt >= 0) {
            final spread = arg.value as SpreadElement;
            final elem =
                _collectionElement(spread.nullAware ? unwrap(actual) : actual);
            if (elem != null) {
              _inferGeneric(
                  rawParams[variadicAt].type, elem, inferred, tpNodes);
            }
          }
          continue;
        }
        int target;
        if (arg.name == null) {
          target = pos < positional.length ? positional[pos++] : variadicAt;
        } else {
          target =
              rawParams.indexWhere((p) => p.name == arg.name && !p.variadic);
        }
        if (target >= 0) {
          _inferGeneric(rawParams[target].type, actual, inferred, tpNodes);
        }
      }
      if (_expected != null && rawReturns != 'void') {
        final remReturn = _substitute(rawReturns, inferred);
        _inferGeneric(remReturn, _resolveType(_expected!), inferred, tpNodes);
      }
      final resolvedArgs = [
        for (final tp in tps) inferred[tp.$1] ?? tp.$2 ?? 'dynamic'
      ];
      final substitution = _checkTypeArguments(
          model.references[node.callee]?.name ?? 'function',
          tpNodes,
          resolvedArgs,
          node);
      model.inferredTypeArguments[node] = resolvedArgs;
      final substituted =
          _substitute('($rawParamsText) -> $rawReturns', substitution);
      return _functionValueCall(node, substituted, precomputedArgs: argTypes);
    }
    final (text, returns) = _functionParts(type);
    final parameters = functionParameters(text);
    final variadicAt = parameters.indexWhere((p) => p.variadic);
    final order = List<int>.filled(parameters.length, -1);
    final positional = [
      for (var i = 0; i < parameters.length; i++)
        if (!parameters[i].named && !parameters[i].variadic) i
    ];
    final variadicArgs = <int>[];
    var position = 0;
    var sawNamed = false;
    for (var i = 0; i < node.arguments.length; i++) {
      final argument = node.arguments[i];
      if (argument.value is SpreadElement) {
        if (variadicAt < 0 || position < positional.length) {
          fail('A spread belongs in the variadic argument', argument);
        }
        final spread = argument.value as SpreadElement;
        final collection = precomputedArgs != null
            ? precomputedArgs[i]
            : expression(spread.operand);
        final element = _collectionElement(
            spread.nullAware ? unwrap(collection) : collection);
        if (element == null ||
            !compatible(element, parameters[variadicAt].type)) {
          fail(
              'Spread element is incompatible with ${parameters[variadicAt].type}',
              argument);
        }
        variadicArgs.add(i);
        continue;
      }
      int target;
      if (argument.name == null) {
        if (sawNamed) {
          fail('Positional arguments must precede named arguments', argument);
        }
        if (position >= positional.length) {
          if (variadicAt < 0) fail('Too many positional arguments', argument);
          final saved = _expected;
          _expected = parameters[variadicAt].type;
          final actual = precomputedArgs != null
              ? precomputedArgs[i]
              : expression(argument.value);
          _expected = saved;
          if (!_acceptExpected(
              argument.value, actual, parameters[variadicAt].type)) {
            fail(
                'Argument type $actual is incompatible with ${parameters[variadicAt].type}',
                argument);
          }
          variadicArgs.add(i);
          continue;
        }
        target = positional[position++];
      } else {
        sawNamed = true;
        target = parameters
            .indexWhere((p) => p.name == argument.name && !p.variadic);
        if (target < 0) fail('Unknown argument: ${argument.name}', argument);
      }
      if (order[target] >= 0) fail('Duplicate argument', argument);
      final expected = parameters[target].type;
      final saved = _expected;
      _expected = expected;
      final actual = precomputedArgs != null
          ? precomputedArgs[i]
          : expression(argument.value);
      _expected = saved;
      if (!_acceptExpected(argument.value, actual, expected)) {
        fail('Argument type $actual is incompatible with $expected', argument);
      }
      _noteUnionWrap(
          argument.value, actual, expected, _calleeUnionPrefix(node.callee));
      order[target] = i;
    }
    var omitted = false;
    final layout = <(String?, int)>[];
    for (var i = 0; i < parameters.length; i++) {
      final p = parameters[i];
      if (p.variadic) continue;
      if (order[i] < 0) {
        if (!p.optional) {
          fail('Missing required argument: ${p.name ?? i + 1}', node);
        }
        if (!p.named) omitted = true;
        continue;
      }
      if (!p.named && omitted) {
        final callee = node.callee;
        final capable = callee is Identifier &&
            model.gapValues.contains(model.references[callee]);
        if (!capable) {
          error(
              'E910',
              'A later optional positional argument requires earlier values explicitly',
              node);
        } else {
          model.functionValueGapCalls.add(node);
        }
      }
      layout.add((p.named ? p.name : null, order[i]));
    }
    model.types[node.callee] = type;
    model.functionValueCalls.add(node);
    model.nativeArguments[node] = layout;
    model.argumentOrder[node] = order;
    if (variadicAt >= 0) {
      model.functionValueVariadicElements[node] = parameters[variadicAt].type;
      model.functionValueVariadicIndex[node] = variadicAt;
      model.variadicArguments[node] = variadicArgs;
    }
    if (packetSignature(parameters)) model.packetValueCalls.add(node);
    return returns;
  }

  String _nativeCall(CallExpression node, Symbol symbol,
      {List<String>? explicitTypes}) {
    final top = symbol.nativeTop;
    final member = symbol.nativeMember;
    if (top?.isType == true && !top!.callable) {
      fail('Class ${symbol.name} has no accessible unnamed constructor', node);
    }
    final parameters = top?.parameters ?? member!.parameters;
    if (symbol.type.contains('@unsupported.') ||
        parameters.any((p) => p.$2.contains('@unsupported.'))) {
      error('E910', 'This Dart callback signature needs additional conformance',
          node);
    }
    final named = top?.namedParameters ?? member!.namedParameters;
    final optional = top?.optionalNames ?? member!.optionalNames;
    final formals = symbol.nativeConstructor
        ? symbol.nativeClass?.typeParameters ??
            top?.typeParameters ??
            const <String, String>{}
        : top?.typeParameters ?? member!.typeParameters;
    final typeParameters = [
      for (final p in formals.entries)
        TypeParameter(p.key, node.span, bound: p.value)
    ];
    final inferred = <String, String>{};
    if (explicitTypes != null) {
      inferred.addAll(_checkTypeArguments(
          symbol.name, typeParameters, explicitTypes, node));
    } else if (_expected != null && formals.isNotEmpty) {
      final resultPattern = symbol.nativeConstructor
          ? '${symbol.type}<${formals.keys.join(', ')}>'
          : symbol.type;
      _inferGeneric(resultPattern, _expected!, inferred, typeParameters);
    }
    final order = List<int>.filled(parameters.length, -1);
    var positional = 0;
    var sawNamed = false;
    final actual = <int, String>{};
    for (var i = 0; i < node.arguments.length; i++) {
      final argument = node.arguments[i];
      final int target;
      if (argument.name == null) {
        if (sawNamed) {
          fail('Positional arguments must precede named arguments', argument);
        }
        target = positional++;
      } else {
        sawNamed = true;
        target = parameters.indexWhere((p) => p.$1 == argument.name);
        if (target < 0) fail('Unknown argument: ${argument.name}', argument);
      }
      if (target >= parameters.length) {
        fail('Too many arguments for ${symbol.name}', argument);
      }
      if (order[target] >= 0) {
        fail('Duplicate argument: ${parameters[target].$1}', argument);
      }
      final pattern = parameters[target].$2;
      final saved = _expected;
      final expected = _substitute(pattern, inferred);
      _expected = formals.keys.any((key) =>
              !inferred.containsKey(key) &&
              RegExp('\\b${RegExp.escape(key)}\\b').hasMatch(expected))
          ? null
          : expected;
      String type;
      try {
        type = expression(argument.value);
      } finally {
        _expected = saved;
      }
      if (!compatible(type, expected) &&
          _acceptExpected(argument.value, type, expected)) {
        type = model.implicitConversions[argument.value]?.resultType ?? type;
      }
      _checkReadonlyEscape(type, argument);
      if (explicitTypes == null &&
          !_inferGeneric(pattern, type, inferred, typeParameters)) {
        fail('Argument type $type is incompatible with $pattern', argument);
      }
      actual[target] = type;
      order[target] = i;
    }
    for (var i = 0; i < parameters.length; i++) {
      if (order[i] < 0 && !optional.contains(parameters[i].$1)) {
        fail('Missing required argument: ${parameters[i].$1}', node);
      }
    }
    for (final formal in formals.entries) {
      inferred.putIfAbsent(
          formal.key, () => _substitute(formal.value, inferred));
    }
    if (formals.isNotEmpty) {
      final arguments = [for (final key in formals.keys) inferred[key]!];
      _checkTypeArguments(symbol.name, typeParameters, arguments, node);
      model.inferredTypeArguments[node] = arguments;
    }
    for (final entry in actual.entries) {
      final expected = _substitute(parameters[entry.key].$2, inferred);
      if (!compatible(entry.value, expected)) {
        fail('Argument type ${entry.value} is incompatible with $expected',
            node.arguments[order[entry.key]]);
      }
    }
    var omittedPositional = false;
    final layout = <(String?, int)>[];
    for (var i = 0; i < parameters.length; i++) {
      final name = parameters[i].$1;
      if (order[i] < 0) {
        if (!named.contains(name)) omittedPositional = true;
        continue;
      }
      if (!named.contains(name) && omittedPositional) {
        error(
            'E910',
            'A later optional Dart positional argument requires earlier values explicitly',
            node);
      }
      layout.add((named.contains(name) ? name : null, order[i]));
    }
    model.nativeArguments[node] = layout;
    model.argumentOrder[node] = order;
    model.references[node.callee] = symbol;
    _touch(symbol);
    final returned = _substitute(symbol.type, inferred);
    return symbol.nativeConstructor &&
            formals.isNotEmpty &&
            !returned.contains('<')
        ? '$returned<${formals.keys.map((key) => inferred[key]).join(', ')}>'
        : returned;
  }

  String externalCall(CallExpression node, Symbol symbol) {
    if (symbol.nativeTop != null || symbol.nativeMember != null) {
      return _nativeCall(node, symbol);
    }

    if (symbol.name == 'present') {
      if (node.arguments.length != 1) {
        fail('present expects one argument', node);
      }
      final savedPresentExp = _expected;
      if (savedPresentExp != null) {
        final bare = unwrap(stripReadonlyType(_resolveType(savedPresentExp)));
        if (bare.startsWith('Optional<') && bare.endsWith('>')) {
          _expected = bare.substring(9, bare.length - 1);
        }
      }
      final String type;
      try {
        type = expression(node.arguments.single.value);
      } finally {
        _expected = savedPresentExp;
      }
      model.argumentOrder[node] = [0];
      return 'Optional<$type>';
    }
    if (symbol.name == 'Ok' || symbol.name == 'Error') {
      if (node.arguments.length != 1) {
        fail('${symbol.name} expects one value', node);
      }
      model.argumentOrder[node] = [0];
      String? unwrapResultTarget(String? raw) {
        if (raw == null) return null;
        var t = stripReadonlyType(raw);
        if (t.startsWith('Future<') && t.endsWith('>')) {
          t = t.substring(7, t.length - 1).trim();
        }
        return t.startsWith('Result<') && t.endsWith('>') ? t : null;
      }

      final expectedTarget = unwrapResultTarget(_expected);
      if (expectedTarget != null) {
        final parts =
            _splitTypes(expectedTarget.substring(7, expectedTarget.length - 1));
        if (parts.length == 2) {
          final expectedArg = symbol.name == 'Ok' ? parts[0] : parts[1];
          final savedExpected = _expected;
          _expected = expectedArg;
          final String type;
          try {
            type = expression(node.arguments.single.value);
          } finally {
            _expected = savedExpected;
          }
          if (!_acceptExpected(
              node.arguments.single.value, type, expectedArg)) {
            fail(
                '${symbol.name} value of type $type is incompatible with $expectedArg',
                node);
          }
          return expectedTarget;
        }
      }
      final type = expression(node.arguments.single.value);
      final returnedTarget = unwrapResultTarget(_returnType);
      if (returnedTarget != null) {
        final parts =
            _splitTypes(returnedTarget.substring(7, returnedTarget.length - 1));
        if (parts.length == 2) {
          final expectedArg = symbol.name == 'Ok' ? parts[0] : parts[1];
          if (compatible(type, expectedArg)) {
            return returnedTarget;
          }
        }
      }
      return symbol.name == 'Ok'
          ? 'Result<$type, Object>'
          : 'Result<Object, $type>';
    }
    if (symbol.external &&
        node.arguments.any((argument) => argument.name != null)) {
      for (final argument in node.arguments) {
        expression(argument.value);
      }
      model.argumentOrder[node] =
          List.generate(node.arguments.length, (index) => index);
      return symbol.type;
    }
    final max = symbol.parameterTypes.length;
    final min = (max - symbol.optionalParameters).clamp(0, max);
    if (node.arguments.length < min || node.arguments.length > max) {
      fail(
          min == max
              ? '${symbol.name} expects $max arguments'
              : '${symbol.name} expects $min to $max arguments',
          node);
    }
    for (var i = 0; i < node.arguments.length; i++) {
      final expected = symbol.parameterTypes[i];
      final saved = _expected;
      if (symbol.library == 'check' && expected != '*') _expected = expected;
      final type = expression(node.arguments[i].value);
      _expected = saved;
      if (expected != '*' && !compatible(type, expected)) {
        fail('Argument type $type is incompatible with $expected',
            node.arguments[i]);
      }
    }
    model.argumentOrder[node] = List.generate(node.arguments.length, (i) => i);
    return symbol.type;
  }

  Symbol _appliedSymbol(CallExpression node, TypeApplication applied) {
    if (applied.callee is Identifier) {
      final name = (applied.callee as Identifier).name;
      final symbol = _scope.lookup(name);
      if (symbol == null) {
        if (_blockedInternalNames.contains(name)) {
          error('E209', 'An internal name $name is used outside its package',
              node);
        }
        fail(_hinted('Undefined function: $name', name, _visibleNames()), node);
      }
      model.references[applied.callee as Identifier] = symbol;
      model.references[node.callee] = symbol;
      _touch(symbol);
      return symbol;
    }
    if (applied.callee is MemberAccess) {
      final member = applied.callee as MemberAccess;
      if (member.object is Identifier) {
        final owner = _scope.lookup((member.object as Identifier).name);
        if (owner != null && owner.namespace != null) {
          model.references[member.object] = owner;
          model.types[member.object] = 'prefix';
          final found = owner.namespace![member.name];
          if (found == null) {
            fail(
                _hinted(
                    'Name ${member.name} is not defined',
                    member.name,
                    owner.namespace!.keys
                        .where((item) => !item.startsWith('_'))),
                member);
          }
          model.references[member] = found;
          model.references[node.callee] = found;
          _touch(found);
          return found;
        }
      }
    }
    fail('Type arguments need a name', applied);
  }

  String callApplied(CallExpression node, TypeApplication applied) {
    if (applied.callee case MemberAccess member) {
      final prefix = member.object is Identifier
          ? _scope.lookup((member.object as Identifier).name)?.namespace
          : null;
      if (prefix == null) {
        return call(node,
            calleeOverride: member, explicitMethodTypes: applied.arguments);
      }
    }
    final symbol = _appliedSymbol(node, applied);
    final name = symbol.name;
    if (symbol.library == 'check' && (name == 'isA' || name == 'isSorted')) {
      if (node.arguments.isNotEmpty) fail('$name expects no arguments', node);
      if (applied.arguments.length != 1) {
        fail('$name expects one type argument', node);
      }
      validateType(applied.arguments.single, node, allowVoid: false);
      return 'dynamic';
    }
    if (symbol.classDeclaration != null && symbol.classCase == null) {
      final returned =
          constructClass(node, symbol.classDeclaration!, applied.arguments);
      if (!symbol.dartName.contains('.')) return returned;
      final qualified = _qualifyType(
          symbol.dartName, returned, symbol.classDeclaration!.name);
      _qualifyConstConstructor(node, qualified);
      final previous = model.references[node.callee];
      model.references[node.callee] = previous?.function == null
          ? Symbol(symbol.dartName, symbol.dartName, qualified,
              classDeclaration: symbol.classDeclaration)
          : Symbol(symbol.dartName, symbol.dartName, qualified)
              .withFunction(previous!.function);
      return qualified;
    }
    if (symbol.external &&
        (symbol.nativeTop != null || symbol.nativeMember != null)) {
      return _nativeCall(node, symbol, explicitTypes: applied.arguments);
    }
    final candidates = symbol.overloads.isEmpty && symbol.function != null
        ? [symbol.function!]
        : symbol.overloads;
    if (candidates.isEmpty) {
      final callableType = _resolveType(_promoted[symbol.name] ?? symbol.type);
      if (genericFunctionTypeParts(nonNullableType(callableType))
          case final gen?) {
        if (isNullableType(callableType)) {
          error(
              'E308',
              'A nullable value is used where a non-null value is required',
              applied.callee);
        }
        final (tps, paramsText, returns) = gen;
        final substitution = _checkTypeArguments(
            symbol.name,
            [
              for (final tp in tps)
                TypeParameter(tp.$1, applied.span, bound: tp.$2 ?? 'Object?')
            ],
            applied.arguments,
            node);
        model.instantiatedFunctionValues.add(applied);
        model.references[applied] = symbol;
        model.references[applied.callee] = symbol;
        final specialized =
            _substitute('($paramsText) -> $returns', substitution);
        return _functionValueCall(node, specialized);
      }
      fail('$name is not callable', node);
    }
    if (candidates.length != 1) {
      fail('Choose one overload with a call or a typed context', node);
    }
    final selected = candidates.single;
    final substitution = _checkTypeArguments(
        selected.name, selected.typeParameters, applied.arguments, node);
    return applyArguments(node, selected.parameters, selected,
        typeArguments: substitution, defaultSubstitution: substitution);
  }

  void _rememberGapValue(Symbol symbol, Expression value) {
    if (_valueHasGap(value)) model.gapValues.add(symbol);
  }

  bool _valueHasGap(Expression value) {
    final lowering = model.qudsValueLowerings[value]?.function;
    if (lowering != null && positionalGapPossible(lowering.parameters)) {
      return true;
    }
    if (value is Identifier) {
      final origin = model.references[value] ?? _scope.lookup(value.name);
      return origin != null && model.gapValues.contains(origin);
    }
    return false;
  }

  /// A required named slot may be implemented by an optional named slot.
  bool _parameterKindFits(Parameter expected, Parameter actual) =>
      expected.kind == actual.kind ||
      expected.kind == ParameterKind.requiredNamed &&
          actual.kind == ParameterKind.optionalNamed &&
          actual.defaultValue != null &&
          expected.name == actual.name;

  /// The one unnamed generative parent constructor a child can forward to.
  /// Several constructors, a factory, a variadic, or a name clash stay out.
  ConstructorDeclaration? _synthesizedParentConstructor(ClassDeclaration type) {
    final parentName = type.superclass;
    if (parentName == null || type.constructors.isNotEmpty) return null;
    final parent = _typeSymbol(_genericHead(parentName))?.classDeclaration;
    if (parent == null || parent.kind == 'interface') return null;
    final unnamed = parent.constructors
        .where(
            (constructor) => constructor.name == null && !constructor.factory)
        .toList();
    if (unnamed.length != 1) return null;
    final constructor = unnamed.single;
    if (constructor.parameters.any((parameter) => parameter.variadic)) {
      return null;
    }
    final names =
        constructor.parameters.map((parameter) => parameter.name).toSet();
    if (type.fields.any((field) =>
        !field.isStatic && !field.isEvent && names.contains(field.name))) {
      return null;
    }
    return constructor;
  }

  String constructClass(CallExpression node, ClassDeclaration type,
      [List<String> explicit = const []]) {
    if (type.modifiers.contains('singleton')) {
      fail(
          'Singleton ${type.name} is available as ${type.name}.instance', node);
    }
    if (type.modifiers.contains('abstract') || type.kind == 'interface') {
      error('E700', 'An abstract type cannot be constructed', node);
    }
    if (type.kind == 'extensionType') {
      final field = type.fields.single;
      final parameters = [
        Parameter(field.name, _resolveType(field.type), false, field.span)
      ];
      applyArguments(node, parameters, null);
      model.constCalls[node] = ConstConstructor(type.name, parameters,
          requirements: type.requirements);
      return type.name;
    }
    if (type.constructors.isNotEmpty) {
      final unnamed =
          type.constructors.where((constructor) => constructor.name == null);
      if (unnamed.isEmpty) {
        fail('${type.name} has no unnamed constructor', node);
      }
      final constructor = unnamed.first;
      final parameters = _ctorParameters(type, constructor);
      return _finishConstruct(node, type, parameters, explicit, constructor);
    }
    final parentConstructor = _synthesizedParentConstructor(type);
    if (parentConstructor != null) {
      final parent =
          _typeSymbol(_genericHead(type.superclass!))!.classDeclaration!;
      final substitution =
          _genericSubstitution(type.superclass!, parent, rawToBounds: true);
      final parameters = [
        for (final parameter in parentConstructor.parameters)
          Parameter(
              parameter.name,
              _substitute(
                  parameter.initializing.isEmpty
                      ? model.declarations[parameter]?.type ?? parameter.type
                      : _fieldType(parent, parameter.name, parameter.span),
                  substitution),
              parameter.mutable,
              parameter.span,
              kind: parameter.kind,
              defaultValue: parameter.defaultValue,
              variadic: parameter.variadic,
              initializing: parameter.initializing),
        for (final field in type.fields.where((field) =>
            !field.isStatic &&
            !field.isEvent &&
            !field.isExternal &&
            field.lazyBody == null &&
            !_isInternalStateField(field)))
          Parameter(field.name, field.type, false, field.span,
              defaultValue: field.requiredField ? null : field.initializer)
      ];
      return _finishConstruct(node, type, parameters, explicit, null);
    }
    final parameters = <Parameter>[
      for (final field in _fieldsOf(type).where((field) =>
          !field.isStatic &&
          !field.isEvent &&
          !field.isExternal &&
          field.lazyBody == null &&
          !_isInternalStateField(field)))
        Parameter(field.name, field.type, false, field.span,
            defaultValue: field.requiredField ? null : field.initializer)
    ];
    return _finishConstruct(node, type, parameters, explicit, null);
  }

  bool _isInternalStateField(FieldDeclaration field) =>
      field.name.startsWith('_') &&
      !field.requiredField &&
      field.initializer != null;

  String _finishConstruct(
      CallExpression node,
      ClassDeclaration type,
      List<Parameter> parameters,
      List<String> explicit,
      ConstructorDeclaration? constructor) {
    final owned = [
      for (final parameter in parameters)
        Parameter(parameter.name, _classMemberType(parameter.type, type),
            parameter.mutable, parameter.span,
            kind: parameter.kind,
            defaultValue: parameter.defaultValue,
            variadic: parameter.variadic,
            initializing: parameter.initializing)
    ];
    final substitution = _constructorSubstitution(node, type, owned, explicit);
    final instantiated = [
      for (final parameter in owned)
        Parameter(parameter.name, _substitute(parameter.type, substitution),
            parameter.mutable, parameter.span,
            kind: parameter.kind,
            defaultValue: parameter.defaultValue,
            variadic: parameter.variadic,
            initializing: parameter.initializing)
    ];
    for (final parameter in instantiated) {
      model.declarations[parameter] =
          Symbol(parameter.name, parameter.name, parameter.type);
    }
    final synthesizedForeign =
        constructor == null && _synthesizedForeignParentDefault(type);
    final hasPacket = constructor != null &&
        !constructor.factory &&
        constructor.parameters
            .any((p) => p.defaultValue != null && p.defaultValue is! Literal);
    if (hasPacket ||
        synthesizedForeign && _omitsForeignDefault(node, instantiated)) {
      model.constructorGapTargets[node] = type;
      if (constructor != null) {
        model.constructorGapDeclarations[node] = constructor;
      }
    }
    if (constructor != null) {
      _typeConstructorDefaults(type, constructor);
    } else {
      for (final field in _fieldsOf(type)) {
        if (!field.isStatic && !field.isEvent && field.initializer != null) {
          analyzeInstanceField(type, field);
        }
      }
    }
    if (substitution.isNotEmpty) {
      model.constructorSubstitutions[node] = substitution;
    }
    applyArguments(node, instantiated, null, defaultSubstitution: substitution);
    model.references[node.callee] = type.constructors.isEmpty
        ? Symbol(type.name, type.name, type.name, classDeclaration: type)
        : Symbol(type.name, type.name, type.name).withFunction(
            FunctionDeclaration(
                type.name, instantiated, type.name, null, null, type.span));
    final returned = type.typeParameters.isEmpty
        ? type.name
        : '${type.name}<${type.typeParameters.map((parameter) => substitution[parameter.name]!).join(', ')}>';
    if (constructor != null) {
      _rememberConstCall(node, type, constructor, instantiated, returned);
    }
    return returned;
  }

  List<Expression> _allRequirementsOf(ClassDeclaration type) {
    final result = <Expression>[];
    final seen = <ClassDeclaration>{};
    void collect(ClassDeclaration cur) {
      if (!seen.add(cur)) return;
      if (cur.superclass != null) {
        final parent =
            _typeSymbol(_genericHead(cur.superclass!))?.classDeclaration;
        if (parent != null) collect(parent);
      }
      result.addAll(cur.requirements);
    }

    collect(type);
    return result;
  }

  void _rememberConstCall(
      CallExpression node,
      ClassDeclaration cls,
      ConstructorDeclaration constructor,
      List<Parameter> parameters,
      String type) {
    final hasNonInitBody = constructor.body != null &&
        constructor.body!.any((stmt) {
          if (stmt is RequireStatement && stmt.kind == 'assert') return false;
          if (stmt is Binding &&
              stmt.mode == BindingMode.inferred &&
              stmt.operator == '=') {
            return false;
          }
          if (stmt is MemberAssignment &&
              stmt.object is ThisExpression &&
              stmt.operator == '=') {
            return false;
          }
          return true;
        });
    if (!constructor.constant ||
        constructor.factory ||
        constructor.isExternal ||
        hasNonInitBody ||
        constructor.expressionBody != null ||
        parameters.any((parameter) => parameter.variadic)) {
      return;
    }
    model.constCalls[node] = ConstConstructor(
      type,
      [
        for (final parameter in parameters)
          Parameter(
              parameter.name, parameter.type, parameter.mutable, parameter.span,
              kind: parameter.kind,
              defaultValue: constructor.parameters
                  .where((item) => item.name == parameter.name)
                  .firstOrNull
                  ?.defaultValue,
              variadic: parameter.variadic,
              initializing: parameter.initializing)
      ],
      requirements: _allRequirementsOf(cls),
    );
  }

  Map<String, String> _constructorSubstitution(
      CallExpression node,
      ClassDeclaration type,
      List<Parameter> parameters,
      List<String> explicit) {
    if (type.typeParameters.isEmpty && explicit.isEmpty) return const {};
    if (explicit.isNotEmpty) {
      return _checkTypeArguments(
          type.name, type.typeParameters, explicit, node);
    }
    final found = <String, String>{};
    for (final argument in node.arguments) {
      final parameter = argument.name == null
          ? null
          : parameters.where((item) => item.name == argument.name).firstOrNull;
      if (parameter == null) continue;
      _inferType(parameter.type, expression(argument.value), found,
          type.typeParameters);
    }
    for (final parameter in type.typeParameters) {
      final inferred = found[parameter.name];
      if (inferred == null) {
        error('E302', 'A type cannot be inferred', node);
      }
    }
    _checkTypeArguments(
        type.name,
        type.typeParameters,
        [for (final parameter in type.typeParameters) found[parameter.name]!],
        node);
    return found;
  }

  Map<String, String> _checkTypeArguments(String name,
      List<TypeParameter> parameters, List<String> arguments, Node node,
      {Map<String, String> bounds = const {}}) {
    if (parameters.length != arguments.length) {
      fail('Type arguments do not match $name', node);
    }
    for (var i = 0; i < arguments.length; i++) {
      final declaredBound = bounds[parameters[i].name] ?? parameters[i].bound;
      final allowsVoid = declaredBound == null ||
          declaredBound == 'Object?' ||
          declaredBound == 'dynamic' ||
          declaredBound == 'void';
      validateType(arguments[i], node, allowVoid: allowsVoid);
    }
    final substitution = {
      for (var i = 0; i < parameters.length; i++)
        parameters[i].name: arguments[i]
    };
    for (var i = 0; i < parameters.length; i++) {
      final declared = bounds[parameters[i].name] ?? parameters[i].bound;
      if (declared == null) continue;
      final bound = _substitute(declared, substitution);
      if (!_satisfiesTypeBound(arguments[i], bound)) {
        fail('Type ${arguments[i]} is not a $bound', node);
      }
    }
    return substitution;
  }

  bool _satisfiesTypeBound(String argument, String bound,
      [Set<String> visited = const {}]) {
    if (argument == 'void' &&
        (bound == 'Object?' || bound == 'dynamic' || bound == 'void')) {
      return true;
    }
    if (compatible(argument, bound)) return true;
    if (visited.contains(argument)) return false;
    final evidence = _typeBounds[argument];
    return evidence != null &&
        _satisfiesTypeBound(evidence, bound, {...visited, argument});
  }

  void _inferType(String pattern, String actual, Map<String, String> found,
      List<TypeParameter> parameters) {
    _inferGeneric(pattern, actual, found, parameters);
  }

  bool _inferGeneric(String pattern, String actual, Map<String, String> found,
      List<TypeParameter> parameters) {
    pattern = model.resolve(pattern,
        boundNames: {..._typeNames, for (final p in parameters) p.name},
        lexicalTypes: _scope.lexicalTypes);
    actual = _resolveType(actual);
    // A concrete nullable parameter accepts the whole source type, including
    // an unbounded type variable. Only peel nullable shells for inference.
    if (!parameters.any((parameter) =>
        RegExp('\\b${RegExp.escape(parameter.name)}\\b').hasMatch(pattern))) {
      return compatible(actual, pattern);
    }
    if (parameters.any((p) => p.name == pattern)) {
      final previous = found[pattern];
      if (previous == null || previous == actual) {
        found[pattern] = actual;
        return true;
      }
      if (compatible(previous, actual)) {
        found[pattern] = actual;
        return true;
      }
      if (compatible(actual, previous)) return true;
      if (previous == 'Null' || actual == 'Null') {
        found[pattern] = nullableType(previous == 'Null' ? actual : previous);
        return true;
      }
      if (numeric(unwrap(previous)) && numeric(unwrap(actual))) {
        found[pattern] =
            isNullableType(previous) || isNullableType(actual) ? 'num?' : 'num';
        return true;
      }
      return false;
    }
    if (isNullableType(pattern)) {
      // Null satisfies the nullable shell but supplies no evidence for its inner type.
      if (actual == 'Null') return true;
      return _inferGeneric(unwrap(pattern), unwrap(actual), found, parameters);
    }
    if (pattern.startsWith('FutureOr<') && pattern.endsWith('>')) {
      final inner = pattern.substring(9, pattern.length - 1);
      if (actual.startsWith('Future<') && actual.endsWith('>')) {
        return _inferGeneric(
            inner, actual.substring(7, actual.length - 1), found, parameters);
      }
      return _inferGeneric(inner, actual, found, parameters);
    }
    if (isNullableType(actual)) return compatible(actual, pattern);
    final expectedFunction = functionTypeParts(pattern);
    final actualFunction = functionTypeParts(actual);
    if (expectedFunction != null && actualFunction != null) {
      if (parameters.isEmpty) return compatible(actual, pattern);
      final left = _splitTypes(expectedFunction.$1);
      final right = _splitTypes(actualFunction.$1);
      if (left.length != right.length) return false;
      for (var i = 0; i < left.length; i++) {
        if (!_inferGeneric(functionParameterType(left[i]),
            functionParameterType(right[i]), found, parameters)) {
          return false;
        }
      }
      return _inferGeneric(
          expectedFunction.$2, actualFunction.$2, found, parameters);
    }
    final head = _genericHead(pattern);
    if (pattern.endsWith('>') && head != pattern) {
      var source = actual;
      final sourceHead = _genericHead(source);
      if (head == 'Iterable' && const {'List', 'Set'}.contains(sourceHead)) {
        source = 'Iterable${source.substring(sourceHead.length)}';
      } else if (head == 'Iterable' || head == 'List') {
        final element = _nativeShape(source)?.listElement;
        if (element != null) source = '$head<$element>';
      }
      if (!((_genericHead(source) == head ||
              (_typeSymbol(head)?.classDeclaration != null &&
                  identical(_typeSymbol(head)?.classDeclaration,
                      _typeSymbol(_genericHead(source))?.classDeclaration))) &&
          source.endsWith('>'))) {
        final lifted = _liftSupertypeForHead(source, head);
        if (lifted != null) source = lifted;
      }
      if ((_genericHead(source) == head ||
              (_typeSymbol(head)?.classDeclaration != null &&
                  identical(_typeSymbol(head)?.classDeclaration,
                      _typeSymbol(_genericHead(source))?.classDeclaration))) &&
          source.endsWith('>')) {
        final left =
            _splitTypes(pattern.substring(head.length + 1, pattern.length - 1));
        final right = _splitTypes(source.substring(
            _genericHead(source).length + 1, source.length - 1));
        if (left.length != right.length) return false;
        for (var i = 0; i < left.length; i++) {
          if (!_inferGeneric(left[i], right[i], found, parameters)) {
            return false;
          }
        }
        return true;
      }
    }
    return compatible(actual, pattern);
  }

  String? _liftSupertypeForHead(String actual, String targetHead,
      [Set<String> visited = const {}]) {
    final currentHead = _genericHead(actual);
    if (visited.contains(currentHead)) return null;
    final nextVisited = {...visited, currentHead};
    final targetDecl = _typeSymbol(targetHead)?.classDeclaration;
    final decl = _typeSymbol(currentHead)?.classDeclaration;
    if (decl != null) {
      final sub = _genericSubstitution(actual, decl);
      for (final edge in [
        if (decl.superclass != null) decl.superclass!,
        ...decl.interfaces,
        ...decl.mixins,
      ]) {
        final parent = _expandRawGenericEdge(
            _substitute(_classMemberType(edge, decl), sub));
        final parentHead = _genericHead(parent);
        if ((parentHead == targetHead ||
                (targetDecl != null &&
                    identical(targetDecl,
                        _typeSymbol(parentHead)?.classDeclaration))) &&
            parent.endsWith('>')) {
          return parent;
        }
        final deeper = _liftSupertypeForHead(parent, targetHead, nextVisited);
        if (deeper != null) return deeper;
      }
    }
    final native = _nativeShape(actual);
    if (native != null) {
      for (final parent in native.instantiatedSupertypes) {
        if (_genericHead(parent) == targetHead && parent.endsWith('>')) {
          return parent;
        }
      }
    }
    return null;
  }

  String constructCase(CallExpression node, Symbol symbol) {
    final fields = symbol.classCase!.fields;
    final parameters = [
      for (final field in fields)
        Parameter(field.name, field.type, false, field.span)
    ];
    applyArguments(node, parameters, null);
    return symbol.classDeclaration!.name;
  }

  bool _accepts(String from, String to, FunctionDeclaration? function) {
    if (function != null &&
        function.typeParameters.any(
            (parameter) => RegExp('\\b${parameter.name}\\b').hasMatch(to))) {
      return _matchGeneric(to, from, function, <String, String>{});
    }
    if (compatible(from, to)) return true;
    if (function == null) return false;
    return _matchGeneric(to, from, function, <String, String>{});
  }

  /// `List<int>` matches `List<T>` when [function] declares `T`.
  bool _matchGeneric(String pattern, String actual,
          FunctionDeclaration function, Map<String, String> found) =>
      _inferGeneric(pattern, actual, found, function.typeParameters);

  bool _omitsForeignDefault(CallExpression node, List<Parameter> parameters) {
    final seen = List<bool>.filled(parameters.length, false);
    var positional = 0;
    var named = false;
    for (final argument in node.arguments) {
      final int target;
      if (argument.name == null) {
        if (named) return false;
        while (positional < parameters.length &&
            _skipsPositional(parameters[positional])) {
          positional++;
        }
        if (parameters.isNotEmpty &&
            parameters.last.variadic &&
            positional >= parameters.length - 1) {
          continue;
        }
        target = positional++;
      } else {
        named = true;
        target = parameters
            .indexWhere((parameter) => parameter.name == argument.name);
      }
      if (target < 0 || target >= parameters.length || seen[target]) {
        return false;
      }
      seen[target] = true;
    }
    for (var i = 0; i < parameters.length; i++) {
      final value = parameters[i].defaultValue;
      if (!seen[i] && value != null && value is! Literal) return true;
    }
    return false;
  }

  /// A synthesized child in another library cannot inline a private parent default.
  bool _synthesizedForeignParentDefault(ClassDeclaration type) {
    final constructor = _synthesizedParentConstructor(type);
    if (constructor == null) return false;
    final parent =
        _typeSymbol(_genericHead(type.superclass!))?.classDeclaration;
    final parentHome = parent == null ? '' : model.libraryOf[parent] ?? '';
    if (parentHome.isEmpty || parentHome == _activeLibrary) return false;
    return constructor.parameters.any((parameter) =>
        parameter.defaultValue != null && parameter.defaultValue is! Literal);
  }

  /// `name: Type required` and `name: Type = expr` are named-only.
  bool _skipsPositional(Parameter parameter) =>
      parameter.kind == ParameterKind.requiredNamed ||
      parameter.kind == ParameterKind.optionalNamed;

  List<(String?, String)>? _recordSpreadFields(Expression value) {
    if (value is! SpreadElement || value.nullAware) return null;
    final savedExpected = _expected;
    _expected = null;
    final String raw;
    try {
      raw = expression(value.operand);
    } finally {
      _expected = savedExpected;
    }
    final bare = unwrap(stripReadonlyType(_resolveType(raw)));
    if (!bare.startsWith('(') ||
        !bare.endsWith(')') ||
        functionTypeParts(bare) != null) {
      return null;
    }
    final fields = splitRecordTypeFields(bare);
    return fields.isEmpty ? null : fields;
  }

  bool argumentsMatch(CallExpression node, List<Parameter> parameters,
      {required bool commit,
      bool allowConversions = false,
      FunctionDeclaration? function,
      _CheckedArguments? checked,
      Map<String, String> typeArguments = const {},
      Map<String, String> parameterBounds = const {},
      String? declaredReturnType}) {
    if (commit) _checkUnionBoundary(function, node);
    parameters = _callParameters(parameters, function);
    final inferred = {...typeArguments};
    final types = <int, String>{};
    if (function != null &&
        typeArguments.isEmpty &&
        _expected != null &&
        (declaredReturnType ?? function.returnType) != null) {
      _inferGeneric((declaredReturnType ?? function.returnType)!, _expected!,
          inferred, function.typeParameters);
    }
    final order = List<int>.filled(parameters.length, -1);
    var positional = 0;
    var named = false;
    for (var i = 0; i < node.arguments.length; i++) {
      final argument = node.arguments[i];
      if (argument.name == null && argument.value is SpreadElement) {
        final recFields = _recordSpreadFields(argument.value);
        if (recFields != null) {
          for (final (fieldName, fieldType) in recFields) {
            int target;
            if (fieldName == null) {
              if (named) return false;
              while (positional < parameters.length &&
                  _skipsPositional(parameters[positional])) {
                positional++;
              }
              target = positional++;
            } else {
              named = true;
              target = parameters.indexWhere((p) => p.name == fieldName);
              if (target < 0) return false;
            }
            if (target >= parameters.length || order[target] != -1) {
              return false;
            }
            final natural = function == null
                ? compatible(fieldType, parameters[target].type)
                : _inferGeneric(parameters[target].type, fieldType, inferred,
                    function.typeParameters);
            if (!natural) return false;
            types[target] = fieldType;
            order[target] = i;
          }
          continue;
        }
      }
      int target;
      if (argument.name == null) {
        if (named) return false;
        while (positional < parameters.length &&
            _skipsPositional(parameters[positional])) {
          positional++;
        }
        if (parameters.isNotEmpty &&
            parameters.last.variadic &&
            positional >= parameters.length - 1) {
          if (!variadicArgument(argument, parameters.last)) return false;
          checked?.variadics.add(argument);
          positional++;
          continue;
        }
        target = positional++;
      } else {
        named = true;
        target = parameters.indexWhere((p) => p.name == argument.name);
        if (target < 0) return false;
      }
      if (target >= parameters.length || order[target] != -1) return false;
      if (isHole(argument.value)) {
        order[target] = i;
        continue;
      }
      final savedExpected = _expected;
      if (parameters[target].type != '<infer>') {
        _expected = _substitute(parameters[target].type, inferred);
        if (function != null &&
            function.typeParameters.any((p) =>
                !inferred.containsKey(p.name) &&
                !_typeNames.contains(p.name) &&
                RegExp('\\b${RegExp.escape(p.name)}\\b')
                    .hasMatch(_expected!))) {
          final fnParts = functionTypeParts(nonNullableType(_expected!));
          final paramsResolved = fnParts != null &&
              !function.typeParameters.any((p) =>
                  !inferred.containsKey(p.name) &&
                  !_typeNames.contains(p.name) &&
                  RegExp('\\b${RegExp.escape(p.name)}\\b')
                      .hasMatch(fnParts.$1));
          _expected = paramsResolved ? '(${fnParts.$1}) -> <infer>' : null;
        }
      }
      var type = expression(argument.value);
      _expected = savedExpected;
      final natural = function == null
          ? compatible(type, parameters[target].type)
          : _inferGeneric(
              parameters[target].type, type, inferred, function.typeParameters);
      if (!natural) {
        if (!allowConversions) return false;
        final expected = _substitute(parameters[target].type, inferred);
        final plan = _customConversion(type, expected, argument.value);
        if (plan == null) return false;
        checked?.conversions[argument.value] = plan;
        type = plan.resultType;
        if (function != null &&
            !_inferGeneric(parameters[target].type, type, inferred,
                function.typeParameters)) {
          return false;
        }
      }
      types[target] = type;
      if (checked != null) checked.types[argument.value] = type;
      order[target] = i;
    }
    for (var i = 0; i < parameters.length; i++) {
      if (parameters[i].variadic) continue;
      if (order[i] == -1 && parameters[i].defaultValue == null) {
        final hole = node.arguments.any((a) => isHole(a.value));
        if (!hole) return false;
      }
    }
    for (final entry in types.entries) {
      if (!compatible(
          entry.value, _substitute(parameters[entry.key].type, inferred))) {
        return false;
      }
    }
    if (function != null) {
      for (final parameter in function.typeParameters) {
        final argument = inferred[parameter.name];
        if (argument != null &&
            (parameterBounds[parameter.name] ?? parameter.bound) != null &&
            !_satisfiesTypeBound(
                argument,
                _substitute(parameterBounds[parameter.name] ?? parameter.bound!,
                    inferred))) {
          return false;
        }
      }
    }
    checked?.inferred.addAll(inferred);
    return true;
  }

  void restrictDefault(Expression node, Set<String> earlier, Set<String> all) {
    switch (node) {
      case Identifier()
          when all.contains(node.name) && !earlier.contains(node.name):
        fail('Default arguments may refer only to earlier parameters', node);
      case UnaryExpression():
        restrictDefault(node.operand, earlier, all);
      case BinaryExpression():
        restrictDefault(node.left, earlier, all);
        restrictDefault(node.right, earlier, all);
      case SliceExpression():
        restrictDefault(node.object, earlier, all);
        if (node.start != null) restrictDefault(node.start!, earlier, all);
        if (node.end != null) restrictDefault(node.end!, earlier, all);
        if (node.step != null) restrictDefault(node.step!, earlier, all);
      case MultiIndexExpression():
        restrictDefault(node.object, earlier, all);
        for (final axis in node.axes) {
          if (axis.start != null) restrictDefault(axis.start!, earlier, all);
          if (axis.end != null) restrictDefault(axis.end!, earlier, all);
          if (axis.step != null) restrictDefault(axis.step!, earlier, all);
        }
      case FormatSpecExpression():
        restrictDefault(node.value, earlier, all);
      case WalrusExpression():
        restrictDefault(node.value, earlier, all);
      case GeneratorExpression():
        restrictDefault(node.body.iterable, earlier, all);
        if (node.body.filter != null) {
          restrictDefault(node.body.filter!, earlier, all);
        }
        for (final item in node.body.body) {
          restrictDefault(item, earlier, all);
        }
      case ChainComparison():
        for (final operand in node.operands) {
          restrictDefault(operand, earlier, all);
        }
      case CallExpression():
        restrictDefault(node.callee, earlier, all);
        for (final argument in node.arguments) {
          restrictDefault(argument.value, earlier, all);
        }
      default:
        break;
    }
  }

  void _rememberUnionHome(Symbol symbol, Expression value) {
    final prefix = model.unionExpressionPrefixes[value];
    if (prefix == null || !symbol.type.contains(' | ')) return;
    model.unionPrefixes[symbol] = prefix;
  }

  /// Null when the union class belongs to this library. An empty string is an
  /// unprefixed import; `api.` is that import's Dart prefix.
  String? _importedUnionPrefix(FunctionDeclaration? function) {
    final home =
        function == null ? '' : model.declarations[function]?.library ?? '';
    if (home.isEmpty ||
        home == _activeLibrary ||
        model.providerUnionFunctions.contains(function)) {
      return null;
    }
    for (final node in model.imports) {
      if (node.export) continue;
      if (_resolveLibrary(_file, node.uri) != home) continue;
      final name = node.prefix;
      return name == null || name.isEmpty ? '' : '$name.';
    }
    return '';
  }

  String? _calleeUnionPrefix(Expression callee) {
    if (callee is Identifier) {
      final symbol = model.references[callee];
      if (symbol != null && model.unionPrefixes.containsKey(symbol)) {
        return model.unionPrefixes[symbol];
      }
      return _importedUnionPrefix(symbol?.function);
    }
    if (callee is MemberAccess && callee.object is Identifier) {
      final owner = model.references[callee.object];
      if (owner?.namespace != null &&
          !model.providerUnionFunctions
              .contains(model.references[callee]?.function)) {
        return '${(callee.object as Identifier).name}.';
      }
    }
    return null;
  }

  void _noteUnionWrap(
      Expression value, String actual, String expected, String? prefix) {
    final wanted = _resolveType(expected);
    final got = _resolveType(actual);
    if (!directUnionType(wanted)) return;
    if (got == wanted) return;
    if (directUnionType(got)) {
      model.reboxAs[value] = wanted;
      return;
    }
    model.wrapAs[value] = wanted;
    if (prefix != null) model.unionWrapPrefixes[value] = prefix;
  }

  void _checkUnionBoundary(FunctionDeclaration? function, Node node) {
    if (function == null) return;
    final home = model.declarations[function]?.library ?? '';
    if (home.isEmpty || home == _activeLibrary) return;
    if (model.providerUnionFunctions.contains(function)) {
      return;
    }
    final types = [
      model.declarations[function]!.type,
      ...function.parameters.map((p) => p.type)
    ];
    if (types.any((type) => _conversionSignatureType(
            type, home, function.typeParameters.map((p) => p.name).toSet())
        .contains(' | '))) {
      error(
          'E910',
          'This imported union signature needs additional boundary conformance',
          node);
    }
  }

  String applyArguments(CallExpression node, List<Parameter> parameters,
      FunctionDeclaration? function,
      {_CheckedArguments? checked,
      Map<String, String> typeArguments = const {},
      Map<String, String> parameterBounds = const {},
      Map<String, String> defaultSubstitution = const {},
      String? declaredReturnType}) {
    parameters = _callParameters(parameters, function);
    if (function != null &&
        (model.declarations[function]?.type == '<infer>' ||
            parameters.any((parameter) => parameter.needsAdapter) ||
            node.arguments.any((argument) => argument.name != null))) {
      final owner = _methodOwners[function];
      if (owner != null) {
        analyzeMethod(owner, function);
      } else {
        final extOwner = model.extensions
            .where((item) => item.methods.contains(function))
            .firstOrNull;
        if (extOwner != null) {
          analyzeExtension(extOwner, function);
        } else {
          analyzeFunction(function);
        }
      }
    }
    final verified = checked ?? _CheckedArguments();
    if (checked == null &&
        !argumentsMatch(node, parameters,
            commit: true,
            allowConversions: true,
            function: function,
            checked: verified,
            typeArguments: typeArguments,
            parameterBounds: parameterBounds,
            declaredReturnType: declaredReturnType)) {
      fail('No overload matches this call', node);
    }
    model.implicitConversions.addAll(verified.conversions);
    final inferred = {...verified.inferred, ...typeArguments};
    final order = List<int>.filled(parameters.length, -1);
    final rest = <int>[];
    var positional = 0;
    var named = false;
    final holes = <int>[];
    final splats = <int, (int, String)>{};
    final splatArgs = <int>{};
    final splatTypes = <int, String>{};
    for (var i = 0; i < node.arguments.length; i++) {
      final argument = node.arguments[i];
      if (argument.name == null && argument.value is SpreadElement) {
        final recFields = _recordSpreadFields(argument.value);
        if (recFields != null) {
          splatArgs.add(i);
          var posFieldIndex = 0;
          for (final (fieldName, fieldType) in recFields) {
            int target;
            String accessor;
            if (fieldName == null) {
              posFieldIndex++;
              accessor = '\$$posFieldIndex';
              if (named) {
                fail('Positional arguments must precede named arguments',
                    argument);
              }
              while (positional < parameters.length &&
                  _skipsPositional(parameters[positional])) {
                positional++;
              }
              target = positional++;
            } else {
              named = true;
              accessor = fieldName;
              target = parameters.indexWhere((p) => p.name == fieldName);
              if (target < 0) {
                fail('Unknown argument: $fieldName', argument);
              }
            }
            if (target >= parameters.length) {
              fail('Too many arguments', argument);
            }
            if (order[target] != -1) {
              fail('Duplicate argument: ${parameters[target].name}', argument);
            }
            if (!_accepts(fieldType, parameters[target].type, function)) {
              fail(
                  'Argument type $fieldType is incompatible with ${parameters[target].type}',
                  argument);
            }
            _rememberInference(
                function, parameters[target].type, fieldType, inferred);
            order[target] = i;
            splats[target] = (i, accessor);
            splatTypes[target] = fieldType;
          }
          continue;
        }
      }
      int target;
      if (argument.name == null) {
        if (named) {
          fail('Positional arguments must precede named arguments', argument);
        }
        while (positional < parameters.length &&
            _skipsPositional(parameters[positional])) {
          positional++;
        }
        if (parameters.isNotEmpty &&
            parameters.last.variadic &&
            positional >= parameters.length - 1) {
          if (!verified.variadics.contains(argument) &&
              !variadicArgument(argument, parameters.last)) {
            fail('Variadic argument does not match ${parameters.last.type}',
                argument);
          }
          rest.add(i);
          positional++;
          continue;
        }
        target = positional++;
      } else {
        named = true;
        target = parameters.indexWhere((p) => p.name == argument.name);
        if (target < 0) fail('Unknown argument: ${argument.name}', argument);
      }
      if (target >= parameters.length) fail('Too many arguments', argument);
      if (order[target] != -1) {
        fail('Duplicate argument: ${parameters[target].name}', argument);
      }
      if (isHole(argument.value)) {
        holes.add(target);
        order[target] = i;
        continue;
      }
      final savedExpected = _expected;
      if (parameters[target].type != '<infer>') {
        _expected = parameters[target].type;
      }
      final type = verified.types[argument.value] ?? expression(argument.value);
      _expected = savedExpected;
      if (!_accepts(type, parameters[target].type, function)) {
        fail(
            'Argument type $type is incompatible with ${parameters[target].type}',
            argument);
      }
      _rememberInference(function, parameters[target].type, type, inferred);
      order[target] = i;
    }
    if (splats.isNotEmpty) {
      model.recordSplats[node] = splats;
      model.recordSplatArgs[node] = splatArgs;
    }
    final providerOwner = model.providerDefaultMethods[function];
    final providerHome = providerOwner == null
        ? model.declarations[function]?.library ?? ''
        : model.libraryOf[providerOwner] ?? '';
    if (function != null &&
        model.providerDefaultFunctions.contains(function) &&
        order.contains(-1)) {
      model.providerBridgeImports.add(function);
    }
    if (function != null &&
        providerHome.isNotEmpty &&
        providerHome != _activeLibrary &&
        (model.providerDefaultFunctions.contains(function) ||
            model.providerDefaultMethods.containsKey(function))) {
      for (var i = 0; i < parameters.length; i++) {
        if (parameters[i].kind == ParameterKind.optionalPositional &&
            order[i] == -1 &&
            order.skip(i + 1).any((index) => index >= 0)) {
          model.providerGapCalls.add(node);
          break;
        }
      }
    }
    for (var i = 0; i < parameters.length; i++) {
      if (parameters[i].variadic || order[i] != -1) continue;
      final fallback = parameters[i].defaultValue;
      if (fallback == null) fail('Missing required argument', node);
      if (model.constructorGapTargets.containsKey(node) &&
          fallback is! Literal) {
        continue;
      }
      final savedDefaultExpected = _expected;
      _expected = parameters[i].type;
      final String fallbackType;
      try {
        fallbackType = model.implicitConversions[fallback]?.resultType ??
            model.types[fallback] ??
            expression(fallback);
      } finally {
        _expected = savedDefaultExpected;
      }
      final type =
          _substitute(_callResult(fallbackType, function), defaultSubstitution);
      if (!compatible(type, parameters[i].type)) {
        fail('Default type $type is incompatible with ${parameters[i].type}',
            fallback);
      }
    }
    for (var i = 0; i < parameters.length; i++) {
      if (parameters[i].variadic || order[i] < 0) continue;
      final argument = node.arguments[order[i]];
      if (isHole(argument.value)) continue;
      final actual = splatTypes[i] ??
          verified.types[argument.value] ??
          model.types[argument.value]!;
      final expected = _substitute(parameters[i].type, inferred);
      if (!compatible(actual, expected)) {
        fail('Inferred type does not accept argument $actual', argument);
      }
      if (!splatTypes.containsKey(i)) {
        _noteUnionWrap(
            argument.value, actual, expected, _importedUnionPrefix(function));
      }
    }
    if (function != null &&
        function.typeParameters.isNotEmpty &&
        function.typeParameters.every((p) => inferred.containsKey(p.name))) {
      final arguments = [
        for (final p in function.typeParameters) inferred[p.name]!
      ];
      _checkTypeArguments(
          function.name, function.typeParameters, arguments, node,
          bounds: parameterBounds);
      model.inferredTypeArguments[node] = arguments;
    }
    model.instantiatedParameterTypes[node] = [
      for (final parameter in parameters) _substitute(parameter.type, inferred)
    ];
    model.argumentOrder[node] = order;
    model.variadicArguments[node] = rest;
    if (function != null && function.requires.isNotEmpty && holes.isEmpty) {
      final staticEnv = <String, Object?>{};
      for (var i = 0; i < parameters.length; i++) {
        if (parameters[i].variadic) continue;
        Expression? argExpr;
        if (order[i] >= 0 && !splatArgs.contains(order[i])) {
          argExpr = node.arguments[order[i]].value;
        } else if (order[i] == -1 && parameters[i].defaultValue != null) {
          argExpr = parameters[i].defaultValue;
        }
        if (argExpr != null) {
          final (known, val) = _tryEvalStaticContract(argExpr, staticEnv);
          if (known) staticEnv[parameters[i].name] = val;
        }
      }
      if (staticEnv.isNotEmpty) {
        for (final clause in function.requires) {
          final (known, val) =
              _tryEvalStaticContract(clause.condition, staticEnv);
          if (known && val == false) {
            final label = clause.source != null ? ': ${clause.source}' : '';
            error('E420', 'Precondition failed at compile time$label', node);
          }
        }
      }
    }
    if (holes.isNotEmpty) {
      final types = holes
          .map((index) => _substitute(parameters[index].type, inferred))
          .join(', ');
      final returned = declaredReturnType ??
          (function == null
              ? 'void'
              : (model.declarations[function]?.type ??
                  function.returnType ??
                  'void'));
      return '($types) -> ${_callResult(_substitute(returned, inferred), function)}';
    }
    if (function != null && model.declarations[function]!.type == '<infer>') {
      analyzeFunction(function);
    }
    final returned = declaredReturnType ??
        (function == null ? 'void' : model.declarations[function]!.type);
    if (function != null) {
      for (final parameter in function.typeParameters) {
        if (inferred.containsKey(parameter.name)) continue;
        if (RegExp('\\b${parameter.name}\\b').hasMatch(returned)) {
          error('E302', 'A type cannot be inferred', node);
        }
      }
    }
    _checkUnionBoundary(function, node);
    return _callResult(_substitute(returned, inferred), function);
  }

  void _rememberInference(FunctionDeclaration? function, String parameter,
      String argument, Map<String, String> inferred) {
    if (function == null) return;
    if (!_inferGeneric(
        parameter, argument, inferred, function.typeParameters)) {
      fail('Conflicting generic argument $argument', function);
    }
  }

  DartShape? _nativeShape(String type) {
    final instance = nonNullableType(stripReadonlyType(_resolveType(type)));
    final head = _dartHead(instance);
    final symbol = _typeSymbol(head);
    if (symbol?.classDeclaration != null) return null;
    final shape = model.dartShapes[head] ??
        (symbol != null ? model.dartShapes[_dartHead(symbol.type)] : null);
    if (shape == null || shape.typeParameters.isEmpty) return shape;
    return _nativeInstantiations.putIfAbsent(
        instance, () => instantiateDartShape(shape, instance));
  }

  bool _typedStorage(String type) {
    final resolved = _resolveType(type);
    if (!_dartHead(resolved).startsWith('@dart.typed.')) return false;
    final shape = _nativeShape(resolved);
    return shape?.typedStorage ?? false;
  }

  String? _listElement(String type) {
    if (type.startsWith('List<') && type.endsWith('>')) {
      return type.substring(5, type.length - 1);
    }
    return _nativeShape(type)?.listElement;
  }

  (String, Map<String, String>)? _collectionVars(String type) {
    final typedElement = _nativeShape(type)?.listElement;
    if (typedElement != null) return ('List', {'T': typedElement});

    if (type.startsWith('List<') && type.endsWith('>')) {
      return ('List', {'T': type.substring(5, type.length - 1)});
    }
    if (type.startsWith('Set<') && type.endsWith('>')) {
      return ('Set', {'T': type.substring(4, type.length - 1)});
    }
    if (type.startsWith('Iterable<') && type.endsWith('>')) {
      return ('Iterable', {'T': type.substring(9, type.length - 1)});
    }
    if (type.startsWith('Range<') && type.endsWith('>')) {
      return ('Iterable', {'T': type.substring(6, type.length - 1)});
    }
    if (type.startsWith('Map<') && type.endsWith('>')) {
      final parts = _splitTypes(type.substring(4, type.length - 1));
      if (parts.length != 2) return null;
      return ('Map', {'K': parts[0], 'V': parts[1]});
    }
    if (type == 'String') return ('String', const {});
    return null;
  }

  String _subst(String pattern, Map<String, String> vars) {
    final buffer = StringBuffer();
    final name = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
    var start = 0;
    for (final match in name.allMatches(pattern)) {
      buffer.write(pattern.substring(start, match.start));
      final word = match.group(0)!;
      buffer.write(vars[word] ?? word);
      start = match.end;
    }
    buffer.write(pattern.substring(start));
    return buffer.toString();
  }

  (List<(String, String)>, String)? _methodShape(String family, String name) {
    return switch ((family, name)) {
      ('List', 'add') => ([('value', 'T')], 'void'),
      ('List', 'addAll') => ([('values', 'Iterable<T>')], 'void'),
      ('List', 'setAll') => (
          [('index', 'int'), ('values', 'Iterable<T>')],
          'void'
        ),
      ('List', 'insert') => ([('index', 'int'), ('value', 'T')], 'void'),
      ('List', 'insertAll') => (
          [('index', 'int'), ('values', 'Iterable<T>')],
          'void'
        ),
      ('List', 'removeAt') => ([('index', 'int')], 'T'),
      ('List', 'removeLast') => (<(String, String)>[], 'T'),
      ('List', 'sort') => (<(String, String)>[], 'void'),
      ('List', 'sublist') => ([('start', 'int')], 'List<T>'),
      ('List', 'getRange') => (
          [('start', 'int'), ('end', 'int')],
          'Iterable<T>'
        ),
      ('List', 'indexOf') => ([('value', 'T')], 'int'),
      ('Set', 'lookup') => ([('value', 'Object?')], 'T?'),
      ('Set', 'add') => ([('value', 'T')], 'bool'),
      ('Set', 'addAll') => ([('values', 'Iterable<T>')], 'void'),
      ('Set' || 'List', 'remove') => ([('value', 'Object?')], 'bool'),
      ('Set' || 'List', 'clear') => (<(String, String)>[], 'void'),
      ('Iterable', 'contains') => ([('value', 'Object?')], 'bool'),
      ('Iterable', 'elementAt') => ([('index', 'int')], 'T'),
      ('Iterable', 'toList') => (<(String, String)>[], 'List<T>'),
      ('Iterable', 'toSet') => (<(String, String)>[], 'Set<T>'),
      ('Iterable', 'any' || 'every' || 'where') => (
          [('test', '(T) -> bool')],
          name == 'where' ? 'Iterable<T>' : 'bool'
        ),
      ('Iterable', 'forEach') => ([('action', '(T) -> void')], 'void'),
      ('Map', 'containsKey') => ([('key', 'Object?')], 'bool'),
      ('Map', 'remove') => ([('key', 'Object?')], 'V?'),
      ('Map', 'clear') => (<(String, String)>[], 'void'),
      ('Map', 'addAll') => ([('other', 'Map<K, V>')], 'void'),
      ('Map', 'putIfAbsent') => ([('key', 'K'), ('ifAbsent', '() -> V')], 'V'),
      ('Map', 'forEach') => ([('action', '(K, V) -> void')], 'void'),
      ('String', 'contains' || 'startsWith') => (
          [('other', 'Pattern')],
          'bool'
        ),
      ('String', 'endsWith') => ([('other', 'String')], 'bool'),
      ('String', 'substring') => ([('start', 'int')], 'String'),
      ('String', 'codeUnitAt') => ([('index', 'int')], 'int'),
      ('String', 'toUpperCase' || 'toLowerCase' || 'trim') => (
          <(String, String)>[],
          'String'
        ),
      ('String', 'split') => ([('pattern', 'Pattern')], 'List<String>'),
      ('String', 'indexOf' || 'lastIndexOf') => (
          [('pattern', 'Pattern')],
          'int'
        ),
      ('String', 'replaceAll' || 'replaceFirst') => (
          [('from', 'Pattern'), ('to', 'String')],
          'String'
        ),
      _ => null,
    };
  }

  String? _getterShape(String family, String name) {
    return switch ((family, name)) {
      ('String', 'chars' || 'lines') => 'List<String>',
      ('Iterable' || 'List' || 'Set' || 'Map' || 'String', 'isEmpty') => 'bool',
      ('Iterable' || 'List' || 'Set' || 'Map' || 'String', 'isNotEmpty') =>
        'bool',
      ('Iterable', 'length') => 'int',
      ('Iterable' || 'List' || 'Set', 'first' || 'last' || 'single') => 'T',
      ('List', 'reversed') => 'Iterable<T>',
      ('Map', 'keys') => 'Iterable<K>',
      ('Map', 'values') => 'Iterable<V>',
      _ => null,
    };
  }

  String _dartHead(String type) {
    var bare = type.startsWith('readonly ') ? type.substring(9) : type;
    if (isNullableType(bare)) bare = bare.substring(0, bare.length - 1);
    return _genericHead(bare);
  }

  DartMember? _sdkMember(String type, String name) {
    return _nativeShape(type)?.members[name];
  }

  String? _dartCall(String type, String name, CallExpression node,
      {List<String>? explicitTypes}) {
    final member = _sdkMember(type, name);
    if (member == null || member.getter) return null;
    final callee = node.callee is TypeApplication
        ? (node.callee as TypeApplication).callee
        : node.callee;
    if (callee is MemberAccess &&
        model.references[callee.object]?.nativeTop?.isType == true) {
      fail('Instance member $name is used on the type', callee);
    }
    final symbol = _dartMemberSymbol(member, member.type);
    model.references[node.callee] = symbol;
    return _nativeCall(node, symbol, explicitTypes: explicitTypes);
  }

  String? _collectionGetter(String type, String name) {
    final found = _collectionVars(type);
    if (found == null) return null;
    final (family, vars) = found;
    final shape = _getterShape(family, name) ??
        ((family == 'List' || family == 'Set')
            ? _getterShape('Iterable', name)
            : null);
    if (shape == null) return null;
    return _subst(shape, vars);
  }

  String? _collectionCall(String type, String name, CallExpression node,
      {bool readonly = false}) {
    final found = _collectionVars(type);
    if (found == null) return null;
    final family = found.$1;
    final vars = {
      for (final entry in found.$2.entries)
        entry.key:
            readonly ? _readonlyView('readonly this', entry.value) : entry.value
    };
    if (family == 'String') {
      final text = _textCall(name, node);
      if (text != null) return text;
    }
    final element = vars['T'];
    if (element != null &&
        (family == 'List' || family == 'Set' || family == 'Iterable')) {
      final eager = _eagerCollection(element, name, node);
      if (eager != null) return eager;
    }
    if (family == 'List' && name == 'sort' && node.arguments.isNotEmpty) {
      final parameter =
          Parameter('compare', _subst('(T, T) -> int', vars), false, node.span);
      final function =
          FunctionDeclaration(name, [parameter], 'void', null, null, node.span);
      final symbol = Symbol(name, name, 'void').withFunction(function);
      model.declarations[function] = symbol;
      model.references[node.callee] = symbol;
      applyArguments(node, [parameter], function);
      return 'void';
    }
    final shape = _methodShape(family, name) ??
        ((family == 'List' || family == 'Set')
            ? _methodShape('Iterable', name)
            : null);
    if (shape == null) return null;
    final parameters = [
      for (final (parameter, parameterType) in shape.$1)
        Parameter(parameter, _subst(parameterType, vars), false, node.span),
    ];
    final returns = _subst(shape.$2, vars);
    final function =
        FunctionDeclaration(name, parameters, returns, null, null, node.span);
    final symbol = Symbol(name, name, returns).withFunction(function);
    model.declarations[function] = symbol;
    model.references[node.callee] = symbol;
    applyArguments(node, parameters, function);
    return returns;
  }

  String? _eagerCollection(String element, String name, CallExpression node) {
    final span = node.span;
    Parameter param(String parameterName, String type) =>
        Parameter(parameterName, type, false, span);
    switch (name) {
      case 'map':
        final transform = _argumentValue(node, 'transform', 0);
        if (node.arguments.length != 1 || transform == null) {
          fail('map expects one argument', node);
        }
        final saved = _expected;
        _expected = '($element) -> Object';
        final callback = expression(transform);
        _expected = saved;
        if (!compatible(callback, '($element) -> Object')) {
          fail(
              'Argument type $callback is incompatible with ($element) -> Object',
              node);
        }
        final result = _functionParts(callback).$2;
        if (result == 'void') fail('map transform must not be void', node);
        return _bindCollection(
            name,
            '_qmap',
            [param('transform', '($element) -> Object')],
            'List<$result>',
            node,
            'map(transform: $callback) -> List<$result>');
      case 'fold':
        final initial = _argumentValue(node, 'initial', 0);
        final combine = _argumentValue(node, 'combine', 1);
        if (node.arguments.length != 2 || initial == null || combine == null) {
          fail('fold expects two arguments', node);
        }
        final seed = expression(initial);
        if (seed == 'void') fail('fold initial must not be void', node);
        return _bindCollection(
            name,
            '_qfold',
            [
              param('initial', seed),
              param('combine', '($seed, $element) -> $seed'),
            ],
            seed,
            node,
            'fold(initial: $seed, combine: ($seed, $element) -> $seed) -> $seed');
      case 'reduce':
        return _bindCollection(
            name,
            '_qreduce',
            [param('combine', '($element, $element) -> $element')],
            element,
            node,
            'reduce(combine: ($element, $element) -> $element) -> $element');
      case 'sum':
        if (node.arguments.isNotEmpty) fail('sum expects no arguments', node);
        if (element != 'int' && element != 'double' && element != 'num') {
          fail('sum must be numeric', node);
        }
        return _bindCollection(
            name, '_qsum', const [], element, node, 'sum() -> $element');
      case 'min' || 'max':
        if (node.arguments.isNotEmpty) {
          fail('$name expects no arguments', node);
        }
        if (element != 'int' && element != 'double' && element != 'num') {
          fail('$name must be numeric', node);
        }
        return _bindCollection(name, name == 'min' ? '_qmin' : '_qmax',
            const [], '$element?', node, '$name() -> $element?');
      case 'count':
        if (node.arguments.isEmpty) {
          return _bindCollection(
              name, '_qcount', const [], 'int', node, 'count() -> int');
        }
        return _bindCollection(
            name,
            '_qcountWhere',
            [param('test', '($element) -> bool')],
            'int',
            node,
            'count(test: ($element) -> bool) -> int');
      case 'find' || 'findLast':
        final dart = name == 'find' ? '_qfind' : '_qfindLast';
        return _bindCollection(
            name,
            dart,
            [param('test', '($element) -> bool')],
            '$element?',
            node,
            '$name(test: ($element) -> bool) -> $element?');
      case 'zip':
        final other = _argumentValue(node, 'other', 0);
        if (node.arguments.length != 1 || other == null) {
          fail('zip expects one argument', node);
        }
        final otherType = expression(other);
        var stored = otherType.startsWith('readonly ')
            ? otherType.substring(9)
            : otherType;
        if (isNullableType(stored)) fail('zip expects an iterable', other);
        stored = unwrap(stored);
        final otherElement = _sequenceElement(stored);
        if (otherElement == null) fail('zip expects an iterable', other);
        return _bindCollection(
            name,
            '_qzip',
            [param('other', stored)],
            'List<($element, $otherElement)>',
            node,
            'zip(other: $stored) -> List<($element, $otherElement)>');
      case 'take' || 'skip' || 'drop':
        final dart = switch (name) {
          'take' => '_qtake',
          'drop' => '_qdrop',
          _ => '_qskip',
        };
        return _bindCollection(name, dart, [param('count', 'int')],
            'List<$element>', node, '$name(count: int) -> List<$element>');
      case 'takeLast' || 'dropLast':
        return _bindCollection(
            name,
            name == 'takeLast' ? '_qtakeLast' : '_qdropLast',
            [param('count', 'int')],
            'List<$element>',
            node,
            '$name(count: int) -> List<$element>');
      case 'sorted':
        if (node.arguments.isEmpty) {
          if (element != 'int' &&
              element != 'double' &&
              element != 'num' &&
              element != 'String') {
            fail(
                'sorted must be numeric or String, or pass a comparison', node);
          }
          return _bindCollection(name, '_qsorted', const [], 'List<$element>',
              node, 'sorted() -> List<$element>');
        }
        return _bindCollection(
            name,
            '_qsortedBy',
            [param('compare', '($element, $element) -> int')],
            'List<$element>',
            node,
            'sorted(compare: ($element, $element) -> int) -> List<$element>');
      case 'unique':
        if (node.arguments.isNotEmpty) {
          fail('unique expects no arguments', node);
        }
        return _bindCollection(name, '_qunique', const [], 'List<$element>',
            node, 'unique() -> List<$element>');
      case 'flat':
        if (node.arguments.isNotEmpty) fail('flat expects no arguments', node);
        final inner = _collectionElement(element);
        if (inner == null) {
          fail('flat must be a collection of collections', node);
        }
        return _bindCollection(name, '_qflat', const [], 'List<$inner>', node,
            'flat() -> List<$inner>');
      case 'group':
        final keyOf = _argumentValue(node, 'key', 0);
        if (node.arguments.length != 1 || keyOf == null) {
          fail('group expects one argument', node);
        }
        final saved = _expected;
        _expected = '($element) -> Object';
        final callback = expression(keyOf);
        _expected = saved;
        if (!compatible(callback, '($element) -> Object')) {
          fail(
              'Argument type $callback is incompatible with ($element) -> Object',
              node);
        }
        final key = _functionParts(callback).$2;
        if (key == 'void') fail('group key must not be void', node);
        return _bindCollection(
            name,
            '_qgroup',
            [param('key', '($element) -> $key')],
            'Map<$key, List<$element>>',
            node,
            'group(key: $callback) -> Map<$key, List<$element>>');
      case 'join':
        if (node.arguments.isEmpty) {
          return _bindCollection(
              name, '_qjoin', const [], 'String', node, 'join() -> String');
        }
        return _bindCollection(
            name,
            '_qjoinSep',
            [param('separator', 'String')],
            'String',
            node,
            'join(separator: String) -> String');
      default:
        return null;
    }
  }

  String? _textCall(String name, CallExpression node) {
    switch (name) {
      case 'substring':
        return _substringCall(node);
      case 'indexOf' || 'lastIndexOf':
        if (node.arguments.isEmpty || node.arguments.length > 2) {
          fail('$name expects one or two arguments', node);
        }
        final parameters = [
          Parameter('pattern', 'Pattern', false, node.span),
          if (node.arguments.length == 2)
            Parameter('start', 'int', false, node.span),
        ];
        final signature = node.arguments.length == 1
            ? '$name(pattern: Pattern) -> int'
            : '$name(pattern: Pattern, start: int) -> int';
        return _bindCollection(name, name, parameters, 'int', node, signature);
      case 'startsWith':
        if (node.arguments.isEmpty || node.arguments.length > 2) {
          fail('startsWith expects one or two arguments', node);
        }
        final parameters = [
          Parameter('pattern', 'Pattern', false, node.span),
          if (node.arguments.length == 2)
            Parameter('index', 'int', false, node.span),
        ];
        final signature = node.arguments.length == 1
            ? 'startsWith(pattern: Pattern) -> bool'
            : 'startsWith(pattern: Pattern, index: int) -> bool';
        return _bindCollection(
            'startsWith', 'startsWith', parameters, 'bool', node, signature);
      case 'take' || 'drop' || 'takeLast' || 'dropLast':
        return _bindCollection(
            name,
            '_q${name}Text',
            [Parameter('count', 'int', false, node.span)],
            'String',
            node,
            '$name(count: int) -> String');
      case 'padStart' || 'padEnd':
        final width = _argumentValue(node, 'width', 0);
        final fill = _argumentValue(node, 'fill', 1);
        if (width == null || (fill == null && node.arguments.length != 1)) {
          fail('$name expects a width and an optional fill', node);
        }
        final parameters = [
          Parameter('width', 'int', false, node.span),
          if (fill != null) Parameter('fill', 'String', false, node.span),
        ];
        return _bindCollection(name, '_q$name', parameters, 'String', node,
            '$name(width: int, fill: String) -> String');
      case 'trimIndent':
        if (node.arguments.isNotEmpty) {
          fail('trimIndent takes no arguments', node);
        }
        return _bindCollection(name, '_qtrimIndent', const [], 'String', node,
            'trimIndent() -> String');
      default:
        return null;
    }
  }

  String? _numberCall(String type, String name, CallExpression node) {
    if (!numeric(type)) return null;
    if (name == 'clamp') {
      final bound = type == 'num' ? 'num' : type;
      return _bindCollection(
          name,
          '_qclamp',
          [
            Parameter('lower', bound, false, node.span),
            Parameter('upper', bound, false, node.span),
          ],
          type,
          node,
          'clamp(lower: $bound, upper: $bound) -> $type');
    }
    if (name == 'pad' && type == 'int') {
      return _bindCollection(
          name,
          '_qpad',
          [Parameter('width', 'int', false, node.span)],
          'String',
          node,
          'pad(width: int) -> String');
    }
    if (name == 'fixed') {
      return _bindCollection(
          name,
          '_qfixed',
          [Parameter('digits', 'int', false, node.span)],
          'String',
          node,
          'fixed(digits: int) -> String');
    }
    return null;
  }

  String? _numberGetter(String type, String name) {
    if (!numeric(type)) return null;
    return switch (name) {
      'isFinite' || 'isInfinite' || 'isNaN' || 'isNegative' => 'bool',
      'abs' => type,
      'round' || 'floor' || 'ceil' => 'int',
      'plain' => 'String',
      _ => null,
    };
  }

  String? _substringCall(CallExpression node) {
    if (node.arguments.isEmpty || node.arguments.length > 2) {
      fail('substring expects one or two arguments', node);
    }
    final parameters = [
      Parameter('start', 'int', false, node.span),
      if (node.arguments.length == 2) Parameter('end', 'int', false, node.span),
    ];
    final signature = node.arguments.length == 1
        ? 'substring(start: int) -> String'
        : 'substring(start: int, end: int) -> String';
    return _bindCollection(
        'substring', '_qsubstring', parameters, 'String', node, signature);
  }

  String _bindCollection(
    String name,
    String dartName,
    List<Parameter> parameters,
    String returns,
    CallExpression node,
    String signature,
  ) {
    final function =
        FunctionDeclaration(name, parameters, returns, null, null, node.span);
    final symbol = Symbol(name, dartName, returns,
            documentation: _collectionDocs[name], signature: signature)
        .withFunction(function);
    model.declarations[function] = symbol;
    model.references[node.callee] = symbol;
    applyArguments(node, parameters, function);
    return returns;
  }

  Expression? _argumentValue(CallExpression node, String name, int index) {
    for (final argument in node.arguments) {
      if (argument.name == name) return argument.value;
    }
    final positional = [
      for (final argument in node.arguments)
        if (argument.name == null) argument,
    ];
    if (index < positional.length) return positional[index].value;
    return null;
  }

  String doExpression(DoExpression node) {
    final saved = _doType;
    _doType = null;
    _doDepth++;
    for (final statement in node.body) {
      check(statement);
    }
    _doDepth--;
    final type = _doType;
    _doType = saved;
    if (type == null) {
      if (node.body.isNotEmpty && node.body.last is ThrowStatement) {
        return 'Never';
      }
      error('E109', 'do must finish with result', node);
    }
    return type;
  }

  bool _statementsContainAwait(List<Statement> stmts) {
    var found = false;
    for (final s in stmts) {
      walkAst(s, (n) {
        if (n is AwaitExpression ||
            n is AwaitAllExpression ||
            n is AwaitRaceExpression ||
            n is AwaitSettledExpression ||
            n is AwaitIsolateExpression ||
            n is TimeoutExpression ||
            n is LockStatement ||
            (n is UsingStatement && n.async) ||
            (n is RetryExpression && n.delay != null)) {
          found = true;
        }
      });
      if (found) return true;
    }
    return false;
  }

  String _checkBodyOrExpr(Expression? expr, List<Statement>? stmts) {
    if (expr != null) return expression(expr);
    final saved = _doType;
    _doType = null;
    _doDepth++;
    statements(stmts!, nested: true);
    _doDepth--;
    final produced = _doType ?? 'void';
    _doType = saved;
    return produced;
  }

  String retryExpression(RetryExpression node) {
    final attemptsType = expression(node.attempts);
    if (!compatible(attemptsType, 'int')) {
      fail('retry attempts must be int', node.attempts);
    }
    if (node.delay != null) {
      final delayType = expression(node.delay!);
      if (!compatible(delayType, 'Duration')) {
        fail('retry delay must be Duration', node.delay!);
      }
    }
    if (node.backoff != null) {
      if (node.delay == null) {
        fail('retry backoff requires delay:', node.backoff!);
      }
      final backoffType = expression(node.backoff!);
      if (!compatible(backoffType, 'num')) {
        fail('retry backoff must be num', node.backoff!);
      }
    }
    if (node.whenCondition != null) {
      _withIteration(node, null, () {
        if (node.whenErrorName != null) {
          final savedScope = _scope;
          _scope = _Scope(savedScope);
          final errSym = create(node.whenErrorName!, 'Object');
          _scope.symbols[node.whenErrorName!] = errSym;
          model.retryWhenSymbols[node] = errSym;
          try {
            final condType = expression(node.whenCondition!);
            if (!compatible(condType, 'bool')) {
              fail('retry when condition must be bool', node.whenCondition!);
            }
          } finally {
            _scope = savedScope;
          }
        } else {
          final savedExpected = _expected;
          if (node.whenCondition is Lambda) {
            _expected = '(Object) -> bool';
          }
          final String condType;
          try {
            condType = expression(node.whenCondition!);
          } finally {
            _expected = savedExpected;
          }
          if (!compatible(condType, 'bool') &&
              !compatible(condType, '(Object) -> bool')) {
            fail('retry when must be bool or (Object) -> bool',
                node.whenCondition!);
          }
        }
      });
    }
    final isAsync = node.delay != null ||
        _containsAwait(node.attempts) ||
        (node.backoff != null && _containsAwait(node.backoff!)) ||
        (node.whenCondition != null && _containsAwait(node.whenCondition!)) ||
        (node.bodyExpr != null && _containsAwait(node.bodyExpr!)) ||
        (node.bodyStmts != null && _statementsContainAwait(node.bodyStmts!));
    if (isAsync) {
      model.asyncRetries.add(node);
      if (_lambdaDepth > 0) {
        _lambdaAwait = true;
      } else if (_function?.isAsync != true) {
        error(
            'E803',
            'async retry (with delay or await) is only valid in an async function',
            node);
      }
    }
    return _withIteration(
        node, null, () => _checkBodyOrExpr(node.bodyExpr, node.bodyStmts));
  }

  String timeoutExpression(TimeoutExpression node) {
    if (_lambdaDepth > 0) {
      _lambdaAwait = true;
    } else if (_function?.isAsync != true) {
      error('E803', 'timeout is only valid in an async function', node);
    }
    final durType = expression(node.duration);
    if (!compatible(durType, 'Duration')) {
      fail('timeout duration must be Duration', node.duration);
    }
    final bodyType = _checkBodyOrExpr(node.bodyExpr, node.bodyStmts);
    if (node.fallbackExpr == null && node.fallbackStmts == null) {
      return bodyType;
    }
    final fallbackAsync =
        (node.fallbackExpr != null && _containsAwait(node.fallbackExpr!)) ||
            (node.fallbackStmts != null &&
                _statementsContainAwait(node.fallbackStmts!));
    if (fallbackAsync) model.asyncTimeoutFallbacks.add(node);
    final fbType = _checkBodyOrExpr(node.fallbackExpr, node.fallbackStmts);
    if (bodyType == 'void' && fbType == 'void') return 'void';
    final joined = joinTypes(bodyType, fbType, node);
    if (node.bodyExpr != null) {
      _noteUnionWrap(node.bodyExpr!, bodyType, joined, null);
    }
    if (node.fallbackExpr != null) {
      _noteUnionWrap(node.fallbackExpr!, fbType, joined, null);
    }
    return joined;
  }

  String captureExpression(CaptureExpression node) {
    final saved = _scope;
    _scope = _Scope(saved);
    final copies = <(Symbol, Symbol)>[];
    for (final name in node.names) {
      final outer = saved.lookup(name);
      if (outer == null) {
        fail(_hinted('Undefined symbol: $name', name, _visibleNames()), node);
      }
      final copy = create(name, outer.type, readonly: outer.readonly);
      _scope.symbols[name] = copy;
      copies.add((outer, copy));
    }
    model.captures[node] = copies;
    final type = expression(node.body);
    _scope = saved;
    return '() -> $type';
  }

  void _validateConversionDefinitions() {
    final signatures = <String>{};
    for (final entry in _conversionDefinitions.entries) {
      final f = entry.key;
      var signature = '${f.parameters.single.type} -> ${f.returnType}';
      for (var i = 0; i < f.typeParameters.length; i++) {
        signature = signature.replaceAll(
            RegExp(
                '(?<![a-zA-Z0-9_])${RegExp.escape(f.typeParameters[i].name)}(?![a-zA-Z0-9_])'),
            '@$i');
      }
      if (!signatures.add('${entry.value}:$signature')) {
        error('E201', 'Duplicate conversion declaration: $signature', f);
      }
    }
  }

  void _rejectConstantConversion(Expression value) {
    walkAst(value, (node) {
      if (model.implicitConversions.containsKey(node) ||
          model.explicitConversions.containsKey(node)) {
        error(
            'E401', 'Custom conversions are not compile-time constants', node);
      }
    });
  }
}
