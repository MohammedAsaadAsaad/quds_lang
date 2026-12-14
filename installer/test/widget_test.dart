import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_installer/src/installer_engine.dart';
import 'package:quds_installer/src/models.dart';
import 'package:quds_installer/src/release_checker.dart';
import 'package:quds_installer/src/system_analyzer.dart';
import 'package:quds_installer/src/wizard_ui.dart';

class _FakeCommandRunner implements CommandRunner {
  _FakeCommandRunner({this.exitCodes = const {}});

  final Map<String, int> exitCodes;
  final List<String> invoked = [];

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final cmd = '$executable ${arguments.join(' ')}'.trim();
    invoked.add(cmd);
    return ProcessResult(0, exitCodes[executable] ?? 0, 'ok', '');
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
    final cmd = '$executable ${arguments.join(' ')}'.trim();
    invoked.add(cmd);
    onLine('Simulated output for: $cmd', isError: false);
    final code = exitCodes[cmd] ?? exitCodes[executable] ?? 0;
    return code;
  }
}

class _TarDelegatingFakeRunner extends _FakeCommandRunner {
  @override
  Future<int> stream(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    required void Function(String line, {required bool isError}) onLine,
  }) async {
    if (executable == 'tar') {
      return const SystemCommandRunner().stream(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        environment: environment,
        runInShell: runInShell,
        onLine: onLine,
      );
    }
    return super.stream(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
      runInShell: runInShell,
      onLine: onLine,
    );
  }
}

class _DartVersionFakeRunner extends _FakeCommandRunner {
  _DartVersionFakeRunner({required this.dartVersionOutput});

  final String dartVersionOutput;

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    invoked.add('$executable ${arguments.join(' ')}'.trim());
    if (executable.toLowerCase().contains('dart') &&
        arguments.contains('--version')) {
      return ProcessResult(0, 0, '', dartVersionOutput);
    }
    return ProcessResult(0, 0, 'ok', '');
  }
}

class _StubAnalyzer extends SystemAnalyzer {
  _StubAnalyzer(this._report) : super(osOverride: _report.os);

  final SystemReport _report;

  @override
  Future<SystemReport> scan() async => _report;
}

SystemReport _sampleReport({
  required bool dartReady,
  bool legacyActive = false,
  DesktopOs os = DesktopOs.windows,
  String? homeDir,
}) {
  final effectiveHome = homeDir ?? r'C:\Users\dev';
  return SystemReport(
    os: os,
    osLabel: switch (os) {
      DesktopOs.windows => 'Windows',
      DesktopOs.macos => 'macOS',
      DesktopOs.linux => 'Linux',
    },
    homeDir: effectiveHome,
    pubCacheBin: '$effectiveHome\\AppData\\Local\\Pub\\Cache\\bin',
    pubCacheBinOnPath: false,
    dartCheck: dartReady
        ? const SystemCheckItem(
            id: 'dart',
            nameAr: 'حزمة Dart SDK',
            nameEn: 'Dart SDK',
            status: CheckStatus.ready,
            version: '3.8.0',
            path: r'C:\tools\dart-sdk\bin\dart.exe',
            detailAr: 'الإصدار 3.8.0 متوافق تماماً مع لغة قدس.',
            detailEn: 'Version 3.8.0 is fully compatible with Quds.',
            requiredForQuds: true,
          )
        : SystemCheckItem(
            id: 'dart',
            nameAr: 'حزمة Dart SDK',
            nameEn: 'Dart SDK',
            status: CheckStatus.missing,
            detailAr: 'مطلوب Dart 3.3.0 أو أحدث لتشغيل مترجم لغة قدس.',
            detailEn:
                'Dart 3.3.0 or newer is required to run the Quds compiler.',
            requiredForQuds: true,
            action: SystemAnalyzer.prerequisiteFor('dart', os),
          ),
    gitCheck: const SystemCheckItem(
      id: 'git',
      nameAr: 'أداة Git',
      nameEn: 'Git',
      status: CheckStatus.ready,
      version: '2.47.0',
      path: r'C:\Program Files\Git\cmd\git.exe',
      detailAr: 'مثبّت وجاهز (2.47.0).',
      detailEn: 'Installed and ready (2.47.0).',
    ),
    flutterCheck: const SystemCheckItem(
      id: 'flutter',
      nameAr: 'إطار Flutter SDK (اختياري)',
      nameEn: 'Flutter SDK (Optional)',
      status: CheckStatus.optional,
      detailAr: 'مطلوب فقط عند بناء تطبيقات واجهة رسومية بـ Flutter + قدس.',
      detailEn: 'Only needed if you plan to build Flutter UI apps with Quds.',
    ),
    qudsCheck: const SystemCheckItem(
      id: 'quds',
      nameAr: 'أداة لغة قدس (Quds CLI)',
      nameEn: 'Quds CLI',
      status: CheckStatus.missing,
      detailAr: 'غير مثبّتة بعد — جاهزة للتثبيت الآن.',
      detailEn: 'Not installed yet — ready to install now.',
    ),
    legacyQudsLangActive: legacyActive,
    editors: const [
      EditorStatus(
        id: 'vscode',
        name: 'Visual Studio Code',
        category: 'vscode',
        detected: true,
        extensionInstalled: false,
      ),
      EditorStatus(
        id: 'cursor',
        name: 'Cursor',
        category: 'vscode',
        detected: true,
        extensionInstalled: true,
        extensionVersion: '0.1.0',
      ),
      EditorStatus(
        id: 'jetbrains',
        name: 'Android Studio / JetBrains',
        category: 'jetbrains',
        detected: false,
        extensionInstalled: false,
      ),
      EditorStatus(
        id: 'claude',
        name: 'Claude Code',
        category: 'claude',
        detected: false,
        extensionInstalled: false,
      ),
    ],
    scannedAt: DateTime(2026, 11, 26),
  );
}

