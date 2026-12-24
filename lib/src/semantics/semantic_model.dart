part of '../semantics.dart';

class Symbol {
  Symbol(this.name, this.dartName, this.type,
      {this.mutable = false,
      this.constant = false,
      this.constantValue,
      FunctionDeclaration? function,
      this.classDeclaration,
      this.classCase,
      this.parameterTypes = const [],
      this.readonly = false,
      this.late = false,
      this.lateOpen = false,
      this.reactive = '',
      this.field = false,
      this.library = '',
      this.namespace,
      this.external = false,
      this.callable = false,
      this.nativeTop,
      this.nativeMember,
      this.nativeClass,
      this.nativeConstructor = false,
      this.optionalParameters = 0,
      this.documentation,
      this.signature,
      this.originFile,
      this.originLine = 0,
      this.originColumn = 0,
      this.originOffset = 0});
  final String name, dartName;
  String type;
  final bool mutable, constant, late, lateOpen, field;

  /// A name that comes from a Dart library. Calls keep the written arguments.
  final bool external;

  /// A Dart function or unnamed constructor read from an SDK source.
  final bool callable;
  final DartTop? nativeTop;
  final DartMember? nativeMember;
  final DartShape? nativeClass;
  final bool nativeConstructor;

  /// How many trailing [parameterTypes] may be omitted.
  final int optionalParameters;

  /// Documentation comments from a Dart SDK source, or a builtin.
  final String? documentation;

  /// Signature shown when the pointer rests on this name.
  final String? signature;

  /// Absolute path of the Dart source that declares this name.
  final String? originFile;
  final int originLine;
  final int originColumn;
  final int originOffset;

  /// Names brought in by `use ... as prefix`. Null for every other symbol.
  final Map<String, Symbol>? namespace;

  /// Empty, `state`, or `computed`.
  final String reactive;
  final ConstValue? constantValue;
  final overloads = <FunctionDeclaration>[];
  final ClassDeclaration? classDeclaration;
  final ClassCase? classCase;
  final List<String> parameterTypes;
  final bool readonly;

  /// Empty means the compilation being checked.
  final String library;
  FunctionDeclaration? get function =>
      overloads.length == 1 ? overloads.single : null;

  Symbol withFunction(FunctionDeclaration? function) {
    if (function != null) overloads.add(function);
    return this;
  }
}

class _Scope {
  _Scope([this.parent]);
  final _Scope? parent;
  final symbols = <String, Symbol>{};
  final typeBindings = <String, String>{};
  Map<String, String> get lexicalTypes => typeBindings.isEmpty
      ? parent?.lexicalTypes ?? const {}
      : {...?parent?.lexicalTypes, ...typeBindings};
  Symbol? lookup(String name) => symbols[name] ?? parent?.lookup(name);
}

class _LoopFrame {
  _LoopFrame(this.value);
  final bool value;
  String? breakType;
}

class ConversionPlan {
  const ConversionPlan(
      this.function, this.library, this.typeArguments, this.resultType);
  final FunctionDeclaration function;
  final String library;
  final List<String> typeArguments;
  final String resultType;
}

/// Plan for element-wise built-in unary operators (`-`, `+`, `~`) on `List<T>`.
class UnaryListPlan {
  const UnaryListPlan({
    required this.levelElementTypes,
    required this.leafDynamic,
    this.leafOperator,
  });

  final List<String> levelElementTypes;
  final bool leafDynamic;
  final FunctionDeclaration? leafOperator;
}

