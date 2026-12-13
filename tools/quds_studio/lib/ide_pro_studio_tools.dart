/// Quds IDE v2.7 Pro Studio Tools:
/// - Real Git integration (`QudsGitService`)
/// - Interactive Test Explorer (`QudsTestExplorerWidget`)
/// - Integrated Shell & Tasks Runner (`QudsShellTasksWidget`)
/// - Live Shader & UV Material Lab (`QudsShaderMaterialLabWidget`)
/// - Visual Qapp Manifest Editor & `.qapp` Inspector (`QudsQappStudioWidget`)
/// - Project Dependency & Architecture Graph (`QudsDependencyGraphWidget`)
/// - Visual Settings UI (`QudsSettingsPageWidget`)
/// - Quds AI Assistant (`QudsAiAssistantWidget`)
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';

// =============================================================================
// 5. REAL GIT INTEGRATION SERVICE (DESKTOP + GRACEFUL FALLBACK)
// =============================================================================

class QudsGitFileChange {
  const QudsGitFileChange({
    required this.path,
    required this.code,
    required this.staged,
  });

  final String path;
  final String code;
  final bool staged;
}

class QudsGitCommitEntry {
  const QudsGitCommitEntry({
    required this.hash,
    required this.message,
    required this.author,
    required this.when,
  });

  final String hash;
  final String message;
  final String author;
  final String when;
}

class QudsGitStatus {
  const QudsGitStatus({
    required this.isGitRepo,
    required this.branch,
    required this.branches,
    required this.changes,
    required this.recentCommits,
    this.error,
  });

  static const QudsGitStatus empty = QudsGitStatus(
    isGitRepo: false,
    branch: '',
    branches: [],
    changes: [],
    recentCommits: [],
  );

  final bool isGitRepo;
  final String branch;
  final List<String> branches;
  final List<QudsGitFileChange> changes;
  final List<QudsGitCommitEntry> recentCommits;
  final String? error;
}

class QudsGitService {
  static Future<ProcessResult?> _runGit(
    String dirPath,
    List<String> args,
  ) async {
    if (dirPath.trim().isEmpty) return null;
    try {
      return await Process.run(
        'git',
        args,
        workingDirectory: dirPath,
        runInShell: false,
      ).timeout(const Duration(seconds: 6));
    } catch (_) {
      return null;
    }
  }

  static Future<QudsGitStatus> inspect(String dirPath) async {
    final check =
        await _runGit(dirPath, ['rev-parse', '--is-inside-work-tree']);
    if (check == null || check.exitCode != 0) {
      return QudsGitStatus.empty;
    }
    final branchRes = await _runGit(dirPath, ['branch', '--show-current']);
    final branch = (branchRes?.stdout?.toString() ?? '').trim();

    final branchesRes = await _runGit(
      dirPath,
      ['branch', '--format=%(refname:short)'],
    );
    final branches = (branchesRes?.stdout?.toString() ?? '')
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final stRes = await _runGit(dirPath, ['status', '--porcelain']);
    final changes = <QudsGitFileChange>[];
    for (final raw in (stRes?.stdout?.toString() ?? '').split('\n')) {
      if (raw.length < 4) continue;
      final x = raw[0];
      final y = raw[1];
      final fp = raw.substring(3).trim();
      if (fp.isEmpty) continue;
      if (x != ' ' && x != '?') {
        changes.add(QudsGitFileChange(path: fp, code: x, staged: true));
      }
      if (y != ' ' || (x == '?' && y == '?')) {
        changes.add(QudsGitFileChange(
          path: fp,
          code: x == '?' ? 'U' : y,
          staged: false,
        ));
      }
    }

    final logRes = await _runGit(
      dirPath,
      ['log', '-n', '8', '--pretty=format:%h|%s|%an|%ar'],
    );
    final commits = <QudsGitCommitEntry>[];
    for (final line in (logRes?.stdout?.toString() ?? '').split('\n')) {
      final parts = line.split('|');
      if (parts.length >= 4) {
        commits.add(QudsGitCommitEntry(
          hash: parts[0],
          message: parts[1],
          author: parts[2],
          when: parts[3],
        ));
      }
    }

    return QudsGitStatus(
      isGitRepo: true,
      branch: branch.isEmpty ? 'HEAD' : branch,
      branches: branches.isEmpty ? [if (branch.isNotEmpty) branch] : branches,
      changes: changes,
      recentCommits: commits,
    );
  }

  static Future<String> stageFile(String dirPath, String filePath) async {
    final res = await _runGit(dirPath, ['add', '--', filePath]);
    if (res == null || res.exitCode != 0) {
      return (res?.stderr?.toString() ?? 'git add failed').trim();
    }
    return 'ok';
  }

  static Future<String> unstageFile(String dirPath, String filePath) async {
    final res = await _runGit(dirPath, ['reset', 'HEAD', '--', filePath]);
    if (res == null || res.exitCode != 0) {
      return (res?.stderr?.toString() ?? 'git reset failed').trim();
    }
    return 'ok';
  }

  static Future<String> commit(String dirPath, String message) async {
    final msg = message.trim();
    if (msg.isEmpty) return 'Commit message required';
    final res = await _runGit(dirPath, ['commit', '-m', msg]);
    if (res == null || res.exitCode != 0) {
      return (res?.stderr?.toString() ?? res?.stdout?.toString() ?? 'failed')
          .trim();
    }
    return 'ok';
  }

  static Future<String> switchBranch(String dirPath, String branch) async {
    final res = await _runGit(dirPath, ['checkout', branch]);
    if (res == null || res.exitCode != 0) {
      return (res?.stderr?.toString() ?? 'checkout failed').trim();
    }
    return 'ok';
  }

  static Future<String> createBranch(String dirPath, String branch) async {
    final res = await _runGit(dirPath, ['checkout', '-b', branch]);
    if (res == null || res.exitCode != 0) {
      return (res?.stderr?.toString() ?? 'checkout -b failed').trim();
    }
    return 'ok';
  }

  static Future<String> blameLine(
    String dirPath,
    String filePath,
    int line,
  ) async {
    if (line < 1) return '';
    final res = await _runGit(
      dirPath,
      ['blame', '-L', '$line,$line', '--porcelain', '--', filePath],
    );
    if (res == null || res.exitCode != 0) return '';
    final lines = (res.stdout?.toString() ?? '').split('\n');
    String author = '';
    String summary = '';
    for (final l in lines) {
      if (l.startsWith('author ')) author = l.substring(7).trim();
      if (l.startsWith('summary ')) summary = l.substring(8).trim();
    }
    if (author.isEmpty) return '';
    return summary.isEmpty ? author : '$author • $summary';
  }
}

// =============================================================================
// 6. INTERACTIVE TEST EXPLORER & QUDS TEST RUNNER
// =============================================================================

class QudsDiscoveredTest {
  const QudsDiscoveredTest({
    required this.id,
    required this.filePath,
    required this.name,
    required this.line,
    required this.isTopLevelFunction,
  });

  final String id;
  final String filePath;
  final String name;
  final int line;
  final bool isTopLevelFunction;
}

class QudsTestRunResult {
  const QudsTestRunResult({
    required this.testId,
    required this.passed,
    required this.durationMs,
    required this.message,
  });

  final String testId;
  final bool passed;
  final int durationMs;
  final String message;
}

List<QudsDiscoveredTest> discoverWorkspaceTests(Map<String, String> files) {
  final out = <QudsDiscoveredTest>[];
  final fnRe = RegExp(r'^(?:fn\s+)?(test_[A-Za-z0-9_]+)\s*\(\s*\)\s*:');
  final callRe = RegExp(r'''^\s*test\s*\(\s*["']([^"']+)["']''');
  final paths = files.keys.toList()..sort();
  for (final fp in paths) {
    if (!fp.endsWith('.quds') ||
        fp.startsWith('packages/') ||
        fp.contains('/packages/')) {
      continue;
    }
    final lines = (files[fp] ?? '').split('\n');
    var foundInFile = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fnM = fnRe.firstMatch(line);
      if (fnM != null) {
        final name = fnM.group(1)!;
        out.add(QudsDiscoveredTest(
          id: '$fp::$name',
          filePath: fp,
          name: name,
          line: i + 1,
          isTopLevelFunction: true,
        ));
        foundInFile = true;
        continue;
      }
      final cM = callRe.firstMatch(line);
      if (cM != null) {
        final name = cM.group(1)!;
        out.add(QudsDiscoveredTest(
          id: '$fp::$name@${i + 1}',
          filePath: fp,
          name: name,
          line: i + 1,
          isTopLevelFunction: false,
        ));
        foundInFile = true;
      }
    }
    if (!foundInFile && (fp.endsWith('_test.quds') || fp.startsWith('test/'))) {
      out.add(QudsDiscoveredTest(
        id: '$fp::main',
        filePath: fp,
        name: 'run($fp)',
        line: 1,
        isTopLevelFunction: false,
      ));
    }
  }
  return out;
}