void main() {
  group('SystemAnalyzer helpers', () {
    test('validates Dart SDK semver compatibility (>=3.3.0 <4.0.0)', () {
      expect(SystemAnalyzer.isDartVersionSupported('3.3.0'), isTrue);
      expect(SystemAnalyzer.isDartVersionSupported('3.14.0'), isTrue);
      expect(SystemAnalyzer.isDartVersionSupported('3.2.9'), isFalse);
      expect(SystemAnalyzer.isDartVersionSupported('2.19.6'), isFalse);
      expect(SystemAnalyzer.isDartVersionSupported('4.0.0'), isFalse);
      expect(SystemAnalyzer.isDartVersionSupported(null), isFalse);
    });

    test('extracts semantic versions from tool output', () {
      expect(
        SystemAnalyzer.extractSemver('Dart SDK version: 3.14.0 (stable)'),
        '3.14.0',
      );
      expect(
        SystemAnalyzer.extractSemver('git version 2.47.1.windows.1'),
        '2.47.1',
      );
      expect(SystemAnalyzer.extractSemver('no version here'), isNull);
    });

    test(
      'provides OS-specific prerequisite actions for Windows, macOS, Linux',
      () {
        final winDart = SystemAnalyzer.prerequisiteFor(
          'dart',
          DesktopOs.windows,
        );
        expect(winDart.command, contains('winget install'));
        expect(winDart.command, contains('Google.DartSDK'));
        expect(winDart.canRunDirectly, isTrue);

        final macDart = SystemAnalyzer.prerequisiteFor('dart', DesktopOs.macos);
        expect(macDart.command, contains('brew install dart'));
        expect(macDart.canRunDirectly, isTrue);

        final linuxDart = SystemAnalyzer.prerequisiteFor(
          'dart',
          DesktopOs.linux,
        );
        expect(linuxDart.command, contains('apt-get install'));
        expect(linuxDart.canRunDirectly, isFalse);
      },
    );

    test(
      'Windows scan ignores extensionless Unix flutter/dart scripts and resolves Flutter-bundled dart.exe',
      () async {
        final tmp = Directory.systemTemp.createTempSync('quds_win_flutter_');
        addTearDown(() => tmp.deleteSync(recursive: true));

        final flutterBin = Directory('${tmp.path}\\flutter\\bin')
          ..createSync(recursive: true);
        final dartSdkBin = Directory(
          '${tmp.path}\\flutter\\bin\\cache\\dart-sdk\\bin',
        )..createSync(recursive: true);
        // Simulate Flutter on Windows: extensionless Unix scripts + Windows .bat + native dart.exe
        File('${flutterBin.path}\\flutter')
            .writeAsStringSync('#!/usr/bin/env bash');
        File('${flutterBin.path}\\flutter.bat').writeAsStringSync('@echo off');
        File('${flutterBin.path}\\dart')
            .writeAsStringSync('#!/usr/bin/env bash');
        File('${flutterBin.path}\\dart.bat').writeAsStringSync('@echo off');
        File('${dartSdkBin.path}\\dart.exe').writeAsStringSync('MZ');
        File('${tmp.path}\\flutter\\version').writeAsStringSync('3.50.1');

        final runner = _DartVersionFakeRunner(
          dartVersionOutput: 'Dart SDK version: 3.14.0 (stable)',
        );
        final analyzer = SystemAnalyzer(
          runner: runner,
          osOverride: DesktopOs.windows,
          environmentOverride: {
            'PATH': flutterBin.path,
            'USERPROFILE': tmp.path,
            'LOCALAPPDATA': '${tmp.path}\\AppData\\Local',
          },
        );

        final report = await analyzer.scan();
        expect(report.flutterCheck.status, CheckStatus.ready);
        expect(report.flutterCheck.path, endsWith('flutter.bat'));
        expect(report.dartCheck.status, CheckStatus.ready);
        expect(report.dartCheck.version, '3.14.0');
        expect(report.dartCheck.path, endsWith('dart.exe'));
        expect(report.canInstallQuds, isTrue);
      },
      skip: !Platform.isWindows
          ? 'Simulates Windows backslash PATH & .bat/.exe resolution'
          : null,
    );
  });

  group('InstallerEngine', () {
    test(
      'builds ordered steps and executes activation, PATH, editors, doctor',
      () async {
        final tmpHome = Directory.systemTemp.createTempSync('quds_inst_home_');
        addTearDown(() => tmpHome.deleteSync(recursive: true));
        final runner = _FakeCommandRunner();
        final engine = InstallerEngine(
          runner: runner,
          osOverride: DesktopOs.windows,
        );
        final report = _sampleReport(
          dartReady: true,
          legacyActive: true,
          homeDir: tmpHome.path,
        );
        final plan = InstallPlan(
          source: InstallSource.pubDev,
          qudsVersion: defaultQudsVersion,
          addToPath: true,
          removeLegacyQudsLang: true,
          installEditorSupport: true,
          selectedEditorIds: {'vscode', 'cursor'},
          runVerification: true,
        );

        final steps = engine.buildSteps(plan);
        expect(steps.map((s) => s.id).toList(), [
          'legacy',
          'activate',
          'path',
          'qweb_setup',
          'editors',
          'verify',
        ]);

        final logs = <LogEntry>[];
        List<InstallStepProgress> latestSteps = [];
        final ok = await engine.execute(
          report: report,
          plan: plan,
          onStepsChanged: (s) => latestSteps = s,
          onLog: logs.add,
        );

        expect(ok, isTrue);
        expect(latestSteps.every((s) => s.state == StepRunState.done), isTrue);
        expect(
          runner.invoked.any(
            (c) => c.contains('pub global deactivate quds_lang'),
          ),
          isTrue,
        );
        expect(
          runner.invoked.any(
            (c) => c.contains('pub global activate quds $defaultQudsVersion'),
          ),
          isTrue,
        );
        expect(runner.invoked.any((c) => c.contains('powershell')), isTrue);
        expect(runner.invoked.any((c) => c.contains('qweb --version')), isTrue);
        expect(runner.invoked.any((c) => c.contains('quds install')), isTrue);
        expect(runner.invoked.any((c) => c.contains('quds doctor')), isTrue);
        expect(logs, isNotEmpty);
      },
    );

    test(
        'configures qweb panel files and installs Quds Control bundle with Linux desktop shortcut',
        () async {
      final tempRoot = Directory.systemTemp.createTempSync('quds_inst_e2e_');
      addTearDown(() {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      });
      final fakeHome = Directory('${tempRoot.path}/home')..createSync();
      final fakePubBin = Directory('${fakeHome.path}/.pub-cache/bin')
        ..createSync(recursive: true);
      final fakeRepo = Directory('${tempRoot.path}/repo')..createSync();
      final prebuiltBundle = Directory(
        '${fakeRepo.path}/tools/quds_control/build/linux/x64/release/bundle',
      )..createSync(recursive: true);
      File('${prebuiltBundle.path}/quds_control')
          .writeAsStringSync('#!/bin/sh\necho Quds Control\n');
      final iconDir = Directory(
        '${fakeRepo.path}/tools/quds_control/assets/icon',
      )..createSync(recursive: true);
      File('${iconDir.path}/app_icon.png')
          .writeAsBytesSync([0x89, 0x50, 0x4E, 0x47]);

      final runner = _FakeCommandRunner();
      final engine = InstallerEngine(
        runner: runner,
        osOverride: DesktopOs.linux,
      );
      final report = SystemReport(
        os: DesktopOs.linux,
        osLabel: 'Linux',
        homeDir: fakeHome.path,
        pubCacheBin: fakePubBin.path,
        pubCacheBinOnPath: true,
        dartCheck: const SystemCheckItem(
          id: 'dart',
          nameAr: 'Dart',
          nameEn: 'Dart',
          status: CheckStatus.ready,
          version: '3.8.0',
          path: '/usr/bin/dart',
          detailAr: 'ok',
          detailEn: 'ok',
          requiredForQuds: true,
        ),
        gitCheck: const SystemCheckItem(
          id: 'git',
          nameAr: 'Git',
          nameEn: 'Git',
          status: CheckStatus.ready,
          version: '2.47.0',
          path: '/usr/bin/git',
          detailAr: 'ok',
          detailEn: 'ok',
        ),
        flutterCheck: const SystemCheckItem(
          id: 'flutter',
          nameAr: 'Flutter',
          nameEn: 'Flutter',
          status: CheckStatus.ready,
          version: '3.35.0',
          path: '/opt/flutter/bin/flutter',
          detailAr: 'ok',
          detailEn: 'ok',
        ),
        qudsCheck: const SystemCheckItem(
          id: 'quds',
          nameAr: 'Quds',
          nameEn: 'Quds',
          status: CheckStatus.missing,
          detailAr: 'missing',
          detailEn: 'missing',
        ),
        legacyQudsLangActive: false,
        editors: const [],
        detectedLocalRepo: fakeRepo.path,
        scannedAt: DateTime(2026, 11, 29),
      );

      final customSites = '${fakeHome.path}/my_quds_sites';
      final plan = InstallPlan(
        source: InstallSource.localPath,
        qudsVersion: defaultQudsVersion,
        localRepoPath: fakeRepo.path,
        addToPath: false,
        removeLegacyQudsLang: false,
        installEditorSupport: false,
        selectedEditorIds: const {},
        runVerification: true,
        setupQweb: true,
        configureQwebPanel: true,
        qwebPanelHost: '127.0.0.1',
        qwebPanelPort: 9191,
        qwebSitesRoot: customSites,
        qwebAdminUser: 'qudsadmin',
        installQudsControl: true,
        createDesktopShortcut: true,
      );

      List<InstallStepProgress> latestSteps = [];
      final ok = await engine.execute(
        report: report,
        plan: plan,
        onStepsChanged: (s) => latestSteps = s,
        onLog: (_) {},
      );

      expect(ok, isTrue);
      expect(
        latestSteps.firstWhere((s) => s.id == 'qweb_setup').state,
        StepRunState.done,
      );
      expect(
        latestSteps.firstWhere((s) => s.id == 'quds_control').state,
        StepRunState.done,
      );

      // Verify qweb configuration files written on disk
      final confFile = File('${fakeHome.path}/.quds/web/qweb.conf.json');
      expect(confFile.existsSync(), isTrue);
      final confJson =
          jsonDecode(confFile.readAsStringSync()) as Map<String, dynamic>;
      final panelCfg = confJson['panel'] as Map<String, dynamic>;
      expect(panelCfg['port'], 9191);
      expect(panelCfg['adminUser'], 'qudsadmin');
      expect(panelCfg['sitesRoot'], customSites);
      expect(Directory(customSites).existsSync(), isTrue);
      expect(
        File('${fakeHome.path}/.quds/web/start-panel.sh').existsSync(),
        isTrue,
      );
      expect(
        File('${fakeHome.path}/.config/systemd/user/qweb-panel.service')
            .existsSync(),
        isTrue,
      );

      // Verify Quds Web Control installed + symlinks + .desktop launcher + version stamp
      final installedBin = File(
        '${fakeHome.path}/.local/share/quds-web-control/quds_control',
      );
      expect(installedBin.existsSync(), isTrue);
      expect(engine.lastInstalledQudsControlPath, installedBin.path);
      expect(
        Link('${fakeHome.path}/.local/bin/quds-web-control').existsSync(),
        isTrue,
      );
      expect(
        Link('${fakeHome.path}/.local/bin/quds-control').existsSync(),
        isTrue,
      );
      final desktopFile = File(
        '${fakeHome.path}/.local/share/applications/quds-web-control.desktop',
      );
      expect(desktopFile.existsSync(), isTrue);
      expect(desktopFile.readAsStringSync(), contains('Name=Quds Web Control'));
      expect(
        QudsWebControlReleaseChecker.readInstalledVersion(
          '${fakeHome.path}/.local/share/quds-web-control',
        ),
        isNotNull,
      );
    });

    test(
        'detects legacy Quds Control and auto-downloads newer Quds Web Control release',
        () async {
      expect(QudsSemver.isNewer('4.0.0+6', '3.2.0+5'), isTrue);
      expect(QudsSemver.isNewer('4.0.0+6', '4.0.0+6'), isFalse);

      final fakeHome = Directory.systemTemp.createTempSync('quds_upd_home_');
      final fakePayload = Directory.systemTemp.createTempSync('quds_upd_pkg_');
      addTearDown(() {
        if (fakeHome.existsSync()) fakeHome.deleteSync(recursive: true);
        if (fakePayload.existsSync()) fakePayload.deleteSync(recursive: true);
      });

      // Simulate existing legacy Quds Control 3.2.0 installed on Linux
      final legacyDir = Directory('${fakeHome.path}/.local/share/quds-control')
        ..createSync(recursive: true);
      File('${legacyDir.path}/quds_control').writeAsStringSync('#!/bin/sh\n');

      // Build a real .tar.gz archive for v4.0.0+6
      final stageDir = Directory('${fakePayload.path}/bundle')
        ..createSync(recursive: true);
      File('${stageDir.path}/quds_control')
          .writeAsStringSync('#!/bin/sh\necho Quds Web Control 4.0.0\n');
      final tarFile = File(
        '${fakePayload.path}/Quds-Web-Control-Linux-x64.tar.gz',
      );
      final tarRes = await Process.run('tar', [
        '-czf',
        tarFile.path,
        '-C',
        stageDir.path,
        '.',
      ]);
      expect(tarRes.exitCode, 0);
      final archiveBytes = tarFile.readAsBytesSync();

      final checker = QudsWebControlReleaseChecker(
        fetchReleasesOverride: () async => [
          {
            'tag_name': 'v0.1.0-alpha.8',
            'name': 'Quds Web Control v4.0.0+6',
            'body': 'Includes Quds Web Control v4.0.0+6',
            'assets': [
              {
                'name': 'Quds-Web-Control-Linux-x64.tar.gz',
                'browser_download_url':
                    'https://example.test/Quds-Web-Control-Linux-x64.tar.gz',
              },
            ],
          },
        ],
        downloadBytesOverride: (url) async => archiveBytes,
      );

      final analyzer = SystemAnalyzer(
        runner: _FakeCommandRunner(),
        osOverride: DesktopOs.linux,
        environmentOverride: {'HOME': fakeHome.path, 'PATH': ''},
        releaseChecker: checker,
      );
      final scanned = await analyzer.scan();
      expect(scanned.qudsControlCheck.updateAvailable, isTrue);
      expect(scanned.qudsControlCheck.latestVersion, '4.0.0+6');
      expect(scanned.qudsControlCheck.status, CheckStatus.warning);
      expect(
        scanned.qudsControlCheck.downloadUrl,
        'https://example.test/Quds-Web-Control-Linux-x64.tar.gz',
      );

      // Execute installer with real `tar` extraction (works on Linux, macOS & Windows)
      // while stubbing `dart` activation & `chmod` so the test never depends on `/usr/bin/true`.
      final engine = InstallerEngine(
        runner: _TarDelegatingFakeRunner(),
        osOverride: DesktopOs.linux,
        environmentOverride: {'HOME': fakeHome.path, 'PATH': ''},
        releaseChecker: checker,
      );
      final plan = const InstallPlan(
        source: InstallSource.pubDev,
        qudsVersion: defaultQudsVersion,
        addToPath: false,
        removeLegacyQudsLang: false,
        installEditorSupport: false,
        selectedEditorIds: {},
        runVerification: false,
        setupQweb: false,
        configureQwebPanel: false,
        installQudsControl: true,
        createDesktopShortcut: true,
      );
      // Run only the quds_control upgrade step by feeding a minimal report
      final upgradeReport = SystemReport(
        os: DesktopOs.linux,
        osLabel: 'Linux',
        homeDir: fakeHome.path,
        pubCacheBin: '${fakeHome.path}/.pub-cache/bin',
        pubCacheBinOnPath: true,
        dartCheck: const SystemCheckItem(
          id: 'dart',
          nameAr: 'Dart',
          nameEn: 'Dart',
          status: CheckStatus.ready,
          version: '3.5.0',
          path: 'dart',
          detailAr: 'ok',
          detailEn: 'ok',
          requiredForQuds: true,
        ),
        gitCheck: scanned.gitCheck,
        flutterCheck: scanned.flutterCheck,
        qudsCheck: scanned.qudsCheck,
        qwebCheck: scanned.qwebCheck,
        qudsControlCheck: scanned.qudsControlCheck,
        legacyQudsLangActive: false,
        editors: const [],
        scannedAt: DateTime(2026, 11, 30),
      );

      final ok = await engine.execute(
        report: upgradeReport,
        plan: plan,
        onStepsChanged: (_) {},
        onLog: (_) {},
      );
      expect(ok, isTrue);

      // Verify downloaded v4.0.0+6 installed cleanly with version stamp
      final newInstallDir = '${fakeHome.path}/.local/share/quds-web-control';
      expect(
        File('$newInstallDir/quds_control').readAsStringSync(),
        contains('Quds Web Control 4.0.0'),
      );
      expect(
        QudsWebControlReleaseChecker.readInstalledVersion(newInstallDir),
        '4.0.0+6',
      );

      // Re-scan: now detected as up to date (updateAvailable == false, ready!)
      final afterScan = await analyzer.scan();
      expect(afterScan.qudsControlCheck.updateAvailable, isFalse);
      expect(afterScan.qudsControlCheck.status, CheckStatus.ready);
    });

    test(
      'stops and marks activate step failed when activation exits non-zero',
      () async {
        final runner = _FakeCommandRunner(
          exitCodes: {r'C:\tools\dart-sdk\bin\dart.exe': 65},
        );
        final engine = InstallerEngine(
          runner: runner,
          osOverride: DesktopOs.windows,
        );
        final report = _sampleReport(dartReady: true);
        final plan = InstallPlan(
          source: InstallSource.pubDev,
          qudsVersion: defaultQudsVersion,
          addToPath: true,
          removeLegacyQudsLang: false,
          installEditorSupport: true,
          selectedEditorIds: {'vscode'},
          runVerification: true,
        );

        List<InstallStepProgress> latestSteps = [];
        final ok = await engine.execute(
          report: report,
          plan: plan,
          onStepsChanged: (s) => latestSteps = s,
          onLog: (_) {},
        );

        expect(ok, isFalse);
        expect(
          latestSteps.firstWhere((s) => s.id == 'activate').state,
          StepRunState.failed,
        );
      },
    );
  });

  group('QudsInstallerApp widget flow', () {
    testWidgets(
      'shows prerequisite helper and blocks Next when Dart SDK is missing',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final analyzer = _StubAnalyzer(_sampleReport(dartReady: false));
        final engine = InstallerEngine(
          runner: _FakeCommandRunner(),
          osOverride: DesktopOs.windows,
        );

        await tester.pumpWidget(
          QudsInstallerApp(
            analyzer: analyzer,
            engine: engine,
            enableAmbientAnimations: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('مثبّت لغة قدس'), findsOneWidget);
        expect(find.byKey(const Key('prereq-helper-panel')), findsOneWidget);

        // Next button must be disabled until Dart SDK is ready.
        final nextBtn = tester.widget<FilledButton>(
          find.byKey(const Key('next-to-options-btn')),
        );
        expect(nextBtn.onPressed, isNull);

        // Switch language to English LTR & theme to Light cleanly.
        await tester.tap(find.byKey(const Key('toggle-language-btn')));
        await tester.pumpAndSettle();
        expect(find.text('Quds Installer'), findsOneWidget);

        await tester.tap(find.byKey(const Key('toggle-theme-btn')));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'walks through all 4 steps including qweb configuration & Quds Control option',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final analyzer = _StubAnalyzer(_sampleReport(dartReady: true));
        final runner = _FakeCommandRunner();
        final engine = InstallerEngine(
          runner: runner,
          osOverride: DesktopOs.windows,
        );
        var closed = false;

        await tester.pumpWidget(
          QudsInstallerApp(
            analyzer: analyzer,
            engine: engine,
            enableAmbientAnimations: false,
            onClose: () => closed = true,
          ),
        );
        await tester.pumpAndSettle();

        // Step 1 shows qweb & all 4 Developer Tools checks
        expect(find.text('محرك الويب Quds Web (qweb)'), findsOneWidget);
        expect(find.text('بيئة التطوير المتكاملة Quds IDE'), findsOneWidget);
        expect(
          find.text('مشغّل حزم قدس Quds Player (Runtime)'),
          findsOneWidget,
        );
        expect(
          find.text('استوديو قُدس التفاعلي Quds Studio (اختياري)'),
          findsOneWidget,
        );
        expect(find.text('تطبيق سطح المكتب Quds Web Control'), findsOneWidget);

        // Step 1 -> Step 2
        await tester.tap(find.byKey(const Key('next-to-options-btn')));
        await tester.pumpAndSettle();
        expect(find.text('مصدر التثبيت'), findsOneWidget);
        expect(find.byKey(const Key('toggle-setup-qweb')), findsOneWidget);
        expect(find.byKey(const Key('toggle-qweb-panel')), findsOneWidget);
        expect(find.byKey(const Key('toggle-all-dev-tools')), findsOneWidget);
        expect(
          find.byKey(const Key('toggle-install-quds-ide')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('toggle-install-quds-player')),
          findsOneWidget,
        );
        final studioSwitch = tester.widget<SwitchListTile>(
          find.byKey(const Key('toggle-install-quds-studio')),
        );
        expect(
          studioSwitch.value,
          isFalse,
          reason: 'Quds Studio installation must be optional (not forced)',
        );
        expect(
          find.byKey(const Key('toggle-install-quds-control')),
          findsOneWidget,
        );

        // Step 2 -> Step 3 -> Step 4 (simulated runner completes immediately)
        await tester.tap(find.byKey(const Key('start-install-btn')));
        await tester.pumpAndSettle();

        expect(find.text('تم تثبيت لغة قدس بنجاح!'), findsOneWidget);
        expect(find.text('quds create hello_quds'), findsOneWidget);
        expect(find.text('quds create --f my_app'), findsOneWidget);
        expect(find.text('qweb serve --port 8080'), findsOneWidget);

        await tester.tap(find.byKey(const Key('finish-close-btn')));
        await tester.pumpAndSettle();
        expect(closed, isTrue);
      },
    );

    test(
        'installs optional prebuilt Quds Studio bundle, symlink, desktop entry & version stamp',
        () async {
      final tmpHome = Directory.systemTemp.createTempSync('quds_studio_home_');
      final fakeRepo = Directory('${tmpHome.path}/repo');
      final fakeStudioDir = Directory('${fakeRepo.path}/tools/quds_studio')
        ..createSync(recursive: true);
      File('${fakeStudioDir.path}/pubspec.yaml')
          .writeAsStringSync('name: quds_studio\n');
      final prebuiltDir = Directory(
        '${fakeStudioDir.path}/build/linux/x64/release/bundle',
      )..createSync(recursive: true);
      File('${prebuiltDir.path}/quds_studio')
          .writeAsStringSync('#!/bin/sh\necho Quds Studio Ready\n');

      try {
        final runner = _FakeCommandRunner();
        final engine = InstallerEngine(
          runner: runner,
          osOverride: DesktopOs.linux,
          environmentOverride: {'HOME': tmpHome.path},
          releaseChecker: QudsWebControlReleaseChecker(
            fetchReleasesOverride: () async => const [],
          ),
        );
        final report = SystemReport(
          os: DesktopOs.linux,
          osLabel: 'Linux',
          homeDir: tmpHome.path,
          pubCacheBin: '${tmpHome.path}/.pub-cache/bin',
          pubCacheBinOnPath: true,
          dartCheck: const SystemCheckItem(
            id: 'dart',
            nameAr: 'Dart',
            nameEn: 'Dart',
            status: CheckStatus.ready,
            detailAr: 'OK',
            detailEn: 'OK',
            path: 'dart',
            requiredForQuds: true,
          ),
          gitCheck: const SystemCheckItem(
            id: 'git',
            nameAr: 'Git',
            nameEn: 'Git',
            status: CheckStatus.ready,
            detailAr: 'OK',
            detailEn: 'OK',
          ),
          flutterCheck: const SystemCheckItem(
            id: 'flutter',
            nameAr: 'Flutter',
            nameEn: 'Flutter',
            status: CheckStatus.optional,
            detailAr: 'Optional',
            detailEn: 'Optional',
          ),
          qudsCheck: const SystemCheckItem(
            id: 'quds',
            nameAr: 'Quds',
            nameEn: 'Quds',
            status: CheckStatus.missing,
            detailAr: 'Missing',
            detailEn: 'Missing',
          ),
          legacyQudsLangActive: false,
          editors: const [],
          detectedLocalRepo: fakeRepo.path,
          scannedAt: DateTime.now(),
        );
        final plan = InstallPlan(
          source: InstallSource.pubDev,
          qudsVersion: '',
          localRepoPath: fakeRepo.path,
          addToPath: false,
          removeLegacyQudsLang: false,
          installEditorSupport: false,
          selectedEditorIds: const {},
          runVerification: false,
          setupQweb: false,
          installQudsControl: false,
          installQudsStudio: true,
          createStudioShortcut: true,
        );

        final ok = await engine.execute(
          report: report,
          plan: plan,
          onStepsChanged: (_) {},
          onLog: (_) {},
        );
        expect(ok, isTrue);

        final installedBin = File(
          '${tmpHome.path}/.local/share/quds-studio/quds_studio',
        );
        expect(installedBin.existsSync(), isTrue);
        expect(engine.lastInstalledQudsStudioPath, installedBin.path);
        expect(
          Link('${tmpHome.path}/.local/bin/quds-studio').existsSync(),
          isTrue,
        );
        final desktopFile = File(
          '${tmpHome.path}/.local/share/applications/quds-studio.desktop',
        );
        expect(desktopFile.existsSync(), isTrue);
        expect(desktopFile.readAsStringSync(), contains('Name=Quds Studio'));
        expect(
          QudsWebControlReleaseChecker.readInstalledStudioVersion(
            '${tmpHome.path}/.local/share/quds-studio',
          ),
          isNotNull,
        );
      } finally {
        tmpHome.deleteSync(recursive: true);
      }
    });

    test(
        'installs prebuilt Quds IDE and Quds Player bundles with symlinks, shortcuts, .qapp MIME & analyzer detection',
        () async {
      final tmpHome = Directory.systemTemp.createTempSync(
        'quds_devtools_home_',
      );
      final fakeRepo = Directory('${tmpHome.path}/repo');
      final fakeIdeDir = Directory('${fakeRepo.path}/tools/quds_ide')
        ..createSync(recursive: true);
      File('${fakeIdeDir.path}/pubspec.yaml')
          .writeAsStringSync('name: quds_ide\n');
      final prebuiltIde = Directory(
        '${fakeIdeDir.path}/build/linux/x64/release/bundle',
      )..createSync(recursive: true);
      File('${prebuiltIde.path}/quds_ide')
          .writeAsStringSync('#!/bin/sh\necho Quds IDE Ready\n');

      final fakePlayerDir = Directory('${fakeRepo.path}/runtime/quds_player')
        ..createSync(recursive: true);
      File('${fakePlayerDir.path}/pubspec.yaml')
          .writeAsStringSync('name: quds_player\n');
      final prebuiltPlayer = Directory(
        '${fakePlayerDir.path}/build/linux/x64/release/bundle',
      )..createSync(recursive: true);
      File('${prebuiltPlayer.path}/quds_player')
          .writeAsStringSync('#!/bin/sh\necho Quds Player Ready\n');

      try {
        final checker = QudsWebControlReleaseChecker(
          fetchReleasesOverride: () async => const [],
        );
        final runner = _FakeCommandRunner();
        final engine = InstallerEngine(
          runner: runner,
          osOverride: DesktopOs.linux,
          environmentOverride: {'HOME': tmpHome.path},
          releaseChecker: checker,
        );
        final report = SystemReport(
          os: DesktopOs.linux,
          osLabel: 'Linux',
          homeDir: tmpHome.path,
          pubCacheBin: '${tmpHome.path}/.pub-cache/bin',
          pubCacheBinOnPath: true,
          dartCheck: const SystemCheckItem(
            id: 'dart',
            nameAr: 'Dart',
            nameEn: 'Dart',
            status: CheckStatus.ready,
            detailAr: 'OK',
            detailEn: 'OK',
            path: 'dart',
            requiredForQuds: true,
          ),
          gitCheck: const SystemCheckItem(
            id: 'git',
            nameAr: 'Git',
            nameEn: 'Git',
            status: CheckStatus.ready,
            detailAr: 'OK',
            detailEn: 'OK',
          ),
          flutterCheck: const SystemCheckItem(
            id: 'flutter',
            nameAr: 'Flutter',
            nameEn: 'Flutter',
            status: CheckStatus.optional,
            detailAr: 'Optional',
            detailEn: 'Optional',
          ),
          qudsCheck: const SystemCheckItem(
            id: 'quds',
            nameAr: 'Quds',
            nameEn: 'Quds',
            status: CheckStatus.missing,
            detailAr: 'Missing',
            detailEn: 'Missing',
          ),
          legacyQudsLangActive: false,
          editors: const [],
          detectedLocalRepo: fakeRepo.path,
          scannedAt: DateTime.now(),
        );
        final plan = InstallPlan(
          source: InstallSource.pubDev,
          qudsVersion: defaultQudsVersion,
          localRepoPath: fakeRepo.path,
          addToPath: false,
          removeLegacyQudsLang: false,
          installEditorSupport: false,
          selectedEditorIds: const {},
          runVerification: false,
          setupQweb: false,
          installQudsIde: true,
          createIdeShortcut: true,
          installQudsPlayer: true,
          createPlayerShortcut: true,
          installQudsControl: false,
          installQudsStudio: false,
        );

        final steps = engine.buildSteps(plan);
        expect(steps.map((s) => s.id).toList(), [
          'activate',
          'quds_ide',
          'quds_player',
        ]);

        final ok = await engine.execute(
          report: report,
          plan: plan,
          onStepsChanged: (_) {},
          onLog: (_) {},
        );
        expect(ok, isTrue);

        // Verify Quds IDE installation
        final ideBin = File('${tmpHome.path}/.local/share/quds-ide/quds_ide');
        expect(ideBin.existsSync(), isTrue);
        expect(engine.lastInstalledQudsIdePath, ideBin.path);
        expect(
          Link('${tmpHome.path}/.local/bin/quds-ide').existsSync(),
          isTrue,
        );
        final ideDesktop = File(
          '${tmpHome.path}/.local/share/applications/quds-ide.desktop',
        );
        expect(ideDesktop.existsSync(), isTrue);
        expect(ideDesktop.readAsStringSync(), contains('Name=Quds IDE'));
        expect(
          QudsWebControlReleaseChecker.readInstalledIdeVersion(
            '${tmpHome.path}/.local/share/quds-ide',
          ),
          checker.bundledIdeVersion,
        );

        // Verify Quds Player installation + .qapp MIME registration
        final playerBin = File(
          '${tmpHome.path}/.local/share/quds-player/quds_player',
        );
        expect(playerBin.existsSync(), isTrue);
        expect(engine.lastInstalledQudsPlayerPath, playerBin.path);
        expect(
          Link('${tmpHome.path}/.local/bin/quds-player').existsSync(),
          isTrue,
        );
        final playerDesktop = File(
          '${tmpHome.path}/.local/share/applications/quds-player.desktop',
        );
        expect(playerDesktop.existsSync(), isTrue);
        expect(
          playerDesktop.readAsStringSync(),
          contains('MimeType=application/x-quds-app;'),
        );
        final mimeXml = File(
          '${tmpHome.path}/.local/share/mime/packages/quds-qapp.xml',
        );
        expect(mimeXml.existsSync(), isTrue);
        expect(mimeXml.readAsStringSync(), contains('*.qapp'));
        expect(
          QudsWebControlReleaseChecker.readInstalledPlayerVersion(
            '${tmpHome.path}/.local/share/quds-player',
          ),
          checker.bundledPlayerVersion,
        );

        // Verify SystemAnalyzer detects both installed & up to date
        final analyzer = SystemAnalyzer(
          runner: _FakeCommandRunner(),
          osOverride: DesktopOs.linux,
          environmentOverride: {'HOME': tmpHome.path, 'PATH': ''},
          releaseChecker: checker,
        );
        final rescanned = await analyzer.scan();
        expect(rescanned.qudsIdeCheck.status, CheckStatus.ready);
        expect(rescanned.qudsIdeCheck.updateAvailable, isFalse);
        expect(rescanned.qudsPlayerCheck.status, CheckStatus.ready);
        expect(rescanned.qudsPlayerCheck.updateAvailable, isFalse);
      } finally {
        tmpHome.deleteSync(recursive: true);
      }
    });

    test(
        'v2.3.0 targets Quds 0.3.0, bundles Quds IDE 3.7.7+29 / Player 2.4.0+21 / Studio 7.5.0+23, and detects native AOT CLI bundle',
        () {
      expect(defaultQudsVersion, '0.3.0');
      const checker = QudsWebControlReleaseChecker();
      expect(checker.bundledIdeVersion, '3.7.7+29');
      expect(checker.bundledPlayerVersion, '2.4.0+21');
      expect(checker.bundledStudioVersion, '7.5.0+23');

      final tmpDir = Directory.systemTemp.createTempSync('quds_aot_bundle_');
      try {
        File('${tmpDir.path}/quds').writeAsStringSync('#!/bin/sh\necho ok\n');
        File('${tmpDir.path}/quds.exe').writeAsStringSync('MZ');

        final linuxEngine = InstallerEngine(
          runner: _FakeCommandRunner(),
          osOverride: DesktopOs.linux,
        );
        expect(linuxEngine.hasPrebuiltAotCliBundle(tmpDir.path), isTrue);
        expect(
          linuxEngine.findPrebuiltAotCliBinary(tmpDir.path)?.path,
          endsWith('/quds'),
        );

        final winEngine = InstallerEngine(
          runner: _FakeCommandRunner(),
          osOverride: DesktopOs.windows,
        );
        expect(winEngine.hasPrebuiltAotCliBundle(tmpDir.path), isTrue);
        expect(
          winEngine.findPrebuiltAotCliBinary(tmpDir.path)?.path,
          endsWith('/quds.exe'),
        );

        final steps = linuxEngine.buildSteps(
          const InstallPlan(
            source: InstallSource.pubDev,
            qudsVersion: '0.3.0',
            addToPath: true,
            removeLegacyQudsLang: false,
            installEditorSupport: false,
            selectedEditorIds: {},
            runVerification: false,
            setupQweb: false,
            installAotCli: true,
          ),
        );
        expect(steps.map((s) => s.id), contains('aot_cli'));
      } finally {
        tmpDir.deleteSync(recursive: true);
      }
    });
  });
}