class SemanticModel {
  String library = '';
  String targetPlatform = 'vm';
  bool flutter = false;
  bool testing = false;
  final implicitConversions = <Expression, ConversionPlan>{};
  final explicitConversions = <ConversionExpression, ConversionPlan>{};
  final wrappedConversions = <ConversionExpression,
      ({ClassDeclaration declaration, bool toWrapped})>{};
  final units = <String, UnitInfo>{};
  final compoundUnitRules = <(String, String, String), String>{};
  final resolvedUnitLiterals =
      <Expression, ({UnitInfo unit, String scale, num baseValue})>{};
  final unitCalls = <CallExpression, ({UnitInfo unit, String? scale})>{};
  final unitConversions = <ConversionExpression,
      ({UnitInfo unit, String? scale, bool toUnderlying})>{};
  final unitRatioOps = <Node>{};
  final unitScalarMulSwapped = <Node>{};
  final unitCompoundOps = <Node,
      ({
    String op,
    String leftType,
    String rightType,
    String resultType,
    bool resultIsInt,
  })>{};
  final bijections = <String, BijectionInfo>{};
  final bijectionIndexForward = <IndexExpression, bool>{};
  final flags = <String, FlagsInfo>{};
  final flagMembershipOps = <Node, bool>{}; // true = `in`, false = `not in`
  final flagConversions =
      <ConversionExpression, ({FlagsInfo flags, bool toBits})>{};
  final literalUnions = <String, LiteralUnionInfo>{};
  final literalUnionConversions =
      <ConversionExpression, ({LiteralUnionInfo union, bool toBase})>{};
  final literalUnionTypeTests = <TypeTestExpression, LiteralUnionInfo>{};
  final references = <Node, Symbol>{};
  final declarations = <Node, Symbol>{};
  final assignments = <Binding>{};
  final rebinding = <Pattern>{};
  final types = <Expression, String>{};
  final operatorCalls = <Node, FunctionDeclaration>{};
  final unaryListPlans = <UnaryExpression, UnaryListPlan>{};
  final regexLiterals = <RegexLiteral, ParsedRegexInfo>{};
  final radixLiterals = <RadixLiteral, ParsedRadixLiteral>{};
  final decimalLiterals = <DecimalLiteral, ParsedDecimalLiteral>{};
  final autoImportedExactMath = <String>{};

  /// Stable field views specialized in each declaring class’s formal parameters.
  final classFields = <ClassDeclaration, List<FieldDeclaration>>{};

  /// Parameter order expressed as indices into source-order arguments.
  final argumentOrder = <CallExpression, List<int>>{};
  final inferredTypeArguments = <CallExpression, List<String>>{};
  final instantiatedParameterTypes = <CallExpression, List<String>>{};
  final contextualFunctionArguments = <Expression, List<String>>{};
  final validatedQudsFunctionValues = <Expression>{};
  final instantiatedFunctionValues = <TypeApplication>{};
  final functionValueCalls = <CallExpression>{};
  final nativeArguments = <CallExpression, List<(String?, int)>>{};

  /// Closures that restore Quds defaults or hide intersection type parameters.
  final providerUnionFunctions = <FunctionDeclaration>{};
  final providerUnionMethods = <FunctionDeclaration, ClassDeclaration>{};
  final providerUnionImports = <ImportDeclaration, Set<FunctionDeclaration>>{};
  final intersectionCasts = <MemberAccess, String>{};
  final reboxAs = <Expression, String>{};
  final providerDefaultImports =
      <ImportDeclaration, Set<FunctionDeclaration>>{};
  final interfaceForwardingPlans =
      <ClassDeclaration, List<InterfaceForwardingPlan>>{};
  final interfaceDefaultPrefixes = <String, String>{};
  final providerDefaultMethods = <FunctionDeclaration, ClassDeclaration>{};
  final providerDefaultFunctions = <FunctionDeclaration>{};

  /// SDK functions whose generated bridge must be imported by this library.
  final providerBridgeImports = <FunctionDeclaration>{};
  final qudsValueLowerings = <Expression, QudsValueLowering>{};

  /// Imported calls that omit an earlier optional positional slot.
  final providerGapCalls = <CallExpression>{};

  /// Stored Quds values whose closure was bound to a gap packet.
  final gapValues = <Symbol>{};
  final functionValueGapCalls = <CallExpression>{};

  /// Imported constructor calls whose omitted defaults stay in the provider.
  final constructorGapTargets = <CallExpression, ClassDeclaration>{};
  final constructorGapDeclarations = <CallExpression, ConstructorDeclaration>{};

