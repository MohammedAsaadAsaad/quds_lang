/// Embedded pure-Dart Quds language interpreter, policy engine, native AST
/// debugger, and rich scientific / interactive geometry output protocol.
///
/// Zero `dart:io` dependencies — runs natively inside Flutter Desktop, Mobile,
/// Web, and Dart VM/CLI applications.
library quds.interpreter;

export 'src/source.dart' show CompilerException, SourceSpan;
export 'src/interpreter/bytecode_vm.dart'
    show
        QudsBytecodeCompiler,
        QudsBytecodeFunction,
        QudsBytecodeProgram,
        QudsBytecodeRunResult,
        QudsBytecodeVm,
        QudsOp;
export 'src/interpreter/universal_vm.dart'
    show
        QudsUniversalChunk,
        QudsUniversalCompiler,
        QudsUniversalOp,
        QudsUniversalVm;
export 'src/interpreter/assets_module.dart'
    show
        buildQudsAssetsModule,
        encodeQudsBmp24,
        generateQudsProceduralTextureBmp,
        resolveQudsTextureAsset;
export 'src/interpreter/audio_module.dart' show buildQudsAudioModule;
export 'src/interpreter/lan_module.dart'
    show QudsLanBackend, buildQudsLanModule, createDefaultLanBackend;
export 'src/interpreter/capability_catalog.dart'
    show
        QudsCapabilityCatalog,
        QudsCapabilityGroup,
        QudsCapabilityRisk,
        QudsCapabilitySpec;
export 'src/interpreter/data_module.dart' show buildQudsDataModule;
export 'src/interpreter/decorators_module.dart' show buildQudsDecoratorsModule;
export 'src/interpreter/engine3d_module.dart' show buildQudsEngine3DModule;
export 'src/interpreter/model3d_loader.dart'
    show
        QudsModel3DData,
        computeSmoothVertexNormals,
        extractObjMtlFiles,
        parseGlbBase64Model3D,
        parseGlbModel3D,
        parseMtlColors,
        parseObjModel3D;
export 'src/interpreter/game_module.dart' show buildQudsGameModule;
export 'src/interpreter/physics_module.dart'
    show
        QudsPhysicsBody,
        QudsPhysicsPlane,
        QudsPhysicsSpring,
        QudsPhysicsWorld,
        buildQudsPhysicsModule;
export 'src/interpreter/dap_server.dart'
    show QudsDapEmitter, QudsDapFileReader, QudsDapSession;
export 'src/interpreter/debugger.dart'
    show
        QudsBreakpoint,
        QudsDebugController,
        QudsDebugHistoryEntry,
        QudsDebugPauseEvent,
        QudsDebugPausedRuntimeEvent,
        QudsDebugResumedRuntimeEvent,
        QudsFrameEvaluator,
        QudsPauseReason,
        QudsWatchResult;
export 'src/interpreter/environment.dart' show QudsEnvironment, QudsSlot;
export 'src/interpreter/evaluator.dart'
    show CallHook, ImportHook, QudsEvaluator, StatementHook;
export 'src/interpreter/exceptions.dart'
    show
        QudsConversionError,
        QudsPolicyViolationException,
        QudsPolicyViolationKind,
        QudsRuntimeException,
        QudsStackFrame,
        qudsLevenshtein,
        qudsSuggestSimilar;
export 'src/interpreter/formula_engine.dart'
    show QudsFormulaEngine, QudsFormulaValidationResult;
export 'src/interpreter/host_bridge.dart'
    show QudsHostModule, QudsHostModuleBuilder, QudsHostSymbolDoc;
export 'src/interpreter/kernel.dart'
    show
        QudsHostHandle,
        QudsHostHandleStore,
        QudsKernel,
        QudsKernelBuilder,
        QudsKernelContext,
        QudsKernelModuleSchema,
        QudsKernelSchema,
        QudsWidgetDescriptor,
        QudsWidgetPropSpec;
export 'src/interpreter/workdir_module.dart'
    show
        QudsMemoryWorkDirBackend,
        QudsWorkDirBackend,
        QudsWorkDirEntry,
        buildQudsWorkDirModule,
        normalizeWorkDirPath;
export 'src/interpreter/module_loader.dart'
    show
        QudsCompilationStats,
        QudsCompiledArtifactInfo,
        QudsImportAllow,
        QudsImportDeny,
        QudsImportProvideSource,
        QudsImportProvideSymbols,
        QudsImportResolution,
        QudsImportResolver,
        QudsModuleLoader;
export 'src/interpreter/notebook.dart'
    show
        QudsNotebook,
        QudsNotebookCell,
        QudsNotebookCellKind,
        QudsNotebookRunSummary;
