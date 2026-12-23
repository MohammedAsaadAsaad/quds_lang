/// Non-blocking Dart `Isolate` worker entrypoint for the embedded Quds
/// interpreter (Dart VM & Flutter Mobile/Desktop).
///
/// Kept separate from `package:quds/interpreter.dart` so the core interpreter
/// remains 100% Web-compatible with zero `dart:isolate` or `dart:io` imports.
library quds.interpreter_isolate;

export 'src/interpreter/isolate_runner.dart'
    show
        QudsIsolateEvent,
        QudsIsolateHandle,
        QudsIsolateResult,
        QudsIsolateRunner;
export 'src/interpreter/qapp_isolated_runner.dart'
    show
        QappAuditHistoryHub,
        QappIsolatedResponse,
        QappIsolatedRunner,
        QappLifecycleEvent,
        QappLifecycleState,
        QappProcessRegistry,
        QappRunningProcessInfo,
        QappRuntimeLogEntry,
        QappRuntimeLogStore,
        attachPerAppWorkDirModules,
        exportQappFileDesktop,
        extractQappEntriesFromZipBytes,
        launchQappInSeparateDesktopWindow,
        openDirectoryInOsFileManager,
        pickQappFileDesktop,
        pickQappFilesDesktop;
export 'src/interpreter/host_capability_bridge.dart'
    show QappHostCapabilityBridge, QappPlatformCapabilityDelegate;
export 'src/crypto/qdata_backup.dart'
    show
        QudsAppDataExportItem,
        QudsBackupAppInfo,
        QudsBackupRestoreResult,
        QudsBackupSummary,
        QudsDataBackupCodec;
export 'src/interpreter/qapp_service_runner.dart'
    show
        QappPermissionRequestEvent,
        QappServiceInfo,
        QappServiceRegistry,
        QappServiceRunner,
        QudsOsAutostartHelper;
export 'src/qapp_pub_bundler.dart'
    show
        QappPubBundleResult,
        bundleQappPubDependencies,
        downloadAndConvertPubPackagesDirect,
        installSingleQappPubPackage;
export 'src/pub_registry_client.dart'
    show
        QudsPubCompatibilityTier,
        QudsPubHttpGetter,
        QudsPubPackageDetails,
        QudsPubRegistryClient,
        QudsPubSearchHit,
        QudsPubVersionInfo;