  /// Class type arguments for a constructor call, used when a default
  /// expression mentions those parameters.
  final constructorSubstitutions = <CallExpression, Map<String, String>>{};

  /// Calls whose callee is a packet value rather than a Dart function.
  final packetValueCalls = <CallExpression>{};

  /// Index of the variadic slot in a function-value call, in signature order.
  final functionValueVariadicIndex = <CallExpression, int>{};

  /// Element type packed into the list argument of a variadic function value.
  final functionValueVariadicElements = <CallExpression, String>{};

  /// Declaring type used when an inherited static method is torn off.
  final staticValueOwners = <Expression, String>{};

  /// Return type whose readonly view must wrap a torn-off method.
  final qudsValueResultGuards = <Expression, String>{};

  /// Const expressions that were evaluated. Short-circuited operands are absent.
  final constants = <Expression, ConstValue>{};

  /// Const constructor calls. The value is the instantiated parameter list.
  final constCalls = <CallExpression, ConstConstructor>{};

  /// Synthetic `result` symbols bound inside function `ensure` / `ensure!` contracts (QUDS-172).
  final ensureResultSymbols = <FunctionDeclaration, Symbol>{};
  final imports = <ImportDeclaration>[];
  final warnings = <CompilerException>[];
  final enumNames = <String>{};
  final traces = <CatchClause, Symbol>{};
  final asyncLambdas = <Lambda>{};
  final variadicArguments = <CallExpression, List<int>>{};
  final implicitThis = <Identifier>{};

  /// The index binding of `for index, name in`, or the first field of a pair.
  final loopIndexes = <Node, Symbol>{};
  final loopContextIndexes = <Node, Symbol>{};
  final loopContextBodyIndexes = <Node>{};
  final loopContextMembers = <MemberAccess, (Symbol, String)>{};
  final loopContextSnapshots = <Node, Symbol>{};
  final loopContextTotals = <Node, Symbol>{};
  final loopContextOwners = <MemberAccess, Node>{};

  /// `for a, b in` walks a pair instead of an index.
  final loopPairs = <Node>{};

  /// New bindings introduced by `:=` walrus expressions that must be hoisted
  /// immediately before the enclosing statement or comprehension iteration.
  final walrusHoists = <Node, List<Symbol>>{};

  /// Functions annotated with `@contextmanager`.
  final contextManagerFunctions = <FunctionDeclaration>{};

  /// `using` statements whose resource expression invokes a `@contextmanager`
  /// generator and therefore binds the yielded element `T` and drives its iterator.
  final contextManagerUsing = <UsingStatement>{};

  /// QUDS-169: Static named-record argument splatting (`fn(...cfg)`). Maps each
  /// filled parameter index to `(callArgIndex, recordFieldAccessor)`.
  final recordSplats = <CallExpression, Map<int, (int, String)>>{};

  /// QUDS-169: Call argument indices that are static record spreads.
  final recordSplatArgs = <CallExpression, Set<int>>{};

  /// QUDS-170: Element-wise comparison on `List<num>` (`depth: 1`) or
  /// `List<List<num>>` (`depth: 2`) producing a boolean mask.
  final broadcastMaskOps = <Node, ({int depth, String op})>{};

  /// QUDS-170: Boolean mask indexing (`v[v > 0]` -> depth 1, `M[M > 0]` -> depth 2).
  final booleanMaskIndexes = <IndexExpression, int>{};

  /// QUDS-171: Functions annotated with `@memoize` / `@memoize(maxSize: N)`.
  final memoizedFunctions = <FunctionDeclaration, int>{};
  final extensions = <ExtensionDeclaration>[];
  final aliases = <String, String>{};
  final genericAliases = <String, (Map<String, String>, String)>{};

  /// Alias name to the `quds:` library that declared it.
  final sdkAliases = <String, String>{};
  final classes = <String, ClassDeclaration>{};