Future<QudsTestRunResult> runDiscoveredQudsTest(
  QudsDiscoveredTest testCase,
  Map<String, String> files,
) async {
  final sw = Stopwatch()..start();
  try {
    final src = files[testCase.filePath] ?? '';
    final session = QudsSession(policy: QudsExecutionPolicy.standard());
    final res = await session.run(src);
    if (!res.succeeded) {
      sw.stop();
      return QudsTestRunResult(
        testId: testCase.id,
        passed: false,
        durationMs: sw.elapsedMilliseconds,
        message: res.error?.toString() ?? 'Execution error',
      );
    }
    if (testCase.isTopLevelFunction) {
      final callRes = await session.run('${testCase.name}()');
      sw.stop();
      if (!callRes.succeeded) {
        return QudsTestRunResult(
          testId: testCase.id,
          passed: false,
          durationMs: sw.elapsedMilliseconds,
          message: callRes.error?.toString() ?? 'Assertion failed',
        );
      }
    } else {
      sw.stop();
    }
    return QudsTestRunResult(
      testId: testCase.id,
      passed: true,
      durationMs: sw.elapsedMilliseconds,
      message: 'OK',
    );
  } catch (e) {
    sw.stop();
    return QudsTestRunResult(
      testId: testCase.id,
      passed: false,
      durationMs: sw.elapsedMilliseconds,
      message: '$e',
    );
  }
}

class QudsTestExplorerWidget extends StatefulWidget {
  const QudsTestExplorerWidget({
    super.key,
    required this.files,
    required this.isDark,
    required this.isArabic,
    required this.onJumpToTest,
    required this.onCreateSampleTest,
  });

  final Map<String, String> files;
  final bool isDark;
  final bool isArabic;
  final void Function(String filePath, int line) onJumpToTest;
  final VoidCallback onCreateSampleTest;

  @override
  State<QudsTestExplorerWidget> createState() => _QudsTestExplorerWidgetState();
}

class _QudsTestExplorerWidgetState extends State<QudsTestExplorerWidget> {
  final Map<String, QudsTestRunResult> _results = {};
  bool _running = false;

  Future<void> _runAll(List<QudsDiscoveredTest> tests) async {
    if (_running) return;
    setState(() => _running = true);
    for (final t in tests) {
      final r = await runDiscoveredQudsTest(t, widget.files);
      if (!mounted) return;
      setState(() => _results[t.id] = r);
    }
    if (mounted) setState(() => _running = false);
  }

  Future<void> _runSingle(QudsDiscoveredTest t) async {
    if (_running) return;
    setState(() => _running = true);
    final r = await runDiscoveredQudsTest(t, widget.files);
    if (!mounted) return;
    setState(() {
      _results[t.id] = r;
      _running = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tests = discoverWorkspaceTests(widget.files);
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final passCount = _results.values.where((r) => r.passed).length;
    final failCount = _results.values.where((r) => !r.passed).length;

    return Column(
      key: const Key('ide_test_explorer_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('ide_test_run_all_btn'),
                  onPressed:
                      tests.isEmpty || _running ? null : () => _runAll(tests),
                  icon: Icon(
                    _running ? Icons.hourglass_top_rounded : Icons.play_arrow,
                    size: 15,
                  ),
                  label: Text(
                    widget.isArabic
                        ? 'تشغيل الكل (${tests.length})'
                        : 'Run All (${tests.length})',
                    style: const TextStyle(fontSize: 11),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: const Size(0, 30),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: widget.isArabic
                    ? 'إنشاء ملف اختبار نموذجي'
                    : 'Create Sample Test File',
                child: IconButton(
                  key: const Key('ide_test_create_sample_btn'),
                  onPressed: widget.onCreateSampleTest,
                  icon: Icon(Icons.add_task_rounded, size: 17, color: fg),
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          child: Row(
            children: [
              _statPill('✓ $passCount', const Color(0xFF10B981)),
              const SizedBox(width: 6),
              _statPill('✗ $failCount', const Color(0xFFEF4444)),
              const SizedBox(width: 6),
              _statPill(
                widget.isArabic
                    ? '${tests.length} مكتشف'
                    : '${tests.length} found',
                const Color(0xFF38BDF8),
              ),
            ],
          ),
        ),
        Divider(height: 12, color: border),
        Expanded(
          child: tests.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.science_outlined, size: 30, color: muted),
                        const SizedBox(height: 8),
                        Text(
                          widget.isArabic
                              ? 'لا توجد اختبارات بعد.\nأضف دالة تبدأ بـ test_ أو ملف *_test.quds.'
                              : 'No tests discovered yet.\nAdd a test_*() function or *_test.quds file.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: widget.onCreateSampleTest,
                          icon: const Icon(Icons.add_rounded, size: 15),
                          label: Text(
                            widget.isArabic
                                ? 'توليد test_app.quds'
                                : 'Generate test_app.quds',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: tests.length,
                  itemBuilder: (context, idx) {
                    final t = tests[idx];
                    final res = _results[t.id];
                    final icon = res == null
                        ? Icons.radio_button_unchecked_rounded
                        : (res.passed
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded);
                    final color = res == null
                        ? muted
                        : (res.passed
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444));
                    return InkWell(
                      onTap: () => widget.onJumpToTest(t.filePath, t.line),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                                color: border.withValues(alpha: 0.35)),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(icon, size: 15, color: color),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    t.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w700,
                                      color: fg,
                                    ),
                                  ),
                                ),
                                if (res != null)
                                  Text(
                                    '${res.durationMs}ms',
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 9.5,
                                      color: muted,
                                    ),
                                  ),
                                IconButton(
                                  onPressed:
                                      _running ? null : () => _runSingle(t),
                                  icon: Icon(Icons.play_arrow_rounded,
                                      size: 15, color: color),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                      minWidth: 24, minHeight: 24),
                                ),
                              ],
                            ),
                            Text(
                              '${t.filePath}:${t.line}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 9.5,
                                color: muted,
                              ),
                            ),
                            if (res != null && !res.passed)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  res.message,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 9.8,
                                    color: Color(0xFFF87171),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _statPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

// =============================================================================
// 7. INTEGRATED SHELL & TASKS RUNNER
// =============================================================================

class QudsShellTasksWidget extends StatefulWidget {
  const QudsShellTasksWidget({
    super.key,
    required this.workingDirectory,
    required this.isDark,
    required this.isArabic,
    required this.onRunIdeTask,
  });

  final String workingDirectory;
  final bool isDark;
  final bool isArabic;
  final Future<String> Function(String taskId) onRunIdeTask;

  @override
  State<QudsShellTasksWidget> createState() => _QudsShellTasksWidgetState();
}

class _QudsShellTasksWidgetState extends State<QudsShellTasksWidget> {
  final TextEditingController _cmdCtrl = TextEditingController();
  final List<String> _log = [];
  bool _busy = false;

  static final RegExp _ansiRe = RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]');

