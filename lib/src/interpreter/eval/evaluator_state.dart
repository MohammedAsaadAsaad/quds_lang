part of '../evaluator.dart';

// Abstract cross-mixin dispatch stubs mirror concrete optional parameters.
// ignore_for_file: unused_element_parameter

typedef StatementHook = Future<void> Function(
  Statement statement,
  QudsEnvironment env,
);

/// Hook invoked before calling a function/method (used by policy & audit).
typedef CallHook = Future<void> Function(
  String name,
  List<Object?> positional,
  Map<String, Object?> named,
  SourceSpan span,
  String? requiredCapability,
);

/// Hook invoked to resolve `use ...` imports.
typedef ImportHook = Future<void> Function(
  ImportDeclaration declaration,
  QudsEnvironment targetEnv,
);

/// Core AST evaluator for Quds programs and expressions.

const Set<String> _builtInCompileTimeAnnotations = {
  'Json',
  'JsonKey',
  'Reflectable',
  'deprecated',
  'override',
  'macro',
  'consumes',
  'protected',
  'tool',
  'contextmanager',
  'memoize',
};

const _noMember = Object();

final Expando<_WhileLoopMeta> _whileMetaCache =
    Expando<_WhileLoopMeta>('quds_while_meta');

final Expando<bool> _forSimpleRangeCache =
    Expando<bool>('quds_for_simple_range');

final Expando<QudsClass> _memberFieldIc =
    Expando<QudsClass>('quds_member_field_ic');

final Expando<bool> _tailReturnOnlyCache =
    Expando<bool>('quds_tail_return_only');

/// True when [body] ends with a `ReturnStatement` and contains no local
/// function declarations needing hoisting (allowing tail-return evaluation
/// without throwing [ReturnSignal]).
bool _canUseTailReturnFastPath(List<Statement> body) {
  final cached = _tailReturnOnlyCache[body];
  if (cached != null) return cached;
  var ok = body.isNotEmpty && body.last is ReturnStatement;
  if (ok) {
    for (var i = 0; i < body.length - 1; i++) {
      final s = body[i];
      if (s is FunctionDeclaration ||
          s is ClassDeclaration ||
          s is ReturnStatement) {
        ok = false;
        break;
      }
    }
  }
  _tailReturnOnlyCache[body] = ok;
  return ok;
}

abstract class _QudsEvaluatorBase {
  _QudsEvaluatorBase({
    required this.globalEnv,
    required this.onPrint,
    required this.onOutput,
    this.onStepProgress,
    this.onBeforeStatement,
    this.onBeforeCall,
    this.onBeforeCallRequiresCapabilityOnly = false,
    this.checkCapabilitySync,
    this.trackFrameLocals = true,
    this.onImport,
    this.maxSteps,
    this.timeout,
    this.maxCallDepth = 256,
    this.maxCollectionLength,
    this.maxStringLength,
    this.maxHeapBytes,
    this.maxLoopIterations,
    this.yieldEveryNSteps = 2000,
    this.allowMutation = true,
    this.allowAsync = true,
    this.allowClasses = true,
    this.allowExceptions = true,
    this.allowImports = true,
    this.enableTier1Loops = true,
    this.interactiveInputs = const {},
    this.profiler,
  });

  final QudsEnvironment globalEnv;

  final void Function(String text, SourceSpan span) onPrint;

  final void Function(Object output, SourceSpan span) onOutput;

  final void Function(int steps, SourceSpan span)? onStepProgress;

  final StatementHook? onBeforeStatement;

  final CallHook? onBeforeCall;

  final bool onBeforeCallRequiresCapabilityOnly;

  final void Function(String name, String capability, SourceSpan span)?
      checkCapabilitySync;

  final bool trackFrameLocals;

  final ImportHook? onImport;

  final QudsProfiler? profiler;

  final int? maxSteps;

  final Duration? timeout;

  final int maxCallDepth;

  final int? maxCollectionLength;

  final int? maxStringLength;

  final int? maxHeapBytes;

  final int? maxLoopIterations;

  final int yieldEveryNSteps;

  final bool allowMutation;

  final bool allowAsync;

  final bool allowClasses;

  final bool allowExceptions;

  final bool allowImports;

  final bool enableTier1Loops;

  final Map<String, Object?> interactiveInputs;

  int _steps = 0;

