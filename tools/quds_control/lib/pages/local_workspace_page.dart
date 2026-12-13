/// Dedicated Local Workspace Page for `Quds Web Control`:
/// Pull remote site -> Edit locally with Smart Multi-Language Editor ->
/// Manage Packages -> Run Embedded Local QudsHttpServer & Startup ->
/// Review Diff & Push back to Remote Server!
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import '../services/browser_launcher.dart';
import '../services/local_workspace_service.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';
import '../widgets/package_manager_sheet.dart';
import '../widgets/smart_code_editor.dart';

class LocalWorkspacePage extends StatefulWidget {
  const LocalWorkspacePage({
    super.key,
    required this.node,
    required this.server,
    required this.apiClient,
    required this.workspaceService,
    required this.localDir,
    required this.isArabic,
  });

  final QudsControlNode node;
  final QudsManagedServer server;
  final QudsPanelApiClient apiClient;
  final LocalWorkspaceService workspaceService;
  final String localDir;
  final bool isArabic;

  @override
  State<LocalWorkspacePage> createState() => _LocalWorkspacePageState();
}

class _LocalWorkspacePageState extends State<LocalWorkspacePage> {
  String _currentRel = '';
  LocalWorkspaceDiff? _diff;
  List<FileSystemEntity> _entries = const [];
  bool _busySync = false;

  // Embedded local QudsHttpServer for instant local testing!
  QudsHttpServer? _localServer;
  bool _startingLocal = false;
  final List<String> _localLogs = [];

  String t(String ar, String en) => widget.isArabic ? ar : en;

  String get _siteName =>
      widget.server.rootDir
          .split(RegExp(r'[/\\]'))
          .where((s) => s.isNotEmpty)
          .lastOrNull ??
      'site';

  @override
  void initState() {
    super.initState();
    _refreshLocal();
  }

