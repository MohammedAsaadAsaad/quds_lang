/// Hardened Remote Project File Explorer, Properties Inspector, Code Editor,
/// and File Uploader for `Quds Control`.
///
/// Communicates exclusively through Ed25519-signed `/api/servers/:target/files`
/// endpoints with canonical root-jail enforcement, write-only `.env` secret
/// protection, optimistic SHA-256 concurrency locking, and atomic uploads.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import '../services/local_workspace_service.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';
import '../widgets/package_manager_sheet.dart';
import '../widgets/smart_code_editor.dart';
import 'local_workspace_page.dart';

class ProjectFilesTab extends StatefulWidget {
  const ProjectFilesTab({
    super.key,
    required this.node,
    required this.server,
    required this.apiClient,
    required this.isArabic,
    required this.onJumpToEnvTab,
    required this.onBumpCache,
  });

  final QudsControlNode node;
  final QudsManagedServer server;
  final QudsPanelApiClient apiClient;
  final bool isArabic;
  final VoidCallback onJumpToEnvTab;
  final Future<void> Function() onBumpCache;

  @override
  State<ProjectFilesTab> createState() => _ProjectFilesTabState();
}

class _ProjectFilesTabState extends State<ProjectFilesTab> {
  String _currentPath = '';
  String _search = '';
  bool _loading = true;
  String? _error;
  QudsRemoteFileListing? _listing;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  bool get _canWrite => widget.node.canAtLeast(QudsPanelRole.operator);
  bool get _isAdmin => widget.node.canAtLeast(QudsPanelRole.admin);

  @override
  void initState() {
    super.initState();
    _loadDir('');
  }