  /// `quds:` libraries whose classes, functions, or extensions are used.
  final usedSdk = <String>{};

  /// Names touched from each `quds:` import. A section import shows these.
  final usedSdkNames = <String, Set<String>>{};

  /// Public names of a `quds:` library that exist in its generated Dart.
  ///
  /// Aliases are erased, so they are absent. Names re-exported from `dart:`
  /// are included.
  final sdkDartNames = <String, Set<String>>{};

  final _genericAliasRegex = <String, RegExp>{};
  final _resolveCache = <String, String>{};
  int _resolveCacheVersion = -1;
  static final _identRe = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');

  String resolve(String type,
      {Set<String> boundNames = const {},
      Map<String, String> lexicalTypes = const {}}) {
    final canCache = boundNames.isEmpty &&
        lexicalTypes.isEmpty &&
        activeAliasShadows.isEmpty;
    if (canCache) {
      final version = aliases.length * 31 + genericAliases.length;
      if (version != _resolveCacheVersion) {
        _resolveCache.clear();
        _resolveCacheVersion = version;
      } else {
        final hit = _resolveCache[type];
        if (hit != null) return hit;
      }
    }
    if (aliases.isEmpty && genericAliases.isEmpty && lexicalTypes.isEmpty) {
      if (canCache) _resolveCache[type] = type;
      return type;
    }
    final protected = {
      for (var i = 0; i < boundNames.length; i++)
        boundNames.elementAt(i): '@#bound$i#'
    };
    var current =
        protected.isEmpty ? type : substituteBridgeType(type, protected);
    final seen = <String>{};
    while (seen.add(current)) {
      var next = (aliases.isEmpty && lexicalTypes.isEmpty)
          ? current
          : _substituteBridgeTypeFiltered(
              current,
              aliases,
              excluded: activeAliasShadows,
              overrides: lexicalTypes,
            );
      if (genericAliases.isNotEmpty) {
        Set<String>? idents;
        for (final entry in genericAliases.entries) {
          if (activeAliasShadows.contains(entry.key)) continue;
          final dot = entry.key.indexOf('.');
          final tail = dot < 0 ? entry.key : entry.key.substring(dot + 1);
          idents ??= {
            for (final m in _identRe.allMatches(next)) m.group(0)!,
          };
          if (!idents.contains(tail) || !next.contains(entry.key)) continue;
          final pattern = _genericAliasRegex.putIfAbsent(
            entry.key,
            () => RegExp(
                '(?<![\\w.])${RegExp.escape(entry.key)}(?:<([^<>]*(?:<[^<>]*>[^<>]*)*)>)?(\\?)?'),
          );
          final updated = next.replaceAllMapped(pattern, (match) {
            final supplied = match.group(1) == null
                ? <String>[]
                : splitTypeList(match.group(1)!);
            final subs = <String, String>{};
            var idx = 0;
            for (final p in entry.value.$1.entries) {
              subs[p.key] = idx < supplied.length ? supplied[idx] : p.value;
              idx++;
            }
            final expanded = substituteDartType(entry.value.$2, subs);
            return match.group(2) == null ? expanded : nullableType(expanded);
          });
          if (updated != next) {
            next = updated;
            idents = null;
          }
        }
      }
      if (next == current) break;
      current = next;
    }
    for (final entry in protected.entries) {
      current = current.replaceAll(entry.value, entry.key);
    }
    if (canCache) _resolveCache[type] = current;
    return current;
  }

  static final _backendKeyRe = RegExp(r'@[A-Za-z0-9_.]+');
  final _reverseVisibleAliasCache = <String, String>{};
  int _reverseAliasCacheVersion = -1;