  @override
  void dispose() {
    if (_localServer != null) {
      unawaited(setAndroidWebForegroundService(running: false));
      _localServer!.close(force: true);
    }
    super.dispose();
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor:
              isError ? const Color(0xFFBE123C) : const Color(0xFF047857),
        ),
      );
  }

  void _refreshLocal() {
    final targetDir = _currentRel.isEmpty
        ? Directory(widget.localDir)
        : Directory(
            '${widget.localDir}${Platform.pathSeparator}${_currentRel.replaceAll('/', Platform.pathSeparator)}',
          );
    final list = targetDir.existsSync()
        ? targetDir.listSync(followLinks: false).where((e) {
            final name = e.path.split(Platform.pathSeparator).last;
            return name != '.quds_sync.json' &&
                name != '.quds_web' &&
                name != '.dart_tool';
          }).toList()
        : <FileSystemEntity>[];
    list.sort((a, b) {
      final ad = a is Directory;
      final bd = b is Directory;
      if (ad != bd) return ad ? -1 : 1;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });
    setState(() {
      _entries = list;
      _diff = widget.workspaceService.computeDiff(widget.localDir);
    });
  }

  String _relOf(FileSystemEntity entity) {
    final root = Directory(widget.localDir).absolute.path;
    final abs = entity.absolute.path;
    if (abs.startsWith('$root${Platform.pathSeparator}')) {
      return abs
          .substring(root.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
    }
    return entity.path.split(Platform.pathSeparator).last;
  }

  Future<void> _toggleLocalServer() async {
    if (_startingLocal) return;
    if (_localServer != null) {
      unawaited(setAndroidWebForegroundService(running: false));
      await _localServer!.close(force: true);
      setState(() {
        _localServer = null;
        _localLogs.add('[LOCAL] Server stopped.');
      });
      return;
    }
    setState(() => _startingLocal = true);
    try {
      final srv = QudsHttpServer(
        rootDir: widget.localDir,
        host: '127.0.0.1',
        port: 0,
        logRequests: false,
        runStartupOnBoot: true,
      );
      await srv.start();
      if (!mounted) {
        await srv.close(force: true);
        return;
      }
      unawaited(
        setAndroidWebForegroundService(running: true, url: '${srv.uri}'),
      );
      setState(() {
        _localServer = srv;
        _startingLocal = false;
        _localLogs.add('[LOCAL] Serving ${srv.uri} (PID $pid)');
        if (srv.lastStartupResult?.executed == true) {
          _localLogs.add(
            '[STARTUP] ${srv.lastStartupResult!.ok ? 'OK' : 'ERR'} (${srv.lastStartupResult!.durationMs}ms)',
          );
        }
      });
      _snack(t('تم تشغيل السيرفر المحلي على ${srv.uri}',
          'Local test server live at ${srv.uri}'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _startingLocal = false;
        _localLogs.add('[ERROR] $e');
      });
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _runLocalStartup() async {
    try {
      final res = await QudsWebStartupRunner.runIfNeeded(
        widget.localDir,
        force: true,
        trigger: 'local_workspace',
      );
      setState(() {
        _localLogs.add(
          '[STARTUP] ${res.skipped ? 'SKIPPED: ${res.skipReason}' : (res.ok ? 'OK (${res.durationMs}ms)' : 'FAILED: ${res.error}')}',
        );
        if (res.output.trim().isNotEmpty) {
          _localLogs.addAll(res.output.trim().split('\n'));
        }
      });
      _snack(
        res.skipped
            ? t('لا يوجد startup.quds أو أوامر startup مهيّأة',
                'No startup script/commands configured')
            : (res.ok
                ? t('تم تنفيذ Startup محلياً بنجاح',
                    'Local startup completed cleanly')
                : t('فشل Startup: ${res.error}', 'Startup failed')),
        isError: !res.ok,
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _rePullFromRemote() async {
    if (_busySync) return;
    setState(() => _busySync = true);
    try {
      final res = await widget.workspaceService.pullFromRemote(
        node: widget.node,
        server: widget.server,
        apiClient: widget.apiClient,
      );
      if (!mounted) return;
      setState(() => _busySync = false);
      _refreshLocal();
      _snack(t('تم سحب أحدث نسخة (${res.fileCount} ملف)',
          'Pulled latest (${res.fileCount} files)'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busySync = false);
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _openPushDialog() async {
    final diff = widget.workspaceService.computeDiff(widget.localDir);
    if (!diff.hasChanges) {
      _snack(t('لا توجد تعديلات محلية لرفعها', 'No local changes to push'));
      return;
    }

    final selected = <String>{
      ...diff.added,
      ...diff.modified,
      ...diff.deleted,
    };
    var bumpCache = true;
    var runStartup = false;
    var forceOverwrite = false;
    var pushing = false;
    String? err;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QudsColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => FractionallySizedBox(
          heightFactor: 0.82,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: QudsColors.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        t('مراجعة ورفع التعديلات للسيرفر البعيد',
                            'Review & Push Changes to Remote'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${diff.added.length} ${t('جديد', 'added')}  •  ${diff.modified.length} ${t('معدّل', 'modified')}  •  ${diff.deleted.length} ${t('محذوف', 'deleted')}',
                        style: const TextStyle(
                            fontSize: 12, color: QudsColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: QudsColors.divider),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    children: [
                      for (final p in diff.added)
                        CheckboxListTile(
                          dense: true,
                          value: selected.contains(p),
                          onChanged: (v) => setLocal(() =>
                              v == true ? selected.add(p) : selected.remove(p)),
                          title: Text(p,
                              textDirection: TextDirection.ltr,
                              style: qudsMonoStyle(size: 12)),
                          secondary: const QudsStatusPill(
                              label: 'A', color: QudsColors.emerald),
                        ),
                      for (final p in diff.modified)
                        CheckboxListTile(
                          dense: true,
                          value: selected.contains(p),
                          onChanged: (v) => setLocal(() =>
                              v == true ? selected.add(p) : selected.remove(p)),
                          title: Text(p,
                              textDirection: TextDirection.ltr,
                              style: qudsMonoStyle(size: 12)),
                          secondary: const QudsStatusPill(
                              label: 'M', color: QudsColors.amber),
                        ),
                      for (final p in diff.deleted)
                        CheckboxListTile(
                          dense: true,
                          value: selected.contains(p),
                          onChanged: (v) => setLocal(() =>
                              v == true ? selected.add(p) : selected.remove(p)),
                          title: Text(p,
                              textDirection: TextDirection.ltr,
                              style: qudsMonoStyle(
                                  size: 12, color: QudsColors.coral)),
                          secondary: const QudsStatusPill(
                              label: 'D', color: QudsColors.coral),
                        ),
                      const Divider(color: QudsColors.divider),
                      SwitchListTile(
                        dense: true,
                        value: bumpCache,
                        onChanged: (v) => setLocal(() => bumpCache = v),
                        title: Text(t('تحديث الكاش تلقائياً بعد الرفع',
                            'Bump cache automatically after push')),
                      ),
                      SwitchListTile(
                        dense: true,
                        value: runStartup,
                        onChanged: (v) => setLocal(() => runStartup = v),
                        title: Text(t('تشغيل أمر Startup بعد الرفع',
                            'Trigger Startup hook after push')),
                      ),
                      SwitchListTile(
                        dense: true,
                        value: forceOverwrite,
                        onChanged: (v) => setLocal(() => forceOverwrite = v),
                        title: Text(t('تجاوز تعارضات السيرفر (Force)',
                            'Override server conflicts (Force)')),
                      ),
                      if (err != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(err!,
                              style: const TextStyle(
                                  fontSize: 12, color: QudsColors.coral)),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: (pushing || selected.isEmpty)
                        ? null
                        : () async {
                            setLocal(() {
                              pushing = true;
                              err = null;
                            });
                            try {
                              await widget.workspaceService.pushToRemote(
                                node: widget.node,
                                server: widget.server,
                                apiClient: widget.apiClient,
                                localDir: widget.localDir,
                                selectedPaths: selected,
                                force: forceOverwrite,
                                bumpCache: bumpCache,
                                runStartup: runStartup,
                              );
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              _refreshLocal();
                              _snack(t(
                                  'تم رفع ${selected.length} تغيير إلى السيرفر بنجاح',
                                  'Pushed ${selected.length} changes to server'));
                            } on QudsPanelApiException catch (e) {
                              setLocal(() {
                                pushing = false;
                                err = e.statusCode == 409
                                    ? t('تعارض: تم تعديل ملف على السيرفر. فعّل Force للاستبدال أو اسحب الأحدث.',
                                        'Conflict (409): server files changed. Enable Force or Re-Pull.')
                                    : e.message;
                              });
                            } catch (e) {
                              setLocal(() {
                                pushing = false;
                                err = e.toString();
                              });
                            }
                          },
                    icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: Text(pushing
                        ? t('جاري الرفع...', 'Pushing...')
                        : t('رفع ${selected.length} تغيير للسيرفر',
                            'Push ${selected.length} Changes')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLocalFile(File file) async {
    final rel = _relOf(file);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _LocalSmartFileEditorPage(
          file: file,
          relPath: rel,
          localDir: widget.localDir,
          isArabic: widget.isArabic,
          onSaved: _refreshLocal,
        ),
      ),
    );
    _refreshLocal();
  }

  Future<void> _createNewLocalFile() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: QudsColors.surface,
        title: Text(t('ملف محلي جديد', 'New Local File')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: qudsMonoStyle(size: 13),
          decoration: InputDecoration(
            labelText: t('اسم الملف', 'File Name'),
            hintText: 'startup.quds',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t('إلغاء', 'Cancel'))),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: Text(t('إنشاء', 'Create'))),
        ],
      ),
    );
    if (name == null || name.isEmpty || name.contains('..')) return;
    final rel = _currentRel.isEmpty ? name : '$_currentRel/$name';
    final f = File(
      '${widget.localDir}${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}',
    );
    f.parent.createSync(recursive: true);
    if (!f.existsSync()) f.writeAsStringSync('');
    _refreshLocal();
    if (mounted) await _openLocalFile(f);
  }

  @override
  Widget build(BuildContext context) {
    final diff = _diff;
    final changes = diff?.totalChanges ?? 0;

    return Scaffold(
      appBar: AppBar(
        shape: const Border(bottom: BorderSide(color: QudsColors.divider)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${t('مساحة العمل المحلية', 'Local Workspace')} · $_siteName',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(
              widget.localDir,
              textDirection: TextDirection.ltr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: qudsMonoStyle(size: 10.5, color: QudsColors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: t('إدارة الحزم محلياً', 'Local Packages'),
            onPressed: () => showProjectPackageManagerSheet(
              context: context,
              delegate: LocalProjectPackageDelegate(
                localDir: widget.localDir,
                onMutated: _refreshLocal,
              ),
              isArabic: widget.isArabic,
              projectTitle: '$_siteName (Local)',
            ),
            icon: const Icon(Icons.inventory_2_outlined,
                color: QudsColors.emerald),
          ),
          IconButton(
            tooltip: t('سحب أحدث نسخة من السيرفر', 'Re-Pull from Server'),
            onPressed: _busySync ? null : _rePullFromRemote,
            icon: const Icon(Icons.cloud_download_outlined),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: FilledButton.icon(
              onPressed: changes == 0 ? null : _openPushDialog,
              icon: const Icon(Icons.cloud_upload_rounded, size: 17),
              label: Text(
                changes > 0
                    ? '${t('رفع', 'Push')} ($changes)'
                    : t('متزامن', 'Synced'),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Local Live Test Server Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: QudsColors.chrome,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _startingLocal ? null : _toggleLocalServer,
                  icon: Icon(
                    _localServer != null
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded,
                    color: _localServer != null
                        ? QudsColors.coral
                        : QudsColors.emerald,
                    size: 18,
                  ),
                  label: Text(_localServer != null
                      ? t('إيقاف السيرفر المحلي', 'Stop Local Server')
                      : t('تشغيل وتجربة محلياً', 'Run & Test Locally')),
                ),
                OutlinedButton.icon(
                  onPressed: _runLocalStartup,
                  icon: const Icon(Icons.bolt_rounded,
                      size: 16, color: QudsColors.amber),
                  label: Text(t('تشغيل Startup محلياً', 'Run Local Startup')),
                ),
                OutlinedButton.icon(
                  onPressed: _createNewLocalFile,
                  icon: const Icon(Icons.note_add_outlined, size: 16),
                  label: Text(t('ملف جديد', 'New File')),
                ),
                if (_localServer != null) ...[
                  FilledButton.icon(
                    key: const Key('btn_open_local_test_browser'),
                    style: FilledButton.styleFrom(
                      backgroundColor: QudsColors.sky,
                      foregroundColor: const Color(0xFF04101D),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => openOrCopyUrlInBrowser(
                      context,
                      url: '${_localServer!.uri}',
                      isArabic: widget.isArabic,
                    ),
                    icon: const Icon(Icons.open_in_browser_rounded, size: 17),
                    label: Text(
                      t('فتح الموقع في المتصفح', 'Open in Browser'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  ActionChip(
                    backgroundColor: QudsColors.emerald.withValues(alpha: 0.14),
                    avatar: const Icon(Icons.copy_rounded,
                        size: 14, color: QudsColors.emerald),
                    label: Text(
                      '${_localServer!.uri}',
                      textDirection: TextDirection.ltr,
                      style: qudsMonoStyle(
                          size: 11.5,
                          color: QudsColors.emerald,
                          weight: FontWeight.w700),
                    ),
                    onPressed: () {
                      Clipboard.setData(
                          ClipboardData(text: '${_localServer!.uri}'));
                      _snack(t('تم نسخ رابط التجربة المحلية',
                          'Local test URL copied'));
                    },
                  ),
                ],
              ],
            ),
          ),

          // Breadcrumb
          if (_currentRel.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: QudsColors.surface,
              child: Row(
                children: [
                  InkWell(
                    onTap: () {
                      final parts = _currentRel.split('/');
                      parts.removeLast();
                      setState(() => _currentRel = parts.join('/'));
                      _refreshLocal();
                    },
                    child: Row(
                      children: [
                        const Icon(Icons.arrow_upward_rounded, size: 16),
                        const SizedBox(width: 6),
                        Text('/$_currentRel',
                            textDirection: TextDirection.ltr,
                            style:
                                qudsMonoStyle(size: 12, color: QudsColors.sky)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // File List
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) {
                final entity = _entries[i];
                final isDir = entity is Directory;
                final rel = _relOf(entity);
                final name = rel.split('/').last;
                final isAdded = diff?.added.contains(rel) == true;
                final isModified = diff?.modified.contains(rel) == true;

                return ListTile(
                  tileColor: QudsColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: QudsColors.border),
                  ),
                  leading: Icon(
                    isDir ? Icons.folder_rounded : Icons.code_rounded,
                    color: isDir ? QudsColors.amber : QudsColors.emerald,
                  ),
                  title: Text(
                    name,
                    textDirection: TextDirection.ltr,
                    style: qudsMonoStyle(size: 13, weight: FontWeight.w600),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isAdded)
                        const QudsStatusPill(
                            label: 'A', color: QudsColors.emerald),
                      if (isModified)
                        const QudsStatusPill(
                            label: 'M', color: QudsColors.amber),
                      if (!isDir)
                        IconButton(
                          tooltip: t('حذف', 'Delete'),
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18, color: QudsColors.coral),
                          onPressed: () {
                            (entity as File).deleteSync();
                            _refreshLocal();
                          },
                        ),
                    ],
                  ),
                  onTap: () {
                    if (isDir) {
                      setState(() => _currentRel = rel);
                      _refreshLocal();
                    } else {
                      _openLocalFile(entity as File);
                    }
                  },
                );
              },
            ),
          ),

          if (_localLogs.isNotEmpty)
            Container(
              height: 96,
              width: double.infinity,
              color: const Color(0xFF05080F),
              padding: const EdgeInsets.all(10),
              child: ListView.builder(
                itemCount: _localLogs.length,
                itemBuilder: (_, i) => Text(
                  _localLogs[i],
                  textDirection: TextDirection.ltr,
                  style:
                      qudsMonoStyle(size: 11, color: QudsColors.textSecondary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LocalSmartFileEditorPage extends StatefulWidget {
  const _LocalSmartFileEditorPage({
    required this.file,
    required this.relPath,
    required this.localDir,
    required this.isArabic,
    required this.onSaved,
  });

  final File file;
  final String relPath;
  final String localDir;
  final bool isArabic;
  final VoidCallback onSaved;

  @override
  State<_LocalSmartFileEditorPage> createState() =>
      _LocalSmartFileEditorPageState();
}

class _LocalSmartFileEditorPageState extends State<_LocalSmartFileEditorPage> {
  late final SmartCodeTextController _ctrl;
  late String _savedText;
  bool _dirty = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _savedText = widget.file.existsSync() ? widget.file.readAsStringSync() : '';
    _ctrl = SmartCodeTextController(
      text: _savedText,
      language: WebEditorLanguage.detectFromPath(widget.relPath),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    widget.file.writeAsStringSync(_ctrl.text, flush: true);
    _savedText = _ctrl.text;
    setState(() => _dirty = false);
    widget.onSaved();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF047857),
        content: Text(t('تم الحفظ محلياً', 'Saved locally')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        shape: const Border(bottom: BorderSide(color: QudsColors.divider)),
        title: Text(
          widget.relPath,
          textDirection: TextDirection.ltr,
          style: qudsMonoStyle(size: 13.5, weight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton.icon(
              onPressed: _dirty ? _save : null,
              icon: const Icon(Icons.save_rounded, size: 17),
              label: Text(t('حفظ محلياً', 'Save Local')),
            ),
          ),
        ],
      ),
      body: QudsWebSmartEditor(
        controller: _ctrl,
        filePath: widget.relPath,
        isArabic: widget.isArabic,
        isDirty: _dirty,
        onChanged: (v) {
          final nowDirty = v != _savedText;
          if (nowDirty != _dirty) setState(() => _dirty = nowDirty);
        },
        onOpenPackages: () => showProjectPackageManagerSheet(
          context: context,
          delegate: LocalProjectPackageDelegate(
            localDir: widget.localDir,
            onMutated: widget.onSaved,
          ),
          isArabic: widget.isArabic,
          projectTitle: 'Local Workspace',
        ),
      ),
    );
  }
}
