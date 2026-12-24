part of '../semantics.dart';

const _preludeNames = [
  'Optional',
  'missing',
  'present',
  'Result',
  'Ok',
  'Error',
  'ConversionError'
];

final _nativeSurfaceCache = <String, _NativeSurfaceMemo>{};

const _ffiNative = {
  'Int8',
  'Int16',
  'Int32',
  'Int64',
  'Uint8',
  'Uint16',
  'Uint32',
  'Uint64',
  'Float',
  'Double',
  'Void',
  'Abi',
  'Pointer',
};

const _jsInteropTypes = {
  'JSAny',
  'JSObject',
  'JSFunction',
  'JSExportedDartFunction',
  'JSArray',
  'JSPromise',
  'JSBoxedDartObject',
  'JSArrayBuffer',
  'JSDataView',
  'JSTypedArray',
  'JSInt8Array',
  'JSUint8Array',
  'JSUint8ClampedArray',
  'JSInt16Array',
  'JSUint16Array',
  'JSInt32Array',
  'JSUint32Array',
  'JSFloat32Array',
  'JSFloat64Array',
  'JSNumber',
  'JSBoolean',
  'JSString',
  'JSSymbol',
  'JSBigInt',
  'ExternalDartReference',
};

const _collectionDocs = {
  'map': 'Builds a new list by applying transform to each element.',
  'fold': 'Combines every element into one value, starting from initial.',
  'reduce': 'Combines every element into one value. An empty collection fails.',
  'sum': 'Adds numeric elements. An empty collection sums to zero.',
  'min': 'The smallest number, or null when the collection is empty.',
  'max': 'The largest number, or null when the collection is empty.',
  'count': 'How many elements there are, or how many match test.',
  'find': 'The first matching element, or null.',
  'findLast': 'The last matching element, or null.',
  'take': 'A new list of the first count elements.',
  'drop': 'Everything after the first count elements.',
  'takeLast': 'The last count elements.',
  'dropLast': 'Everything except the last count elements.',
  'skip': 'A new list without the first count elements.',
  'pad':
      'The number written with zeros on the left until it is width characters. A minus sign stays in front of the zeros.',
  'padStart':
      'The text with fill on the left until it is width characters. The fill defaults to a space.',
  'padEnd':
      'The text with fill on the right until it is width characters. The fill defaults to a space.',
  'trimIndent':
      'Removes the common minimal leading indentation of non-blank lines and trims blank leading/trailing lines.',
  'zip':
      'Pairs each element with the element at the same position. Stops at the shorter collection.',
  'lines':
      'The text split into lines. Line endings are removed and empty lines stay.',
  'clamp': 'The number limited to the inclusive bounds.',
  'sorted':
      'A new list in order. Numbers and strings compare themselves. Anything else needs a comparison.',
  'unique': 'A new list keeping the first occurrence of each element.',
  'flat': 'A new list of the elements inside each nested collection.',
  'group': 'A map from each key to the elements that produced it.',
  'join': 'Joins the elements. The separator defaults to empty.',
  'substring': 'The slice from start, through the character before end.',
};

const _mutating = {
  'add',
  'addAll',
  'remove',
  'removeAt',
  'removeLast',
  'removeWhere',
  'retainWhere',
  'clear',
  'insert',
  'insertAll',
  'putIfAbsent',
  'update',
  'updateAll',
  'shuffle',
  'sort',
  'fillRange',
  'replaceRange',
  'setAll',
  'setRange',
  'removeRange',
};

abstract class _AnalyzerBase {
  _AnalyzerBase(
      {this.library = '<input>',
      String? file,
      this.targetPlatform = 'vm',
      this.flutter = false,
      String? packageConfigFrom,
      this.testing = false})
      : _file = file ?? library,
        _packageConfigFrom = packageConfigFrom {
    model.targetPlatform = targetPlatform;
    model.flutter = flutter;
    model.testing = testing;
  }

  final String targetPlatform;
  final bool flutter;
  final bool testing;
  final model = SemanticModel();
  final _conversionDefinitions = <FunctionDeclaration, String>{};

  /// Privacy scope. A part file uses its parent's path.
  final String library;