  void _snack(String msg, {bool isError = false, SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor:
              isError ? const Color(0xFFBE123C) : const Color(0xFF047857),
          action: action,
        ),
      );
  }

  Future<void> _loadDir(String path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient.listFiles(
        widget.node,
        widget.server.targetId,
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _currentPath = res.path;
        _listing = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pullOrOpenLocalWorkspace() async {
    final svc = LocalWorkspaceService();
    final existing = await svc.hasLocalWorkspace(widget.node, widget.server);
    if (existing) {
      final dir = await svc.workspacePathFor(widget.node, widget.server);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => LocalWorkspacePage(
            node: widget.node,
            server: widget.server,
            apiClient: widget.apiClient,
            workspaceService: svc,
            localDir: dir,
            isArabic: widget.isArabic,
          ),
        ),
      );
      await _loadDir(_currentPath);
      return;
    }

    _snack(t('جاري تنزيل المشروع من السيرفر البعيد...',
        'Pulling project from remote server...'));
    try {
      final res = await svc.pullFromRemote(
        node: widget.node,
        server: widget.server,
        apiClient: widget.apiClient,
      );
      if (!mounted) return;
      _snack(t('تم تنزيل ${res.fileCount} ملف بنجاح',
          'Pulled ${res.fileCount} files locally'));
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => LocalWorkspacePage(
            node: widget.node,
            server: widget.server,
            apiClient: widget.apiClient,
            workspaceService: svc,
            localDir: res.localDir,
            isArabic: widget.isArabic,
          ),
        ),
      );
      await _loadDir(_currentPath);
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  String _joinCurrent(String childName) {
    final clean = childName.trim().replaceAll('\\', '/').replaceAll(RegExp(r'^/+|/+$'), '');
    if (_currentPath.isEmpty) return clean;
    return '$_currentPath/$clean';
  }

  Future<void> _openEntry(QudsRemoteFileEntry entry) async {
    if (entry.isDir) {
      if (entry.isProtected) {
        _snack(
          t('مجلد محمي (${entry.name}) لا يمكن استكشافه عن بُعد لأسباب أمنية',
              'Protected folder (${entry.name}) cannot be browsed remotely'),
          isError: true,
        );
        return;
      }
      await _loadDir(entry.path);
      return;
    }

    if (entry.isProtected) {
      final isEnv = entry.name == '.env' || entry.name.startsWith('.env.');
      _snack(
        isEnv
            ? t('ملف .env محمي بالكتابة فقط — استخدم تبويب .env الآمن لتعديله',
                '.env is protected — use the secure write-only .env tab')
            : t('ملف سري محمي (${entry.name}) محظور الوصول إليه عن بُعد',
                'Protected secret file (${entry.name}) is blocked remotely'),
        isError: !isEnv,
        action: isEnv
            ? SnackBarAction(
                label: t('فتح .env', 'Open .env'),
                textColor: Colors.white,
                onPressed: widget.onJumpToEnvTab,
              )
            : null,
      );
      return;
    }

    if (!entry.isEditable) {
      await _showPropertiesSheet(entry);
      return;
    }

    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => RemoteFileEditorPage(
          node: widget.node,
          server: widget.server,
          apiClient: widget.apiClient,
          filePath: entry.path,
          isArabic: widget.isArabic,
          onBumpCache: widget.onBumpCache,
        ),
      ),
    );
    if (changed == true) {
      await _loadDir(_currentPath);
    }
  }

  Future<void> _showPropertiesSheet(QudsRemoteFileEntry entry) async {
    try {
      final stat = await widget.apiClient.statFile(
        widget.node,
        widget.server.targetId,
        entry.path,
      );
      if (!mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: QudsColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(_iconFor(entry), color: _colorFor(entry), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stat.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            stat.path.isEmpty ? '/' : '/${stat.path}',
                            textDirection: TextDirection.ltr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: qudsMonoStyle(
                                size: 11.5, color: QudsColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (stat.isProtected)
                      QudsStatusPill(
                        label: t('محمي', 'PROTECTED'),
                        color: QudsColors.amber,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                QudsListGroup(
                  children: [
                    _propRow(
                      t('النوع', 'Type'),
                      stat.isDir
                          ? t('مجلد', 'Directory')
                          : '${stat.mimeType}${stat.extension.isEmpty ? '' : ' (.${stat.extension})'}',
                      mono: !stat.isDir,
                    ),
                    if (!stat.isDir)
                      _propRow(
                        t('الحجم', 'Size'),
                        '${_formatSize(stat.sizeBytes)} (${stat.sizeBytes} B)',
                        mono: true,
                      ),
                    if (stat.lineCount != null)
                      _propRow(
                        t('عدد الأسطر', 'Lines'),
                        '${stat.lineCount}',
                        mono: true,
                      ),
                    if (stat.childCount != null)
                      _propRow(
                        t('العناصر بالداخل', 'Items Inside'),
                        '${stat.childCount}',
                        mono: true,
                      ),
                    _propRow(
                      t('الصلاحيات', 'Permissions'),
                      '${stat.permissions} (${stat.modeOctal})',
                      mono: true,
                    ),
                    _propRow(
                      t('آخر تعديل', 'Modified'),
                      _formatIso(stat.modifiedIso),
                      mono: true,
                    ),
                    if (stat.sha256 != null)
                      _propRow(
                        'SHA-256',
                        stat.sha256!,
                        mono: true,
                        onCopy: () {
                          Clipboard.setData(ClipboardData(text: stat.sha256!));
                          _snack(t('تم نسخ بصمة SHA-256', 'SHA-256 copied'));
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: stat.path));
                          Navigator.of(ctx).pop();
                          _snack(t('تم نسخ المسار النسبي', 'Path copied'));
                        },
                        icon: const Icon(Icons.copy_rounded, size: 17),
                        label: Text(t('نسخ المسار', 'Copy Path')),
                      ),
                    ),
                    if (!stat.isDir && stat.isEditable) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _openEntry(entry);
                          },
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: Text(t('تعديل ورفع', 'Edit & Upload')),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _openCreateFileDialog() async {
    final nameCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    var busy = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: QudsColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: QudsColors.border),
          ),
          title: Text(
            t('إنشاء ملف جديد', 'Create New File'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${t('المجلد الحالي', 'Folder')}: /${_currentPath.isEmpty ? '' : '$_currentPath/'}',
                  textDirection: TextDirection.ltr,
                  style:
                      qudsMonoStyle(size: 11.5, color: QudsColors.textSecondary),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  style: qudsMonoStyle(size: 13),
                  decoration: InputDecoration(
                    labelText: t('اسم الملف', 'File Name'),
                    hintText: 'about.qhtml',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contentCtrl,
                  maxLines: 5,
                  style: qudsMonoStyle(size: 12.5),
                  decoration: InputDecoration(
                    labelText: t('المحتوى المبدئي (اختياري)', 'Initial Content (optional)'),
                    alignLabelWithHint: true,
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!,
                      style: const TextStyle(
                          fontSize: 12, color: QudsColors.coral)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) return;
                      setLocal(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        final targetPath = _joinCurrent(name);
                        await widget.apiClient.writeFile(
                          widget.node,
                          widget.server.targetId,
                          path: targetPath,
                          content: contentCtrl.text,
                          createOnly: true,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _snack(t('تم إنشاء الملف $name', 'Created $name'));
                        await _loadDir(_currentPath);
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          err = e.toString();
                        });
                      }
                    },
              icon: const Icon(Icons.note_add_rounded, size: 17),
              label: Text(t('إنشاء ورفع', 'Create')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreateFolderDialog() async {
    final nameCtrl = TextEditingController();
    var busy = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: QudsColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: QudsColors.border),
          ),
          title: Text(
            t('إنشاء مجلد جديد', 'New Folder'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: qudsMonoStyle(size: 13),
                decoration: InputDecoration(
                  labelText: t('اسم المجلد', 'Folder Name'),
                  hintText: 'components',
                ),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!,
                    style:
                        const TextStyle(fontSize: 12, color: QudsColors.coral)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) return;
                      setLocal(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        await widget.apiClient.createDirectory(
                          widget.node,
                          widget.server.targetId,
                          _joinCurrent(name),
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _snack(t('تم إنشاء المجلد', 'Folder created'));
                        await _loadDir(_currentPath);
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          err = e.toString();
                        });
                      }
                    },
              icon: const Icon(Icons.create_new_folder_rounded, size: 17),
              label: Text(t('إنشاء', 'Create')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openUploadFileSheet() async {
    final localPathCtrl = TextEditingController();
    final remoteNameCtrl = TextEditingController();
    final pasteContentCtrl = TextEditingController();
    var mode = 0; // 0: Local device file path -> base64 upload, 1: Direct text upload
    var allowOverwrite = true;
    var busy = false;
    String? err;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QudsColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: 14),
                Text(
                  t('رفع ملف إلى السيرفر', 'Upload File to Server'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${t('المسار الهدف', 'Target')}: /${_currentPath.isEmpty ? '' : '$_currentPath/'}  •  ${t('الحد الأقصى 5 MB', 'Max 5 MB')}',
                  textDirection: TextDirection.ltr,
                  style: qudsMonoStyle(
                      size: 11.5, color: QudsColors.textSecondary),
                ),
                const SizedBox(height: 12),
                QudsSegmentedControl(
                  labels: [
                    t('من ملف محلي', 'Local File'),
                    t('نص / كود مباشر', 'Paste Code'),
                  ],
                  selectedIndex: mode,
                  onChanged: (i) => setLocal(() => mode = i),
                ),
                const SizedBox(height: 12),
                if (mode == 0) ...[
                  TextField(
                    controller: localPathCtrl,
                    style: qudsMonoStyle(size: 12.5),
                    decoration: InputDecoration(
                      labelText: t('مسار الملف على جهازك', 'Local File Path'),
                      hintText: '/storage/emulated/0/Download/index.qhtml',
                    ),
                    onChanged: (v) {
                      final trimmed = v.trim();
                      if (trimmed.isNotEmpty && remoteNameCtrl.text.isEmpty) {
                        final base = trimmed
                            .replaceAll('\\', '/')
                            .split('/')
                            .where((s) => s.isNotEmpty)
                            .lastOrNull;
                        if (base != null) remoteNameCtrl.text = base;
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: remoteNameCtrl,
                  style: qudsMonoStyle(size: 13),
                  decoration: InputDecoration(
                    labelText: t('اسم الملف على السيرفر', 'Remote File Name'),
                    hintText: 'page.qhtml',
                  ),
                ),
                if (mode == 1) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: pasteContentCtrl,
                    maxLines: 6,
                    style: qudsMonoStyle(size: 12.5),
                    decoration: InputDecoration(
                      labelText: t('محتوى الملف', 'File Content'),
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
                SwitchListTile(
                  value: allowOverwrite,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t('السماح بالاستبدال إذا كان الملف موجوداً',
                        'Overwrite if file already exists'),
                    style: const TextStyle(fontSize: 13),
                  ),
                  onChanged: (v) => setLocal(() => allowOverwrite = v),
                ),
                if (err != null) ...[
                  const SizedBox(height: 6),
                  Text(err!,
                      style: const TextStyle(
                          fontSize: 12, color: QudsColors.coral)),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final remoteName = remoteNameCtrl.text.trim();
                          if (remoteName.isEmpty) {
                            setLocal(() => err =
                                t('أدخل اسم الملف الهدف', 'Enter remote filename'));
                            return;
                          }
                          setLocal(() {
                            busy = true;
                            err = null;
                          });
                          try {
                            String encoding = 'utf8';
                            String payload = pasteContentCtrl.text;
                            if (mode == 0) {
                              final f = File(localPathCtrl.text.trim());
                              if (!f.existsSync()) {
                                throw StateError(t(
                                    'الملف المحلي غير موجود',
                                    'Local file does not exist'));
                              }
                              final bytes = await f.readAsBytes();
                              if (bytes.length >
                                  QudsPanelFileService.maxUploadBytes) {
                                throw StateError(t(
                                    'حجم الملف يتجاوز الحد الأقصى (5 MB)',
                                    'File exceeds 5 MB upload cap'));
                              }
                              encoding = 'base64';
                              payload = base64Encode(bytes);
                            }

                            await widget.apiClient.writeFile(
                              widget.node,
                              widget.server.targetId,
                              path: _joinCurrent(remoteName),
                              content: payload,
                              encoding: encoding,
                              createOnly: !allowOverwrite,
                            );
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            _snack(
                              t('تم رفع $remoteName للسيرفر بأمان',
                                  'Uploaded $remoteName safely'),
                            );
                            await _loadDir(_currentPath);
                          } catch (e) {
                            setLocal(() {
                              busy = false;
                              err = e.toString();
                            });
                          }
                        },
                  icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                  label: Text(busy
                      ? t('جاري الرفع...', 'Uploading...')
                      : t('رفع آمن للسيرفر', 'Upload Safely')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openRenameDialog(QudsRemoteFileEntry entry) async {
    final ctrl = TextEditingController(text: entry.path);
    var busy = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: QudsColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: QudsColors.border),
          ),
          title: Text(
            t('إعادة تسمية / نقل', 'Rename / Move'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                style: qudsMonoStyle(size: 13),
                decoration: InputDecoration(
                  labelText: t('المسار الجديد داخل المشروع', 'New Relative Path'),
                ),
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!,
                    style:
                        const TextStyle(fontSize: 12, color: QudsColors.coral)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final to = ctrl.text.trim();
                      if (to.isEmpty || to == entry.path) return;
                      setLocal(() {
                        busy = true;
                        err = null;
                      });
                      try {
                        await widget.apiClient.renameFile(
                          widget.node,
                          widget.server.targetId,
                          from: entry.path,
                          to: to,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _snack(t('تم التعديل بنجاح', 'Renamed successfully'));
                        await _loadDir(_currentPath);
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          err = e.toString();
                        });
                      }
                    },
              child: Text(t('حفظ', 'Rename')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(QudsRemoteFileEntry entry) async {
    var recursive = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: QudsColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: QudsColors.border),
          ),
          title: Text(
            t('تأكيد الحذف', 'Confirm Delete'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('هل تريد حذف «${entry.path}» نهائياً من السيرفر؟',
                    'Permanently delete "${entry.path}" from the server?'),
                style: const TextStyle(fontSize: 13.5),
              ),
              if (entry.isDir && _isAdmin) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: recursive,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t('حذف المجلد مع كافة محتوياته (Admin)',
                        'Delete recursively with contents (Admin)'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  onChanged: (v) => setLocal(() => recursive = v ?? false),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: QudsColors.coral,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(t('حذف نهائي', 'Delete')),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    try {
      await widget.apiClient.deleteFile(
        widget.node,
        widget.server.targetId,
        entry.path,
        recursive: recursive,
      );
      _snack(t('تم حذف ${entry.name}', 'Deleted ${entry.name}'));
      await _loadDir(_currentPath);
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _listing?.entries ?? const <QudsRemoteFileEntry>[];
    final filtered = _search.isEmpty
        ? entries
        : entries
            .where((e) => e.name.toLowerCase().contains(_search.toLowerCase()))
            .toList();

    final segments = _currentPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();

    return RefreshIndicator(
      onRefresh: () => _loadDir(_currentPath),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Breadcrumb + Quick Actions Surface
          QudsSurface(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (_currentPath.isNotEmpty)
                      IconButton(
                        tooltip: t('المجلد الأعلى', 'Up'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _loadDir(_listing?.parentPath ?? ''),
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _crumbChip('/', () => _loadDir(''),
                                active: segments.isEmpty),
                            for (var i = 0; i < segments.length; i++) ...[
                              const Icon(Icons.chevron_right_rounded,
                                  size: 16, color: QudsColors.textMuted),
                              _crumbChip(
                                segments[i],
                                () => _loadDir(
                                    segments.sublist(0, i + 1).join('/')),
                                active: i == segments.length - 1,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: t('تحديث', 'Refresh'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _loadDir(_currentPath),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _pullOrOpenLocalWorkspace,
                      icon: const Icon(Icons.sync_rounded,
                          size: 16, color: QudsColors.sky),
                      label: Text(
                        t('تنزيل وتجربة محلياً (Pull / Push)',
                            'Local Pull / Test / Push'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showProjectPackageManagerSheet(
                        context: context,
                        delegate: RemoteProjectPackageDelegate(
                          node: widget.node,
                          server: widget.server,
                          apiClient: widget.apiClient,
                        ),
                        isArabic: widget.isArabic,
                        projectTitle: widget.server.rootDir,
                      ),
                      icon: const Icon(Icons.inventory_2_outlined,
                          size: 16, color: QudsColors.emerald),
                      label: Text(
                        t('حزم المشروع', 'Packages'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          hintText: t('بحث في الملفات...', 'Filter files...'),
                        ),
                        onChanged: (v) => setState(() => _search = v.trim()),
                      ),
                    ),
                    if (_canWrite) ...[
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        tooltip: t('إضافة / رفع', 'Add / Upload'),
                        color: QudsColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: QudsColors.border),
                        ),
                        onSelected: (v) {
                          if (v == 'new_file') _openCreateFileDialog();
                          if (v == 'new_dir') _openCreateFolderDialog();
                          if (v == 'upload') _openUploadFileSheet();
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'new_file',
                            child: Row(
                              children: [
                                const Icon(Icons.note_add_rounded,
                                    size: 18, color: QudsColors.emerald),
                                const SizedBox(width: 10),
                                Text(t('ملف جديد', 'New File')),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'new_dir',
                            child: Row(
                              children: [
                                const Icon(Icons.create_new_folder_rounded,
                                    size: 18, color: QudsColors.amber),
                                const SizedBox(width: 10),
                                Text(t('مجلد جديد', 'New Folder')),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'upload',
                            child: Row(
                              children: [
                                const Icon(Icons.cloud_upload_rounded,
                                    size: 18, color: QudsColors.sky),
                                const SizedBox(width: 10),
                                Text(t('رفع ملف للسيرفر', 'Upload File')),
                              ],
                            ),
                          ),
                        ],
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: QudsColors.emerald,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.add_rounded,
                                  size: 18, color: Color(0xFF04130D)),
                              const SizedBox(width: 4),
                              Text(
                                t('إضافة', 'Add'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF04130D),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Security Shield Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: QudsColors.emerald.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: QudsColors.emerald.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_user_rounded,
                    size: 16, color: QudsColors.emeraldSoft),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t(
                      'معزول داخل مجلد المشروع • حماية ضد الاختراق والروابط الرمزية • قفل SHA-256 ضد التعارض',
                      'Root-jailed • Symlink & secret guard active • SHA-256 optimistic lock',
                    ),
                    style: const TextStyle(
                        fontSize: 11.5, color: QudsColors.emeraldSoft),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 42),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            QudsSurface(
              borderColor: QudsColors.coral.withValues(alpha: 0.45),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_error!,
                      style: const TextStyle(
                          color: QudsColors.coral, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _loadDir(_currentPath),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(t('إعادة المحاولة', 'Retry')),
                  ),
                ],
              ),
            )
          else if (filtered.isEmpty)
            QudsSurface(
              child: Column(
                children: [
                  const Icon(Icons.folder_open_rounded,
                      size: 34, color: QudsColors.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    t('المجلد فارغ', 'Directory is empty'),
                    style: const TextStyle(color: QudsColors.textSecondary),
                  ),
                ],
              ),
            )
          else
            QudsListGroup(
              children: [
                for (final entry in filtered) _fileRow(entry),
              ],
            ),
        ],
      ),
    );
  }

  Widget _crumbChip(String label, VoidCallback onTap, {required bool active}) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? QudsColors.surfaceHover : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          textDirection: TextDirection.ltr,
          style: qudsMonoStyle(
            size: 12,
            color: active ? QudsColors.emeraldSoft : QudsColors.textSecondary,
            weight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _fileRow(QudsRemoteFileEntry entry) {
    final subtitle = entry.isDir
        ? '${entry.permissions} • ${_formatIso(entry.modifiedIso)}'
        : '${_formatSize(entry.sizeBytes)} • ${entry.permissions} • ${_formatIso(entry.modifiedIso)}';

    return InkWell(
      onTap: () => _openEntry(entry),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _colorFor(entry).withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Icon(_iconFor(entry), size: 18, color: _colorFor(entry)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          entry.name,
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: qudsMonoStyle(
                            size: 13,
                            color: QudsColors.textPrimary,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (entry.isProtected) ...[
                        const SizedBox(width: 6),
                        QudsStatusPill(
                          label: t('محمي', 'LOCKED'),
                          color: QudsColors.amber,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        qudsMonoStyle(size: 10.5, color: QudsColors.textMuted),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              color: QudsColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: QudsColors.border),
              ),
              icon: const Icon(Icons.more_vert_rounded,
                  size: 18, color: QudsColors.textSecondary),
              onSelected: (act) {
                if (act == 'props') _showPropertiesSheet(entry);
                if (act == 'edit') _openEntry(entry);
                if (act == 'rename') _openRenameDialog(entry);
                if (act == 'delete') _confirmDelete(entry);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'props',
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 18),
                      const SizedBox(width: 10),
                      Text(t('خصائص الملف', 'Properties')),
                    ],
                  ),
                ),
                if (!entry.isDir && entry.isEditable)
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        const Icon(Icons.edit_note_rounded,
                            size: 18, color: QudsColors.emerald),
                        const SizedBox(width: 10),
                        Text(t('تعديل ورفع', 'Edit & Upload')),
                      ],
                    ),
                  ),
                if (_canWrite && !entry.isProtected)
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        const Icon(Icons.drive_file_rename_outline_rounded,
                            size: 18, color: QudsColors.sky),
                        const SizedBox(width: 10),
                        Text(t('إعادة تسمية / نقل', 'Rename / Move')),
                      ],
                    ),
                  ),
                if (_canWrite && !entry.isProtected)
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(Icons.delete_outline_rounded,
                            size: 18, color: QudsColors.coral),
                        const SizedBox(width: 10),
                        Text(
                          t('حذف', 'Delete'),
                          style: const TextStyle(color: QudsColors.coral),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _propRow(
    String label,
    String value, {
    bool mono = false,
    VoidCallback? onCopy,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12.5, color: QudsColors.textSecondary)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: mono ? TextDirection.ltr : null,
              style: mono
                  ? qudsMonoStyle(size: 11.5, color: QudsColors.textPrimary)
                  : const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          if (onCopy != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onCopy,
              child: const Icon(Icons.copy_rounded,
                  size: 15, color: QudsColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  IconData _iconFor(QudsRemoteFileEntry e) {
    if (e.isProtected) return Icons.lock_rounded;
    if (e.isDir) return Icons.folder_rounded;
    switch (e.extension) {
      case 'quds':
        return Icons.code_rounded;
      case 'qhtml':
      case 'html':
      case 'htm':
        return Icons.web_rounded;
      case 'yaml':
      case 'yml':
      case 'json':
        return Icons.settings_ethernet_rounded;
      case 'css':
      case 'scss':
        return Icons.palette_outlined;
      case 'js':
      case 'ts':
        return Icons.javascript_rounded;
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'webp':
      case 'svg':
      case 'ico':
        return Icons.image_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  Color _colorFor(QudsRemoteFileEntry e) {
    if (e.isProtected) return QudsColors.amber;
    if (e.isDir) return QudsColors.amber;
    switch (e.extension) {
      case 'quds':
        return QudsColors.emerald;
      case 'qhtml':
      case 'html':
        return QudsColors.sky;
      case 'yaml':
      case 'yml':
      case 'json':
        return const Color(0xFFA78BFA);
      case 'css':
        return const Color(0xFF38BDF8);
      default:
        return QudsColors.textSecondary;
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _formatIso(String iso) {
    if (iso.length >= 16) {
      return iso.substring(0, 16).replaceAll('T', ' ');
    }
    return iso;
  }
}

/// Full-screen remote code/text editor with SHA-256 optimistic concurrency lock
/// and atomic re-upload to the remote Quds Web server.
class RemoteFileEditorPage extends StatefulWidget {
  const RemoteFileEditorPage({
    super.key,
    required this.node,
    required this.server,
    required this.apiClient,
    required this.filePath,
    required this.isArabic,
    required this.onBumpCache,
  });

  final QudsControlNode node;
  final QudsManagedServer server;
  final QudsPanelApiClient apiClient;
  final String filePath;
  final bool isArabic;
  final Future<void> Function() onBumpCache;

  @override
  State<RemoteFileEditorPage> createState() => _RemoteFileEditorPageState();
}

class _RemoteFileEditorPageState extends State<RemoteFileEditorPage> {
  late final SmartCodeTextController _ctrl;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  bool _savedOnce = false;
  String? _error;
  String _sha256 = '';
  String _originalText = '';

  String t(String ar, String en) => widget.isArabic ? ar : en;
  bool get _canWrite => widget.node.canAtLeast(QudsPanelRole.operator);

  @override
  void initState() {
    super.initState();
    _ctrl = SmartCodeTextController(
      language: WebEditorLanguage.detectFromPath(widget.filePath),
    );
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.apiClient.readFile(
        widget.node,
        widget.server.targetId,
        widget.filePath,
      );
      if (!mounted) return;
      _originalText = data.content;
      _ctrl.text = data.content;
      setState(() {
        _sha256 = data.sha256;
        _dirty = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save({bool forceOverwrite = false}) async {
    if (_saving || !_canWrite) return;
    setState(() => _saving = true);
    try {
      final res = await widget.apiClient.writeFile(
        widget.node,
        widget.server.targetId,
        path: widget.filePath,
        content: _ctrl.text,
        expectedSha256: forceOverwrite ? null : _sha256,
      );
      if (!mounted) return;
      _originalText = _ctrl.text;
      setState(() {
        _sha256 = '${res['sha256'] ?? _sha256}';
        _dirty = false;
        _savedOnce = true;
        _saving = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF047857),
            content: Text(t('تم الحفظ والرفع للسيرفر بأمان',
                'Saved & uploaded atomically')),
            action: widget.server.running
                ? SnackBarAction(
                    label: t('تحديث الكاش', 'Bump Cache'),
                    textColor: Colors.white,
                    onPressed: widget.onBumpCache,
                  )
                : null,
          ),
        );
    } on QudsPanelApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (e.statusCode == 409) {
        await _handleConflict();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFBE123C),
            content: Text(e.message),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFBE123C),
          content: Text(e.toString()),
        ),
      );
    }
  }

  Future<void> _handleConflict() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: QudsColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: QudsColors.border),
        ),
        title: Text(
          t('تعارض في النسخة (SHA-256)', 'Version Conflict (SHA-256)'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          t(
            'تم تعديل هذا الملف على السيرفر بعد فتحه. اختر إعادة تحميل أحدث نسخة أو استبدالها بتعديلاتك الحالية.',
            'This file changed on the server since you opened it. Reload the latest version or force overwrite with your edits.',
          ),
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('reload'),
            child: Text(t('إعادة تحميل الأحدث', 'Reload Latest')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: QudsColors.amber,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.of(ctx).pop('force'),
            child: Text(t('استبدال بالقوة', 'Force Overwrite')),
          ),
        ],
      ),
    );
    if (choice == 'reload') {
      await _load();
    } else if (choice == 'force') {
      await _save(forceOverwrite: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = _ctrl.text.isEmpty ? 0 : '\n'.allMatches(_ctrl.text).length + 1;
    final bytes = utf8.encode(_ctrl.text).length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_savedOnce);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          shape: const Border(bottom: BorderSide(color: QudsColors.divider)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(_savedOnce),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.filePath.split('/').last,
                textDirection: TextDirection.ltr,
                style: qudsMonoStyle(
                    size: 14.5,
                    color: QudsColors.textPrimary,
                    weight: FontWeight.w700),
              ),
              Text(
                '/${widget.filePath}',
                textDirection: TextDirection.ltr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    qudsMonoStyle(size: 11, color: QudsColors.textSecondary),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t('إعادة تحميل', 'Reload'),
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
            if (_canWrite)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: FilledButton.icon(
                  onPressed: (_loading || _saving || !_dirty)
                      ? null
                      : () => _save(),
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Color(0xFF04130D)),
                        )
                      : const Icon(Icons.cloud_upload_rounded, size: 17),
                  label: Text(t('حفظ ورفع', 'Save')),
                ),
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(_error!,
                          style: const TextStyle(color: QudsColors.coral)),
                    ),
                  )
                : QudsWebSmartEditor(
                    controller: _ctrl,
                    filePath: widget.filePath,
                    isArabic: widget.isArabic,
                    readOnly: !_canWrite,
                    isDirty: _dirty,
                    statusTrail:
                        '$lines ln • $bytes B • ${_sha256.length >= 8 ? _sha256.substring(0, 8) : ''}',
                    onChanged: (v) {
                      final nowDirty = v != _originalText;
                      if (nowDirty != _dirty) {
                        setState(() => _dirty = nowDirty);
                      } else {
                        setState(() {});
                      }
                    },
                    onOpenPackages: () => showProjectPackageManagerSheet(
                      context: context,
                      delegate: RemoteProjectPackageDelegate(
                        node: widget.node,
                        server: widget.server,
                        apiClient: widget.apiClient,
                      ),
                      isArabic: widget.isArabic,
                      projectTitle: widget.server.rootDir,
                    ),
                  ),
      ),
    );
  }
}
