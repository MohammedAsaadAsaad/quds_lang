/// Pure-Dart platform-independent Quds Web Engine (zero `dart:io` / `dart:ffi`).
///
/// Exports the `.qhtml` transpiler, `.env` loader, `quds_web.yaml` config parser,
/// unified router, `quds:web` module, `QudsWebPlugin` contract, and `QudsWebEngine`.
library quds.web;

export 'src/web/background_jobs.dart'
    show
        QudsBackgroundJobHandler,
        QudsCronSchedule,
        QudsJobScheduler,
        QudsQueuedJob;
export 'src/web/env_loader.dart'
    show QudsEnvLoader, QudsEnvStore, isProtectedWebPath;
export 'src/web/live_runtime.dart' show injectQudsLiveScript, qudsLiveRuntimeJs;
export 'src/web/multipart_parser.dart'
    show
        QudsByteRange,
        QudsMultipartParser,
        QudsMultipartResult,
        QudsUploadedFile;
export 'src/web/openapi_generator.dart'
    show QudsApiEndpointDoc, QudsOpenApiGenerator;
export 'src/web/qhtml_formatter.dart' show formatQhtml;
export 'src/web/qhtml_lsp.dart'
    show isQhtmlFile, qhtmlCompletions, qhtmlDiagnostics, qhtmlHover;
export 'src/web/qhtml_transpiler.dart'
    show QudsQhtmlTranspiler, QudsTranspiledTemplate;
export 'src/web/realtime_hub.dart' show QudsHubConnection, QudsRealtimeHub;
export 'src/web/request_telemetry.dart'
    show QudsRequestTrace, QudsRequestTracer;
export 'src/web/rpc_bridge.dart'
    show QudsRpcFrameCodec, QudsRpcRegistry, QudsRpcUnaryHandler;
export 'src/web/service_container.dart'
    show
        QudsServiceContainer,
        QudsServiceDisposer,
        QudsServiceFactory,
        QudsServiceLifetime,
        QudsServiceScope;
export 'src/web/shared_store.dart'
    show
        MemorySharedStore,
        QudsCachedHttpOutput,
        QudsOutputCachePolicy,
        QudsSharedStore;
export 'src/web/web_auth.dart'
    show
        QudsAuthPolicyEvaluator,
        QudsAuthPolicyRegistry,
        QudsJwt,
        QudsJwtClaims;
export 'src/web/web_config.dart'
    show
        QudsNativeFunctionSpec,
        QudsNativeLibrarySpec,
        QudsStartupMode,
        QudsWebConfig,
        QudsWebMode,
        QudsWebStartupConfig;
export 'src/web/web_engine.dart' show QudsWebCacheStats, QudsWebEngine;
export 'src/web/web_i18n.dart' show QudsWebI18n;
export 'src/web/web_module.dart'
    show
        QudsExplicitRouteDef,
        QudsWebAbortSignal,
        QudsWebRouteRegistry,
        buildQudsWebModule,
        hashQudsPassword,
        verifyQudsPassword;
export 'src/web/web_plugin.dart' show QudsWebPlugin;
export 'src/web/web_router.dart'
    show QudsFileMatchKind, QudsFileRouteMatch, QudsWebRouter;
export 'src/web/web_test_client.dart' show QudsTestResponse, QudsWebTestClient;
export 'src/web/web_types.dart'
    show
        MemoryWebFileSource,
        QudsCacheDirective,
        QudsFileStreamSpec,
        QudsSessionStore,
        QudsWebCookie,
        QudsWebEventBus,
        QudsWebFileEntry,
        QudsWebFileSource,
        QudsWebRealtimeEvent,
        QudsWebRealtimeKind,
        QudsWebRealtimeSpec,
        QudsWebRequest,
        QudsWebResponse,
        QudsWebSessionData,
        escapeHtml,
        fnv1aBytesHex,
        fnv1aHex;
export 'src/web/web_validation.dart'
    show QudsProblemDetails, QudsSchemaValidator, QudsValidationResult;