export 'src/interpreter/outputs.dart'
    show
        QudsAnimationSpec,
        QudsAppOutput,
        QudsAudioOutput,
        QudsBar3D,
        QudsBillboard3D,
        QudsCamera3D,
        QudsChartStyle,
        QudsCurve3D,
        QudsFormOutput,
        QudsGame3DSceneOutput,
        QudsGeoAngle,
        QudsGeoArc,
        QudsGeoBounds,
        QudsGeoCircle,
        QudsGeoCurve,
        QudsGeoLabel,
        QudsGeoLine,
        QudsGeoPoint,
        QudsGeoPolygon,
        QudsGeoPrimitive,
        QudsGeoRect,
        QudsGeoSegment,
        QudsGeoSprite,
        QudsGeoVector,
        QudsGeometrySceneOutput,
        QudsGraphEdge,
        QudsGraphNode,
        QudsGraphOutput,
        QudsHudBar3D,
        QudsHudLabel3D,
        QudsImageOutput,
        QudsInteractiveInput,
        QudsLight3D,
        QudsMatrixOutput,
        QudsMesh3D,
        QudsOutput,
        QudsParticle3D,
        QudsPlot2DOutput,
        QudsPlotAnnotation,
        QudsPlotSeries,
        QudsScatter3D,
        QudsSprite3D,
        QudsSurface3DOutput,
        QudsTableOutput,
        QudsTelemetryReading,
        QudsTextOutput,
        QudsVectorFieldArrow,
        QudsVectorFieldOutput,
        qudsLerpHexColor,
        qudsSampleGradientHex;
export 'src/interpreter/policy.dart'
    show
        QudsCallInterceptEvent,
        QudsCallInterceptor,
        QudsCapability,
        QudsExecutionPolicy,
        QudsInterceptDecision,
        QudsPermissionCallback,
        QudsPermissionDecision,
        QudsPermissionRequest,
        QudsStatementInterceptEvent,
        QudsStatementInterceptor;
export 'src/interpreter/profiler.dart'
    show QudsCallNode, QudsLineProfile, QudsProfiler;
export 'src/interpreter/deterministic_replay.dart'
    show
        QudsDeterministicController,
        QudsDeterministicRng,
        QudsReplayFrame,
        QudsReplayLog,
        QudsVirtualClock,
        buildQudsReplayModule;
export 'src/interpreter/session.dart'
    show QudsCheckpointInfo, QudsHotReloadResult, QudsRunResult, QudsSession;
export 'src/interpreter/signals_module.dart'
    show
        QudsComputed,
        QudsEffect,
        QudsSignal,
        QudsSignalGraph,
        QudsUiTreeDiff,
        buildQudsSignalsModule;
export 'src/interpreter/streams_module.dart'
    show QudsAsyncChannel, QudsLazyStream, buildQudsStreamsModule;
export 'src/interpreter/workers_module.dart'
    show QudsWorkerPool, buildQudsWorkersModule;
export 'src/interpreter/table_module.dart' show QudsTable, buildQudsTableModule;
export 'src/interpreter/shader_module.dart'
    show QudsProceduralTexture, buildQudsShaderModule;
export 'src/interpreter/capability_audit.dart'
    show
        QudsAuditEntry,
        QudsCapabilityAuditLog,
        QudsCapabilityLease,
        buildQudsAuditModule;
export 'src/interpreter/mcp_runtime.dart'
    show
        QudsMcpCallRecord,
        QudsMcpToolDescriptor,
        QudsMcpToolRegistry,
        buildQudsMcpModule;
export 'src/interpreter/stream_bridge.dart'
    show QudsStreamBridge, QudsStreamSample;
export 'src/interpreter/values.dart'
    show
        QudsCallContext,
        QudsCallable,
        QudsClass,
        QudsErrorEvent,
        QudsFieldHook,
        QudsFuture,
        QudsHostCallback,
        QudsInstance,
        QudsLoopContext,
        QudsMissing,
        QudsNamespace,
        QudsNativeFunction,
        QudsOptional,
        QudsOutputEvent,
        QudsOverloadSet,
        QudsPrintEvent,
        QudsRange,
        QudsRecord,
        QudsResult,
        QudsRuntimeEvent,
        QudsStepProgressEvent,
        QudsUserFunction,
        QudsWorkspaceEntry,
        qudsEquals,
        qudsFormatValue,
        qudsSummarizeValue,
        qudsTypeName;
export 'src/interpreter/ai_agent_runtime.dart'
    show
        QudsAiCodeActSandbox,
        QudsAiSkill,
        QudsAiToolCallAudit,
        QudsAiToolSpec,
        QudsCodeActResult,
        QudsCodeSafetyReport,
        QudsSkillTestCase,
        QudsSkillVerificationResult,
        QudsToolApprovalCallback;