  /// Path of the source being checked. Imports and parts resolve from here.
  final String _file;

  /// Consumer file whose `.dart_tool/package_config.json` resolves external packages.
  final String? _packageConfigFrom;
  late final _namePrefix = library == _file
      ? '_q'
      : '_qp_${sha256Hex(utf8.encode(_file)).substring(0, 12)}_';
  Map<String, Program> _libraries = const {};
  final _sdkDefaultFiles = <String>{};

  /// Symbols of an imported library, including its private names and prefixes.
  ///
  /// A call re-checks a function that has defaults. That check used to run in
  /// the importer's scope, which cannot see `_names` or `use dart:math as math`.
  final _libraryScopes = <String, _Scope>{};
  final _libraryTypes = <String, Map<String, String>>{};
  final _blockedInternalNames = <String>{};
  final _blockedInternalByPrefix = <String, Set<String>>{};
  final _core = _Scope();
  late final _global = _Scope(_core);
  late _Scope _scope = _global;
  final _checked = <FunctionDeclaration>{};
  final _checking = <FunctionDeclaration>{};
  final _typedConstructorDefaults = <ConstructorDeclaration>{};
  final _typeNames = <String>{};
  final _pendingClasses = <String>{};
  final _specialTypeLibrary = <String, String>{};
  final _typeBounds = <String, String>{};
  final _checkingBounds = <(String, String)>{};
  final _methodOwners = <FunctionDeclaration, ClassDeclaration>{};
  FunctionDeclaration? _function;
  String? _returnType;
  var _lambdaDepth = 0;
  var _lambdaAwait = false;
  var _lambdaGenerator = '';
  int _nextName = 0;
  late final _constants = ConstantEvaluator(
    constants: model.constants,
    constantValueOf: (node) => model.references[node]?.constantValue,
    typeOf: (node) => model.types[node],
    constConstructorOf: (node) => model.constCalls[node],
    fail: fail,
  );
  String? _expected;
  String? _thisType;
  String? _methodLibrary;
  final _promoted = <String, String>{};
  final _consumed = <Symbol, SourceSpan>{};
  final _lateAssigned = <Symbol>{};
  final _analyzedLazy = <FieldDeclaration>{};
  final _fieldSymbols = <Symbol>{};
  var _readonlyMethod = false;
  var _inConstructor = false;
  var _ffi = false;
  var _jsInterop = false;

  /// True while binding a `quds:` library, so its own signatures are not uses.
  var _suppressSdkUse = false;

  /// Plain type name to its prefixed key while a prefixed SDK library is bound.
  final _importedTypes = <String, String>{};

  /// A `package:` URI ending in `.dart` was imported. Unknown names pass to Dart.
  var _externalDart = false;
  String? _doType;
  int _doDepth = 0;
  int _extOpCounter = 0;
  DartSurface? _typedSurface;
  final _typedTypeNames = <String, String>{};
  Node? _nativeInstantiationTarget;
  List<String>? _nativeInstantiationArguments;
  final _labels = <String>[];
  final _switchLabels = <Set<String>>[];
  var _loopDepth = 0;

  /// True for the next loop, which is the body of a [LoopExpression].
  var _armValueLoop = false;

  /// The break type of the value loop that just finished.
  String? _valueBreakType;
  final _loops = <_LoopFrame>[];
  var _catchDepth = 0;

  /// True while a pattern on the left of `=` is binding its names.
  var _assignPattern = false;
  var _mutablePattern = false;
  var _declareNewPattern = false;
  ClassDeclaration? _configType;
  final _iterationContexts = <(Node, Symbol?)>[];
  final _walrusStack = <List<Symbol>>[];
  final _nativeInstantiations = <String, DartShape>{};