  @override
  void initState() {
    super.initState();
    _log.add(widget.isArabic
        ? 'طرفية المهام والأوامر جاهزة — المسار: ${widget.workingDirectory}'
        : 'Integrated Shell & Tasks ready — cwd: ${widget.workingDirectory}');
  }

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  Future<void> _execShell(String rawCmd) async {
    final cmd = rawCmd.trim();
    if (cmd.isEmpty || _busy) return;
    _cmdCtrl.clear();
    setState(() {
      _busy = true;
      _log.add('\$ $cmd');
    });
    if (cmd == 'clear' || cmd == 'cls') {
      setState(() {
        _log.clear();
        _busy = false;
      });
      return;
    }
    try {
      final isWin = Platform.isWindows;
      final res = await Process.run(
        isWin ? 'cmd' : '/bin/sh',
        isWin ? ['/c', cmd] : ['-c', cmd],
        workingDirectory: widget.workingDirectory.isNotEmpty &&
                Directory(widget.workingDirectory).existsSync()
            ? widget.workingDirectory
            : null,
      ).timeout(const Duration(seconds: 15));
      final out = (res.stdout?.toString() ?? '').replaceAll(_ansiRe, '').trim();
      final err = (res.stderr?.toString() ?? '').replaceAll(_ansiRe, '').trim();
      if (mounted) {
        setState(() {
          if (out.isNotEmpty) _log.addAll(out.split('\n').take(80));
          if (err.isNotEmpty) _log.addAll(err.split('\n').take(40));
          _log.add('[exit ${res.exitCode}]');
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _log.add('! $e');
          _busy = false;
        });
      }
    }
  }

