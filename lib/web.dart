/// Pure-Dart platform-independent Quds Web Engine (zero `dart:io` / `dart:ffi`).
///
/// Exports the `.qhtml` transpiler, `.env` loader, `quds_web.yaml` config parser,
/// unified router, `quds:web` module, `QudsWebPlugin` contract, and `QudsWebEngine`.
library quds.web;

export 'src/web/env_loader.dart'
    show QudsEnvLoader, QudsEnvStore, isProtectedWebPath;
export 'src/web/live_runtime.dart' show injectQudsLiveScript, qudsLiveRuntimeJs;
export 'src/web/qhtml_formatter.dart' show formatQhtml;
export 'src/web/qhtml_lsp.dart'
    show isQhtmlFile, qhtmlCompletions, qhtmlDiagnostics, qhtmlHover;
export 'src/web/qhtml_transpiler.dart'
    show QudsQhtmlTranspiler, QudsTranspiledTemplate;
export 'src/web/web_config.dart'
    show
        QudsNativeFunctionSpec,
        QudsNativeLibrarySpec,
        QudsStartupMode,
        QudsWebConfig,
        QudsWebMode,
        QudsWebStartupConfig;
export 'src/web/web_engine.dart' show QudsWebCacheStats, QudsWebEngine;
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
export 'src/web/web_types.dart'
    show
        MemoryWebFileSource,
        QudsCacheDirective,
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
