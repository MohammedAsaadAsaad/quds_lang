/// Stateful scientific session (`QudsSession`) integrating execution policies,
/// capability-gated host modules, native AST debugging, `quds:viz` interactive
/// geometry/plotting, and persistent MATLAB-like workspace state.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../ast.dart';
import '../lexer.dart';
import '../parser.dart';
import 'assets_module.dart';
import 'audio_module.dart';
import 'bytecode_vm.dart';
import 'capability_audit.dart';
import 'universal_vm.dart';
import 'dart_stdlib_bridge.dart';
import 'data_module.dart';
import 'debugger.dart';
import 'decorators_module.dart';
import 'deterministic_replay.dart';
import 'engine3d_module.dart';
import 'environment.dart';
import 'evaluator.dart';
import 'exceptions.dart';
import 'ffi_module.dart';
import 'game_module.dart';
import 'host_bridge.dart';
import 'mcp_runtime.dart';
import 'module_loader.dart';
import 'lan_module.dart';
import 'outputs.dart';
import 'pen_module.dart';
import 'physics_module.dart';
import 'policy.dart';
import 'profiler.dart';
import 'qbc_format.dart';
import 'shader_module.dart';
import 'signals_module.dart';
import 'storage_module.dart';
import 'streams_module.dart';
import 'table_module.dart';
import 'typed_buffers.dart';
import 'ui_module.dart';
import 'values.dart';
import 'viz_module.dart';
import 'workdir_module.dart';
import 'workers_module.dart';
import 'workspace.dart';

/// Result returned by executing a Quds script or notebook cell in [QudsSession].
class QudsRunResult {
  const QudsRunResult({
    required this.succeeded,
    this.value,
    this.printedLines = const [],
    this.outputs = const [],
    this.stepsExecuted = 0,
    this.elapsed = Duration.zero,
    this.error,
    this.usedBytecodeVm = false,
  });

  /// Whether execution completed without uncaught parse, runtime, or policy error.
  final bool succeeded;

  /// Value of the last expression statement (if any).
  final Object? value;

  /// All lines emitted via `print(...)` during this run.
  final List<String> printedLines;

  /// Structured rich outputs emitted during this run (plots, geometry, tables, etc.).
  final List<Object> outputs;

  /// Total AST or bytecode steps executed during this run.
  final int stepsExecuted;

  /// Wall-clock duration of this run.
  final Duration elapsed;

  /// The caught error when [succeeded] is false (`CompilerException`,
  /// `QudsRuntimeException`, or `QudsPolicyViolationException`).
  final Object? error;

  /// Whether this run was accelerated by the stack-based [QudsBytecodeVm].
  final bool usedBytecodeVm;

  /// Joined stdout lines.
  String get stdout => printedLines.join('\n');

  /// Convenience getter for the last emitted [QudsGeometrySceneOutput], if any.
  QudsGeometrySceneOutput? get lastGeometryScene {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsGeometrySceneOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsPlot2DOutput], if any.
  QudsPlot2DOutput? get lastPlot {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsPlot2DOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsSurface3DOutput], if any.
  QudsSurface3DOutput? get lastSurface3D {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsSurface3DOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsVectorFieldOutput], if any.
  QudsVectorFieldOutput? get lastVectorField {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsVectorFieldOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsGraphOutput], if any.
  QudsGraphOutput? get lastGraph {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsGraphOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsFormOutput], if any.
  QudsFormOutput? get lastForm {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsFormOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsGame3DSceneOutput], if any.
  QudsGame3DSceneOutput? get lastGame3DScene {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsGame3DSceneOutput) return out;
    }
    return null;
  }

  /// Convenience getter for the last emitted [QudsAppOutput] (multi-screen app), if any.
  QudsAppOutput? get lastAppScreen {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsAppOutput) return out;
    }
    return null;
  }

  /// All procedural audio commands emitted by `quds:audio` during this run.
  List<QudsAudioOutput> get audioOutputs => [
        for (final out in outputs)
          if (out is QudsAudioOutput) out,
      ];

  /// Active animation specification attached to any output in this run, if any.
  QudsAnimationSpec? get animationSpec {
    for (var i = outputs.length - 1; i >= 0; i--) {
      final out = outputs[i];
      if (out is QudsGame3DSceneOutput && out.animation != null) {
        return out.animation;
      }
      if (out is QudsGeometrySceneOutput && out.animation != null) {
        return out.animation;
      }
      if (out is QudsPlot2DOutput && out.animation != null) {
        return out.animation;
      }
      if (out is QudsSurface3DOutput && out.animation != null) {
        return out.animation;
      }
      if (out is QudsVectorFieldOutput && out.animation != null) {
        return out.animation;
      }
      if (out is QudsGraphOutput && out.animation != null) {
        return out.animation;
      }
    }
    return null;
  }
}

/// Persistent interactive workspace for interpreting Quds code, similar to
/// a MATLAB / Jupyter scientific session.
class QudsSession {
  QudsSession({
    QudsExecutionPolicy? policy,
    this.debugger,
    this.profiler,
    QudsWorkspace? projectWorkspace,
    this.allowTopLevelRebind = false,
    List<QudsHostModule> hostModules = const [],
    int? maxSteps,
    Duration? timeout,
    int? maxCallDepth,
    int? maxCollectionLength,
    int? maxStringLength,
    int? maxHeapBytes,
    int? maxLoopIterations,
    int? yieldEveryNSteps,
    bool? allowMutation,
    bool? allowAsync,
    bool? allowClasses,
    bool? allowExceptions,
    bool? allowImports,
    Set<String>? allowedLibraries,
    Set<String>? deniedLibraries,
    QudsImportResolver? importResolver,
    Map<String, Map<String, Object?>> virtualModules = const {},
    ImportHook? onImport,
    StatementHook? onBeforeStatement,
    CallHook? onBeforeCall,
    QudsSharedCompileCache? sharedCompileCache,
    int? deterministicSeed,
    QudsDeterministicController? deterministic,
  })  : _onImport = onImport,
        _onBeforeStatement = onBeforeStatement,
        _onBeforeCall = onBeforeCall,
        _sharedCompileCache = sharedCompileCache,
        _deterministic = deterministic ??
            (deterministicSeed != null
                ? QudsDeterministicController(seed: deterministicSeed)
                : null),
        policy = (policy ?? const QudsExecutionPolicy()).copyWith(
          maxSteps: maxSteps,
          timeout: timeout,
          maxCallDepth: maxCallDepth,
          maxCollectionLength: maxCollectionLength,
          maxStringLength: maxStringLength,
          maxHeapBytes: maxHeapBytes,
          maxLoopIterations: maxLoopIterations,
          yieldEveryNSteps: yieldEveryNSteps,
          allowMutation: allowMutation,
          allowAsync: allowAsync,
          allowClasses: allowClasses,
          allowExceptions: allowExceptions,
          allowImports: allowImports,
          allowedLibraries: allowedLibraries,
          deniedLibraries: deniedLibraries,
          importResolver: importResolver,
        ) {
    _globalEnv = QudsEnvironment(
      isGlobal: true,
      allowTopLevelRebind: allowTopLevelRebind,
    );
    _installCoreBuiltins(_globalEnv);
    _initModuleLoader(virtualModules: virtualModules);
    if (projectWorkspace != null) {
      attachWorkspace(projectWorkspace);
    }
    for (final mod in hostModules) {
      registerHostModule(mod);
    }
  }

  /// Active execution policy governing resource budgets, libraries, and capabilities.
  final QudsExecutionPolicy policy;

  /// Optional native AST debugger attached to this session.
  final QudsDebugController? debugger;

  /// Optional execution profiler & recursive call-tree tracer.
  final QudsProfiler? profiler;

  /// Whether top-level immutable bindings may be rebound across separate runs.
  final bool allowTopLevelRebind;

  final ImportHook? _onImport;
  final StatementHook? _onBeforeStatement;
  final CallHook? _onBeforeCall;
  final QudsSharedCompileCache? _sharedCompileCache;

  late QudsEnvironment _globalEnv;
  late QudsModuleLoader _moduleLoader;
  QudsWorkspace? _projectWorkspace;
  final StreamController<QudsRuntimeEvent> _events =
      StreamController<QudsRuntimeEvent>.broadcast();
  final Set<String> _builtinNames = {};
  final Map<String, QudsHostModule> _hostModules = {};
  final Map<String, Object?> _interactiveInputs = {};
  final Map<String, Object?> _simulationState = {};
  String? _lastInteractiveSource;
  String _lastInteractiveFile = '<session>';
  String? _cachedProgramSource;
  String? _cachedProgramFile;
  Program? _cachedProgram;
  QudsUniversalChunk? _cachedUniversalChunk;
  final Map<String, (Program, QudsUniversalChunk?)> _snippetCache = {};
  QudsBytecodeProgram? _cachedTier1Program;
  bool _cachedTier1Attempted = false;
  QudsEvaluator? _activeEvaluator;
  int _totalAllocatedBytes = 0;

  /// Approximate cumulative heap bytes allocated across runs in this session.
  int get allocatedBytes =>
      _totalAllocatedBytes + (_activeEvaluator?.allocatedBytes ?? 0);

  QudsDeterministicController? _deterministic;

  /// Deterministic PRNG, virtual clock, and `.qreplay` controller when enabled.
  QudsDeterministicController? get deterministic => _deterministic;

  final QudsWorkerPool _workerPool = QudsWorkerPool();

  /// Active multi-core worker isolate pool for `quds:workers`.
  QudsWorkerPool get workerPool => _workerPool;

  QudsLanBackend? _lanBackend;

  /// Live capability audit trail & timed/one-time lease manager (if attached to policy).
  QudsCapabilityAuditLog? get auditLog => policy.auditLog;

  /// Sandboxed AI / MCP tool registry (`@tool` functions & `quds:mcp`).
  late final QudsMcpToolRegistry mcpRegistry =
      QudsMcpToolRegistry(getPolicy: () => policy);

  /// Scans [source] for `@tool`-annotated functions defined in this session and
  /// registers them in [mcpRegistry] with auto-generated JSON schemas.
  List<QudsMcpToolDescriptor> registerAnnotatedMcpTools(
    String source, {
    String file = '<mcp>',
  }) =>
      mcpRegistry.registerAnnotatedFromSource(
        source,
        (name) => _globalEnv.localSlots[name]?.value,
        file: file,
      );