  int _allocatedBytes = 0;

  int _nextCheckStep = 0;

  int _lastYieldUs = 0;

  int _callDepth = 0;

  bool _stopped = false;

  Stopwatch? _stopwatch;

  final Map<String, QudsUnitType> _units = {};

  final Map<(String, String, String), String> _compoundUnitRules = {};

  String? _expectedUnitName;

  SourceSpan _activeNativeSpan = const SourceSpan(1, 1, 1);

  late final void Function(Object output) _emitOutputBound =
      (out) => onOutput(out, _activeNativeSpan);

  late final void Function(String line) _emitPrintBound =
      (line) => onPrint(line, _activeNativeSpan);

  late final Future<Object?> Function(
    Object? callee,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  ) _invokeCallableBound = invokeCallable;

  late final QudsCallContext _pureCallContext = QudsCallContext(
    span: const SourceSpan(1, 1, 1),
    functionName: '',
    emitOutput: _emitOutputBound,
    emitPrint: _emitPrintBound,
    invokeCallable: _invokeCallableBound,
    interactiveInputs: interactiveInputs,
  );

  final List<QudsStackFrame> _callStack = [];

  final List<Object?> _thrownStack = [];

  final Map<String, Map<String, QudsUserFunction>> _extensions = {};

  final Map<String, Map<String, (PropertyDeclaration, QudsEnvironment)>>
      _extensionProperties = {};

  final Map<String, Map<String, List<(String, QudsUserFunction)>>>
      _extensionOperators = {};

  final List<QudsUserFunction> _customConversions = [];

  final Set<int> _executedOnceSites = {};

  final List<List<Object?>> _yieldStack = [];

  final List<(Completer<Object?>, Completer<void>)> _cmYieldStack = [];

  final List<_QudsComputedEntry> _computedCells = [];

  final List<_QudsWatchEntry> _watchers = [];

  int _batchDepth = 0;

  bool _watchersDirty = false;

  final Set<QudsInstance> _initializingInstances = {};

  final Set<String> _declaredAnnotations = {};

  final Set<QudsClass> _activeClassFactories = {};

  List<QudsStackFrame> get stackFrames;

  void stop();

  void registerExtension(ExtensionDeclaration ext, QudsEnvironment env);

  Future<Object?> executeBlock(
    List<Statement> statements,
    QudsEnvironment env, {
    bool returnLastExpression = false,
    bool hoistDeclarations = false,
  });

  bool _tickNeedsYield(SourceSpan span);

  Future<void>? _tick(SourceSpan span);

  void _checkCollectionSize(int size, SourceSpan span, {int? deltaBytes});

  void _checkStringLength(int length, SourceSpan span);

  bool _isCompileTimeAnnotation(Metadata note);

  bool _hasRuntimeDecorators(List<Metadata> notes);

  bool _isDecoratorCallable(Object? value);

  Future<List<(Object?, SourceSpan)>> _resolveRuntimeDecorators(
    List<Metadata> notes,
    QudsEnvironment env,
  );

  Future<Object?> _applyCallableDecorators(
    List<(Object?, SourceSpan)> wrappers,
    Object target,
  );

  int _positionalParamCapacity(QudsCallable fn);

  void _hoistFunctions(List<Statement> statements, QudsEnvironment env);

  void _registerFunctionDeclaration(
    FunctionDeclaration decl,
    QudsEnvironment env, {
    bool allowReplace = false,
  });

  Future<Object?> _execStatement(
    Statement stmt,
    QudsEnvironment env, {
    bool alreadyHoisted = false,
    String? activeLabel,
  });

  Future<void> _notifyStateChanged();

  Future<void> _flushReactive();

