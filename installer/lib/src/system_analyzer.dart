import 'dart:async';
import 'dart:io';

import 'models.dart';
import 'release_checker.dart';

/// Default Quds version targeted on pub.dev by the installer.
const defaultQudsVersion = '0.2.0';

/// Abstraction for launching external processes so tests can simulate any OS.
abstract class CommandRunner {
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    Duration timeout = const Duration(seconds: 20),
  });

  Future<int> stream(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    required void Function(String line, {required bool isError}) onLine,
  });
}

/// Real process runner backed by `dart:io` [Process].
class SystemCommandRunner implements CommandRunner {
  const SystemCommandRunner();

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    return Process.run(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
      runInShell: runInShell,
    ).timeout(
      timeout,
      onTimeout: () => ProcessResult(0, 124, '', 'Timed out after $timeout'),
    );
  }

  @override
  Future<int> stream(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    required void Function(String line, {required bool isError}) onLine,
  }) async {
    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
      runInShell: runInShell,
    );
    final outDone = process.stdout
        .transform(const SystemEncoding().decoder)
        .listen((chunk) {
      for (final line in chunk.split(RegExp(r'\r?\n'))) {
        if (line.trim().isNotEmpty) onLine(line, isError: false);
      }
    }).asFuture<void>();
    final errDone = process.stderr
        .transform(const SystemEncoding().decoder)
        .listen((chunk) {
      for (final line in chunk.split(RegExp(r'\r?\n'))) {
        if (line.trim().isNotEmpty) onLine(line, isError: true);
      }
    }).asFuture<void>();
    final code = await process.exitCode;
    await Future.wait([outDone, errDone]);
    return code;
  }
}