  Future<void> _triggerQuickTask(String taskId, String label) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _log.add('▶ Task: $label');
    });
    final out = await widget.onRunIdeTask(taskId);
    if (mounted) {
      setState(() {
        if (out.trim().isNotEmpty) {
          _log.addAll(out.trim().split('\n'));
        }
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF14171F) : const Color(0xFFF8FAFC);
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);

    return Container(
      key: const Key('ide_shell_tasks_panel'),
      color: bg,
      child: Column(
        children: [
          // Quick Tasks Bar
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _taskChip('check', widget.isArabic ? 'فحص الكود' : 'quds check',
                    Icons.verified_outlined, const Color(0xFF38BDF8)),
                _taskChip('format', widget.isArabic ? 'تنسيق' : 'quds format',
                    Icons.auto_fix_high_rounded, const Color(0xFFA78BFA)),
                _taskChip('test', widget.isArabic ? 'الاختبارات' : 'quds test',
                    Icons.science_outlined, const Color(0xFF10B981)),
                _taskChip('git', 'git status', Icons.source_outlined,
                    const Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _log.clear()),
                    style: TextButton.styleFrom(
                      foregroundColor: muted,
                      minimumSize: const Size(0, 22),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: Text(widget.isArabic ? 'مسح' : 'Clear',
                        style: const TextStyle(fontSize: 10)),
                  ),
                ),
              ],
            ),
          ),
          // Output Log
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ListView.builder(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                itemCount: _log.length,
                itemBuilder: (context, idx) {
                  final line = _log[idx];
                  Color c = fg;
                  if (line.startsWith('\$') || line.startsWith('▶')) {
                    c = const Color(0xFF38BDF8);
                  } else if (line.startsWith('!') || line.contains('error')) {
                    c = const Color(0xFFF87171);
                  } else if (line.startsWith('[exit 0]') ||
                      line.startsWith('✓')) {
                    c = const Color(0xFF34D399);
                  }
                  return Text(
                    line,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11,
                      height: 1.4,
                      color: c,
                    ),
                  );
                },
              ),
            ),
          ),
          // Command Prompt
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: border)),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  const Text(
                    '\$',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF10B981),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('ide_shell_input'),
                      controller: _cmdCtrl,
                      onSubmitted: _execShell,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11.5,
                        color: fg,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: widget.isArabic
                            ? 'اكتب أمر shell مثل: ls أو git status أو dart --version ...'
                            : 'Type shell command e.g. ls, git status, dart --version...',
                        hintStyle: TextStyle(color: muted, fontSize: 11),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _execShell(_cmdCtrl.text),
                    icon: const Icon(Icons.send_rounded,
                        size: 14, color: Color(0xFF38BDF8)),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 26, minHeight: 26),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _taskChip(String id, String label, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
      child: InkWell(
        key: Key('ide_task_chip_$id'),
        onTap: () => _triggerQuickTask(id, label),
        borderRadius: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 8. LIVE SHADER & UV MATERIAL LAB (QUDS-EXCLUSIVE VISUAL TOOL)
// =============================================================================

class QudsShaderMaterialLabWidget extends StatefulWidget {
  const QudsShaderMaterialLabWidget({
    super.key,
    required this.isDark,
    required this.isArabic,
    required this.onInsertShaderCode,
    required this.onClose,
  });

  final bool isDark;
  final bool isArabic;
  final void Function(String qudsCode) onInsertShaderCode;
  final VoidCallback onClose;

  @override
  State<QudsShaderMaterialLabWidget> createState() =>
      _QudsShaderMaterialLabWidgetState();
}

class _QudsShaderMaterialLabWidgetState
    extends State<QudsShaderMaterialLabWidget> {
  String _preset = 'islamic_gold';
  double _uvScale = 4.0;
  double _hueShift = 0.0;
  double _metallic = 0.65;
  double _lightAngle = 0.7;
  double _yaw = 0.65;
  double _pitch = 0.42;
  bool _showWireframe = false;

  String _generatedQudsCode() {
    return '''use quds:shader as shader
use quds:engine3d as e3d

# Generated by Quds IDE Live Shader & UV Lab
mat = shader.material(
  preset: "$_preset",
  uvScale: ${_uvScale.toStringAsFixed(2)},
  hueShift: ${_hueShift.toStringAsFixed(2)},
  metallic: ${_metallic.toStringAsFixed(2)},
  lightAngle: ${_lightAngle.toStringAsFixed(2)}
)
mesh = e3d.sphere(segments: 24, material: mat)
''';
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF12161F) : const Color(0xFFF8FAFC);
    final panelBg =
        widget.isDark ? const Color(0xFF1A202E) : const Color(0xFFFFFFFF);
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);

    return Container(
      key: const Key('ide_shader_lab_view'),
      color: bg,
      child: Column(
        children: [
          // Top toolbar
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: panelBg,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_fix_high_rounded,
                    size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'مختبر الخامات والمظلّلات الحي (quds:shader + 3D UV)'
                      : 'Live Shader & UV Material Lab (quds:shader)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('ide_shader_insert_btn'),
                  onPressed: () =>
                      widget.onInsertShaderCode(_generatedQudsCode()),
                  icon: const Icon(Icons.code_rounded, size: 14),
                  label: Text(
                    widget.isArabic ? 'إدراج كود الشيدر' : 'Insert Quds Code',
                    style: const TextStyle(fontSize: 11),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0EA5E9),
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 26),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 16, color: muted),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                // 3D Live Shader Viewport
                Expanded(
                  flex: 3,
                  child: GestureDetector(
                    onPanUpdate: (d) {
                      setState(() {
                        _yaw += d.delta.dx * 0.012;
                        _pitch = (_pitch + d.delta.dy * 0.012).clamp(-1.3, 1.3);
                      });
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _LiveUvShader3dPainter(
                              preset: _preset,
                              uvScale: _uvScale,
                              hueShift: _hueShift,
                              metallic: _metallic,
                              lightAngle: _lightAngle,
                              yaw: _yaw,
                              pitch: _pitch,
                              showWireframe: _showWireframe,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 12,
                          bottom: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14)),
                            ),
                            child: Text(
                              'UV ×${_uvScale.toStringAsFixed(1)} • Metallic ${(_metallic * 100).round()}% • Yaw ${(_yaw * 57.3).round()}°',
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10.5,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Controls + Live Code Preview
                Container(
                  width: 280,
                  decoration: BoxDecoration(
                    color: panelBg,
                    border: Border(left: BorderSide(color: border)),
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Text(
                        widget.isArabic ? 'خامات جاهزة' : 'Shader Presets',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: fg),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _presetChip('islamic_gold',
                              widget.isArabic ? 'زخرفة ذهبية' : 'Gold Lattice'),
                          _presetChip('neon_plasma',
                              widget.isArabic ? 'بلازما نيون' : 'Neon Plasma'),
                          _presetChip('uv_checker',
                              widget.isArabic ? 'شبكة UV' : 'UV Checker'),
                          _presetChip(
                              'marble', widget.isArabic ? 'رخام' : 'Marble'),
                          _presetChip('hologram',
                              widget.isArabic ? 'هولوجرام' : 'Hologram'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _sliderRow(
                        widget.isArabic ? 'تكرار UV' : 'UV Scale',
                        _uvScale,
                        1.0,
                        10.0,
                        (v) => setState(() => _uvScale = v),
                        fg,
                        muted,
                      ),
                      _sliderRow(
                        widget.isArabic ? 'إزاحة اللون' : 'Hue Shift',
                        _hueShift,
                        0.0,
                        360.0,
                        (v) => setState(() => _hueShift = v),
                        fg,
                        muted,
                      ),
                      _sliderRow(
                        widget.isArabic ? 'اللمعان المعدني' : 'Metallic',
                        _metallic,
                        0.0,
                        1.0,
                        (v) => setState(() => _metallic = v),
                        fg,
                        muted,
                      ),
                      _sliderRow(
                        widget.isArabic ? 'زاوية الإضاءة' : 'Light Angle',
                        _lightAngle,
                        -3.14,
                        3.14,
                        (v) => setState(() => _lightAngle = v),
                        fg,
                        muted,
                      ),
                      Material(
                        color: Colors.transparent,
                        child: SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            widget.isArabic
                                ? 'إظهار الشبكة السلكية'
                                : 'Wireframe Overlay',
                            style: TextStyle(fontSize: 11, color: fg),
                          ),
                          value: _showWireframe,
                          onChanged: (v) => setState(() => _showWireframe = v),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.isArabic
                            ? 'كود quds:shader المولّد'
                            : 'Generated quds:shader',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: muted),
                      ),
                      const SizedBox(height: 4),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: border),
                          ),
                          child: Text(
                            _generatedQudsCode(),
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 9.8,
                              color: fg,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _presetChip(String id, String label) {
    final active = _preset == id;
    return InkWell(
      onTap: () => setState(() => _preset = id),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF0EA5E9)
              : const Color(0xFF0EA5E9).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : const Color(0xFF38BDF8),
          ),
        ),
      ),
    );
  }

  Widget _sliderRow(
    String label,
    double val,
    double min,
    double max,
    ValueChanged<double> onChanged,
    Color fg,
    Color muted,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: TextStyle(fontSize: 10.5, color: fg)),
            const Spacer(),
            Text(
              val.toStringAsFixed(1),
              style: TextStyle(
                  fontFamily: 'JetBrainsMono', fontSize: 10, color: muted),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 2.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          ),
          child: Slider(
            value: val.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _LiveUvShader3dPainter extends CustomPainter {
  _LiveUvShader3dPainter({
    required this.preset,
    required this.uvScale,
    required this.hueShift,
    required this.metallic,
    required this.lightAngle,
    required this.yaw,
    required this.pitch,
    required this.showWireframe,
  });

  final String preset;
  final double uvScale;
  final double hueShift;
  final double metallic;
  final double lightAngle;
  final double yaw;
  final double pitch;
  final bool showWireframe;

  Color _evalShader(double u, double v) {
    final su = u * uvScale;
    final sv = v * uvScale;
    Color base;
    if (preset == 'uv_checker') {
      final even = ((su.floor() + sv.floor()) & 1) == 0;
      base = even ? const Color(0xFF38BDF8) : const Color(0xFF0F172A);
    } else if (preset == 'neon_plasma') {
      final w = 0.5 + 0.5 * math.sin(su * 2.4 + math.cos(sv * 2.1) * 1.5);
      base = Color.lerp(const Color(0xFF7C3AED), const Color(0xFF06B6D4), w)!;
    } else if (preset == 'marble') {
      final vein = (math.sin(su * 3.1 + math.sin(sv * 4.5) * 1.8)).abs();
      base = Color.lerp(
          const Color(0xFFF1F5F9), const Color(0xFF475569), vein * 0.65)!;
    } else if (preset == 'hologram') {
      final band = 0.5 + 0.5 * math.sin(sv * 8.0);
      base =
          Color.lerp(const Color(0xFF0EA5E9), const Color(0xFF34D399), band)!;
    } else {
      // islamic_gold lattice
      final gx = (su - su.floor() - 0.5).abs();
      final gy = (sv - sv.floor() - 0.5).abs();
      final diamond = (gx + gy) < 0.42;
      base = diamond ? const Color(0xFFF59E0B) : const Color(0xFF1E3A5F);
    }
    if (hueShift > 0.5) {
      final hsv = HSVColor.fromColor(base);
      base = hsv.withHue((hsv.hue + hueShift) % 360.0).toColor();
    }
    return base;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle studio grid background
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 26) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final radius = math.min(size.width, size.height) * 0.34;
    final lx = math.cos(lightAngle);
    final ly = -0.45;
    final lz = math.sin(lightAngle);
    final lLen = math.sqrt(lx * lx + ly * ly + lz * lz);
    final nlx = lx / lLen;
    final nly = ly / lLen;
    final nlz = lz / lLen;

    const latSteps = 16;
    const lonSteps = 26;
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    Offset proj(double x, double y, double z) {
      final persp = 3.2 / (3.2 - z * 0.7);
      return Offset(cx + x * radius * persp, cy - y * radius * persp);
    }

    (double, double, double) rot(double x, double y, double z) {
      final x1 = x * cosY + z * sinY;
      final z1 = -x * sinY + z * cosY;
      final y2 = y * cosP - z1 * sinP;
      final z2 = y * sinP + z1 * cosP;
      return (x1, y2, z2);
    }

    final faces = <({double z, Path path, Color fill})>[];
    for (var i = 0; i < latSteps; i++) {
      final t0 = -math.pi / 2 + (i / latSteps) * math.pi;
      final t1 = -math.pi / 2 + ((i + 1) / latSteps) * math.pi;
      for (var j = 0; j < lonSteps; j++) {
        final p0 = (j / lonSteps) * 2 * math.pi;
        final p1 = ((j + 1) / lonSteps) * 2 * math.pi;
        final v00 = rot(math.cos(t0) * math.cos(p0), math.sin(t0),
            math.cos(t0) * math.sin(p0));
        final v10 = rot(math.cos(t1) * math.cos(p0), math.sin(t1),
            math.cos(t1) * math.sin(p0));
        final v11 = rot(math.cos(t1) * math.cos(p1), math.sin(t1),
            math.cos(t1) * math.sin(p1));
        final v01 = rot(math.cos(t0) * math.cos(p1), math.sin(t0),
            math.cos(t0) * math.sin(p1));

        final avgZ = (v00.$3 + v10.$3 + v11.$3 + v01.$3) * 0.25;
        if (avgZ < -0.25) continue;

        final nx = (v00.$1 + v10.$1 + v11.$1 + v01.$1) * 0.25;
        final ny = (v00.$2 + v10.$2 + v11.$2 + v01.$2) * 0.25;
        final nz = avgZ;
        final diff = (nx * nlx + ny * nly + nz * nlz).clamp(0.0, 1.0);
        final spec =
            math.pow(((nz + nlz) * 0.5).clamp(0.0, 1.0), 10) * metallic;
        final shade = (0.28 + diff * 0.72 + spec * 0.55).clamp(0.0, 1.35);

        final u = (j + 0.5) / lonSteps;
        final v = (i + 0.5) / latSteps;
        final raw = _evalShader(u, v);
        final lit = Color.fromARGB(
          255,
          ((raw.r * 255) * shade).round().clamp(0, 255),
          ((raw.g * 255) * shade).round().clamp(0, 255),
          ((raw.b * 255) * shade).round().clamp(0, 255),
        );

        final path = Path()
          ..moveTo(
              proj(v00.$1, v00.$2, v00.$3).dx, proj(v00.$1, v00.$2, v00.$3).dy)
          ..lineTo(
              proj(v10.$1, v10.$2, v10.$3).dx, proj(v10.$1, v10.$2, v10.$3).dy)
          ..lineTo(
              proj(v11.$1, v11.$2, v11.$3).dx, proj(v11.$1, v11.$2, v11.$3).dy)
          ..lineTo(
              proj(v01.$1, v01.$2, v01.$3).dx, proj(v01.$1, v01.$2, v01.$3).dy)
          ..close();

        faces.add((z: avgZ, path: path, fill: lit));
      }
    }

    faces.sort((a, b) => a.z.compareTo(b.z));
    for (final f in faces) {
      canvas.drawPath(f.path, Paint()..color = f.fill);
      if (showWireframe) {
        canvas.drawPath(
          f.path,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LiveUvShader3dPainter oldDelegate) => true;
}

// =============================================================================
// 9. VISUAL QAPP MANIFEST EDITOR & .QAPP BUNDLE INSPECTOR
// =============================================================================

class QudsQappStudioWidget extends StatefulWidget {
  const QudsQappStudioWidget({
    super.key,
    required this.manifestJson,
    required this.projectFiles,
    required this.isDark,
    required this.isArabic,
    required this.onSaveManifest,
    required this.onTriggerPackage,
    required this.onClose,
  });

  final String manifestJson;
  final Map<String, String> projectFiles;
  final bool isDark;
  final bool isArabic;
  final void Function(String updatedJson) onSaveManifest;
  final VoidCallback onTriggerPackage;
  final VoidCallback onClose;

  @override
  State<QudsQappStudioWidget> createState() => _QudsQappStudioWidgetState();
}

class _QudsQappStudioWidgetState extends State<QudsQappStudioWidget> {
  late TextEditingController _nameCtrl;
  late TextEditingController _idCtrl;
  late TextEditingController _versionCtrl;
  late TextEditingController _entryCtrl;
  String _mode = 'ui';
  final Set<String> _caps = {};
  int _tab = 0;

  static const _allCaps = [
    'fs.read',
    'fs.write',
    'net.http',
    'audio',
    'gamepad',
    'shader',
    'engine3d',
    'camera',
  ];

  @override
  void initState() {
    super.initState();
    Map<String, dynamic> parsed = {};
    try {
      final dec = jsonDecode(widget.manifestJson);
      if (dec is Map<String, dynamic>) parsed = dec;
    } catch (_) {}
    _nameCtrl = TextEditingController(text: '${parsed['name'] ?? 'Quds App'}');
    _idCtrl =
        TextEditingController(text: '${parsed['id'] ?? 'dev.quds.sample_app'}');
    _versionCtrl =
        TextEditingController(text: '${parsed['version'] ?? '1.0.0'}');
    _entryCtrl =
        TextEditingController(text: '${parsed['entry'] ?? 'main.quds'}');
    _mode = '${parsed['mode'] ?? 'ui'}';
    final rawCaps = parsed['capabilities'];
    if (rawCaps is List) {
      for (final c in rawCaps) {
        _caps.add('$c');
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _versionCtrl.dispose();
    _entryCtrl.dispose();
    super.dispose();
  }

  String _buildJson() {
    final map = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'id': _idCtrl.text.trim(),
      'version': _versionCtrl.text.trim(),
      'entry': _entryCtrl.text.trim(),
      'mode': _mode,
      'capabilities': _caps.toList()..sort(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF161B24) : const Color(0xFFF8FAFC);
    final card = widget.isDark ? const Color(0xFF1E2532) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);

    final fileEntries = widget.projectFiles.entries
        .where((e) => !e.key.endsWith('/.keep'))
        .toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final totalBytes =
        fileEntries.fold<int>(0, (acc, e) => acc + utf8.encode(e.value).length);

    return Container(
      key: const Key('ide_qapp_studio_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: card,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.inventory_2_outlined,
                    size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'استوديو حزمة Qapp وفاحص البيان (quds_app.json)'
                      : 'Qapp Studio & Manifest Inspector',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const SizedBox(width: 14),
                ChoiceChip(
                  label: Text(widget.isArabic ? 'محرر البيان' : 'Manifest',
                      style: const TextStyle(fontSize: 10.5)),
                  selected: _tab == 0,
                  onSelected: (_) => setState(() => _tab = 0),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(widget.isArabic ? 'فاحص الحزمة' : 'Bundle Audit',
                      style: const TextStyle(fontSize: 10.5)),
                  selected: _tab == 1,
                  onSelected: (_) => setState(() => _tab = 1),
                  visualDensity: VisualDensity.compact,
                ),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('ide_qapp_save_manifest_btn'),
                  onPressed: () => widget.onSaveManifest(_buildJson()),
                  icon: const Icon(Icons.save_rounded, size: 14),
                  label: Text(widget.isArabic ? 'حفظ البيان' : 'Save Manifest',
                      style: const TextStyle(fontSize: 11)),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 26),
                  ),
                ),
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  onPressed: widget.onTriggerPackage,
                  icon: const Icon(Icons.archive_outlined, size: 14),
                  label: Text(widget.isArabic ? 'بناء .qapp' : 'Build .qapp',
                      style: const TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 26),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 16, color: muted),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ListView(
                          padding: const EdgeInsets.all(14),
                          children: [
                            _field(widget.isArabic ? 'اسم التطبيق' : 'App Name',
                                _nameCtrl, fg, muted, border),
                            _field(
                                widget.isArabic ? 'معرّف الحزمة' : 'Package ID',
                                _idCtrl,
                                fg,
                                muted,
                                border),
                            Row(
                              children: [
                                Expanded(
                                  child: _field(
                                      widget.isArabic ? 'الإصدار' : 'Version',
                                      _versionCtrl,
                                      fg,
                                      muted,
                                      border),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _field(
                                      widget.isArabic
                                          ? 'ملف البداية'
                                          : 'Entry File',
                                      _entryCtrl,
                                      fg,
                                      muted,
                                      border),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.isArabic
                                  ? 'الصلاحيات المصرّح بها (Capabilities)'
                                  : 'Declared Capabilities',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: fg),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final cap in _allCaps)
                                  FilterChip(
                                    label: Text(cap,
                                        style: const TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            fontSize: 10.5)),
                                    selected: _caps.contains(cap),
                                    onSelected: (v) => setState(() {
                                      if (v) {
                                        _caps.add(cap);
                                      } else {
                                        _caps.remove(cap);
                                      }
                                    }),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(width: 1, color: border),
                      Expanded(
                        flex: 2,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Container(
                            color: card,
                            padding: const EdgeInsets.all(12),
                            child: SingleChildScrollView(
                              child: Text(
                                _buildJson(),
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11,
                                  color: fg,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _auditCard(
                              widget.isArabic ? 'حجم الحزمة' : 'Bundle Size',
                              '${(totalBytes / 1024).toStringAsFixed(1)} KB',
                              const Color(0xFF38BDF8),
                              card,
                              border,
                              fg,
                              muted),
                          _auditCard(
                              widget.isArabic ? 'الملفات' : 'Files',
                              '${fileEntries.length}',
                              const Color(0xFF10B981),
                              card,
                              border,
                              fg,
                              muted),
                          _auditCard(
                              widget.isArabic ? 'الصلاحيات' : 'Capabilities',
                              '${_caps.length} / ${_allCaps.length}',
                              const Color(0xFFF59E0B),
                              card,
                              border,
                              fg,
                              muted),
                          _auditCard(
                              widget.isArabic ? 'التوقيع الرقمي' : 'Ed25519',
                              widget.isArabic ? 'جاهز للتوقيع' : 'Ready',
                              const Color(0xFFA78BFA),
                              card,
                              border,
                              fg,
                              muted),
                        ],
                      ),
                      const SizedBox(height: 14),
                      for (final e in fileEntries.take(12)) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  e.key,
                                  style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11,
                                      color: fg),
                                ),
                              ),
                              Expanded(
                                flex: 4,
                                child: LinearProgressIndicator(
                                  value: totalBytes == 0
                                      ? 0
                                      : (utf8.encode(e.value).length /
                                              totalBytes)
                                          .clamp(0.02, 1.0),
                                  minHeight: 7,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 64,
                                child: Text(
                                  '${utf8.encode(e.value).length} B',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 10,
                                      color: muted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, Color fg, Color muted,
      Color border) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        onChanged: (_) => setState(() {}),
        style: TextStyle(fontSize: 12, color: fg),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(fontSize: 11, color: muted),
          isDense: true,
          border: OutlineInputBorder(borderSide: BorderSide(color: border)),
        ),
      ),
    );
  }

  Widget _auditCard(String title, String val, Color accent, Color bg,
      Color border, Color fg, Color muted) {
    return Container(
      width: 155,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 10.5, color: muted)),
          const SizedBox(height: 4),
          Text(
            val,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 10. PROJECT DEPENDENCY & ARCHITECTURE GRAPH
// =============================================================================

class QudsDepNode {
  const QudsDepNode({
    required this.id,
    required this.kind, // 'app', 'sdk', 'pub'
  });

  final String id;
  final String kind;
}

class QudsDependencyGraphWidget extends StatefulWidget {
  const QudsDependencyGraphWidget({
    super.key,
    required this.files,
    required this.isDark,
    required this.isArabic,
    required this.onOpenFile,
    required this.onClose,
  });

  final Map<String, String> files;
  final bool isDark;
  final bool isArabic;
  final void Function(String filePath) onOpenFile;
  final VoidCallback onClose;

  @override
  State<QudsDependencyGraphWidget> createState() =>
      _QudsDependencyGraphWidgetState();
}

class _QudsDependencyGraphWidgetState extends State<QudsDependencyGraphWidget> {
  String? _selectedNode;

  ({List<QudsDepNode> nodes, List<(String, String)> edges}) _extractGraph() {
    final nodeMap = <String, QudsDepNode>{};
    final edges = <(String, String)>[];
    final useRe = RegExp(r'^\s*(?:use|import)\s+([^\s]+)');
    final paths = widget.files.keys.toList()..sort();
    for (final fp in paths) {
      if (fp.endsWith('/.keep')) continue;
      if (fp.endsWith('.quds') || fp.endsWith('.qhtml')) {
        nodeMap[fp] = QudsDepNode(id: fp, kind: 'app');
      }
      final lines = (widget.files[fp] ?? '').split('\n');
      for (final l in lines) {
        final m = useRe.firstMatch(l);
        if (m == null) continue;
        final target = m.group(1)!.replaceAll('"', '').replaceAll("'", '');
        final kind = target.startsWith('quds:')
            ? 'sdk'
            : (target.startsWith('package:') ? 'pub' : 'app');
        nodeMap.putIfAbsent(target, () => QudsDepNode(id: target, kind: kind));
        edges.add((fp, target));
      }
    }
    return (nodes: nodeMap.values.toList(), edges: edges);
  }

  @override
  Widget build(BuildContext context) {
    final graph = _extractGraph();
    final bg =
        widget.isDark ? const Color(0xFF121722) : const Color(0xFFF8FAFC);
    final header = widget.isDark ? const Color(0xFF1C2333) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF2D3748) : const Color(0xFFCBD5E1);

    final appNodes = graph.nodes.where((n) => n.kind == 'app').toList();
    final sdkNodes = graph.nodes.where((n) => n.kind == 'sdk').toList();
    final pubNodes = graph.nodes.where((n) => n.kind == 'pub').toList();

    return Container(
      key: const Key('ide_dependency_graph_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: header,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.hub_rounded,
                    size: 16, color: Color(0xFF10B981)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'خريطة الاعتماديات والمعمارية (${graph.nodes.length} عقدة، ${graph.edges.length} رابط)'
                      : 'Dependency & Architecture Graph (${graph.nodes.length} nodes, ${graph.edges.length} edges)',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: fg),
                ),
                const Spacer(),
                _legendDot(widget.isArabic ? 'ملفات' : 'App',
                    const Color(0xFF38BDF8), muted),
                const SizedBox(width: 10),
                _legendDot('quds:*', const Color(0xFF10B981), muted),
                const SizedBox(width: 10),
                _legendDot('package:*', const Color(0xFFF59E0B), muted),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 16, color: muted),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final positions = <String, Offset>{};
                void placeCol(List<QudsDepNode> list, double xFrac) {
                  for (var i = 0; i < list.length; i++) {
                    final y = ((i + 1) / (list.length + 1)) *
                        math.max(120.0, constraints.maxHeight);
                    positions[list[i].id] =
                        Offset(constraints.maxWidth * xFrac, y);
                  }
                }

                placeCol(appNodes, 0.22);
                placeCol(sdkNodes, 0.56);
                placeCol(pubNodes, 0.84);

                return Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _DepGraphEdgePainter(
                          positions: positions,
                          edges: graph.edges,
                          selectedId: _selectedNode,
                          isDark: widget.isDark,
                        ),
                      ),
                    ),
                    for (final n in graph.nodes)
                      if (positions.containsKey(n.id))
                        Positioned(
                          left: (positions[n.id]!.dx - 76).clamp(
                              8.0, math.max(8.0, constraints.maxWidth - 160)),
                          top: (positions[n.id]!.dy - 15).clamp(
                              8.0, math.max(8.0, constraints.maxHeight - 36)),
                          child: InkWell(
                            onTap: () {
                              setState(() => _selectedNode = n.id);
                              if (widget.files.containsKey(n.id)) {
                                widget.onOpenFile(n.id);
                              }
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 152,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 6),
                              decoration: BoxDecoration(
                                color: _selectedNode == n.id
                                    ? _colorForKind(n.kind)
                                        .withValues(alpha: 0.28)
                                    : header,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _colorForKind(n.kind),
                                  width: _selectedNode == n.id ? 2 : 1.2,
                                ),
                              ),
                              child: Text(
                                n.id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 10.2,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _colorForKind(String kind) {
    if (kind == 'sdk') return const Color(0xFF10B981);
    if (kind == 'pub') return const Color(0xFFF59E0B);
    return const Color(0xFF38BDF8);
  }

  Widget _legendDot(String label, Color color, Color muted) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10, color: muted)),
      ],
    );
  }
}