  /// Internal native identity keys are never part of user-facing type text.
  String displayType(String text) {
    if (!text.contains('@') || backendTypes.isEmpty) return text;
    if (_reverseAliasCacheVersion != aliases.length) {
      _reverseVisibleAliasCache.clear();
      for (final alias in aliases.entries) {
        if (!alias.key.startsWith('@') && alias.value.startsWith('@')) {
          _reverseVisibleAliasCache.putIfAbsent(alias.value, () => alias.key);
        }
      }
      _reverseAliasCacheVersion = aliases.length;
    }
    return text.replaceAllMapped(_backendKeyRe, (match) {
      final key = match.group(0)!;
      final backend = backendTypes[key];
      if (backend == null) return key;
      return _reverseVisibleAliasCache[key] ?? backend.split('.').last;
    });
  }

  final wrapAs = <Expression, String>{};

  /// Dart prefix, including the dot, for a binding whose union lives in an
  /// imported library. An empty string is an unprefixed import.
  final unionPrefixes = <Symbol, String>{};

  /// Same prefix for one expression that must be wrapped as that library's
  /// sealed union. Absent means the union class is emitted in this library.
  final unionWrapPrefixes = <Expression, String>{};

  /// Tear-off whose function type mentions a union owned by the import prefix.
  final unionExpressionPrefixes = <Expression, String>{};
  final captures = <CaptureExpression, List<(Symbol outer, Symbol copy)>>{};
  final shapes = <Node, List<String>>{};
  final withPlans = <WithExpression, WithUpdateNode>{};
  final skipped = <Statement>{};
  final parts = <PartDirective>[];
  final asyncDefers = <DeferStatement>{};
  final asyncRetries = <RetryExpression>{};
  final asyncTimeoutFallbacks = <TimeoutExpression>{};
  final retryWhenSymbols = <RetryExpression, Symbol>{};
  final annotations = <String>{};
  final annotationShapes = <String, AnnotationDeclaration>{};
  final decorators = <String>{};
  final runtimeDecorators = <Node, List<Metadata>>{};
  final reflectable = <ClassDeclaration>{};
  final jsonClasses = <ClassDeclaration>{};
  final jsonSynthesizedMethods = <FunctionDeclaration>{};

  /// Classes keyed by the declaration, so a prefixed name still finds its library.
  final libraryOf = <ClassDeclaration, String>{};

  /// Prelude types removed by `use quds:core show` or `hide`.
  final hiddenTypes = <String>{};

  /// Module scope after a successful analysis, including imports and prelude.
  final moduleSymbols = <String, Symbol>{};

  /// Public members of Dart SDK classes read from the SDK sources.
  final dartShapes = <String, DartShape>{};
  // Non-source-spellable nominal identities for types in imported signatures.
  final internalTypes = <String, Symbol>{};
  final activeAliasShadows = <String>{};
  final backendTypes = <String, String>{};
  final backendTypeImports = <String, String>{};

  /// Dart import URI for a `package:` or `generated:` library that was loaded.
  final resolvedImports = <ImportDeclaration, String>{};
  final resolvedParts = <PartDirective, String>{};

  /// Public names selected by a `::section` import, in source order.
  final sectionImports = <ImportDeclaration, List<String>>{};

  /// Library key whose touched names belong to [sectionImports].
  final importHomes = <ImportDeclaration, String>{};

  /// Synthetic runtime symbols (`Optional`, `missing`, `$qudsKnownGuards`) that
  /// an imported or exported Quds library may emit into Dart scope.
  final importSynthetics = <ImportDeclaration, Set<String>>{};

  /// Emit `@protected` because this package depends on `package:meta`.
  var protectWithMeta = false;

  /// Resolved cleanup method (`dispose` or `close`) and whether to `await` it.
  final usingCleanup = <UsingStatement, ({String method, bool awaitCleanup})>{};
}

class _FilteredImport {
  const _FilteredImport(this.filter, this.empty);
  final ImportDeclaration? filter;

  /// True when the section selects no names, so nothing is bound.
  final bool empty;
}

