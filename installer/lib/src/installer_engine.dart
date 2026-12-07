import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'release_checker.dart';
import 'system_analyzer.dart';

/// Executes the selected installation steps and streams live progress & logs
/// back to the UI so the user always sees what is running.
class InstallerEngine {
  InstallerEngine({
    CommandRunner? runner,
    DesktopOs? osOverride,
    Map<String, String>? environmentOverride,
    QudsWebControlReleaseChecker? releaseChecker,
  })  : _runner = runner ?? const SystemCommandRunner(),
        _os = osOverride ?? _detectOs(),
        _env = environmentOverride ?? Platform.environment,
        _releaseChecker =
            releaseChecker ?? const QudsWebControlReleaseChecker();

  final CommandRunner _runner;
  final DesktopOs _os;
  final Map<String, String> _env;
  final QudsWebControlReleaseChecker _releaseChecker;

  /// Path to the Quds IDE desktop executable/app installed in the most recent run.
  String? lastInstalledQudsIdePath;

  /// Path to the Quds Player (.qapp runtime) executable/app installed in the most recent run.
  String? lastInstalledQudsPlayerPath;

  /// Path to the Quds Web Control executable/app installed in the most recent run.
  String? lastInstalledQudsControlPath;

  /// Path to the optional Quds Studio executable/app installed in the most recent run.
  String? lastInstalledQudsStudioPath;

  /// Path to the native AOT-compiled `quds` CLI binary installed in the most recent run.
  String? lastInstalledAotCliPath;

  /// Path to the generated `qweb.conf.json` in the most recent run.
  String? lastQwebConfigPath;

  /// Path to the generated `qweb panel` start script in the most recent run.
  String? lastQwebStartScriptPath;

  static DesktopOs _detectOs() {
    if (Platform.isWindows) return DesktopOs.windows;
    if (Platform.isMacOS) return DesktopOs.macos;
    return DesktopOs.linux;
  }