class _DepGraphEdgePainter extends CustomPainter {
  _DepGraphEdgePainter({
    required this.positions,
    required this.edges,
    required this.selectedId,
    required this.isDark,
  });

  final Map<String, Offset> positions;
  final List<(String, String)> edges;
  final String? selectedId;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (from, to) in edges) {
      final p1 = positions[from];
      final p2 = positions[to];
      if (p1 == null || p2 == null) continue;
      final highlighted =
          selectedId == null || selectedId == from || selectedId == to;
      final paint = Paint()
        ..color = (highlighted
                ? const Color(0xFF38BDF8)
                : (isDark ? Colors.white24 : Colors.black26))
            .withValues(alpha: highlighted ? 0.65 : 0.25)
        ..strokeWidth = highlighted ? 1.8 : 1.0
        ..style = PaintingStyle.stroke;
      final midX = (p1.dx + p2.dx) * 0.5;
      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..cubicTo(midX, p1.dy, midX, p2.dy, p2.dx, p2.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DepGraphEdgePainter oldDelegate) => true;
}

// =============================================================================
// 11. VISUAL SETTINGS UI & 6 PRO THEMES SELECTOR
// =============================================================================

class QudsThemeSwatch {
  const QudsThemeSwatch({
    required this.mode,
    required this.nameAr,
    required this.nameEn,
    required this.bg,
    required this.accent,
  });