/// A symbol for one name read from a Dart SDK library.
///
/// [library] is set when the name arrives through a `quds:` re-export, so
/// using it still loads that SDK library.
Symbol symbolForDart(DartTop top, [DartShape? shape, String library = '']) {
  if (top.isType) {
    final namespace = <String, Symbol>{};
    final constructors = shape?.constructors ?? const <String, DartMember>{};
    for (final entry in constructors.entries) {
      if (entry.key.isEmpty) continue;
      namespace[entry.key] = _dartMemberSymbol(entry.value, top.type,
          owner: shape, constructor: true);
    }
    final statics = shape?.statics ?? const <String, DartMember>{};
    for (final entry in statics.entries) {
      namespace.putIfAbsent(
          entry.key, () => _dartMemberSymbol(entry.value, entry.value.type));
    }
    final unnamed = constructors[''];
    return Symbol(
      top.name,
      top.name,
      top.type,
      external: true,
      nativeTop: top,
      nativeClass: shape,
      nativeConstructor: true,
      callable: unnamed != null,
      parameterTypes: unnamed == null
          ? const []
          : [for (final parameter in unnamed.parameters) parameter.$2],
      optionalParameters: unnamed?.optional ?? 0,
      namespace: namespace.isEmpty ? null : namespace,
      library: library,
      documentation: top.documentation,
      signature: dartTopHead(top),
      originFile: top.file.isEmpty ? null : top.file,
      originLine: top.line,
      originColumn: top.column,
      originOffset: top.offset,
    );
  }
  ConstValue? value;
  if (top.number != null) value = ConstDouble(top.number!);
  if (top.integer != null) value = ConstInt(top.integer!);
  return Symbol(
    top.name,
    top.name,
    top.type,
    external: top.callable,
    callable: top.callable,
    nativeTop: top,
    constant: top.constant,
    constantValue: value,
    parameterTypes: [for (final parameter in top.parameters) parameter.$2],
    optionalParameters: top.optional,
    library: library,
    documentation: top.documentation,
    signature: dartTopHead(top),
    originFile: top.file.isEmpty ? null : top.file,
    originLine: top.line,
    originColumn: top.column,
    originOffset: top.offset,
  );
}

Symbol _dartMemberSymbol(DartMember member, String type,
    {DartShape? owner, bool constructor = false}) {
  return Symbol(
    member.name,
    member.name,
    member.getter ? member.type : type,
    external: true,
    callable: !member.getter,
    nativeMember: member,
    nativeClass: owner,
    nativeConstructor: constructor,
    parameterTypes: [for (final parameter in member.parameters) parameter.$2],
    optionalParameters: member.optional,
    documentation: member.documentation,
    signature: dartMemberHead(member),
    originFile: member.file.isEmpty ? null : member.file,
    originLine: member.line,
    originColumn: member.column,
    originOffset: member.offset,
  );
}

const _stringMembers = [
  'length',
  'isEmpty',
  'isNotEmpty',
  'chars',
  'lines',
  'contains',
  'startsWith',
  'endsWith',
  'substring',
  'codeUnitAt',
  'toUpperCase',
  'toLowerCase',
  'trim',
  'split',
  'indexOf',
  'replaceAll',
  'take',
  'drop',
  'takeLast',
  'dropLast',
  'padStart',
  'padEnd',
  'trimIndent',
];

const _iterableMembers = [
  'length',
  'isEmpty',
  'isNotEmpty',
  'first',
  'last',
  'contains',
  'elementAt',
  'join',
  'toList',
  'toSet',
  'map',
  'fold',
  'reduce',
  'sum',
  'min',
  'max',
  'count',
  'find',
  'findLast',
  'take',
  'zip',
  'drop',
  'takeLast',
  'dropLast',
  'skip',
  'sorted',
  'unique',
  'flat',
  'group',
  'where',
  'any',
  'every',
  'forEach',
];

const _listMembers = [
  'add',
  'addAll',
  'insert',
  'removeAt',
  'removeLast',
  'remove',
  'clear',
  'sort',
  'sublist',
  'indexOf',
  'reversed',
];

const _setMembers = ['add', 'addAll', 'remove', 'clear'];

const _mapMembers = [
  'length',
  'isEmpty',
  'isNotEmpty',
  'keys',
  'values',
  'containsKey',
  'remove',
  'clear',
  'addAll',
  'putIfAbsent',
  'forEach',
];

