/// Supported desktop operating systems for the Quds Installer.
enum DesktopOs { windows, macos, linux }

/// Verification status for a single prerequisite, tool, or editor.
enum CheckStatus { ready, warning, missing, optional }

/// Source used to install or activate the Quds CLI.
enum InstallSource { pubDev, localPath }

/// Prerequisite installation action suggested for the user's OS.
class PrerequisiteAction {
  const PrerequisiteAction({
    required this.titleAr,
    required this.titleEn,
    required this.command,
    required this.downloadUrl,
    this.executable,
    this.arguments = const [],
    this.canRunDirectly = false,
  });

  final String titleAr;
  final String titleEn;
  final String command;
  final String downloadUrl;
  final String? executable;
  final List<String> arguments;
  final bool canRunDirectly;
}

/// Result of inspecting a core prerequisite (Dart, Git, Flutter, Quds CLI, PATH).
class SystemCheckItem {
  const SystemCheckItem({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.status,
    required this.detailAr,
    required this.detailEn,
    this.version,
    this.latestVersion,
    this.updateAvailable = false,
    this.downloadUrl,
    this.path,
    this.requiredForQuds = false,
    this.action,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final CheckStatus status;
  final String detailAr;
  final String detailEn;
  final String? version;
  final String? latestVersion;
  final bool updateAvailable;
  final String? downloadUrl;
  final String? path;
  final bool requiredForQuds;
  final PrerequisiteAction? action;
}

/// Detection result for a supported code editor or IDE.
class EditorStatus {
  const EditorStatus({
    required this.id,
    required this.name,
    required this.category,
    required this.detected,
    required this.extensionInstalled,
    this.extensionVersion,
    this.cliPath,
  });

  final String id;
  final String name;
  final String category; // 'vscode', 'jetbrains', 'claude'
  final bool detected;
  final bool extensionInstalled;
  final String? extensionVersion;
  final String? cliPath;
}

/// Complete snapshot of the user's machine produced by the system analyzer.
class SystemReport {
  const SystemReport({
    required this.os,
    required this.osLabel,
    required this.homeDir,
    required this.pubCacheBin,
    required this.pubCacheBinOnPath,
    required this.dartCheck,
    required this.gitCheck,
    required this.flutterCheck,
    required this.qudsCheck,
    this.qwebCheck = const SystemCheckItem(
      id: 'qweb',
      nameAr: 'محرك الويب Quds Web (qweb)',
      nameEn: 'Quds Web CLI (qweb)',
      status: CheckStatus.missing,
      detailAr: 'سيُثبّت ويُعدّ مع Quds CLI تلقائياً.',
      detailEn: 'Will be installed and configured alongside Quds CLI.',
    ),
    this.qudsIdeCheck = const SystemCheckItem(
      id: 'quds_ide',
      nameAr: 'بيئة التطوير المتكاملة Quds IDE',
      nameEn: 'Quds IDE Desktop App',
      status: CheckStatus.optional,
      detailAr:
          'بيئة تطوير متكاملة لإنشاء تطبيقات وألعاب ومواقع قدس وإدارة حزم pub.dev وحزم .qapp.',
      detailEn:
          'Standalone Quds IDE with multi-folder projects, 4-tier pub.dev explorer, live preview & .qapp packager.',
    ),
    this.qudsPlayerCheck = const SystemCheckItem(
      id: 'quds_player',
      nameAr: 'مشغّل حزم قدس Quds Player (Runtime)',
      nameEn: 'Quds Player (.qapp Runtime)',
      status: CheckStatus.optional,
      detailAr:
          'مشغّل خفيف لحزم .qapp مع 28 صلاحية موحدة، خدمات خلفية، وطبقة توافق quds:channels.',
      detailEn:
          'Universal .qapp executable launcher with 28 capabilities, background services & quds:channels shims.',
    ),
    this.qudsControlCheck = const SystemCheckItem(
      id: 'quds_control',
      nameAr: 'تطبيق سطح المكتب Quds Web Control',
      nameEn: 'Quds Web Control Desktop App',
      status: CheckStatus.optional,
      detailAr: 'تطبيق إدارة سيرفرات قدس البعيدة (QR / Ed25519).',
      detailEn: 'Desktop control plane for remote qweb panel servers.',
    ),
    this.qudsStudioCheck = const SystemCheckItem(
      id: 'quds_studio',
      nameAr: 'استوديو قُدس التفاعلي Quds Studio (اختياري)',
      nameEn: 'Quds Studio Interactive IDE (Optional)',
      status: CheckStatus.optional,
      detailAr: 'بيئة تفاعلية لتجربة اللغة مع 72 لعبة و347 مثالاً (اختياري).',
      detailEn:
          'Interactive playground with 72 games & 347 examples to explore Quds (optional).',
    ),
    required this.legacyQudsLangActive,
    required this.editors,
    this.detectedLocalRepo,
    required this.scannedAt,
  });

  final DesktopOs os;
  final String osLabel;
  final String homeDir;
  final String pubCacheBin;
  final bool pubCacheBinOnPath;
  final SystemCheckItem dartCheck;
  final SystemCheckItem gitCheck;
  final SystemCheckItem flutterCheck;
  final SystemCheckItem qudsCheck;
  final SystemCheckItem qwebCheck;
  final SystemCheckItem qudsIdeCheck;
  final SystemCheckItem qudsPlayerCheck;
  final SystemCheckItem qudsControlCheck;
  final SystemCheckItem qudsStudioCheck;
  final bool legacyQudsLangActive;
  final List<EditorStatus> editors;
  final String? detectedLocalRepo;
  final DateTime scannedAt;

  List<SystemCheckItem> get coreChecks => [
        dartCheck,
        qudsCheck,
        qwebCheck,
        qudsIdeCheck,
        qudsPlayerCheck,
        qudsStudioCheck,
        qudsControlCheck,
        gitCheck,
        flutterCheck,
      ];

  bool get canInstallQuds => dartCheck.status == CheckStatus.ready;

  int get readyCount =>
      coreChecks.where((c) => c.status == CheckStatus.ready).length;

  int get missingRequiredCount => coreChecks
      .where((c) => c.requiredForQuds && c.status != CheckStatus.ready)
      .length;

  List<EditorStatus> get detectedEditors =>
      editors.where((e) => e.detected).toList();
}

/// User-selected installation configuration from Step 2.
class InstallPlan {
  const InstallPlan({
    required this.source,
    required this.qudsVersion,
    this.localRepoPath,
    required this.addToPath,
    required this.removeLegacyQudsLang,
    required this.installEditorSupport,
    required this.selectedEditorIds,
    required this.runVerification,
    this.setupQweb = true,
    this.configureQwebPanel = true,
    this.qwebPanelHost = '127.0.0.1',
    this.qwebPanelPort = 9090,
    this.qwebSitesRoot = '',
    this.qwebAdminUser = 'admin',
    this.installQudsIde = false,
    this.createIdeShortcut = true,
    this.installQudsPlayer = false,
    this.createPlayerShortcut = true,
    this.installQudsControl = false,
    this.createDesktopShortcut = true,
    this.installQudsStudio = false,
    this.createStudioShortcut = true,
    this.installAotCli = false,
  });

  final InstallSource source;
  final String qudsVersion;
  final String? localRepoPath;
  final bool addToPath;
  final bool removeLegacyQudsLang;
  final bool installEditorSupport;
  final Set<String> selectedEditorIds;
  final bool runVerification;

  /// Whether to verify/install `qweb` CLI and initialize Quds Web config.
  final bool setupQweb;

  /// Whether to initialize `~/.quds/web/panel`, sites root, and launcher scripts.
  final bool configureQwebPanel;

  /// Bind host written into `qweb.conf.json` / panel start script.
  final String qwebPanelHost;

  /// Bind port written into `qweb.conf.json` / panel start script.
  final int qwebPanelPort;

  /// Allowed sites root directory created & configured for `qweb panel`.
  final String qwebSitesRoot;

  /// Initial bootstrap admin username for `qweb panel`.
  final String qwebAdminUser;

  /// Whether to install the standalone Quds IDE desktop app.
  final bool installQudsIde;

  /// Whether to create OS launcher / Desktop / Start Menu shortcuts for Quds IDE.
  final bool createIdeShortcut;

  /// Whether to install the Quds Player (.qapp runtime launcher) desktop app.
  final bool installQudsPlayer;

  /// Whether to create OS launcher / `.qapp` file association shortcuts for Quds Player.
  final bool createPlayerShortcut;

  /// Whether to build/install the Quds Control desktop app on this machine.
  final bool installQudsControl;

  /// Whether to create OS launcher / Desktop / Start Menu shortcuts for Quds Control.
  final bool createDesktopShortcut;

  /// Whether to install the optional prebuilt Quds Studio interactive app.
  final bool installQudsStudio;

  /// Whether to create OS launcher / Desktop / Start Menu shortcuts for Quds Studio.
  final bool createStudioShortcut;

  /// Whether to install the native AOT-compiled `quds` CLI (~25ms startup) into `~/.quds/bin`.
  final bool installAotCli;
}

enum StepRunState { pending, running, done, warning, failed }

class InstallStepProgress {
  const InstallStepProgress({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.state,
    this.subtitle,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final StepRunState state;
  final String? subtitle;

  InstallStepProgress copyWith({StepRunState? state, String? subtitle}) =>
      InstallStepProgress(
        id: id,
        titleAr: titleAr,
        titleEn: titleEn,
        state: state ?? this.state,
        subtitle: subtitle ?? this.subtitle,
      );
}

enum LogLevel { info, command, success, warning, error }

class LogEntry {
  const LogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });

  final DateTime timestamp;
  final LogLevel level;
  final String message;
}
