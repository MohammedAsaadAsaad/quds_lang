part of '../emitter.dart';

mixin _BridgeAndReadonlyEmitter on _DartEmitterBase {
  void line(String text) {
    if (_redirect != null) {
      if (_span != null && text.trim() != '{') {
        _redirectMappings?.add((_redirectLine, _span!));
      }
      if (_exprMappings.isNotEmpty) {
        for (final entry in _exprMappings) {
          _redirectMappings?.add((_redirectLine + entry.$1, entry.$2));
        }
        _exprMappings.clear();
      }
      _redirect!.writeln('${'  ' * _depth}$text');
      _redirectLine += '\n'.allMatches(text).length + 1;
      return;
    }
    if (_span != null && text.trim() != '{') {
      mappings.add((_nextOutputLine, _span!));
    }
    if (_exprMappings.isNotEmpty) {
      for (final entry in _exprMappings) {
        mappings.add((_nextOutputLine + entry.$1, entry.$2));
      }
      _exprMappings.clear();
    }
    _out.writeln('${'  ' * _depth}$text');
    _nextOutputLine += '\n'.allMatches(text).length + 1;
  }

  String emit(Program program) {
    _programFile = program.span.file;
    _defaultBridges.addAll(model.providerDefaultFunctions);
    _defaultBridges.addAll(model.providerDefaultMethods.keys);
    _defaultBridges.addAll(model.qudsValueLowerings.values
        .map((lowering) => lowering.function)
        .where((function) =>
            function.span.file == program.span.file &&
            !function.parameters.any((p) => p.type.contains(' & ')) &&
            !model.classes.values.any((owner) =>
                owner.kind == 'interface' &&
                owner.methods.contains(function)) &&
            function.parameters.any((p) => p.needsAdapter)));
    _hasParts = program.statements.any((node) => node is PartDirective);
    _isPart =
        program.statements.any((node) => node is PartDirective && node.of);
    if (_hasParts) {
      final salt = sha256Hex(utf8.encode(program.span.file)).substring(0, 12);
      _defaultOmitted += '_$salt';
      _defaultOmittedClass += '_$salt';
      _knownGuardsName +=
          '_${sha256Hex(utf8.encode(program.span.file)).substring(0, 12)}';
      _requireReadonlyRuntime();
    }
    final topLevel = _topLevel(program.statements).toList();
    _directives(program.statements);
    if (model.autoImportedExactMath.isNotEmpty) {
      final shown = model.autoImportedExactMath.toList()..sort();
      _imports
          .add("import '${sdkDartFileName('math')}' show ${shown.join(', ')};");
    }
    _classes = {
      ...model.classes,
      for (final node in topLevel)
        if (node is ClassDeclaration) node.name: node
    };
    final configs = topLevel.whereType<ConfigDeclaration>().toList();
    if (configs.isNotEmpty) _emitConfigs(configs);
    for (final node in topLevel) {
      if (node is AnnotationDeclaration) _emitAnnotation(node);
      if (node is ClassDeclaration) emitClass(node);
      if (node is UnitDeclaration) _emitUnit(node);
      if (node is BijectionDeclaration) _emitBijection(node);
      if (node is FlagsDeclaration) _emitFlags(node);
      if (node is LiteralUnionDeclaration) _emitLiteralUnion(node);
      if (node is ExtensionDeclaration) emitExtension(node);
    }
    for (final owner in topLevel.whereType<ClassDeclaration>()) {
      if (owner.kind != 'interface') continue;
      for (final method in owner.methods) {
        if (model.providerDefaultMethods[method] == owner) {
          _emitInterfaceDefaults(owner, method);
        }
      }
    }
    _emitReflectableRegistry(program);
    for (final node in topLevel) {
      _out.writeln();
      _nextOutputLine++;
      if (node is FunctionDeclaration) {
        emitFunction(node);
      } else if (node is! ImportDeclaration &&
          node is! ClassDeclaration &&
          node is! UnitDeclaration &&
          node is! BijectionDeclaration &&
          node is! FlagsDeclaration &&
          node is! LiteralUnionDeclaration &&
          node is! ExtensionDeclaration &&
          node is! AliasDeclaration &&
          node is! AnnotationDeclaration &&
          node is! ConfigDeclaration) {
        statement(node);
      }
    }
    _emitPublicNames(program, topLevel);
    if (_useReadonlyRuntime) _emitKnownReadonlyGuards(program);
    return _suppressUnreadConsts(_withHelpers(_out.toString()));
  }

  Iterable<Statement> _topLevel(List<Statement> statements) sync* {
    for (final node in statements) {
      if (model.skipped.contains(node)) continue;
      if (node is WhenStatement) {
        yield* _topLevel(node.body);
      } else {
        yield node;
      }
    }
  }

  String _dartBijectionLiteral(Object value) {
    if (value is String) return "'${_quote(value)}'";
    return '$value';
  }

  void _emitLiteralUnion(LiteralUnionDeclaration node) {
    final info = model.literalUnions[node.name];
    if (info == null) return;
    final name = info.name;
    final base = info.baseType;
    final items = info.values.map(_dartBijectionLiteral).join(', ');
    line('typedef $name = $base;');
    line('const List<$name> \$qudsLitUnionValues_$name = <$name>[$items];');
    line('const Set<$base> \$qudsLitUnionSet_$name = <$base>{$items};');
  }

  void _emitFlags(FlagsDeclaration node) {
    final info = model.flags[node.name];
    if (info == null) return;
    final name = info.name;
    final big = info.usesBigInt;
    final rep = info.bitsType;
    String bitsLit(BigInt v) {
      if (!big) return v.toInt().toString();
      if (v == BigInt.zero) return 'BigInt.zero';
      return "BigInt.parse('${v.toString()}')";
    }

    _out.writeln();
    _nextOutputLine++;
    line('extension type const $name._($rep bits) {');
    _depth++;
    final kw = big ? 'static final' : 'static const';
    for (final entry in info.members.entries) {
      line('$kw $name ${entry.key} = $name._(${bitsLit(entry.value)});');
    }
    if (!big) {
      final allInt = info.allMask.toInt();
      line(
          'static $name? \$qudsFromBits(int raw) => (raw < 0 || (raw & ~$allInt) != 0) ? null : $name._(raw);');
    } else {
      line(
          'static $name? \$qudsFromBits(BigInt raw) => (raw.isNegative || (raw & ~all.bits) != BigInt.zero) ? null : $name._(raw);');
    }
    // fromNames(List<String>)
    line('static $name fromNames(List<String> items) {');
    _depth++;
    line('var acc = ${big ? 'BigInt.zero' : '0'};');
    line('for (final item in items) {');
    _depth++;
    line('switch (item) {');
    _depth++;
    for (final entry in info.members.entries) {
      if (entry.key == 'none') continue;
      line("case '${_quote(entry.key)}': acc |= ${entry.key}.bits;");
    }
    line("default: throw ArgumentError('Unknown flag \$item for $name');");
    _depth--;
    line('}');
    _depth--;
    line('}');
    line('return $name._(acc);');
    _depth--;
    line('}');

    line('bool get isEmpty => bits == ${big ? 'BigInt.zero' : '0'};');
    line('bool get isNotEmpty => bits != ${big ? 'BigInt.zero' : '0'};');
    line('bool contains($name flag) => (bits & flag.bits) == flag.bits;');
    final nameChecks = [
      for (final (fname, mask) in info.baseFlags)
        "if ((bits & ${bitsLit(mask)}) != ${big ? 'BigInt.zero' : '0'}) '${_quote(fname)}'",
    ].join(', ');
    line('List<String> get names => <String>[$nameChecks];');
    line('$name operator |($name other) => $name._(bits | other.bits);');
    line('$name operator &($name other) => $name._(bits & other.bits);');
    line('$name operator ^($name other) => $name._(bits ^ other.bits);');
    line('$name operator -($name other) => $name._(bits & ~other.bits);');
    _depth--;
    line('}');
  }

  void _emitBijection(BijectionDeclaration node) {
    final info = model.bijections[node.name];
    if (info == null) return;
    final name = info.name;
    final lt = _dartType(info.leftType);
    final rt = _dartType(info.rightType);
    _out.writeln();
    _nextOutputLine++;
    line('abstract final class $name {');
    _depth++;
    final fwdEntries = info.entries
        .map((e) =>
            '${_dartBijectionLiteral(e.$1)}: ${_dartBijectionLiteral(e.$2)}')
        .join(', ');
    final bwdEntries = info.entries
        .map((e) =>
            '${_dartBijectionLiteral(e.$2)}: ${_dartBijectionLiteral(e.$1)}')
        .join(', ');
    final leftItems =
        info.entries.map((e) => _dartBijectionLiteral(e.$1)).join(', ');
    final rightItems =
        info.entries.map((e) => _dartBijectionLiteral(e.$2)).join(', ');
    line('static const Map<$lt, $rt> forward = <$lt, $rt>{$fwdEntries};');
    line('static const Map<$rt, $lt> backward = <$rt, $lt>{$bwdEntries};');
    line('static const List<$lt> lefts = <$lt>[$leftItems];');
    line('static const List<$rt> rights = <$rt>[$rightItems];');
    line('static const int length = ${info.entries.length};');
    line('static bool containsLeft($lt value) => forward.containsKey(value);');
    line(
        'static bool containsRight($rt value) => backward.containsKey(value);');
    if (info.toRightAccessor != null) {
      final p = info.leftName ?? 'value';
      line('static $rt? ${info.toRightAccessor}($lt $p) => forward[$p];');
    }
    if (info.toLeftAccessor != null) {
      final p = info.rightName ?? 'value';
      line('static $lt? ${info.toLeftAccessor}($rt $p) => backward[$p];');
    }
    _depth--;
    line('}');
  }

  void _emitUnit(UnitDeclaration node) {
    final info = model.units[node.name];
    if (info == null) return;
    final name = info.name;
    final rep = info.underlyingType;
    _out.writeln();
    _nextOutputLine++;
    line('extension type const $name($rep value) {');
    _depth++;
    for (final entry in info.factors.entries) {
      final scale = entry.key;
      final factor = entry.value;
      if (info.isInt) {
        line('factory $name.$scale(int v) => $name(v * ${factor as int});');
      } else {
        line(
            'factory $name.$scale(num v) => $name(v.toDouble() * ${factor.toDouble()});');
      }
    }
    line('$name operator +($name other) => $name(value + other.value);');
    line('$name operator -($name other) => $name(value - other.value);');
    line('$name operator -() => $name(-value);');
    if (info.isInt) {
      line('$name operator *(int factor) => $name(value * factor);');
      line('$name operator ~/(int factor) => $name(value ~/ factor);');
    } else {
      line('$name operator *(num factor) => $name(value * factor.toDouble());');
      line('$name operator /(num factor) => $name(value / factor.toDouble());');
    }
    line('bool operator <($name other) => value < other.value;');
    line('bool operator <=($name other) => value <= other.value;');
    line('bool operator >($name other) => value > other.value;');
    line('bool operator >=($name other) => value >= other.value;');
    _depth--;
    line('}');
  }

  void _emitConfigs(List<ConfigDeclaration> items) {
    _useConfig = true;
    final root = _ConfigGroup();
    for (final item in items) {
      var node = root;
      final parts = item.name.split('.');
      for (var i = 0; i < parts.length; i++) {
        final child = node.children.putIfAbsent(parts[i], _ConfigGroup.new);
        if (i == parts.length - 1) child.leaf = item;
        node = child;
      }
    }
    line('class config {');
    _depth++;
    _emitConfigMembers(root, staticMembers: true, prefix: '');
    _depth--;
    line('}');
    _emitConfigClasses(root, '');
  }

  void _emitConfigMembers(_ConfigGroup node,
      {required bool staticMembers, required String prefix}) {
    for (final entry in node.children.entries) {
      final path = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
      final child = entry.value;
      if (child.leaf != null) {
        final item = child.leaf!;
        final env = path.toUpperCase().replaceAll('.', '_');
        final parsed = switch (item.type) {
          'int' => 'int.parse(raw)',
          'double' => 'double.parse(raw)',
          'bool' =>
            "raw == 'true' ? true : raw == 'false' ? false : throw FormatException('bool', raw)",
          _ => 'raw',
        };
        final missing = item.value == null
            ? "throw StateError('Missing required config $path')"
            : 'return ${expression(item.value!)}';
        final keyword = staticMembers ? 'static ' : '';
        line('$keyword'
            'late final ${_dartType(item.type)} ${entry.key} = () { '
            "final raw = _qConfigRaw('$env', '$path'); "
            'if (raw != null) return $parsed; $missing; }();');
      } else {
        final typeName = '_QudsConfig_${path.replaceAll('.', '_')}';
        final keyword = staticMembers ? 'static ' : '';
        line('$keyword'
            'final ${entry.key} = $typeName();');
      }
    }
  }

  void _emitConfigClasses(_ConfigGroup node, String prefix) {
    for (final entry in node.children.entries) {
      final path = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
      final child = entry.value;
      if (child.leaf != null) continue;
      final typeName = '_QudsConfig_${path.replaceAll('.', '_')}';
      line('class $typeName {');
      _depth++;
      _emitConfigMembers(child, staticMembers: false, prefix: path);
      _depth--;
      line('}');
      _emitConfigClasses(child, path);
    }
  }

  /// Logical const folding can remove the only read of a const. Keep the
  /// binding and silence Dart's unused warning for that declaration.
  String _suppressUnreadConsts(String source) {
    final unread = _constNames.difference(_usedNames);
    if (unread.isEmpty) return source;
    final lines = source.split('\n');
    final rewritten = <String>[];
    final shifts = <int>[0];
    var added = 0;
    for (final line in lines) {
      final trimmed = line.trimLeft();
      String? lint;
      for (final name in unread) {
        if (trimmed.startsWith('const ') && trimmed.contains(' $name =')) {
          lint = _topLevelConsts.contains(name)
              ? 'unused_element'
              : 'unused_local_variable';
          break;
        }
      }
      if (lint != null) {
        final indent = line.substring(0, line.length - trimmed.length);
        rewritten.add('$indent// ignore: $lint');
        added++;
      }
      shifts.add(added);
      rewritten.add(line);
    }
    for (var i = 0; i < mappings.length; i++) {
      final (line, span) = mappings[i];
      mappings[i] = (line + shifts[line.clamp(0, shifts.length - 1)], span);
    }
    return rewritten.join('\n');
  }

  String _sectionCombinator(
      ImportDeclaration node, List<String> sectionNames, String home) {
    if (node.export) {
      return sectionNames.isEmpty ? '' : ' show ${sectionNames.join(', ')}';
    }
    final used = model.usedSdkNames[home] ?? const <String>{};
    final show = [
      for (final name in sectionNames)
        if (used.contains(name)) name,
    ];
    return show.isEmpty ? '' : ' show ${show.join(', ')}';
  }

  void _emitPublicNames(Program program, List<Statement> topLevel) {
    final groups = <String, List<FunctionDeclaration>>{};
    for (final node in topLevel) {
      if (node is! FunctionDeclaration ||
          node.name == 'main' ||
          node.isExternal) {
        continue;
      }
      if (node.name.startsWith('_') &&
          !topLevel.any((item) => item is PartDirective)) {
        continue;
      }
      groups.putIfAbsent(node.name, () => []).add(node);
    }
    for (final entry in groups.entries) {
      if (entry.value.length == 1) {
        final symbol = model.declarations[entry.value.single];
        if (symbol == null || symbol.dartName == entry.key) continue;
        line('final ${entry.key} = ${symbol.dartName};');
        continue;
      }
      for (var i = 0; i < entry.value.length; i++) {
        final symbol = model.declarations[entry.value[i]];
        if (symbol == null) continue;
        line('final ${entry.key}\$${i + 1} = ${symbol.dartName};');
      }
    }
  }

  List<String> _providerCombinator(
          List<String> names, ImportDeclaration node) =>
      [
        ...names,
        for (final function
            in model.providerDefaultImports[node] ?? <FunctionDeclaration>{})
          if (names.contains(function.name))
            providerDefaultBridgeName(function),
        for (final function
            in model.providerUnionImports[node] ?? <FunctionDeclaration>{})
          if (names.contains(function.name)) providerUnionBridgeName(function),
        for (final litName in model.literalUnions.keys)
          if (names.contains(litName)) ...[
            '\$qudsLitUnionValues_$litName',
            '\$qudsLitUnionSet_$litName',
          ],
      ];

  /// Bridge names for SDK functions this import actually calls or stores.
  List<String> _sdkBridgeNames(ImportDeclaration node, Set<String> visible) {
    if (visible.isEmpty) return const [];
    final names = <String>[];
    for (final function in model.providerBridgeImports) {
      final home = model.declarations[function]?.library ?? '';
      if (home != node.uri || !visible.contains(function.name)) continue;
      names.add(providerDefaultBridgeName(function));
    }
    return names;
  }

  void _directives(List<Statement> statements,
      [Map<String, int>? syntheticProviders]) {
    syntheticProviders ??= _collectSyntheticProviders(statements);
    for (final node in statements) {
      if (model.skipped.contains(node)) continue;
      if (node is WhenStatement) {
        _directives(node.body, syntheticProviders);
        continue;
      }
      if (node is ImportDeclaration) {
        if (node.uri.startsWith('quds:')) {
          if (!emitsSdkImport(node, model)) continue;
          final uri = model.resolvedImports[node];
          if (uri == null) continue;
          final names = model.sdkDartNames[node.uri] ?? const <String>{};
          final sectioned =
              node.uri.startsWith('quds:') && node.uri.contains('::');
          final used = model.usedSdkNames[node.uri] ?? const <String>{};
          final bridges =
              _sdkBridgeNames(node, sectioned ? used : node.show.toSet());
          final baseShow = sectioned
              ? [
                  for (final name in names)
                    if (used.contains(name)) name,
                  ...bridges,
                ]
              : [
                  for (final name in node.show)
                    if (names.contains(name)) name,
                  ...bridges,
                ];
          final show = [
            ...baseShow,
            for (final name in baseShow)
              if (model.literalUnions.containsKey(name)) ...[
                '\$qudsLitUnionValues_$name',
                '\$qudsLitUnionSet_$name',
              ],
          ];
          final hide = sectioned
              ? const <String>[]
              : [
                  for (final name in node.hide)
                    if (names.contains(name)) name,
                ];
          final effectiveSdkShow = [
            for (final name in show)
              if (!hide.contains(name)) name,
          ];
          final combinator = show.isNotEmpty
              ? (effectiveSdkShow.isEmpty
                  ? ''
                  : ' show ${effectiveSdkShow.join(', ')}')
              : (hide.isNotEmpty ? ' hide ${hide.join(', ')}' : '');
          if (node.export) {
            _imports.add("export '$uri'$combinator;");
            continue;
          }
          final prefix = node.prefix == null
              ? ''
              : '${node.deferred ? ' deferred' : ''} as ${_dartImportPrefix(node.prefix!)}';
          // Inferred nominal results may use a backend type alias while the
          // automatically selected section still records that type dependency.
          final ignore = sectioned || bridges.isNotEmpty
              ? '// ignore: unused_shown_name\n'
              : '';
          _imports.add("${ignore}import '$uri'$prefix$combinator;");
          continue;
        }
        final target = libraryTarget(node.uri);
        final uri = model.resolvedImports[node] ??
            (target.endsWith('.quds')
                ? '${target.substring(0, target.length - 5)}.dart'
                : target);
        final sectionNames = model.sectionImports[node];
        final home = model.importHomes[node];
        final effectiveShow = [
          for (final name in node.show)
            if (!node.hide.contains(name)) name,
        ];
        final combinator = sectionNames != null && home != null
            ? _sectionCombinator(node, sectionNames, home)
            : node.show.isNotEmpty
                ? (effectiveShow.isEmpty
                    ? ''
                    : ' show ${_providerCombinator(effectiveShow, node).join(', ')}')
                : (node.hide.isNotEmpty
                    ? ' hide ${_providerCombinator(node.hide, node).join(', ')}'
                    : '');
        if (sectionNames != null && combinator.isEmpty) continue;
        final isLoadedQuds = model.importSynthetics.containsKey(node);
        final provided = model.importSynthetics[node] ?? const <String>{};
        String hideNames(String current, List<String> names) {
          if (names.isEmpty || current.startsWith(' show ')) return current;
          if (current.startsWith(' hide ')) {
            return '$current, ${names.join(', ')}';
          }
          return ' hide ${names.join(', ')}';
        }

        if (node.export) {
          final exported = isLoadedQuds
              ? hideNames(combinator,
                  const ['Optional', 'missing', r'$qudsKnownGuards'])
              : combinator;
          final hid = exported != combinator;
          _imports.add(
              "${hid ? '// ignore: undefined_hidden_name\n' : ''}export '$uri'$exported;");
          continue;
        }
        final prefix = node.prefix == null
            ? ''
            : '${node.deferred ? ' deferred' : ''} as ${_dartImportPrefix(node.prefix!)}';
        // An explicit filtered/prefixed dart:core import disables Dart's
        // implicit import. Quds primitive types and generated helpers still
        // need core; source-level show/hide remains enforced by semantics.
        if (uri == 'dart:core' &&
            (node.prefix != null ||
                node.show.isNotEmpty ||
                node.hide.isNotEmpty)) {
          _imports.add("import 'dart:core';");
        }
        final colliding = node.prefix == null
            ? ([
                for (final name in provided)
                  if ((syntheticProviders[name] ?? 0) >= 2) name,
              ]..sort())
            : const <String>[];
        final effectiveCombinator = hideNames(combinator, colliding);
        final hidSynthetic = effectiveCombinator != combinator;
        final providerShow = node.show.isNotEmpty &&
            _providerCombinator(node.show, node).length > node.show.length;
        final ignores = <String>[
          if (providerShow) 'unused_shown_name',
          if (hidSynthetic) 'undefined_hidden_name',
        ];
        _imports.add(
            "${ignores.isEmpty ? '' : '// ignore: ${ignores.join(', ')}\n'}import '$uri'$prefix$effectiveCombinator;");
      } else if (node is PartDirective) {
        final uri = model.resolvedParts[node] ??
            (node.uri.endsWith('.quds')
                ? '${node.uri.substring(0, node.uri.length - 5)}.dart'
                : node.uri);
        _parts.add(node.of ? "part of '$uri';" : "part '$uri';");
      }
    }
  }

  Map<String, int> _collectSyntheticProviders(List<Statement> statements) {
    final counts = <String, int>{};
    void addLocal(String name) => counts[name] = 1;
    void checkType(String? type) {
      if (type == null || type.isEmpty) return;
      if (type.contains('Optional')) {
        addLocal('Optional');
        addLocal('missing');
      }
      if (type.contains('readonly ')) {
        addLocal(r'$qudsKnownGuards');
      }
    }

    void inspect(Node node) {
      switch (node) {
        case ClassDeclaration():
          if (node.kind != 'enum' && node.kind != 'extensionType') {
            addLocal(r'$qudsKnownGuards');
          }
          if (node.kind == 'value' || node.kind == 'sealedType') {
            addLocal('Optional');
            addLocal('missing');
          }
          if (node.modifiers.contains('readonly')) {
            addLocal(r'$qudsKnownGuards');
          }
          for (final f in node.fields) {
            checkType(f.type);
            if (!f.isStatic &&
                f.initializer != null &&
                f.initializer is! Literal) {
              addLocal('Optional');
              addLocal('missing');
            }
          }
        case FunctionDeclaration():
          if (node.readonlyMethod) addLocal(r'$qudsKnownGuards');
          checkType(node.returnType);
          for (final p in node.parameters) {
            checkType(p.type);
            if (p.defaultValue != null && p.defaultValue is! Literal) {
              addLocal('Optional');
              addLocal('missing');
            }
          }
        case Binding():
          checkType(node.type);
        case Identifier():
          if (node.name == 'missing' || node.name == 'Optional') {
            addLocal('Optional');
            addLocal('missing');
          }
        default:
          break;
      }
    }

    void walkImports(List<Statement> body) {
      for (final node in body) {
        if (model.skipped.contains(node)) continue;
        if (node is WhenStatement) {
          walkImports(node.body);
        } else if (node is ImportDeclaration &&
            !node.export &&
            node.prefix == null &&
            node.show.isEmpty) {
          final provided = model.importSynthetics[node];
          if (provided != null) {
            for (final name in provided) {
              counts[name] = (counts[name] ?? 0) + 1;
            }
          }
        }
      }
    }

    for (final stmt in statements) {
      if (model.skipped.contains(stmt)) continue;
      walkAst(stmt, inspect);
    }
    walkImports(statements);
    return counts;
  }

  String _deferBody(Expression node) {
    if (node is AwaitExpression) {
      return 'await ${expression(node.operand)};';
    }
    return '${expression(node)};';
  }

  void statements(List<Statement> body) {
    final deferred = body.whereType<DeferStatement>().toList();
    final watched = body.whereType<WatchStatement>().isNotEmpty;
    if (deferred.isEmpty && !watched) {
      _emitSequence(body);
      return;
    }
    final id = _temps++;
    final previousWatch = _watchList;
    final asyncScope = deferred.any(model.asyncDefers.contains);
    if (deferred.isNotEmpty) {
      final type = asyncScope ? 'Future<void> Function()' : 'void Function()';
      line('final _qd$id = <$type>[];');
    }
    if (watched) {
      _useWatch = true;
      _watchList = '_qw$id';
      line('final $_watchList = <void Function()>[];');
    }
    line('try {');
    _depth++;
    _emitSequence(body, deferId: id, asyncScope: asyncScope);
    _depth--;
    final cleanup = <String>[];
    if (deferred.isNotEmpty) {
      cleanup.add(asyncScope
          ? 'for (final _action in _qd$id.reversed) { await _action(); }'
          : 'for (final _action in _qd$id.reversed) { _action(); }');
    }
    if (watched) {
      cleanup.add('for (final _stop in $_watchList) { _stop(); }');
    }
    line('} finally { ${cleanup.join(' ')} }');
    _watchList = previousWatch;
  }

  void _emitSequence(List<Statement> body,
      {int? deferId, bool asyncScope = false}) {
    for (var i = 0; i < body.length; i++) {
      final node = body[i];
      if (deferId != null && node is DeferStatement) {
        final closure = asyncScope ? '() async' : '()';
        line('_qd$deferId.add($closure { ${_deferBody(node.expression)} });');
      } else if (node is DestructureStatement && node.elseBody != null) {
        _emitGuardDestructure(node, body.sublist(i + 1),
            deferId: deferId, asyncScope: asyncScope);
        return;
      } else {
        statement(node);
      }
    }
  }

  void _emitGuardDestructure(
    DestructureStatement node,
    List<Statement> tail, {
    int? deferId,
    bool asyncScope = false,
  }) {
    final temp = '_qt${_temps++}';
    line('final $temp = ${expression(node.value)};');
    final matched = model.types[node.value];
    final savedMatched = _matched;
    if (matched != null && matched.contains(' | ')) _matched = matched;
    final pat = node.pattern;
    if (pat is NullCheckPattern && pat.inner is BindingPattern) {
      final bound = model.declarations[pat.inner]!;
      line('if ($temp != null) {');
      _depth++;
      line('final ${_dartType(bound.type)} ${bound.dartName} = $temp;');
      _emitSequence(tail, deferId: deferId, asyncScope: asyncScope);
      _depth--;
      line('} else {');
      _depth++;
      statements(node.elseBody!);
      _depth--;
      line('}');
      _matched = savedMatched;
      return;
    }
    line('if ($temp case ${_pattern(pat)}) {');
    _matched = savedMatched;
    _depth++;
    _emitSequence(tail, deferId: deferId, asyncScope: asyncScope);
    _depth--;
    line('} else {');
    _depth++;
    statements(node.elseBody!);
    _depth--;
    line('}');
  }

  String _withHelpers(String source) {
    final helpers = StringBuffer();
    if (_useRange) {
      helpers.writeln(
          'Iterable<int> _qRange(int start, int end, bool inclusive, [int? step]) sync* {\n'
          '  final stride = step ?? (start > end ? -1 : 1);\n'
          '  if (stride == 0) throw RangeError.range(0, 1, null, "step");\n'
          '  final forward = stride > 0;\n'
          '  if (forward ? start > end : start < end) return;\n'
          '  for (var value = start; forward ? (inclusive ? value <= end : value < end) : (inclusive ? value >= end : value > end); value += stride) {\n'
          '    yield value;\n'
          '  }\n'
          '}');
    }
    if (_useNumRange) {
      helpers.writeln(
          'Iterable<num> _qNumRange(num start, num end, bool inclusive, [num? step]) sync* {\n'
          '  final stride = step ?? (start > end ? -1 : 1);\n'
          '  if (stride == 0) throw RangeError.range(0, 1, null, "step");\n'
          '  final forward = stride > 0;\n'
          '  if (forward ? start > end : start < end) return;\n'
          '  for (var value = start; forward ? (inclusive ? value <= end : value < end) : (inclusive ? value >= end : value > end); value += stride) {\n'
          '    yield value;\n'
          '  }\n'
          '}');
    }
    if (_usePlain) {
      helpers.writeln('String _qPlain(num value) {\n'
          '  final text = value.toString();\n'
          '  if (text.contains(\'e\') || text.contains(\'E\') || !text.contains(\'.\')) return text;\n'
          '  var body = text;\n'
          '  while (body.endsWith(\'0\')) {\n'
          '    body = body.substring(0, body.length - 1);\n'
          '  }\n'
          '  if (body.endsWith(\'.\')) body = body.substring(0, body.length - 1);\n'
          '  if (body == \'\' || body == \'-\') return \'0\';\n'
          '  return body;\n'
          '}');
    }
    if (_useAt) {
      helpers.writeln('String _qAt(String text, int index) {\n'
          '  final i = index < 0 ? text.length + index : index;\n'
          '  return text.substring(i, i + 1);\n'
          '}');
    }
    if (_useFmt) {
      helpers.writeln(dartFormatHelperSource);
    }
    if (_useSliceList) {
      helpers.writeln(
          'List<T> _qSliceList<T>(List<T> list, int? start, int? end, bool inclusive, int step) {\n'
          '  if (step == 0) throw RangeError(\'Slice step cannot be zero\');\n'
          '  final len = list.length;\n'
          '  final out = <T>[];\n'
          '  if (step > 0) {\n'
          '    var s = start == null ? 0 : (start < 0 ? len + start : start);\n'
          '    if (s < 0) s = 0;\n'
          '    if (s > len) s = len;\n'
          '    var e = end == null ? len : (end < 0 ? len + end : end) + (inclusive ? 1 : 0);\n'
          '    if (e < 0) e = 0;\n'
          '    if (e > len) e = len;\n'
          '    for (var i = s; i < e; i += step) {\n'
          '      out.add(list[i]);\n'
          '    }\n'
          '  } else {\n'
          '    var s = start == null ? len - 1 : (start < 0 ? len + start : start);\n'
          '    if (s < -1) s = -1;\n'
          '    if (s >= len) s = len - 1;\n'
          '    var e = end == null ? -1 : (end < 0 ? len + end : end) - (inclusive ? 1 : 0);\n'
          '    if (e < -1) e = -1;\n'
          '    if (e >= len) e = len - 1;\n'
          '    for (var i = s; i > e; i += step) {\n'
          '      out.add(list[i]);\n'
          '    }\n'
          '  }\n'
          '  return out;\n'
          '}');
    }
    if (_useSliceString) {
      helpers.writeln(
          'String _qSliceString(String text, int? start, int? end, bool inclusive, int step) {\n'
          '  if (step == 0) throw RangeError(\'Slice step cannot be zero\');\n'
          '  final len = text.length;\n'
          '  final out = StringBuffer();\n'
          '  if (step > 0) {\n'
          '    var s = start == null ? 0 : (start < 0 ? len + start : start);\n'
          '    if (s < 0) s = 0;\n'
          '    if (s > len) s = len;\n'
          '    var e = end == null ? len : (end < 0 ? len + end : end) + (inclusive ? 1 : 0);\n'
          '    if (e < 0) e = 0;\n'
          '    if (e > len) e = len;\n'
          '    for (var i = s; i < e; i += step) {\n'
          '      out.writeCharCode(text.codeUnitAt(i));\n'
          '    }\n'
          '  } else {\n'
          '    var s = start == null ? len - 1 : (start < 0 ? len + start : start);\n'
          '    if (s < -1) s = -1;\n'
          '    if (s >= len) s = len - 1;\n'
          '    var e = end == null ? -1 : (end < 0 ? len + end : end) - (inclusive ? 1 : 0);\n'
          '    if (e < -1) e = -1;\n'
          '    if (e >= len) e = len - 1;\n'
          '    for (var i = s; i > e; i += step) {\n'
          '      out.writeCharCode(text.codeUnitAt(i));\n'
          '    }\n'
          '  }\n'
          '  return out.toString();\n'
          '}');
    }
    if (_usePowMath && !_isPart) {
      _imports.add("import 'dart:math' as _qmath;");
    }
    if (_usePowInt || _usePowNum) {
      helpers.writeln('int _qPowInt(int base, int exp) {\n'
          '  if (exp < 0) throw ArgumentError(\'Negative integer exponent \$exp\');\n'
          '  var result = 1;\n'
          '  var b = base;\n'
          '  var e = exp;\n'
          '  while (e > 0) {\n'
          '    if ((e & 1) == 1) result *= b;\n'
          '    e >>= 1;\n'
          '    if (e > 0) b *= b;\n'
          '  }\n'
          '  return result;\n'
          '}');
    }
    if (_usePowNum) {
      helpers.writeln('num _qPowNum(num base, num exp) {\n'
          '  if (base is int && exp is int && exp >= 0) return _qPowInt(base, exp);\n'
          '  return _qmath.pow(base, exp);\n'
          '}');
    }
    if (_useLeast) {
      helpers.writeln(
          'T? _qLeast<T extends num>(Iterable<T> items, bool greatest) {\n'
          '  T? best;\n'
          '  for (final item in items) {\n'
          '    if (best == null || (greatest ? item > best : item < best)) best = item;\n'
          '  }\n'
          '  return best;\n'
          '}');
    }
    if (_useGroup) {
      helpers.writeln(
          'Map<K, List<T>> _qGroup<T, K>(Iterable<T> items, K Function(T) key) {\n'
          '  final grouped = <K, List<T>>{};\n'
          '  for (final item in items) {\n'
          '    grouped.putIfAbsent(key(item), () => <T>[]).add(item);\n'
          '  }\n'
          '  return grouped;\n'
          '}');
    }
    if (_usePromoted) {
      helpers.writeln('T _qPromoted<T>(Object? value) => value as T;');
    }
    if (_useMultiIndex) {
      helpers.writeln(
          'T _qListAt<T>(List<T> items, int index) => items[index < 0 ? items.length + index : index];');
    }
    if (_useMaskFilter1D) {
      helpers.writeln(
          'List<T> _qMaskFilter1D<T>(List<T> items, List<bool> mask) {\n'
          '  if (items.length != mask.length) {\n'
          '    throw RangeError(\'Boolean mask length \${mask.length} does not match list length \${items.length}\');\n'
          '  }\n'
          '  return <T>[for (var i = 0; i < items.length; i++) if (mask[i]) items[i]];\n'
          '}');
    }
    if (_useMaskFilter2D) {
      helpers.writeln(
          'List<T> _qMaskFilter2D<T>(List<List<T>> matrix, List<List<bool>> mask) {\n'
          '  if (matrix.length != mask.length) {\n'
          '    throw RangeError(\'Boolean mask row count \${mask.length} does not match matrix row count \${matrix.length}\');\n'
          '  }\n'
          '  final out = <T>[];\n'
          '  for (var r = 0; r < matrix.length; r++) {\n'
          '    final row = matrix[r];\n'
          '    final mrow = mask[r];\n'
          '    if (row.length != mrow.length) {\n'
          '      throw RangeError(\'Boolean mask row \$r length \${mrow.length} does not match matrix row length \${row.length}\');\n'
          '    }\n'
          '    for (var c = 0; c < row.length; c++) {\n'
          '      if (mrow[c]) out.add(row[c]);\n'
          '    }\n'
          '  }\n'
          '  return out;\n'
          '}');
    }
    if (_useTests) {
      helpers.writeln('var _qTestFailed = 0;\n'
          'var _qTestMatched = 0;\n'
          'var _qTestFailFast = false;\n'
          'bool Function(String)? _qTestFilter;\n'
          'final _qTestGroups = <String>[];');
    }
    if (_useDefaultOmitted) {
      helpers.writeln(
          'class $_defaultOmittedClass { const $_defaultOmittedClass(); }\n'
          'const $_defaultOmitted = $_defaultOmittedClass();');
    }
    if (_useGap) {
      helpers.writeln(
          'final _\$qudsGaps = Expando<Object? Function(List<Object?>, List<bool>)>();\n'
          'void _\$qudsBindGap(Object value, Object? Function(List<Object?>, List<bool>) gap) {\n'
          '  _\$qudsGaps[value] = gap;\n'
          '}\n'
          'T _\$qudsCallGap<T>(Object value, List<Object?> inputs, List<bool> present) =>\n'
          '    _\$qudsGaps[value]!(inputs, present) as T;');
    }
    if (_useOptional) {
      helpers.writeln('class Optional<T> {\n'
          '  final bool isPresent;\n'
          '  final T? value;\n'
          '  const Optional.missing() : isPresent = false, value = null;\n'
          '  const Optional.present(this.value) : isPresent = true;\n'
          '}\n'
          'const missing = Optional<Never>.missing();');
    }
    if (_useResult) {
      if (!_isPart) {
        _imports.add(
            "// ignore: unnecessary_import\nimport 'quds_readonly.dart' show Result, Ok, Error;");
        _imports.add("export 'quds_readonly.dart' show Result, Ok, Error;");
      }
      if (_usePropagate) {
        helpers.writeln('class _QudsPropagate implements Exception {\n'
            '  final Result<Object?, Object?> result;\n'
            '  _QudsPropagate(this.result);\n'
            '}');
      }
    }
    if (_useRegex) {
      if (!_isPart) {
        _imports.add(
            "// ignore: unnecessary_import\nimport 'quds_readonly.dart' show QudsRegex;");
        _imports.add("export 'quds_readonly.dart' show QudsRegex;");
      }
      for (final decl in _regexDecls) {
        helpers.writeln(decl);
      }
    }
    if (_useConversion) {
      _requireReadonlyRuntime();
      helpers.writeln(
          'Object? _qConvert(Object? value, String target, bool safe) {\n'
          '  try {\n'
          '    switch (target) {\n'
          "      case 'String': return value.toString();\n"
          "      case 'bool':\n"
          '        if (value is bool) return value;\n'
          "        if (value == 'true') return true;\n"
          "        if (value == 'false') return false;\n"
          '        break;\n'
          "      case 'int':\n"
          '        if (value is int) return value;\n'
          '        if (value is double && value.isFinite && value == value.truncateToDouble()) return value.toInt();\n'
          '        if (value is String) return int.parse(value);\n'
          '        break;\n'
          "      case 'double':\n"
          '        if (value is double) return value;\n'
          '        if (value is int) return value.toDouble();\n'
          '        if (value is String) return double.parse(value);\n'
          '        break;\n'
          "      case 'num':\n"
          '        if (value is num) return value;\n'
          '        if (value is String) return num.parse(value);\n'
          '        break;\n'
          '    }\n'
          '    throw $_readonlyRuntime.ConversionError(\'\$value to \$target\');\n'
          '  } catch (error) {\n'
          '    if (safe) return null;\n'
          '    if (error is $_readonlyRuntime.ConversionError) throw error;\n'
          '    throw $_readonlyRuntime.ConversionError(\'\$value to \$target\');\n'
          '  }\n'
          '}');
    }
    if (_useReturn) {
      helpers.writeln('class _QudsReturn {\n'
          '  _QudsReturn(this.value);\n'
          '  final Object? value;\n'
          '}');
    }
    for (final union in [..._unions]) {
      final name = _unionClass(union);
      final parts = union.split(' | ').map((part) => part.trim());
      helpers
          .writeln('sealed class $name { const $name(); Object? get value; }');
      for (final part in parts) {
        final alt = _alt(part);
        helpers.writeln('class ${name}_$alt extends $name {\n'
            '  final ${_dartType(part)} value;\n'
            '  const ${name}_$alt(this.value);\n'
            '}');
      }
      helpers.writeln('$name \$QudsFrom$name(Object? value) {');
      for (final part in parts) {
        helpers.writeln(
            '  if (value is ${_dartType(part)}) return ${name}_${_alt(part)}(value);');
      }
      helpers.writeln(
          "  throw ArgumentError.value(value, 'value', 'Invalid union payload'); }");
    }
    final prelude = StringBuffer();
    for (final item in _imports.toSet()) {
      prelude.writeln(item);
    }
    if (_useChecks) {
      prelude
        ..writeln("import 'package:matcher/expect.dart' as _qmatch;")
        ..writeln("import 'package:quds/src/check_runtime.dart' as _qrun;");
    }
    if (_useState || _useWatch || _useBatch) {
      final batchFields = _useBatch
          ? '  static var batchDepth = 0;\n'
              '  static final List<_QudsState<Object?>> _pending = [];\n'
          : '';
      final batchSet = _useBatch
          ? '    if (batchDepth > 0) {\n'
              '      final cell = this as _QudsState<Object?>;\n'
              '      if (!_pending.contains(cell)) _pending.add(cell);\n'
              '      return;\n'
              '    }\n'
          : '';
      final listeners = _useWatch
          ? '  void _listen(void Function() listener) {\n'
              '    _listeners.remove(listener);\n'
              '    _listeners.add(listener);\n'
              '  }\n'
              '  void _forget(void Function() listener) {\n'
              '    _listeners.remove(listener);\n'
              '  }\n'
          : '';
      final flush = _useBatch
          ? '  static void flush() {\n'
              '    final queued = List<_QudsState<Object?>>.of(_pending);\n'
              '    _pending.clear();\n'
              '    for (final state in queued) {\n'
              '      state._notify();\n'
              '    }\n'
              '  }\n'
          : '';
      helpers.writeln('class _QudsState<T> {\n'
          '  _QudsState(this._value);\n'
          '  T _value;\n'
          '  final List<void Function()> _listeners = [];\n'
          '  static Set<Object>? tracking;\n'
          '$batchFields'
          '  T get value {\n'
          '    final seen = tracking;\n'
          '    if (seen != null) seen.add(this);\n'
          '    return _value;\n'
          '  }\n'
          '  set value(T next) {\n'
          '    if (_value == next) return;\n'
          '    _value = next;\n'
          '$batchSet'
          '    _notify();\n'
          '  }\n'
          '  void _notify() {\n'
          '    for (final listener in List<void Function()>.of(_listeners)) {\n'
          '      listener();\n'
          '    }\n'
          '  }\n'
          '$listeners'
          '$flush'
          '}');
    }
    if (_useComputed) {
      helpers.writeln('class CycleError implements Exception {\n'
          '  String toString() => \'CycleError\';\n'
          '}\n'
          'class _QudsComputed<T> {\n'
          '  _QudsComputed(this._read);\n'
          '  final T Function() _read;\n'
          '  var _evaluating = false;\n'
          '  T get value {\n'
          '    if (_evaluating) throw CycleError();\n'
          '    _evaluating = true;\n'
          '    try {\n'
          '      return _read();\n'
          '    } finally {\n'
          '      _evaluating = false;\n'
          '    }\n'
          '  }\n'
          '}');
    }
    if (_useBatch) {
      helpers.writeln('void _qBatch(void Function() body) {\n'
          '  _QudsState.batchDepth++;\n'
          '  try {\n'
          '    body();\n'
          '  } finally {\n'
          '    _QudsState.batchDepth--;\n'
          '    if (_QudsState.batchDepth == 0) _QudsState.flush();\n'
          '  }\n'
          '}');
    }
    if (_useWatch) {
      helpers.writeln('void Function() _qWatch(void Function() body) {\n'
          '  var running = false;\n'
          '  final subscribed = <_QudsState<Object?>>[];\n'
          '  void run() {\n'
          '    if (running) return;\n'
          '    running = true;\n'
          '    final previous = _QudsState.tracking;\n'
          '    final seen = <Object>{};\n'
          '    _QudsState.tracking = seen;\n'
          '    try {\n'
          '      body();\n'
          '    } finally {\n'
          '      _QudsState.tracking = previous;\n'
          '      running = false;\n'
          '    }\n'
          '    for (final state in seen) {\n'
          '      final cell = state as _QudsState<Object?>;\n'
          '      cell._listen(run);\n'
          '      if (!subscribed.contains(cell)) subscribed.add(cell);\n'
          '    }\n'
          '  }\n'
          '  run();\n'
          '  return () {\n'
          '    for (final cell in subscribed) {\n'
          '      cell._forget(run);\n'
          '    }\n'
          '    subscribed.clear();\n'
          '  };\n'
          '}');
    }
    if (_useIsolate) {
      if (!_isPart) {
        prelude.writeln("import 'dart:isolate';");
      }
      for (final decl in _isolateDecls) {
        helpers.writeln(decl);
      }
    }
    if (_useAwaitAll) {
      prelude
        ..writeln("import 'dart:core';")
        ..writeln("import 'dart:core' as _quds_core;");
    }
    if (_useReadonlyList || _useReadonlyMap || _useReadonlySet) {
      helpers.writeln(readonlyGraphHelpers);
    }
    if (_useReadonlyList) helpers.writeln(readonlyListHelpers);
    if (_useReadonlyMap) helpers.writeln(readonlyMapHelpers);
    if (_useReadonlySet) helpers.writeln(readonlySetHelpers);
    if (_useReadonly) {
      prelude.writeln("import 'dart:collection' as \$qudsCollection;");
    }
    if (_useValueCache) helpers.writeln(functionValueCacheHelpers);
    if (_useProtected) {
      prelude.writeln("import 'package:meta/meta.dart';");
    }
    if (_useConfig) {
      prelude.writeln("import 'dart:io';");
      helpers.writeln('String? _qConfigRaw(String envName, String path) {\n'
          '  try {\n'
          '    final env = Platform.environment;\n'
          '    if (env.containsKey(envName)) return env[envName];\n'
          '    final file = File(\'quds.yaml\');\n'
          '    if (!file.existsSync()) return null;\n'
          '    return _qYamlConfig(file.readAsStringSync())[path];\n'
          '  } on UnsupportedError {\n'
          '    return null;\n'
          '  }\n'
          '}\n'
          'Map<String, String> _qYamlConfig(String source) {\n'
          '  final result = <String, String>{};\n'
          '  var inConfig = false;\n'
          '  var configIndent = -1;\n'
          '  final stack = <(int, String)>[];\n'
          '  for (final raw in source.split(\'\\n\')) {\n'
          '    final line = raw.replaceFirst(RegExp(r\'\\s+#.*\'), \'\');\n'
          '    if (line.trim().isEmpty) continue;\n'
          '    final indent = line.length - line.trimLeft().length;\n'
          '    final text = line.trim();\n'
          '    if (!inConfig) {\n'
          '      if (text == \'config:\') {\n'
          '        inConfig = true;\n'
          '        configIndent = indent;\n'
          '      }\n'
          '      continue;\n'
          '    }\n'
          '    if (indent <= configIndent) break;\n'
          '    final colon = text.indexOf(\':\');\n'
          '    if (colon < 0) continue;\n'
          '    final key = text.substring(0, colon).trim();\n'
          '    final rest = text.substring(colon + 1).trim();\n'
          '    while (stack.isNotEmpty && stack.last.\$1 >= indent) {\n'
          '      stack.removeLast();\n'
          '    }\n'
          '    final prefix = stack.map((item) => item.\$2).join(\'.\');\n'
          '    final full = prefix.isEmpty ? key : \'\$prefix.\$key\';\n'
          '    if (rest.isEmpty) {\n'
          '      stack.add((indent, key));\n'
          '    } else {\n'
          '      var scalar = rest;\n'
          '      if (scalar.length >= 2 && ((scalar.startsWith(\'"\') && scalar.endsWith(\'"\')) || (scalar.startsWith("\'") && scalar.endsWith("\'")))) {\n'
          '        scalar = scalar.substring(1, scalar.length - 1);\n'
          '      }\n'
          '      result[full] = scalar;\n'
          '    }\n'
          '  }\n'
          '  return result;\n'
          '}');
    }
    if (_useLog) {
      helpers.writeln('bool _qPrivateLogKey(String key) {\n'
          '  final lower = key.toLowerCase();\n'
          '  return lower == \'secret\' || lower.endsWith(\'_secret\') || lower.endsWith(\'.secret\');\n'
          '}\n'
          'Object? _qRedactLog(Object? data) {\n'
          '  if (data is Map) {\n'
          '    return <String, Object?>{\n'
          '      for (final entry in data.entries)\n'
          '        entry.key.toString(): _qPrivateLogKey(entry.key.toString()) ? \'***\' : _qRedactLog(entry.value),\n'
          '    };\n'
          '  }\n'
          '  return data;\n'
          '}\n'
          'void _qDefaultLog(String level, Object? message, Object? data) {\n'
          '  final shown = _qRedactLog(data);\n'
          '  final text = shown == null ? \'\' : \' \$shown\';\n'
          '  print(\'[\$level] \$message\$text\');\n'
          '}\n'
          'class _QudsLog {\n'
          '  String minimum = \'debug\';\n'
          '  void Function(String, Object?, Object?) _sink = _qDefaultLog;\n'
          '  void sink(Object? next) {\n'
          '    _sink = (String level, Object? message, Object? data) {\n'
          '      Function.apply(next as Function, <Object?>[level, message, data]);\n'
          '    };\n'
          '  }\n'
          '  void _write(String level, Object? message, Object? data) {\n'
          '    const ranks = <String, int>{\'debug\': 0, \'info\': 1, \'warning\': 2, \'error\': 3};\n'
          '    final floor = ranks[minimum];\n'
          '    final rank = ranks[level];\n'
          '    if (floor != null && rank != null && rank < floor) return;\n'
          '    _sink(level, message, _qRedactLog(data));\n'
          '  }\n'
          '  void debug(Object? message, [Object? data]) => _write(\'debug\', message, data);\n'
          '  void info(Object? message, [Object? data]) => _write(\'info\', message, data);\n'
          '  void warning(Object? message, [Object? data]) => _write(\'warning\', message, data);\n'
          '  void error(Object? message, [Object? data]) => _write(\'error\', message, data);\n'
          '}\n'
          'final log = _QudsLog();\n');
    }
    if (_useTask || _useAwaitAll) {
      helpers.writeln('class _QudsCancel {\n'
          '  bool cancelled = false;\n'
          '}');
    }
    if (_useTask) {
      helpers.writeln('class TaskFailed implements Exception {\n'
          '  TaskFailed(this.errors);\n'
          '  final List<Object> errors;\n'
          '  String toString() => \'TaskFailed: \$errors\';\n'
          '}\n'
          'Future<void> _qTaskGroup(List<Future<Object?> Function(_QudsCancel)> tasks, [_QudsCancel? parent]) async {\n'
          '  final token = parent ?? _QudsCancel();\n'
          '  final futures = <Future<Object?>>[];\n'
          '  for (final task in tasks) {\n'
          '    if (token.cancelled) continue;\n'
          '    futures.add(task(token));\n'
          '  }\n'
          '  final found = <int, Object>{};\n'
          '  await Future.wait([\n'
          '    for (var i = 0; i < futures.length; i++)\n'
          '      futures[i].then((_) {}, onError: (Object error, StackTrace _) {\n'
          '        token.cancelled = true;\n'
          '        found[i] = error;\n'
          '      }),\n'
          '  ]);\n'
          '  if (found.isEmpty) return;\n'
          '  final order = found.keys.toList()..sort();\n'
          '  throw TaskFailed([for (final index in order) found[index]!]);\n'
          '}');
    }
    if (_useAwaitAll) {
      helpers.writeln(
          'Future<List<Object?>> _qAwaitAll(List<Future<Object?> Function(_QudsCancel)> tasks) async {\n'
          '  final token = _QudsCancel();\n'
          '  final futures = <Future<Object?>>[];\n'
          '  for (final task in tasks) {\n'
          '    if (token.cancelled) {\n'
          '      futures.add(Future<Object?>.value(null));\n'
          '      continue;\n'
          '    }\n'
          '    futures.add(task(token));\n'
          '  }\n'
          '  final values = List<Object?>.filled(futures.length, null);\n'
          '  Object? first;\n'
          '  var index = -1;\n'
          '  await Future.wait([\n'
          '    for (var i = 0; i < futures.length; i++)\n'
          '      futures[i].then((value) { values[i] = value; }, onError: (Object error, StackTrace _) {\n'
          '        token.cancelled = true;\n'
          '        if (index < 0 || i < index) {\n'
          '          index = i;\n'
          '          first = error;\n'
          '        }\n'
          '      }),\n'
          '  ]);\n'
          '  if (index >= 0) {\n'
          '    _quds_core.Error.throwWithStackTrace(first!, StackTrace.current);\n'
          '  }\n'
          '  return values;\n'
          '}');
    }
    if (_useBoolHelper) {
      // Dart treats a const bool as unreachable in `if` and `&&`/`||`. The
      // identity call keeps Quds's read-once short-circuit behavior while
      // leaving the generated condition a runtime value.
      helpers.writeln('bool _qBool(bool value) => value;');
    }
    if (_useUnaryApply) {
      helpers.writeln('dynamic _qUnary(String op, dynamic value) {\n'
          '  if (value is List) return [for (final item in value) _qUnary(op, item)];\n'
          '  return switch (op) {\n'
          "    '-' => -value,\n"
          "    '+' => value,\n"
          "    '~' => ~value,\n"
          '    _ => value,\n'
          '  };\n'
          '}');
    }
    if (_usePresent) {
      helpers.writeln('bool _qPresent(Object? value) => value != null;\n'
          'T _qSome<T>(Object? value) => value as T;');
    }
    for (final part in _parts) {
      prelude.writeln(part);
    }
    if (helpers.isNotEmpty) prelude.writeln(helpers.toString());
    if (prelude.isEmpty) return source;
    final inserted = 1 + '\n'.allMatches(prelude.toString()).length;
    for (var i = 0; i < mappings.length; i++) {
      final (line, span) = mappings[i];
      if (line >= 3) mappings[i] = (line + inserted, span);
    }
    return source.replaceFirst(
      '// Generated by Quds MVP-0. Do not edit.\n'
          '// ignore_for_file: type=lint\n',
      '// Generated by Quds MVP-0. Do not edit.\n'
          '// ignore_for_file: type=lint\n\n${prelude.toString()}',
    );
  }

  void _markProtected(String visibility) {
    if (visibility == 'protected') {
      if (model.protectWithMeta) {
        _useProtected = true;
        line('@protected');
      } else {
        line('/// protected');
      }
    } else if (visibility == 'internal') {
      if (model.protectWithMeta) {
        _useProtected = true;
        line('@internal');
      } else {
        line('/// internal');
      }
    }
  }

  String _defaultBridgeName(FunctionDeclaration node) {
    final methodOwner = model.providerDefaultMethods[node];
    if (methodOwner != null) {
      return providerMethodDefaultBridgeName(methodOwner, node);
    }
    if (model.providerDefaultFunctions.contains(node)) {
      return providerDefaultBridgeName(node);
    }
    final owners =
        model.classes.values.where((owner) => owner.methods.contains(node));
    final owner = owners.isEmpty ? '' : '${owners.first.name}_';
    return r'_$qudsDefault_' + owner + model.declarations[node]!.dartName;
  }

  void emitFunction(FunctionDeclaration node, {bool isClassMember = false}) {
    final runtimeDecs = model.runtimeDecorators[node];
    _emitFunctionBody(node,
        isClassMember: isClassMember,
        nameOverride: (runtimeDecs != null && runtimeDecs.isNotEmpty)
            ? '_\$raw_${model.declarations[node]!.dartName}'
            : null);
    if (runtimeDecs != null && runtimeDecs.isNotEmpty) {
      final symbol = model.declarations[node]!;
      final rawRef = '_\$raw_${symbol.dartName}';
      final wrapped = _wrapWithRuntimeDecorators(runtimeDecs, rawRef);
      if (isClassMember) {
        final staticPrefix = node.isStatic ? 'static ' : '';
        final wrappedSlot = '_\$wrapped_${symbol.dartName}';
        final paramTypes = node.parameters
            .map((p) => _dartType(model.declarations[p]!.type))
            .join(', ');
        final retType = _dartType(symbol.type);
        line(
            '${staticPrefix}late final $retType Function($paramTypes) $wrappedSlot = $wrapped;');
        final params = node.parameters
            .map((p) =>
                '${_dartType(model.declarations[p]!.type)} ${model.declarations[p]!.dartName}')
            .join(', ');
        final args = node.parameters
            .map((p) => model.declarations[p]!.dartName)
            .join(', ');
        final retPrefix = retType == 'void' ? '' : 'return ';
        line(
            '$staticPrefix$retType ${symbol.dartName}($params) { $retPrefix$wrappedSlot($args); }');
      } else if (_depth == 0) {
        line('late final ${symbol.dartName} = $wrapped;');
      } else {
        line('final ${symbol.dartName} = $wrapped;');
      }
    }
    if (model.providerUnionFunctions.contains(node)) _emitUnionBridge(node);
    if (packetValueLayout(node.parameters)) _emitPacketBridge(node);
    _emitDefaultBridge(node);
  }

  String _wrapWithRuntimeDecorators(List<Metadata> decs, String targetExpr) {
    var expr = targetExpr;
    for (var i = decs.length - 1; i >= 0; i--) {
      final note = decs[i];
      final callee = note.segments.join('.');
      if (note.hasCallParens) {
        final args = note.arguments.map((a) {
          final v = expression(a.value);
          return a.name == null ? v : '${a.name}: $v';
        }).join(', ');
        expr = '$callee($args)($expr)';
      } else {
        expr = '$callee($expr)';
      }
    }
    return expr;
  }

  bool _isUnionType(String type) => directUnionType(_resolveType(type));

  bool _referencesDeferredPrefix(String dartType) {
    for (final d in model.imports) {
      if (d.deferred && d.prefix != null) {
        final p = _dartImportPrefix(d.prefix!);
        if (RegExp('\\b${RegExp.escape(p)}\\.').hasMatch(dartType)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _containsUnion(String type) => _resolveType(type).contains(' | ');

  bool _usesUnionBridge(FunctionDeclaration function) {
    if (!model.providerUnionFunctions.contains(function)) return false;
    final owner = model.providerUnionMethods[function];
    if (owner != null) {
      final home =
          model.libraryOf[owner] ?? model.declarations[function]?.library ?? '';
      return home.isNotEmpty && home != model.library;
    }
    return true;
  }

  String _unionWireType(String type) {
    final t = _resolveType(type).trim();
    if (!t.contains(' | ')) return _dartType(type);
    if (directUnionType(t)) return 'Object?';
    if (t.endsWith('?')) {
      return nullableType(_unionWireType(t.substring(0, t.length - 1)));
    }
    final fn = functionTypeParts(t);
    if (fn != null) {
      final (paramsText, ret) = fn;
      final params = paramsText.trim().isEmpty
          ? const <String>[]
          : splitTypeList(paramsText);
      final wireParams = [
        for (final raw in params)
          _unionWireType(raw.contains(':')
              ? raw.substring(raw.indexOf(':') + 1).trim()
              : raw.trim())
      ];
      final wireRet = ret.trim() == 'void' ? 'void' : _unionWireType(ret);
      return '$wireRet Function(${wireParams.join(', ')})';
    }
    final open = t.indexOf('<');
    if (open > 0 && t.endsWith('>')) {
      final head = t.substring(0, open).trim();
      final args = splitTypeList(t.substring(open + 1, t.length - 1));
      if (head == 'List' && args.length == 1) {
        return 'List<${_unionWireType(args.single)}>';
      }
      if (head == 'Set' && args.length == 1) {
        return 'Set<${_unionWireType(args.single)}>';
      }
      if (head == 'Iterable' && args.length == 1) {
        return 'List<${_unionWireType(args.single)}>';
      }
      if (head == 'Future' && args.length == 1) {
        return 'Future<${_unionWireType(args.single)}>';
      }
      if (head == 'Optional' && args.length == 1) {
        _useOptional = true;
        return 'Optional<${_unionWireType(args.single)}>';
      }
      if (head == 'Map' && args.length == 2) {
        return 'Map<${_unionWireType(args[0])}, ${_unionWireType(args[1])}>';
      }
      if (head == 'Result' && args.length == 2) {
        _useResult = true;
        return 'Result<${_unionWireType(args[0])}, ${_unionWireType(args[1])}>';
      }
    }
    return 'Object?';
  }

  String _packUnionWire(String type, String expr, {bool bareDirect = false}) {
    final t = _resolveType(type).trim();
    if (!t.contains(' | ')) return expr;
    if (directUnionType(t)) return bareDirect ? '$expr.value' : '($expr).value';
    if (t.endsWith('?')) {
      final v = '_qun${_temps++}';
      final inner = t.substring(0, t.length - 1).trim();
      return '((${_dartType(t)} $v) => $v == null ? null : ${_packUnionWire(inner, v)})($expr)';
    }
    final fn = functionTypeParts(t);
    if (fn != null) {
      final (paramsText, ret) = fn;
      final params = paramsText.trim().isEmpty
          ? const <String>[]
          : splitTypeList(paramsText);
      final fnVar = '_quf${_temps++}';
      final wireParams = <String>[];
      final callArgs = <String>[];
      for (final raw in params) {
        final pType = raw.contains(':')
            ? raw.substring(raw.indexOf(':') + 1).trim()
            : raw.trim();
        final pVar = '_qup${_temps++}';
        wireParams.add('${_unionWireType(pType)} $pVar');
        callArgs.add(_unpackUnionWire(pType, pVar, fromObject: false));
      }
      final invoked = '$fnVar(${callArgs.join(', ')})';
      final body = ret.trim() == 'void'
          ? '{ $invoked; }'
          : '=> ${_packUnionWire(ret, invoked)}';
      return '((${_dartType(t)} $fnVar) => (${wireParams.join(', ')}) $body)($expr)';
    }
    final open = t.indexOf('<');
    if (open > 0 && t.endsWith('>')) {
      final head = t.substring(0, open).trim();
      final args = splitTypeList(t.substring(open + 1, t.length - 1));
      if ((head == 'List' || head == 'Iterable') && args.length == 1) {
        final v = '_que${_temps++}';
        return '<${_unionWireType(args.single)}>[for (final $v in $expr) ${_packUnionWire(args.single, v)}]';
      }
      if (head == 'Set' && args.length == 1) {
        final v = '_que${_temps++}';
        return '<${_unionWireType(args.single)}>{for (final $v in $expr) ${_packUnionWire(args.single, v)}}';
      }
      if (head == 'Future' && args.length == 1) {
        final v = '_quv${_temps++}';
        return '($expr).then(($v) => ${_packUnionWire(args.single, v)})';
      }
      if (head == 'Optional' && args.length == 1) {
        _useOptional = true;
        final v = '_quo${_temps++}';
        final inner = args.single;
        return '((${_dartType(t)} $v) => $v.isPresent ? Optional<${_unionWireType(inner)}>.present(${_packUnionWire(inner, '$v.value as ${_dartType(inner)}')}) : const Optional<Never>.missing())($expr)';
      }
      if (head == 'Map' && args.length == 2) {
        final v = '_qum${_temps++}';
        return '<${_unionWireType(args[0])}, ${_unionWireType(args[1])}>{for (final $v in ($expr).entries) ${_packUnionWire(args[0], '$v.key')}: ${_packUnionWire(args[1], '$v.value')}}';
      }
      if (head == 'Result' && args.length == 2) {
        _useResult = true;
        final v = '_qur${_temps++}';
        final wt = _unionWireType(args[0]);
        final we = _unionWireType(args[1]);
        return '((${_dartType(t)} $v) => switch ($v) { Ok(value: final _qok) => Ok<$wt, $we>(${_packUnionWire(args[0], '_qok')}), Error(error: final _qerr) => Error<$wt, $we>(${_packUnionWire(args[1], '_qerr')}) })($expr)';
      }
    }
    return expr;
  }

  String _unpackUnionWire(String type, String expr, {bool fromObject = true}) {
    final t = _resolveType(type).trim();
    if (!t.contains(' | ')) {
      if (!fromObject || t == 'Object?' || t == 'dynamic') return expr;
      return '$expr as ${_dartType(type)}';
    }
    if (directUnionType(t)) return _unionFrom(t, expr);
    if (t.endsWith('?')) {
      final v = '_qun${_temps++}';
      final inner = t.substring(0, t.length - 1).trim();
      return '((Object? $v) => $v == null ? null : ${_unpackUnionWire(inner, v)})($expr)';
    }
    final fn = functionTypeParts(t);
    if (fn != null) {
      final (paramsText, ret) = fn;
      final params = paramsText.trim().isEmpty
          ? const <String>[]
          : splitTypeList(paramsText);
      final fnVar = '_quf${_temps++}';
      final localParams = <String>[];
      final callArgs = <String>[];
      for (final raw in params) {
        final pType = raw.contains(':')
            ? raw.substring(raw.indexOf(':') + 1).trim()
            : raw.trim();
        final pVar = '_qup${_temps++}';
        localParams.add('${_dartType(pType)} $pVar');
        callArgs.add(_packUnionWire(pType, pVar));
      }
      final invoked = '$fnVar(${callArgs.join(', ')})';
      final body = ret.trim() == 'void'
          ? '{ $invoked; }'
          : '=> ${_unpackUnionWire(ret, invoked, fromObject: false)}';
      final wireFnType = _unionWireType(t);
      final src = fromObject ? '($expr as $wireFnType)' : expr;
      return '(($wireFnType $fnVar) => (${localParams.join(', ')}) $body)($src)';
    }
    final open = t.indexOf('<');
    if (open > 0 && t.endsWith('>')) {
      final head = t.substring(0, open).trim();
      final args = splitTypeList(t.substring(open + 1, t.length - 1));
      if ((head == 'List' || head == 'Iterable') && args.length == 1) {
        final v = '_que${_temps++}';
        final iter = fromObject ? '($expr as Iterable<dynamic>)' : expr;
        return '<${_dartType(args.single)}>[for (final $v in $iter) ${_unpackUnionWire(args.single, v, fromObject: fromObject)}]';
      }
      if (head == 'Set' && args.length == 1) {
        final v = '_que${_temps++}';
        final iter = fromObject ? '($expr as Set<dynamic>)' : expr;
        return '<${_dartType(args.single)}>{for (final $v in $iter) ${_unpackUnionWire(args.single, v, fromObject: fromObject)}}';
      }
      if (head == 'Future' && args.length == 1) {
        final v = '_quv${_temps++}';
        final fut = fromObject ? '($expr as Future<Object?>)' : expr;
        return '($fut).then(($v) => ${_unpackUnionWire(args.single, v, fromObject: fromObject)})';
      }
      if (head == 'Optional' && args.length == 1) {
        _useOptional = true;
        final v = '_quo${_temps++}';
        final opt = fromObject ? '($expr as Optional<dynamic>)' : expr;
        return '(($v) => $v.isPresent ? Optional<${_dartType(args.single)}>.present(${_unpackUnionWire(args.single, '$v.value')}) : const Optional<Never>.missing())($opt)';
      }
      if (head == 'Map' && args.length == 2) {
        final v = '_qum${_temps++}';
        final mp = fromObject ? '($expr as Map<dynamic, dynamic>)' : expr;
        return '<${_dartType(args[0])}, ${_dartType(args[1])}>{for (final $v in ($mp).entries) ${_unpackUnionWire(args[0], '$v.key', fromObject: fromObject)}: ${_unpackUnionWire(args[1], '$v.value', fromObject: fromObject)}}';
      }
      if (head == 'Result' && args.length == 2) {
        _useResult = true;
        final v = '_qur${_temps++}';
        final dt = _dartType(args[0]);
        final de = _dartType(args[1]);
        final res = fromObject ? '($expr as Result<dynamic, dynamic>)' : expr;
        return '(($v) => switch ($v) { Ok(value: final _qok) => Ok<$dt, $de>(${_unpackUnionWire(args[0], '_qok', fromObject: fromObject)}), Error(error: final _qerr) => Error<$dt, $de>(${_unpackUnionWire(args[1], '_qerr', fromObject: fromObject)}) })($res)';
      }
    }
    return fromObject ? '$expr as ${_dartType(type)}' : expr;
  }

  String _unionBridgeReturnType(FunctionDeclaration node) {
    final symbol = model.declarations[node]!;
    final isAsync = node.isAsync;
    final innerRet = _unwrapAsyncType(symbol.type, isAsync);
    final hasUnionRet = _containsUnion(innerRet);
    return isAsync
        ? (hasUnionRet
            ? 'Future<${_unionWireType(innerRet)}>'
            : _dartType(symbol.type))
        : (hasUnionRet ? _unionWireType(innerRet) : _dartType(symbol.type));
  }

  String _unionTypeTest(TypeTestExpression node, bool constantContext) {
    var value = expression(node.operand, constantContext: constantContext);
    if (_isUnionType(model.types[node.operand]!)) {
      value = '($value).value';
    }
    final litUnion = model.literalUnionTypeTests[node];
    if (litUnion != null) {
      final setName = '\$qudsLitUnionSet_${litUnion.name}';
      final nullable = isNullableType(node.type);
      if (node.operator == 'is') {
        if (nullable) {
          final tmp = '_ql${_temps++}';
          return '(() { final $tmp = $value; return $tmp == null || $setName.contains($tmp); })()';
        }
        return '$setName.contains($value)';
      }
      if (node.operator == 'is!') {
        if (nullable) {
          final tmp = '_ql${_temps++}';
          return '(() { final $tmp = $value; return $tmp != null && !$setName.contains($tmp); })()';
        }
        return '(!$setName.contains($value))';
      }
      final tmp = '_ql${_temps++}';
      final dt = _dartType(node.type);
      if (nullable) {
        return '(() { final $tmp = $value; if ($tmp != null && !$setName.contains($tmp)) throw StateError(\'Invalid $dt: \$$tmp\'); return $tmp as $dt; })()';
      }
      return '(() { final $tmp = $value; if (!$setName.contains($tmp)) throw StateError(\'Invalid $dt: \$$tmp\'); return $tmp as $dt; })()';
    }
    return '($value ${node.operator} ${_dartType(node.type)})';
  }

  String _unionFrom(String type, String value) {
    final name = _dartType(type);
    return '\$QudsFrom$name($value)';
  }

  String _unwrapAsyncType(String type, bool isAsync) {
    final resolved = _resolveType(type);
    if (isAsync && resolved.startsWith('Future<') && resolved.endsWith('>')) {
      return resolved.substring(7, resolved.length - 1);
    }
    return resolved;
  }

  void _emitUnionBridge(FunctionDeclaration node) {
    final savedGenerics = _openGenerics;
    final owner = model.providerUnionMethods[node];
    _openGenerics = {
      if (owner == null || !node.isStatic) ..._openGenerics,
      for (final p in node.typeParameters) p.name,
    };
    try {
      final symbol = model.declarations[node]!;
      final isAsync = node.isAsync;
      final innerRet = _unwrapAsyncType(symbol.type, isAsync);
      final hasUnionRet = _containsUnion(innerRet);
      final returned = _unionBridgeReturnType(node);
      final prefix = owner != null && node.isStatic ? 'static ' : '';
      final generics = _typeParameters(node.typeParameters, const []);
      if (owner?.kind == 'interface') {
        line('$returned ${providerUnionBridgeName(node)}$generics'
            '(List<Object?> \$qInputs, List<bool> \$qPresent);');
        return;
      }
      final typeArgs = node.typeParameters.isEmpty
          ? ''
          : '<${node.typeParameters.map((p) => p.name).join(', ')}>';
      final baseTarget = owner != null && !node.isStatic
          ? 'this.${symbol.dartName}'
          : symbol.dartName;
      final target = '$baseTarget$typeArgs';
      final body = _packetInvocation(node.parameters, target, returned,
          unionPayloads: true,
          unionResultType: hasUnionRet ? innerRet : null,
          asyncCall: isAsync);
      line('$prefix$returned ${providerUnionBridgeName(node)}$generics'
          '(List<Object?> \$qInputs, List<bool> \$qPresent)${isAsync ? ' async' : ''} { $body }');
    } finally {
      _openGenerics = savedGenerics;
    }
  }

  void _emitDefaultBridge(FunctionDeclaration node) {
    if (!_defaultBridges.contains(node) ||
        packetValueLayout(node.parameters) ||
        (_nativeOverrideMember(node)?.namedParameters.isNotEmpty ?? false)) {
      return;
    }
    final owner = model.providerDefaultMethods[node];
    if (owner?.kind == 'interface') {
      _emitInterfaceMember(node);
      return;
    }
    final savedGenerics = _openGenerics;
    _openGenerics = {
      ..._openGenerics,
      for (final p in node.typeParameters) p.name
    };
    try {
      final symbol = model.declarations[node]!;
      final lowering = QudsValueLowering(
          node,
          node.typeParameters.map((p) => p.name).toList(),
          node.parameters.map((p) => model.declarations[p]!.type).toList());
      final body = _valueAdapter(symbol.dartName, lowering, declaration: true);
      final returned = _dartType(symbol.type);
      final generics = _typeParameters(node.typeParameters, const []);
      _markProtected(node.visibility);
      line('${node.isStatic ? 'static ' : ''}$returned '
          '${_defaultBridgeName(node)}$generics$body');
      _emitConcreteGap(node);
    } finally {
      _openGenerics = savedGenerics;
    }
  }

  void _emitPacketBridge(FunctionDeclaration node) {
    final savedGenerics = _openGenerics;
    _openGenerics = {
      ..._openGenerics,
      for (final parameter in node.typeParameters) parameter.name
    };
    try {
      final symbol = model.declarations[node]!;
      final owner = model.classes.values
          .where((item) => item.methods.contains(node))
          .firstOrNull;
      final name = owner == null
          ? providerPacketBridgeName(node)
          : providerMethodPacketBridgeName(owner, node);
      final returned = _dartType(symbol.type);
      final generics = _typeParameters(node.typeParameters, const []);
      final prefix = owner != null && node.isStatic ? 'static ' : '';
      final target = node.isStatic || owner == null
          ? symbol.dartName
          : 'this.${symbol.dartName}';
      final body = _packetInvocation(node.parameters, target, returned);
      line('$prefix$returned $name$generics'
          '(List<Object?> \$qInputs, List<bool> \$qPresent) { $body }');
    } finally {
      _openGenerics = savedGenerics;
    }
  }

  /// Binds signature-order packet slots, then calls [target] in source order.
  String _packetInvocation(
      List<Parameter> parameters, String target, String returned,
      {bool unionPayloads = false,
      String? unionResultType,
      bool asyncCall = false}) {
    final saved = _names;
    _names = {..._names};
    final statements = <String>[];
    try {
      final slots = packetSlots(parameters);
      for (var i = 0; i < slots.length; i++) {
        final parameter = slots[i];
        final declared = model.declarations[parameter]!;
        final element = _dartType(declared.type);
        final slot = '_qslot$i';
        final input = '\$qInputs[$i]';
        if (parameter.variadic) {
          final listType = _variadicListType(declared.type);
          final elementType = listType.substring(5, listType.length - 1);
          statements.add(
              'final $listType $slot = \$qPresent[$i] ? $input as $listType : <$elementType>[];');
        } else {
          final supplied = unionPayloads && _containsUnion(declared.type)
              ? _unpackUnionWire(declared.type, input)
              : declared.type == 'Object?' || declared.type == 'dynamic'
                  ? input
                  : '$input as $element';
          final resolved = parameter.defaultValue == null
              ? supplied
              : '\$qPresent[$i] ? $supplied : ${expression(parameter.defaultValue!)}';
          statements.add('final $element $slot = $resolved;');
        }
        _names[declared.dartName] = slot;
      }
      final arguments = [
        for (final parameter in parameters)
          _names[model.declarations[parameter]!.dartName]!
      ];
      final call = '$target(${arguments.join(', ')})';
      final String invocation;
      if (unionResultType == null) {
        invocation = asyncCall ? 'await $call' : call;
      } else if (_isUnionType(unionResultType)) {
        invocation = asyncCall ? '(await $call).value' : '$call.value';
      } else {
        invocation =
            _packUnionWire(unionResultType, asyncCall ? '(await $call)' : call);
      }
      final tail = returned == 'void' ? '$invocation;' : 'return $invocation;';
      return '${statements.join(' ')} $tail';
    } finally {
      _names = saved;
    }
  }

  void _emitConcreteGap(FunctionDeclaration node) {
    if (!positionalGapPossible(node.parameters)) return;
    final owner = model.providerDefaultMethods[node];
    final name = owner == null
        ? providerGapBridgeName(node)
        : providerMethodGapBridgeName(owner, node);
    final symbol = model.declarations[node]!;
    final returned = _dartType(symbol.type);
    final generics = _typeParameters(node.typeParameters, const []);
    final saved = _names;
    _names = {..._names};
    final statements = <String>[];
    final arguments = <String>[];
    try {
      for (var i = 0; i < node.parameters.length; i++) {
        final parameter = node.parameters[i];
        final declared = model.declarations[parameter]!;
        final dartType = _dartType(declared.type);
        final slot = '_qslot$i';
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
    final invoke = node.isStatic || owner == null
        ? symbol.dartName
        : 'this.${symbol.dartName}';
    line('${node.isStatic ? 'static ' : ''}$returned $name$generics'
        '(List<Object?> \$qInputs, List<bool> \$qPresent) '
        '{ ${statements.join(' ')} return $invoke(${arguments.join(', ')}); }');
  }

  String _interfaceSignature(FunctionDeclaration method,
      {bool declaration = false, List<String>? parameterTypes}) {
    final positional = <String>[];
    final named = <String>[];
    final optionalPositional = <String>[];
    for (var i = 0; i < method.parameters.length; i++) {
      final p = method.parameters[i];
      if (p.kind == ParameterKind.requiredNamed) {
        named.add(
            'required ${_dartType(parameterTypes?[i] ?? p.type)} ${p.name}');
      } else if (p.defaultValue == null) {
        positional.add(
            '${_dartType(parameterTypes?[i] ?? p.type)} \$qInterfaceArg$i');
      } else {
        if (!declaration) _useDefaultOmitted = true;
        (p.kind == ParameterKind.optionalPositional
                ? optionalPositional
                : named)
            .add(
                'Object? ${p.name}${declaration ? '' : ' = $_defaultOmitted'}');
      }
    }
    return [
      ...positional,
      if (optionalPositional.isNotEmpty) '[${optionalPositional.join(', ')}]',
      if (named.isNotEmpty) '{${named.join(', ')}}'
    ].join(', ');
  }

  void _emitInterfaceMember(FunctionDeclaration method) {
    final saved = _openGenerics;
    _openGenerics = {...saved, for (final p in method.typeParameters) p.name};
    try {
      line(
          '${_dartType(model.declarations[method]!.type)} ${_defaultBridgeName(method)}'
          '${_typeParameters(method.typeParameters)}(${_interfaceSignature(method, declaration: true)});');
      if (positionalGapPossible(method.parameters)) {
        line(
            '${_dartType(model.declarations[method]!.type)} ${providerMethodGapBridgeName(model.providerDefaultMethods[method]!, method)}'
            '${_typeParameters(method.typeParameters)}(List<Object?> \$qInputs, List<bool> \$qPresent);');
      }
    } finally {
      _openGenerics = saved;
    }
  }

  void _emitInterfaceDefaults(
      ClassDeclaration owner, FunctionDeclaration method) {
    final savedNames = _names;
    final savedReceiver = _defaultReceiver;
    final savedGenerics = _openGenerics;
    final savedSpan = _span;
    final savedBindings = _interfaceTypeBindings;
    final savedGuard = _guardEnvironment;
    final ownerBindings = {
      for (var i = 0; i < owner.typeParameters.length; i++)
        owner.typeParameters[i].name: '\$qInterfaceOwner$i'
    };
    _interfaceTypeBindings = {...ownerBindings}..removeWhere(
        (name, _) => method.typeParameters.any((p) => p.name == name));
    final helperParameters = [
      for (final p in owner.typeParameters)
        TypeParameter(ownerBindings[p.name]!, p.span,
            bound: p.bound == null
                ? null
                : substituteBridgeType(p.bound!, ownerBindings)),
      for (final p in method.typeParameters)
        TypeParameter(p.name, p.span,
            bound: p.bound == null
                ? null
                : substituteBridgeType(p.bound!, _interfaceTypeBindings)),
    ];
    _span = method.span;
    _names = {..._names};
    _defaultReceiver = r'$qInterfaceReceiver';
    _openGenerics = {
      ..._openGenerics,
      for (final p in helperParameters) p.name
    };
    _guardEnvironment =
        '$_readonlyRuntime.guardsOf([...$_knownGuardsName.values, ...$_readonlyRuntime.guardsFor($_defaultReceiver).values])';
    try {
      final types = method.parameters.map((p) => _dartType(p.type)).toList();
      final record = '(${types.join(', ')}${types.length == 1 ? ',' : ''})';
      final statements = <String>[];
      final values = <String>[];
      for (var i = 0; i < method.parameters.length; i++) {
        final p = method.parameters[i];
        final value = '\$qInterfaceValue$i';
        final input = '\$qInterfaceInputs[$i]';
        final supplied = types[i] == 'Object?' || types[i] == 'dynamic'
            ? input
            : '$input as ${types[i]}';
        final resolved = p.defaultValue == null
            ? supplied
            : '\$qInterfacePresent[$i] ? $supplied : ${expression(p.defaultValue!)}';
        statements.add('final ${types[i]} $value = $resolved;');
        values.add(value);
        _names[model.declarations[p]!.dartName] = value;
      }
      line(
          '$record ${providerInterfaceDefaultsName(owner, method)}${_typeParameters(helperParameters)}'
          '(${owner.name}${owner.typeParameters.isEmpty ? '' : '<${owner.typeParameters.map((p) => ownerBindings[p.name]).join(', ')}>'} \$qInterfaceReceiver, List<Object?> \$qInterfaceInputs, List<bool> \$qInterfacePresent) '
          '{ ${statements.join(' ')} return (${values.join(', ')}${values.length == 1 ? ',' : ''}); }');
    } finally {
      _names = savedNames;
      _defaultReceiver = savedReceiver;
      _openGenerics = savedGenerics;
      _span = savedSpan;
      _interfaceTypeBindings = savedBindings;
      _guardEnvironment = savedGuard;
    }
  }

  String _interfaceResolverTarget(
      ClassDeclaration owner, FunctionDeclaration method) {
    final name = providerInterfaceDefaultsName(owner, method);
    final home = model.libraryOf[owner] ?? '';
    if (home.isEmpty || home == model.library) return name;
    final prefix = model.interfaceDefaultPrefixes.putIfAbsent(
        home,
        () =>
            r'$qudsInterfaceDefaults' +
            '${model.interfaceDefaultPrefixes.length}');
    model.backendTypeImports
        .putIfAbsent(prefix, () => qudsBackendLibraryUri(_programFile, home));
    _imports.add("import '${model.backendTypeImports[prefix]}' as $prefix;");
    return '$prefix.$name';
  }

  void _emitInterfaceForwarders(ClassDeclaration node, {bool proxy = false}) {
    for (final plan in model.interfaceForwardingPlans[node] ??
        <InterfaceForwardingPlan>[]) {
      final method = plan.method;
      final owner = plan.owner;
      final saved = _openGenerics;
      _openGenerics = {
        ..._openGenerics,
        for (final p in plan.typeParameters) p.name
      };
      try {
        final returned = _dartType(plan.returnType);
        final signature =
            _interfaceSignature(method, parameterTypes: plan.parameterTypes);
        final header =
            '$returned ${_defaultBridgeName(method)}${_typeParameters(plan.typeParameters)}($signature)';
        if (proxy && !isReadonlyMethod(method)) {
          line("$header => throw UnsupportedError('readonly method');");
          continue;
        }
        final arguments = <String>[];
        final present = <String>[];
        for (var i = 0; i < method.parameters.length; i++) {
          final p = method.parameters[i];
          arguments.add(
              p.kind == ParameterKind.requiredNamed || p.defaultValue != null
                  ? p.name
                  : '\$qInterfaceArg$i');
          present.add(p.defaultValue == null
              ? 'true'
              : '!identical(${p.name}, $_defaultOmitted)');
        }
        final typeArgs = plan.typeParameters.isEmpty
            ? ''
            : '<${plan.typeParameters.map((p) => p.name).join(', ')}>';
        final resolver = _interfaceResolverTarget(owner, method);
        final resolverArgs = [
          ...plan.ownerArguments.map(_dartType),
          ...plan.typeParameters.map((p) => p.name)
        ];
        final resolverTypes =
            resolverArgs.isEmpty ? '' : '<${resolverArgs.join(', ')}>';
        final values = [
          for (var i = 0; i < arguments.length; i++)
            '\$qInterfaceValues.\$${i + 1}'
        ];
        final invoke =
            'this.${model.declarations[method]?.dartName ?? method.name}$typeArgs(${values.join(', ')})';
        line(
            '$header { final \$qInterfaceValues = $resolver$resolverTypes(this, '
            '<Object?>[${arguments.join(', ')}], <bool>[${present.join(', ')}]); '
            '${returned == 'void' ? '' : 'return '}$invoke; }');
        if (positionalGapPossible(method.parameters)) {
          final gap =
              '${providerMethodGapBridgeName(owner, method)}${_typeParameters(plan.typeParameters)}';
          final gapHeader =
              '$returned $gap(List<Object?> \$qInputs, List<bool> \$qPresent)';
          if (proxy && !isReadonlyMethod(method)) {
            line("$gapHeader => throw UnsupportedError('readonly method');");
          } else {
            final gapInvoke =
                'this.${model.declarations[method]?.dartName ?? method.name}$typeArgs(${values.join(', ')})';
            line('$gapHeader { final \$qInterfaceValues = '
                '$resolver$resolverTypes(this, \$qInputs, \$qPresent); '
                '${returned == 'void' ? '' : 'return '}$gapInvoke; }');
          }
        }
      } finally {
        _openGenerics = saved;
      }
    }
  }

  DartMember? _nativeOverrideMember(FunctionDeclaration node) {
    if (node.isStatic || node.isOperator) return null;
    ClassDeclaration? owner;
    for (final c in model.classes.values) {
      if (c.methods.contains(node)) {
        owner = c;
        break;
      }
    }
    if (owner == null) return null;
    DartMember? walk(String? rawType, Set<String> visited) {
      if (rawType == null || rawType.isEmpty) return null;
      final base = _bareType(_resolveType(rawType));
      if (!visited.add(base)) return null;
      final shape = model.dartShapes[base];
      final direct = shape?.members[node.name];
      if (direct != null && !direct.getter) return direct;
      final cls = model.classes[base];
      if (cls != null) {
        for (final m in cls.mixins.reversed) {
          final hit = walk(m, visited);
          if (hit != null) return hit;
        }
        final fromSuper = walk(cls.superclass, visited);
        if (fromSuper != null) return fromSuper;
        for (final iface in cls.interfaces) {
          final hit = walk(iface, visited);
          if (hit != null) return hit;
        }
      }
      return null;
    }

    final visited = <String>{owner.name};
    for (final m in owner.mixins.reversed) {
      final hit = walk(m, visited);
      if (hit != null) return hit;
    }
    final fromSuper = walk(owner.superclass, visited);
    if (fromSuper != null) return fromSuper;
    for (final iface in owner.interfaces) {
      final hit = walk(iface, visited);
      if (hit != null) return hit;
    }
    return null;
  }

  void _emitFunctionBody(FunctionDeclaration node,
      {String? nameOverride, bool isClassMember = false}) {
    _span = node.span;
    final savedGenerics = _openGenerics;
    _openGenerics = {
      ...savedGenerics,
      for (final parameter in node.typeParameters) parameter.name,
    };
    final symbol = model.declarations[node]!;
    final savedGuardEnvironment = _guardEnvironment;
    if (node.isStatic) _guardEnvironment = null;
    final bounds = <String>[];
    final nativeOverride =
        nameOverride == null ? _nativeOverrideMember(node) : null;
    final nativeNamed = nativeOverride != null &&
            nativeOverride.namedParameters.isNotEmpty &&
            node.parameters
                .any((p) => nativeOverride.namedParameters.contains(p.name))
        ? nativeOverride
        : null;
    final positionalParams = <String>[];
    final namedParams = <String>[];
    final namedAliases = <String>[];
    for (final p in node.parameters) {
      final declared = model.declarations[p]!.type;
      final dartName = model.declarations[p]!.dartName;
      final isNativeNamed =
          nativeNamed != null && nativeNamed.namedParameters.contains(p.name);
      String paramTypeStr;
      if (declared.contains(' & ')) {
        final parameterType = '_QT${bounds.length}';
        final first = declared.split(' & ').first.trim();
        bounds.add('$parameterType extends ${_dartType(first)}');
        paramTypeStr = parameterType;
      } else {
        paramTypeStr = _dartType(declared);
      }
      final covPrefix = p.isCovariant ? 'covariant ' : '';
      if (isNativeNamed) {
        final isOptional = nativeNamed.optionalNames.contains(p.name);
        final req = isOptional ? '' : 'required ';
        var defaultSuffix = '';
        if (isOptional &&
            p.defaultValue != null &&
            !paramTypeStr.endsWith('?') &&
            paramTypeStr != 'dynamic' &&
            paramTypeStr != 'Object?') {
          defaultSuffix =
              ' = ${expression(p.defaultValue!, constantContext: true)}';
        }
        namedParams.add('$req$covPrefix$paramTypeStr ${p.name}$defaultSuffix');
        if (dartName != p.name) {
          namedAliases.add('final $dartName = ${p.name};');
        }
      } else {
        positionalParams.add('$covPrefix$paramTypeStr $dartName');
      }
    }
    final parameters = namedParams.isEmpty
        ? positionalParams.join(', ')
        : positionalParams.isEmpty
            ? '{${namedParams.join(', ')}}'
            : '${positionalParams.join(', ')}, {${namedParams.join(', ')}}';
    final generics = _typeParameters(node.typeParameters, bounds);
    final async = node.generator == 'sync'
        ? 'sync* '
        : node.generator == 'async'
            ? 'async* '
            : node.isAsync
                ? 'async '
                : '';
    final propagate = node.body != null && _containsPropagate(node.body!);
    final doReturn = node.body != null && _containsDoReturn(node.body!);
    for (final note in node.annotations) {
      _emitMetadata(note, allowExternal: node.isExternal);
    }
    _markProtected(node.visibility);
    final effectiveName = nameOverride ?? symbol.dartName;
    final title = node.isOperator && effectiveName == node.name
        ? 'operator ${node.name}'
        : effectiveName;
    final staticPrefix = node.isStatic ? 'static ' : '';
    if (node.isExternal) {
      line(
          'external $staticPrefix${_dartType(symbol.type)} $title$generics($parameters);');
      _guardEnvironment = savedGuardEnvironment;
      _openGenerics = savedGenerics;
      return;
    }
    final checks = _intersectionChecks(node);
    final views = _readonlyParameters(node);
    final savedReturn = _returnView;
    final returned = symbol.type.startsWith('readonly ')
        ? symbol.type.substring(9)
        : symbol.type;
    final container = node.generator == 'sync'
        ? 'Iterable<'
        : node.generator == 'async'
            ? 'Stream<'
            : node.isAsync
                ? 'Future<'
                : '';
    final bodyReturn = container.isNotEmpty &&
            returned.startsWith(container) &&
            returned.endsWith('>')
        ? '${symbol.type.startsWith('readonly ') ? 'readonly ' : ''}${returned.substring(container.length, returned.length - 1)}'
        : symbol.type;
    _returnView = _readonlyBoundary(bodyReturn);
    final savedEnsures = _activeEnsures;
    final savedEnsureName = _activeEnsureResultName;
    final ensureSym = model.ensureResultSymbols[node];
    _activeEnsures = node.ensures;
    _activeEnsureResultName = ensureSym?.dartName;
    final memoMax = nameOverride == null ? model.memoizedFunctions[node] : null;
    if (memoMax != null) {
      final cacheName = '_qMemo_${symbol.dartName}';
      final bodyRetDart = _dartType(bodyReturn);
      final hasGenerics = node.typeParameters.isNotEmpty;
      final cacheValType = hasGenerics ? 'Object?' : bodyRetDart;
      final needsHitCast = hasGenerics ||
          (!bodyRetDart.endsWith('?') &&
              bodyRetDart != 'dynamic' &&
              bodyRetDart != 'Object?');
      final hitCast = needsHitCast ? ' as $bodyRetDart' : '';
      final keyItems = <String>[
        for (final tp in node.typeParameters) tp.name,
        for (final p in node.parameters) model.declarations[p]!.dartName,
      ];
      final keyExpr = keyItems.isEmpty
          ? 'null'
          : keyItems.length == 1
              ? keyItems.single
              : '(${keyItems.join(', ')})';
      final isInstanceMethod = isClassMember && !node.isStatic;
      final activeCache = isInstanceMethod ? '_qCache' : cacheName;
      if (isInstanceMethod) {
        line(
            'static final $cacheName = Expando<Map<Object?, $cacheValType>>();');
      } else {
        line('${staticPrefix}final $cacheName = <Object?, $cacheValType>{};');
      }
      line(
          '$staticPrefix${_dartType(symbol.type)} $title$generics($parameters) $async{');
      _depth++;
      for (final alias in namedAliases) {
        line(alias);
      }
      for (final view in views) {
        line(view);
      }
      for (final check in checks) {
        line(check);
      }
      _emitContractRequires(node.requires);
      if (isInstanceMethod) {
        line(
            'final $activeCache = $cacheName[this] ??= <Object?, $cacheValType>{};');
      }
      line('final Object? _qKey = $keyExpr;');
      line('if ($activeCache.containsKey(_qKey)) {');
      _depth++;
      line('final _qHit = $activeCache.remove(_qKey)$hitCast;');
      line('$activeCache[_qKey] = _qHit;');
      line('return _qHit;');
      _depth--;
      line('}');
      if (node.expressionBody case final value?) {
        final text = _wrapReturn(expression(value));
        final resVar = _activeEnsureResultName ?? '_qRes';
        if (node.isAsync) {
          line('final $bodyRetDart $resVar = await (() async => $text)();');
        } else {
          line('final $bodyRetDart $resVar = $text;');
        }
        _emitContractEnsures(node.ensures);
        if (resVar != '_qRes') {
          line('final $bodyRetDart _qRes = $resVar;');
        }
      } else {
        final invokePrefix = node.isAsync ? 'await (() async {' : '(() {';
        line('final $bodyRetDart _qRes = $invokePrefix');
        _depth++;
        if (propagate || doReturn) {
          line('try {');
          _depth++;
        }
        _hoistOnce(node.body);
        statements(node.body!);
        if (propagate || doReturn) {
          _depth--;
          if (propagate) {
            line('} on _QudsPropagate catch (propagation) {');
            line('  return ${_propagateReturn(bodyReturn)};');
          }
          if (doReturn) {
            _useReturn = true;
            line('} on _QudsReturn catch (returned) {');
            line('  return returned.value as $bodyRetDart;');
          }
          line('}');
        }
        _depth--;
        line('})();');
      }
      line('if ($activeCache.length >= $memoMax) {');
      _depth++;
      line('$activeCache.remove($activeCache.keys.first);');
      _depth--;
      line('}');
      line('$activeCache[_qKey] = _qRes;');
      line('return _qRes;');
      _depth--;
      line('}');
    } else if (node.expressionBody case final value?) {
      final text = _wrapReturn(expression(value));
      if (checks.isEmpty &&
          views.isEmpty &&
          namedAliases.isEmpty &&
          node.requires.isEmpty &&
          node.ensures.isEmpty) {
        line(
            '$staticPrefix${_dartType(symbol.type)} $title$generics($parameters) ${async}=> $text;');
      } else {
        line(
            '$staticPrefix${_dartType(symbol.type)} $title$generics($parameters) $async{');
        _depth++;
        for (final alias in namedAliases) {
          line(alias);
        }
        for (final view in views) {
          line(view);
        }
        for (final check in checks) {
          line(check);
        }
        _emitContractRequires(node.requires);
        if (node.ensures.isNotEmpty) {
          if (bodyReturn == 'void') {
            line('$text;');
            _emitContractEnsures(node.ensures);
          } else {
            final resVar = _activeEnsureResultName ?? '_qResult_${_temps++}';
            line('final $resVar = $text;');
            _emitContractEnsures(node.ensures);
            line('return $resVar;');
          }
        } else {
          line('return $text;');
        }
        _depth--;
        line('}');
      }
    } else {
      line(
          '$staticPrefix${_dartType(symbol.type)} $title$generics($parameters) $async{');
      _depth++;
      for (final alias in namedAliases) {
        line(alias);
      }
      for (final view in views) {
        line(view);
      }
      for (final check in checks) {
        line(check);
      }
      _emitContractRequires(node.requires);
      if (propagate || doReturn) {
        line('try {');
        _depth++;
      }
      _hoistOnce(node.body);
      statements(node.body!);
      if (node.ensures.isNotEmpty &&
          bodyReturn == 'void' &&
          !_endsWithTerminalReturn(node.body!)) {
        _emitContractEnsures(node.ensures);
      }
      if (propagate || doReturn) {
        _depth--;
        if (propagate) {
          line('} on _QudsPropagate catch (propagation) {');
          line('  return ${_propagateReturn(symbol.type)};');
        }
        if (doReturn) {
          _useReturn = true;
          line('} on _QudsReturn catch (returned) {');
          if (node.ensures.isNotEmpty) {
            _depth++;
            if (bodyReturn == 'void') {
              _emitContractEnsures(node.ensures);
              line('return;');
            } else {
              final resVar = _activeEnsureResultName ?? '_qResult_${_temps++}';
              line(
                  'final $resVar = returned.value as ${_dartType(bodyReturn)};');
              _emitContractEnsures(node.ensures);
              line('return $resVar;');
            }
            _depth--;
          } else {
            line(symbol.type == 'void'
                ? '  return;'
                : '  return returned.value as ${_dartType(symbol.type)};');
          }
        }
        line('}');
      }
      _depth--;
      line('}');
    }
    _activeEnsures = savedEnsures;
    _activeEnsureResultName = savedEnsureName;
    _returnView = savedReturn;
    _openGenerics = savedGenerics;
    _guardEnvironment = savedGuardEnvironment;
  }

  bool _endsWithTerminalReturn(List<Statement> stmts) {
    if (stmts.isEmpty) return false;
    final last = stmts.last;
    return last is ReturnStatement ||
        last is ThrowStatement ||
        last is RethrowStatement;
  }

  void _emitContractRequires(List<ContractClause> requires) {
    for (final clause in requires) {
      final cond = expression(clause.condition);
      final defaultMsg =
          'require failed${clause.source != null ? ': ${clause.source}' : ''}';
      final msgExpr = clause.message != null
          ? expression(clause.message!)
          : '"${_quote(defaultMsg)}"';
      line('if (!($cond)) {');
      _depth++;
      line('throw ArgumentError($msgExpr);');
      _depth--;
      line('}');
    }
  }

  @override
  void _emitContractEnsures(List<ContractClause> ensures) {
    for (final clause in ensures) {
      final cond = expression(clause.condition);
      final defaultMsg =
          '${clause.kind} failed${clause.source != null ? ': ${clause.source}' : ''}';
      final msgExpr = clause.message != null
          ? expression(clause.message!)
          : '"${_quote(defaultMsg)}"';
      if (clause.isStrict) {
        line('if (!($cond)) {');
        _depth++;
        line('throw StateError($msgExpr);');
        _depth--;
        line('}');
      } else {
        line('assert($cond, $msgExpr);');
      }
    }
  }

  String _propagateReturn(String returnType) {
    var inner = _resolveType(returnType);
    if (inner.startsWith('Future<') && inner.endsWith('>')) {
      inner = inner.substring(7, inner.length - 1);
    }
    if (inner.startsWith('Result<') && inner.endsWith('>')) {
      final parts = splitTypeList(inner.substring(7, inner.length - 1));
      if (parts.length == 2) {
        final okType = _dartType(parts[0]);
        final errType = _dartType(parts[1]);
        return 'Error<$okType, $errType>((propagation.result as Error).error as $errType)';
      }
    }
    return 'propagation.result as ${_dartType(returnType)}';
  }

  List<String> _readonlyParameters(FunctionDeclaration node) {
    final lines = <String>[];
    for (final parameter in node.parameters) {
      final declared = model.declarations[parameter]!.type;
      final view = _readonlyBoundary(declared);
      if (view == null) continue;
      if (view.startsWith('@typed:')) {
        final dartName = model.declarations[parameter]!.dartName;
        lines.add('$dartName = ${_typedReadonly(declared, dartName)};');
        continue;
      }
      _useReadonly = true;
      final dartName = model.declarations[parameter]!.dartName;
      lines.add('$dartName = $view($dartName);');
    }
    return lines;
  }

  String? _typedReadonlySuffix(String type) {
    if (!type.startsWith('readonly ')) return null;
    final base = _bareType(_resolveType(type));
    if (!base.startsWith('@dart.typed.')) return null;
    if (model.classes.containsKey(base)) return null;
    final shape = model.dartShapes[base];
    if (shape == null) return null;
    if (shape.members.containsKey('asUnmodifiableView')) {
      return '.asUnmodifiableView()';
    }
    if (shape.name == 'TypedData') return '@base';
    if (shape.name == 'ByteBuffer') {
      return '.asUint8List().asUnmodifiableView().buffer';
    }
    return null;
  }

  String _typedReadonly(String type, String value) {
    if (_typedReadonlySuffix(type) == '@base') {
      // TypedData is sealed to SDK implementations; its concrete classes all
      // expose asUnmodifiableView, although the common interface does not.
      final access = type.endsWith('?') ? '?.' : '.';
      return '((($value) as dynamic)${access}asUnmodifiableView() as ${_dartType(type)})';
    }
    return '($value)${type.endsWith('?') ? '?' : ''}${_typedReadonlySuffix(type)!}';
  }

  String _wrapReturn(String value) {
    if (_returnView != null &&
        _proxyResultOwner != null &&
        !_protectingProxyResult) {
      _protectingProxyResult = true;
      try {
        final guarded = _wrapReturn('_qresult');
        return '$_readonlyRuntime.protectResult($_proxyResultOwner, $value, (_qresult) => $guarded)';
      } finally {
        _protectingProxyResult = false;
      }
    }
    final view = _returnView;
    if (view == null) return value;
    if (view.startsWith('@typed:')) {
      return _typedReadonly(view.substring(7), value);
    }
    _useReadonly = true;
    return '$view($value)';
  }

  bool _isDeeplyImmutableType(String type, [Set<String> seen = const {}]) {
    type = stripReadonlyType(_resolveType(type));
    if (isNullableType(type)) {
      return _isDeeplyImmutableType(nonNullableType(type), seen);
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
      'void',
    }.contains(type)) {
      return true;
    }
    if (type.startsWith('Range<') && type.endsWith('>')) return true;
    if (functionTypeParts(type) != null) return true;
    if (type.startsWith('(') && type.endsWith(')')) {
      return splitRecordTypeFields(type)
          .every((f) => _isDeeplyImmutableType(f.$2, seen));
    }
    final declaration = readonlyClassFor(model, type);
    if (declaration != null) {
      if (declaration.kind == 'enum') return true;
      if (declaration.kind == 'extensionType' &&
          declaration.fields.isNotEmpty) {
        if (seen.contains(declaration.name)) return false;
        return _isDeeplyImmutableType(
            declaration.fields.single.type, {...seen, declaration.name});
      }
      if (declaration.kind == 'sealedType') {
        if (seen.contains(declaration.name)) return false;
        final next = {...seen, declaration.name};
        return declaration.cases.every(
            (c) => c.fields.every((f) => _isDeeplyImmutableType(f.type, next)));
      }
    }
    return false;
  }

  bool _hasReadonlyBoundary(String type, [Set<String> seen = const {}]) {
    type = substituteBridgeType(type, _interfaceTypeBindings);
    final inner = stripReadonlyType(_resolveType(type));
    final bare = nonNullableType(inner);
    if (_typedReadonlySuffix('readonly $inner') != null) return true;
    if (_isDeeplyImmutableType(bare, seen)) return true;
    if (_openGenerics.contains(bare)) return true;
    if (bare == 'dynamic' || bare == 'Object' || _guardEnvironment != null) {
      return true;
    }
    if (bare.startsWith('(') && bare.endsWith(')')) {
      return splitRecordTypeFields(bare)
          .every((f) => _hasReadonlyBoundary(f.$2, seen));
    }
    final declaration = readonlyClassFor(model, bare);
    if (declaration != null) {
      if (supportsReadonlyClass(model, declaration)) return true;
      if (declaration.kind == 'extensionType' &&
          declaration.fields.isNotEmpty) {
        if (seen.contains(declaration.name)) return false;
        return _hasReadonlyBoundary(
            declaration.fields.single.type, {...seen, declaration.name});
      }
      return false;
    }
    final bracket = bare.indexOf('<');
    if (bracket > 0 && bare.endsWith('>')) {
      final head = bare.substring(0, bracket);
      final args = _splitTypeArgs(bare.substring(bracket + 1, bare.length - 1));
      if (const {'List', 'Set', 'Iterable', 'Future', 'Stream', 'Optional'}
              .contains(head) &&
          args.length == 1) {
        return _hasReadonlyBoundary(args.single, seen);
      }
      if (const {'Map', 'Result', 'MapEntry'}.contains(head) &&
          args.length == 2) {
        return _hasReadonlyBoundary(args[0], seen) &&
            _hasReadonlyBoundary(args[1], seen);
      }
    }
    return false;
  }

  /// A Dart signature cannot spell `readonly`, so the boundary is a view.
  String? _readonlyBoundary(String type) {
    type = substituteBridgeType(type, _interfaceTypeBindings);
    if (!type.startsWith('readonly ')) return null;
    if (_typedReadonlySuffix(type) != null) return '@typed:$type';
    final inner = type.substring(9);
    final bare = nonNullableType(inner);
    if (_isDeeplyImmutableType(bare)) return null;
    if (!_hasReadonlyBoundary(type)) {
      throw CompilerException(
          'E910',
          'No sound runtime readonly boundary for $type',
          _span ?? const SourceSpan(1, 1, 1));
    }
    if (bare.startsWith('List<') ||
        bare.startsWith('Map<') ||
        bare.startsWith('Set<') ||
        bare.startsWith('Iterable<') ||
        bare.startsWith('Future<') ||
        bare.startsWith('Stream<') ||
        bare.startsWith('Result<') ||
        bare.startsWith('MapEntry<') ||
        bare.startsWith('Optional<') ||
        (bare.startsWith('(') && bare.endsWith(')'))) {
      final value = '_qr';
      return '((${_dartType(type)} $value) => ${_readonlyGuard(type, value)})';
    }
    final declaration = readonlyClassFor(model, inner);
    if (declaration != null &&
            (supportsReadonlyClass(model, declaration) ||
                declaration.kind == 'extensionType') ||
        _openGenerics.contains(bare)) {
      _requireReadonlyRuntime();
      return '((${_dartType(type)} _qr) => ${_readonlyGuard(type, '_qr')})';
    }
    if (bare == 'dynamic' || bare == 'Object' || _guardEnvironment != null) {
      _requireReadonlyRuntime();
      return '((${_dartType(type)} _qr) => ${_guardDescriptor(type)}.protect(_qr))';
    }
    throw CompilerException(
        'E910',
        'No sound runtime readonly boundary for $type',
        _span ?? const SourceSpan(1, 1, 1));
  }

  String _recordReadonlyGuard(String recordType, String value) {
    final fields = splitRecordTypeFields(recordType);
    if (fields.isEmpty || fields.every((f) => _isDeeplyImmutableType(f.$2))) {
      return value;
    }
    final param = '_qrec${_temps++}';
    var pos = 1;
    var hasNamed = false;
    final parts = <String>[];
    for (final field in fields) {
      final name = field.$1;
      final fieldType = field.$2;
      if (name != null) {
        hasNamed = true;
        parts.add('$name: ${_readonlyGuard(fieldType, '$param.$name')}');
      } else {
        final idx = pos++;
        parts.add(_readonlyGuard(fieldType, '$param.\$$idx'));
      }
    }
    final tuple = parts.length == 1 && !hasNamed
        ? '(${parts.single},)'
        : '(${parts.join(', ')})';
    return '((${_dartType(recordType)} $param) => $tuple)($value)';
  }

  String _readonlyGuard(String type, String value) {
    if (!type.startsWith('readonly ')) type = 'readonly $type';
    if (_typedReadonlySuffix(type) != null) return _typedReadonly(type, value);
    if (_hasParts ||
        type.startsWith('readonly Future<') ||
        type.startsWith('readonly Stream<') ||
        type.startsWith('readonly Result<') ||
        type.startsWith('readonly MapEntry<')) {
      return '${_guardDescriptor(type)}.protect($value)';
    }
    final inner = type.substring(9);
    if (isNullableType(inner)) {
      final guarded =
          _readonlyGuard('readonly ${nonNullableType(inner)}', '_qn');
      return '((${_dartType(inner)} _qn) => _qn == null ? null : $guarded)($value)';
    }
    if (_isDeeplyImmutableType(inner)) return value;
    if (inner.startsWith('(') && inner.endsWith(')')) {
      return _recordReadonlyGuard(inner, value);
    }
    if (inner.startsWith('Optional<') && inner.endsWith('>')) {
      _useOptional = true;
      final elem = inner.substring(9, inner.length - 1);
      final bareElem = nonNullableType(elem);
      final elemDart = _dartType(elem);
      final guarded = isNullableType(elem)
          ? '_qo.value == null ? null : ${_readonlyGuard(bareElem, '_qo.value as ${_dartType(bareElem)}')}'
          : _readonlyGuard(elem, '_qo.value as $elemDart');
      return '((Optional<$elemDart> _qo) => !_qo.isPresent ? _qo : Optional<$elemDart>.present($guarded))($value)';
    }
    if (inner.startsWith('List<') && inner.endsWith('>')) {
      _useReadonly = true;
      final element = inner.substring(5, inner.length - 1);
      final read = _readonlyGuard(element, '_qe');
      if (read == '_qe') {
        _useReadonlyList = true;
        return '_qReadonlyList<${_dartType(element)}>($value, (_qe) => _qe)';
      }
      _useReadonlyList = true;
      return '_qReadonlyList<${_dartType(element)}>($value, (_qe) => $read)';
    }
    if (inner.startsWith('Map<') && inner.endsWith('>')) {
      final parts = _splitTypeArgs(inner.substring(4, inner.length - 1));
      _useReadonly = true;
      _useReadonlyMap = true;
      return '_qReadonlyMap<${_dartType(parts[0])}, ${_dartType(parts[1])}>($value, '
          '(_qk) => ${_readonlyGuard(parts[0], '_qk')}, (_qe) => ${_readonlyGuard(parts[1], '_qe')})';
    }
    if (inner.startsWith('Set<') && inner.endsWith('>')) {
      _useReadonly = true;
      _useReadonlySet = true;
      final element = inner.substring(4, inner.length - 1);
      return '_qReadonlySet<${_dartType(element)}>($value, (_qe) => ${_readonlyGuard(element, '_qe')})';
    }
    if (inner.startsWith('Iterable<') && inner.endsWith('>')) {
      final element = inner.substring(9, inner.length - 1);
      return '$value.map<${_dartType(element)}>((_qe) => ${_readonlyGuard(element, '_qe')})';
    }
    final declaration = readonlyClassFor(model, inner);
    if (declaration != null &&
        declaration.kind == 'extensionType' &&
        declaration.fields.isNotEmpty) {
      final rep = declaration.fields.single.type;
      return '(${_readonlyGuard(rep, '$value as ${_dartType(rep)}')} as ${_dartType(inner)})';
    }
    if (declaration != null && supportsReadonlyClass(model, declaration) ||
        _openGenerics.contains(inner)) {
      return '${_guardDescriptor(inner)}.protect($value)';
    }
    return '${_guardDescriptor(inner)}.protect($value)';
  }

  void _requireReadonlyRuntime() {
    _useReadonlyRuntime = true;
    if (!_isPart) {
      _imports.add("import 'quds_readonly.dart' as $_readonlyRuntime;");
    }
  }

  String _guardDescriptor(String type, {bool includeKnown = true}) {
    type = substituteBridgeType(type, _interfaceTypeBindings);
    _requireReadonlyRuntime();
    type = stripReadonlyType(_resolveType(type));
    if (isNullableType(type)) {
      final inner = nonNullableType(type);
      if (inner == 'void' || inner == 'dynamic' || inner == 'Null') {
        return '$_readonlyRuntime.AutoGuard<${_dartType(inner)}>()';
      }
      return '$_readonlyRuntime.NullableGuard<${_dartType(inner)}>(${_guardDescriptor(inner, includeKnown: false)})';
    }
    if (_openGenerics.contains(type)) {
      final environment = _guardEnvironment ?? '$_knownGuardsName';
      return '$_readonlyRuntime.guardFor<${_dartType(type)}>($environment)';
    }
    if (type.startsWith('(') && type.endsWith(')')) {
      if (_isDeeplyImmutableType(type)) {
        return '$_readonlyRuntime.TransformGuard<${_dartType(type)}>((_qrv) => _qrv)';
      }
      return '$_readonlyRuntime.TransformGuard<${_dartType(type)}>((_qrv) => ${_recordReadonlyGuard(type, '_qrv')})';
    }
    final bracket = type.indexOf('<');
    final head = bracket < 0 ? type : type.substring(0, bracket);
    final arguments = bracket < 0 || !type.endsWith('>')
        ? <String>[]
        : _splitTypeArgs(type.substring(bracket + 1, type.length - 1));
    if (const {'List', 'Set', 'Iterable', 'Future', 'Stream'}.contains(head) &&
        arguments.length == 1) {
      return '$_readonlyRuntime.${head}Guard<${_dartType(arguments.single)}>(${_guardDescriptor(arguments.single, includeKnown: false)})';
    }
    if (head == 'Map' && arguments.length == 2) {
      return '$_readonlyRuntime.MapGuard<${_dartType(arguments[0])}, ${_dartType(arguments[1])}>(${_guardDescriptor(arguments[0], includeKnown: false)}, ${_guardDescriptor(arguments[1], includeKnown: false)})';
    }
    if (head == 'Result' && arguments.length == 2) {
      _useResult = true;
      return '$_readonlyRuntime.ResultGuard<${_dartType(arguments[0])}, ${_dartType(arguments[1])}>(${_guardDescriptor(arguments[0], includeKnown: false)}, ${_guardDescriptor(arguments[1], includeKnown: false)})';
    }
    if (head == 'MapEntry' && arguments.length == 2) {
      return '$_readonlyRuntime.MapEntryGuard<${_dartType(arguments[0])}, ${_dartType(arguments[1])}>(${_guardDescriptor(arguments[0], includeKnown: false)}, ${_guardDescriptor(arguments[1], includeKnown: false)})';
    }
    if (head == 'Optional' && arguments.length == 1) {
      _useOptional = true;
      return '$_readonlyRuntime.TransformGuard<${_dartType(type)}>((_qov) => ${_readonlyGuard(type, '_qov')})';
    }
    final declaration = readonlyClassFor(model, type);
    if (declaration != null && supportsReadonlyClass(model, declaration)) {
      final guards = [
        for (final argument in arguments)
          _guardDescriptor(argument, includeKnown: false)
      ];
      final environment = _guardEnvironment;
      return '$_readonlyRuntime.ModelGuard<${_dartType(type)}>($_readonlyRuntime.guardsOf(['
          '${includeKnown ? '...$_knownGuardsName.values, ' : ''}'
          '${environment == null ? '' : '...$environment.values, '}${guards.join(', ')}]))';
    }
    return '$_readonlyRuntime.AutoGuard<${_dartType(type)}>()';
  }

  void _emitKnownReadonlyGuards(Program program) {
    final variables = <String>{
      for (final type in model.classes.values)
        for (final parameter in type.typeParameters) parameter.name,
      ..._openGenerics,
    };
    walkAst(program, (node) {
      if (node is FunctionDeclaration) {
        variables.addAll(node.typeParameters.map((p) => p.name));
      }
      if (node is ExtensionDeclaration) {
        variables.addAll(node.typeParameters.map((p) => p.name));
      }
    });
    final selected = <String>{};
    for (var type in model.types.values) {
      type = nonNullableType(stripReadonlyType(_resolveType(type)));
      if (!type.contains('<') ||
          type.contains('->') ||
          type.contains('@dart.') ||
          type.contains('<infer>')) {
        continue;
      }
      if (variables.any(
          (name) => RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(type))) {
        continue;
      }
      if (type.contains('@') &&
          readonlyClassFor(model, type)?.name.startsWith('_') == true) {
        continue;
      }
      final declaration = readonlyClassFor(model, type);
      final head = type.substring(0, type.indexOf('<'));
      if (declaration != null && supportsReadonlyClass(model, declaration) ||
          const {
            'List',
            'Set',
            'Map',
            'Iterable',
            'Future',
            'Stream',
            'Result',
            'MapEntry',
          }.contains(head)) {
        selected.add(type);
      }
    }
    final saved = _guardEnvironment;
    _guardEnvironment = null;
    final descriptors = [
      for (final type in selected.toList()..sort())
        _guardDescriptor(type, includeKnown: false)
    ];
    line(
        'final Map<Type, $_readonlyRuntime.ReadonlyGuard<dynamic>> $_knownGuardsName = $_readonlyRuntime.guardsOf([${descriptors.join(', ')}]);');
    _guardEnvironment = saved;
  }

  String _readonlyProxyType(String type) {
    final dart = _dartType(type);
    final bracket = dart.indexOf('<');
    final head = bracket < 0 ? dart : dart.substring(0, bracket);
    final dot = head.lastIndexOf('.');
    return '${dot < 0 ? '' : head.substring(0, dot + 1)}\$QudsReadonly${head.substring(dot + 1)}${bracket < 0 ? '' : dart.substring(bracket)}';
  }

  String _readonlyInstanceType(ClassDeclaration node) =>
      '${node.name}${node.typeParameters.isEmpty ? '' : '<${node.typeParameters.map((p) => p.name).join(', ')}>'}';

  void _emitReadonlyDispatch(ClassDeclaration node) {
    _requireReadonlyRuntime();
    final type = _readonlyInstanceType(node);
    final proxy = _readonlyProxyType(type);
    final environment = r'_$qudsGuards' + node.name;
    line(
        'Object \$qudsReadonlyView(Map<Type, $_readonlyRuntime.ReadonlyGuard<dynamic>> guards) {');
    _depth++;
    line(
        "if (runtimeType != $type) throw UnsupportedError('Foreign subtype needs generated readonly metadata');");
    line(
        'final normalized = $_readonlyRuntime.guardsOf([...$_knownGuardsName.values, ...$_readonlyRuntime.guardsFor(this).values, ...guards.values]);');
    final saved = _guardEnvironment;
    _guardEnvironment = 'normalized';
    final parent = node.superclass;
    if (parent != null && parent.contains('<')) {
      final arguments = _splitTypeArgs(
          parent.substring(parent.indexOf('<') + 1, parent.length - 1));
      for (final argument in arguments) {
        line(
            '${_guardDescriptor(argument, includeKnown: false)}.install(normalized);');
      }
    }
    line(
        'final result = $_readonlyRuntime.cachedView<$type>(this, () => $proxy(this, normalized));');
    line('(result as $proxy).$environment.addAll(normalized);');
    line('return result;');
    _guardEnvironment = saved;
    _depth--;
    line('}');
    final slots = node.fields
        .where((f) => f.lazyBody != null && !f.isStatic)
        .map((f) => 'identical(slot, ${_lazySlotName(f)})')
        .toList();
    if (node.superclass != null) slots.add(r'super.$qudsIsLazySlot(slot)');
    line(
        'bool \$qudsIsLazySlot(Object slot) => ${slots.isEmpty ? 'false' : slots.join(' || ')};');
  }

  void _emitReadonlyProxy(ClassDeclaration node) {
    _requireReadonlyRuntime();
    final type = _readonlyInstanceType(node);
    final plainProxy = '\$QudsReadonly${node.name}';
    final source = r'_$qudsSource' + node.name;
    final environment = r'_$qudsGuards' + node.name;
    final parent =
        node.superclass == null ? null : _readonlyProxyType(node.superclass!);
    final modifier = node.modifiers.contains('final') || node.kind == 'final'
        ? 'final'
        : 'base';
    line(
        '$modifier class $plainProxy${_typeParameters(node.typeParameters)} ${parent == null ? '' : 'extends $parent '}with $_readonlyRuntime.ReadonlyView implements $type {');
    _depth++;
    line(
        '$plainProxy($type source, Map<Type, $_readonlyRuntime.ReadonlyGuard<dynamic>> guards) : $source = source, $environment = Map.of(guards)${parent == null ? '' : ', super(source, guards)'};');
    line('final $type $source;');
    line(
        'final Map<Type, $_readonlyRuntime.ReadonlyGuard<dynamic>> $environment;');
    line('@override');
    line(
        'Object \$qudsReadonlyView(Map<Type, $_readonlyRuntime.ReadonlyGuard<dynamic>> guards) => this;');
    line('@override');
    line(
        'bool \$qudsReadonlyMatches(Object? candidate) => $_readonlyRuntime.sameSourceEquals($source, candidate);');
    line(
        'bool \$qudsIsLazySlot(Object slot) => $source.\$qudsIsLazySlot(slot);');
    final saved = _guardEnvironment;
    final savedOwner = _proxyResultOwner;
    _proxyResultOwner = source;
    _guardEnvironment = environment;
    for (final field in node.fields.where((f) => !f.isStatic)) {
      _span = field.span;
      final declared = model.declarations[field]?.type ?? field.type;
      if (field.lazyBody != null) {
        final slot = _lazySlotName(field);
        line(
            "$_readonlyRuntime.LazySlot<${_dartType(declared)}> get $slot => throw UnsupportedError('private lazy slot');");
        line(
            '${_dartType(declared)} get ${_fieldDart(field)} => $source.$slot.readonlyValue(() {');
        _depth++;
        final savedReturn = _returnView;
        _returnView = null;
        _hoistOnce(field.lazyBody);
        statements(field.lazyBody!);
        _returnView = savedReturn;
        _depth--;
        line('}, ${_guardDescriptor(declared)});');
        continue;
      }
      if (field.isEvent) {
        final payload = declared.substring(6, declared.length - 1);
        line(
            '$_readonlyRuntime.QudsEvent<${_dartType(payload)}> get ${_fieldDart(field)} => $_readonlyRuntime.EventGuard<${_dartType(payload)}>().protect($source.${_fieldDart(field)});');
        continue;
      }
      final fieldType = declared;
      final name = _fieldDart(field);
      line('@override');
      line(
          '${_dartType(fieldType)} get $name => $_readonlyRuntime.protectResult($source, $source.$name, (_qvalue) => ${_guardDescriptor(fieldType)}.protect(_qvalue));');
      if (field.mutable) {
        line(
            "set $name(${_dartType(fieldType)} value) => throw UnsupportedError('readonly field');");
      }
      final fieldDecs = model.runtimeDecorators[field];
      if (fieldDecs != null && fieldDecs.isNotEmpty) {
        line(
            "${_dartType(fieldType)} get _\$$name => throw UnsupportedError('readonly field');");
        line(
            "set _\$$name(${_dartType(fieldType)} value) => throw UnsupportedError('readonly field');");
      }
    }
    for (final property in node.properties) {
      if (property.isStatic) continue;
      final name =
          property.visibility == 'private' && !property.name.startsWith('_')
              ? '_${property.name}'
              : property.name;
      _span = property.span;
      final savedReturn = _returnView;
      _returnView = _readonlyBoundary('readonly ${property.type}');
      if (property.isExternal) {
        if (property.externalHasGetter) {
          line('${_dartType(property.type)} get $name => $source.$name;');
        }
        _returnView = savedReturn;
        if (property.externalHasSetter) {
          line(
              "set $name(${_dartType(property.type)} value) => throw UnsupportedError('readonly property');");
        }
        continue;
      }
      if (property.getter != null) {
        line(
            '${_dartType(property.type)} get $name => ${_wrapReturn(expression(property.getter!))};');
      } else if (property.getterBody != null) {
        line('${_dartType(property.type)} get $name {');
        _depth++;
        statements(property.getterBody!);
        _depth--;
        line('}');
      }
      _returnView = savedReturn;
      if (property.setterBody != null) {
        line(
            "set $name(${_dartType(property.type)} value) => throw UnsupportedError('readonly property');");
      }
    }
    for (final method in node.methods.where((m) => !m.isStatic)) {
      if (hasAnnotation(node.annotations, 'macro') && method.name == 'define') {
        continue;
      }
      if (model.jsonSynthesizedMethods.contains(method)) {
        final symbol = model.declarations[method]!;
        line(
            '${_dartType(symbol.type)} ${method.name}() => $source.${method.name}();');
        continue;
      }
      if (method.readonlyMethod ||
          method.name == 'toString' ||
          method.isOperator && method.name == '==') {
        emitFunction(method);
      } else {
        final symbol = model.declarations[method]!;
        final parameters = [
          for (final p in method.parameters)
            '${_dartType(model.declarations[p]!.type)} ${model.declarations[p]!.dartName}'
        ].join(', ');
        final title = method.isOperator && symbol.dartName == method.name
            ? 'operator ${method.name}'
            : symbol.dartName;
        line(
            "${_dartType(symbol.type)} $title${_typeParameters(method.typeParameters)}($parameters) => throw UnsupportedError('readonly method');");
        final methodDecs = model.runtimeDecorators[method];
        if (methodDecs != null && methodDecs.isNotEmpty) {
          final paramTypes = method.parameters
              .map((p) => _dartType(model.declarations[p]!.type))
              .join(', ');
          final retType = _dartType(symbol.type);
          line(
              "$retType _\$raw_${symbol.dartName}${_typeParameters(method.typeParameters)}($parameters) => throw UnsupportedError('readonly method');");
          line(
              "$retType Function($paramTypes) get _\$wrapped_${symbol.dartName} => throw UnsupportedError('readonly method');");
        }
        if (model.providerUnionMethods.containsKey(method) &&
            !method.isStatic) {
          final savedMethodGenerics = _openGenerics;
          _openGenerics = {
            ..._openGenerics,
            for (final p in method.typeParameters) p.name,
          };
          try {
            final bridgeRet = _unionBridgeReturnType(method);
            line(
                "$bridgeRet ${providerUnionBridgeName(method)}${_typeParameters(method.typeParameters, const [])}(List<Object?> \$qInputs, List<bool> \$qPresent) => throw UnsupportedError('readonly method');");
          } finally {
            _openGenerics = savedMethodGenerics;
          }
        }
        _emitDefaultBridge(method);
      }
    }
    _emitInterfaceForwarders(node, proxy: true);
    if (node.kind == 'value' || node.modifiers.contains('value')) {
      final fields = node.fields
          .where((f) => !f.isStatic && !f.isEvent && f.lazyBody == null)
          .toList();
      if (fields.isNotEmpty) _emitCopyWith(node, fields, readonlyResult: true);
    }
    if (!node.methods.any((m) => m.name == 'toString') && parent == null) {
      line('String toString() => $source.toString();');
    }
    if (!node.methods.any((m) => m.isOperator && m.name == '==') &&
        parent == null) {
      line('bool operator ==(Object other) => $source == other;');
    }
    if (!node.properties.any((p) => p.name == 'hashCode') && parent == null) {
      if (node.kind == 'value' || node.modifiers.contains('value')) {
        final fields = node.fields
            .where((f) => !f.isStatic && !f.isEvent && f.lazyBody == null)
            .map((f) => _fieldDart(f))
            .join(', ');
        line(
            'int get hashCode => $_readonlyRuntime.valueHash(this, <Object?>[$fields]);');
      } else {
        line('int get hashCode => $source.hashCode;');
      }
    }
    _guardEnvironment = saved;
    _proxyResultOwner = savedOwner;
    _depth--;
    line('}');
  }

  List<String> _splitTypeArgs(String text) => splitTypeList(text);

  (String, String) _splitFunctionType(String type) => functionTypeParts(type)!;

  String _dartImportPrefix(String name) => const {
        'abstract',
        'as',
        'covariant',
        'deferred',
        'dynamic',
        'export',
        'extension',
        'external',
        'factory',
        'Function',
        'get',
        'implements',
        'import',
        'interface',
        'late',
        'library',
        'mixin',
        'operator',
        'part',
        'required',
        'set',
        'static',
        'typedef'
      }.contains(name)
          ? r'$qudsPrefix_' + name
          : name;

  String _resolveType(String type) =>
      model.resolve(type, boundNames: _openGenerics);

  List<(RegExp, String)> _getEscapedPrefixPatterns() =>
      _escapedPrefixPatterns ??= [
        for (final entry in model.moduleSymbols.entries)
          if (entry.value.namespace != null &&
              entry.value.type == 'prefix' &&
              _dartImportPrefix(entry.key) != entry.key)
            (
              RegExp('\\b${RegExp.escape(entry.key)}\\.'),
              '${_dartImportPrefix(entry.key)}.',
            ),
      ];

  String _dartType(String type) {
    type = substituteBridgeType(type, _interfaceTypeBindings);
    if (type == 'ConversionError') {
      _requireReadonlyRuntime();
      return '$_readonlyRuntime.ConversionError';
    }
    final escapedPrefixes = _getEscapedPrefixPatterns();
    if (escapedPrefixes.isNotEmpty && type.contains('.')) {
      for (final (pattern, replacement) in escapedPrefixes) {
        type = type.replaceAll(pattern, replacement);
      }
    }
    final resolved = _resolveType(type);
    if (resolved != type) return _dartType(resolved);
    if (type.contains('@') && model.backendTypes.isNotEmpty) {
      type = type.replaceAllMapped(_backendTypeKeyRe, (match) {
        final key = match.group(0)!;
        final mapped = model.backendTypes[key];
        if (mapped == null) return key;
        final dot = mapped.indexOf('.');
        if (dot > 0) {
          final prefix = mapped.substring(0, dot);
          final importUri = model.backendTypeImports[prefix];
          if (importUri != null) {
            _imports.add("import '$importUri' as $prefix;");
          }
        }
        return mapped;
      });
    }
    if (type.startsWith('readonly ')) return _dartType(type.substring(9));
    if (type.contains(' & ') &&
        functionTypeParts(type) == null &&
        genericFunctionTypeParts(type) == null) {
      final parts = splitTopLevelTypeOp(type, ' & ');
      if (parts.length > 1) {
        return _dartType(parts.first);
      }
    }
    if (type.contains(' | ') &&
        functionTypeParts(type) == null &&
        genericFunctionTypeParts(type) == null) {
      final parts = splitTopLevelTypeOp(type, ' | ');
      if (parts.length > 1) {
        final name = _unionClass(type);
        if (_importedUnionPrefix == null) {
          _unions.add(type);
          return name;
        }
        return '$_importedUnionPrefix$name';
      }
    }
    if (isNullableType(type)) {
      final inner = _dartType(nonNullableType(type));
      if (inner == 'void' || inner == 'dynamic' || inner == 'Null') {
        return inner;
      }
      return '$inner?';
    }
    if (genericFunctionTypeParts(type) case final gen?) {
      final (tps, parameters, returns) = gen;
      final savedGenerics = _openGenerics;
      _openGenerics = {..._openGenerics, for (final tp in tps) tp.$1};
      try {
        final tpHeader = tps
            .map((tp) => tp.$2 == null || tp.$2 == 'Object?'
                ? tp.$1
                : '${tp.$1} extends ${_dartType(tp.$2!)}')
            .join(', ');
        final shapes = functionParameters(parameters);
        final parts = <String>[
          for (final p
              in shapes.where((p) => !p.named && !p.optional && !p.variadic))
            _dartType(p.type),
        ];
        final optional =
            shapes.where((p) => !p.named && p.optional && !p.variadic).toList();
        final named = shapes.where((p) => p.named && !p.variadic).toList();
        final variadic = shapes.where((p) => p.variadic).toList();
        if (optional.isNotEmpty) {
          parts.add('[${optional.map((p) => _dartType(p.type)).join(', ')}]');
        }
        if (named.isNotEmpty) {
          parts.add(
              '{${named.map((p) => '${p.optional ? '' : 'required '}${_dartType(p.type)} ${p.name}').join(', ')}}');
        }
        for (final parameter in variadic) {
          parts.add('List<${_dartType(parameter.type)}>');
        }
        return '${_dartType(returns)} Function<$tpHeader>(${parts.join(', ')})';
      } finally {
        _openGenerics = savedGenerics;
      }
    }
    if (functionTypeParts(type) != null) {
      final (parameters, returns) = _splitFunctionType(type);
      final shapes = functionParameters(parameters);
      if (packetSignature(shapes)) {
        return '${_dartType(returns)} Function(List<Object?>, List<bool>)';
      }
      final parts = <String>[
        for (final p
            in shapes.where((p) => !p.named && !p.optional && !p.variadic))
          _dartType(p.type),
      ];
      final optional =
          shapes.where((p) => !p.named && p.optional && !p.variadic).toList();
      final named = shapes.where((p) => p.named && !p.variadic).toList();
      final variadic = shapes.where((p) => p.variadic).toList();
      if (optional.isNotEmpty) {
        parts.add('[${optional.map((p) => _dartType(p.type)).join(', ')}]');
      }
      if (named.isNotEmpty) {
        parts.add(
            '{${named.map((p) => '${p.optional ? '' : 'required '}${_dartType(p.type)} ${p.name}').join(', ')}}');
      }
      for (final parameter in variadic) {
        parts.add('List<${_dartType(parameter.type)}>');
      }
      final args = parts.join(', ');
      return '${_dartType(returns)} Function($args)';
    }
    if (type.startsWith('(') && type.endsWith(')')) {
      final fields = splitTypeList(type.substring(1, type.length - 1));
      final hasNamed =
          fields.any((f) => f.trim().startsWith('{') && f.trim().endsWith('}'));
      final rendered = fields.map((f) {
        final trimmed = f.trim();
        if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
          final entries =
              splitTypeList(trimmed.substring(1, trimmed.length - 1)).map((e) {
            final t = e.trim();
            final space = t.lastIndexOf(' ');
            if (space > 0) {
              return '${_dartType(t.substring(0, space).trim())} ${t.substring(space + 1).trim()}';
            }
            return _dartType(t);
          }).join(', ');
          return '{$entries}';
        }
        return _dartType(trimmed);
      }).join(', ');
      return '($rendered${fields.length == 1 && !hasNamed ? ',' : ''})';
    }
    if (type.startsWith('Range<')) return 'Iterable<num>';
    final generic = type.indexOf('<');
    if (generic > 0 && type.endsWith('>')) {
      final head = type.substring(0, generic);
      if (head == 'QudsRegex') _useRegex = true;
      final args = splitTypeList(type.substring(generic + 1, type.length - 1));
      return '$head<${args.map(_dartType).join(', ')}>';
    }
    return type;
  }

  bool _containsPropagate(List<Statement> body) {
    for (final statement in body) {
      if (_statementPropagates(statement)) return true;
    }
    return false;
  }

  bool _statementPropagates(Statement node) => switch (node) {
        Binding() => _expressionPropagates(node.value),
        ReturnStatement() =>
          node.value != null && _expressionPropagates(node.value!),
        ExpressionStatement() => _expressionPropagates(node.expression),
        IfStatement() => _containsPropagate(node.thenBody) ||
            _containsPropagate(node.elseBody),
        ForStatement() =>
          _containsPropagate(node.body) || _containsPropagate(node.elseBody),
        WhileStatement() => _containsPropagate(node.body) ||
            _containsPropagate(node.elseBody) ||
            _expressionPropagates(node.condition),
        GuardedStatement() => _statementPropagates(node.statement) ||
            _expressionPropagates(node.condition) ||
            (node.alternate != null && _expressionPropagates(node.alternate!)),
        ParallelAssignment() => node.values.any(_expressionPropagates),
        IfCaseStatement() => _expressionPropagates(node.scrutinee) ||
            (node.guard != null && _expressionPropagates(node.guard!)) ||
            _containsPropagate(node.body) ||
            _containsPropagate(node.elseBody),
        IfLetStatement() => _containsPropagate(node.thenBody) ||
            _containsPropagate(node.elseBody),
        DeferStatement() => _expressionPropagates(node.expression),
        WhenStatement() => _containsPropagate(node.body),
        UsingStatement() => _containsPropagate(node.body),
        LockStatement() =>
          _expressionPropagates(node.mutex) || _containsPropagate(node.body),
        IndexAssignment() => _expressionPropagates(node.target) ||
            _expressionPropagates(node.value),
        MemberAssignment() => _expressionPropagates(node.value),
        LabelStatement() => _statementPropagates(node.statement),
        MatchStatement() =>
          node.arms.any((arm) => _containsPropagate(arm.body)),
        DestructureStatement() => _expressionPropagates(node.value) ||
            (node.elseBody != null && _containsPropagate(node.elseBody!)),
        GuardStatement() => _expressionPropagates(node.condition) ||
            _containsPropagate(node.elseBody),
        _ => false,
      };

  bool _expressionPropagates(Expression node) => switch (node) {
        PropagateExpression() => true,
        UnaryExpression() => _expressionPropagates(node.operand),
        BinaryExpression() =>
          _expressionPropagates(node.left) || _expressionPropagates(node.right),
        SliceExpression() => _expressionPropagates(node.object) ||
            (node.start != null && _expressionPropagates(node.start!)) ||
            (node.end != null && _expressionPropagates(node.end!)) ||
            (node.step != null && _expressionPropagates(node.step!)),
        MultiIndexExpression() => _expressionPropagates(node.object) ||
            node.axes.any((a) =>
                (a.start != null && _expressionPropagates(a.start!)) ||
                (a.end != null && _expressionPropagates(a.end!)) ||
                (a.step != null && _expressionPropagates(a.step!))),
        FormatSpecExpression() => _expressionPropagates(node.value),
        WalrusExpression() => _expressionPropagates(node.value),
        GeneratorExpression() => _expressionPropagates(node.body.iterable) ||
            (node.body.filter != null &&
                _expressionPropagates(node.body.filter!)) ||
            node.body.body.any(_expressionPropagates),
        ChainComparison() => node.operands.any(_expressionPropagates),
        CallExpression() =>
          node.arguments.any((a) => _expressionPropagates(a.value)),
        AwaitExpression() => _expressionPropagates(node.operand),
        RetryExpression() => _expressionPropagates(node.attempts) ||
            (node.delay != null && _expressionPropagates(node.delay!)) ||
            (node.backoff != null && _expressionPropagates(node.backoff!)) ||
            (node.whenCondition != null &&
                _expressionPropagates(node.whenCondition!)) ||
            (node.bodyExpr != null && _expressionPropagates(node.bodyExpr!)) ||
            (node.bodyStmts != null && _containsPropagate(node.bodyStmts!)),
        TimeoutExpression() => _expressionPropagates(node.duration) ||
            (node.bodyExpr != null && _expressionPropagates(node.bodyExpr!)) ||
            (node.bodyStmts != null && _containsPropagate(node.bodyStmts!)) ||
            (node.fallbackExpr != null &&
                _expressionPropagates(node.fallbackExpr!)) ||
            (node.fallbackStmts != null &&
                _containsPropagate(node.fallbackStmts!)),
        _ => false,
      };
}