const _numberMembers = [
  'abs',
  'round',
  'floor',
  'ceil',
  'plain',
  'clamp',
  'fixed',
];

/// True when generated Dart should import this `quds:` library.
///
/// A prelude-only `use quds:core` does not. An alias is erased, so using only
/// an alias does not either. An `export` does, because the names leave the file.
bool emitsSdkImport(ImportDeclaration node, SemanticModel model) {
  if (model.skipped.contains(node)) return false;
  if (sdkLibraryName(node.uri) == null) return false;
  final names = model.sdkDartNames[node.uri] ?? const <String>{};
  if (names.isEmpty) return false;
  if (node.show.isNotEmpty && !node.show.any(names.contains)) return false;
  if (node.export) return true;
  return model.usedSdk.contains(node.uri);
}

bool isReadonlyMethod(FunctionDeclaration method) =>
    method.readonlyMethod ||
    method.name == 'toString' ||
    method.isOperator && method.name == '==';

ClassDeclaration? readonlyClassFor(SemanticModel model, String type) {
  type = stripReadonlyType(model.resolve(type));
  type = nonNullableType(type);
  final bracket = type.indexOf('<');
  final head = bracket < 0 ? type : type.substring(0, bracket);
  return model.classes[head] ??
      model.internalTypes[head]?.classDeclaration ??
      model.moduleSymbols[head]?.classDeclaration;
}

bool supportsReadonlyClass(SemanticModel model, ClassDeclaration node,
    [Set<ClassDeclaration> seen = const {}]) {
  if (seen.contains(node) ||
      node.kind == 'sealed' ||
      node.modifiers.contains('sealed')) {
    return false;
  }
  if (!const {
        'class',
        'value',
        'abstract',
        'base',
        'final',
        'sealed',
        'interface',
        'mixinClass'
      }.contains(node.kind) ||
      node.mixins.isNotEmpty) {
    return false;
  }
  if (node.superclass case final parentType?) {
    final parent = readonlyClassFor(model, parentType);
    if (parent == null ||
        (node.kind != 'interface' && parent.kind == 'interface')) {
      return false;
    }
    return supportsReadonlyClass(model, parent, {...seen, node});
  }
  return true;
}

// Local to one successful argument check; never reused between overload trials.
/// A Quds callable stored as a value when its Dart tear-off is not the Quds signature.
class QudsValueLowering {
  const QudsValueLowering(
      this.function, this.typeArguments, this.parameterTypes,
      {this.staticOwner});
  final FunctionDeclaration function;
  final List<String> typeArguments;

  /// Parameter types after class and method specialization, in source order.
  final List<String> parameterTypes;

  /// Declaring type of an inherited static method. Null for instance tear-offs.
  final String? staticOwner;
}

class _CheckedArguments {
  final inferred = <String, String>{};
  final types = <Expression, String>{};
  final variadics = <Argument>{};
  final conversions = <Expression, ConversionPlan>{};
}

String jsonFieldKey(FieldDeclaration field) {
  for (final note in field.annotations) {
    if (note.name != 'JsonKey') continue;
    for (final arg in note.arguments) {
      if (arg.name == 'name' &&
          arg.value is Literal &&
          (arg.value as Literal).value is String) {
        return (arg.value as Literal).value as String;
      }
    }
  }
  return field.name;
}

bool jsonFieldIgnored(FieldDeclaration field) {
  for (final note in field.annotations) {
    if (note.name != 'JsonKey') continue;
    for (final arg in note.arguments) {
      if (arg.name == 'ignore' &&
          arg.value is Literal &&
          (arg.value as Literal).value is bool) {
        return (arg.value as Literal).value as bool;
      }
    }
  }
  return false;
}

String jsonDiscriminator(ClassDeclaration cls) {
  for (final note in cls.annotations) {
    if (note.name != 'Json') continue;
    for (final arg in note.arguments) {
      if (arg.name == 'discriminator' &&
          arg.value is Literal &&
          (arg.value as Literal).value is String) {
        return (arg.value as Literal).value as String;
      }
    }
  }
  return 'type';
}

