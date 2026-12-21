part of '../emitter.dart';

mixin _DeclarationEmitter on _DartEmitterBase {
  String _header(ClassDeclaration node) {
    if (node.kind == 'sealedType') return 'sealed class';
    if (node.kind == 'interface') return 'abstract interface class';
    if (node.modifiers.isEmpty) {
      return switch (node.kind) {
        'mixin' => 'mixin',
        'mixinClass' => 'mixin class',
        'sealed' => 'sealed class',
        _ => 'class',
      };
    }
    final parts = <String>[];
    if (node.modifiers.contains('abstract')) parts.add('abstract');
    for (final word in ['base', 'interface', 'final', 'sealed', 'mixin']) {
      if (node.modifiers.contains(word)) parts.add(word);
    }
    if (node.kind != 'mixin') parts.add('class');
    return parts.join(' ');
  }

  void emitClass(ClassDeclaration node) {
    _span = node.span;
    _markProtected(node.visibility);
    if (node.kind == 'enum') {
      final isEnhanced = node.fields.isNotEmpty ||
          node.methods.isNotEmpty ||
          node.properties.isNotEmpty ||
          node.constructors.isNotEmpty ||
          node.typeParameters.isNotEmpty ||
          node.mixins.isNotEmpty ||
          node.interfaces.isNotEmpty ||
          node.cases.any((c) =>
              c.arguments.isNotEmpty ||
              c.constructorName != null ||
              c.typeArguments.isNotEmpty);
      if (!isEnhanced) {
        final values = node.cases.map((item) => item.name).join(', ');
        if (!model.jsonClasses.contains(node)) {
          line('enum ${node.name} { $values }');
          return;
        }
        line('enum ${node.name} {');
        _depth++;
        line('$values;');
        _emitJsonEnumMethods(node);
        _depth--;
        line('}');
        return;
      }
      for (final note in node.annotations) {
        _emitMetadata(note);
      }
      final enumTail = [
        if (node.mixins.isNotEmpty) 'with ${node.mixins.join(', ')}',
        if (node.interfaces.isNotEmpty)
          'implements ${node.interfaces.join(', ')}',
      ].join(' ');
      line(
          'enum ${node.name}${_typeParameters(node.typeParameters)}${enumTail.isEmpty ? '' : ' $enumTail'} {');
      _depth++;
      final savedEnumGenerics = _openGenerics;
      _openGenerics = {
        ...savedEnumGenerics,
        for (final parameter in node.typeParameters) parameter.name,
      };
      final instanceFields = node.fields
          .where((f) => !f.isStatic && !f.isEvent && f.lazyBody == null)
          .toList();
      final synthesizedNamed =
          node.constructors.isEmpty && instanceFields.isNotEmpty;
      for (var i = 0; i < node.cases.length; i++) {
        final item = node.cases[i];
        final typeArgs = item.typeArguments.isEmpty
            ? ''
            : '<${item.typeArguments.map(_dartType).join(', ')}>';
        final ctorSuffix =
            item.constructorName == null ? '' : '.${item.constructorName}';
        var argsText = '';
        if (item.arguments.isNotEmpty || item.constructorName != null) {
          final rendered = <String>[];
          var pos = 0;
          for (final arg in item.arguments) {
            final value = expression(arg.value, constantContext: true);
            if (arg.name != null) {
              rendered.add('${arg.name}: $value');
            } else if (synthesizedNamed && pos < instanceFields.length) {
              rendered.add('${instanceFields[pos].name}: $value');
              pos++;
            } else {
              rendered.add(value);
              pos++;
            }
          }
          argsText = '(${rendered.join(', ')})';
        }
        final sep = i + 1 < node.cases.length ? ',' : ';';
        line('${item.name}$typeArgs$ctorSuffix$argsText$sep');
      }
      if (synthesizedNamed) {
        final initializers = <String>[];
        final params = [
          for (final field in instanceFields)
            _constructorParameter(field, initializers),
        ];
        final initTail =
            initializers.isEmpty ? '' : ' : ${initializers.join(', ')}';
        line('const ${node.name}({${params.join(', ')}})$initTail;');
      } else {
        for (final constructor in node.constructors) {
          _emitConstructor(node, constructor);
        }
      }
      for (final field in node.fields) {
        if (field.isStatic) {
          final declared = model.declarations[field]?.type ?? field.type;
          final initial = field.initializer == null
              ? ''
              : ' = ${expression(field.initializer!)}';
          final kind = field.isConst
              ? 'static const'
              : field.mutable
                  ? 'static'
                  : 'static final';
          line('$kind ${_dartType(declared)} ${field.name}$initial;');
          continue;
        }
        _markProtected(field.visibility);
        final declared = model.declarations[field]?.type ?? field.type;
        final initializedByConstructor = node.constructors.isEmpty ||
            node.constructors.any((constructor) => constructor.parameters.any(
                (parameter) =>
                    parameter.initializing == 'this' &&
                    parameter.name == field.name));
        final initial = field.initializer != null && !initializedByConstructor
            ? ' = ${expression(field.initializer!, constantContext: true)}'
            : '';
        line('final ${_dartType(declared)} ${_fieldDart(field)}$initial;');
      }
      for (final property in node.properties) {
        _emitProperty(property);
      }
      for (final method in node.methods) {
        if (model.jsonSynthesizedMethods.contains(method)) continue;
        emitFunction(method);
      }
      if (model.jsonClasses.contains(node)) {
        _emitJsonEnumMethods(node);
      }
      _openGenerics = savedEnumGenerics;
      _depth--;
      line('}');
      return;
    }
    if (node.kind == 'extensionType') {
      final field = node.fields.single;
      final wrapped = _dartType(field.type);
      if (node.requirements.isEmpty) {
        line('extension type const ${node.name}($wrapped value) {');
      } else {
        line('extension type const ${node.name}._($wrapped value) {');
        final checks = node.requirements
            .map((item) =>
                'if (!(${expression(item)})) throw ArgumentError(\'require failed\');')
            .join(' ');
        final tryChecks = node.requirements
            .map((item) => 'if (!(${expression(item)})) return null;')
            .join(' ');
        line(
            '  factory ${node.name}($wrapped value) { $checks return ${node.name}._(value); }');
        line(
            '  static ${node.name}? \$qudsTryWrap($wrapped value) { $tryChecks return ${node.name}._(value); }');
      }
      _depth++;
      for (final method in node.methods) {
        emitFunction(method);
      }
      _depth--;
      line('}');
      return;
    }
    if (node.kind == 'interface') {
      if (supportsReadonlyClass(model, node)) _requireReadonlyRuntime();
      line(
          'abstract interface class ${node.name}${_typeParameters(node.typeParameters)}${node.superclass == null ? '' : ' implements ${_dartType(node.superclass!)}'} {');
      _depth++;
      if (supportsReadonlyClass(model, node)) {
        line(
            'Object \$qudsReadonlyView(Map<Type, $_readonlyRuntime.ReadonlyGuard<dynamic>> guards);');
        line('bool \$qudsIsLazySlot(Object slot);');
      }
      for (final field in node.fields) {
        line('${_dartType(field.type)} get ${field.name};');
      }
      for (final property in node.properties) {
        final type = _dartType(property.type);
        if (property.getter != null || property.getterBody != null) {
          line('$type get ${property.name};');
        }
        if (property.setterBody != null) {
          line('set ${property.name}($type value);');
        }
      }
      final savedGenerics = _openGenerics;
      _openGenerics = {
        ...savedGenerics,
        ...node.typeParameters.map((p) => p.name)
      };
      for (final method in node.methods) {
        emitFunction(method);
      }
      _openGenerics = savedGenerics;
      _depth--;
      line('}');
      return;
    }
    final header = _header(node);
    final tail = [
      if (node.onType != null) 'on ${node.onType}',
      if (node.superclass != null) 'extends ${_dartType(node.superclass!)}',
      if (node.mixins.isNotEmpty)
        'with ${node.mixins.map(_dartType).join(', ')}',
      if (node.interfaces.isNotEmpty)
        'implements ${node.interfaces.map(_dartType).join(', ')}',
    ].join(' ');
    if (node.kind == 'sealedType') {
      final isJson = model.jsonClasses.contains(node);
      line('$header ${node.name} {');
      line('  const ${node.name}();');
      if (isJson) {
        _depth++;
        _emitJsonSealedParentMethods(node);
        _depth--;
      }
      line('}');
      for (final item in node.cases) {
        final parameters = item.fields
            .map((field) => 'required this.${field.name}')
            .join(', ');
        final constructor = parameters.isEmpty
            ? 'const ${item.name}();'
            : 'const ${item.name}({$parameters});';
        line('class ${item.name} extends ${node.name} {');
        line('  $constructor');
        for (final field in item.fields) {
          line('  final ${_dartType(field.type)} ${field.name};');
        }
        if (isJson) {
          _depth++;
          _emitJsonSealedCaseMethod(node, item);
          _depth--;
        }
        line('}');
      }
      return;
    }
    for (final note in node.annotations) {
      _emitMetadata(note);
    }
    line(
        '$header ${node.name}${_typeParameters(node.typeParameters)}${tail.isEmpty ? '' : ' $tail'} {');
    _depth++;
    final savedClassGenerics = _openGenerics;
    _openGenerics = {
      ...savedClassGenerics,
      for (final parameter in node.typeParameters) parameter.name,
    };
    if (node.kind == 'mixin') {
      for (final field in node.fields) {
        if (field.lazyBody != null) _emitLazy(field);
      }
      for (final property in node.properties) {
        _emitProperty(property);
      }
      for (final method in node.methods) {
        emitFunction(method);
      }
      _depth--;
      line('}');
      _openGenerics = savedClassGenerics;
      return;
    }
    final inherited = _inherited(node);
    final parentConstructor =
        node.constructors.isEmpty ? _synthesizedParentConstructor(node) : null;
    if (node.modifiers.contains('singleton')) {
      line('${node.name}._();');
      line('static ${node.name}? _instance;');
      line(
          'static ${node.name} get instance => _instance ??= ${node.name}._();');
    } else if (parentConstructor != null) {
      _emitSynthesizedParentConstructor(node, parentConstructor);
    } else if (node.constructors.isEmpty) {
      final initializers = <String>[];
      final params = <String>[
        ...inherited
            .where((field) =>
                !field.isStatic &&
                field.lazyBody == null &&
                !_isInternalStateField(field))
            .map((field) {
          final required = field.requiredField && field.initializer == null
              ? 'required '
              : '';
          return '$required super.${field.name}';
        }),
        for (final field in node.fields.where((field) =>
            !field.isStatic &&
            !field.isEvent &&
            !field.isExternal &&
            field.lazyBody == null &&
            !_isInternalStateField(field)))
          _constructorParameter(field, initializers),
      ];
      final skipFfiCtor = params.isEmpty &&
          initializers.isEmpty &&
          node.requirements.isEmpty &&
          node.superclass != null &&
          (_bareType(node.superclass).endsWith('Struct') ||
              _bareType(node.superclass).endsWith('Union')) &&
          node.fields.every((f) => f.isStatic || f.isExternal);
      if (!skipFfiCtor) {
        final tail =
            initializers.isEmpty ? '' : ' : ${initializers.join(', ')}';
        final list = params.join(', ');
        final sig =
            list.isEmpty ? '${node.name}()$tail' : '${node.name}({$list})$tail';
        if (node.requirements.isEmpty) {
          line('$sig;');
        } else {
          line('$sig {');
          _depth++;
          _emitInvariantLines(node, node.requirements);
          _depth--;
          line('}');
        }
      }
    } else {
      for (final constructor in node.constructors) {
        _emitConstructor(node, constructor);
      }
    }
    for (final field in node.fields) {
      if (field.lazyBody != null) {
        _emitLazy(field);
        continue;
      }
      if (field.isStatic) {
        for (final note in field.annotations) {
          _emitMetadata(note, allowExternal: field.isExternal);
        }
        final declared = model.declarations[field]?.type ?? field.type;
        if (field.isExternal) {
          final kind =
              field.mutable ? 'external static' : 'external static final';
          line('$kind ${_dartType(declared)} ${field.name};');
          continue;
        }
        final initial = field.initializer == null
            ? ''
            : ' = ${expression(field.initializer!)}';
        final kind = field.isConst
            ? 'static const'
            : field.mutable
                ? 'static'
                : 'static final';
        line('$kind ${_dartType(declared)} ${field.name}$initial;');
        continue;
      }
      if (field.isEvent) {
        _requireReadonlyRuntime();
        final payload =
            field.type.startsWith('Event<') && field.type.endsWith('>')
                ? field.type.substring(6, field.type.length - 1)
                : '() -> void';
        final dart = _dartType(payload);
        line(
            'final $_readonlyRuntime.QudsEvent<$dart> ${_fieldDart(field)} = $_readonlyRuntime.QudsEvent<$dart>();');
        continue;
      }
      for (final note in field.annotations) {
        _emitMetadata(note, allowExternal: field.isExternal);
      }
      _markProtected(field.visibility);
      final fieldDecs = model.runtimeDecorators[field];
      final covPrefix = field.isCovariant ? 'covariant ' : '';
      final modifier = field.mutable ? '' : 'final ';
      final dartFieldType = _dartType(field.type);
      final dartFieldName = _fieldDart(field);
      if (field.isExternal) {
        line('external $covPrefix$modifier$dartFieldType $dartFieldName;');
        continue;
      }
      final initializedByConstructor =
          (node.constructors.isEmpty && !_isInternalStateField(field)) ||
              node.constructors.any((constructor) => constructor.parameters.any(
                  (parameter) =>
                      parameter.initializing == 'this' &&
                      parameter.name == field.name));
      final copied =
          (node.kind == 'value' || node.modifiers.contains('value')) &&
              node.fields.any((item) => !item.isStatic);
      if (fieldDecs != null && fieldDecs.isNotEmpty) {
        final backing = '_\$$dartFieldName';
        final rawInit = field.initializer != null &&
                !copied &&
                (node.modifiers.contains('singleton') ||
                    !initializedByConstructor)
            ? ' = ${_wrapWithRuntimeDecorators(fieldDecs, expression(field.initializer!))}'
            : '';
        line('$dartFieldType $backing$rawInit;');
        line('$dartFieldType get $dartFieldName => $backing;');
        if (field.mutable) {
          line(
              'set $dartFieldName($covPrefix$dartFieldType _\$v) { $backing = ${_wrapWithRuntimeDecorators(fieldDecs, '_\$v')}; }');
        }
      } else {
        final initial = field.initializer != null &&
                !copied &&
                (node.modifiers.contains('singleton') ||
                    !initializedByConstructor)
            ? ' = ${expression(field.initializer!)}'
            : '';
        line('$covPrefix$modifier$dartFieldType $dartFieldName$initial;');
      }
    }
    final savedInstanceGuards = _guardEnvironment;
    _guardEnvironment =
        '$_readonlyRuntime.guardsOf([...$_knownGuardsName.values, ...$_readonlyRuntime.guardsFor(this).values])';
    for (final property in node.properties) {
      _emitProperty(property);
    }
    for (final method in node.methods) {
      if (hasAnnotation(node.annotations, 'macro') && method.name == 'define') {
        continue;
      }
      if (model.jsonSynthesizedMethods.contains(method)) {
        continue;
      }
      emitFunction(method, isClassMember: true);
    }
    _emitInterfaceForwarders(node);
    _guardEnvironment = savedInstanceGuards;
    final valueFields = node.fields
        .where((field) =>
            !field.isStatic && !field.isEvent && field.lazyBody == null)
        .toList();
    if (model.jsonClasses.contains(node)) {
      _emitJsonClassMethods(node, valueFields);
    }
    if ((node.kind == 'value' || node.modifiers.contains('value')) &&
        valueFields.isNotEmpty) {
      _emitCopyWith(node, valueFields);
    }
    if (node.kind == 'value' || node.modifiers.contains('value')) {
      _requireReadonlyRuntime();
      final names = valueFields.map(_fieldDart).join(', ');
      if (!node.methods
          .any((method) => method.isOperator && method.name == '==')) {
        line('@override');
        line(
            'bool operator ==(Object other) => other is ${node.name} && $_readonlyRuntime.valueEquals(this, other, <Object?>[$names], <Object?>[${valueFields.map((field) => 'other.${_fieldDart(field)}').join(', ')}]);');
      }
      line('@override');
      line(
          'int get hashCode => $_readonlyRuntime.valueHash(this, <Object?>[$names]);');
    }
    if (supportsReadonlyClass(model, node)) _emitReadonlyDispatch(node);
    _emitConstructorBridges(node);
    _depth--;
    line('}');
    if (supportsReadonlyClass(model, node)) _emitReadonlyProxy(node);
    if (model.reflectable.contains(node)) {
      final fields = node.fields
          .where((field) => field.visibility != 'private')
          .map((field) => "'${field.name}'")
          .join(', ');
      final private = node.fields
          .where((field) => field.visibility == 'private')
          .map((field) => "'${field.name}'")
          .join(', ');
      final parameters = node.typeParameters
          .map((parameter) => "'${parameter.name}'")
          .join(', ');
      line(
          'const qudsReflect${node.name} = <String, Object?>{\'name\': \'${node.name}\', \'fields\': <String>[$fields], \'private\': <String>[$private], \'typeParameters\': <String>[$parameters]};');
    }
    _openGenerics = savedClassGenerics;
  }

  void _emitReflectableRegistry(Program program) {
    final nodes = [
      for (final node in program.statements)
        if (node is ClassDeclaration && model.reflectable.contains(node)) node
    ];
    if (nodes.isEmpty) return;
    final names = nodes.map((node) => 'qudsReflect${node.name}').join(', ');
    line('const qudsReflectable = <Object?>[$names];');
  }

  bool _hasSynthesizedJson(ClassDeclaration node, String name) => node.methods
      .any((m) => m.name == name && model.jsonSynthesizedMethods.contains(m));

  void _requireJsonConvert() {
    if (!_isPart) _imports.add("import 'dart:convert' as _qjson;");
  }

  bool _isJsonEnumType(String bare) {
    if (model.enumNames.contains(bare)) return true;
    if (model.classes[bare]?.kind == 'enum') return true;
    final direct = model.moduleSymbols[bare]?.classDeclaration;
    if (direct?.kind == 'enum') return true;
    final dot = bare.indexOf('.');
    if (dot > 0) {
      final prefix = bare.substring(0, dot);
      final name = bare.substring(dot + 1);
      final imported =
          model.moduleSymbols[prefix]?.namespace?[name]?.classDeclaration;
      if (imported?.kind == 'enum') return true;
    }
    return false;
  }

  void _emitJsonEnumMethods(ClassDeclaration node) {
    if (_hasSynthesizedJson(node, 'toJson')) {
      line('String toJson() => name;');
    }
    if (_hasSynthesizedJson(node, 'fromJson')) {
      line('static ${node.name} fromJson(Object? value) {');
      line('  if (value is String) {');
      line('    for (final item in values) {');
      line('      if (item.name == value) return item;');
      line('    }');
      line('  }');
      line(
          "  throw FormatException('Invalid ${node.name} JSON value: \$value');");
      line('}');
    }
    if (_hasSynthesizedJson(node, 'tryFromJson')) {
      _useResult = true;
      line('static Result<${node.name}, String> tryFromJson(Object? value) {');
      line('  try {');
      line('    return Ok<${node.name}, String>(fromJson(value));');
      line('  } catch (e) {');
      line('    return Error<${node.name}, String>(e.toString());');
      line('  }');
      line('}');
    }
  }

  void _emitJsonStringHelpers(ClassDeclaration node) {
    if (_hasSynthesizedJson(node, 'toJsonString')) {
      _requireJsonConvert();
      line('String toJsonString() => _qjson.jsonEncode(toJson());');
    }
    if (_hasSynthesizedJson(node, 'tryFromJson')) {
      _useResult = true;
      line(
          'static Result<${node.name}, String> tryFromJson(Map<String, Object?> data) {');
      line('  try {');
      line('    return Ok<${node.name}, String>(fromJson(data));');
      line('  } catch (e) {');
      line('    return Error<${node.name}, String>(e.toString());');
      line('  }');
      line('}');
    }
    if (_hasSynthesizedJson(node, 'fromJsonString')) {
      _requireJsonConvert();
      line('static ${node.name} fromJsonString(String source) {');
      line('  final decoded = _qjson.jsonDecode(source);');
      line('  if (decoded is! Map) {');
      line(
          "    throw FormatException('Expected JSON object for ${node.name}');");
      line('  }');
      line(
          '  return fromJson(<String, Object?>{for (final e in decoded.entries) e.key.toString(): e.value});');
      line('}');
    }
    if (_hasSynthesizedJson(node, 'tryFromJsonString')) {
      _useResult = true;
      line(
          'static Result<${node.name}, String> tryFromJsonString(String source) {');
      line('  try {');
      line('    return Ok<${node.name}, String>(fromJsonString(source));');
      line('  } catch (e) {');
      line('    return Error<${node.name}, String>(e.toString());');
      line('  }');
      line('}');
    }
  }

  void _emitJsonSealedParentMethods(ClassDeclaration node) {
    final disc = _quote(jsonDiscriminator(node));
    if (_hasSynthesizedJson(node, 'toJson')) {
      line('Map<String, Object?> toJson();');
    }
    if (_hasSynthesizedJson(node, 'fromJson')) {
      line('static ${node.name} fromJson(Map<String, Object?> data) {');
      line("  final kind = data['$disc'];");
      line('  switch (kind) {');
      for (final item in node.cases) {
        line("    case '${_quote(item.name)}':");
        final args = <String>[];
        for (final field in item.fields) {
          final key = _quote(field.name);
          final decoded = _jsonDecodeExpr(
            field.type,
            "data['$key']",
            '${item.name}.${field.name}',
          );
          if (!isNullableType(_resolveType(field.type))) {
            line(
                "      if (!data.containsKey('$key')) throw FormatException('Missing required field \"$key\" for ${item.name}');");
          }
          args.add('${field.name}: $decoded');
        }
        line('      return ${item.name}(${args.join(', ')});');
      }
      line('    default:');
      line(
          "      throw FormatException('Unknown ${node.name} JSON type: \$kind');");
      line('  }');
      line('}');
    }
    _emitJsonStringHelpers(node);
  }

  void _emitJsonSealedCaseMethod(ClassDeclaration node, ClassCase item) {
    final disc = _quote(jsonDiscriminator(node));
    final entries = <String>[
      "'$disc': '${_quote(item.name)}'",
      for (final field in item.fields)
        "'${_quote(field.name)}': ${_jsonEncodeExpr(field.type, field.name)}",
    ];
    line('@override');
    line(
        'Map<String, Object?> toJson() => <String, Object?>{${entries.join(', ')}};');
  }

  void _emitJsonClassMethods(
      ClassDeclaration node, List<FieldDeclaration> fields) {
    if (_hasSynthesizedJson(node, 'toJson')) {
      final entries = <String>[];
      for (final field in fields) {
        if (jsonFieldIgnored(field)) continue;
        final key = _quote(jsonFieldKey(field));
        final encoded = _jsonEncodeExpr(field.type, _fieldDart(field));
        entries.add("'$key': $encoded");
      }
      line(
          'Map<String, Object?> toJson() => <String, Object?>{${entries.join(', ')}};');
    }
    if (_hasSynthesizedJson(node, 'fromJson')) {
      line('static ${node.name} fromJson(Map<String, Object?> data) {');
      final args = <String>[];
      for (final field in fields) {
        if (jsonFieldIgnored(field)) {
          if (field.initializer == null &&
              isNullableType(_resolveType(field.type))) {
            args.add('${field.name}: null');
          }
          continue;
        }
        final key = _quote(jsonFieldKey(field));
        final resolved = _resolveType(field.type);
        final nullable = isNullableType(resolved);
        final hasDefault = field.initializer != null;
        final decoded = _jsonDecodeExpr(
          field.type,
          "data['$key']",
          '${node.name}.$key',
        );
        if (hasDefault) {
          final fallback = expression(field.initializer!);
          args.add(
              "${field.name}: data.containsKey('$key') ? $decoded : $fallback");
        } else if (nullable) {
          args.add("${field.name}: data.containsKey('$key') ? $decoded : null");
        } else {
          line(
              "  if (!data.containsKey('$key')) throw FormatException('Missing required field \"$key\" for ${node.name}');");
          args.add('${field.name}: $decoded');
        }
      }
      line('  return ${node.name}(${args.join(', ')});');
      line('}');
    }
    _emitJsonStringHelpers(node);
  }

  String _jsonEncodeExpr(String rawType, String expr) {
    final resolved = stripReadonlyType(_resolveType(rawType));
    final nullable = isNullableType(resolved);
    final bare = nonNullableType(resolved);
    const passthrough = {
      'String',
      'int',
      'double',
      'num',
      'bool',
      'Object',
      'dynamic'
    };
    if (passthrough.contains(bare)) return expr;
    if (nullable) {
      final v = '_qjv${_temps++}';
      return '(() { final $v = $expr; return $v == null ? null : ${_jsonEncodeNonNull(bare, v)}; })()';
    }
    return _jsonEncodeNonNull(bare, expr);
  }

  String _jsonEncodeNonNull(String bare, String expr) {
    if (bare == 'DateTime') return '($expr).toIso8601String()';
    if (bare == 'Duration') return '($expr).inMicroseconds';
    if ((bare.startsWith('List<') || bare.startsWith('Set<')) &&
        bare.endsWith('>')) {
      final inner = bare.substring(bare.indexOf('<') + 1, bare.length - 1);
      final itemVar = '_qje${_temps++}';
      return '<Object?>[for (final $itemVar in $expr) ${_jsonEncodeExpr(inner, itemVar)}]';
    }
    if (bare.startsWith('Map<') && bare.endsWith('>')) {
      final parts = splitTypeList(bare.substring(4, bare.length - 1));
      final entryVar = '_qjm${_temps++}';
      return '<String, Object?>{for (final $entryVar in ($expr).entries) $entryVar.key: ${_jsonEncodeExpr(parts[1], '$entryVar.value')}}';
    }
    return '($expr).toJson()';
  }

  String _jsonDecodeExpr(String rawType, String expr, String fieldPath) {
    final resolved = stripReadonlyType(_resolveType(rawType));
    final nullable = isNullableType(resolved);
    final bare = nonNullableType(resolved);
    final v = '_qjv${_temps++}';
    if (nullable) {
      return '(() { final $v = $expr; if ($v == null) return null; return ${_jsonDecodeNonNull(bare, v, fieldPath)}; })()';
    }
    return '(() { final $v = $expr; return ${_jsonDecodeNonNull(bare, v, fieldPath)}; })()';
  }

  String _jsonDecodeNonNull(String bare, String v, String fieldPath) {
    final p = _quote(fieldPath);
    switch (bare) {
      case 'String':
        return "$v is String ? $v : throw FormatException('Field \"$p\" expects String')";
      case 'int':
        return "$v is int ? $v : throw FormatException('Field \"$p\" expects int')";
      case 'double':
        return "$v is num ? $v.toDouble() : throw FormatException('Field \"$p\" expects double')";
      case 'num':
        return "$v is num ? $v : throw FormatException('Field \"$p\" expects num')";
      case 'bool':
        return "$v is bool ? $v : throw FormatException('Field \"$p\" expects bool')";
      case 'DateTime':
        return "$v is String ? DateTime.parse($v) : throw FormatException('Field \"$p\" expects ISO-8601 DateTime string')";
      case 'Duration':
        return "$v is int ? Duration(microseconds: $v) : throw FormatException('Field \"$p\" expects Duration microseconds int')";
      case 'dynamic':
        return v;
      case 'Object':
        return "$v != null ? $v : throw FormatException('Field \"$p\" cannot be null')";
    }
    if ((bare.startsWith('List<') || bare.startsWith('Set<')) &&
        bare.endsWith('>')) {
      final isSet = bare.startsWith('Set<');
      final inner = bare.substring(bare.indexOf('<') + 1, bare.length - 1);
      final dartInner = _dartType(inner);
      final itemVar = '_qji${_temps++}';
      final open = isSet ? '<$dartInner>{' : '<$dartInner>[';
      final close = isSet ? '}' : ']';
      return "$v is List ? ${open}for (final $itemVar in $v) ${_jsonDecodeExpr(inner, itemVar, '$fieldPath[]')}$close : throw FormatException('Field \"$p\" expects List')";
    }
    if (bare.startsWith('Map<') && bare.endsWith('>')) {
      final parts = splitTypeList(bare.substring(4, bare.length - 1));
      final dartVal = _dartType(parts[1]);
      final entryVar = '_qje${_temps++}';
      return "$v is Map ? <String, $dartVal>{for (final $entryVar in $v.entries) $entryVar.key.toString(): ${_jsonDecodeExpr(parts[1], '$entryVar.value', '$fieldPath.*')}} : throw FormatException('Field \"$p\" expects Map')";
    }
    final dartType = _dartType(bare);
    if (_isJsonEnumType(bare)) {
      return '$dartType.fromJson($v)';
    }
    final entryVar = '_qjo${_temps++}';
    return "$v is Map ? $dartType.fromJson(<String, Object?>{for (final $entryVar in $v.entries) $entryVar.key.toString(): $entryVar.value}) : throw FormatException('Field \"$p\" expects JSON object for $dartType')";
  }

  String _typeParameters(List<TypeParameter> parameters,
      [List<String> extra = const []]) {
    final saved = _openGenerics;
    _openGenerics = {..._openGenerics, for (final p in parameters) p.name};
    try {
      final body = [
        for (final parameter in parameters)
          '${parameter.name}${parameter.bound == null ? '' : ' extends ${_dartType(parameter.bound!)}'}',
        ...extra,
      ];
      if (body.isEmpty) return '';
      return '<${body.join(', ')}>';
    } finally {
      _openGenerics = saved;
    }
  }

  List<String> _intersectionChecks(FunctionDeclaration node) {
    final checks = <String>[];
    for (final parameter in node.parameters) {
      final type = model.declarations[parameter]?.type ?? parameter.type;
      if (!type.contains(' & ')) continue;
      final dart = model.declarations[parameter]!.dartName;
      for (final part in type.split(' & ').skip(1)) {
        checks.add(
            'if ($dart is! ${_dartType(part.trim())}) throw ArgumentError(\'intersection\');');
      }
    }
    return checks;
  }

  String _fieldDart(FieldDeclaration field) =>
      field.visibility == 'private' && !field.name.startsWith('_')
          ? '_${field.name}'
          : field.name;

  ConstructorDeclaration? _synthesizedParentConstructor(ClassDeclaration node) {
    final parentName = node.superclass;
    if (parentName == null) return null;
    final parent = _classes[_genericHead(parentName)];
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
    if (node.fields.any((field) =>
        !field.isStatic && !field.isEvent && names.contains(field.name))) {
      return null;
    }
    return constructor;
  }

  void _emitSynthesizedParentConstructor(
      ClassDeclaration node, ConstructorDeclaration parent) {
    final owner = _classes[_genericHead(node.superclass!)];
    final substitution = <String, String>{};
    final spec = node.superclass!;
    final open = spec.indexOf('<');
    if (owner != null && owner.typeParameters.isNotEmpty) {
      if (open > 0 && spec.endsWith('>')) {
        final args = splitTypeList(spec.substring(open + 1, spec.length - 1));
        if (args.length == owner.typeParameters.length) {
          for (var i = 0; i < args.length; i++) {
            substitution[owner.typeParameters[i].name] = args[i];
          }
        }
      } else {
        final fallback = {
          for (final p in owner.typeParameters) p.name: 'dynamic'
        };
        for (final p in owner.typeParameters) {
          final bound = p.bound;
          substitution[p.name] = bound == null || bound.isEmpty
              ? 'dynamic'
              : substituteBridgeType(bound, {...fallback, ...substitution});
        }
      }
    }
    final foreign = _foreignParentDefaults(node, parent);
    final names = <String>[];
    final arguments = <String>[];
    for (final parameter in parent.parameters) {
      final declared = parameter.initializing.isEmpty
          ? model.declarations[parameter]?.type ?? parameter.type
          : (owner?.fields
                  .where((field) => field.name == parameter.name)
                  .firstOrNull
                  ?.type ??
              parameter.type);
      final type = _dartType(substituteBridgeType(declared, substitution));
      final hidden = foreign &&
          parameter.defaultValue != null &&
          parameter.defaultValue is! Literal;
      final required = hidden ||
              parameter.defaultValue == null &&
                  parameter.kind != ParameterKind.optionalPositional
          ? 'required '
          : '';
      final value = parameter.defaultValue == null || hidden
          ? ''
          : ' = ${expression(parameter.defaultValue!)}';
      names.add('$required$type ${parameter.name}$value');
      arguments.add(parameter.name);
    }
    final initializers = <String>[];
    for (final field in node.fields.where((field) =>
        !field.isStatic &&
        !field.isEvent &&
        field.lazyBody == null &&
        !_isInternalStateField(field))) {
      names.add(_constructorParameter(field, initializers));
    }
    if (arguments.isNotEmpty) {
      initializers.insert(0, 'super(${arguments.join(', ')})');
    }
    final tail = initializers.isEmpty ? '' : ' : ${initializers.join(', ')}';
    final list = names.join(', ');
    final sig =
        list.isEmpty ? '${node.name}()$tail' : '${node.name}({$list})$tail';
    if (node.requirements.isEmpty) {
      line('$sig;');
    } else {
      line('$sig {');
      _depth++;
      _emitInvariantLines(node, node.requirements);
      _depth--;
      line('}');
    }
    if (foreign) {
      _emitSynthesizedParentBridge(node, parent, owner, substitution);
    }
  }

  bool _isInternalStateField(FieldDeclaration field) =>
      field.name.startsWith('_') &&
      !field.requiredField &&
      field.initializer != null;

  bool _foreignParentDefaults(
      ClassDeclaration node, ConstructorDeclaration parent) {
    final owner = _classes[_genericHead(node.superclass!)];
    final parentHome = owner == null ? '' : model.libraryOf[owner] ?? '';
    final home = model.libraryOf[node] ?? '';
    if (parentHome.isEmpty || parentHome == home) return false;
    return parent.parameters.any((parameter) =>
        parameter.defaultValue != null && parameter.defaultValue is! Literal);
  }

  void _emitSynthesizedParentBridge(
      ClassDeclaration node,
      ConstructorDeclaration parent,
      ClassDeclaration? owner,
      Map<String, String> substitution) {
    final rendered = _dartType(node.superclass!);
    final open = rendered.indexOf('<');
    final parentOwner = open < 0 ? rendered : rendered.substring(0, open);
    final parentSuffix = open < 0 ? '' : rendered.substring(open);
    final slots =
        owner == null ? '' : providerConstructorSlotsName(owner, parent);
    final bridge = providerSynthesizedConstructorBridgeName(node);
    final generics = _typeParameters(node.typeParameters, const []);
    final saved = _names;
    _names = {..._names};
    final statements = <String>[];
    final arguments = <String>[];
    try {
      statements.add(
          'final \$qParent = $parentOwner.$slots$parentSuffix(\$qInputs, \$qPresent);');
      for (var i = 0; i < parent.parameters.length; i++) {
        final parameter = parent.parameters[i];
        final declared = parameter.initializing.isEmpty
            ? model.declarations[parameter]?.type ?? parameter.type
            : (owner?.fields
                    .where((field) => field.name == parameter.name)
                    .firstOrNull
                    ?.type ??
                parameter.type);
        final type = _dartType(substituteBridgeType(declared, substitution));
        arguments.add('${parameter.name}: \$qParent[$i] as $type');
      }
      final fields = node.fields
          .where((field) =>
              !field.isStatic &&
              !field.isEvent &&
              field.lazyBody == null &&
              !_isInternalStateField(field))
          .toList();
      for (var i = 0; i < fields.length; i++) {
        final field = fields[i];
        final index = parent.parameters.length + i;
        final type = _dartType(field.type);
        final input = '\$qInputs[$index]';
        final fallback = field.initializer == null
            ? "throw StateError('missing')"
            : expression(field.initializer!);
        final slot = '_qchild$i';
        statements.add(
            'final $type $slot = \$qPresent[$index] ? $input as $type : $fallback;');
        arguments.add('${field.name}: $slot');
      }
    } finally {
      _names = saved;
    }
    final returned = node.typeParameters.isEmpty
        ? node.name
        : '${node.name}<${node.typeParameters.map((p) => p.name).join(', ')}>';
    line('static $returned $bridge$generics'
        '(List<Object?> \$qInputs, List<bool> \$qPresent) '
        '{ ${statements.join(' ')} return ${node.name}(${arguments.join(', ')}); }');
  }

  void _emitConstructorBridges(ClassDeclaration node) {
    final savedOpen = _openGenerics;
    _openGenerics = {
      ..._openGenerics,
      for (final parameter in node.typeParameters) parameter.name
    };
    try {
      _emitConstructorBridgeBodies(node);
    } finally {
      _openGenerics = savedOpen;
    }
  }

  void _emitConstructorBridgeBodies(ClassDeclaration node) {
    for (final constructor in node.constructors) {
      if (constructor.factory ||
          constructor.parameters.every((parameter) =>
              parameter.defaultValue == null ||
              parameter.defaultValue is Literal)) {
        continue;
      }
      final symbolType = model.declarations[node]?.type ?? node.name;
      final returned = node.typeParameters.isEmpty
          ? node.name
          : '${node.name}<${node.typeParameters.map((p) => p.name).join(', ')}>';
      final name = providerConstructorBridgeName(node, constructor);
      final generics = _typeParameters(node.typeParameters, const []);
      final saved = _names;
      _names = {..._names};
      final statements = <String>[];
      final arguments = <String>[];
      final casts = <String>[];
      try {
        for (var i = 0; i < constructor.parameters.length; i++) {
          final parameter = constructor.parameters[i];
          final declared =
              model.declarations[parameter]?.type ?? parameter.type;
          final dartType = _dartType(declared == '<field>'
              ? node.fields
                      .where((field) => field.name == parameter.name)
                      .firstOrNull
                      ?.type ??
                  symbolType
              : declared);
          final input = '\$qInputs[$i]';
          final supplied =
              '\$qPresent[$i] ? $input as $dartType : ${parameter.defaultValue == null ? 'null as $dartType' : expression(parameter.defaultValue!)}';
          final slot = '\$qCtorSlot$i';
          statements.add('final $dartType $slot = $supplied;');
          _names[model.declarations[parameter]?.dartName ?? parameter.name] =
              slot;
          arguments.add(slot);
          casts.add('\$qSlots[$i] as $dartType');
        }
      } finally {
        _names = saved;
      }
      final applied = node.typeParameters.isEmpty
          ? ''
          : '<${node.typeParameters.map((p) => p.name).join(', ')}>';
      final ctor =
          '${node.name}$applied${constructor.name == null ? '' : '.${constructor.name}'}';
      final slots = providerConstructorSlotsName(node, constructor);
      line('static List<Object?> $slots$generics'
          '(List<Object?> \$qInputs, List<bool> \$qPresent) '
          '{ ${statements.join(' ')} return <Object?>[${arguments.join(', ')}]; }');
      line('static $returned $name$generics'
          '(List<Object?> \$qInputs, List<bool> \$qPresent) '
          '{ final \$qSlots = $slots$applied(\$qInputs, \$qPresent); '
          'return $ctor(${casts.join(', ')}); }');
    }
  }

  String _constructorParameter(
      FieldDeclaration field, List<String> initializers) {
    final fieldDecs = model.runtimeDecorators[field];
    final hasDecs = fieldDecs != null && fieldDecs.isNotEmpty;
    final targetSlot = hasDecs ? '_\$${_fieldDart(field)}' : _fieldDart(field);
    final initializer = field.initializer;
    if (initializer != null && initializer is! Literal) {
      // Collection and call defaults run afresh for every construction. A
      // sentinel also keeps an explicit nullable value distinct from omission.
      _useOptional = true;
      final type = _dartType(field.type);
      final rawExpr =
          'identical(${field.name}, missing) ? ${expression(initializer)} : ${field.name} as $type';
      final initExpr =
          hasDecs ? _wrapWithRuntimeDecorators(fieldDecs, rawExpr) : rawExpr;
      initializers.add('$targetSlot = $initExpr');
      return 'Object? ${field.name} = missing';
    }
    final required =
        field.requiredField && field.initializer == null ? 'required ' : '';
    final value =
        field.initializer == null ? '' : ' = ${expression(field.initializer!)}';
    if (hasDecs) {
      initializers.add(
          '$targetSlot = ${_wrapWithRuntimeDecorators(fieldDecs, field.name)}');
      return '$required${_dartType(field.type)} ${field.name}$value';
    }
    if (field.visibility == 'private') {
      initializers.add('${_fieldDart(field)} = ${field.name}');
      return '$required${_dartType(field.type)} ${field.name}$value';
    }
    return '${required}this.${field.name}$value';
  }

  void _emitConstructor(
      ClassDeclaration type, ConstructorDeclaration constructor) {
    final parentName = type.superclass;
    final parent =
        parentName == null ? null : _classes[_genericHead(parentName)];
    final namedSuper = parent != null && parent.constructors.isEmpty;
    final params = constructor.parameters.map((parameter) {
      final declared = model.declarations[parameter]!;
      if (parameter.initializing == 'this') {
        final field = type.fields
            .where((item) => item.name == parameter.name)
            .firstOrNull;
        if (field != null && field.visibility == 'private') {
          return '${_dartType(declared.type)} ${parameter.name}';
        }
        return 'this.${parameter.name}';
      }
      if (parameter.initializing == 'super' && !namedSuper) {
        return 'super.${parameter.name}';
      }
      return '${_dartType(declared.type)} ${declared.dartName}';
    }).join(', ');
    final private = constructor.parameters.where((parameter) {
      if (parameter.initializing != 'this') return false;
      final field =
          type.fields.where((item) => item.name == parameter.name).firstOrNull;
      return field != null && field.visibility == 'private';
    });
    for (final note in constructor.annotations) {
      _emitMetadata(note, allowExternal: constructor.isExternal);
    }
    final isConst =
        constructor.constant || (type.kind == 'enum' && !constructor.factory);
    final prefix = '${isConst ? 'const ' : ''}'
        '${constructor.factory ? 'factory ' : ''}';
    final name = constructor.name == null
        ? type.name
        : '${type.name}.${constructor.name}';
    if (constructor.isExternal) {
      line('external $prefix$name($params);');
      return;
    }
    final lifted = _liftedFields(type, constructor);
    final liftedAsserts = (constructor.constant && constructor.body != null)
        ? constructor.body!
            .whereType<RequireStatement>()
            .where((r) => r.kind == 'assert')
            .toList()
        : const <RequireStatement>[];
    if (constructor.superCall case final sc? when sc.isRedirect) {
      final target = type.constructors
          .where((c) => c.name == sc.name && !c.factory)
          .firstOrNull;
      final args = _redirectArgs(target, sc.arguments, isConst);
      final suffix = sc.name == null ? '' : '.${sc.name}';
      final redirectPrefix = '${isConst ? 'const ' : ''}';
      line('$redirectPrefix$name($params) : this$suffix(${args.join(', ')});');
      return;
    }
    String? superInit;
    if (constructor.superCall case final sc?) {
      final superArgs = <String>[];
      if (namedSuper) {
        final parentFields = (model.classFields[parent] ?? parent.fields)
            .where((f) =>
                !f.isStatic &&
                !f.isEvent &&
                !f.isExternal &&
                f.lazyBody == null)
            .toList();
        final superFormalNames = constructor.parameters
            .where((p) => p.initializing == 'super')
            .map((p) => p.name)
            .toSet();
        for (final p
            in constructor.parameters.where((p) => p.initializing == 'super')) {
          superArgs.add('${p.name}: ${model.declarations[p]!.dartName}');
        }
        final remainingFields = parentFields
            .where((f) => !superFormalNames.contains(f.name))
            .toList();
        var pos = 0;
        for (final arg in sc.arguments) {
          final value =
              expression(arg.value, constantContext: constructor.constant);
          if (arg.name != null) {
            superArgs.add('${arg.name}: $value');
          } else if (pos < remainingFields.length) {
            superArgs.add('${remainingFields[pos].name}: $value');
            pos++;
          } else {
            superArgs.add(value);
            pos++;
          }
        }
      } else {
        for (final arg in sc.arguments) {
          final value =
              expression(arg.value, constantContext: constructor.constant);
          if (arg.name != null) {
            superArgs.add('${arg.name}: $value');
          } else {
            superArgs.add(value);
          }
        }
      }
      final superSuffix = sc.name == null ? '' : '.${sc.name}';
      superInit = 'super$superSuffix(${superArgs.join(', ')})';
    } else if (namedSuper) {
      superInit =
          'super(${constructor.parameters.where((p) => p.initializing == 'super').map((p) => '${p.name}: ${model.declarations[p]!.dartName}').join(', ')})';
    }
    String liftedInit(Statement stmt) {
      if (stmt is Binding) {
        return '${model.references[stmt]!.dartName} = ${expression(stmt.value, constantContext: isConst)}';
      }
      final assign = stmt as MemberAssignment;
      final field = type.fields
          .where((item) => item.name == assign.name && !item.isStatic)
          .first;
      final dartField = model.references[assign]?.dartName ?? _fieldDart(field);
      return '$dartField = ${expression(assign.value, constantContext: isConst)}';
    }

    final inits = [
      ...private.map((parameter) => '_${parameter.name} = ${parameter.name}'),
      ..._copyInitializers(type, constructor),
      for (final stmt in lifted) liftedInit(stmt),
      for (final check in liftedAsserts)
        check.message == null
            ? 'assert(${expression(check.condition, constantContext: isConst)})'
            : 'assert(${expression(check.condition, constantContext: isConst)}, ${expression(check.message!, constantContext: isConst)})',
      if (isConst && !constructor.factory)
        for (final req in type.requirements)
          'assert(${expression(req, constantContext: true)}, \'Invariant failed for ${type.name}\')',
      if (superInit != null) superInit,
    ];
    final tail = inits.isEmpty ? '' : ' : ${inits.join(', ')}';
    final emitRuntimeInvariants =
        !isConst && !constructor.factory && type.requirements.isNotEmpty;
    final allLifted = constructor.body != null &&
        constructor.body!.length == lifted.length + liftedAsserts.length;
    if ((constructor.body == null || allLifted) &&
        constructor.expressionBody == null) {
      if (!emitRuntimeInvariants) {
        line('$prefix$name($params)$tail;');
        return;
      }
      line('$prefix$name($params)$tail {');
      _depth++;
      _emitInvariantLines(type, type.requirements);
      _depth--;
      line('}');
      return;
    }
    if (constructor.expressionBody case final value?) {
      if (constructor.factory) {
        line('$prefix$name($params) => ${expression(value)};');
      } else if (value is Identifier) {
        line('$prefix$name($params) : this.${value.name};');
      } else {
        line('$prefix$name($params) => ${expression(value)};');
      }
      return;
    }
    line('$prefix$name($params)$tail {');
    _depth++;
    final savedBindings = _skipBindings;
    final savedMembers = _skipMemberAssignments;
    _skipBindings = {
      for (final s in lifted)
        if (s is Binding) s
    };
    _skipMemberAssignments = {
      for (final s in lifted)
        if (s is MemberAssignment) s
    };
    statements(constructor.body!);
    _skipBindings = savedBindings;
    _skipMemberAssignments = savedMembers;
    if (emitRuntimeInvariants) {
      _emitInvariantLines(type, type.requirements);
    }
    _depth--;
    line('}');
  }

  List<String> _redirectArgs(
    ConstructorDeclaration? target,
    List<Argument> arguments,
    bool constantContext,
  ) {
    if (target == null) {
      return [
        for (final arg in arguments)
          arg.name != null
              ? '${arg.name}: ${expression(arg.value, constantContext: constantContext)}'
              : expression(arg.value, constantContext: constantContext),
      ];
    }
    final namedKinds = {
      ParameterKind.optionalNamed,
      ParameterKind.requiredNamed,
    };
    final out = <String>[];
    for (final arg in arguments) {
      final rendered = expression(arg.value, constantContext: constantContext);
      if (arg.name != null) {
        final param =
            target.parameters.where((p) => p.name == arg.name).firstOrNull;
        if (param != null && !namedKinds.contains(param.kind)) {
          out.add(rendered);
        } else {
          out.add('${arg.name}: $rendered');
        }
      } else {
        out.add(rendered);
      }
    }
    return out;
  }

  List<Statement> _liftedFields(
      ClassDeclaration type, ConstructorDeclaration constructor) {
    final body = constructor.body;
    if (body == null || constructor.factory) return const [];
    final lifted = <Statement>[];
    final seenFields = <String>{};
    for (final statement in body) {
      if (statement is Binding &&
          statement.operator == '=' &&
          model.assignments.contains(statement)) {
        final symbol = model.references[statement];
        final field = type.fields
            .where((item) => item.name == statement.name && !item.isStatic)
            .firstOrNull;
        if (symbol == null || !symbol.field || field == null) {
          continue;
        }
        final needsLift = constructor.constant ||
            !field.mutable ||
            (field.initializer == null &&
                field.lazyBody == null &&
                !isNullableType(field.type));
        if (!needsLift || !seenFields.add(field.name)) {
          continue;
        }
        lifted.add(statement);
      } else if (statement is MemberAssignment &&
          statement.object is ThisExpression &&
          statement.operator == '=') {
        final field = type.fields
            .where((item) => item.name == statement.name && !item.isStatic)
            .firstOrNull;
        if (field == null) continue;
        final needsLift = constructor.constant ||
            !field.mutable ||
            (field.initializer == null &&
                field.lazyBody == null &&
                !isNullableType(field.type));
        if (!needsLift || !seenFields.add(field.name)) {
          continue;
        }
        lifted.add(statement);
      }
    }
    return lifted;
  }

  void _hoistOnce(List<Statement>? body) {
    if (body == null) return;
    final found = <OnceStatement>[];
    for (final statement in body) {
      walkAst(statement, (node) {
        if (node is OnceStatement) found.add(node);
      }, skipChildren: (node) => node is FunctionDeclaration || node is Lambda);
    }
    for (final once in found) {
      final flag = '_qo${_temps++}';
      _onceFlags[once] = flag;
      line('var $flag = false;');
    }
  }

  String _lazySlotName(FieldDeclaration field) => r'_$qudsLazy_' + field.name;

  void _emitLazy(FieldDeclaration field) {
    if (field.isStatic) {
      _emitLegacyLazy(field);
      return;
    }
    _requireReadonlyRuntime();
    final declared = model.declarations[field]?.type ?? field.type;
    final slot = _lazySlotName(field);
    line(
        'final $_readonlyRuntime.LazySlot<${_dartType(declared)}> $slot = $_readonlyRuntime.LazySlot<${_dartType(declared)}>();');
    line(
        '${_dartType(declared)} get ${_fieldDart(field)} => $slot.mutableValue(() {');
    _depth++;
    _hoistOnce(field.lazyBody);
    statements(field.lazyBody!);
    _depth--;
    line('});');
  }

  void _emitLegacyLazy(FieldDeclaration field) {
    final declared = model.declarations[field]?.type ?? field.type;
    final dartType = _dartType(declared);
    final store = '_ql${_temps++}';
    final ready = '_qr${_temps++}';
    final prefix = field.isStatic ? 'static ' : '';
    final nullable =
        declared.endsWith('?') || declared == 'dynamic' || declared == 'Null';
    final storeType = nullable ? dartType : '$dartType?';
    _markProtected(field.visibility);
    line('$prefix$storeType $store;');
    line('${prefix}var $ready = false;');
    line('$prefix$dartType get ${_fieldDart(field)} {');
    _depth++;
    line('if (!$ready) {');
    _depth++;
    line('$store = () {');
    _depth++;
    _hoistOnce(field.lazyBody);
    statements(field.lazyBody!);
    _depth--;
    line('}();');
    line('$ready = true;');
    _depth--;
    line('}');
    line('return ${nullable ? store : '$store!'};');
    _depth--;
    line('}');
  }

  void _emitProperty(PropertyDeclaration node) {
    final dart = node.visibility == 'private' && !node.name.startsWith('_')
        ? '_${node.name}'
        : node.name;
    final st = node.isStatic ? 'static ' : '';
    if (node.isExternal) {
      if (node.externalHasGetter) {
        for (final note in node.annotations) {
          _emitMetadata(note, allowExternal: true);
        }
        _markProtected(node.visibility);
        line('external $st${_dartType(node.type)} get $dart;');
      }
      if (node.externalHasSetter) {
        for (final note in node.annotations) {
          _emitMetadata(note, allowExternal: true);
        }
        _markProtected(node.visibility);
        final param = node.setter ?? 'value';
        line('external ${st}set $dart(${_dartType(node.type)} $param);');
      }
      return;
    }
    _markProtected(node.visibility);
    if (node.getter != null) {
      line(
          '$st${_dartType(node.type)} get $dart => ${expression(node.getter!)};');
    } else if (node.getterBody != null) {
      line('$st${_dartType(node.type)} get $dart {');
      _depth++;
      statements(node.getterBody!);
      _depth--;
      line('}');
    }
    if (node.setterBody != null) {
      final param = node.setter ?? 'value';
      line('${st}set $dart(${_dartType(node.type)} $param) {');
      _depth++;
      statements(node.setterBody!);
      _depth--;
      line('}');
    }
  }

  List<String> _copyInitializers(
      ClassDeclaration type, ConstructorDeclaration constructor) {
    if (constructor.factory || constructor.expressionBody != null) {
      return const [];
    }
    final isValue = type.kind == 'value' || type.modifiers.contains('value');
    final inits = <String>[];
    for (final field in type.fields) {
      if (field.isStatic || field.initializer == null) continue;
      final formal = constructor.parameters.any((parameter) =>
          parameter.initializing == 'this' && parameter.name == field.name);
      if (formal || _bodyAssigns(constructor.body, field.name)) continue;
      final otherCtorInitializes = type.constructors.any((other) =>
          other != constructor &&
          other.parameters
              .any((p) => p.initializing == 'this' && p.name == field.name));
      if (!isValue && !otherCtorInitializes) continue;
      inits.add(
          '${_fieldDart(field)} = ${expression(field.initializer!, constantContext: constructor.constant || type.kind == 'enum')}');
    }
    return inits;
  }

  bool _bodyAssigns(List<Statement>? body, String name) {
    if (body == null) return false;
    for (final statement in body) {
      if (_statementAssigns(statement, name)) return true;
    }
    return false;
  }

  bool _statementAssigns(Statement node, String name) {
    switch (node) {
      case Binding():
        return node.name == name && model.assignments.contains(node);
      case MemberAssignment():
        return node.name == name && node.object is ThisExpression;
      case IfStatement():
        return _bodyAssigns(node.thenBody, name) ||
            _bodyAssigns(node.elseBody, name);
      case ForStatement():
        return _bodyAssigns(node.body, name) ||
            _bodyAssigns(node.elseBody, name);
      case WhileStatement():
        return _bodyAssigns(node.body, name) ||
            _bodyAssigns(node.elseBody, name);
      case GuardedStatement():
        return _statementAssigns(node.statement, name);
      case UsingStatement():
        return _bodyAssigns(node.body, name);
      case LabelStatement():
        return _statementAssigns(node.statement, name);
      default:
        return false;
    }
  }

  void _emitAnnotation(AnnotationDeclaration node) {
    final params = node.parameters.map((parameter) {
      final required = parameter.defaultValue == null ? 'required ' : '';
      final value = parameter.defaultValue == null
          ? ''
          : ' = ${expression(parameter.defaultValue!)}';
      return '$required this.${parameter.name}$value';
    }).join(', ');
    line('class ${node.name} {');
    _depth++;
    line(params.isEmpty
        ? 'const ${node.name}();'
        : 'const ${node.name}({$params});');
    for (final parameter in node.parameters) {
      line('final ${_dartType(parameter.type)} ${parameter.name};');
    }
    _depth--;
    line('}');
  }

  void _emitMetadata(Metadata note, {bool allowExternal = false}) {
    if (!allowExternal && !model.annotations.contains(note.name)) return;
    if (note.arguments.isEmpty) {
      if (allowExternal && !note.hasCallParens) {
        line('@${note.name}');
      } else {
        line('@${note.name}()');
      }
      return;
    }
    final args = note.arguments.map((argument) {
      final rendered = expression(argument.value, constantContext: true);
      return argument.name == null ? rendered : '${argument.name}: $rendered';
    }).join(', ');
    line('@${note.name}($args)');
  }

  List<Expression> _allRequirements(ClassDeclaration node) {
    final result = <Expression>[];
    final seen = <ClassDeclaration>{};
    void collect(ClassDeclaration cur) {
      if (!seen.add(cur)) return;
      if (cur.superclass != null) {
        final parent = _classes[_genericHead(cur.superclass!)];
        if (parent != null) collect(parent);
      }
      result.addAll(cur.requirements);
    }

    collect(node);
    return result;
  }

  void _emitInvariantLines(ClassDeclaration node, List<Expression> reqs) {
    final savedReceiver = _defaultReceiver;
    _defaultReceiver = 'this';
    try {
      for (final req in reqs) {
        line(
            'if (!(${expression(req)})) throw ArgumentError(\'Invariant failed for ${node.name}\');');
      }
    } finally {
      _defaultReceiver = savedReceiver;
    }
  }

  void _emitCopyWith(ClassDeclaration node, List<FieldDeclaration> fields,
      {bool readonlyResult = false}) {
    _useOptional = true;
    final params = fields.map((field) {
      if (field.visibility == 'private') {
        return 'required ${_dartType(field.type)} ${field.name}';
      }
      return 'required this.${_fieldDart(field)}';
    }).join(', ');
    final private = fields.where((field) => field.visibility == 'private');
    final tail = private.isEmpty
        ? ''
        : ' : ${private.map((field) => '${_fieldDart(field)} = ${field.name}').join(', ')}';
    if (!readonlyResult) {
      final allReqs = _allRequirements(node);
      if (allReqs.isEmpty) {
        line('${node.name}._qudsCopy({$params})$tail;');
      } else {
        line('${node.name}._qudsCopy({$params})$tail {');
        _depth++;
        _emitInvariantLines(node, allReqs);
        _depth--;
        line('}');
      }
    }
    final copy =
        fields.map((field) => 'Object? ${field.name} = missing').join(', ');
    final type = _readonlyInstanceType(node);
    line('$type copyWith({$copy}) {');
    _depth++;
    String argument(FieldDeclaration field) {
      final cast = _dartType(field.type);
      return 'identical(${field.name}, missing) ? this.${_fieldDart(field)} : ${field.name} as $cast';
    }

    final args =
        fields.map((field) => '${field.name}: ${argument(field)}').join(', ');
    final created = '$type._qudsCopy($args)';
    line(
        'return ${readonlyResult ? '${_guardDescriptor(type)}.protect($created)' : created};');
    _depth--;
    line('}');
  }

  List<FieldDeclaration> _inherited(ClassDeclaration node) =>
      (model.classFields[node] ?? const <FieldDeclaration>[])
          .where((field) =>
              !node.fields.contains(field) &&
              !field.isStatic &&
              !field.isEvent &&
              field.lazyBody == null)
          .toList();

  void emitExtension(ExtensionDeclaration node) {
    _span = node.span;
    final savedGenerics = _openGenerics;
    _openGenerics = {
      ..._openGenerics,
      ...node.typeParameters.map((p) => p.name)
    };
    final generics = _typeParameters(node.typeParameters);
    final title = node.name == null
        ? 'extension$generics'
        : 'extension ${node.name}$generics';
    line('$title on ${_dartType(node.target)} {');
    _depth++;
    for (final property in node.properties) {
      _emitProperty(property);
    }
    for (final method in node.methods) {
      emitFunction(method);
    }
    _depth--;
    line('}');
    _openGenerics = savedGenerics;
  }

  String _contextCounter(Symbol symbol) =>
      '\$qContextCounter${symbol.dartName}';

  void _iterationStatements(Statement node, List<Statement> body) {
    final index = model.loopContextIndexes[node];
    if (index != null) {
      final counter = _contextCounter(index);
      line('$counter = $counter + 1;');
      if (model.loopContextBodyIndexes.contains(node)) {
        line('final int ${index.dartName} = $counter;');
      }
    }
    statements(body);
  }
}