  Future<Object?> _evalDotShorthand(
    DotShorthand shorthand,
    String? declaredType,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<void> _execBinding(Binding stmt, QudsEnvironment env);

  void _registerUnit(UnitDeclaration stmt, QudsEnvironment env);
  void _registerBijection(BijectionDeclaration stmt, QudsEnvironment env);
  void _registerFlags(FlagsDeclaration stmt, QudsEnvironment env);
  void _registerLiteralUnion(LiteralUnionDeclaration stmt, QudsEnvironment env);

  Future<Object?> _execWhile(
    WhileStatement stmt,
    QudsEnvironment env, {
    String? label,
  });

  Future<Object?> _execFor(
    ForStatement stmt,
    QudsEnvironment env, {
    String? label,
  });

  Future<Object?> _execCFor(
    CForStatement stmt,
    QudsEnvironment env, {
    String? label,
  });

  Future<Object?> _execRepeat(
    RepeatStatement stmt,
    QudsEnvironment env, {
    String? label,
  });

  Future<void> _execIndexAssignment(
    IndexExpression target,
    String operator,
    Expression valueExpr,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<void> _execMemberAssignment(
    Expression objectExpr,
    String name,
    String operator,
    Expression valueExpr,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<void> _assignInstanceField(
    QudsInstance receiver,
    String name,
    Object? newValue,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<void> _execClassDeclaration(
      ClassDeclaration decl, QudsEnvironment env);

  Future<Object?> _evalExpr(Expression expr, QudsEnvironment env);

  int _operatorArgSpecificity(Object? arg, String rawType);

  bool _matchesExtensionTarget(Object? value, String targetType);

  (QudsUserFunction, bool)? _resolveOperatorOverload(
    Object? receiver,
    String op,
    List<Object?> args,
  );

  FutureOr<Object?> _applyUnaryOp(String op, Object? v, SourceSpan span);

  bool get hasPrimitiveExtensionOperators;

  FutureOr<String> formatValueForOutput(Object? value, SourceSpan span);

  Future<Object?> _applyBinaryOp(
    Object? left,
    String op,
    Object? right,
    SourceSpan span,
  );

  int _compare(Object? a, Object? b, SourceSpan span);

  Future<Object?> _evalCall(
    Expression calleeExpr,
    List<Argument> arguments,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<(List<Object?>, Map<String, Object?>)> _evalArguments(
    List<Argument> arguments,
    QudsEnvironment env,
  );

  Future<Object?> invokeCallable(
    Object? callee,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  );

  QudsUserFunction _selectOverload(
    QudsOverloadSet set,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  );

  Future<Object?> _invokeUserFunction(
    QudsUserFunction fn,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  );

  Future<void> _bindParameters(
    List<Parameter> params,
    List<Object?> positional,
    Map<String, Object?> named,
    QudsEnvironment callEnv,
    SourceSpan span,
  );

  QudsClass? _enclosingStaticClass(QudsEnvironment env);

  bool _hasInstanceMember(QudsInstance inst, String name);

  bool _hasStaticMember(QudsClass cls, String name);

  Future<QudsInstance> _instantiateClass(
    QudsClass klass,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span, {
    ConstructorDeclaration? ctor,
  });

  bool _hasClassInvariants(QudsClass klass);

  Future<void> _checkClassInvariants(QudsInstance instance, SourceSpan span);

  List<FieldDeclaration> _collectAllInstanceFields(QudsClass klass);

  FieldDeclaration? _findFieldDecl(QudsClass klass, String name);

  void _exposeInstanceFields(
    QudsInstance instance,
    QudsEnvironment env, {
    bool allowImmutableWrite = false,
  });

  Future<void> _exposeInstanceFieldsAsync(
    QudsInstance instance,
    QudsEnvironment env,
    SourceSpan span, {
    bool allowImmutableWrite = false,
  });

  void _syncInstanceFieldsBack(QudsInstance instance, QudsEnvironment env);

  Future<void> _syncInstanceFieldsBackAsync(
    QudsInstance instance,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<Object?> _evalIndexRead(
    Object? container,
    Object? index,
    SourceSpan span,
  );

  Future<Object?> _evalMemberRead(
    Object? receiver,
    String name,
    bool nullAware,
    SourceSpan span,
  );

  Future<Object?> _invokeExtension(
    QudsUserFunction fn,
    Object? receiver,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span,
  );

  List<String> _extensionKeysFor(Object receiver);

  QudsUserFunction? _lookupExtension(Object receiver, String name);

  (PropertyDeclaration, QudsEnvironment)? _lookupExtensionProperty(
      Object receiver, String name);

  Object? _lookupBuiltinMember(Object receiver, String name, SourceSpan span);

  Future<List<Object?>> _mergeSort(
      List<Object?> list, Object? cmp, SourceSpan span);

  void _requireMutation(String operation, SourceSpan span);

  Future<bool> _matchPattern(
    Pattern pattern,
    Object? value,
    QudsEnvironment env,
    SourceSpan span, {
    bool mutableBindings = false,
    bool assignExisting = false,
  });

  FutureOr<Object?> _applyConversion(
      Object? value, String targetType, bool safe, SourceSpan span,
      {QudsEnvironment? env});

  bool _matchesType(Object? value, String type, {QudsEnvironment? env});

  Future<void> _tryCloseResource(Object? resource, SourceSpan span);

  bool _expectBool(Object? v, SourceSpan span);

  int _expectInt(Object? v, SourceSpan span);

  String _baseTypeName(String type);

  FutureOr<Object?> _execBlockFast(
    List<Statement> statements,
    QudsEnvironment env, {
    bool returnLastExpression = false,
    bool hoistDeclarations = false,
  });

  Future<Object?> _execBlockAsyncAfterStmt(
    Future<Object?> pending,
    Statement stmt,
    List<Statement> statements,
    int index,
    QudsEnvironment env, {
    required bool returnLastExpression,
    required bool hoistDeclarations,
    required Object? lastValue,
  });

  Future<Object?> _execBlockAsyncTail(
    List<Statement> statements,
    int startIndex,
    QudsEnvironment env, {
    required bool returnLastExpression,
    required bool hoistDeclarations,
    required Object? lastValue,
    required bool yieldFirst,
  });

  FutureOr<Object?> _execStatementFast(
    Statement stmt,
    QudsEnvironment env, {
    bool alreadyHoisted = false,
  });

  Object? _coerceForList(List container, Object? value);

  void _assignIndexSync(
      Object? container, Object? idx, Object? rhs, SourceSpan span);

  Future<Object?> _execWhileAsyncAfterCond(
    WhileStatement stmt,
    QudsEnvironment env,
    int index,
    Future<Object?> condFuture,
  );

  Future<Object?> _execWhileAsyncAfterBody(
    WhileStatement stmt,
    QudsEnvironment env,
    int index,
    Future<Object?> bodyFuture,
  );

  Future<Object?> _execWhileAsyncTail(
    WhileStatement stmt,
    QudsEnvironment env,
    int startIndex, {
    required bool yieldFirst,
  });

  List<Object?> _materializeForIterable(
      Object? iterableVal, Object? stepVal, ForStatement stmt);

  QudsEnvironment _buildForIterEnv(
    ForStatement stmt,
    QudsEnvironment env,
    List<Object?> material,
    int i,
  );

  Future<Object?> _execForAsyncAfterBody(
    ForStatement stmt,
    QudsEnvironment env,
    List<Object?> material,
    int index,
    Future<Object?> bodyFuture,
  );

  Future<Object?> _execForAsyncTail(
    ForStatement stmt,
    QudsEnvironment env,
    List<Object?> material,
    int startIndex, {
    required bool yieldFirst,
  });

  FutureOr<Object?> _evalExprFast(Expression expr, QudsEnvironment env);

  Future<List<Object?>> _evalListTailAsync(
    List<Object?> out,
    List<Expression> elements,
    int startIndex,
    QudsEnvironment env,
    SourceSpan span,
  );

  Future<Map<Object?, Object?>> _evalMapTailAsync(
    Map<Object?, Object?> out,
    List<Expression> keys,
    List<Expression> values,
    int startIndex,
    Object? pendingKey,
    Future<Object?>? pendingVal,
    QudsEnvironment env,
    SourceSpan span,
  );

  Object? _applyTypeTestSync(
      Object? v, String operator, String type, SourceSpan span,
      {QudsEnvironment? env});

  FutureOr<Object?> _evalArgsThen(
    List<Argument> arguments,
    QudsEnvironment env,
    FutureOr<Object?> Function(List<Object?> pos, Map<String, Object?> named)
        action,
  );

  FutureOr<Object?> _invokeUserFunctionFast(
    QudsUserFunction fn,
    List<Object?> positional,
    Map<String, Object?> named,
    SourceSpan span, {
    QudsInstance? receiverOverride,
  });

  Future<Object?> _finishUserFnAsync(
    Future<Object?> pending,
    QudsUserFunction fn,
    QudsEnvironment callEnv, {
    QudsInstance? receiver,
    bool returnsDirectValue = false,
  });

  void vmRecordAllocation(int bytes, SourceSpan span);
}