  String _resolveType(String type);
  Never fail(String message, Node node);
  Symbol create(String name, String type,
      {bool mutable = false,
      bool constant = false,
      ConstValue? constantValue,
      FunctionDeclaration? function,
      bool readonly = false,
      bool late = false,
      bool lateOpen = false,
      String reactive = '',
      bool field = false});
  Never error(String code, String message, Node node);
  void warn(String code, String message, Node node);
  Symbol? _lookupNonCore(String name);
  bool sameSignature(FunctionDeclaration a, FunctionDeclaration b);
  void registerFunction(FunctionDeclaration statement, _Scope scope,
      [List<FunctionDeclaration>? functions]);
  void registerClass(ClassDeclaration statement,
      {String? library, String? scopeName});
  void registerExtension(ExtensionDeclaration statement, {String library = ''});
  void analyzeExtension(ExtensionDeclaration type, FunctionDeclaration method);
  void analyzeLazy(ClassDeclaration type, FieldDeclaration field);
  void analyzeMethod(ClassDeclaration type, FunctionDeclaration method);
  void _typeConstructorDefaults(
      ClassDeclaration type, ConstructorDeclaration constructor);
  void analyzeInstanceField(ClassDeclaration owner, FieldDeclaration field);
  List<Parameter> _ctorParameters(
      ClassDeclaration type, ConstructorDeclaration constructor);
  String _fieldType(ClassDeclaration type, String name, SourceSpan span);
  bool? _constBool(Expression node);
  void _bindExternalDartPackage(ImportDeclaration node, String dartUri);
  (Set<String>, Set<String>)? _namesInSection(Program program, String section);
  Set<String> _exportedDartNames(ImportDeclaration node);
  void _importDartExport(ImportDeclaration statement,
      {required String home, ImportDeclaration? filter, String? qualify});
  bool _isLocalDart(ImportDeclaration node);
  DartSurface? _localDartSurface(ImportDeclaration node);
  void _bindDart(ImportDeclaration node);
  DartSurface _nativeSurface(String uri, DartSurface surface);
  void _bindNativeAlias(String name, DartTop top, String? prefix);
  void _bindSurface(ImportDeclaration node, DartSurface surface);
  Map<String, Symbol> _space(String prefix, Node node);
  void _checkInternalLibraryAccess(
      String from, String targetPath, ImportDeclaration node);
  void _bindPackage(ImportDeclaration node);
  // ignore: unused_element_parameter
  Set<String> _librarySynthetics(String path, [Set<String>? visiting]);
  String _resolveLibrary(String from, String uri);
  _FilteredImport _filteredImport(
      ImportDeclaration node, Program imported, String home);
  bool _keeps(String name, ImportDeclaration? filter);
  void _importLibrary(Program imported, String path,
      // ignore: unused_element_parameter
      {Set<String>? seen,
      ImportDeclaration? filter,
      String? qualify,
      // ignore: unused_element_parameter
      String? privacy,
      bool bind = true,
      bool check = true});
  bool _deferredPrefix(String name);
  void _checkDeferredTypeUsage(Program program);
  void _bindParts(Program program);
  void _checkMember(ClassDeclaration type, String name, Node node);
  void _touch(Symbol symbol);
  void validateType(String type, Node node, {bool allowVoid = true});
  void registerUnit(UnitDeclaration node);
  void registerBijection(BijectionDeclaration node);
  void registerFlags(FlagsDeclaration node);
  void registerLiteralUnion(LiteralUnionDeclaration node);
  Object? extractConstLiteralValue(Expression node) {
    if (node is Literal && (node.value is String || node.value is int)) {
      return node.value;
    }
    if (node is UnaryExpression &&
        node.operator == '-' &&
        node.operand is Literal &&
        (node.operand as Literal).value is int) {
      return -((node.operand as Literal).value as int);
    }
    return null;
  }