  /// Enables (or resets) Deterministic Replay Mode with [seed].
  QudsDeterministicController enableDeterministicReplay({
    int seed = 1337,
    int initialClockMicros = 1700000000000000,
  }) {
    _deterministic = QudsDeterministicController(
      seed: seed,
      initialClockMicros: initialClockMicros,
    );
    return _deterministic!;
  }

  final List<(ExtensionDeclaration, QudsEnvironment)> _sessionExtensions = [];
  List<String>? _activePrinted;
  List<Object>? _activeOutputs;

  /// Attached multi-file [QudsWorkspace] project, if any.
  QudsWorkspace? get projectWorkspace => _projectWorkspace;

  /// Compilation and bytecode/runtime cache telemetry for attached workspace modules.
  QudsCompilationStats get compilationStats => _moduleLoader.stats;

  /// Returns true if [path] currently has an up-to-date compiled bytecode
  /// artifact cached for its latest workspace content.
  bool hasCompiledWorkspaceFile(String path) =>
      _moduleLoader.hasCompiledArtifact(path);

  /// Detailed metadata and disassembly snapshots for every compiled `.quds`
  /// file currently in the workspace bytecode cache.
  List<QudsCompiledArtifactInfo> get compiledWorkspaceArtifacts =>
      _moduleLoader.compiledWorkspaceArtifacts;

  /// Inspects the compiled bytecode artifact for workspace file [path], or
  /// returns `null` if [path] has not been compiled yet.
  QudsCompiledArtifactInfo? inspectCompiledWorkspaceFile(String path) =>
      _moduleLoader.inspectCompiledArtifact(path);

  /// Eagerly compiles all (or the specified) `.quds` files in the attached
  /// [QudsWorkspace] into the content-hashed bytecode cache, skipping files
  /// whose compiled artifacts are already up to date.
  List<String> precompileWorkspace({Iterable<String>? paths}) {
    final ws = _projectWorkspace;
    if (ws == null) {
      throw StateError(
        'No QudsWorkspace is attached to this session. Call attachWorkspace() first.',
      );
    }
    final targetPaths =
        paths ?? ws.files.keys.where((p) => p.endsWith('.quds'));
    return _moduleLoader.precompileWorkspaceFiles(targetPaths);
  }

  /// Attaches (or detaches when `null`) a multi-file [QudsWorkspace] to this
  /// session with automatic surgical bytecode & transitive module invalidation
  /// on single-file edits or CodePush-style bundle updates.
  void attachWorkspace(QudsWorkspace? workspace) {
    _projectWorkspace?.removeBatchChangeListener(_onWorkspaceBatchChanged);
    _projectWorkspace = workspace;
    _moduleLoader.workspace = workspace;
    _moduleLoader.clearWorkspaceCache(clearCompiledBytecode: true);
    _cachedProgram = null;
    _cachedProgramSource = null;
    _cachedUniversalChunk = null;
    _cachedTier1Program = null;
    _cachedTier1Attempted = false;
    workspace?.addBatchChangeListener(_onWorkspaceBatchChanged);
  }

  void _onWorkspaceBatchChanged(QudsWorkspaceBatchChange change) {
    _moduleLoader.applyWorkspaceBatchChange(change);
    if (_cachedProgramFile != null &&
        (change.changedFiles.contains(_cachedProgramFile) ||
            change.deletedFiles.contains(_cachedProgramFile))) {
      _cachedProgram = null;
      _cachedProgramSource = null;
      _cachedUniversalChunk = null;
      _cachedTier1Program = null;
      _cachedTier1Attempted = false;
    }
  }

  /// Applies a CodePush-style atomic [patch] to the attached [QudsWorkspace],
  /// surgically invalidating changed nested files and their transitive
  /// dependents, optionally pre-compiling changed `.quds` modules to bytecode
  /// and re-running the project entry point.
  Future<QudsCodePushResult> applyWorkspacePatch(
    QudsWorkspacePatch patch, {
    bool validateSyntax = true,
    bool atomicRollback = true,
    bool precompileAffected = true,
    bool resetGlobalScope = true,
    bool reRunEntryPoint = false,
  }) async {
    final ws = _projectWorkspace;
    if (ws == null) {
      throw StateError(
        'No QudsWorkspace is attached to this session. Call attachWorkspace() first.',
      );
    }
    final result = ws.applyPatch(
      patch,
      validateSyntax: validateSyntax,
      atomicRollback: atomicRollback,
    );
    if (!result.applied) return result;

    var finalResult = result;
    if (precompileAffected && result.changedFiles.isNotEmpty) {
      final recompiled =
          _moduleLoader.precompileWorkspaceFiles(result.changedFiles);
      finalResult = result.copyWith(recompiledFiles: recompiled);
    }
    if (resetGlobalScope &&
        (result.changedFiles.isNotEmpty || result.deletedFiles.isNotEmpty)) {
      _resetUserGlobals(allowTopLevelRebind: true);
    }
    if (reRunEntryPoint) {
      await runProject(resetGlobalScope: true);
    }
    return finalResult;
  }

  /// Rolls back the attached [QudsWorkspace] to a previously captured
  /// [snapshot], surgically refreshing compiled bytecode and runtime module
  /// caches for all reverted nested files.
  Future<QudsCodePushResult> restoreWorkspaceSnapshot(
    QudsWorkspaceSnapshot snapshot, {
    bool precompileAffected = true,
    bool resetGlobalScope = true,
    bool reRunEntryPoint = false,
  }) async {
    final ws = _projectWorkspace;
    if (ws == null) {
      throw StateError(
        'No QudsWorkspace is attached to this session. Call attachWorkspace() first.',
      );
    }
    final result = ws.restoreSnapshot(snapshot);
    var finalResult = result;
    if (precompileAffected && result.changedFiles.isNotEmpty) {
      final recompiled =
          _moduleLoader.precompileWorkspaceFiles(result.changedFiles);
      finalResult = result.copyWith(recompiledFiles: recompiled);
    }
    if (resetGlobalScope &&
        (result.changedFiles.isNotEmpty || result.deletedFiles.isNotEmpty)) {
      _resetUserGlobals(allowTopLevelRebind: true);
    }
    if (reRunEntryPoint) {
      await runProject(resetGlobalScope: true);
    }
    return finalResult;
  }

  /// Live broadcast stream of print lines, rich outputs, debug pauses, errors, and progress.
  Stream<QudsRuntimeEvent> get events => _events.stream;

  /// Underlying global environment (also read by the embedded editor engine).
  QudsEnvironment get globalEnvironment => _globalEnv;

  /// All registered host modules (including built-in `quds:viz`).
  List<QudsHostModule> get hostModules {
    _ensureAllBuiltInHostModulesMaterialized();
    return List.unmodifiable(_hostModules.values);
  }

  /// Current values of interactive controls (draggable points, sliders, toggles).
  Map<String, Object?> get interactiveInputs =>
      Map.unmodifiable(_interactiveInputs);

  /// Snapshot of user-defined variables in the current workspace (excluding builtins).
  Map<String, QudsWorkspaceEntry> get workspace {
    final result = <String, QudsWorkspaceEntry>{};
    for (final entry in _globalEnv.localSlots.entries) {
      if (_builtinNames.contains(entry.key) ||
          entry.key.startsWith('__quds_')) {
        continue;
      }
      final val = entry.value.value;
      result[entry.key] = QudsWorkspaceEntry(
        name: entry.key,
        value: val,
        typeName: qudsTypeName(val),
        mutable: entry.value.mutable,
        summary: qudsSummarizeValue(val),
      );
    }
    return Map.unmodifiable(result);
  }

  /// Injects or updates a variable in the workspace from the host app.
  void setVariable(String name, Object? value, {bool mutable = true}) {
    _globalEnv.define(name, value, mutable: mutable);
  }

  /// Reads a variable from the workspace (returns null if absent).
  Object? getVariable(String name) => _globalEnv.resolveSlot(name)?.value;

  /// Registers a host function callable directly by name from Quds code.
  void registerFunction(
    String name,
    QudsHostCallback callback, {
    String? requiredCapability,
    String? signature,
    String? documentation,
  }) {
    _globalEnv.define(
      name,
      QudsNativeFunction(
        name,
        callback,
        requiredCapability: requiredCapability,
        signature: signature,
        documentation: documentation,
      ),
    );
    _builtinNames.add(name);
  }

  final Set<String> _customHostModuleUris = {};

  /// Registers a structured [QudsHostModule] importable via `use <mod.uri>`.
  void registerHostModule(QudsHostModule module) {
    _customHostModuleUris.add(module.uri);
    _hostModules[module.uri] = module;
    _moduleLoader.registerVirtualModule(module.uri, module.exports);
  }

  /// Registers raw virtual module symbols importable via `use <uri>`.
  void registerVirtualModule(String uri, Map<String, Object?> symbols) {
    _moduleLoader.registerVirtualModule(uri, symbols);
  }

  /// Clears all user-defined variables and functions, restoring core builtins
  /// and registered host modules.
  void clear() {
    _globalEnv.clearAll();
    _builtinNames.clear();
    _interactiveInputs.clear();
    _simulationState.clear();
    _lastInteractiveSource = null;
    _moduleLoader.clearSessionCache();
    _installCoreBuiltins(_globalEnv);
    _installBuiltInVizModule();
    for (final mod in _hostModules.values) {
      _moduleLoader.registerVirtualModule(mod.uri, mod.exports);
    }
  }

  /// Requests immediate cooperative stop of any currently running execution.
  void stop() {
    debugger?.stop();
    _activeEvaluator?.stop();
  }

  /// Releases the event stream controller and detaches any workspace listener.
  Future<void> dispose() async {
    stop();
    _workerPool.cancelAll();
    final lan = _lanBackend;
    _lanBackend = null;
    if (lan != null) {
      await lan.stop();
    }
    _projectWorkspace?.removeBatchChangeListener(_onWorkspaceBatchChanged);
    await _events.close();
  }