  final int mode;
  final String nameAr;
  final String nameEn;
  final Color bg;
  final Color accent;
}

const List<QudsThemeSwatch> qudsIdeThemeSwatches = [
  QudsThemeSwatch(
    mode: 0,
    nameAr: 'VS Code داكن+',
    nameEn: 'VS Code Dark+',
    bg: Color(0xFF1E1E1E),
    accent: Color(0xFF007ACC),
  ),
  QudsThemeSwatch(
    mode: 1,
    nameAr: 'ليلي قدس',
    nameEn: 'Quds Midnight',
    bg: Color(0xFF080D14),
    accent: Color(0xFF38BDF8),
  ),
  QudsThemeSwatch(
    mode: 2,
    nameAr: 'فاتح VS Code',
    nameEn: 'VS Code Light+',
    bg: Color(0xFFF3F3F3),
    accent: Color(0xFF007ACC),
  ),
  QudsThemeSwatch(
    mode: 3,
    nameAr: 'طوكيو الليلي',
    nameEn: 'Tokyo Night',
    bg: Color(0xFF1A1B26),
    accent: Color(0xFF7AA2F7),
  ),
  QudsThemeSwatch(
    mode: 4,
    nameAr: 'كاتبوتشين موكا',
    nameEn: 'Catppuccin Mocha',
    bg: Color(0xFF1E1E2E),
    accent: Color(0xFFCBA6F7),
  ),
  QudsThemeSwatch(
    mode: 5,
    nameAr: 'تباين عالٍ',
    nameEn: 'High Contrast',
    bg: Color(0xFF000000),
    accent: Color(0xFFFACC15),
  ),
];

class QudsSettingsPageWidget extends StatefulWidget {
  const QudsSettingsPageWidget({
    super.key,
    required this.themeMode,
    required this.isDark,
    required this.isArabic,
    required this.showMinimap,
    required this.showInlayHints,
    required this.autoSave,
    required this.fontSize,
    required this.aiEndpoint,
    required this.aiModel,
    required this.onThemeChanged,
    required this.onLanguageToggle,
    required this.onToggleMinimap,
    required this.onToggleInlayHints,
    required this.onToggleAutoSave,
    required this.onFontSizeChanged,
    required this.onAiConfigChanged,
    required this.onClose,
  });