class _NativeSurfaceMemo {
  const _NativeSurfaceMemo(
    this.source,
    this.mapped,
    this.backendTypes,
    this.backendTypeImports,
    this.internalTypes,
    this.dartShapes,
  );

  final DartSurface source;
  final DartSurface mapped;
  final Map<String, String> backendTypes;
  final Map<String, String> backendTypeImports;
  final Map<String, Symbol> internalTypes;
  final Map<String, DartShape> dartShapes;
}

/// Tree plan for shallow and deep `with:` immutable object updates.
class WithUpdateNode {
  /// Creates a [WithUpdateNode].
  const WithUpdateNode({
    required this.className,
    required this.allFields,
    required this.directValues,
    required this.nested,
    required this.useCopyWith,
  });

  final String className;
  final List<String> allFields;
  final Map<String, Expression> directValues;
  final Map<String, WithUpdateNode> nested;
  final bool useCopyWith;
}

/// Static metadata for a compile-time `unit` family declaration.
class UnitInfo {
  /// Creates a [UnitInfo].
  const UnitInfo({
    required this.declaration,
    required this.name,
    required this.underlyingType,
    required this.baseScaleName,
    required this.factors,
    this.formulaLeft,
    this.formulaOp,
    this.formulaRight,
  });

  final UnitDeclaration declaration;
  final String name;
  final String underlyingType; // 'double' or 'int'
  final String baseScaleName;
  final Map<String, num> factors;
  final String? formulaLeft;
  final String? formulaOp;
  final String? formulaRight;

  bool get isInt => underlyingType == 'int';
}

/// Static metadata for a compile-time 1-to-1 `bijection` declaration.
class BijectionInfo {
  /// Creates a [BijectionInfo].
  const BijectionInfo({
    required this.declaration,
    required this.name,
    required this.leftType,
    required this.rightType,
    required this.entries,
    this.leftName,
    this.rightName,
    this.toRightAccessor,
    this.toLeftAccessor,
  });

  final BijectionDeclaration declaration;
  final String name;
  final String leftType;
  final String rightType;
  final String? leftName;
  final String? rightName;
  final String? toRightAccessor;
  final String? toLeftAccessor;
  final List<(Object, Object)> entries;
}

/// Static metadata for a type-safe `flags` bitflag declaration.
class FlagsInfo {
  /// Creates a [FlagsInfo].
  const FlagsInfo({
    required this.declaration,
    required this.name,
    required this.usesBigInt,
    required this.baseFlags,
    required this.members,
    required this.allMask,
  });

  final FlagsDeclaration declaration;
  final String name;

  /// True when any bit index >= 31 (auto-upgraded to BigInt for VM+Web safety).
  final bool usesBigInt;

  /// Single-bit base flags in declaration order.
  final List<(String, BigInt)> baseFlags;

  /// All declared flags, composite aliases, plus `none` and `all`.
  final Map<String, BigInt> members;

  /// Bitwise OR of all base flags.
  final BigInt allMask;

  String get bitsType => usesBigInt ? 'BigInt' : 'int';
}

/// Static metadata for a literal union type (`type HttpMethod = "GET" | "POST"`).
class LiteralUnionInfo {
  /// Creates a [LiteralUnionInfo].
  const LiteralUnionInfo({
    required this.declaration,
    required this.name,
    required this.baseType,
    required this.values,
    required this.valueSet,
  });

  final LiteralUnionDeclaration declaration;
  final String name;

  /// Underlying Dart/Quds primitive type (`'String'` or `'int'`).
  final String baseType;

  /// Allowed constant literal values in declaration order.
  final List<Object> values;

  /// Fast membership set of allowed literal values.
  final Set<Object> valueSet;

  /// Canonical display representation used in diagnostics and match universes.
  String formatValue(Object v) => v is String ? '"$v"' : '$v';
}