  _Scope _libraryScope(String home);
  void _importClass(ClassDeclaration statement, {required String home});
  Symbol? _typeSymbol(String name);
  String _libraryType(String type, String home,
      {Set<String> shadows = const {}});
  String _selfType(String type, ClassDeclaration? owner, String receiver);
  String get _activeLibrary;
  List<Parameter> _callParameters(
      List<Parameter> parameters, FunctionDeclaration? function);
  String _callResult(String type, FunctionDeclaration? function);
  void analyzeFunction(FunctionDeclaration function);
  void _checkLoopConsumed(
      List<Statement> body, _Scope outerScope, Map<Symbol, SourceSpan> before);
  bool returns(List<Statement> body);
  void statements(List<Statement> body, {bool nested = false});
  bool _alwaysExits(List<Statement> body);
  void check(Statement node);
  String typeApplication(TypeApplication node);
  String awaitAll(AwaitAllExpression node);
  String awaitRace(AwaitRaceExpression node);
  String awaitSettled(AwaitSettledExpression node);
  String awaitIsolate(AwaitIsolateExpression node);
  void _rejectSealedOutside(ClassDeclaration type, ClassDeclaration other);
  void _installChecks();
  void _installLog();
  String elementType(String type, Node node);
  void bindPattern(Pattern pattern, String type, {bool declare = false});
  bool _sameType(String from, String to);
  bool compatible(String from, String to);
  void _checkInterface(
      ClassDeclaration implementation, String type, Set<String> visited);
  String _qualifiedMethodType(
      String type, ClassDeclaration? owner, FunctionDeclaration method);
  bool _methodContractCompatible(
      FunctionDeclaration actual,
      ClassDeclaration actualOwner,
      Map<String, String> actualClass,
      FunctionDeclaration expected,
      ClassDeclaration expectedOwner,
      Map<String, String> expectedClass,
      {bool ignoreReturn = false});
  void _checkIntersection(List<String> parts, Node node);
  void _checkVariance(ClassDeclaration type);
  void registerAnnotation(AnnotationDeclaration node);
  void _checkMetadata(List<Metadata> notes, {Node? owner});
  void registerConfig(ConfigDeclaration node);
  FunctionDeclaration? _instanceCall(Symbol symbol);
  FunctionDeclaration? _callOnType(String type);
  String _applyCallMethod(
      CallExpression node, String type, FunctionDeclaration invoked);
  String _substitute(String type, Map<String, String> substitution);
  String _genericHead(String type);
  String _expandRawGenericEdge(String edge);
  Map<String, String> _genericSubstitution(
      String type, ClassDeclaration? declaration,
      {bool rawToBounds = false});
  List<String> _splitTypes(String inner);
  Map<String, String>? _extensionMatch(
      ExtensionDeclaration extension, String type);
  String unwrap(String type);
  bool numeric(String type);
  String? _eventPayload(String type);
  List<String>? _recordParts(String type);
  List<String>? _deconstructParts(String type);
  String _nameof(NameofExpression node);
  void _raise(RaiseStatement node);
  List<String>? _pairFields(String type);
  String? _sequenceElement(String type);
  List<String>? _mapPairTypes(String type);
  String lambda(Lambda node);
  void _checkOverride(ClassDeclaration type, FunctionDeclaration method);
  (String, String) _functionParts(String type);
  void parameterType(Parameter parameter, String type);
  T _withIteration<T>(Node owner, Symbol? item, T Function() body);
  String member(MemberAccess node);
  String? _qudsMethodValue(Expression node, String raw, String receiverType,
      ClassDeclaration declaration, FunctionDeclaration method);
  bool _isTypeReference(Expression node);
  bool _containsAwait(Expression node);
  String _classMemberType(String type, ClassDeclaration owner);
  String? memberType(String type, String name,
      [Set<String> visited = const {}, bool inheritedNative = false]);
  List<PropertyDeclaration> _propertiesOf(ClassDeclaration type);
  String _dartMember(String type, String name);
  List<FieldDeclaration> _fieldsOf(ClassDeclaration type,
      // ignore: unused_element_parameter
      [Set<ClassDeclaration> visited = const {}]);
  FunctionDeclaration? _method(ClassDeclaration type, String name,
      {int? arity,
      // ignore: unused_element_parameter
      Set<ClassDeclaration> visited = const {}});
  FunctionDeclaration? _selectClassOperator(
    ClassDeclaration owner,
    String receiverType,
    String op,
    List<String> argTypes,
  );
  (FunctionDeclaration, String)? _selectExtensionOperator(
    String receiverType,
    String op,
    List<String> argTypes,
  );
  ({String method, bool awaitCleanup})? _resolveUsingCleanup(
    String rawType, {
    required bool asyncUsing,
    // ignore: unused_element_parameter
    Set<String>? visited,
  });
  // ignore: unused_element_parameter
  bool _supportsLock(String rawType, {Set<String>? visited});
  List<FunctionDeclaration> _methods(ClassDeclaration type, String name,
      // ignore: unused_element_parameter
      {Set<ClassDeclaration> visited = const {}});
  void _assignAllMethodOverloadNames();
  FunctionDeclaration _selectOverload(
      CallExpression node, List<FunctionDeclaration> candidates, String name,
      {Map<String, String> Function(FunctionDeclaration method)?
          substitutionFor});
  FunctionDeclaration _selectMethodValue(
      Expression node, List<FunctionDeclaration> methods);
  Map<String, String> _methodClassSubstitution(
      String objectType, FunctionDeclaration method, ClassDeclaration fallback);
  (String, ClassDeclaration)? _methodReceiver(
      String type, FunctionDeclaration method,
      // ignore: unused_element_parameter
      [Set<String> visited = const {}]);
  List<FunctionDeclaration> _extensions(String type, String name);
  Map<String, String> _extensionSubstitution(
      String type, FunctionDeclaration method);
  bool computedCycle(String name, Expression body);
  String index(IndexExpression node);
  String slice(SliceExpression node);
  String multiIndex(MultiIndexExpression node);
  String chain(ChainComparison node);
  String mapLiteral(MapExpression node);
  String mapControlType(MapComprehension node);
  (String, String) mapControl(MapComprehension node);
  String spreadElementType(SpreadElement element);
  String setLiteral(SetExpression node);
  String record(RecordExpression node);
  String range(RangeExpression node);
  String awaitExpression(AwaitExpression node);
  String propagate(PropagateExpression node);
  void _requireBool(Expression condition, String message);
  void _withPromotions(Map<String, String> extra, void Function() body);
  T _withPromoted<T>(Map<String, String> extra, T Function() body);
  Map<String, String> _promotions(Expression node, {required bool whenTrue});
  void _checkIfNull(String target, String value, Node node);
  void _afterAssignment(
      String name, String target, String value, String operator);
  // ignore: unused_element_parameter
  bool _readonlyBoundarySafe(String type, [Set<String> seen = const {}]);
  void _checkReadonlyEscape(String type, Node node);
  String _readonlyView(String receiver, String memberType);
  String typeTest(TypeTestExpression node);
  String binary(BinaryExpression node);
  String binaryType(String left, String op, String right, Node node);
  String expression(Expression node);
  String _hinted(String message, String name, Iterable<String> candidates);
  Iterable<String> _visibleNames();
  Iterable<String> _memberCandidates(String type);
  String? _qudsFunctionValue(Symbol symbol, Expression node);
  bool _valueNeedsLowering(FunctionDeclaration function);
  String _callableSignature(
      List<Parameter> parameters, List<String> types, String returned);
  void _rememberValueLowering(Expression node, FunctionDeclaration function,
      List<String> typeArguments, List<String> parameterTypes,
      {String? staticOwner});
  String? _nativeFunctionValue(Symbol symbol, Node node);
  List<String> _inferNativeFunctionValue(
      Symbol symbol,
      Node node,
      List<(String, String)> parameters,
      Set<String> named,
      Set<String> optional,
      Map<String, String> formals);
  String functionType(FunctionDeclaration function);
  String unary(UnaryExpression node);
  String list(ListExpression node);
  String _widenCollection(String inferred, String prefix);
  bool aware(List<bool> flags, int index);
  String elementTypeOf(Expression element, bool nullAware);
  bool isHole(Expression node);
  bool variadicArgument(Argument argument, Parameter parameter);
  String? _collectionElement(String type);
  String _qualifyType(String dartName, String returned, String className);
  void _qualifyConstConstructor(CallExpression node, String type);
  String _passExternal(CallExpression node, Symbol symbol);
  String _callPrefixed(CallExpression node, MemberAccess callee, Symbol owner);
  String call(CallExpression node,
      {Expression? calleeOverride, List<String>? explicitMethodTypes});
  String _nativeCall(CallExpression node, Symbol symbol,
      // ignore: unused_element_parameter
      {List<String>? explicitTypes});
  String externalCall(CallExpression node, Symbol symbol);
  void _rememberGapValue(Symbol symbol, Expression value);
  bool _valueHasGap(Expression value);
  bool _parameterKindFits(Parameter expected, Parameter actual);
  ConstructorDeclaration? _synthesizedParentConstructor(ClassDeclaration type);
  String constructClass(CallExpression node, ClassDeclaration type,
      [List<String> explicit = const []]);
  Map<String, String> _checkTypeArguments(String name,
      List<TypeParameter> parameters, List<String> arguments, Node node,
      {Map<String, String> bounds = const {}});
  bool _satisfiesTypeBound(String argument, String bound,
      // ignore: unused_element_parameter
      [Set<String> visited = const {}]);
  bool _inferGeneric(String pattern, String actual, Map<String, String> found,
      List<TypeParameter> parameters);
  bool argumentsMatch(CallExpression node, List<Parameter> parameters,
      {required bool commit,
      bool allowConversions = false,
      FunctionDeclaration? function,
      _CheckedArguments? checked,
      Map<String, String> typeArguments = const {},
      Map<String, String> parameterBounds = const {},
      String? declaredReturnType});
  void restrictDefault(Expression node, Set<String> earlier, Set<String> all);
  void _rememberUnionHome(Symbol symbol, Expression value);
  void _noteUnionWrap(
      Expression value, String actual, String expected, String? prefix);
  void _checkUnionBoundary(FunctionDeclaration? function, Node node);
  String applyArguments(CallExpression node, List<Parameter> parameters,
      FunctionDeclaration? function,
      {_CheckedArguments? checked,
      Map<String, String> typeArguments = const {},
      Map<String, String> parameterBounds = const {},
      Map<String, String> defaultSubstitution = const {},
      String? declaredReturnType});
  (bool, Object?) _tryEvalStaticContract(
      Expression expr, Map<String, Object?> env);
  DartShape? _nativeShape(String type);
  bool _typedStorage(String type);
  String? _listElement(String type);
  String _dartHead(String type);
  DartMember? _sdkMember(String type, String name);
  String? _collectionGetter(String type, String name);
  String? _numberGetter(String type, String name);
  String doExpression(DoExpression node);
  bool _statementsContainAwait(List<Statement> stmts);
  String retryExpression(RetryExpression node);
  String timeoutExpression(TimeoutExpression node);
  String captureExpression(CaptureExpression node);
  void _validateConversionDefinitions();
  void _rejectConstantConversion(Expression value);
  String _conversionSignatureType(String raw, String home, Set<String> shadows);
  ConversionPlan? _customConversion(String from, String to, Node at,
      // ignore: unused_element_parameter
      {bool implicitOnly = true});
  bool _acceptExpected(Expression value, String actual, String expected);
  String conversion(ConversionExpression node);
  String withExpression(WithExpression node);
  String nullSafePipe(NullSafePipeExpression node);
  String dotShorthand(DotShorthand node);
  String assignExpression(AssignExpression node);
  String collectionIfType(CollectionIf node);
  String collectionForType(CollectionFor node);
  bool _rangeIterable(Expression node);
  String? _joinedCollection(String left, String right);
  bool _zeroStep(Expression step);
  bool _isMatchExhaustive(
      String matched, Iterable<Pattern> patterns, Iterable<Expression?> guards);
  void checkExhaustive(Node node, String matched, Iterable<Pattern> patterns,
      Iterable<Expression?> guards,
      {bool expression = false});
  Expression? _slot(Statement statement);
  void _liftExcept(_Scope outer, Set<String> local);
  Set<String> _patternNames(Pattern pattern);
  void _joinGuarded(GuardedStatement node, String elseType);
  String loopExpression(LoopExpression node);
  String whereExpression(WhereExpression node);
  String ifExpression(IfExpression node);
  String matchExpression(MatchExpression node);
  String? tryJoinTypes(String left, String right);
  bool _externalNominal(String type);
  String thisExpression(ThisExpression node);
  String tryExpression(TryExpression node);
  String joinTypes(String left, String right, Node node);
}