/// Analyzes the host Windows, macOS, or Linux environment to detect installed
/// prerequisites, missing tools, PATH configuration, and code editors.
class SystemAnalyzer {
  SystemAnalyzer({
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

  static DesktopOs _detectOs() {
    if (Platform.isWindows) return DesktopOs.windows;
    if (Platform.isMacOS) return DesktopOs.macos;
    return DesktopOs.linux;
  }

  /// Checks whether a parsed semantic version [version] satisfies Quds's
  /// minimum requirement `>=3.3.0 <4.0.0`.
  static bool isDartVersionSupported(String? version) {
    if (version == null) return false;
    final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version.trim());
    if (match == null) return false;
    final major = int.parse(match.group(1)!);
    final minor = int.parse(match.group(2)!);
    return major == 3 && minor >= 3;
  }

  /// Parses the first `X.Y.Z` semantic version from command output.
  static String? extractSemver(String text) =>
      RegExp(r'\b(\d+\.\d+\.\d+)\b').firstMatch(text)?.group(1);

  /// Returns the recommended prerequisite install command for [toolId] on [os].
  static PrerequisiteAction prerequisiteFor(String toolId, DesktopOs os) {
    switch (toolId) {
      case 'dart':
        return switch (os) {
          DesktopOs.windows => const PrerequisiteAction(
              titleAr: 'تثبيت Dart SDK عبر winget',
              titleEn: 'Install Dart SDK via winget',
              command: 'winget install --id Google.DartSDK -e',
              downloadUrl: 'https://dart.dev/get-dart',
              executable: 'winget',
              arguments: [
                'install',
                '--id',
                'Google.DartSDK',
                '-e',
                '--accept-package-agreements',
                '--accept-source-agreements',
              ],
              canRunDirectly: true,
            ),
          DesktopOs.macos => const PrerequisiteAction(
              titleAr: 'تثبيت Dart SDK عبر Homebrew',
              titleEn: 'Install Dart SDK via Homebrew',
              command: 'brew tap dart-lang/dart && brew install dart',
              downloadUrl: 'https://dart.dev/get-dart',
              executable: 'sh',
              arguments: ['-c', 'brew tap dart-lang/dart && brew install dart'],
              canRunDirectly: true,
            ),
          DesktopOs.linux => const PrerequisiteAction(
              titleAr: 'تثبيت Dart SDK من مستودع Google الرسمي',
              titleEn: 'Install Dart SDK from Google APT repo',
              command:
                  'sudo apt-get update && sudo apt-get install -y apt-transport-https curl gnupg && curl -fsSL https://dl-ssl.google.com/linux/linux_signing_key.pub | sudo gpg --dearmor -o /usr/share/keyrings/dart.gpg && echo "deb [signed-by=/usr/share/keyrings/dart.gpg arch=\$(dpkg --print-architecture)] https://storage.googleapis.com/download.dartlang.org/linux/debian stable main" | sudo tee /etc/apt/sources.list.d/dart_stable.list && sudo apt-get update && sudo apt-get install -y dart',
              downloadUrl: 'https://dart.dev/get-dart',
            ),
        };
      case 'git':
        return switch (os) {
          DesktopOs.windows => const PrerequisiteAction(
              titleAr: 'تثبيت Git عبر winget',
              titleEn: 'Install Git via winget',
              command: 'winget install --id Git.Git -e',
              downloadUrl: 'https://git-scm.com/downloads',
              executable: 'winget',
              arguments: [
                'install',
                '--id',
                'Git.Git',
                '-e',
                '--accept-package-agreements',
                '--accept-source-agreements',
              ],
              canRunDirectly: true,
            ),
          DesktopOs.macos => const PrerequisiteAction(
              titleAr: 'تثبيت أدوات Git عبر Xcode CLT',
              titleEn: 'Install Git via Xcode Command Line Tools',
              command: 'xcode-select --install',
              downloadUrl: 'https://git-scm.com/download/mac',
              executable: 'xcode-select',
              arguments: ['--install'],
              canRunDirectly: true,
            ),
          DesktopOs.linux => const PrerequisiteAction(
              titleAr: 'تثبيت Git عبر apt',
              titleEn: 'Install Git via apt',
              command: 'sudo apt-get update && sudo apt-get install -y git',
              downloadUrl: 'https://git-scm.com/download/linux',
            ),
        };
      case 'flutter':
        return switch (os) {
          DesktopOs.windows => const PrerequisiteAction(
              titleAr: 'دليل تثبيت Flutter لنظام Windows',
              titleEn: 'Flutter Setup Guide for Windows',
              command: 'winget install --id Google.Flutter -e',
              downloadUrl:
                  'https://docs.flutter.dev/get-started/install/windows',
              executable: 'winget',
              arguments: [
                'install',
                '--id',
                'Google.Flutter',
                '-e',
                '--accept-package-agreements',
                '--accept-source-agreements',
              ],
              canRunDirectly: true,
            ),
          DesktopOs.macos => const PrerequisiteAction(
              titleAr: 'تثبيت Flutter عبر Homebrew',
              titleEn: 'Install Flutter via Homebrew',
              command: 'brew install --cask flutter',
              downloadUrl: 'https://docs.flutter.dev/get-started/install/macos',
              executable: 'brew',
              arguments: ['install', '--cask', 'flutter'],
              canRunDirectly: true,
            ),
          DesktopOs.linux => const PrerequisiteAction(
              titleAr: 'دليل تثبيت Flutter لنظام Linux',
              titleEn: 'Flutter Setup Guide for Linux',
              command: 'sudo snap install flutter --classic',
              downloadUrl: 'https://docs.flutter.dev/get-started/install/linux',
            ),
        };
      default:
        return const PrerequisiteAction(
          titleAr: 'فتح الموقع الرسمي',
          titleEn: 'Open Official Guide',
          command: 'dart pub global activate quds $defaultQudsVersion',
          downloadUrl: 'https://pub.dev/packages/quds',
        );
    }
  }

  /// Default directory where `qweb panel` manages Quds Web sites.
  static String defaultQwebSitesRoot(String home, DesktopOs os) {
    final sep = os == DesktopOs.windows ? r'\' : '/';
    return '$home${sep}quds_sites';
  }

  /// Default OS-standard install directory for the Quds Web Control desktop app.
  static String defaultQudsControlInstallDir(
    String home,
    DesktopOs os, [
    Map<String, String> env = const {},
  ]) {
    switch (os) {
      case DesktopOs.windows:
        final localAppData = env['LOCALAPPDATA'] ?? '$home\\AppData\\Local';
        return '$localAppData\\QudsWebControl';
      case DesktopOs.macos:
        return '$home/Applications/Quds Web Control.app';
      case DesktopOs.linux:
        return '$home/.local/share/quds-web-control';
    }
  }

  /// Legacy install directory used by Quds Control <= 3.x (detected for auto-upgrade).
  static String legacyQudsControlInstallDir(
    String home,
    DesktopOs os, [
    Map<String, String> env = const {},
  ]) {
    switch (os) {
      case DesktopOs.windows:
        final localAppData = env['LOCALAPPDATA'] ?? '$home\\AppData\\Local';
        return '$localAppData\\QudsControl';
      case DesktopOs.macos:
        return '$home/Applications/Quds Control.app';
      case DesktopOs.linux:
        return '$home/.local/share/quds-control';
    }
  }

  /// Default OS-standard install directory for the optional Quds Studio app.
  static String defaultQudsStudioInstallDir(
    String home,
    DesktopOs os, [
    Map<String, String> env = const {},
  ]) {
    switch (os) {
      case DesktopOs.windows:
        final localAppData = env['LOCALAPPDATA'] ?? '$home\\AppData\\Local';
        return '$localAppData\\QudsStudio';
      case DesktopOs.macos:
        return '$home/Applications/Quds Studio.app';
      case DesktopOs.linux:
        return '$home/.local/share/quds-studio';
    }
  }

  /// Default OS-standard install directory for the standalone Quds IDE desktop app.
  static String defaultQudsIdeInstallDir(
    String home,
    DesktopOs os, [
    Map<String, String> env = const {},
  ]) {
    switch (os) {
      case DesktopOs.windows:
        final localAppData = env['LOCALAPPDATA'] ?? '$home\\AppData\\Local';
        return '$localAppData\\QudsIDE';
      case DesktopOs.macos:
        return '$home/Applications/Quds IDE.app';
      case DesktopOs.linux:
        return '$home/.local/share/quds-ide';
    }
  }

  /// Default OS-standard install directory for the Quds Player (.qapp runtime) desktop app.
  static String defaultQudsPlayerInstallDir(
    String home,
    DesktopOs os, [
    Map<String, String> env = const {},
  ]) {
    switch (os) {
      case DesktopOs.windows:
        final localAppData = env['LOCALAPPDATA'] ?? '$home\\AppData\\Local';
        return '$localAppData\\QudsPlayer';
      case DesktopOs.macos:
        return '$home/Applications/Quds Player.app';
      case DesktopOs.linux:
        return '$home/.local/share/quds-player';
    }
  }

  /// Launches a desktop application cleanly in the background.
  Future<bool> launchApp(String targetPath) async {
    try {
      switch (_os) {
        case DesktopOs.windows:
          await Process.start(
            targetPath,
            const [],
            mode: ProcessStartMode.detached,
          );
          return true;
        case DesktopOs.macos:
          final res = await _runner.run('open', [targetPath]);
          return res.exitCode == 0;
        case DesktopOs.linux:
          await Process.start(
            targetPath,
            const [],
            mode: ProcessStartMode.detached,
          );
          return true;
      }
    } catch (_) {
      return false;
    }
  }

  /// Opens [url] in the system's default browser without external plugins.
  Future<bool> openUrl(String url) async {
    try {
      final result = switch (_os) {
        DesktopOs.windows => await _runner.run(
            'cmd',
            [
              '/c',
              'start',
              '',
              url,
            ],
            runInShell: true),
        DesktopOs.macos => await _runner.run('open', [url]),
        DesktopOs.linux => await _runner.run('xdg-open', [url]),
      };
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Runs a full non-blocking scan of the host environment.
  Future<SystemReport> scan() async {
    final home = _homeDir();
    final pubBin = _pubCacheBin(home);
    final pathOnEnv = _isDirOnPath(pubBin);

    final flutterCheck = await _checkFlutter();
    final dartCheck = await _checkDart(flutterExePath: flutterCheck.path);
    final gitCheck = await _checkGit();
    final qudsResult = await _checkQuds(pubBin, dartCheck.path);
    final qwebCheck = await _checkQweb(home, pubBin);
    final qudsIdeCheck = await _checkQudsIde(home);
    final qudsPlayerCheck = await _checkQudsPlayer(home);
    final qudsControlCheck = await _checkQudsControl(home);
    final qudsStudioCheck = await _checkQudsStudio(home);
    final editors = await _scanEditors(home);
    final localRepo = _detectLocalQudsRepo();

    final osLabel = switch (_os) {
      DesktopOs.windows => 'Windows',
      DesktopOs.macos => 'macOS',
      DesktopOs.linux => 'Linux',
    };

    return SystemReport(
      os: _os,
      osLabel: osLabel,
      homeDir: home,
      pubCacheBin: pubBin,
      pubCacheBinOnPath: pathOnEnv,
      dartCheck: dartCheck,
      gitCheck: gitCheck,
      flutterCheck: flutterCheck,
      qudsCheck: qudsResult.$1,
      qwebCheck: qwebCheck,
      qudsIdeCheck: qudsIdeCheck,
      qudsPlayerCheck: qudsPlayerCheck,
      qudsControlCheck: qudsControlCheck,
      qudsStudioCheck: qudsStudioCheck,
      legacyQudsLangActive: qudsResult.$2,
      editors: editors,
      detectedLocalRepo: localRepo,
      scannedAt: DateTime.now(),
    );
  }

  String _homeDir() {
    if (_os == DesktopOs.windows) {
      return _env['USERPROFILE'] ?? _env['HOME'] ?? r'C:\Users\Public';
    }
    return _env['HOME'] ?? _env['USERPROFILE'] ?? '/tmp';
  }

  String _pubCacheBin(String home) {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final custom = _env['PUB_CACHE'];
    if (custom != null && custom.isNotEmpty) {
      final normalized = _os == DesktopOs.windows
          ? custom.replaceAll('/', r'\').replaceAll(RegExp(r'\\+$'), '')
          : custom.replaceAll(RegExp(r'/+$'), '');
      return '$normalized${sep}bin';
    }
    if (_os == DesktopOs.windows) {
      final local = _env['LOCALAPPDATA'] ?? '$home${sep}AppData${sep}Local';
      return '$local${sep}Pub${sep}Cache${sep}bin';
    }
    return '$home$sep.pub-cache${sep}bin';
  }

  bool _isDirOnPath(String dir) {
    final rawPath = _env['PATH'] ?? _env['Path'] ?? '';
    final sep = _os == DesktopOs.windows ? ';' : ':';
    String norm(String p) => p
        .trim()
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
    final target = norm(dir);
    return rawPath.split(sep).any((entry) => norm(entry) == target);
  }

  bool _needsShell(String exe) {
    if (_os != DesktopOs.windows) return false;
    final lower = exe.toLowerCase();
    return lower.endsWith('.bat') || lower.endsWith('.cmd');
  }

  String? _findCommand(
    List<String> names, {
    List<String> extraDirs = const [],
  }) {
    final rawPath = _env['PATH'] ?? _env['Path'] ?? '';
    final sep = _os == DesktopOs.windows ? ';' : ':';
    final pathSep = _os == DesktopOs.windows ? r'\' : '/';
    final dirs = [
      ...rawPath.split(sep).where((d) => d.trim().isNotEmpty),
      ...extraDirs,
    ];
    // On Windows, NEVER match extensionless files (e.g. Flutter's Unix bash
    // `flutter` / `dart` scripts sitting next to `flutter.bat` / `dart.bat`),
    // because CreateProcess cannot execute Unix shell scripts.
    final suffixes =
        _os == DesktopOs.windows ? const ['.exe', '.cmd', '.bat'] : const [''];
    for (final dir in dirs) {
      final cleanDir = dir.trim().replaceAll('"', '');
      for (final name in names) {
        for (final ext in suffixes) {
          final candidate = '$cleanDir$pathSep$name$ext';
          if (File(candidate).existsSync()) return candidate;
        }
      }
    }
    return null;
  }

  List<String> _collectDartCandidates({String? flutterExePath}) {
    final pathSep = _os == DesktopOs.windows ? r'\' : '/';
    final seen = <String>{};
    final out = <String>[];

    void addIfExists(String path) {
      final norm = _os == DesktopOs.windows ? path.toLowerCase() : path;
      if (seen.add(norm) && File(path).existsSync()) {
        out.add(path);
      }
    }

    // 1. If Flutter is installed, prefer its native bundled `dart-sdk/bin/dart(.exe)`.
    if (flutterExePath != null && flutterExePath.isNotEmpty) {
      final flutterBinDir = File(flutterExePath).parent.path;
      final dartExeName = _os == DesktopOs.windows ? 'dart.exe' : 'dart';
      addIfExists(
        '$flutterBinDir${pathSep}cache${pathSep}dart-sdk${pathSep}bin$pathSep$dartExeName',
      );
    }

    // 2. Check PATH and well-known Dart / Flutter SDK directories.
    final extra = _os == DesktopOs.windows
        ? [
            r'C:\tools\dart-sdk\bin',
            r'C:\src\flutter\bin\cache\dart-sdk\bin',
            r'C:\flutter\bin\cache\dart-sdk\bin',
            '${_homeDir()}\\flutter\\bin\\cache\\dart-sdk\\bin',
            '${_homeDir()}\\develop\\flutter\\bin\\cache\\dart-sdk\\bin',
            '${_homeDir()}\\development\\flutter\\bin\\cache\\dart-sdk\\bin',
          ]
        : [
            '/opt/flutter/bin/cache/dart-sdk/bin',
            '/usr/lib/dart/bin',
            '/opt/homebrew/bin',
            '/usr/local/bin',
            '${_homeDir()}/flutter/bin/cache/dart-sdk/bin',
            '${_homeDir()}/develop/flutter/bin/cache/dart-sdk/bin',
          ];

    final found = _findCommand(['dart'], extraDirs: extra);
    if (found != null) {
      // If PATH points to `<flutter>/bin/dart.bat`, prefer its native `dart.exe`
      // sibling under `cache/dart-sdk/bin/dart.exe` when available.
      if (_os == DesktopOs.windows &&
          found.toLowerCase().endsWith(r'\dart.bat')) {
        final binDir = File(found).parent.path;
        addIfExists('$binDir\\cache\\dart-sdk\\bin\\dart.exe');
      }
      addIfExists(found);
    }

    // 3. Also check all extraDirs directly for a native dart binary as fallback.
    final dartExeName = _os == DesktopOs.windows ? 'dart.exe' : 'dart';
    for (final dir in extra) {
      addIfExists('$dir$pathSep$dartExeName');
    }
    return out;
  }

  Future<SystemCheckItem> _checkDart({String? flutterExePath}) async {
    final candidates = _collectDartCandidates(flutterExePath: flutterExePath);
    if (candidates.isEmpty) {
      return SystemCheckItem(
        id: 'dart',
        nameAr: 'حزمة Dart SDK',
        nameEn: 'Dart SDK',
        status: CheckStatus.missing,
        detailAr: 'مطلوب Dart 3.3.0 أو أحدث لتشغيل مترجم لغة قدس.',
        detailEn: 'Dart 3.3.0 or newer is required to run the Quds compiler.',
        requiredForQuds: true,
        action: prerequisiteFor('dart', _os),
      );
    }

    SystemCheckItem? olderMatch;
    for (final exe in candidates) {
      try {
        final res = await _runner.run(
            exe,
            [
              '--version',
            ],
            runInShell: _needsShell(exe));
        final combined = '${res.stdout} ${res.stderr}'.trim();
        final ver = extractSemver(combined);
        if (isDartVersionSupported(ver)) {
          final viaFlutter = exe.toLowerCase().contains('flutter');
          return SystemCheckItem(
            id: 'dart',
            nameAr: 'حزمة Dart SDK',
            nameEn: 'Dart SDK',
            status: CheckStatus.ready,
            version: ver,
            path: exe,
            detailAr: viaFlutter
                ? 'الإصدار $ver متوافق تماماً (مضمّن عبر Flutter SDK).'
                : 'الإصدار $ver متوافق تماماً مع لغة قدس.',
            detailEn: viaFlutter
                ? 'Version $ver is fully compatible (via Flutter SDK).'
                : 'Version $ver is fully compatible with Quds.',
            requiredForQuds: true,
          );
        }
        olderMatch ??= SystemCheckItem(
          id: 'dart',
          nameAr: 'حزمة Dart SDK',
          nameEn: 'Dart SDK',
          status: CheckStatus.warning,
          version: ver,
          path: exe,
          detailAr:
              'الإصدار الموجود (${ver ?? 'غير معروف'}) أقدم من 3.3.0. يلزم التحديث قبل التثبيت.',
          detailEn:
              'Found version (${ver ?? 'unknown'}) is older than 3.3.0. Please upgrade first.',
          requiredForQuds: true,
          action: prerequisiteFor('dart', _os),
        );
      } catch (_) {
        // Try next candidate before giving up.
      }
    }

    if (olderMatch != null) return olderMatch;
    return SystemCheckItem(
      id: 'dart',
      nameAr: 'حزمة Dart SDK',
      nameEn: 'Dart SDK',
      status: CheckStatus.missing,
      detailAr: 'تعذر تشغيل dart. يرجى تثبيت Dart SDK 3.3+.',
      detailEn: 'Could not execute dart. Please install Dart SDK 3.3+.',
      requiredForQuds: true,
      action: prerequisiteFor('dart', _os),
    );
  }

  Future<SystemCheckItem> _checkGit() async {
    final exe = _findCommand(['git']);
    if (exe == null) {
      return SystemCheckItem(
        id: 'git',
        nameAr: 'أداة Git',
        nameEn: 'Git',
        status: CheckStatus.warning,
        detailAr: 'موصى به لاعتماديات حزم Git والتحديث من GitHub.',
        detailEn: 'Recommended for Git package dependencies and updates.',
        action: prerequisiteFor('git', _os),
      );
    }
    try {
      final res = await _runner.run(exe, ['--version']);
      final ver = extractSemver('${res.stdout} ${res.stderr}');
      return SystemCheckItem(
        id: 'git',
        nameAr: 'أداة Git',
        nameEn: 'Git',
        status: CheckStatus.ready,
        version: ver,
        path: exe,
        detailAr: 'مثبّت وجاهز (${ver ?? 'Git'}).',
        detailEn: 'Installed and ready (${ver ?? 'Git'}).',
      );
    } catch (_) {
      return SystemCheckItem(
        id: 'git',
        nameAr: 'أداة Git',
        nameEn: 'Git',
        status: CheckStatus.warning,
        detailAr: 'لم يستجب git؛ يُنصح بإعادة تثبيته.',
        detailEn: 'git did not respond; reinstalling is recommended.',
        action: prerequisiteFor('git', _os),
      );
    }
  }

  Future<SystemCheckItem> _checkFlutter() async {
    final extra = _os == DesktopOs.windows
        ? [
            r'C:\src\flutter\bin',
            r'C:\flutter\bin',
            '${_homeDir()}\\flutter\\bin',
            '${_homeDir()}\\develop\\flutter\\bin',
            '${_homeDir()}\\development\\flutter\\bin',
          ]
        : [
            '/opt/flutter/bin',
            '${_homeDir()}/flutter/bin',
            '${_homeDir()}/develop/flutter/bin',
            '/opt/homebrew/bin',
          ];
    final exe = _findCommand(['flutter'], extraDirs: extra);
    if (exe == null) {
      return SystemCheckItem(
        id: 'flutter',
        nameAr: 'إطار Flutter SDK (اختياري)',
        nameEn: 'Flutter SDK (Optional)',
        status: CheckStatus.optional,
        detailAr: 'مطلوب فقط عند بناء تطبيقات واجهة رسومية بـ Flutter + قدس.',
        detailEn: 'Only needed if you plan to build Flutter UI apps with Quds.',
        action: prerequisiteFor('flutter', _os),
      );
    }
    String? ver;
    // Fast version check from flutter/version file before spawning flutter CLI.
    try {
      final binDir = File(exe).parent;
      final versionFile = File(
        '${binDir.parent.path}${Platform.pathSeparator}version',
      );
      if (versionFile.existsSync()) {
        ver = extractSemver(versionFile.readAsStringSync());
      }
    } catch (_) {}
    if (ver == null) {
      try {
        final res = await _runner.run(
          exe,
          ['--version'],
          runInShell: _needsShell(exe),
          timeout: const Duration(seconds: 12),
        );
        ver = extractSemver('${res.stdout} ${res.stderr}');
      } catch (_) {}
    }
    return SystemCheckItem(
      id: 'flutter',
      nameAr: 'إطار Flutter SDK (اختياري)',
      nameEn: 'Flutter SDK (Optional)',
      status: CheckStatus.ready,
      version: ver,
      path: exe,
      detailAr: 'جاهز لتطوير تطبيقات Flutter بلغة قدس (${ver ?? 'Flutter'}).',
      detailEn: 'Ready for Flutter apps written in Quds (${ver ?? 'Flutter'}).',
    );
  }

  Future<(SystemCheckItem, bool)> _checkQuds(
    String pubBin,
    String? dartExe,
  ) async {
    var legacy = false;
    if (dartExe != null) {
      try {
        final listRes = await _runner.run(
            dartExe,
            [
              'pub',
              'global',
              'list',
            ],
            runInShell: _needsShell(dartExe));
        final text = '${listRes.stdout}';
        if (RegExp(r'^quds_lang\b', multiLine: true).hasMatch(text)) {
          legacy = true;
        }
      } catch (_) {}
    }

    final exe = _findCommand(['quds'], extraDirs: [pubBin]);
    if (exe == null) {
      return (
        SystemCheckItem(
          id: 'quds',
          nameAr: 'أداة لغة قدس (Quds CLI)',
          nameEn: 'Quds CLI',
          status: CheckStatus.missing,
          detailAr: legacy
              ? 'وُجد تفعيل قديم باسم quds_lang؛ سيستبدله المثبّت بحزمة quds الحديثة.'
              : 'غير مثبّتة بعد — جاهزة للتثبيت الآن.',
          detailEn: legacy
              ? 'Legacy `quds_lang` activation detected; will migrate cleanly to `quds`.'
              : 'Not installed yet — ready to install now.',
        ),
        legacy,
      );
    }

    String? ver;
    try {
      final res = await _runner.run(
          exe,
          [
            '--version',
          ],
          runInShell: _os == DesktopOs.windows);
      final match = RegExp(r'Quds CLI\s+([^\s(]+)').firstMatch('${res.stdout}');
      ver = match?.group(1);
    } catch (_) {}

    final onPath = _isDirOnPath(pubBin) || _findCommand(['quds']) != null;
    if (legacy) {
      return (
        SystemCheckItem(
          id: 'quds',
          nameAr: 'أداة لغة قدس (Quds CLI)',
          nameEn: 'Quds CLI',
          status: CheckStatus.warning,
          version: ver,
          path: exe,
          detailAr:
              'وُجد تفعيل قديم (quds_lang) — سيُحدّث تلقائياً إلى quds $defaultQudsVersion.',
          detailEn:
              'Legacy `quds_lang` detected — will upgrade cleanly to `quds $defaultQudsVersion`.',
        ),
        true,
      );
    }
    return (
      SystemCheckItem(
        id: 'quds',
        nameAr: 'أداة لغة قدس (Quds CLI)',
        nameEn: 'Quds CLI',
        status: onPath ? CheckStatus.ready : CheckStatus.warning,
        version: ver,
        path: exe,
        detailAr: onPath
            ? 'مثبّتة (${ver ?? 'quds'}) ومتاحة في PATH.'
            : 'مثبّتة (${ver ?? 'quds'}) لكن مجلد pub-cache/bin غير مضاف إلى PATH.',
        detailEn: onPath
            ? 'Installed (${ver ?? 'quds'}) and available on PATH.'
            : 'Installed (${ver ?? 'quds'}), but pub-cache/bin is not yet on PATH.',
      ),
      false,
    );
  }

  Future<SystemCheckItem> _checkQweb(String home, String pubBin) async {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    final exe = _findCommand(['qweb'], extraDirs: [pubBin]);
    final confFile = File('$home$sep.quds${sep}web${sep}qweb.conf.json');
    final panelDir = Directory('$home$sep.quds${sep}web${sep}panel');
    final configured = confFile.existsSync() || panelDir.existsSync();

    if (exe == null) {
      return const SystemCheckItem(
        id: 'qweb',
        nameAr: 'محرك الويب Quds Web (qweb)',
        nameEn: 'Quds Web CLI (qweb)',
        status: CheckStatus.missing,
        detailAr:
            'غير مثبّت بعد — سيُثبّت وتُعدّ لوحة التحكم qweb panel تلقائياً.',
        detailEn:
            'Not installed yet — will install and configure `qweb panel`.',
      );
    }

    String? ver;
    try {
      final res = await _runner.run(
          exe,
          [
            '--version',
          ],
          runInShell: _os == DesktopOs.windows);
      final match = RegExp(r'Quds CLI\s+([^\s(]+)').firstMatch('${res.stdout}');
      ver = match?.group(1);
    } catch (_) {}

    final onPath = _isDirOnPath(pubBin) || _findCommand(['qweb']) != null;
    if (onPath && configured) {
      return SystemCheckItem(
        id: 'qweb',
        nameAr: 'محرك الويب Quds Web (qweb)',
        nameEn: 'Quds Web CLI (qweb)',
        status: CheckStatus.ready,
        version: ver,
        path: exe,
        detailAr: 'مثبّت ومُعدّ مع لوحة التحكم qweb panel.',
        detailEn: 'Installed and configured with `qweb panel`.',
      );
    }
    return SystemCheckItem(
      id: 'qweb',
      nameAr: 'محرك الويب Quds Web (qweb)',
      nameEn: 'Quds Web CLI (qweb)',
      status: CheckStatus.warning,
      version: ver,
      path: exe,
      detailAr: configured
          ? 'مثبّت (${ver ?? 'qweb'}) لكنه يحتاج تفعيل PATH.'
          : 'مثبّت (${ver ?? 'qweb'}) — يمكن تهيئة لوحة التحكم ومجلد المواقع الآن.',
      detailEn: configured
          ? 'Installed (${ver ?? 'qweb'}), waiting for PATH setup.'
          : 'Installed (${ver ?? 'qweb'}) — panel & sites directory ready to configure.',
    );
  }

  Future<SystemCheckItem> _checkQudsControl(String home) async {
    final installDir = defaultQudsControlInstallDir(home, _os, _env);
    final legacyDir = legacyQudsControlInstallDir(home, _os, _env);
    String? detectedPath;
    String? detectedDir;
    var isLegacyInstall = false;

    switch (_os) {
      case DesktopOs.windows:
        final newExe = File('$installDir\\quds_control.exe');
        final oldExe = File('$legacyDir\\quds_control.exe');
        if (newExe.existsSync()) {
          detectedPath = newExe.path;
          detectedDir = installDir;
        } else if (oldExe.existsSync()) {
          detectedPath = oldExe.path;
          detectedDir = legacyDir;
          isLegacyInstall = true;
        }
      case DesktopOs.macos:
        final systemNew = Directory('/Applications/Quds Web Control.app');
        final userNew = Directory(installDir);
        final systemOld = Directory('/Applications/Quds Control.app');
        final userOld = Directory(legacyDir);
        if (systemNew.existsSync()) {
          detectedPath = systemNew.path;
          detectedDir = systemNew.path;
        } else if (userNew.existsSync()) {
          detectedPath = userNew.path;
          detectedDir = userNew.path;
        } else if (systemOld.existsSync()) {
          detectedPath = systemOld.path;
          detectedDir = systemOld.path;
          isLegacyInstall = true;
        } else if (userOld.existsSync()) {
          detectedPath = userOld.path;
          detectedDir = userOld.path;
          isLegacyInstall = true;
        }
      case DesktopOs.linux:
        final newBin = File('$installDir/quds_control');
        final newSym = File('$home/.local/bin/quds-web-control');
        final oldBin = File('$legacyDir/quds_control');
        final oldSym = File('$home/.local/bin/quds-control');
        if (newBin.existsSync()) {
          detectedPath = newBin.path;
          detectedDir = installDir;
        } else if (newSym.existsSync()) {
          detectedPath = newSym.path;
          detectedDir = installDir;
        } else if (oldBin.existsSync()) {
          detectedPath = oldBin.path;
          detectedDir = legacyDir;
          isLegacyInstall = true;
        } else if (oldSym.existsSync()) {
          detectedPath = oldSym.path;
          detectedDir = legacyDir;
          isLegacyInstall = true;
        }
    }

    final latest = await _releaseChecker.fetchLatestForOs(_os);
    final latestVer = latest?.version ?? _releaseChecker.bundledControlVersion;

    if (detectedPath != null) {
      final installedVer = (detectedDir != null
              ? QudsWebControlReleaseChecker.readInstalledVersion(detectedDir)
              : null) ??
          (isLegacyInstall ? '3.2.0' : null);

      final hasUpdate =
          isLegacyInstall || QudsSemver.isNewer(latestVer, installedVer);

      if (hasUpdate) {
        final curLabel = installedVer ?? 'legacy';
        return SystemCheckItem(
          id: 'quds_control',
          nameAr: 'تطبيق سطح المكتب Quds Web Control',
          nameEn: 'Quds Web Control Desktop App',
          status: CheckStatus.warning,
          version: curLabel,
          latestVersion: latestVer,
          updateAvailable: true,
          downloadUrl: latest?.downloadUrl,
          path: detectedPath,
          detailAr:
              'وُجد إصدار أقدم ($curLabel) — يتوفر تحديث جديد إلى Quds Web Control v$latestVer وسيتم تنزيله وتثبيته تلقائياً.',
          detailEn:
              'Older version ($curLabel) found — update available to Quds Web Control v$latestVer (will download & upgrade automatically).',
        );
      }

      return SystemCheckItem(
        id: 'quds_control',
        nameAr: 'تطبيق سطح المكتب Quds Web Control',
        nameEn: 'Quds Web Control Desktop App',
        status: CheckStatus.ready,
        version: installedVer ?? latestVer,
        latestVersion: latestVer,
        updateAvailable: false,
        downloadUrl: latest?.downloadUrl,
        path: detectedPath,
        detailAr:
            'مثبّت ومُحدّث (v${installedVer ?? latestVer}) لإدارة خوادم قدس البعيدة.',
        detailEn: 'Installed and up to date (v${installedVer ?? latestVer}).',
      );
    }

    return SystemCheckItem(
      id: 'quds_control',
      nameAr: 'تطبيق سطح المكتب Quds Web Control',
      nameEn: 'Quds Web Control Desktop App',
      status: CheckStatus.optional,
      latestVersion: latestVer,
      downloadUrl: latest?.downloadUrl,
      detailAr: latest != null
          ? 'غير مثبّت بعد — يتوفر الإصدار v$latestVer للتنزيل المباشر في الخطوة التالية.'
          : 'غير مثبّت بعد — يمكنك تفعيل خيار تثبيته على الجهاز في الخطوة التالية.',
      detailEn: latest != null
          ? 'Not installed yet — v$latestVer is ready for direct download in Setup Options.'
          : 'Not installed yet — enable installation in Setup Options.',
    );
  }

  Future<SystemCheckItem> _checkQudsStudio(String home) async {
    final installDir = defaultQudsStudioInstallDir(home, _os, _env);
    String? detectedPath;
    String? detectedDir;

    switch (_os) {
      case DesktopOs.windows:
        final exe = File('$installDir\\quds_studio.exe');
        if (exe.existsSync()) {
          detectedPath = exe.path;
          detectedDir = installDir;
        }
      case DesktopOs.macos:
        final sysApp = Directory('/Applications/Quds Studio.app');
        final userApp = Directory(installDir);
        if (sysApp.existsSync()) {
          detectedPath = sysApp.path;
          detectedDir = sysApp.path;
        } else if (userApp.existsSync()) {
          detectedPath = userApp.path;
          detectedDir = userApp.path;
        }
      case DesktopOs.linux:
        final bin = File('$installDir/quds_studio');
        final sym = File('$home/.local/bin/quds-studio');
        if (bin.existsSync()) {
          detectedPath = bin.path;
          detectedDir = installDir;
        } else if (sym.existsSync()) {
          detectedPath = sym.path;
          detectedDir = installDir;
        }
    }

    final latest = await _releaseChecker.fetchLatestStudioForOs(_os);
    final latestVer = latest?.version ?? _releaseChecker.bundledStudioVersion;

    if (detectedPath != null) {
      final installedVer = detectedDir != null
          ? QudsWebControlReleaseChecker.readInstalledStudioVersion(detectedDir)
          : null;
      final hasUpdate = QudsSemver.isNewer(latestVer, installedVer);
      if (hasUpdate) {
        final curLabel = installedVer ?? '0.9.0';
        return SystemCheckItem(
          id: 'quds_studio',
          nameAr: 'استوديو قُدس التفاعلي Quds Studio (اختياري)',
          nameEn: 'Quds Studio Interactive IDE (Optional)',
          status: CheckStatus.warning,
          version: curLabel,
          latestVersion: latestVer,
          updateAvailable: true,
          downloadUrl: latest?.downloadUrl,
          path: detectedPath,
          detailAr:
              'وُجد إصدار أقدم ($curLabel) — يتوفر تحديث جديد إلى Quds Studio v$latestVer.',
          detailEn:
              'Older version ($curLabel) found — update available to Quds Studio v$latestVer.',
        );
      }
      return SystemCheckItem(
        id: 'quds_studio',
        nameAr: 'استوديو قُدس التفاعلي Quds Studio (اختياري)',
        nameEn: 'Quds Studio Interactive IDE (Optional)',
        status: CheckStatus.ready,
        version: installedVer ?? latestVer,
        latestVersion: latestVer,
        updateAvailable: false,
        downloadUrl: latest?.downloadUrl,
        path: detectedPath,
        detailAr:
            'مثبّت وجاهز (v${installedVer ?? latestVer}) — استعرض 72 لعبة و347 مثالاً للغة قُدس.',
        detailEn:
            'Installed and ready (v${installedVer ?? latestVer}) — explore 72 games & 347 examples.',
      );
    }

    return SystemCheckItem(
      id: 'quds_studio',
      nameAr: 'استوديو قُدس التفاعلي Quds Studio (اختياري)',
      nameEn: 'Quds Studio Interactive IDE (Optional)',
      status: CheckStatus.optional,
      latestVersion: latestVer,
      downloadUrl: latest?.downloadUrl,
      detailAr:
          'اختياري (غير إلزامي) — نسخة جاهزة لتجربة اللغة ومشاهدة أكوادها مباشرةً.',
      detailEn:
          'Optional (not required) — prebuilt interactive IDE to try Quds and inspect live code.',
    );
  }

  Future<SystemCheckItem> _checkQudsIde(String home) async {
    final installDir = defaultQudsIdeInstallDir(home, _os, _env);
    String? detectedPath;
    String? detectedDir;

    switch (_os) {
      case DesktopOs.windows:
        final exe = File('$installDir\\quds_ide.exe');
        if (exe.existsSync()) {
          detectedPath = exe.path;
          detectedDir = installDir;
        }
      case DesktopOs.macos:
        final sysApp = Directory('/Applications/Quds IDE.app');
        final sysAlt = Directory('/Applications/quds_ide.app');
        final userApp = Directory(installDir);
        if (sysApp.existsSync()) {
          detectedPath = sysApp.path;
          detectedDir = sysApp.path;
        } else if (sysAlt.existsSync()) {
          detectedPath = sysAlt.path;
          detectedDir = sysAlt.path;
        } else if (userApp.existsSync()) {
          detectedPath = userApp.path;
          detectedDir = userApp.path;
        }
      case DesktopOs.linux:
        final bin = File('$installDir/quds_ide');
        final sym = File('$home/.local/bin/quds-ide');
        if (bin.existsSync()) {
          detectedPath = bin.path;
          detectedDir = installDir;
        } else if (sym.existsSync()) {
          detectedPath = sym.path;
          detectedDir = installDir;
        }
    }

    final latest = await _releaseChecker.fetchLatestIdeForOs(_os);
    final latestVer = latest?.version ?? _releaseChecker.bundledIdeVersion;

    if (detectedPath != null) {
      final installedVer = detectedDir != null
          ? QudsWebControlReleaseChecker.readInstalledIdeVersion(detectedDir)
          : null;
      final hasUpdate = QudsSemver.isNewer(latestVer, installedVer);
      if (hasUpdate) {
        final curLabel = installedVer ?? '2.0.0';
        return SystemCheckItem(
          id: 'quds_ide',
          nameAr: 'بيئة التطوير المتكاملة Quds IDE',
          nameEn: 'Quds IDE Desktop App',
          status: CheckStatus.warning,
          version: curLabel,
          latestVersion: latestVer,
          updateAvailable: true,
          downloadUrl: latest?.downloadUrl,
          path: detectedPath,
          detailAr:
              'وُجد إصدار أقدم ($curLabel) — يتوفر تحديث جديد إلى Quds IDE v$latestVer.',
          detailEn:
              'Older version ($curLabel) found — update available to Quds IDE v$latestVer.',
        );
      }
      return SystemCheckItem(
        id: 'quds_ide',
        nameAr: 'بيئة التطوير المتكاملة Quds IDE',
        nameEn: 'Quds IDE Desktop App',
        status: CheckStatus.ready,
        version: installedVer ?? latestVer,
        latestVersion: latestVer,
        updateAvailable: false,
        downloadUrl: latest?.downloadUrl,
        path: detectedPath,
        detailAr:
            'مثبّت ومُحدّث (v${installedVer ?? latestVer}) — شجرة ملفات، مستكشف pub.dev بـ 4 مستويات، معاينة حية، وتصدير .qapp.',
        detailEn:
            'Installed and up to date (v${installedVer ?? latestVer}) — project tree, 4-tier pub.dev explorer, live preview & .qapp export.',
      );
    }

    return SystemCheckItem(
      id: 'quds_ide',
      nameAr: 'بيئة التطوير المتكاملة Quds IDE',
      nameEn: 'Quds IDE Desktop App',
      status: CheckStatus.optional,
      latestVersion: latestVer,
      downloadUrl: latest?.downloadUrl,
      detailAr: latest != null
          ? 'غير مثبّت بعد — يتوفر الإصدار v$latestVer للتثبيت المباشر في الخطوة التالية.'
          : 'بيئة التطوير الكاملة لكتابة وتجربة وتصدير مشاريع قدس (.qapp / ويب / 2D-3D).',
      detailEn: latest != null
          ? 'Not installed yet — v$latestVer is ready for direct install in Setup Options.'
          : 'Standalone Quds IDE for apps, 2D/3D games, web servers, pub.dev packages & signed .qapp bundles.',
    );
  }

  Future<SystemCheckItem> _checkQudsPlayer(String home) async {
    final installDir = defaultQudsPlayerInstallDir(home, _os, _env);
    String? detectedPath;
    String? detectedDir;

    switch (_os) {
      case DesktopOs.windows:
        final exe = File('$installDir\\quds_player.exe');
        if (exe.existsSync()) {
          detectedPath = exe.path;
          detectedDir = installDir;
        }
      case DesktopOs.macos:
        final sysApp = Directory('/Applications/Quds Player.app');
        final sysAlt = Directory('/Applications/quds_player.app');
        final userApp = Directory(installDir);
        if (sysApp.existsSync()) {
          detectedPath = sysApp.path;
          detectedDir = sysApp.path;
        } else if (sysAlt.existsSync()) {
          detectedPath = sysAlt.path;
          detectedDir = sysAlt.path;
        } else if (userApp.existsSync()) {
          detectedPath = userApp.path;
          detectedDir = userApp.path;
        }
      case DesktopOs.linux:
        final bin = File('$installDir/quds_player');
        final sym = File('$home/.local/bin/quds-player');
        if (bin.existsSync()) {
          detectedPath = bin.path;
          detectedDir = installDir;
        } else if (sym.existsSync()) {
          detectedPath = sym.path;
          detectedDir = installDir;
        }
    }

    final latest = await _releaseChecker.fetchLatestPlayerForOs(_os);
    final latestVer = latest?.version ?? _releaseChecker.bundledPlayerVersion;

    if (detectedPath != null) {
      final installedVer = detectedDir != null
          ? QudsWebControlReleaseChecker.readInstalledPlayerVersion(detectedDir)
          : null;
      final hasUpdate = QudsSemver.isNewer(latestVer, installedVer);
      if (hasUpdate) {
        final curLabel = installedVer ?? '1.4.0';
        return SystemCheckItem(
          id: 'quds_player',
          nameAr: 'مشغّل حزم قدس Quds Player (Runtime)',
          nameEn: 'Quds Player (.qapp Runtime)',
          status: CheckStatus.warning,
          version: curLabel,
          latestVersion: latestVer,
          updateAvailable: true,
          downloadUrl: latest?.downloadUrl,
          path: detectedPath,
          detailAr:
              'وُجد إصدار أقدم ($curLabel) — يتوفر تحديث جديد إلى Quds Player v$latestVer.',
          detailEn:
              'Older version ($curLabel) found — update available to Quds Player v$latestVer.',
        );
      }
      return SystemCheckItem(
        id: 'quds_player',
        nameAr: 'مشغّل حزم قدس Quds Player (Runtime)',
        nameEn: 'Quds Player (.qapp Runtime)',
        status: CheckStatus.ready,
        version: installedVer ?? latestVer,
        latestVersion: latestVer,
        updateAvailable: false,
        downloadUrl: latest?.downloadUrl,
        path: detectedPath,
        detailAr:
            'مثبّت ومُحدّث (v${installedVer ?? latestVer}) — يشغّل حزم .qapp الموقّعة مع 28 صلاحية وخدمات خلفية.',
        detailEn:
            'Installed and up to date (v${installedVer ?? latestVer}) — runs signed .qapp bundles with 28 capabilities & services.',
      );
    }

    return SystemCheckItem(
      id: 'quds_player',
      nameAr: 'مشغّل حزم قدس Quds Player (Runtime)',
      nameEn: 'Quds Player (.qapp Runtime)',
      status: CheckStatus.optional,
      latestVersion: latestVer,
      downloadUrl: latest?.downloadUrl,
      detailAr: latest != null
          ? 'غير مثبّت بعد — يتوفر الإصدار v$latestVer للتثبيت المباشر في الخطوة التالية.'
          : 'مشغّل حزم .qapp الرسمي مع نظام 28 صلاحية موحّدة وطبقة توافق quds:channels.',
      detailEn: latest != null
          ? 'Not installed yet — v$latestVer is ready for direct install in Setup Options.'
          : 'Universal .qapp executable launcher with 28 unified capabilities, multi-instance & quds:channels shims.',
    );
  }

  Future<List<EditorStatus>> _scanEditors(String home) async {
    final sep = _os == DesktopOs.windows ? r'\' : '/';
    String? findExtVersion(String extensionsDir) {
      final dir = Directory(extensionsDir);
      if (!dir.existsSync()) return null;
      final versions = <String>[];
      try {
        for (final entry in dir.listSync(followLinks: false)) {
          final name = entry.uri.pathSegments
              .where((s) => s.isNotEmpty)
              .last
              .toLowerCase();
          if (name.startsWith('quds-lang.quds-')) {
            versions.add(name.substring('quds-lang.quds-'.length));
          }
        }
      } catch (_) {}
      if (versions.isEmpty) return null;
      versions.sort();
      return versions.last;
    }

    EditorStatus checkVsFamily({
      required String id,
      required String name,
      required List<String> commands,
      required String dotFolder,
    }) {
      final cli = _findCommand(commands);
      final folderExists = Directory('$home$sep$dotFolder').existsSync();
      final extVer = findExtVersion('$home$sep$dotFolder${sep}extensions');
      return EditorStatus(
        id: id,
        name: name,
        category: 'vscode',
        detected: cli != null || folderExists,
        extensionInstalled: extVer != null,
        extensionVersion: extVer,
        cliPath: cli,
      );
    }

    final editors = <EditorStatus>[
      checkVsFamily(
        id: 'vscode',
        name: 'Visual Studio Code',
        commands: ['code'],
        dotFolder: '.vscode',
      ),
      checkVsFamily(
        id: 'cursor',
        name: 'Cursor',
        commands: ['cursor'],
        dotFolder: '.cursor',
      ),
      checkVsFamily(
        id: 'antigravity',
        name: 'Antigravity IDE',
        commands: ['antigravity-ide', 'antigravity'],
        dotFolder: '.antigravity-ide',
      ),
      checkVsFamily(
        id: 'windsurf',
        name: 'Windsurf',
        commands: ['windsurf'],
        dotFolder: '.windsurf',
      ),
      checkVsFamily(
        id: 'vscodium',
        name: 'VSCodium',
        commands: ['codium'],
        dotFolder: '.vscode-oss',
      ),
      checkVsFamily(
        id: 'vscode-insiders',
        name: 'VS Code Insiders',
        commands: ['code-insiders'],
        dotFolder: '.vscode-insiders',
      ),
    ];

    // JetBrains / Android Studio detection
    final jbRoots = switch (_os) {
      DesktopOs.windows => [
          '${_env['APPDATA'] ?? '$home\\AppData\\Roaming'}\\Google',
          '${_env['APPDATA'] ?? '$home\\AppData\\Roaming'}\\JetBrains',
        ],
      DesktopOs.macos => [
          '$home/Library/Application Support/Google',
          '$home/Library/Application Support/JetBrains',
        ],
      DesktopOs.linux => [
          '${_env['XDG_CONFIG_HOME'] ?? '$home/.config'}/Google',
          '${_env['XDG_CONFIG_HOME'] ?? '$home/.config'}/JetBrains',
        ],
    };
    var jbDetected = false;
    var jbConfigured = false;
    for (final root in jbRoots) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      try {
        for (final child in dir.listSync(followLinks: false)) {
          if (child is! Directory) continue;
          jbDetected = true;
          final tm = File('${child.path}${sep}options${sep}textmate.xml');
          if (tm.existsSync() &&
              tm.readAsStringSync().contains('.quds${sep}editor')) {
            jbConfigured = true;
          }
        }
      } catch (_) {}
    }
    editors.add(
      EditorStatus(
        id: 'jetbrains',
        name: 'Android Studio / JetBrains',
        category: 'jetbrains',
        detected: jbDetected,
        extensionInstalled: jbConfigured,
      ),
    );

    // Claude Code detection
    final claudeCli = _findCommand(['claude']);
    final claudeDir = Directory('$home$sep.claude');
    final claudeSkill = File(
      '$home$sep.claude${sep}skills${sep}quds${sep}SKILL.md',
    );
    editors.add(
      EditorStatus(
        id: 'claude',
        name: 'Claude Code',
        category: 'claude',
        detected: claudeCli != null || claudeDir.existsSync(),
        extensionInstalled: claudeSkill.existsSync(),
        cliPath: claudeCli,
      ),
    );

    return editors;
  }

  String? _detectLocalQudsRepo() {
    var current = Directory.current.absolute;
    for (var i = 0; i < 4; i++) {
      final pubspec = File(
        '${current.path}${Platform.pathSeparator}pubspec.yaml',
      );
      final binQuds = File(
        '${current.path}${Platform.pathSeparator}bin${Platform.pathSeparator}quds.dart',
      );
      if (pubspec.existsSync() && binQuds.existsSync()) {
        final text = pubspec.readAsStringSync();
        if (RegExp(r'^name:\s*quds\s*$', multiLine: true).hasMatch(text)) {
          return current.path;
        }
      }
      final parent = current.parent;
      if (parent.path == current.path) break;
      current = parent;
    }
    return null;
  }
}
