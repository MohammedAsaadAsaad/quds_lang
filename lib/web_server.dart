/// Full `dart:io` + `dart:ffi` Quds Web Server library.
///
/// Re-exports the pure-Dart [quds.web] engine and adds [QudsHttpServer],
/// [DirectoryWebFileSource], [QudsNativeFfiLoader], and project/plugin
/// scaffolding utilities.
library quds.web_server;

export 'web.dart';
export 'src/web/ffi_loader.dart' show QudsNativeFfiLoader;
export 'src/web/framework_cli.dart'
    show
        QudsFrameworkCli,
        QudsFrameworkCliResult,
        QudsFrameworkCommandInfo,
        QudsFrameworkProjectScaffoldResult;
export 'src/web/framework_manifest.dart'
    show
        QudsFrameworkManifest,
        QudsFrameworkRegistry,
        QudsInstalledFrameworkRecord,
        qudsReservedFrameworkCliNames;
export 'src/web/edge_gateway.dart'
    show
        QudsEdgeGateway,
        QudsGatewayClient,
        QudsGatewayRuntimeRecord,
        QudsSiteWorkerHandle,
        QudsSiteWorkerLauncher;
export 'src/web/host_catalog.dart'
    show
        QudsAppPoolConfig,
        QudsHostCatalog,
        QudsRewriteRule,
        QudsRewriteType,
        QudsSiteBinding,
        QudsSiteDefinition,
        QudsSiteIpFilter,
        QudsSiteState,
        QudsVirtualDir;
export 'src/web/file_shared_store.dart' show FileSharedStore;
export 'src/web/host_cli.dart' show runQudsWebHostCli, runQudsWebTestRunner;
export 'src/web/io_server.dart' show DirectoryWebFileSource, QudsHttpServer;
export 'src/web/server_manager.dart'
    show
        QudsLiveServerStatus,
        QudsRunningServerRecord,
        QudsServerControlChannel,
        QudsWebServerRegistry;
export 'src/web/service_exporter.dart'
    show
        QudsExportedServiceFile,
        QudsServiceExporter,
        QudsServiceTarget,
        QudsWebConfigMode;
export 'src/web/panel_crypto.dart'
    show
        QudsEd25519KeyPair,
        base32Decode,
        base32Encode,
        buildDeviceRequestCanonical,
        computeHotp,
        computeTotp,
        constantTimeBytesEqual,
        constantTimeStringEqual,
        decodeBase64UrlStrict,
        ed25519PublicKeyFromSeed,
        ed25519Sign,
        ed25519Verify,
        generateEd25519KeyPair,
        generateStrongPassword,
        generateTotpSecret,
        hashPanelPassword,
        panelSha256Hex,
        pbkdf2HmacSha256,
        signDeviceRequestHeaders,
        totpProvisioningUri,
        verifyDeviceRequestSignature,
        verifyPanelPassword,
        verifyTotp;
export 'src/web/panel_file_service.dart'
    show QudsPanelFileException, QudsPanelFileService;
export 'src/web/panel_host_info.dart'
    show QudsHostSpecs, QudsHostSpecsCollector;
export 'src/web/panel_server.dart'
    show QudsPanelPrincipal, QudsPanelServer, QudsPanelServerStarter;
export 'src/web/panel_store.dart'
    show
        QudsIpAllowlist,
        QudsPanelAuditEntry,
        QudsPanelDevice,
        QudsPanelPairingChallenge,
        QudsPanelRole,
        QudsPanelSession,
        QudsPanelSiteProfile,
        QudsPanelStore,
        QudsPanelUser;
export 'src/web/project_scaffold.dart'
    show
        QudsWebPluginAddResult,
        QudsWebPluginRemoveResult,
        addNativeLibraryToProjectConfig,
        addPubPluginToProject,
        discoverPluginFiles,
        generateAutoCraftRunner,
        generateAutoPluginRunner,
        parsePackageVersionSpec,
        removePubPluginFromProject,
        resolveFrameworkDirForProject,
        scaffoldQudsWebProject,
        syncFrameworkDependenciesToProject;
export 'src/web/codepush_server.dart'
    show QudsCodePushServer, QudsFileCodePushStorage, QudsHttpCodePushTransport;
export 'src/web/edge_workers.dart'
    show
        QudsEdgeWorkerRuntime,
        QudsEdgeWorkerServer,
        QudsWorkerKvNamespace,
        QudsWorkerQuota,
        QudsWorkerRequest,
        QudsWorkerResponse,
        QudsWorkerTelemetry;
export 'src/web/startup_runner.dart'
    show
        QudsStartupRunResult,
        QudsStartupState,
        QudsStartupStepResult,
        QudsWebStartupRunner;