export 'src/interpreter/mini_app_runtime.dart'
    show
        QudsCodePushUpdateResult,
        QudsMiniAppBundle,
        QudsMiniAppInstance,
        QudsMiniAppManifest,
        QudsSuperAppHost;
export 'src/interpreter/pen_module.dart' show buildQudsPenModule;
export 'src/interpreter/plugin_host.dart'
    show
        QudsPluginHookMode,
        QudsPluginHookResult,
        QudsPluginHost,
        QudsPluginInvocationRecord,
        QudsPluginManifest,
        QudsPluginMetrics;
export 'src/interpreter/report_engine.dart'
    show QudsCompiledReport, QudsReportEngine, QudsReportKpi;
export 'src/interpreter/ui_module.dart' show buildQudsUiModule;
export 'src/interpreter/viz_module.dart' show buildQudsVizModule;
export 'src/crypto/ed25519.dart'
    show
        QudsEd25519KeyPair,
        constantTimeBytesEqual,
        constantTimeStringEqual,
        decodeBase64UrlStrict,
        ed25519PublicKeyFromSeed,
        ed25519Sign,
        ed25519Verify,
        generateEd25519KeyPair,
        qudsSha256Bytes,
        qudsSha256Hex,
        secureRandomBase64Url,
        secureRandomBytes,
        secureRandomHex;
export 'src/interpreter/bytecode_optimizer.dart'
    show QudsBytecodeOptStats, QudsFnBytecodeOptimizer;
export 'src/interpreter/fn_bytecode_vm.dart'
    show
        QudsCompiledUserFn,
        QudsFnBytecodeCompiler,
        QudsFnBytecodeVm,
        QudsFnExceptionHandler,
        QudsFnOp,
        precompileQudsSourceFunctions;
export 'src/interpreter/typed_buffers.dart'
    show QudsTypedBuffer, QudsTypedBufferKind;
export 'src/interpreter/qbc_format.dart'
    show
        QbcBundle,
        QbcCodec,
        QbcDecodedBundle,
        QbcDecodedProgram,
        QbcException,
        QbcInspectInfo,
        QbcPayloadKind,
        QbcVerificationResult,
        QudsBytecodeVerifier;
export 'src/interpreter/qpkg_format.dart'
    show
        QpkgCodec,
        QpkgDecodeResult,
        QpkgException,
        QpkgInspectInfo,
        QpkgPackage;
export 'src/interpreter/platform_channel_shim.dart'
    show
        QudsChannelShimCatalog,
        QudsShimStorageOp,
        QudsShimmedPackageSpec,
        buildQudsChannelsModule;
export 'src/interpreter/runtime_module.dart'
    show
        QudsPermissionPromptCallback,
        QudsServiceIpcCallback,
        buildQudsRuntimeModule;
export 'src/interpreter/qapp_format.dart'
    show
        QappCodec,
        QappDecodeResult,
        QappException,
        QappInspectInfo,
        QappPackage,
        QudsAppManifest,
        QudsAppMode,
        QudsCompatibilityReport,
        QudsRestartPolicy,
        QudsRuntimeCompatibility,
        QudsRuntimeInfo,
        QudsRuntimeType;
export 'src/qapp_os_integration.dart'
    show
        QappOsIntegration,
        QudsAndroidShortcutSpec,
        encodePngAsMacIcns,
        encodePngAsWindowsIco,
        readPngDimensions;
export 'src/qapp_standalone_installer.dart'
    show
        QudsDesktopStandaloneInstaller,
        QudsStandaloneOsResult,
        QudsStandaloneOsStatus;
export 'src/codepush/codepush_protocol.dart'
    show
        QudsCodePushActivationMode,
        QudsCodePushCheckResponse,
        QudsCodePushDeltaPatch,
        QudsCodePushReleaseManifest,
        QudsCodePushRollout,
        QudsCodePushSlotStatus,
        QudsCodePushStorage,
        QudsCodePushTransport,
        QudsCodePushVersion,
        QudsMemoryCodePushStorage;
export 'src/codepush/codepush_client.dart'
    show
        QudsCodePushBootResult,
        QudsCodePushClient,
        QudsCodePushSlotInfo,
        QudsCodePushState,
        QudsCodePushSyncResult;
export 'src/interpreter/module_loader.dart' show QudsSharedCompileCache;
export 'src/interpreter/workspace.dart'
    show
        QudsCodePushResult,
        QudsWorkspace,
        QudsWorkspaceBatchChange,
        QudsWorkspaceBatchChangeListener,
        QudsWorkspaceChangeListener,
        QudsWorkspaceDependencyReport,
        QudsWorkspaceNode,
        QudsWorkspacePatch,
        QudsWorkspaceSnapshot,
        qudsContentFingerprint;
