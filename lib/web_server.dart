/// Full `dart:io` + `dart:ffi` Quds Web Server library.
///
/// Re-exports the pure-Dart [quds.web] engine and adds [QudsHttpServer],
/// [DirectoryWebFileSource], [QudsNativeFfiLoader], and project/plugin
/// scaffolding utilities.
library quds.web_server;

export 'web.dart';
export 'src/web/ffi_loader.dart' show QudsNativeFfiLoader;
export 'src/web/framework_cli.dart'
    show QudsFrameworkCli, QudsFrameworkCliResult, QudsFrameworkCommandInfo;
export 'src/web/io_server.dart' show DirectoryWebFileSource, QudsHttpServer;
export 'src/web/server_manager.dart'
    show
        QudsLiveServerStatus,
        QudsRunningServerRecord,
        QudsServerControlChannel,
        QudsWebServerRegistry;
export 'src/web/project_scaffold.dart'
    show
        QudsWebPluginAddResult,
        QudsWebPluginRemoveResult,
        addPubPluginToProject,
        discoverPluginFiles,
        generateAutoPluginRunner,
        parsePackageVersionSpec,
        removePubPluginFromProject,
        scaffoldQudsWebProject;