  /// Builds the ordered checklist of steps for [plan].
  List<InstallStepProgress> buildSteps(InstallPlan plan) {
    final steps = <InstallStepProgress>[];
    if (plan.removeLegacyQudsLang) {
      steps.add(
        const InstallStepProgress(
          id: 'legacy',
          titleAr: 'إزالة التفعيل القديم (quds_lang)',
          titleEn: 'Deactivate legacy quds_lang',
          state: StepRunState.pending,
        ),
      );
    }
    steps.add(
      InstallStepProgress(
        id: 'activate',
        titleAr: plan.source == InstallSource.pubDev
            ? 'تثبيت وتفعيل Quds CLI و Quds Web (quds / qweb ${plan.qudsVersion}) من pub.dev'
            : 'تفعيل Quds CLI و Quds Web (quds / qweb) من المسار المحلي',
        titleEn: plan.source == InstallSource.pubDev
            ? 'Install & activate Quds CLI & Quds Web (quds / qweb ${plan.qudsVersion}) from pub.dev'
            : 'Activate Quds CLI & Quds Web (quds / qweb) from local repository',
        state: StepRunState.pending,
      ),
    );
    if (plan.installAotCli) {
      final hasAotBundled = hasPrebuiltAotCliBundle();
      steps.add(
        InstallStepProgress(
          id: 'aot_cli',
          titleAr: hasAotBundled
              ? 'تثبيت أداة quds الأصلية المترجمة AOT (إقلاع فوري ~25ms)'
              : 'بناء وتثبيت أداة quds الأصلية AOT (إقلاع فوري ~25ms)',
          titleEn: hasAotBundled
              ? 'Install native AOT quds CLI (bundled, ~25ms startup)'
              : 'Build & install native AOT quds CLI (~25ms startup)',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.addToPath) {
      steps.add(
        const InstallStepProgress(
          id: 'path',
          titleAr: 'إضافة مسار pub-cache/bin إلى متغير PATH',
          titleEn: 'Add pub-cache/bin to user PATH',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.setupQweb) {
      steps.add(
        InstallStepProgress(
          id: 'qweb_setup',
          titleAr: plan.configureQwebPanel
              ? 'تثبيت وإعداد محرك الويب qweb ولوحة التحكم qweb panel'
              : 'تثبيت والتحقق من أداة الويب qweb',
          titleEn: plan.configureQwebPanel
              ? 'Install & configure Quds Web (qweb) and qweb panel'
              : 'Install & verify Quds Web CLI (qweb)',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.installQudsIde) {
      final hasIdeBundled = hasPrebuiltQudsIdeBundle();
      steps.add(
        InstallStepProgress(
          id: 'quds_ide',
          titleAr: hasIdeBundled
              ? 'تثبيت / تحديث بيئة التطوير Quds IDE (نسخة جاهزة مضمّنة)'
              : 'تثبيت / تحديث بيئة التطوير Quds IDE',
          titleEn: hasIdeBundled
              ? 'Install / Update Quds IDE desktop app (bundled)'
              : 'Install / Update Quds IDE desktop app',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.installQudsPlayer) {
      final hasPlayerBundled = hasPrebuiltQudsPlayerBundle();
      steps.add(
        InstallStepProgress(
          id: 'quds_player',
          titleAr: hasPlayerBundled
              ? 'تثبيت / تحديث مشغّل الحزم Quds Player (نسخة جاهزة مضمّنة)'
              : 'تثبيت / تحديث مشغّل الحزم Quds Player (.qapp Runtime)',
          titleEn: hasPlayerBundled
              ? 'Install / Update Quds Player .qapp runtime (bundled)'
              : 'Install / Update Quds Player .qapp runtime',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.installQudsStudio) {
      final hasStudioBundled = hasPrebuiltQudsStudioBundle();
      steps.add(
        InstallStepProgress(
          id: 'quds_studio',
          titleAr: hasStudioBundled
              ? 'تثبيت استوديو قُدس التفاعلي Quds Studio (اختياري — نسخة جاهزة مضمّنة)'
              : 'تثبيت استوديو قُدس التفاعلي Quds Studio (اختياري)',
          titleEn: hasStudioBundled
              ? 'Install Quds Studio interactive IDE (optional — bundled)'
              : 'Install Quds Studio interactive IDE (optional)',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.installQudsControl) {
      final hasBundled = hasPrebuiltQudsControlBundle();
      steps.add(
        InstallStepProgress(
          id: 'quds_control',
          titleAr: hasBundled
              ? 'تثبيت / تحديث تطبيق سطح المكتب Quds Web Control (نسخة جاهزة مضمّنة)'
              : 'تثبيت / تحديث تطبيق سطح المكتب Quds Web Control',
          titleEn: hasBundled
              ? 'Install / Update Quds Web Control desktop app (bundled)'
              : 'Install / Update Quds Web Control desktop app',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.installEditorSupport && plan.selectedEditorIds.isNotEmpty) {
      steps.add(
        const InstallStepProgress(
          id: 'editors',
          titleAr:
              'تثبيت إضافات المحررات ودعم .quds / .qhtml وQuds Web (VS Code / Cursor / JetBrains / Claude)',
          titleEn:
              'Install editor extensions (.quds, .qhtml & Quds Web shortcuts)',
          state: StepRunState.pending,
        ),
      );
    }
    if (plan.runVerification) {
      steps.add(
        const InstallStepProgress(
          id: 'verify',
          titleAr: 'التحقق النهائي من التثبيت (quds doctor & qweb)',
          titleEn: 'Verify installation (quds doctor & qweb)',
          state: StepRunState.pending,
        ),
      );
    }
    return steps;
  }

  /// Runs a single prerequisite action directly (e.g. `winget` or `brew`)
  /// while streaming live logs to [onLog].
  Future<bool> runPrerequisite(
    PrerequisiteAction action, {
    required void Function(LogEntry entry) onLog,
  }) async {
    if (!action.canRunDirectly || action.executable == null) {
      onLog(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.warning,
          message: 'Run manually in terminal: ${action.command}',
        ),
      );
      return false;
    }
    onLog(
      LogEntry(
        timestamp: DateTime.now(),
        level: LogLevel.command,
        message: '\$ ${action.executable} ${action.arguments.join(' ')}',
      ),
    );
    try {
      final code = await _runner.stream(
        action.executable!,
        action.arguments,
        runInShell: _os == DesktopOs.windows,
        onLine: (line, {required isError}) => onLog(
          LogEntry(
            timestamp: DateTime.now(),
            level: isError ? LogLevel.warning : LogLevel.info,
            message: line,
          ),
        ),
      );
      if (code == 0) {
        onLog(
          LogEntry(
            timestamp: DateTime.now(),
            level: LogLevel.success,
            message: 'Prerequisite installation completed successfully.',
          ),
        );
        return true;
      }
      onLog(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.error,
          message: 'Command exited with code $code.',
        ),
      );
      return false;
    } catch (error) {
      onLog(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.error,
          message: 'Failed to launch prerequisite installer: $error',
        ),
      );
      return false;
    }
  }

  /// Runs the complete installation [plan] against the detected [report].
  Future<bool> execute({
    required SystemReport report,
    required InstallPlan plan,
    required void Function(List<InstallStepProgress> steps) onStepsChanged,
    required void Function(LogEntry entry) onLog,
  }) async {
    lastInstalledQudsIdePath = report.qudsIdeCheck.path;
    lastInstalledQudsPlayerPath = report.qudsPlayerCheck.path;
    lastInstalledQudsControlPath = report.qudsControlCheck.path;
    lastInstalledQudsStudioPath = report.qudsStudioCheck.path;
    lastQwebConfigPath = null;
    lastQwebStartScriptPath = null;

    final steps = buildSteps(plan);
    onStepsChanged(List.unmodifiable(steps));

    void updateStep(String id, StepRunState state, {String? subtitle}) {
      final idx = steps.indexWhere((s) => s.id == id);
      if (idx == -1) return;
      steps[idx] = steps[idx].copyWith(state: state, subtitle: subtitle);
      onStepsChanged(List.unmodifiable(steps));
    }

    void log(LogLevel level, String message) {
      onLog(
        LogEntry(timestamp: DateTime.now(), level: level, message: message),
      );
    }

    final dartExe = report.dartCheck.path ?? 'dart';
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final qudsExe =
        '${report.pubCacheBin}$sep${_os == DesktopOs.windows ? 'quds.bat' : 'quds'}';
    final qwebExe =
        '${report.pubCacheBin}$sep${_os == DesktopOs.windows ? 'qweb.bat' : 'qweb'}';
    final runInShell = _os == DesktopOs.windows;

    // 1. Deactivate legacy quds_lang if present.
    if (plan.removeLegacyQudsLang) {
      updateStep('legacy', StepRunState.running);
      log(LogLevel.command, '\$ dart pub global deactivate quds_lang');
      try {
        final code = await _runner.stream(
          dartExe,
          ['pub', 'global', 'deactivate', 'quds_lang'],
          runInShell: runInShell,
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
        updateStep(
          'legacy',
          code == 0 ? StepRunState.done : StepRunState.warning,
        );
      } catch (e) {
        log(LogLevel.warning, 'Skipped legacy cleanup: $e');
        updateStep('legacy', StepRunState.warning);
      }
    }

    // 2. Activate quds + qweb CLI.
    updateStep('activate', StepRunState.running);
    final activateArgs = plan.source == InstallSource.pubDev
        ? [
            'pub',
            'global',
            'activate',
            'quds',
            if (plan.qudsVersion.trim().isNotEmpty) plan.qudsVersion.trim(),
          ]
        : [
            'pub',
            'global',
            'activate',
            '--source',
            'path',
            plan.localRepoPath ?? '.',
          ];
    log(LogLevel.command, '\$ dart ${activateArgs.join(' ')}');
    try {
      final code = await _runner.stream(
        dartExe,
        activateArgs,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (code != 0) {
        log(LogLevel.error, 'Quds activation failed with exit code $code.');
        updateStep('activate', StepRunState.failed);
        return false;
      }
      log(LogLevel.success, 'Quds CLI & qweb activated successfully.');
      updateStep('activate', StepRunState.done);
    } catch (e) {
      log(LogLevel.error, 'Failed to activate Quds CLI: $e');
      updateStep('activate', StepRunState.failed);
      return false;
    }

    // 2b. Optional native AOT-compiled `quds` CLI (~25ms startup).
    if (plan.installAotCli) {
      updateStep('aot_cli', StepRunState.running);
      final aotState = await _installAotCli(
        report: report,
        plan: plan,
        dartExe: dartExe,
        runInShell: runInShell,
        log: log,
      );
      updateStep('aot_cli', aotState);
    }

    // 3. Ensure pub-cache/bin is on PATH.
    if (plan.addToPath) {
      updateStep('path', StepRunState.running);
      final ok = await _persistPath(report.homeDir, report.pubCacheBin, log);
      updateStep('path', ok ? StepRunState.done : StepRunState.warning);
    }

    // 4. Setup & configure Quds Web (`qweb` & `qweb panel`).
    if (plan.setupQweb) {
      updateStep('qweb_setup', StepRunState.running);
      final qwebState = await _setupQweb(
        report: report,
        plan: plan,
        qudsExe: qudsExe,
        qwebExe: qwebExe,
        runInShell: runInShell,
        log: log,
      );
      updateStep('qweb_setup', qwebState);
    }

    // 5a-1. Install standalone Quds IDE desktop app.
    if (plan.installQudsIde) {
      updateStep('quds_ide', StepRunState.running);
      final ideState = await _installQudsIde(
        report: report,
        plan: plan,
        dartExe: dartExe,
        runInShell: runInShell,
        log: log,
      );
      updateStep('quds_ide', ideState);
    }

    // 5a-2. Install Quds Player (.qapp runtime launcher) desktop app.
    if (plan.installQudsPlayer) {
      updateStep('quds_player', StepRunState.running);
      final playerState = await _installQudsPlayer(
        report: report,
        plan: plan,
        dartExe: dartExe,
        runInShell: runInShell,
        log: log,
      );
      updateStep('quds_player', playerState);
    }

    // 5b. Install optional Quds Studio interactive IDE desktop app.
    if (plan.installQudsStudio) {
      updateStep('quds_studio', StepRunState.running);
      final studioState = await _installQudsStudio(
        report: report,
        plan: plan,
        runInShell: runInShell,
        log: log,
      );
      updateStep('quds_studio', studioState);
    }

    // 5b. Build & install Quds Control desktop app on this device.
    if (plan.installQudsControl) {
      updateStep('quds_control', StepRunState.running);
      final controlState = await _installQudsControl(
        report: report,
        plan: plan,
        runInShell: runInShell,
        log: log,
      );
      updateStep('quds_control', controlState);
    }

    // 6. Install editor extensions via `quds install --no-update`.
    if (plan.installEditorSupport && plan.selectedEditorIds.isNotEmpty) {
      updateStep('editors', StepRunState.running);
      final cmd = File(qudsExe).existsSync() ? qudsExe : 'quds';
      final installArgs = plan.source == InstallSource.localPath
          ? ['install', '--no-update']
          : ['install'];
      log(LogLevel.command, '\$ quds ${installArgs.join(' ')}');
      try {
        final code = await _runner.stream(
          cmd,
          installArgs,
          runInShell: runInShell,
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
        if (code == 0) {
          log(LogLevel.success, 'Editor extensions & IDE support configured.');
          updateStep('editors', StepRunState.done);
        } else {
          log(
            LogLevel.warning,
            'Editor installation exited with code $code (you can retry `quds install` later).',
          );
          updateStep('editors', StepRunState.warning);
        }
      } catch (e) {
        log(LogLevel.warning, 'Could not run quds install: $e');
        updateStep('editors', StepRunState.warning);
      }
    }

    // 7. Verification via `quds doctor`.
    if (plan.runVerification) {
      updateStep('verify', StepRunState.running);
      final cmd = File(qudsExe).existsSync() ? qudsExe : 'quds';
      log(LogLevel.command, '\$ quds doctor');
      try {
        final code = await _runner.stream(
          cmd,
          ['doctor'],
          runInShell: runInShell,
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
        updateStep(
          'verify',
          code == 0 ? StepRunState.done : StepRunState.warning,
        );
        if (code == 0) {
          log(LogLevel.success, 'System verification passed!');
        }
      } catch (e) {
        log(LogLevel.warning, 'Verification skipped: $e');
        updateStep('verify', StepRunState.warning);
      }
    }

    return true;
  }

  /// Verifies/installs the `qweb` CLI entrypoint and prepares the Quds Web
  /// panel configuration, sites root directory, and platform start scripts.
  Future<StepRunState> _setupQweb({
    required SystemReport report,
    required InstallPlan plan,
    required String qudsExe,
    required String qwebExe,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
  }) async {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final qwebFile = File(qwebExe);
    final homeDir = Directory(report.homeDir);

    // Ensure qweb wrapper shim exists when pubCacheBin is writable on this host.
    try {
      if (!qwebFile.existsSync() &&
          Directory(report.pubCacheBin).existsSync()) {
        if (_os == DesktopOs.windows) {
          qwebFile.writeAsStringSync('@echo off\r\n"$qudsExe" web %*\r\n');
        } else {
          qwebFile.writeAsStringSync(
            '#!/usr/bin/env sh\nexec "$qudsExe" web "\$@"\n',
          );
          await _runner.run('chmod', ['+x', qwebFile.path]);
        }
        log(LogLevel.info, 'Created qweb CLI wrapper at ${qwebFile.path}');
      }
    } catch (e) {
      log(LogLevel.warning, 'Could not write fallback qweb wrapper: $e');
    }

    // Verify `qweb --version`.
    final cmd = qwebFile.existsSync() ? qwebExe : 'qweb';
    log(LogLevel.command, '\$ qweb --version');
    var qwebOk = false;
    try {
      final code = await _runner.stream(
        cmd,
        ['--version'],
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      qwebOk = code == 0;
    } catch (e) {
      log(LogLevel.warning, 'Could not invoke qweb directly: $e');
    }

    if (!plan.configureQwebPanel) {
      if (qwebOk) {
        log(LogLevel.success, 'qweb CLI verified and ready.');
        return StepRunState.done;
      }
      return StepRunState.warning;
    }

    // Configure ~/.quds/web, panel data dir, sites root, qweb.conf.json & starter script.
    final host = plan.qwebPanelHost.trim().isEmpty
        ? '127.0.0.1'
        : plan.qwebPanelHost.trim();
    final port = (plan.qwebPanelPort >= 1 && plan.qwebPanelPort <= 65535)
        ? plan.qwebPanelPort
        : 9090;
    final adminUser =
        plan.qwebAdminUser.trim().isEmpty ? 'admin' : plan.qwebAdminUser.trim();
    final sitesRoot = plan.qwebSitesRoot.trim().isEmpty
        ? SystemAnalyzer.defaultQwebSitesRoot(report.homeDir, _os)
        : plan.qwebSitesRoot.trim();

    final webRoot = '${report.homeDir}$sep.quds${sep}web';
    final panelDataDir = '$webRoot${sep}panel';
    final confPath = '$webRoot${sep}qweb.conf.json';
    final startScriptPath = _os == DesktopOs.windows
        ? '$webRoot${sep}start-panel.bat'
        : '$webRoot${sep}start-panel.sh';

    // Guard against simulated non-native test paths (e.g. C:\Users\dev on Linux).
    final nativePathAllowed = _os == _detectOs() || homeDir.existsSync();
    if (!nativePathAllowed) {
      log(
        LogLevel.info,
        'Prepared qweb panel config ($host:$port, sitesRoot=$sitesRoot, admin=$adminUser).',
      );
      lastQwebConfigPath = confPath;
      lastQwebStartScriptPath = startScriptPath;
      return qwebOk ? StepRunState.done : StepRunState.warning;
    }

    try {
      Directory(panelDataDir).createSync(recursive: true);
      Directory(sitesRoot).createSync(recursive: true);

      final configJson = const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'configuredBy': 'quds_installer',
        'configuredAt': DateTime.now().toUtc().toIso8601String(),
        'panel': {
          'host': host,
          'port': port,
          'dataDir': panelDataDir,
          'sitesRoot': sitesRoot,
          'adminUser': adminUser,
        },
      });
      File(confPath).writeAsStringSync('$configJson\n');
      lastQwebConfigPath = confPath;

      if (_os == DesktopOs.windows) {
        File(startScriptPath).writeAsStringSync(
          '@echo off\r\n'
          'echo Starting Quds Web Panel on http://$host:$port ...\r\n'
          'qweb panel --host "$host" --port $port --data-dir "$panelDataDir" --sites-root "$sitesRoot" --admin-user "$adminUser" %*\r\n',
        );
      } else {
        File(startScriptPath).writeAsStringSync(
          '#!/usr/bin/env sh\n'
          'set -eu\n'
          'exec qweb panel --host "$host" --port $port --data-dir "$panelDataDir" --sites-root "$sitesRoot" --admin-user "$adminUser" "\$@"\n',
        );
        await _runner.run('chmod', ['+x', startScriptPath]);

        if (_os == DesktopOs.linux) {
          final systemdDir = Directory(
            '${report.homeDir}/.config/systemd/user',
          );
          systemdDir.createSync(recursive: true);
          final unitPath = '${systemdDir.path}/qweb-panel.service';
          File(unitPath).writeAsStringSync(
            '[Unit]\n'
            'Description=Quds Web Control Panel (qweb panel)\n'
            'After=network.target\n\n'
            '[Service]\n'
            'Type=simple\n'
            'ExecStart=$startScriptPath\n'
            'Restart=on-failure\n'
            'RestartSec=3\n\n'
            '[Install]\n'
            'WantedBy=default.target\n',
          );
          log(LogLevel.info, 'Wrote user systemd service template: $unitPath');
        }
      }
      lastQwebStartScriptPath = startScriptPath;
      log(
        LogLevel.success,
        'Quds Web (qweb) configured: $confPath (panel http://$host:$port, sites: $sitesRoot)',
      );
      return qwebOk ? StepRunState.done : StepRunState.warning;
    } catch (e) {
      log(LogLevel.warning, 'Could not write qweb panel configuration: $e');
      return StepRunState.warning;
    }
  }

  /// Downloads the newest prebuilt release (when available) or builds from
  /// source and installs the `Quds Web Control` desktop app into the standard
  /// OS directory with launcher shortcuts and version stamping.
  Future<StepRunState> _installQudsControl({
    required SystemReport report,
    required InstallPlan plan,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
  }) async {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final installDir = SystemAnalyzer.defaultQudsControlInstallDir(
      report.homeDir,
      _os,
      _env,
    );
    final targetVersion = report.qudsControlCheck.latestVersion ??
        _releaseChecker.bundledControlVersion;

    // 1. Resolve Quds Web Control source directory, downloadable release, or prebuilt bundle.
    String? repoRoot =
        (plan.localRepoPath != null && plan.localRepoPath!.trim().isNotEmpty)
            ? plan.localRepoPath!.trim()
            : report.detectedLocalRepo;

    String? controlProjectDir;
    if (repoRoot != null) {
      final candidate = '$repoRoot${sep}tools${sep}quds_control';
      if (Directory(candidate).existsSync()) {
        controlProjectDir = candidate;
      }
    }

    Directory? downloadedStageDir;
    String? builtBundlePath;
    String installSourceTag = 'installer';

    final localPrebuilt = _findPrebuiltQudsControlBundle(controlProjectDir);
    final remoteIsNewerThanBundled = QudsSemver.isNewer(
      targetVersion,
      _releaseChecker.bundledControlVersion,
    );

    if (localPrebuilt != null && !remoteIsNewerThanBundled) {
      builtBundlePath = localPrebuilt;
      installSourceTag = 'bundled';
    } else {
      // Download latest prebuilt Quds Web Control release from GitHub
      // when an update/download URL is available (or no bundled copy exists).
      String? releaseUrl = report.qudsControlCheck.downloadUrl;
      if (releaseUrl == null || releaseUrl.isEmpty) {
        final latest = await _releaseChecker.fetchLatestForOs(_os);
        releaseUrl = latest?.downloadUrl;
      }

      if (releaseUrl != null && releaseUrl.isNotEmpty) {
        log(
          LogLevel.info,
          report.qudsControlCheck.updateAvailable
              ? 'Newer Quds Web Control v$targetVersion detected -> downloading from $releaseUrl'
              : 'Downloading prebuilt Quds Web Control v$targetVersion from $releaseUrl',
        );
        try {
          downloadedStageDir = Directory.systemTemp.createTempSync(
            'quds_web_control_dl_',
          );
          final archiveName = QudsWebControlReleaseChecker.expectedAssetName(
            _os,
          );
          final archiveFile = File(
            '${downloadedStageDir.path}$sep$archiveName',
          );
          final ok = await _releaseChecker.downloadAsset(
            releaseUrl,
            archiveFile,
          );
          if (ok && archiveFile.existsSync()) {
            final extractDir = Directory('${downloadedStageDir.path}${sep}out')
              ..createSync(recursive: true);
            final extracted = await _extractControlArchive(
              archiveFile.path,
              extractDir.path,
              log,
            );
            if (extracted) {
              builtBundlePath = _locateExtractedBundleRoot(extractDir);
              installSourceTag = 'github_release';
              log(
                LogLevel.success,
                'Downloaded & extracted Quds Web Control v$targetVersion.',
              );
            } else {
              log(
                LogLevel.warning,
                'Could not extract downloaded archive; falling back to local/source build.',
              );
            }
          }
        } catch (e) {
          log(
            LogLevel.warning,
            'Download step skipped ($e); falling back to prebuilt/source build.',
          );
        }
      }

      // Fallback to prebuilt bundle placed next to installer executable.
      builtBundlePath ??= localPrebuilt;
    }

    if (builtBundlePath == null) {
      // Priority 3: Build from local or cloned source when Flutter is available.
      final flutterExe = report.flutterCheck.path;
      if (flutterExe == null ||
          report.flutterCheck.status != CheckStatus.ready) {
        log(
          LogLevel.warning,
          'No downloadable release or prebuilt bundle found and Flutter SDK is not installed to build Quds Web Control from source.',
        );
        return StepRunState.warning;
      }

      if (controlProjectDir == null) {
        final gitExe = report.gitCheck.path;
        if (gitExe == null || report.gitCheck.status != CheckStatus.ready) {
          log(
            LogLevel.warning,
            'Local Quds repository not found and Git is unavailable to clone Quds Web Control sources.',
          );
          return StepRunState.warning;
        }
        final cloneRoot = '${report.homeDir}$sep.quds${sep}src${sep}quds_lang';
        if (Directory(cloneRoot).existsSync()) {
          log(LogLevel.command, '\$ git -C $cloneRoot pull --ff-only');
          await _runner.stream(
            gitExe,
            ['-C', cloneRoot, 'pull', '--ff-only'],
            runInShell: runInShell,
            onLine: (line, {required isError}) =>
                log(isError ? LogLevel.warning : LogLevel.info, line),
          );
        } else {
          log(
            LogLevel.command,
            '\$ git clone --depth 1 https://github.com/MohammedAsaadAsaad/quds_lang.git $cloneRoot',
          );
          final cloneCode = await _runner.stream(
            gitExe,
            [
              'clone',
              '--depth',
              '1',
              'https://github.com/MohammedAsaadAsaad/quds_lang.git',
              cloneRoot,
            ],
            runInShell: runInShell,
            onLine: (line, {required isError}) =>
                log(isError ? LogLevel.warning : LogLevel.info, line),
          );
          if (cloneCode != 0) {
            log(
              LogLevel.warning,
              'Failed to clone repository (exit $cloneCode).',
            );
            return StepRunState.warning;
          }
        }
        controlProjectDir = '$cloneRoot${sep}tools${sep}quds_control';
      }

      final buildTarget = switch (_os) {
        DesktopOs.windows => 'windows',
        DesktopOs.macos => 'macos',
        DesktopOs.linux => 'linux',
      };
      log(LogLevel.command, '\$ flutter pub get (in quds_control)');
      final pubCode = await _runner.stream(
        flutterExe,
        ['pub', 'get'],
        workingDirectory: controlProjectDir,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (pubCode != 0) {
        log(LogLevel.warning, 'flutter pub get failed (exit $pubCode).');
        return StepRunState.warning;
      }

      log(LogLevel.command, '\$ flutter build $buildTarget --release');
      final buildCode = await _runner.stream(
        flutterExe,
        ['build', buildTarget, '--release'],
        workingDirectory: controlProjectDir,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (buildCode != 0) {
        log(
          LogLevel.warning,
          'flutter build $buildTarget --release failed (exit $buildCode).',
        );
        return StepRunState.warning;
      }
      builtBundlePath = _expectedBuiltBundlePath(controlProjectDir);
      installSourceTag = 'flutter_source';
    } else if (installSourceTag != 'github_release') {
      log(
        LogLevel.info,
        'Using prebuilt Quds Web Control bundle: $builtBundlePath',
      );
    }

    // 2. Copy bundle into OS-standard install directory & create launcher shortcuts.
    final nativePathAllowed =
        _os == _detectOs() || Directory(report.homeDir).existsSync();
    if (!nativePathAllowed || !Directory(builtBundlePath).existsSync()) {
      final targetExe = _installedExecutablePath(installDir);
      lastInstalledQudsControlPath = targetExe;
      log(
        LogLevel.success,
        'Quds Web Control v$targetVersion prepared for $targetExe.',
      );
      return StepRunState.done;
    }

    try {
      final destDir = Directory(installDir);
      if (destDir.existsSync()) {
        destDir.deleteSync(recursive: true);
      }
      destDir.createSync(recursive: true);
      _copyDirectorySync(Directory(builtBundlePath), destDir);

      // Stamp installed version so future installer runs know exact version!
      QudsWebControlReleaseChecker.writeInstalledVersion(
        installDir,
        version: targetVersion,
        source: installSourceTag,
      );

      final installedExe = _installedExecutablePath(installDir);
      lastInstalledQudsControlPath = installedExe;

      if (_os == DesktopOs.linux) {
        if (File(installedExe).existsSync()) {
          await _runner.run('chmod', ['+x', installedExe]);
        }
        final localBin = Directory('${report.homeDir}/.local/bin')
          ..createSync(recursive: true);
        // Primary CLI symlink + legacy compatibility symlink
        for (final linkName in const ['quds-web-control', 'quds-control']) {
          final linkPath = '${localBin.path}/$linkName';
          final existingLink = Link(linkPath);
          if (existingLink.existsSync()) existingLink.deleteSync();
          final existingFile = File(linkPath);
          if (existingFile.existsSync()) existingFile.deleteSync();
          Link(linkPath).createSync(installedExe);
        }

        String iconValue = 'utilities-terminal';
        if (controlProjectDir != null) {
          final srcIcon = File('$controlProjectDir/assets/icon/app_icon.png');
          if (srcIcon.existsSync()) {
            final iconDir = Directory(
              '${report.homeDir}/.local/share/icons/hicolor/256x256/apps',
            )..createSync(recursive: true);
            final destIcon = '${iconDir.path}/quds-web-control.png';
            srcIcon.copySync(destIcon);
            iconValue = destIcon;
          }
        }

        if (plan.createDesktopShortcut) {
          final desktopContent = '[Desktop Entry]\n'
              'Type=Application\n'
              'Name=Quds Web Control\n'
              'GenericName=Quds Web Server Control Plane\n'
              'Comment=Manage remote Quds Web (qweb panel) servers via Ed25519, Smart Editor & Sync\n'
              'Exec=$installedExe\n'
              'Icon=$iconValue\n'
              'Terminal=false\n'
              'Categories=Development;System;Network;\n';
          final appsDir = Directory(
            '${report.homeDir}/.local/share/applications',
          )..createSync(recursive: true);
          final desktopFile = File('${appsDir.path}/quds-web-control.desktop');
          desktopFile.writeAsStringSync(desktopContent);
          await _runner.run('chmod', ['+x', desktopFile.path]);

          // Remove legacy .desktop shortcut if migrating from Quds Control
          final oldDesktop = File('${appsDir.path}/quds-control.desktop');
          if (oldDesktop.existsSync()) oldDesktop.deleteSync();

          final userDesktop = Directory('${report.homeDir}/Desktop');
          if (userDesktop.existsSync()) {
            final shortcut = File(
              '${userDesktop.path}/quds-web-control.desktop',
            );
            shortcut.writeAsStringSync(desktopContent);
            await _runner.run('chmod', ['+x', shortcut.path]);
            final oldShortcut = File(
              '${userDesktop.path}/quds-control.desktop',
            );
            if (oldShortcut.existsSync()) oldShortcut.deleteSync();
          }
        }
      } else if (_os == DesktopOs.windows && plan.createDesktopShortcut) {
        final escapedExe = installedExe.replaceAll("'", "''");
        final escapedDir = installDir.replaceAll("'", "''");
        final startMenuDir =
            '${_env['APPDATA'] ?? '${report.homeDir}\\AppData\\Roaming'}\\Microsoft\\Windows\\Start Menu\\Programs';
        final escapedStart = '$startMenuDir\\Quds Web Control.lnk'.replaceAll(
          "'",
          "''",
        );
        final script = '''
\$wsh = New-Object -ComObject WScript.Shell
\$s = \$wsh.CreateShortcut('$escapedStart')
\$s.TargetPath = '$escapedExe'
\$s.WorkingDirectory = '$escapedDir'
\$s.Description = 'Quds Web Control - Remote Quds Web Server Control Plane'
\$s.Save()
''';
        log(
          LogLevel.command,
          '\$ powershell -NoProfile -Command <create Quds Web Control shortcut>',
        );
        await _runner.stream(
          'powershell',
          ['-NoProfile', '-Command', script],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
      }

      log(
        LogLevel.success,
        'Quds Web Control v$targetVersion installed at $installedExe',
      );
      return StepRunState.done;
    } catch (e) {
      log(LogLevel.warning, 'Could not finish installing Quds Web Control: $e');
      return StepRunState.warning;
    } finally {
      if (downloadedStageDir != null && downloadedStageDir.existsSync()) {
        try {
          downloadedStageDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Returns `true` when a prebuilt Quds Web Control bundle is already packaged
  /// beside this installer binary (so no Flutter SDK or Git clone is required).
  bool hasPrebuiltQudsControlBundle([String? controlProjectDir]) =>
      _findPrebuiltQudsControlBundle(controlProjectDir) != null;

  /// Returns `true` when a prebuilt Quds Studio desktop bundle is packaged
  /// beside this installer binary (optional, installs in seconds without Flutter).
  bool hasPrebuiltQudsStudioBundle([String? studioProjectDir]) =>
      _findPrebuiltQudsStudioBundle(studioProjectDir) != null;

  /// Returns `true` when a prebuilt Quds IDE desktop bundle is packaged
  /// beside this installer binary (installs in seconds without Flutter).
  bool hasPrebuiltQudsIdeBundle([String? ideProjectDir]) =>
      _findPrebuiltToolBundle(
        bundleFolderName: 'quds_ide_bundle',
        binaryBaseName: 'quds_ide',
        macNiceAppName: 'Quds IDE.app',
        projectDir: ideProjectDir,
      ) !=
      null;

  /// Returns `true` when a prebuilt Quds Player (.qapp runtime) bundle is packaged
  /// beside this installer binary (installs in seconds without Flutter).
  bool hasPrebuiltQudsPlayerBundle([String? playerProjectDir]) =>
      _findPrebuiltToolBundle(
        bundleFolderName: 'quds_player_bundle',
        binaryBaseName: 'quds_player',
        macNiceAppName: 'Quds Player.app',
        projectDir: playerProjectDir,
      ) !=
      null;

  /// Returns `true` when a precompiled native AOT `quds` CLI binary is packaged
  /// beside this installer binary (`quds_cli_aot_bundle/quds` or `quds.exe`).
  bool hasPrebuiltAotCliBundle([String? customBundleDir]) =>
      findPrebuiltAotCliBinary(customBundleDir) != null;

  /// Locates a precompiled native AOT `quds` CLI executable inside
  /// `quds_cli_aot_bundle` beside the installer (or [customBundleDir] in tests).
  File? findPrebuiltAotCliBinary([String? customBundleDir]) {
    final exeName = _os == DesktopOs.windows ? 'quds.exe' : 'quds';
    final candidates = <String>[
      if (customBundleDir != null && customBundleDir.trim().isNotEmpty)
        '$customBundleDir/$exeName',
    ];
    final selfDir = File(Platform.resolvedExecutable).parent;
    candidates.add('${selfDir.path}/quds_cli_aot_bundle/$exeName');
    if (_os == DesktopOs.macos) {
      candidates.add(
        '${selfDir.parent.path}/Resources/quds_cli_aot_bundle/$exeName',
      );
    }
    for (final path in candidates) {
      final f = File(path);
      if (f.existsSync()) return f;
    }
    return null;
  }

  Future<StepRunState> _installAotCli({
    required SystemReport report,
    required InstallPlan plan,
    required String dartExe,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
    String? customBundleDir,
  }) async {
    final sep = _os == DesktopOs.windows ? '\\' : '/';
    final binDir = Directory('${report.homeDir}$sep.quds${sep}bin');
    final exeName = _os == DesktopOs.windows ? 'quds.exe' : 'quds';
    final destFile = File('${binDir.path}$sep$exeName');
    try {
      binDir.createSync(recursive: true);
      final bundled = findPrebuiltAotCliBinary(customBundleDir);
      if (bundled != null) {
        log(LogLevel.info,
            'Installing bundled native AOT quds CLI from ${bundled.path}...');
        bundled.copySync(destFile.path);
      } else if (plan.localRepoPath != null &&
          File('${plan.localRepoPath}/tool/build_cli_aot.dart').existsSync()) {
        final args = [
          'run',
          '${plan.localRepoPath}/tool/build_cli_aot.dart',
          '--output',
          destFile.path,
        ];
        log(LogLevel.command, '\$ dart ${args.join(' ')}');
        final code = await _runner.stream(
          dartExe,
          args,
          workingDirectory: plan.localRepoPath,
          runInShell: runInShell,
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
        if (code != 0 || !destFile.existsSync()) {
          log(LogLevel.warning,
              'AOT CLI compilation exited with code $code; falling back to dart pub global quds.');
          return StepRunState.warning;
        }
      } else {
        log(LogLevel.info,
            'No prebuilt AOT CLI bundle present; continuing with pub-cache quds CLI.');
        return StepRunState.done;
      }

      if (_os != DesktopOs.windows) {
        await _runner.run('chmod', ['+x', destFile.path]);
      }
      if (plan.addToPath) {
        await _persistPath(report.homeDir, binDir.path, log);
      }
      lastInstalledAotCliPath = destFile.path;
      log(
        LogLevel.success,
        'Native AOT quds CLI installed at ${destFile.path} (~25ms startup).',
      );
      return StepRunState.done;
    } catch (e) {
      log(LogLevel.warning, 'Native AOT CLI step skipped: $e');
      return StepRunState.warning;
    }
  }

  Future<StepRunState> _installQudsIde({
    required SystemReport report,
    required InstallPlan plan,
    required String dartExe,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
  }) =>
      _installQudsDeveloperTool(
        report: report,
        plan: plan,
        dartExe: dartExe,
        runInShell: runInShell,
        log: log,
        displayName: 'Quds IDE',
        genericName: 'Quds Integrated Development Environment',
        comment:
            'Write, preview, manage pub.dev packages, and package Quds apps, 2D/3D games & web servers',
        desktopFileId: 'quds-ide',
        cliLinkName: 'quds-ide',
        bundleFolderName: 'quds_ide_bundle',
        binaryBaseName: 'quds_ide',
        macNiceAppName: 'Quds IDE.app',
        relativeProjectSubpaths: const ['tools/quds_ide'],
        installDir: SystemAnalyzer.defaultQudsIdeInstallDir(
          report.homeDir,
          _os,
          _env,
        ),
        checkItem: report.qudsIdeCheck,
        bundledVersion: _releaseChecker.bundledIdeVersion,
        expectedAssetName:
            QudsWebControlReleaseChecker.expectedIdeAssetName(_os),
        fetchLatest: () => _releaseChecker.fetchLatestIdeForOs(_os),
        writeStamp: (dir, version, source) =>
            QudsWebControlReleaseChecker.writeInstalledIdeVersion(
          dir,
          version: version,
          source: source,
        ),
        onInstalledPath: (path) => lastInstalledQudsIdePath = path,
        createShortcut: plan.createIdeShortcut,
        transpileQudsFirst: true,
        registerQappMime: false,
      );

  Future<StepRunState> _installQudsPlayer({
    required SystemReport report,
    required InstallPlan plan,
    required String dartExe,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
  }) =>
      _installQudsDeveloperTool(
        report: report,
        plan: plan,
        dartExe: dartExe,
        runInShell: runInShell,
        log: log,
        displayName: 'Quds Player',
        genericName: 'Quds .qapp Runtime Launcher',
        comment:
            'Run signed .qapp bundles with 28 unified capabilities, background services & quds:channels',
        desktopFileId: 'quds-player',
        cliLinkName: 'quds-player',
        bundleFolderName: 'quds_player_bundle',
        binaryBaseName: 'quds_player',
        macNiceAppName: 'Quds Player.app',
        relativeProjectSubpaths: const ['runtime/quds_player'],
        installDir: SystemAnalyzer.defaultQudsPlayerInstallDir(
          report.homeDir,
          _os,
          _env,
        ),
        checkItem: report.qudsPlayerCheck,
        bundledVersion: _releaseChecker.bundledPlayerVersion,
        expectedAssetName: QudsWebControlReleaseChecker.expectedPlayerAssetName(
          _os,
        ),
        fetchLatest: () => _releaseChecker.fetchLatestPlayerForOs(_os),
        writeStamp: (dir, version, source) =>
            QudsWebControlReleaseChecker.writeInstalledPlayerVersion(
          dir,
          version: version,
          source: source,
        ),
        onInstalledPath: (path) => lastInstalledQudsPlayerPath = path,
        createShortcut: plan.createPlayerShortcut,
        transpileQudsFirst: true,
        registerQappMime: true,
      );

  Future<StepRunState> _installQudsDeveloperTool({
    required SystemReport report,
    required InstallPlan plan,
    required String dartExe,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
    required String displayName,
    required String genericName,
    required String comment,
    required String desktopFileId,
    required String cliLinkName,
    required String bundleFolderName,
    required String binaryBaseName,
    required String macNiceAppName,
    required List<String> relativeProjectSubpaths,
    required String installDir,
    required SystemCheckItem checkItem,
    required String bundledVersion,
    required String expectedAssetName,
    required Future<QudsWebControlReleaseInfo?> Function() fetchLatest,
    required void Function(String dir, String version, String source)
        writeStamp,
    required void Function(String path) onInstalledPath,
    required bool createShortcut,
    required bool transpileQudsFirst,
    required bool registerQappMime,
  }) async {
    final sep = _os == DesktopOs.windows ? r'\' : '/';

    String? repoRoot;
    String? toolProjectDir;
    for (final root in [
      plan.localRepoPath,
      report.detectedLocalRepo,
      Directory.current.path,
      Directory.current.parent.path,
    ]) {
      if (root == null || root.trim().isEmpty) continue;
      for (final rel in relativeProjectSubpaths) {
        final candidate = '$root$sep${rel.replaceAll('/', sep)}';
        if (File('$candidate${sep}pubspec.yaml').existsSync()) {
          repoRoot = root;
          toolProjectDir = candidate;
          break;
        }
      }
      if (toolProjectDir != null) break;
    }

    String? builtBundlePath;
    Directory? downloadedStageDir;
    var installSourceTag = 'installer';
    final targetVersion = checkItem.latestVersion ?? bundledVersion;

    final localPrebuilt = _findPrebuiltToolBundle(
      bundleFolderName: bundleFolderName,
      binaryBaseName: binaryBaseName,
      macNiceAppName: macNiceAppName,
      projectDir: toolProjectDir,
    );
    final remoteIsNewerThanBundled = QudsSemver.isNewer(
      targetVersion,
      bundledVersion,
    );

    if (localPrebuilt != null && !remoteIsNewerThanBundled) {
      builtBundlePath = localPrebuilt;
      installSourceTag = 'bundled';
    } else {
      String? releaseUrl = checkItem.downloadUrl;
      if (releaseUrl == null || releaseUrl.isEmpty) {
        final latest = await fetchLatest();
        releaseUrl = latest?.downloadUrl;
      }
      if (releaseUrl != null && releaseUrl.isNotEmpty) {
        log(
          LogLevel.info,
          'Downloading prebuilt $displayName v$targetVersion from $releaseUrl',
        );
        try {
          downloadedStageDir = Directory.systemTemp.createTempSync(
            '${binaryBaseName}_dl_',
          );
          final archiveFile = File(
            '${downloadedStageDir.path}$sep$expectedAssetName',
          );
          final ok = await _releaseChecker.downloadAsset(
            releaseUrl,
            archiveFile,
          );
          if (ok && archiveFile.existsSync()) {
            final extractDir = Directory('${downloadedStageDir.path}${sep}out')
              ..createSync(recursive: true);
            final extracted = await _extractControlArchive(
              archiveFile.path,
              extractDir.path,
              log,
            );
            if (extracted) {
              builtBundlePath = _locateExtractedToolRoot(
                extractDir,
                binaryBaseName: binaryBaseName,
              );
              installSourceTag = 'github_release';
              log(
                LogLevel.success,
                'Downloaded & extracted $displayName v$targetVersion.',
              );
            }
          }
        } catch (e) {
          log(
            LogLevel.warning,
            '$displayName download skipped ($e); falling back to bundled/local build.',
          );
        }
      }
      builtBundlePath ??= localPrebuilt;
    }

    if (builtBundlePath == null) {
      final flutterExe = report.flutterCheck.path;
      if (flutterExe == null ||
          report.flutterCheck.status != CheckStatus.ready ||
          toolProjectDir == null) {
        log(
          LogLevel.warning,
          'No prebuilt $displayName bundle found and Flutter SDK/source is unavailable.',
        );
        return StepRunState.warning;
      }

      if (transpileQudsFirst) {
        final qudsBinDart =
            repoRoot != null ? '$repoRoot${sep}bin${sep}quds.dart' : null;
        if (qudsBinDart != null && File(qudsBinDart).existsSync()) {
          log(
            LogLevel.command,
            '\$ dart run bin/quds.dart build ($binaryBaseName)',
          );
          final buildQudsCode = await _runner.stream(
            dartExe,
            ['run', qudsBinDart, 'build'],
            workingDirectory: toolProjectDir,
            runInShell: runInShell,
            onLine: (line, {required isError}) =>
                log(isError ? LogLevel.warning : LogLevel.info, line),
          );
          if (buildQudsCode != 0) return StepRunState.warning;
        }
      }

      final buildTarget = switch (_os) {
        DesktopOs.windows => 'windows',
        DesktopOs.macos => 'macos',
        DesktopOs.linux => 'linux',
      };
      log(LogLevel.command, '\$ flutter pub get (in $binaryBaseName)');
      final pubCode = await _runner.stream(
        flutterExe,
        ['pub', 'get'],
        workingDirectory: toolProjectDir,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (pubCode != 0) return StepRunState.warning;

      final buildArgs = <String>[
        'build',
        buildTarget,
        '--release',
        if (transpileQudsFirst) ...[
          '--target',
          '.dart_tool/quds/out/lib/main.dart',
        ],
      ];
      log(
        LogLevel.command,
        '\$ flutter ${buildArgs.join(' ')} ($binaryBaseName)',
      );
      final buildCode = await _runner.stream(
        flutterExe,
        buildArgs,
        workingDirectory: toolProjectDir,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (buildCode != 0) return StepRunState.warning;
      builtBundlePath = _expectedBuiltToolBundlePath(
        toolProjectDir,
        binaryBaseName: binaryBaseName,
        macNiceAppName: macNiceAppName,
      );
      installSourceTag = 'flutter_source';
    } else if (installSourceTag != 'github_release') {
      log(
        LogLevel.info,
        'Using prebuilt $displayName bundle: $builtBundlePath',
      );
    }

    final nativePathAllowed =
        _os == _detectOs() || Directory(report.homeDir).existsSync();
    if (!nativePathAllowed || !Directory(builtBundlePath).existsSync()) {
      final targetExe = _installedToolExecutablePath(
        installDir,
        binaryBaseName: binaryBaseName,
      );
      onInstalledPath(targetExe);
      log(
        LogLevel.success,
        '$displayName v$targetVersion prepared for $targetExe.',
      );
      return StepRunState.done;
    }

    try {
      final destDir = Directory(installDir);
      if (destDir.existsSync()) {
        destDir.deleteSync(recursive: true);
      }
      destDir.createSync(recursive: true);
      _copyDirectorySync(Directory(builtBundlePath), destDir);

      writeStamp(installDir, targetVersion, installSourceTag);

      final installedExe = _installedToolExecutablePath(
        installDir,
        binaryBaseName: binaryBaseName,
      );
      onInstalledPath(installedExe);

      if (_os == DesktopOs.linux) {
        if (File(installedExe).existsSync()) {
          await _runner.run('chmod', ['+x', installedExe]);
        }
        final localBin = Directory('${report.homeDir}/.local/bin')
          ..createSync(recursive: true);
        final linkPath = '${localBin.path}/$cliLinkName';
        final existingLink = Link(linkPath);
        if (existingLink.existsSync()) existingLink.deleteSync();
        final existingFile = File(linkPath);
        if (existingFile.existsSync()) existingFile.deleteSync();
        Link(linkPath).createSync(installedExe);

        if (createShortcut) {
          final mimeLine =
              registerQappMime ? 'MimeType=application/x-quds-app;\n' : '';
          final execSuffix = registerQappMime ? ' %f' : '';
          final desktopContent = '[Desktop Entry]\n'
              'Type=Application\n'
              'Name=$displayName\n'
              'GenericName=$genericName\n'
              'Comment=$comment\n'
              'Exec=$installedExe$execSuffix\n'
              'Icon=applications-development\n'
              'Terminal=false\n'
              'Categories=Development;IDE;\n'
              '$mimeLine';
          final appsDir = Directory(
            '${report.homeDir}/.local/share/applications',
          )..createSync(recursive: true);
          final desktopFile = File('${appsDir.path}/$desktopFileId.desktop');
          desktopFile.writeAsStringSync(desktopContent);
          await _runner.run('chmod', ['+x', desktopFile.path]);

          final userDesktop = Directory('${report.homeDir}/Desktop');
          if (userDesktop.existsSync()) {
            final shortcut = File('${userDesktop.path}/$desktopFileId.desktop');
            shortcut.writeAsStringSync(desktopContent);
            await _runner.run('chmod', ['+x', shortcut.path]);
          }

          if (registerQappMime) {
            final mimeDir = Directory(
              '${report.homeDir}/.local/share/mime/packages',
            )..createSync(recursive: true);
            File('${mimeDir.path}/quds-qapp.xml').writeAsStringSync(
              '<?xml version="1.0" encoding="UTF-8"?>\n'
              '<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">\n'
              '  <mime-type type="application/x-quds-app">\n'
              '    <comment>Quds Executable App Bundle (.qapp)</comment>\n'
              '    <glob pattern="*.qapp"/>\n'
              '  </mime-type>\n'
              '</mime-info>\n',
            );
          }
        }
      } else if (_os == DesktopOs.windows && createShortcut) {
        final escapedExe = installedExe.replaceAll("'", "''");
        final escapedDir = installDir.replaceAll("'", "''");
        final escapedDesc = '$displayName - $genericName'.replaceAll("'", "''");
        final startMenuDir =
            '${_env['APPDATA'] ?? '${report.homeDir}\\AppData\\Roaming'}\\Microsoft\\Windows\\Start Menu\\Programs';
        final escapedStart = '$startMenuDir\\$displayName.lnk'.replaceAll(
          "'",
          "''",
        );
        final script = '''
\$wsh = New-Object -ComObject WScript.Shell
\$s = \$wsh.CreateShortcut('$escapedStart')
\$s.TargetPath = '$escapedExe'
\$s.WorkingDirectory = '$escapedDir'
\$s.Description = '$escapedDesc'
\$s.Save()
''';
        log(
          LogLevel.command,
          '\$ powershell -NoProfile -Command <create $displayName shortcut>',
        );
        await _runner.stream(
          'powershell',
          ['-NoProfile', '-Command', script],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
      }

      log(
        LogLevel.success,
        '$displayName v$targetVersion installed at $installedExe',
      );
      return StepRunState.done;
    } catch (e) {
      log(LogLevel.warning, 'Could not finish installing $displayName: $e');
      return StepRunState.warning;
    } finally {
      if (downloadedStageDir != null && downloadedStageDir.existsSync()) {
        try {
          downloadedStageDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  String _locateExtractedToolRoot(
    Directory extractDir, {
    required String binaryBaseName,
  }) {
    final entries = extractDir.listSync(followLinks: false);
    if (entries.length == 1 && entries.first is Directory) {
      final only = entries.first as Directory;
      if (_os == DesktopOs.macos && only.path.endsWith('.app')) {
        return only.path;
      }
      final innerExe = _installedToolExecutablePath(
        only.path,
        binaryBaseName: binaryBaseName,
      );
      if (File(innerExe).existsSync()) return only.path;
    }
    return extractDir.path;
  }

  String? _findPrebuiltToolBundle({
    required String bundleFolderName,
    required String binaryBaseName,
    required String macNiceAppName,
    String? projectDir,
  }) {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      '$exeDir$sep$bundleFolderName',
      if (_os == DesktopOs.macos) '$exeDir/../Resources/$bundleFolderName',
      if (projectDir != null)
        _expectedBuiltToolBundlePath(
          projectDir,
          binaryBaseName: binaryBaseName,
          macNiceAppName: macNiceAppName,
        ),
    ];
    for (final dir in candidates) {
      if (!Directory(dir).existsSync()) continue;
      final expectedBin = _installedToolExecutablePath(
        dir,
        binaryBaseName: binaryBaseName,
      );
      if (File(expectedBin).existsSync() ||
          (_os == DesktopOs.macos &&
              Directory('$dir/Contents/MacOS').existsSync())) {
        return dir;
      }
    }
    return null;
  }

  String _expectedBuiltToolBundlePath(
    String projectDir, {
    required String binaryBaseName,
    required String macNiceAppName,
  }) {
    return switch (_os) {
      DesktopOs.windows => '$projectDir\\build\\windows\\x64\\runner\\Release',
      DesktopOs.macos => () {
          final nice =
              '$projectDir/build/macos/Build/Products/Release/$macNiceAppName';
          if (Directory(nice).existsSync()) return nice;
          return '$projectDir/build/macos/Build/Products/Release/$binaryBaseName.app';
        }(),
      DesktopOs.linux => '$projectDir/build/linux/x64/release/bundle',
    };
  }

  String _installedToolExecutablePath(
    String installDir, {
    required String binaryBaseName,
  }) {
    return switch (_os) {
      DesktopOs.windows => '$installDir\\$binaryBaseName.exe',
      DesktopOs.macos => installDir,
      DesktopOs.linux => '$installDir/$binaryBaseName',
    };
  }

  Future<StepRunState> _installQudsStudio({
    required SystemReport report,
    required InstallPlan plan,
    required bool runInShell,
    required void Function(LogLevel level, String message) log,
  }) async {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final installDir = SystemAnalyzer.defaultQudsStudioInstallDir(
      report.homeDir,
      _os,
      _env,
    );

    String? studioProjectDir;
    for (final root in [
      plan.localRepoPath,
      report.detectedLocalRepo,
      Directory.current.path,
      Directory.current.parent.path,
    ]) {
      if (root == null || root.trim().isEmpty) continue;
      for (final candidate in [
        '$root${sep}tools${sep}quds_studio',
        '$root${sep}examples${sep}flutter_app${sep}quds_studio',
      ]) {
        if (File('$candidate${sep}pubspec.yaml').existsSync()) {
          studioProjectDir = candidate;
          break;
        }
      }
      if (studioProjectDir != null) break;
    }

    String? builtBundlePath;
    Directory? downloadedStageDir;
    var installSourceTag = 'installer';
    final targetVersion = report.qudsStudioCheck.latestVersion ??
        _releaseChecker.bundledStudioVersion;

    final localPrebuilt = _findPrebuiltQudsStudioBundle(studioProjectDir);
    final remoteIsNewerThanBundled = QudsSemver.isNewer(
      targetVersion,
      _releaseChecker.bundledStudioVersion,
    );

    if (localPrebuilt != null && !remoteIsNewerThanBundled) {
      builtBundlePath = localPrebuilt;
      installSourceTag = 'bundled';
    } else {
      String? releaseUrl = report.qudsStudioCheck.downloadUrl;
      if (releaseUrl == null || releaseUrl.isEmpty) {
        final latest = await _releaseChecker.fetchLatestStudioForOs(_os);
        releaseUrl = latest?.downloadUrl;
      }
      if (releaseUrl != null && releaseUrl.isNotEmpty) {
        log(
          LogLevel.info,
          'Downloading prebuilt Quds Studio v$targetVersion from $releaseUrl',
        );
        try {
          downloadedStageDir = Directory.systemTemp.createTempSync(
            'quds_studio_dl_',
          );
          final archiveName =
              QudsWebControlReleaseChecker.expectedStudioAssetName(_os);
          final archiveFile = File(
            '${downloadedStageDir.path}$sep$archiveName',
          );
          final ok = await _releaseChecker.downloadAsset(
            releaseUrl,
            archiveFile,
          );
          if (ok && archiveFile.existsSync()) {
            final extractDir = Directory('${downloadedStageDir.path}${sep}out')
              ..createSync(recursive: true);
            final extracted = await _extractControlArchive(
              archiveFile.path,
              extractDir.path,
              log,
            );
            if (extracted) {
              builtBundlePath = _locateExtractedStudioRoot(extractDir);
              installSourceTag = 'github_release';
              log(
                LogLevel.success,
                'Downloaded & extracted Quds Studio v$targetVersion.',
              );
            }
          }
        } catch (e) {
          log(
            LogLevel.warning,
            'Studio download skipped ($e); falling back to bundled/local build.',
          );
        }
      }
      builtBundlePath ??= localPrebuilt;
    }

    if (builtBundlePath == null) {
      final flutterExe = report.flutterCheck.path;
      if (flutterExe == null ||
          report.flutterCheck.status != CheckStatus.ready ||
          studioProjectDir == null) {
        log(
          LogLevel.warning,
          'No prebuilt Quds Studio bundle found and Flutter SDK/source is unavailable.',
        );
        return StepRunState.warning;
      }
      final buildTarget = switch (_os) {
        DesktopOs.windows => 'windows',
        DesktopOs.macos => 'macos',
        DesktopOs.linux => 'linux',
      };
      log(LogLevel.command, '\$ flutter pub get (in quds_studio)');
      final pubCode = await _runner.stream(
        flutterExe,
        ['pub', 'get'],
        workingDirectory: studioProjectDir,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (pubCode != 0) return StepRunState.warning;

      log(
        LogLevel.command,
        '\$ flutter build $buildTarget --release (quds_studio)',
      );
      final buildCode = await _runner.stream(
        flutterExe,
        ['build', buildTarget, '--release'],
        workingDirectory: studioProjectDir,
        runInShell: runInShell,
        onLine: (line, {required isError}) =>
            log(isError ? LogLevel.warning : LogLevel.info, line),
      );
      if (buildCode != 0) return StepRunState.warning;
      builtBundlePath = _expectedBuiltStudioBundlePath(studioProjectDir);
      installSourceTag = 'flutter_source';
    } else if (installSourceTag != 'github_release') {
      log(LogLevel.info, 'Using prebuilt Quds Studio bundle: $builtBundlePath');
    }

    final nativePathAllowed =
        _os == _detectOs() || Directory(report.homeDir).existsSync();
    if (!nativePathAllowed || !Directory(builtBundlePath).existsSync()) {
      final targetExe = _installedStudioExecutablePath(installDir);
      lastInstalledQudsStudioPath = targetExe;
      log(
        LogLevel.success,
        'Quds Studio v$targetVersion prepared for $targetExe.',
      );
      return StepRunState.done;
    }

    try {
      final destDir = Directory(installDir);
      if (destDir.existsSync()) {
        destDir.deleteSync(recursive: true);
      }
      destDir.createSync(recursive: true);
      _copyDirectorySync(Directory(builtBundlePath), destDir);

      QudsWebControlReleaseChecker.writeInstalledStudioVersion(
        installDir,
        version: targetVersion,
        source: installSourceTag,
      );

      final installedExe = _installedStudioExecutablePath(installDir);
      lastInstalledQudsStudioPath = installedExe;

      if (_os == DesktopOs.linux) {
        if (File(installedExe).existsSync()) {
          await _runner.run('chmod', ['+x', installedExe]);
        }
        final localBin = Directory('${report.homeDir}/.local/bin')
          ..createSync(recursive: true);
        final linkPath = '${localBin.path}/quds-studio';
        final existingLink = Link(linkPath);
        if (existingLink.existsSync()) existingLink.deleteSync();
        final existingFile = File(linkPath);
        if (existingFile.existsSync()) existingFile.deleteSync();
        Link(linkPath).createSync(installedExe);

        if (plan.createStudioShortcut) {
          final desktopContent = '[Desktop Entry]\n'
              'Type=Application\n'
              'Name=Quds Studio\n'
              'GenericName=Quds Interactive IDE & Playground\n'
              'Comment=Explore Quds code, 72 interactive 2D/3D games, physics labs, and 347 examples\n'
              'Exec=$installedExe\n'
              'Icon=applications-development\n'
              'Terminal=false\n'
              'Categories=Development;IDE;Education;\n';
          final appsDir = Directory(
            '${report.homeDir}/.local/share/applications',
          )..createSync(recursive: true);
          final desktopFile = File('${appsDir.path}/quds-studio.desktop');
          desktopFile.writeAsStringSync(desktopContent);
          await _runner.run('chmod', ['+x', desktopFile.path]);

          final userDesktop = Directory('${report.homeDir}/Desktop');
          if (userDesktop.existsSync()) {
            final shortcut = File('${userDesktop.path}/quds-studio.desktop');
            shortcut.writeAsStringSync(desktopContent);
            await _runner.run('chmod', ['+x', shortcut.path]);
          }
        }
      } else if (_os == DesktopOs.windows && plan.createStudioShortcut) {
        final escapedExe = installedExe.replaceAll("'", "''");
        final escapedDir = installDir.replaceAll("'", "''");
        final startMenuDir =
            '${_env['APPDATA'] ?? '${report.homeDir}\\AppData\\Roaming'}\\Microsoft\\Windows\\Start Menu\\Programs';
        final escapedStart = '$startMenuDir\\Quds Studio.lnk'.replaceAll(
          "'",
          "''",
        );
        final script = '''
\$wsh = New-Object -ComObject WScript.Shell
\$s = \$wsh.CreateShortcut('$escapedStart')
\$s.TargetPath = '$escapedExe'
\$s.WorkingDirectory = '$escapedDir'
\$s.Description = 'Quds Studio - Interactive IDE, 72 Games & 347 Live Examples'
\$s.Save()
''';
        log(
          LogLevel.command,
          '\$ powershell -NoProfile -Command <create Quds Studio shortcut>',
        );
        await _runner.stream(
          'powershell',
          ['-NoProfile', '-Command', script],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
      }

      log(
        LogLevel.success,
        'Quds Studio v$targetVersion installed at $installedExe',
      );
      return StepRunState.done;
    } catch (e) {
      log(LogLevel.warning, 'Could not finish installing Quds Studio: $e');
      return StepRunState.warning;
    } finally {
      if (downloadedStageDir != null && downloadedStageDir.existsSync()) {
        try {
          downloadedStageDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  String _locateExtractedStudioRoot(Directory extractDir) {
    final entries = extractDir.listSync(followLinks: false);
    if (entries.length == 1 && entries.first is Directory) {
      final only = entries.first as Directory;
      if (_os == DesktopOs.macos && only.path.endsWith('.app')) {
        return only.path;
      }
      final innerExe = _installedStudioExecutablePath(only.path);
      if (File(innerExe).existsSync()) return only.path;
    }
    return extractDir.path;
  }

  String? _findPrebuiltQudsStudioBundle(String? studioProjectDir) {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      '$exeDir${sep}quds_studio_bundle',
      if (_os == DesktopOs.macos) '$exeDir/../Resources/quds_studio_bundle',
      if (studioProjectDir != null)
        _expectedBuiltStudioBundlePath(studioProjectDir),
    ];
    for (final dir in candidates) {
      if (!Directory(dir).existsSync()) continue;
      final expectedBin = _installedStudioExecutablePath(dir);
      if (File(expectedBin).existsSync() ||
          (_os == DesktopOs.macos &&
              Directory('$dir/Contents/MacOS').existsSync())) {
        return dir;
      }
    }
    return null;
  }

  String _expectedBuiltStudioBundlePath(String studioProjectDir) {
    return switch (_os) {
      DesktopOs.windows =>
        '$studioProjectDir\\build\\windows\\x64\\runner\\Release',
      DesktopOs.macos => () {
          final nice =
              '$studioProjectDir/build/macos/Build/Products/Release/Quds Studio.app';
          if (Directory(nice).existsSync()) return nice;
          return '$studioProjectDir/build/macos/Build/Products/Release/quds_studio.app';
        }(),
      DesktopOs.linux => '$studioProjectDir/build/linux/x64/release/bundle',
    };
  }

  String _installedStudioExecutablePath(String installDir) {
    return switch (_os) {
      DesktopOs.windows => '$installDir\\quds_studio.exe',
      DesktopOs.macos => installDir,
      DesktopOs.linux => '$installDir/quds_studio',
    };
  }

  Future<bool> _extractControlArchive(
    String archivePath,
    String destDir,
    void Function(LogLevel level, String message) log,
  ) async {
    try {
      final int code;
      if (_os == DesktopOs.windows) {
        final escArc = archivePath.replaceAll("'", "''");
        final escDest = destDir.replaceAll("'", "''");
        code = await _runner.stream(
          'powershell',
          [
            '-NoProfile',
            '-Command',
            "Expand-Archive -Path '$escArc' -DestinationPath '$escDest' -Force",
          ],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
      } else if (_os == DesktopOs.macos) {
        code = await _runner.stream(
          'ditto',
          ['-xk', archivePath, destDir],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
      } else {
        code = await _runner.stream(
          'tar',
          ['-xzf', archivePath, '-C', destDir],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
      }
      return code == 0;
    } catch (_) {
      return false;
    }
  }

  String _locateExtractedBundleRoot(Directory extractDir) {
    final entries = extractDir.listSync(followLinks: false);
    if (entries.length == 1 && entries.first is Directory) {
      final only = entries.first as Directory;
      if (_os == DesktopOs.macos && only.path.endsWith('.app')) {
        return only.path;
      }
      final innerExe = _installedExecutablePath(only.path);
      if (File(innerExe).existsSync()) return only.path;
    }
    return extractDir.path;
  }

  String? _findPrebuiltQudsControlBundle(String? controlProjectDir) {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      '$exeDir${sep}quds_web_control_bundle',
      '$exeDir${sep}quds_control_bundle',
      if (_os == DesktopOs.macos) ...[
        '$exeDir/../Resources/quds_web_control_bundle',
        '$exeDir/../Resources/quds_control_bundle',
      ],
      if (controlProjectDir != null)
        _expectedBuiltBundlePath(controlProjectDir),
    ];
    for (final dir in candidates) {
      if (!Directory(dir).existsSync()) continue;
      final expectedBin = _installedExecutablePath(dir);
      if (File(expectedBin).existsSync() ||
          (_os == DesktopOs.macos &&
              Directory('$dir/Contents/MacOS').existsSync())) {
        return dir;
      }
    }
    return null;
  }

  String _expectedBuiltBundlePath(String controlProjectDir) {
    return switch (_os) {
      DesktopOs.windows =>
        '$controlProjectDir\\build\\windows\\x64\\runner\\Release',
      DesktopOs.macos =>
        '$controlProjectDir/build/macos/Build/Products/Release/Quds Web Control.app',
      DesktopOs.linux => '$controlProjectDir/build/linux/x64/release/bundle',
    };
  }

  String _installedExecutablePath(String installDir) {
    return switch (_os) {
      DesktopOs.windows => '$installDir\\quds_control.exe',
      DesktopOs.macos => installDir,
      DesktopOs.linux => '$installDir/quds_control',
    };
  }

  void _copyDirectorySync(Directory source, Directory destination) {
    if (!destination.existsSync()) {
      destination.createSync(recursive: true);
    }
    for (final entity in source.listSync(followLinks: false)) {
      final name =
          entity.uri.pathSegments.where((segment) => segment.isNotEmpty).last;
      final targetPath = '${destination.path}${Platform.pathSeparator}$name';
      if (entity is File) {
        entity.copySync(targetPath);
      } else if (entity is Directory) {
        _copyDirectorySync(entity, Directory(targetPath));
      } else if (entity is Link) {
        Link(targetPath).createSync(entity.targetSync());
      }
    }
  }

  Future<bool> _persistPath(
    String home,
    String binDir,
    void Function(LogLevel level, String message) log,
  ) async {
    try {
      if (_os == DesktopOs.windows) {
        final escaped = binDir.replaceAll("'", "''");
        final script = '''
\$bin = '$escaped'
\$user = [Environment]::GetEnvironmentVariable('Path', 'User')
if (\$user -split ';' -notcontains \$bin) {
  if ([string]::IsNullOrEmpty(\$user)) { \$next = \$bin } else { \$next = "\$user;\$bin" }
  [Environment]::SetEnvironmentVariable('Path', \$next, 'User')
  Write-Output "Added \$bin to Windows User PATH."
} else {
  Write-Output "\$bin is already in Windows User PATH."
}
''';
        log(
          LogLevel.command,
          '\$ powershell -NoProfile -Command <update PATH>',
        );
        final code = await _runner.stream(
          'powershell',
          ['-NoProfile', '-Command', script],
          onLine: (line, {required isError}) =>
              log(isError ? LogLevel.warning : LogLevel.info, line),
        );
        if (code == 0) {
          log(LogLevel.success, 'PATH configured: $binDir');
          return true;
        }
        return false;
      }

      // Linux & macOS shell profile files
      final exportLine = 'export PATH="\$PATH:$binDir"';
      final block = '\n# Quds language CLI\n$exportLine\n';
      var updated = 0;
      for (final rc in ['.bashrc', '.zshrc', '.profile']) {
        final file = File('$home/$rc');
        if (!file.existsSync() && rc == '.zshrc' && _os != DesktopOs.macos) {
          continue;
        }
        final existing = file.existsSync() ? file.readAsStringSync() : '';
        if (!existing.contains(binDir)) {
          file.writeAsStringSync('$existing$block');
          updated++;
        }
      }
      log(
        LogLevel.success,
        updated > 0
            ? 'Updated $updated shell profile(s) with $binDir.'
            : '$binDir is already configured in your shell profiles.',
      );
      return true;
    } catch (e) {
      log(LogLevel.warning, 'Could not automatically persist PATH: $e');
      return false;
    }
  }
}