  void _initModuleLoader({
    Map<String, Map<String, Object?>> virtualModules = const {},
  }) {
    _moduleLoader = QudsModuleLoader(
      createBaseEnvironment: () {
        final env = QudsEnvironment(isGlobal: true);
        _installCoreBuiltins(env, recordAsBuiltins: false);
        return env;
      },
      createModuleEvaluator: (modEnv, impHook, {required bool isSdk}) {
        final debugActive =
            !isSdk && debugger != null && debugger!.hasActiveHooks;
        final profilerActive = !isSdk && profiler != null && profiler!.enabled;
        late QudsEvaluator modEval;
        modEval = QudsEvaluator(
          globalEnv: modEnv,
          onPrint: (text, span) {
            if (!isSdk) _activePrinted?.add(text);
            _events.add(QudsPrintEvent(text, span: span));
          },
          onOutput: (out, span) {
            if (!isSdk) {
              if (policy.maxOutputCount != null &&
                  _activeOutputs != null &&
                  _activeOutputs!.length >= policy.maxOutputCount!) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.outputLimit,
                  'Exceeded maximum output limit (${policy.maxOutputCount}).',
                  span,
                );
              }
              _activeOutputs?.add(out);
            }
            _events.add(QudsOutputEvent(out, span: span));
          },
          onBeforeStatement: (!isSdk && (debugActive || profilerActive))
              ? (stmt, env) async {
                  if (profilerActive) {
                    profiler!.recordStatement(stmt.span);
                  }
                  if (debugActive) {
                    await debugger!.beforeStatement(
                      statement: stmt,
                      env: env,
                      globalEnv: modEnv,
                      evaluator: modEval,
                      emitPrint: (text, span) {
                        _activePrinted?.add(text);
                        _events.add(QudsPrintEvent(text, span: span));
                      },
                      emitEvent: _events.add,
                    );
                  }
                }
              : null,
          onImport: impHook,
          maxSteps: isSdk ? null : policy.maxSteps,
          timeout: isSdk ? null : policy.timeout,
          maxCallDepth: policy.maxCallDepth,
          maxCollectionLength: policy.maxCollectionLength,
          maxStringLength: policy.maxStringLength,
          maxHeapBytes: isSdk ? null : policy.maxHeapBytes,
          maxLoopIterations: isSdk ? null : policy.maxLoopIterations,
          yieldEveryNSteps: policy.yieldEveryNSteps,
          allowMutation: isSdk ? true : policy.allowMutation,
          allowAsync: policy.allowAsync,
          allowClasses: isSdk ? true : policy.allowClasses,
          allowExceptions: isSdk ? true : policy.allowExceptions,
          allowImports: true,
          interactiveInputs: Map<String, Object?>.from(_interactiveInputs),
          profiler: profilerActive ? profiler : null,
        );
        return modEval;
      },
      virtualModules: virtualModules,
      allowedLibraries: policy.allowedLibraries,
      deniedLibraries: policy.allowFfi
          ? policy.deniedLibraries
          : {...policy.deniedLibraries, 'quds:ffi'},
      importResolver: policy.importResolver,
      workspace: _projectWorkspace,
      sharedCompileCache: _sharedCompileCache,
    );
    _installBuiltInVizModule();
  }

  final Map<String, QudsHostModule Function()> _lazyBuiltInFactories = {};

  void _ensureAllBuiltInHostModulesMaterialized() {
    for (final entry in _lazyBuiltInFactories.entries) {
      _hostModules.putIfAbsent(entry.key, entry.value);
    }
  }

  void _installBuiltInVizModule() {
    final sharedInteractive = <String, QudsInteractiveInput>{};
    _lazyBuiltInFactories.clear();
    _lazyBuiltInFactories['quds:viz'] = () => buildQudsVizModule(
          maxPrimitives: policy.maxPrimitives,
          maxOutputs: policy.maxOutputCount,
          persistentState: _simulationState,
          sharedInteractiveRegistry: sharedInteractive,
          getWorkspace: () => _projectWorkspace,
        );
    _lazyBuiltInFactories['quds:pen'] = () => buildQudsPenModule(
          maxPrimitives: policy.maxPrimitives,
          maxOutputs: policy.maxOutputCount,
          sharedInteractiveRegistry: sharedInteractive,
        );
    _lazyBuiltInFactories['quds:physics'] = () => buildQudsPhysicsModule(
          persistentState: _simulationState,
        );
    _lazyBuiltInFactories['quds:engine3d'] = () => buildQudsEngine3DModule(
          maxOutputs: policy.maxOutputCount,
          persistentState: _simulationState,
          sharedInteractiveRegistry: sharedInteractive,
          getWorkspace: () => _projectWorkspace,
        );
    _lazyBuiltInFactories['quds:game'] = () => buildQudsGameModule(
          maxPrimitives: policy.maxPrimitives,
          maxOutputs: policy.maxOutputCount,
          persistentState: _simulationState,
          sharedInteractiveRegistry: sharedInteractive,
          getWorkspace: () => _projectWorkspace,
          allowMutation: () => policy.allowMutation,
        );
    _lazyBuiltInFactories['quds:data'] = buildQudsDataModule;
    _lazyBuiltInFactories['quds:decorators'] = buildQudsDecoratorsModule;
    _lazyBuiltInFactories['quds:assets'] = () => buildQudsAssetsModule(
          getWorkspace: () => _projectWorkspace,
          allowMutation: () => policy.allowMutation,
        );
    _lazyBuiltInFactories['quds:audio'] = () => buildQudsAudioModule(
          maxOutputs: policy.maxOutputCount,
        );
    _lazyBuiltInFactories['quds:ui'] = () => buildQudsUiModule(
          getWorkspace: () => _projectWorkspace,
        );
    _lazyBuiltInFactories['quds:storage'] = buildQudsStorageModule;
    _lazyBuiltInFactories['quds:workdir'] = buildQudsWorkDirModule;
    _lazyBuiltInFactories['quds:lan'] = () => buildQudsLanModule(
          backend: _lanBackend ??= createDefaultLanBackend(),
        );
    _lazyBuiltInFactories['quds:replay'] = () => buildQudsReplayModule(
          () => _deterministic ??= QudsDeterministicController(seed: 1337),
        );
    _lazyBuiltInFactories['quds:signals'] = buildQudsSignalsModule;
    _lazyBuiltInFactories['quds:workers'] =
        () => buildQudsWorkersModule(_workerPool);
    _lazyBuiltInFactories['quds:streams'] = buildQudsStreamsModule;
    _lazyBuiltInFactories['quds:table'] = buildQudsTableModule;
    _lazyBuiltInFactories['quds:shader'] = buildQudsShaderModule;
    _lazyBuiltInFactories['quds:audit'] = () => buildQudsAuditModule(
          () => policy.auditLog ?? QudsCapabilityAuditLog(),
        );
    _lazyBuiltInFactories['quds:mcp'] = () => buildQudsMcpModule(mcpRegistry);
    _lazyBuiltInFactories['quds:ffi'] = () => buildQudsFfiModule(() => policy);

    for (final entry in _lazyBuiltInFactories.entries) {
      final uri = entry.key;
      if (_customHostModuleUris.contains(uri)) continue;
      final factory = entry.value;
      _hostModules.remove(uri);
      _moduleLoader.registerLazyVirtualModule(uri, () {
        final mod = factory();
        _hostModules[uri] = mod;
        return mod.exports;
      });
    }
  }

  Future<void> _handleImport(
      ImportDeclaration decl, QudsEnvironment env) async {
    if (_onImport != null) {
      await _onImport(decl, env);
      return;
    }
    await _moduleLoader.resolveImport(
      decl,
      env,
      fromFile: decl.span.file,
      onExtension: (ext, extEnv) {
        if (!_sessionExtensions.any((e) => identical(e.$1, ext))) {
          _sessionExtensions.add((ext, extEnv));
        }
        _activeEvaluator?.registerExtension(ext, extEnv);
      },
    );
  }

  /// Executes a specific file inside the attached [projectWorkspace] (resolving
  /// all relative, parent `^.`, barrel `export`, and `package:` imports cleanly).
  Future<QudsRunResult> runFile(
    String filePath, {
    Map<String, Object?>? interactiveInputs,
    bool resetGlobalScope = true,
    bool resetWorkspaceModules = false,
    bool resetVizQuota = true,
    bool preferBytecode = true,
  }) async {
    final ws = _projectWorkspace;
    if (ws == null) {
      throw StateError(
          'No QudsWorkspace is attached to this session. Call attachWorkspace() first.');
    }
    final norm = QudsWorkspace.normalizePath(filePath);
    final source = ws.readFile(norm);
    if (source == null) {
      return QudsRunResult(
        succeeded: false,
        error: QudsRuntimeException(
          'Workspace file `$norm` not found.',
          SourceSpan(1, 1, 1, file: norm),
          code: 'E900',
        ),
      );
    }
    if (resetGlobalScope) {
      _resetUserGlobals(allowTopLevelRebind: true);
    }
    if (resetWorkspaceModules) {
      _moduleLoader.clearWorkspaceCache();
    }
    return _moduleLoader.runWithEntryFile(
      norm,
      () => run(
        source,
        file: norm,
        interactiveInputs: interactiveInputs,
        resetVizQuota: resetVizQuota,
        preferBytecode: preferBytecode,
      ),
    );
  }

  /// Executes the entry-point file (`projectWorkspace.entryPoint`) of the
  /// attached multi-file [QudsWorkspace].
  Future<QudsRunResult> runProject({
    Map<String, Object?>? interactiveInputs,
    bool resetGlobalScope = true,
    bool resetWorkspaceModules = false,
    bool resetVizQuota = true,
    bool preferBytecode = true,
  }) {
    final ws = _projectWorkspace;
    if (ws == null) {
      throw StateError(
          'No QudsWorkspace is attached to this session. Call attachWorkspace() first.');
    }
    return runFile(
      ws.entryPoint,
      interactiveInputs: interactiveInputs,
      resetGlobalScope: resetGlobalScope,
      resetWorkspaceModules: resetWorkspaceModules,
      resetVizQuota: resetVizQuota,
      preferBytecode: preferBytecode,
    );
  }

  void _resetUserGlobals({bool allowTopLevelRebind = false}) {
    _sessionExtensions.clear();
    final prevSlots = Map<String, QudsSlot>.from(_globalEnv.localSlots);
    _globalEnv = QudsEnvironment(
      isGlobal: true,
      allowTopLevelRebind: allowTopLevelRebind,
    );
    for (final entry in prevSlots.entries) {
      if (_builtinNames.contains(entry.key)) {
        _globalEnv.define(
          entry.key,
          entry.value.value,
          mutable: entry.value.mutable,
          isConst: entry.value.isConst,
          declaredType: entry.value.declaredType,
        );
      }
    }
  }

  /// Verifies and executes a binary `.qbc` artifact (either a standalone Tier-1
  /// [QudsBytecodeProgram] with zero lex/parse/compile, or a multi-file
  /// [QbcBundle]).
  ///
  /// When [trustedPublicKey] is supplied (or [requireSignature] is `true`),
  /// rejects unsigned, corrupted, or untrusted artifacts with [QbcException].
  Future<QudsRunResult> runQbc(
    Uint8List qbcBytes, {
    Uint8List? trustedPublicKey,
    bool requireSignature = false,
    bool verifyBytecode = true,
    Map<String, Object?>? interactiveInputs,
  }) async {
    final stopwatch = Stopwatch()..start();
    final printed = <String>[];
    try {
      final kind = QbcCodec.peekKind(qbcBytes);
      if (kind == QbcPayloadKind.tier1Program) {
        final decoded = QbcCodec.decodeProgram(
          qbcBytes,
          trustedPublicKey: trustedPublicKey,
          requireSignature: requireSignature,
          verifyBytecode: verifyBytecode,
        );
        final compiled = decoded.program;
        final vmRes = QudsBytecodeVm.run(
          compiled,
          maxSteps: policy.maxSteps,
          maxCallDepth: policy.maxCallDepth,
          maxCollectionLength: policy.maxCollectionLength,
          timeout: policy.timeout,
          onPrint: (line) {
            printed.add(line);
            _events.add(QudsPrintEvent(line));
          },
        );
        for (final entry in vmRes.globals.entries) {
          _globalEnv.define(
            entry.key,
            entry.value,
            mutable: compiled.globalMutable[entry.key] ?? false,
          );
        }
        stopwatch.stop();
        if (!vmRes.succeeded && vmRes.error != null) {
          _events.add(QudsErrorEvent(vmRes.error!));
        }
        return QudsRunResult(
          succeeded: vmRes.succeeded,
          value: vmRes.value,
          printedLines: List.unmodifiable(printed),
          outputs: const [],
          stepsExecuted: vmRes.stepsExecuted,
          elapsed: stopwatch.elapsed,
          error: vmRes.error,
          usedBytecodeVm: true,
        );
      }

      // Multi-file QbcBundle: mount into a QudsWorkspace and run entryPoint.
      final decoded = QbcCodec.decodeBundle(
        qbcBytes,
        trustedPublicKey: trustedPublicKey,
        requireSignature: requireSignature,
        verifyEmbeddedBytecode: verifyBytecode,
      );
      final bundle = decoded.bundle;
      final entrySource = bundle.files[bundle.entryPoint];
      if (entrySource == null) {
        throw QbcException(
          'QBC02',
          'Bundle entry point `${bundle.entryPoint}` not found in bundle files.',
        );
      }
      // Single-file bundle with embedded precompiled Tier-1 bytecode and no
      // exported user functions: run directly on Tier-1 Register VM!
      final precompiledEntry = bundle.compiledPrograms[bundle.entryPoint];
      if (bundle.files.length == 1 &&
          precompiledEntry != null &&
          precompiledEntry.functions.length <= 1) {
        final vmRes = QudsBytecodeVm.run(
          precompiledEntry,
          maxSteps: policy.maxSteps,
          maxCallDepth: policy.maxCallDepth,
          maxCollectionLength: policy.maxCollectionLength,
          timeout: policy.timeout,
          onPrint: (line) {
            printed.add(line);
            _events.add(QudsPrintEvent(line));
          },
        );
        for (final entry in vmRes.globals.entries) {
          _globalEnv.define(
            entry.key,
            entry.value,
            mutable: precompiledEntry.globalMutable[entry.key] ?? false,
          );
        }
        stopwatch.stop();
        if (!vmRes.succeeded && vmRes.error != null) {
          _events.add(QudsErrorEvent(vmRes.error!));
        }
        return QudsRunResult(
          succeeded: vmRes.succeeded,
          value: vmRes.value,
          printedLines: List.unmodifiable(printed),
          outputs: const [],
          stepsExecuted: vmRes.stepsExecuted,
          elapsed: stopwatch.elapsed,
          error: vmRes.error,
          usedBytecodeVm: true,
        );
      }

      final ws = QudsWorkspace(
        name: '${bundle.metadata['name'] ?? 'qbc_bundle'}',
        entryPoint: bundle.entryPoint,
        files: bundle.files,
      );
      attachWorkspace(ws);
      return await run(
        entrySource,
        file: bundle.entryPoint,
        interactiveInputs: interactiveInputs,
      );
    } catch (err) {
      stopwatch.stop();
      _events.add(QudsErrorEvent(err));
      return QudsRunResult(
        succeeded: false,
        printedLines: List.unmodifiable(printed),
        outputs: const [],
        elapsed: stopwatch.elapsed,
        error: err,
      );
    }
  }

  /// Parses and executes Quds [source] inside this session's persistent workspace.
  Future<QudsRunResult> run(
    String source, {
    String file = '<session>',
    Map<String, Object?>? interactiveInputs,
    bool resetVizQuota = true,
    bool preferBytecode = true,
  }) async {
    if (interactiveInputs != null) {
      _interactiveInputs.addAll(interactiveInputs);
    }
    if (resetVizQuota) {
      _installBuiltInVizModule();
    }
    _lastInteractiveSource = source;
    _lastInteractiveFile = file;

    final stopwatch = Stopwatch()..start();
    final printed = <String>[];
    final outputs = <Object>[];

    Program program;
    final snippetKey = '$file\u0000$source';
    if (_cachedProgram != null &&
        _cachedProgramSource == source &&
        _cachedProgramFile == file) {
      program = _cachedProgram!;
    } else if (_snippetCache.containsKey(snippetKey)) {
      final entry = _snippetCache[snippetKey]!;
      program = entry.$1;
      _cachedProgramSource = source;
      _cachedProgramFile = file;
      _cachedProgram = program;
      _cachedUniversalChunk = entry.$2;
      _cachedTier1Program = null;
      _cachedTier1Attempted = true;
    } else {
      final cachedArtifact =
          (_projectWorkspace != null || _sharedCompileCache != null)
              ? _moduleLoader.getCachedWorkspaceArtifact(file, source)
              : null;
      if (cachedArtifact != null) {
        program = cachedArtifact.$1;
        _cachedProgramSource = source;
        _cachedProgramFile = file;
        _cachedProgram = program;
        _cachedUniversalChunk = cachedArtifact.$2;
        _cachedTier1Program = cachedArtifact.$3;
        _cachedTier1Attempted = cachedArtifact.$4;
      } else {
        try {
          final tokens = Lexer().tokenize(source, file: file);
          program = Parser(tokens).parse();
          _cachedProgramSource = source;
          _cachedProgramFile = file;
          _cachedProgram = program;
          _cachedUniversalChunk = null;
          _cachedTier1Program = null;
          _cachedTier1Attempted = false;
          if (_snippetCache.length < 16 && source.length <= 256) {
            _snippetCache[snippetKey] = (program, null);
          }
        } catch (err) {
          stopwatch.stop();
          _events.add(QudsErrorEvent(err));
          return QudsRunResult(
            succeeded: false,
            printedLines: printed,
            outputs: outputs,
            elapsed: stopwatch.elapsed,
            error: err,
          );
        }
      }
    }

    debugger?.resetForRun();
    profiler?.resetForRun();
    final debugActive = debugger != null && debugger!.hasActiveHooks;
    final profilerActive = profiler != null && profiler!.enabled;
    final needsStatementHook = policy.onStatementIntercept != null ||
        _onBeforeStatement != null ||
        debugActive ||
        profilerActive;
    final needsGlobalCallHook =
        policy.onCallIntercept != null || _onBeforeCall != null;
    final needsCapabilityCallHook =
        policy.onPermissionCheck != null || policy.auditLog != null;
    final needsCallHook = needsGlobalCallHook || needsCapabilityCallHook;

    final canUseTier1FastPath = preferBytecode &&
        !needsStatementHook &&
        !needsCallHook &&
        policy.maxLoopIterations == null &&
        policy.maxHeapBytes == null &&
        policy.allowMutation;

    if (canUseTier1FastPath) {
      final hasPriorUserBindings =
          _globalEnv.localSlots.keys.any((k) => !_builtinNames.contains(k));
      final importsAllowed = program.statements
          .whereType<ImportDeclaration>()
          .every(
              (imp) => policy.allowImports && policy.isLibraryAllowed(imp.uri));
      if (importsAllowed &&
          _sessionExtensions.isEmpty &&
          (!hasPriorUserBindings || _globalEnv.allowTopLevelRebind)) {
        if (!_cachedTier1Attempted) {
          _cachedTier1Program =
              QudsBytecodeCompiler.tryCompile(program, file: file);
          _cachedTier1Attempted = true;
          if (_cachedTier1Program != null &&
              (_projectWorkspace != null || _sharedCompileCache != null)) {
            _moduleLoader.cacheScriptArtifact(
              file,
              source,
              program,
              _cachedUniversalChunk,
              tier1Program: _cachedTier1Program,
              tier1Checked: true,
            );
          }
        }
        final compiled = _cachedTier1Program;
        if (compiled != null) {
          final vmRes = QudsBytecodeVm.run(
            compiled,
            maxSteps: policy.maxSteps,
            maxCallDepth: policy.maxCallDepth,
            maxCollectionLength: policy.maxCollectionLength,
            timeout: policy.timeout,
            onPrint: (line) {
              printed.add(line);
              _events.add(QudsPrintEvent(line));
            },
          );
          for (final entry in vmRes.globals.entries) {
            _globalEnv.define(
              entry.key,
              entry.value,
              mutable: compiled.globalMutable[entry.key] ?? false,
            );
          }
          for (var i = 0; i < compiled.functionDecls.length; i++) {
            final decl = compiled.functionDecls[i];
            final userFn = QudsUserFunction(
              name: decl.name,
              parameters: decl.parameters,
              body: decl.body,
              expressionBody: decl.expressionBody,
              isAsync: decl.isAsync,
              generator: decl.generator,
              returnType: decl.returnType ?? '',
              closure: _globalEnv,
              span: decl.span,
            );
            _globalEnv.defineFunction(userFn,
                allowReplace: _globalEnv.allowTopLevelRebind);
          }
          stopwatch.stop();
          if (!vmRes.succeeded && vmRes.error != null) {
            _events.add(QudsErrorEvent(vmRes.error!));
          }
          return QudsRunResult(
            succeeded: vmRes.succeeded,
            value: vmRes.value,
            printedLines: List.unmodifiable(printed),
            outputs: const [],
            stepsExecuted: vmRes.stepsExecuted,
            elapsed: stopwatch.elapsed,
            error: vmRes.error,
            usedBytecodeVm: true,
          );
        }
      }
    }

    _activePrinted = printed;
    _activeOutputs = outputs;

    late QudsEvaluator evaluator;
    evaluator = QudsEvaluator(
      globalEnv: _globalEnv,
      onPrint: (text, span) {
        printed.add(text);
        _events.add(QudsPrintEvent(text, span: span));
      },
      onOutput: (out, span) {
        if (policy.maxOutputCount != null &&
            outputs.length >= policy.maxOutputCount!) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.outputLimit,
            'Exceeded maximum output limit (${policy.maxOutputCount}).',
            span,
          );
        }
        outputs.add(out);
        _events.add(QudsOutputEvent(out, span: span));
      },
      onStepProgress: (steps, span) {
        _events.add(QudsStepProgressEvent(steps, span));
      },
      onBeforeStatement: needsStatementHook
          ? (stmt, env) async {
              if (profilerActive) {
                profiler!.recordStatement(stmt.span);
              }
              await policy.authorizeStatement(stmt);
              if (_onBeforeStatement != null) {
                await _onBeforeStatement(stmt, env);
              }
              if (debugger != null) {
                await debugger!.beforeStatement(
                  statement: stmt,
                  env: env,
                  globalEnv: _globalEnv,
                  evaluator: evaluator,
                  emitPrint: (text, span) {
                    printed.add(text);
                    _events.add(QudsPrintEvent(text, span: span));
                  },
                  emitEvent: _events.add,
                );
              }
            }
          : null,
      onBeforeCall: needsCallHook
          ? (name, pos, named, span, cap) async {
              await policy.authorizeCall(
                functionName: name,
                positional: pos,
                named: named,
                span: span,
                requiredCapability: cap,
              );
              if (_onBeforeCall != null) {
                await _onBeforeCall(name, pos, named, span, cap);
              }
            }
          : null,
      onBeforeCallRequiresCapabilityOnly:
          !needsGlobalCallHook && needsCapabilityCallHook,
      checkCapabilitySync: (name, cap, span) {
        if (policy.findCapability(cap) == null) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.permissionDenied,
            'Function `$name` requires capability `$cap`, which is not granted by policy `${policy.name}`.',
            span,
            capability: cap,
          );
        }
      },
      trackFrameLocals: debugActive,
      onImport: _handleImport,
      maxSteps: policy.maxSteps,
      timeout: policy.timeout,
      maxCallDepth: policy.maxCallDepth,
      maxCollectionLength: policy.maxCollectionLength,
      maxStringLength: policy.maxStringLength,
      maxHeapBytes: policy.maxHeapBytes,
      maxLoopIterations: policy.maxLoopIterations,
      yieldEveryNSteps: policy.yieldEveryNSteps,
      allowMutation: policy.allowMutation,
      allowAsync: policy.allowAsync,
      allowClasses: policy.allowClasses,
      allowExceptions: policy.allowExceptions,
      allowImports: policy.allowImports,
      enableTier1Loops: preferBytecode,
      interactiveInputs: Map<String, Object?>.from(_interactiveInputs),
      profiler: profilerActive ? profiler : null,
    );

    for (final (ext, extEnv) in _sessionExtensions) {
      evaluator.registerExtension(ext, extEnv);
    }
    _activeEvaluator = evaluator;
    final useUniversalVm =
        preferBytecode && !needsStatementHook && !needsGlobalCallHook;
    final allowTier1 = policy.maxLoopIterations == null &&
        policy.maxHeapBytes == null &&
        policy.allowMutation;
    _moduleLoader.preferBytecodeModules = useUniversalVm;
    _moduleLoader.enableTier1Promotion = allowTier1;
    try {
      final Object? value;
      if (useUniversalVm) {
        final chunk = _cachedUniversalChunk ??= (() {
          final compiled = QudsUniversalCompiler.compile(program, name: file);
          if (_snippetCache.containsKey(snippetKey)) {
            _snippetCache[snippetKey] = (program, compiled);
          }
          if (_sharedCompileCache != null) {
            _moduleLoader.cacheScriptArtifact(file, source, program, compiled);
          }
          return compiled;
        })();
        value = await QudsUniversalVm.execute(
          chunk,
          evaluator,
          _globalEnv,
          enableTier1Promotion: allowTier1,
        );
      } else {
        value = await evaluator.executeProgram(program);
      }
      stopwatch.stop();
      return QudsRunResult(
        succeeded: true,
        value: value,
        printedLines: List.unmodifiable(printed),
        outputs: List.unmodifiable(outputs),
        stepsExecuted: evaluator.stepsExecuted,
        elapsed: stopwatch.elapsed,
        usedBytecodeVm: useUniversalVm,
      );
    } catch (err) {
      stopwatch.stop();
      final enriched = err is QudsRuntimeException
          ? err.withContext(sourceCode: source)
          : err;
      _events.add(QudsErrorEvent(enriched));
      return QudsRunResult(
        succeeded: false,
        printedLines: List.unmodifiable(printed),
        outputs: List.unmodifiable(outputs),
        stepsExecuted: evaluator.stepsExecuted,
        elapsed: stopwatch.elapsed,
        error: enriched,
        usedBytecodeVm: useUniversalVm,
      );
    } finally {
      _totalAllocatedBytes += evaluator.allocatedBytes;
      if (identical(_activeEvaluator, evaluator)) {
        _activeEvaluator = null;
      }
      if (identical(_activePrinted, printed)) {
        _activePrinted = null;
      }
      if (identical(_activeOutputs, outputs)) {
        _activeOutputs = null;
      }
    }
  }

  /// Updates one or more interactive parameters (for example, a dragged geometry
  /// handle `{'C': {'x': 4.5, 'y': 5.2}}` or slider `{'radius': 4.0}`) and
  /// re-executes the last interactive script cleanly to produce updated scenes.
  Future<QudsRunResult> updateInteractiveInputs(
    Map<String, Object?> patch, {
    String? source,
    String? file,
  }) async {
    final targetSource = source ?? _lastInteractiveSource;
    if (targetSource == null) {
      throw StateError(
          'No interactive script has been run in this session yet.');
    }
    _interactiveInputs.addAll(patch);
    // Re-run in a clean rebind-enabled pass so immutable bindings like `A = viz.point(...)`
    // recompute cleanly without QUDS-090 conflicts, and imported workspace modules
    // observe the latest interactive inputs.
    _resetUserGlobals(allowTopLevelRebind: true);
    _moduleLoader.clearWorkspaceCache();
    return run(
      targetSource,
      file: file ?? _lastInteractiveFile,
      resetVizQuota: true,
    );
  }

  /// Advances the animation clock by [dt] seconds and re-executes the active
  /// interactive script for frame-stepped 60fps physics/visual simulations.
  Future<QudsRunResult> stepFrame(
    double dt, {
    double? time,
    int? frame,
    String? source,
    String? file,
  }) {
    final prevT =
        (_interactiveInputs['__quds_anim_t'] as num?)?.toDouble() ?? 0.0;
    final prevFrame =
        (_interactiveInputs['__quds_anim_frame'] as num?)?.toInt() ?? 0;
    final nextT = time ?? (prevT + dt);
    final nextFrame = frame ?? (prevFrame + 1);
    return updateInteractiveInputs(
      {
        '__quds_anim_t': nextT,
        '__quds_anim_dt': dt,
        '__quds_anim_frame': nextFrame,
      },
      source: source,
      file: file,
    );
  }

  /// Jumps the animation clock directly to [time] seconds (for timeline scrubbing).
  Future<QudsRunResult> seekTime(
    double time, {
    double dt = 1.0 / 60.0,
    int? frame,
    String? source,
    String? file,
  }) {
    final clampedT = time < 0.0 ? 0.0 : time;
    final targetFrame = frame ?? (dt > 0 ? (clampedT / dt).round() : 0);
    return updateInteractiveInputs(
      {
        '__quds_anim_t': clampedT,
        '__quds_anim_dt': dt,
        '__quds_anim_frame': targetFrame,
      },
      source: source,
      file: file,
    );
  }

  /// Deterministically executes a time-based Quds script across [frames] steps
  /// separated by [dt] seconds, preserving persistent `viz.state(...)` across
  /// frames and returning every frame's [QudsRunResult].
  Future<List<QudsRunResult>> runTimeline(
    String source, {
    required int frames,
    double dt = 1.0 / 60.0,
    String file = '<timeline>',
    void Function(int frame, QudsRunResult result)? onFrame,
  }) async {
    resetAnimation();
    final results = <QudsRunResult>[];
    for (var i = 0; i < frames; i++) {
      final res = await updateInteractiveInputs(
        {
          '__quds_anim_t': i * dt,
          '__quds_anim_dt': dt,
          '__quds_anim_frame': i,
        },
        source: source,
        file: file,
      );
      results.add(res);
      onFrame?.call(i, res);
      if (!res.succeeded) break;
    }
    return results;
  }

  /// Updates interactive input state in-place without immediately re-running
  /// the script (ideal for 60Hz–120Hz touch/pointer streams during active
  /// animation loops).
  void patchInteractiveInputs(Map<String, Object?> patch) {
    _interactiveInputs.addAll(patch);
  }

  /// Resets the animation clock back to `t = 0.0`, `frame = 0` and clears
  /// persistent cross-frame simulation state (`viz.state(...)`).
  void resetAnimation() {
    _simulationState.clear();
    _interactiveInputs.remove('__quds_pointer');
    _interactiveInputs.remove('__quds_ui_event');
    _interactiveInputs['__quds_anim_t'] = 0.0;
    _interactiveInputs['__quds_anim_dt'] = 1.0 / 60.0;
    _interactiveInputs['__quds_anim_frame'] = 0;
  }

  /// Resolves an [ImportDeclaration] into [env] using this session's module loader.
  Future<void> resolveImportInto(ImportDeclaration decl, QudsEnvironment env) =>
      _handleImport(decl, env);

  /// Evaluates a single Quds expression string inside this session's workspace.
  Future<Object?> evaluateExpression(String source,
      {String file = '<eval>'}) async {
    final tokens = Lexer().tokenize(source, file: file);
    final program = Parser(tokens).parse();
    if (program.statements.isEmpty) return null;
    final evaluator = QudsEvaluator(
      globalEnv: _globalEnv,
      onPrint: (text, span) => _events.add(QudsPrintEvent(text, span: span)),
      onOutput: (out, span) => _events.add(QudsOutputEvent(out, span: span)),
      onImport: _handleImport,
      onBeforeCall: (name, pos, named, span, cap) async {
        await policy.authorizeCall(
          functionName: name,
          positional: pos,
          named: named,
          span: span,
          requiredCapability: cap,
        );
        if (_onBeforeCall != null) {
          await _onBeforeCall(name, pos, named, span, cap);
        }
      },
      maxSteps: policy.maxSteps,
      timeout: policy.timeout,
      maxCallDepth: policy.maxCallDepth,
      maxCollectionLength: policy.maxCollectionLength,
      maxStringLength: policy.maxStringLength,
      maxHeapBytes: policy.maxHeapBytes,
      maxLoopIterations: policy.maxLoopIterations,
      yieldEveryNSteps: policy.yieldEveryNSteps,
      allowMutation: policy.allowMutation,
      allowAsync: policy.allowAsync,
      allowClasses: policy.allowClasses,
      allowExceptions: policy.allowExceptions,
      allowImports: policy.allowImports,
      interactiveInputs: Map<String, Object?>.from(_interactiveInputs),
    );
    return evaluator.executeProgram(program);
  }

  void _installCoreBuiltins(QudsEnvironment env,
      {bool recordAsBuiltins = true}) {
    void add(String name, Object? value) {
      env.define(name, value);
      if (recordAsBuiltins) _builtinNames.add(name);
    }

    for (final kind in QudsTypedBufferKind.values) {
      void onAlloc(int bytes, SourceSpan span) =>
          _activeEvaluator?.vmRecordAllocation(bytes, span);
      final ctor = buildTypedBufferConstructor(kind, onAllocateBytes: onAlloc);
      add(
        kind.typeName,
        QudsCallableNamespace(
          kind.typeName,
          ctor.callback,
          buildTypedBufferStaticMembers(kind, onAllocateBytes: onAlloc),
        ),
      );
    }

    add(
      'print',
      QudsNativeFunction(
        'print',
        (pos, named, ctx) {
          if (pos.isEmpty) {
            ctx.emitPrint('');
            return null;
          }
          final eval = _activeEvaluator;
          if (eval == null || !pos.any((v) => v is QudsInstance)) {
            ctx.emitPrint(pos.map(qudsFormatValue).join(' '));
            return null;
          }
          return () async {
            final parts = <String>[];
            for (final item in pos) {
              final formatted = eval.formatValueForOutput(item, ctx.span);
              parts.add(
                  formatted is Future<String> ? await formatted : formatted);
            }
            ctx.emitPrint(parts.join(' '));
            return null;
          }();
        },
        signature: 'print(value: Object?) -> void',
        documentation: 'Prints a value to the session output stream.',
      ),
    );

    add(
      'range',
      QudsNativeFunction(
        'range',
        (pos, named, ctx) {
          if (pos.length == 1) {
            return QudsRange(0, pos[0] as int, inclusive: true);
          }
          if (pos.length == 2) {
            return QudsRange(pos[0] as int, pos[1] as int, inclusive: true);
          }
          if (pos.length == 3) {
            return QudsRange(pos[0] as int, pos[1] as int,
                inclusive: true, step: pos[2] as int);
          }
          throw QudsRuntimeException(
              'range expects 1, 2, or 3 arguments.', ctx.span,
              code: 'E500');
        },
        signature: 'range(start: int, end: int) -> Range<int>',
        documentation:
            'Integers from start through end, including both ends. range(end) is range(0, end).',
      ),
    );

    add(
      'min',
      QudsNativeFunction(
        'min',
        (pos, named, ctx) => math.min(pos[0] as num, pos[1] as num),
        signature: 'min(a: num, b: num) -> num',
        documentation: 'Returns the smaller of two numbers.',
      ),
    );

    add(
      'max',
      QudsNativeFunction(
        'max',
        (pos, named, ctx) => math.max(pos[0] as num, pos[1] as num),
        signature: 'max(a: num, b: num) -> num',
        documentation: 'Returns the larger of two numbers.',
      ),
    );

    add(
      'Ok',
      QudsNativeFunction(
        'Ok',
        (pos, named, ctx) => QudsResult.ok(pos.isEmpty ? null : pos[0]),
        signature: 'Ok(value: T) -> Result<T, Never>',
      ),
    );

    add(
      'Error',
      QudsNativeFunction(
        'Error',
        (pos, named, ctx) => QudsResult.error(pos.isEmpty ? null : pos[0]),
        signature: 'Error(error: E) -> Result<Never, E>',
      ),
    );

    add(
      'present',
      QudsNativeFunction(
        'present',
        (pos, named, ctx) => QudsOptional.present(pos.isEmpty ? null : pos[0]),
        signature: 'present(value: T) -> Optional<T>',
      ),
    );

    add('missing', QudsMissing.instance);

    add(
      'ConversionError',
      QudsNativeFunction(
        'ConversionError',
        (pos, named, ctx) =>
            QudsConversionError(pos.isEmpty ? '' : '${pos[0]}'),
      ),
    );

    add(
      'identical',
      QudsNativeFunction(
        'identical',
        (pos, named, ctx) => identical(pos[0], pos[1]),
      ),
    );

    add(
      'Exception',
      QudsNativeFunction(
          'Exception', (pos, n, c) => Exception(pos.isEmpty ? '' : pos[0])),
    );
    add(
      'ArgumentError',
      QudsNativeFunction('ArgumentError',
          (pos, n, c) => ArgumentError(pos.isEmpty ? '' : pos[0])),
    );
    add(
      'StateError',
      QudsNativeFunction('StateError',
          (pos, n, c) => StateError(pos.isEmpty ? '' : '${pos[0]}')),
    );
    add(
      'RangeError',
      QudsNativeFunction(
          'RangeError', (pos, n, c) => RangeError(pos.isEmpty ? '' : pos[0])),
    );
    add(
      'FormatException',
      QudsNativeFunction('FormatException',
          (pos, n, c) => FormatException(pos.isEmpty ? '' : '${pos[0]}')),
    );

    add(
      'StringBuffer',
      QudsNativeFunction('StringBuffer',
          (pos, n, c) => StringBuffer(pos.isEmpty ? '' : '${pos[0]}')),
    );
    add(
      'RegExp',
      QudsNativeFunction('RegExp', (pos, named, c) {
        return RegExp(
          '${pos[0]}',
          multiLine: (named['multiLine'] as bool?) ?? false,
          caseSensitive: (named['caseSensitive'] as bool?) ?? true,
          unicode: (named['unicode'] as bool?) ?? false,
          dotAll: (named['dotAll'] as bool?) ?? false,
        );
      }),
    );
    add('Future', resolveDartStdlib('dart:async')!['Future']);
    add('TimeoutException',
        resolveDartStdlib('dart:async')!['TimeoutException']);
    add(
      'Duration',
      QudsNativeFunction('Duration', (pos, named, c) {
        return Duration(
          days: (named['days'] as int?) ?? 0,
          hours: (named['hours'] as int?) ?? 0,
          minutes: (named['minutes'] as int?) ?? 0,
          seconds: (named['seconds'] as int?) ?? 0,
          milliseconds: (named['milliseconds'] as int?) ?? 0,
          microseconds: (named['microseconds'] as int?) ?? 0,
        );
      }),
    );
    add(
      'int',
      QudsNamespace('int', {
        'parse': QudsNativeFunction('int.parse',
            (p, n, c) => int.parse('${p[0]}', radix: n['radix'] as int?)),
        'tryParse': QudsNativeFunction('int.tryParse',
            (p, n, c) => int.tryParse('${p[0]}', radix: n['radix'] as int?)),
      }),
    );
    add(
      'double',
      QudsNamespace('double', {
        'infinity': double.infinity,
        'negativeInfinity': double.negativeInfinity,
        'nan': double.nan,
        'maxFinite': double.maxFinite,
        'minPositive': double.minPositive,
        'parse': QudsNativeFunction(
            'double.parse', (p, n, c) => double.parse('${p[0]}')),
        'tryParse': QudsNativeFunction(
            'double.tryParse', (p, n, c) => double.tryParse('${p[0]}')),
      }),
    );
    add(
      'num',
      QudsNamespace('num', {
        'parse':
            QudsNativeFunction('num.parse', (p, n, c) => num.parse('${p[0]}')),
        'tryParse': QudsNativeFunction(
            'num.tryParse', (p, n, c) => num.tryParse('${p[0]}')),
      }),
    );
    add(
      'BigInt',
      QudsNamespace('BigInt', {
        'zero': BigInt.zero,
        'one': BigInt.one,
        'two': BigInt.two,
        'from': QudsNativeFunction(
            'BigInt.from', (p, n, c) => BigInt.from(p[0] as num)),
        'parse': QudsNativeFunction('BigInt.parse',
            (p, n, c) => BigInt.parse('${p[0]}', radix: n['radix'] as int?)),
        'tryParse': QudsNativeFunction('BigInt.tryParse',
            (p, n, c) => BigInt.tryParse('${p[0]}', radix: n['radix'] as int?)),
      }),
    );
    add(
      'DateTime',
      QudsNamespace('DateTime', {
        'now': QudsNativeFunction('DateTime.now', (p, n, c) => DateTime.now()),
        'utc': QudsNativeFunction('DateTime.utc', (p, n, c) {
          return DateTime.utc(
            p[0] as int,
            p.length > 1 ? p[1] as int : 1,
            p.length > 2 ? p[2] as int : 1,
            p.length > 3 ? p[3] as int : 0,
            p.length > 4 ? p[4] as int : 0,
            p.length > 5 ? p[5] as int : 0,
            p.length > 6 ? p[6] as int : 0,
            p.length > 7 ? p[7] as int : 0,
          );
        }),
        'parse': QudsNativeFunction(
            'DateTime.parse', (p, n, c) => DateTime.parse('${p[0]}')),
        'tryParse': QudsNativeFunction(
            'DateTime.tryParse', (p, n, c) => DateTime.tryParse('${p[0]}')),
        'fromMillisecondsSinceEpoch': QudsNativeFunction(
          'DateTime.fromMillisecondsSinceEpoch',
          (p, n, c) => DateTime.fromMillisecondsSinceEpoch(
            p[0] as int,
            isUtc: (n['isUtc'] as bool?) ?? false,
          ),
        ),
      }),
    );
    add(
      'List',
      QudsNamespace('List', {
        'empty': QudsNativeFunction('List.empty',
            (p, n, c) => List<Object?>.empty(growable: n['growable'] == true)),
        'filled': QudsNativeFunction('List.filled', (p, n, c) {
          final len = p[0] as int;
          if (policy.maxCollectionLength != null &&
              len > policy.maxCollectionLength!) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.collectionLimit,
              'List.filled size ($len) exceeded maximum limit (${policy.maxCollectionLength}).',
              c.span,
            );
          }
          return List<Object?>.filled(len, p[1],
              growable: (n['growable'] as bool?) ?? false);
        }),
        'generate': QudsNativeFunction('List.generate', (p, n, c) async {
          final len = p[0] as int;
          if (policy.maxCollectionLength != null &&
              len > policy.maxCollectionLength!) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.collectionLimit,
              'List.generate size ($len) exceeded maximum limit (${policy.maxCollectionLength}).',
              c.span,
            );
          }
          final out = <Object?>[];
          for (var i = 0; i < len; i++) {
            out.add(await c.invokeCallable(p[1], [i], const {}, c.span));
          }
          return out;
        }),
        'from': QudsNativeFunction(
            'List.from', (p, n, c) => List<Object?>.from(p[0] as Iterable)),
        'of': QudsNativeFunction(
            'List.of', (p, n, c) => List<Object?>.from(p[0] as Iterable)),
        'unmodifiable': QudsNativeFunction('List.unmodifiable',
            (p, n, c) => List<Object?>.unmodifiable(p[0] as Iterable)),
      }),
    );
    add(
      'Map',
      QudsCallableNamespace(
        'Map',
        (p, n, c) => <Object?, Object?>{},
        {
          'from': QudsNativeFunction(
              'Map.from', (p, n, c) => Map<Object?, Object?>.from(p[0] as Map)),
          'of': QudsNativeFunction(
              'Map.of', (p, n, c) => Map<Object?, Object?>.from(p[0] as Map)),
          'unmodifiable': QudsNativeFunction('Map.unmodifiable',
              (p, n, c) => Map<Object?, Object?>.unmodifiable(p[0] as Map)),
          'identity': QudsNativeFunction(
              'Map.identity', (p, n, c) => Map<Object?, Object?>.identity()),
          'fromEntries': QudsNativeFunction('Map.fromEntries', (p, n, c) {
            final entries =
                (p[0] as Iterable).cast<MapEntry<Object?, Object?>>();
            return Map<Object?, Object?>.fromEntries(entries);
          }),
        },
      ),
    );
    add(
      'Set',
      QudsCallableNamespace(
        'Set',
        (p, n, c) => <Object?>{},
        {
          'from': QudsNativeFunction(
              'Set.from', (p, n, c) => Set<Object?>.from(p[0] as Iterable)),
          'of': QudsNativeFunction(
              'Set.of', (p, n, c) => Set<Object?>.from(p[0] as Iterable)),
          'unmodifiable': QudsNativeFunction('Set.unmodifiable',
              (p, n, c) => Set<Object?>.unmodifiable(p[0] as Iterable)),
          'identity': QudsNativeFunction(
              'Set.identity', (p, n, c) => Set<Object?>.identity()),
        },
      ),
    );
    add(
      'MapEntry',
      QudsNativeFunction('MapEntry', (p, n, c) => MapEntry(p[0], p[1]),
          isSync: true),
    );
    add(
      'UnimplementedError',
      QudsNativeFunction('UnimplementedError',
          (p, n, c) => UnimplementedError(p.isEmpty ? null : '${p[0]}'),
          isSync: true),
    );
    add(
      'UnsupportedError',
      QudsNativeFunction('UnsupportedError',
          (p, n, c) => UnsupportedError(p.isEmpty ? '' : '${p[0]}'),
          isSync: true),
    );
    add(
      'ArgumentError',
      QudsCallableNamespace(
        'ArgumentError',
        (p, n, c) => ArgumentError(p.isEmpty ? null : p[0]),
        {
          'value': QudsNativeFunction(
            'ArgumentError.value',
            (p, n, c) => ArgumentError.value(
              p[0],
              p.length > 1 ? p[1] as String? : null,
              p.length > 2 ? p[2] : null,
            ),
            isSync: true,
          ),
          'notNull': QudsNativeFunction(
            'ArgumentError.notNull',
            (p, n, c) => ArgumentError.notNull(p.isEmpty ? null : '${p[0]}'),
            isSync: true,
          ),
        },
      ),
    );
    add(
      'StateError',
      QudsNativeFunction(
          'StateError', (p, n, c) => StateError(p.isEmpty ? '' : '${p[0]}'),
          isSync: true),
    );
    add(
      'RangeError',
      QudsCallableNamespace(
        'RangeError',
        (p, n, c) => RangeError(p.isEmpty ? null : p[0]),
        {
          'value': QudsNativeFunction(
            'RangeError.value',
            (p, n, c) => RangeError.value(p[0] as num),
            isSync: true,
          ),
          'range': QudsNativeFunction(
            'RangeError.range',
            (p, n, c) => RangeError.range(
              p[0] as num,
              p[1] as int?,
              p[2] as int?,
            ),
            isSync: true,
          ),
        },
      ),
    );
    add(
      'FormatException',
      QudsNativeFunction(
        'FormatException',
        (p, n, c) => FormatException(
          p.isEmpty ? '' : '${p[0]}',
          p.length > 1 ? p[1] : null,
          p.length > 2 ? p[2] as int? : null,
        ),
        isSync: true,
      ),
    );
  }

  // =========================================================================
  // Point 6: Stateful Hot-Reload (hotPatchFunction & hotReloadPreservingState)
  // =========================================================================

  /// Hot-patches one or more top-level functions (or class method updates)
  /// directly inside the live session while preserving 100% of existing
  /// global variables, object instances, and simulation state.
  Future<QudsHotReloadResult> hotPatchFunction(
    String source, {
    String file = '<hot-patch>',
  }) =>
      hotReloadPreservingState(source, file: file, declarationsOnly: true);

  /// Re-parses updated Quds source, replaces top-level functions and class
  /// method tables in place (upgrading already-live instances!), initializes
  /// only *newly added* global variables, and preserves all existing live state.
  Future<QudsHotReloadResult> hotReloadPreservingState(
    String source, {
    String file = '<hot-reload>',
    bool declarationsOnly = false,
  }) async {
    try {
      final tokens = Lexer().tokenize(source, file: file);
      final program = Parser(tokens).parse();

      final updatedFunctions = <String>[];
      final updatedClasses = <String>[];
      final preservedVariables = <String>[];
      final newStatements = <Statement>[];

      for (final stmt in program.statements) {
        if (stmt is FunctionDeclaration) {
          final fn = QudsUserFunction(
            name: stmt.name,
            parameters: stmt.parameters,
            body: stmt.body,
            expressionBody: stmt.expressionBody,
            isAsync: stmt.isAsync,
            generator: stmt.generator,
            returnType: stmt.returnType ?? '',
            closure: _globalEnv,
            span: stmt.span,
            requires: stmt.requires,
            ensures: stmt.ensures,
          );
          _globalEnv.defineFunction(fn, allowReplace: true);
          updatedFunctions.add(stmt.name);
        } else if (stmt is ClassDeclaration) {
          final existing = _globalEnv.localSlots[stmt.name]?.value;
          if (existing is QudsClass) {
            // Upgrade methods & properties in-place so ALL already-live
            // instances of this class immediately execute the new code!
            existing.methods.clear();
            for (final m in stmt.methods) {
              existing.methods[m.name] = QudsUserFunction(
                name: m.name,
                parameters: m.parameters,
                body: m.body,
                expressionBody: m.expressionBody,
                isAsync: m.isAsync,
                generator: m.generator,
                returnType: m.returnType ?? '',
                closure: _globalEnv,
                span: m.span,
                requires: m.requires,
                ensures: m.ensures,
              );
            }
            existing.properties.clear();
            for (final p in stmt.properties) {
              existing.properties[p.name] = p;
            }
            updatedClasses.add(stmt.name);
          } else {
            newStatements.add(stmt);
            updatedClasses.add(stmt.name);
          }
        } else if (stmt is Binding) {
          if (_globalEnv.containsLocal(stmt.name)) {
            preservedVariables.add(stmt.name);
          } else if (!declarationsOnly) {
            newStatements.add(stmt);
          }
        } else if (stmt is ImportDeclaration) {
          newStatements.add(stmt);
        } else if (!declarationsOnly) {
          // Skip bare re-assignments to existing state variables on hot reload
          if (stmt is ExpressionStatement &&
              stmt.expression is AssignExpression &&
              _globalEnv
                  .containsLocal((stmt.expression as AssignExpression).name)) {
            preservedVariables.add((stmt.expression as AssignExpression).name);
          }
        }
      }

      // Invalidate compiled script caches so future calls use patched code.
      _cachedProgram = null;
      _cachedProgramSource = null;
      _cachedUniversalChunk = null;
      _cachedTier1Program = null;
      _cachedTier1Attempted = false;

      if (newStatements.isNotEmpty) {
        final subProgram = Program(newStatements, program.span);
        final eval = QudsEvaluator(
          globalEnv: _globalEnv,
          onPrint: (text, span) =>
              _events.add(QudsPrintEvent(text, span: span)),
          onOutput: (out, span) =>
              _events.add(QudsOutputEvent(out, span: span)),
          onImport: _handleImport,
          maxSteps: policy.maxSteps,
          timeout: policy.timeout,
          maxCallDepth: policy.maxCallDepth,
          maxCollectionLength: policy.maxCollectionLength,
          maxStringLength: policy.maxStringLength,
          maxHeapBytes: policy.maxHeapBytes,
          allowMutation: policy.allowMutation,
          allowAsync: policy.allowAsync,
          allowClasses: policy.allowClasses,
          allowExceptions: policy.allowExceptions,
          allowImports: policy.allowImports,
        );
        await eval.executeProgram(subProgram);
      }

      return QudsHotReloadResult(
        succeeded: true,
        updatedFunctions: List.unmodifiable(updatedFunctions),
        updatedClasses: List.unmodifiable(updatedClasses),
        preservedVariables: List.unmodifiable(preservedVariables),
      );
    } catch (err) {
      return QudsHotReloadResult(
        succeeded: false,
        error: err,
      );
    }
  }

  // =========================================================================
  // Point 7: Session Checkpoints (saveCheckpoint & restoreCheckpoint)
  // =========================================================================

  static const List<int> _checkpointMagic = [0x51, 0x43, 0x48, 0x4B]; // 'QCHK'

  /// Captures a binary checkpoint snapshot of all serializable user globals,
  /// typed buffers, class instances, simulation state, interactive inputs, and
  /// deterministic PRNG/clock state (if active).
  Uint8List saveCheckpoint({String? label}) {
    final encodedGlobals = <String, Object?>{};
    for (final entry in _globalEnv.localSlots.entries) {
      if (_builtinNames.contains(entry.key)) continue;
      final slot = entry.value;
      if (!slot.initialized) continue;
      final enc = _encodeCheckpointValue(slot.value);
      if (enc != _unserializableMarker) {
        encodedGlobals[entry.key] = {
          'm': slot.mutable,
          'v': enc,
        };
      }
    }
    final payload = <String, Object?>{
      'version': 1,
      'label': label ?? '',
      'timestampMicros': DateTime.now().toUtc().microsecondsSinceEpoch,
      'globals': encodedGlobals,
      'sim': {
        for (final e in _simulationState.entries)
          if (_encodeCheckpointValue(e.value) != _unserializableMarker)
            e.key: _encodeCheckpointValue(e.value),
      },
      'inputs': {
        for (final e in _interactiveInputs.entries)
          if (_encodeCheckpointValue(e.value) != _unserializableMarker)
            e.key: _encodeCheckpointValue(e.value),
      },
      if (_deterministic != null)
        'det': {
          'seed': _deterministic!.seed,
          'rngState': _deterministic!.rng.state,
          'clockMicros': _deterministic!.clock.nowMicros,
        },
    };
    final jsonBytes = utf8.encode(jsonEncode(payload));
    final out = Uint8List(6 + jsonBytes.length);
    out.setRange(0, 4, _checkpointMagic);
    out[4] = 1;
    out[5] = 0;
    out.setRange(6, out.length, jsonBytes);
    return out;
  }

  /// Restores session state from a binary checkpoint created by [saveCheckpoint].
  QudsCheckpointInfo restoreCheckpoint(Uint8List bytes) {
    if (bytes.length < 6 ||
        bytes[0] != _checkpointMagic[0] ||
        bytes[1] != _checkpointMagic[1] ||
        bytes[2] != _checkpointMagic[2] ||
        bytes[3] != _checkpointMagic[3]) {
      throw const FormatException(
        'Invalid Quds checkpoint header (expected QCHK).',
      );
    }
    final payload =
        jsonDecode(utf8.decode(bytes.sublist(6))) as Map<String, Object?>;
    final rawGlobals =
        (payload['globals'] as Map?)?.cast<String, Object?>() ?? const {};
    var restored = 0;
    for (final entry in rawGlobals.entries) {
      final cell = (entry.value as Map).cast<String, Object?>();
      final val = _decodeCheckpointValue(cell['v']);
      final mutable = cell['m'] == true;
      _globalEnv.define(entry.key, val, mutable: mutable);
      restored++;
    }
    final rawSim = (payload['sim'] as Map?)?.cast<String, Object?>();
    if (rawSim != null) {
      _simulationState.clear();
      for (final e in rawSim.entries) {
        _simulationState[e.key] = _decodeCheckpointValue(e.value);
      }
    }
    final rawInputs = (payload['inputs'] as Map?)?.cast<String, Object?>();
    if (rawInputs != null) {
      _interactiveInputs.clear();
      for (final e in rawInputs.entries) {
        _interactiveInputs[e.key] = _decodeCheckpointValue(e.value);
      }
    }
    final det = (payload['det'] as Map?)?.cast<String, Object?>();
    if (det != null && _deterministic != null) {
      _deterministic!.rng.state = (det['rngState'] as num).toInt();
      _deterministic!.clock.setTimeMicros((det['clockMicros'] as num).toInt());
    }
    return QudsCheckpointInfo(
      label: (payload['label'] as String?) ?? '',
      restoredVariables: restored,
      timestampMicros: (payload['timestampMicros'] as num?)?.toInt() ?? 0,
      byteLength: bytes.length,
    );
  }

  static const Object _unserializableMarker = Object();

  Object? _encodeCheckpointValue(Object? value) {
    if (value == null || value is bool || value is int || value is String) {
      return value;
    }
    if (value is double) {
      if (value.isNaN || value.isInfinite) return {'__qd': value.toString()};
      return value;
    }
    if (value is QudsTypedBuffer) {
      return {
        '__qtb': value.kind.name,
        'd': value.toList(),
      };
    }
    if (value is QudsInstance) {
      final fields = <String, Object?>{};
      for (final e in value.fields.entries) {
        final enc = _encodeCheckpointValue(e.value);
        if (enc != _unserializableMarker) fields[e.key] = enc;
      }
      return {
        '__qinst': value.qudsClass.name,
        'f': fields,
      };
    }
    if (value is List) {
      final out = <Object?>[];
      for (final e in value) {
        final enc = _encodeCheckpointValue(e);
        if (enc == _unserializableMarker) return _unserializableMarker;
        out.add(enc);
      }
      return out;
    }
    if (value is Set) {
      final out = <Object?>[];
      for (final e in value) {
        final enc = _encodeCheckpointValue(e);
        if (enc == _unserializableMarker) return _unserializableMarker;
        out.add(enc);
      }
      return {'__qset': out};
    }
    if (value is Map) {
      final out = <String, Object?>{};
      for (final e in value.entries) {
        final enc = _encodeCheckpointValue(e.value);
        if (enc == _unserializableMarker) return _unserializableMarker;
        out['${e.key}'] = enc;
      }
      return {'__qmap': out};
    }
    return _unserializableMarker;
  }

  Object? _decodeCheckpointValue(Object? raw) {
    if (raw == null || raw is bool || raw is num || raw is String) return raw;
    if (raw is List) {
      return [for (final e in raw) _decodeCheckpointValue(e)];
    }
    if (raw is Map) {
      final m = raw.cast<String, Object?>();
      if (m.containsKey('__qd')) {
        final s = m['__qd'] as String;
        if (s == 'NaN') return double.nan;
        if (s == 'Infinity') return double.infinity;
        if (s == '-Infinity') return double.negativeInfinity;
      }
      if (m.containsKey('__qtb')) {
        final kindName = m['__qtb'] as String;
        final kind = QudsTypedBufferKind.values.firstWhere(
          (k) => k.name == kindName,
          orElse: () => QudsTypedBufferKind.float64,
        );
        return QudsTypedBuffer.fromIterable(kind, m['d'] as List);
      }
      if (m.containsKey('__qset')) {
        return {
          for (final e in (m['__qset'] as List)) _decodeCheckpointValue(e),
        };
      }
      if (m.containsKey('__qmap')) {
        final inner = (m['__qmap'] as Map).cast<String, Object?>();
        return <Object?, Object?>{
          for (final e in inner.entries) e.key: _decodeCheckpointValue(e.value),
        };
      }
      if (m.containsKey('__qinst')) {
        final clsName = m['__qinst'] as String;
        final fields = <String, Object?>{
          for (final e in (m['f'] as Map).cast<String, Object?>().entries)
            e.key: _decodeCheckpointValue(e.value),
        };
        final liveCls = _globalEnv.localSlots[clsName]?.value;
        if (liveCls is QudsClass) {
          return QudsInstance(liveCls, fields);
        }
        return fields;
      }
      return <Object?, Object?>{
        for (final e in m.entries) e.key: _decodeCheckpointValue(e.value),
      };
    }
    return raw;
  }

  // =========================================================================
  // Point 8: Deterministic Frame Step & Exact `.qreplay` Replay
  // =========================================================================

  /// Executes one deterministic simulation frame with [dt] and [inputs],
  /// advancing the virtual clock and recording the frame into `.qreplay`.
  Future<QudsRunResult> stepDeterministicFrame(
    String source, {
    double dt = 1.0 / 60.0,
    Map<String, Object?> inputs = const {},
    String file = '<deterministic>',
  }) async {
    final det = _deterministic ??= QudsDeterministicController(seed: 1337);
    det.clock.advanceSeconds(dt);
    final res = await updateInteractiveInputs(
      {
        ...inputs,
        '__quds_anim_t': det.clock.elapsedSeconds,
        '__quds_anim_dt': dt,
        '__quds_anim_frame': det.frameCount,
      },
      source: source,
      file: file,
    );
    det.recordFrame(
      dt: dt,
      inputs: inputs,
      resultSummary: '${res.value}',
    );
    return res;
  }

  /// Replays a recorded [QudsReplayLog] (`.qreplay`) from scratch using its
  /// exact seed, virtual clock timestamps, and per-frame inputs, returning
  /// every frame's result so hosts can verify bit-for-bit determinism.
  Future<List<QudsRunResult>> replayFromLog(
    String source,
    QudsReplayLog replayLog, {
    String file = '<replay>',
  }) async {
    _deterministic = QudsDeterministicController(
      seed: replayLog.seed,
      initialClockMicros: replayLog.initialClockMicros,
    );
    resetAnimation();
    final results = <QudsRunResult>[];
    for (final frame in replayLog.frames) {
      _deterministic!.clock.setTimeMicros(frame.clockMicros);
      final res = await updateInteractiveInputs(
        {
          ...frame.inputs,
          '__quds_anim_t': _deterministic!.clock.elapsedSeconds,
          '__quds_anim_dt': frame.dt,
          '__quds_anim_frame': frame.frame,
        },
        source: source,
        file: file,
      );
      results.add(res);
      if (!res.succeeded) break;
    }
    return results;
  }
}

/// Summary returned by [QudsSession.hotPatchFunction] and
/// [QudsSession.hotReloadPreservingState].
class QudsHotReloadResult {
  const QudsHotReloadResult({
    required this.succeeded,
    this.updatedFunctions = const [],
    this.updatedClasses = const [],
    this.preservedVariables = const [],
    this.error,
  });

  final bool succeeded;
  final List<String> updatedFunctions;
  final List<String> updatedClasses;
  final List<String> preservedVariables;
  final Object? error;
}

/// Metadata returned by [QudsSession.restoreCheckpoint].
class QudsCheckpointInfo {
  const QudsCheckpointInfo({
    required this.label,
    required this.restoredVariables,
    required this.timestampMicros,
    required this.byteLength,
  });

  final String label;
  final int restoredVariables;
  final int timestampMicros;
  final int byteLength;
}