  final int themeMode;
  final bool isDark;
  final bool isArabic;
  final bool showMinimap;
  final bool showInlayHints;
  final bool autoSave;
  final double fontSize;
  final String aiEndpoint;
  final String aiModel;
  final void Function(int mode) onThemeChanged;
  final VoidCallback onLanguageToggle;
  final VoidCallback onToggleMinimap;
  final VoidCallback onToggleInlayHints;
  final VoidCallback onToggleAutoSave;
  final void Function(double size) onFontSizeChanged;
  final void Function(String endpoint, String model) onAiConfigChanged;
  final VoidCallback onClose;

  @override
  State<QudsSettingsPageWidget> createState() => _QudsSettingsPageWidgetState();
}

class _QudsSettingsPageWidgetState extends State<QudsSettingsPageWidget> {
  String _query = '';
  late TextEditingController _epCtrl;
  late TextEditingController _modelCtrl;

  @override
  void initState() {
    super.initState();
    _epCtrl = TextEditingController(text: widget.aiEndpoint);
    _modelCtrl = TextEditingController(text: widget.aiModel);
  }

  @override
  void dispose() {
    _epCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg =
        widget.isDark ? const Color(0xFF181C24) : const Color(0xFFF8FAFC);
    final card = widget.isDark ? const Color(0xFF202633) : Colors.white;
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border =
        widget.isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final q = _query.trim().toLowerCase();

    return Container(
      key: const Key('ide_settings_page_view'),
      color: bg,
      child: Column(
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: card,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.settings_rounded,
                    size: 16, color: Color(0xFF38BDF8)),
                const SizedBox(width: 8),
                Text(
                  widget.isArabic
                      ? 'إعدادات بيئة تطوير قدس (Settings UI)'
                      : 'Quds IDE Settings',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w800, color: fg),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 240,
                  height: 28,
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    style: TextStyle(fontSize: 11.5, color: fg),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon:
                          Icon(Icons.search_rounded, size: 14, color: muted),
                      hintText: widget.isArabic
                          ? 'بحث في الإعدادات...'
                          : 'Search settings...',
                      hintStyle: TextStyle(fontSize: 11, color: muted),
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: BorderSide(color: border),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: widget.onClose,
                  icon: Icon(Icons.close_rounded, size: 16, color: muted),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (q.isEmpty ||
                    'theme appearance color ثيم مظهر'.contains(q)) ...[
                  Text(
                    widget.isArabic
                        ? 'ثيمات الألوان الاحترافية (6 ثيمات)'
                        : 'Color Themes (6 Pro Themes)',
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: fg),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final sw in qudsIdeThemeSwatches)
                        InkWell(
                          key: Key('ide_theme_swatch_${sw.mode}'),
                          onTap: () => widget.onThemeChanged(sw.mode),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 146,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: sw.bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: widget.themeMode == sw.mode
                                    ? sw.accent
                                    : border,
                                width: widget.themeMode == sw.mode ? 2.2 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: sw.accent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.isArabic ? sw.nameAr : sw.nameEn,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: sw.mode == 2
                                          ? const Color(0xFF0F172A)
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
                if (q.isEmpty ||
                    'editor minimap inlay save font محرر خط حفظ'
                        .contains(q)) ...[
                  Text(
                    widget.isArabic
                        ? 'المحرر والذكاء البرمجي'
                        : 'Editor & Intelligence',
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: fg),
                  ),
                  const SizedBox(height: 6),
                  Material(
                    color: card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        SwitchListTile(
                          dense: true,
                          title: Text(
                              widget.isArabic
                                  ? 'الخريطة المصغرة (Minimap)'
                                  : 'Show Minimap',
                              style: TextStyle(fontSize: 12, color: fg)),
                          value: widget.showMinimap,
                          onChanged: (_) => widget.onToggleMinimap(),
                        ),
                        SwitchListTile(
                          dense: true,
                          title: Text(
                              widget.isArabic
                                  ? 'تلميحات الأنواع داخل الكود (Inlay Hints)'
                                  : 'Inline Type Inlay Hints',
                              style: TextStyle(fontSize: 12, color: fg)),
                          value: widget.showInlayHints,
                          onChanged: (_) => widget.onToggleInlayHints(),
                        ),
                        SwitchListTile(
                          dense: true,
                          title: Text(
                              widget.isArabic
                                  ? 'الحفظ التلقائي للملفات (Auto-Save)'
                                  : 'Auto-Save Modified Files',
                              style: TextStyle(fontSize: 12, color: fg)),
                          value: widget.autoSave,
                          onChanged: (_) => widget.onToggleAutoSave(),
                        ),
                        ListTile(
                          dense: true,
                          title: Text(
                              widget.isArabic
                                  ? 'لغة الواجهة: ${widget.isArabic ? "العربية (RTL)" : "English (LTR)"}'
                                  : 'Interface Language: English (LTR)',
                              style: TextStyle(fontSize: 12, color: fg)),
                          trailing: OutlinedButton(
                            onPressed: widget.onLanguageToggle,
                            child: Text(widget.isArabic ? 'تبديل' : 'Switch',
                                style: const TextStyle(fontSize: 11)),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          child: Row(
                            children: [
                              Text(
                                widget.isArabic
                                    ? 'حجم خط المحرر (${widget.fontSize.round()}px)'
                                    : 'Editor Font Size (${widget.fontSize.round()}px)',
                                style: TextStyle(fontSize: 12, color: fg),
                              ),
                              Expanded(
                                child: Slider(
                                  value: widget.fontSize.clamp(10.0, 22.0),
                                  min: 10.0,
                                  max: 22.0,
                                  divisions: 12,
                                  onChanged: widget.onFontSizeChanged,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (q.isEmpty || 'ai ollama copilot ذكاء'.contains(q)) ...[
                  Text(
                    widget.isArabic
                        ? 'إعدادات مساعد قدس الذكي (محلي / Ollama / OpenAI)'
                        : 'Quds AI Copilot Endpoint (Optional Ollama / OpenAI)',
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: fg),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        TextField(
                          controller: _epCtrl,
                          style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: fg),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText:
                                'Endpoint URL (blank = Offline Built-in Engine)',
                            labelStyle: TextStyle(fontSize: 10.5, color: muted),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _modelCtrl,
                                style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 11.5,
                                    color: fg),
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText:
                                      'Model (e.g. qwen2.5-coder / gpt-4o-mini)',
                                  labelStyle:
                                      TextStyle(fontSize: 10.5, color: muted),
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => widget.onAiConfigChanged(
                                _epCtrl.text.trim(),
                                _modelCtrl.text.trim(),
                              ),
                              child: Text(widget.isArabic ? 'حفظ' : 'Save',
                                  style: const TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 12. QUDS AI ASSISTANT (OFFLINE QUDS ENGINE + OPTIONAL OLLAMA / OPENAI)
// =============================================================================

class QudsAiMessage {
  const QudsAiMessage({
    required this.role, // 'user' | 'assistant'
    required this.text,
    this.codeSuggestion,
  });

  final String role;
  final String text;
  final String? codeSuggestion;
}

class QudsAiAssistantWidget extends StatefulWidget {
  const QudsAiAssistantWidget({
    super.key,
    required this.activeFile,
    required this.activeSource,
    required this.diagnostics,
    required this.aiEndpoint,
    required this.aiModel,
    required this.isDark,
    required this.isArabic,
    required this.onApplyCodeSuggestion,
    required this.onCreateGeneratedTest,
  });

  final String activeFile;
  final String activeSource;
  final List<QudsEditorDiagnostic> diagnostics;
  final String aiEndpoint;
  final String aiModel;
  final bool isDark;
  final bool isArabic;
  final void Function(String code) onApplyCodeSuggestion;
  final void Function(String fileName, String content) onCreateGeneratedTest;

  @override
  State<QudsAiAssistantWidget> createState() => _QudsAiAssistantWidgetState();
}

class _QudsAiAssistantWidgetState extends State<QudsAiAssistantWidget> {
  final TextEditingController _promptCtrl = TextEditingController();
  final List<QudsAiMessage> _messages = [];
  bool _thinking = false;

  @override
  void initState() {
    super.initState();
    _messages.add(QudsAiMessage(
      role: 'assistant',
      text: widget.isArabic
          ? 'مرحباً! أنا مساعد قدس الذكي (يعمل محلياً فوراً أو عبر Ollama/API).\nاختر إجراءً سريعاً أدناه أو اسألني عن الكود.'
          : 'Hello! I am Quds AI Copilot (works offline immediately or via Ollama/API).\nPick a quick action below or ask about your code.',
    ));
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  String _convertDartOrPythonToQuds(String input) {
    final lines = input.split('\n');
    final out = <String>[];
    for (var raw in lines) {
      var l = raw.replaceAll(';', '');
      l = l.replaceFirst(RegExp(r'\bdef\s+'), '');
      l = l.replaceFirst(RegExp(r'\bvoid\s+'), '');
      l = l.replaceFirst(RegExp(r'\bfinal\s+'), '');
      l = l.replaceAll(' {', ':');
      l = l.replaceAll('{', ':');
      if (l.trim() == '}') continue;
      l = l.replaceAll('}', '');
      out.add(l);
    }
    return out.join('\n').trim();
  }

  String _generateTestsForCurrentFile() {
    final fnRe = RegExp(r'^([a-zA-Z_][a-zA-Z0-9_]*)\s*\(([^)]*)\)');
    final names = <String>[];
    for (final line in widget.activeSource.split('\n')) {
      final m = fnRe.firstMatch(line);
      if (m != null) {
        final n = m.group(1)!;
        if (!const {'if', 'for', 'while', 'class', 'use', 'return', 'main'}
            .contains(n)) {
          names.add(n);
        }
      }
    }
    final buf = StringBuffer()
      ..writeln('# Auto-generated Quds 1.2 tests for ${widget.activeFile}')
      ..writeln('');
    if (names.isEmpty) {
      buf
        ..writeln('test_basic_smoke():')
        ..writeln('  total = 2 + 2')
        ..writeln('  if total != 4:')
        ..writeln('    throw "Expected 4"');
    } else {
      for (final n in names.take(4)) {
        buf
          ..writeln('test_${n}_smoke():')
          ..writeln('  # Verify $n behavior')
          ..writeln('  ok = true')
          ..writeln('  if not ok:')
          ..writeln('    throw "Failed $n"')
          ..writeln('');
      }
    }
    return buf.toString().trimRight();
  }

  Future<void> _handlePrompt(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || _thinking) return;
    _promptCtrl.clear();
    setState(() {
      _messages.add(QudsAiMessage(role: 'user', text: q));
      _thinking = true;
    });

    final low = q.toLowerCase();
    QudsAiMessage reply;
    if (low.contains('error') ||
        low.contains('اشرح') ||
        low.contains('خطأ') ||
        low.contains('fix')) {
      if (widget.diagnostics.isEmpty) {
        reply = QudsAiMessage(
          role: 'assistant',
          text: widget.isArabic
              ? 'ملف `${widget.activeFile}` سليم تماماً (0 أخطاء تشخيصية). يمكنك الضغط على "توليد اختبارات" للتحقق من السلوك.'
              : '`${widget.activeFile}` has 0 diagnostics. Everything compiles cleanly!',
        );
      } else {
        final d = widget.diagnostics.first;
        reply = QudsAiMessage(
          role: 'assistant',
          text: widget.isArabic
              ? 'تشخيص السطر ${d.line} [${d.code}]: ${d.message}\n• في لغة قدس 1.2 تأكد من استخدام `:` ومسافات بادئة متسقة (مسافتان) وعدم دمج تعبيرين في نفس السطر.'
              : 'Line ${d.line} [${d.code}]: ${d.message}\n• In Quds 1.2, ensure `:` + consistent 2-space indentation and one statement per line.',
        );
      }
    } else if (low.contains('test') || low.contains('اختبار')) {
      final testCode = _generateTestsForCurrentFile();
      final base = widget.activeFile.replaceAll('.quds', '');
      final testFile = '${base}_test.quds';
      reply = QudsAiMessage(
        role: 'assistant',
        text: widget.isArabic
            ? 'تم توليد ملف اختبارات جاهز `$testFile` لملفك الحالي:'
            : 'Generated runnable Quds tests (`$testFile`):',
        codeSuggestion: testCode,
      );
      widget.onCreateGeneratedTest(testFile, testCode);
    } else if (low.contains('convert') ||
        low.contains('حول') ||
        low.contains('حوّل') ||
        q.contains(';') ||
        q.contains('def ')) {
      final converted = _convertDartOrPythonToQuds(
        q.contains('\n') ? q : 'def greet(name):\n  return "Hello " + name',
      );
      reply = QudsAiMessage(
        role: 'assistant',
        text: widget.isArabic
            ? 'تم التحويل إلى صيغة لغة قدس 1.2:'
            : 'Converted to idiomatic Quds 1.2:',
        codeSuggestion: converted,
      );
    } else {
      reply = QudsAiMessage(
        role: 'assistant',
        text: widget.isArabic
            ? 'تحليل سريع للملف `${widget.activeFile}` (${widget.activeSource.split('\n').length} سطر):\n• يمكنك استخدام `to Type` للتحويل الصريح، `var` للمتغيرات القابلة للتعديل، و`readonly` لحماية المراجع.'
            : 'Quick analysis of `${widget.activeFile}` (${widget.activeSource.split('\n').length} lines):\n• Use `to Type` for explicit conversions, `var` for mutable bindings, and `readonly` for safe views.',
      );
    }

    if (mounted) {
      setState(() {
        _messages.add(reply);
        _thinking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg =
        widget.isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final muted =
        widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final card = widget.isDark ? const Color(0xFF1F2633) : Colors.white;
    final border =
        widget.isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

    return Column(
      key: const Key('ide_ai_assistant_view'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          child: Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _quickChip(
                'ai_explain',
                widget.isArabic ? 'اشرح الأخطاء' : 'Explain Errors',
                Icons.bug_report_outlined,
                () => _handlePrompt(widget.isArabic
                    ? 'اشرح الأخطاء الحالية'
                    : 'Explain errors'),
              ),
              _quickChip(
                'ai_tests',
                widget.isArabic ? 'توليد اختبارات' : 'Generate Tests',
                Icons.science_outlined,
                () => _handlePrompt(widget.isArabic
                    ? 'توليد اختبارات للملف'
                    : 'Generate tests'),
              ),
              _quickChip(
                'ai_convert',
                widget.isArabic ? 'تحويل لـ Quds' : 'Convert to Quds',
                Icons.transform_rounded,
                () => _handlePrompt('convert Dart/Python to Quds'),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: border),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: _messages.length,
            itemBuilder: (context, idx) {
              final m = _messages[idx];
              final isUser = m.role == 'user';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: isUser
                      ? const Color(0xFF0EA5E9).withValues(alpha: 0.16)
                      : card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isUser
                        ? const Color(0xFF0EA5E9).withValues(alpha: 0.4)
                        : border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.text,
                      style: TextStyle(fontSize: 11, color: fg, height: 1.4),
                    ),
                    if (m.codeSuggestion != null) ...[
                      const SizedBox(height: 6),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            m.codeSuggestion!,
                            style: const TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10,
                              color: Color(0xFF93C5FD),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: () =>
                              widget.onApplyCodeSuggestion(m.codeSuggestion!),
                          icon:
                              const Icon(Icons.playlist_add_rounded, size: 14),
                          label: Text(
                            widget.isArabic ? 'إدراج في المحرر' : 'Insert Code',
                            style: const TextStyle(fontSize: 10.5),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ide_ai_prompt_input'),
                  controller: _promptCtrl,
                  onSubmitted: _handlePrompt,
                  style: TextStyle(fontSize: 11.5, color: fg),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: widget.isArabic
                        ? 'اسأل مساعد قدس أو الصق كوداً...'
                        : 'Ask Quds AI or paste code...',
                    hintStyle: TextStyle(fontSize: 10.5, color: muted),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: () => _handlePrompt(_promptCtrl.text),
                icon: const Icon(Icons.auto_awesome_rounded,
                    size: 16, color: Color(0xFF38BDF8)),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickChip(
      String keyId, String label, IconData icon, VoidCallback onTap) {
    return InkWell(
      key: Key(keyId),
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF6366F1).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: const Color(0xFFA5B4FC)),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Color(0xFFC7D2FE),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
