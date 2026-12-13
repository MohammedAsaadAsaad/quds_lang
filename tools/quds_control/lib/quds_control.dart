/// Public barrel for embedding the full **Quds Web Control** plane
/// (`QudsControlHome`, local `qweb panel` controller, remote server pairing,
/// AppHost pools, smart web editor, package manager, and workspace sync)
/// inside Quds IDE or other Flutter hosts.
library;

export 'main.dart' show QudsControlApp, QudsControlHome;
export 'models/panel_node.dart';
export 'services/browser_launcher.dart'
    show
        openUrlInSystemBrowser,
        resolveBrowsableServerUrl,
        setAndroidWebForegroundService;
export 'services/local_panel_controller.dart'
    show
        QudsLocalPanelConfig,
        QudsLocalPanelController,
        QudsRemotePairingBundle,
        QudsRemoteWebUserCredential;
export 'services/local_workspace_service.dart'
    show LocalSyncMetadata, LocalWorkspaceDiff, LocalWorkspaceService;
export 'services/node_vault.dart' show QudsNodeVault;
export 'services/panel_api_client.dart' show QudsPanelApiClient;
export 'theme/quds_theme.dart'
    show QudsColors, buildQudsControlTheme, qudsMonoStyle;
