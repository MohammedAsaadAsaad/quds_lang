/// Dedicated Master-Detail workspace for a single Quds Web Server.
///
/// Organizes controls, live SSE logs, write-only `.env` hot-swap settings, and
/// production deployment templates (`systemd`, `Caddy`, `Nginx`) cleanly into
/// 4 focused sub-views with zero screen clutter.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import '../services/browser_launcher.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';
import 'project_files_tab.dart';

class ServerDetailPage extends StatefulWidget {
  const ServerDetailPage({
    super.key,
    required this.node,
    required this.initialServer,
    required this.apiClient,
    required this.isArabic,
    required this.onChanged,
  });

  final QudsControlNode node;
  final QudsManagedServer initialServer;
  final QudsPanelApiClient apiClient;
  final bool isArabic;
  final Future<void> Function() onChanged;

  @override
  State<ServerDetailPage> createState() => _ServerDetailPageState();
}

class _ServerDetailPageState extends State<ServerDetailPage> {
  late QudsManagedServer _server;
  int _segment = 0; // 0: Controls, 1: Files, 2: Logs, 3: .env, 4: Deploy
  bool _busyAction = false;

  // Live SSE Logs
  StreamSubscription<String>? _logSub;
  final List<String> _logLines = [];
  String _logFilter = '';
  bool _logsPaused = false;

  // Live .env
  List<QudsEnvEntry> _envEntries = [];
  bool _envLoading = false;
  bool _envLoaded = false;

  // Deploy Templates
  Map<String, String>? _templates;
  int _tplSegment = 0; // 0: systemd, 1: caddy, 2: nginx

  // Project Startup Hook
  QudsStartupInfo? _startup;
  bool _startupBusy = false;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  String get _siteName =>
      _server.rootDir
          .split(RegExp(r'[/\\]'))
          .where((p) => p.isNotEmpty)
          .lastOrNull ??
      'site';

  @override
  void initState() {
    super.initState();
    _server = widget.initialServer;
    _loadStartup();
  }

  @override
  void dispose() {
    _logSub?.cancel();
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

  Future<void> _refreshServer() async {
    try {
      final res = await widget.apiClient.fetchServers(widget.node);
      final match =
          res.servers.where((s) => s.port == _server.port).firstOrNull;
      if (mounted && match != null) {
        setState(() => _server = match);
      }
      await widget.onChanged();
    } catch (_) {}
  }

  void _onSegmentChanged(int idx) {
    setState(() => _segment = idx);
    if (idx == 2 && _logSub == null && _server.running) {
      _connectLogs();
    } else if (idx == 3 && !_envLoaded) {
      _loadEnv();
    } else if (idx == 4 && _templates == null) {
      _loadTemplates();
    }
  }

  void _connectLogs() {
    _logSub?.cancel();
    setState(() => _logLines.clear());
    _logSub = widget.apiClient.streamLogs(widget.node, _server.targetId).listen(
      (line) {
        if (!mounted || _logsPaused) return;
        setState(() {
          _logLines.add(line);
          if (_logLines.length > 500) _logLines.removeAt(0);
        });
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => _logLines.add('[SSE] $e'));
      },
    );
  }

  Future<void> _loadEnv() async {
    if (!widget.node.canAtLeast(QudsPanelRole.admin)) return;
    setState(() => _envLoading = true);
    try {
      final list =
          await widget.apiClient.fetchEnv(widget.node, _server.targetId);
      if (!mounted) return;
      setState(() {
        _envEntries = list;
        _envLoaded = true;
        _envLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _envLoading = false);
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _loadTemplates() async {
    try {
      final map = await widget.apiClient
          .fetchDeployTemplates(widget.node, _server.targetId);
      if (!mounted) return;
      setState(() => _templates = map);
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _loadStartup() async {
    try {
      final info = await widget.apiClient
          .fetchStartupStatus(widget.node, _server.targetId);
      if (!mounted) return;
      setState(() => _startup = info);
    } catch (_) {}
  }

  Future<void> _triggerStartup() async {
    if (_startupBusy) return;
    setState(() => _startupBusy = true);
    try {
      final info = await widget.apiClient
          .runStartup(widget.node, _server.targetId, force: true);
      if (!mounted) return;
      setState(() {
        _startup = info;
        _startupBusy = false;
      });
      _snack(
        info.lastOk == false
            ? t('فشل تشغيل Startup: ${info.lastError ?? ''}',
                'Startup failed: ${info.lastError ?? ''}')
            : t('تم تنفيذ أمر Startup بنجاح', 'Startup executed successfully'),
        isError: info.lastOk == false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _startupBusy = false);
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _openStartupConfigDialog() async {
    final cur = _startup ?? const QudsStartupInfo();
    var mode = cur.mode;
    final scriptCtrl =
        TextEditingController(text: cur.script ?? 'startup.quds');
    final cmdsCtrl = TextEditingController(text: cur.commands.join('\n'));
    var resetState = false;
    var busy = false;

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
            t('إعداد أمر Startup للمشروع', 'Configure Project Startup'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: mode,
                    decoration: InputDecoration(
                      labelText: t('وضع التنفيذ', 'Execution Mode'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'once',
                        child: Text(t('عند أول تشغيل فقط (once)',
                            'First boot only (once)')),
                      ),
                      DropdownMenuItem(
                        value: 'every_boot',
                        child: Text(t('مع كل تشغيل للسيرفر (every_boot)',
                            'Every server start (every_boot)')),
                      ),
                      DropdownMenuItem(
                        value: 'manual',
                        child: Text(t('يدوياً عند الطلب فقط (manual)',
                            'Manual trigger only (manual)')),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => mode = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: scriptCtrl,
                    style: qudsMonoStyle(size: 12.5),
                    decoration: InputDecoration(
                      labelText: t('ملف سكربت قدس (اختياري)',
                          'Quds Startup Script (optional)'),
                      hintText: 'startup.quds',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cmdsCtrl,
                    maxLines: 3,
                    style: qudsMonoStyle(size: 12),
                    decoration: InputDecoration(
                      labelText: t('أوامر Startup (سطر لكل أمر)',
                          'Startup Commands (one per line)'),
                      hintText: 'craft migrate\ncraft seed_demo',
                      alignLabelWithHint: true,
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: resetState,
                    onChanged: (v) => setLocal(() => resetState = v),
                    title: Text(
                      t('إعادة ضبط حالة «التشغيل الأول»',
                          'Reset first-run completion marker'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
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
                      setLocal(() => busy = true);
                      try {
                        final cmds = cmdsCtrl.text
                            .split('\n')
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty)
                            .toList();
                        final updated =
                            await widget.apiClient.updateStartupConfig(
                          widget.node,
                          _server.targetId,
                          mode: mode,
                          script: scriptCtrl.text.trim(),
                          commands: cmds,
                          resetState: resetState,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        setState(() => _startup = updated);
                        _snack(t('تم حفظ إعدادات Startup في quds_web.yaml',
                            'Startup config saved'));
                      } catch (e) {
                        setLocal(() => busy = false);
                        _snack(e.toString(), isError: true);
                      }
                    },
              child: Text(t('حفظ الإعدادات', 'Save Config')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runAction(Future<void> Function() action, String okMsg) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      await action();
      await _refreshServer();
      _snack(okMsg);
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _openEditEnvSheet({QudsEnvEntry? existing}) async {
    final keyCtrl = TextEditingController(text: existing?.key ?? '');
    final valCtrl = TextEditingController(
      text: (existing != null && !existing.secret) ? existing.value : '',
    );
    final isNew = existing == null;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: QudsColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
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
              isNew
                  ? t('إضافة متغير بيئة (.env)', 'Add .env Variable')
                  : t('تعديل ${existing.key}', 'Edit ${existing.key}'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (existing?.secret == true) ...[
              const SizedBox(height: 4),
              Text(
                t('هذا السر محمي بنمط الكتابة فقط. أدخل قيمة جديدة لاستبداله.',
                    'Write-only secret. Enter a new value to replace it.'),
                style: const TextStyle(
                    fontSize: 12, color: QudsColors.textSecondary),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: keyCtrl,
              readOnly: !isNew,
              style: qudsMonoStyle(size: 13),
              decoration: InputDecoration(
                labelText: t('اسم المفتاح', 'Key Name'),
                hintText: 'QUDS_WEB_MAX_MEMORY_MB',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valCtrl,
              obscureText: existing?.secret == true,
              style: qudsMonoStyle(size: 13),
              decoration: InputDecoration(
                labelText: t('القيمة الجديدة', 'Value'),
                hintText: existing?.secret == true ? '••••••••' : '',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (!isNew) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: QudsColors.coral,
                      side: BorderSide(
                          color: QudsColors.coral.withValues(alpha: 0.45)),
                    ),
                    onPressed: () async {
                      try {
                        await widget.apiClient.updateEnv(
                          widget.node,
                          _server.targetId,
                          const {},
                          removeKeys: [existing.key],
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _snack(t('تم حذف المفتاح', 'Key removed'));
                        await _loadEnv();
                      } catch (e) {
                        _snack(e.toString(), isError: true);
                      }
                    },
                    child: Text(t('حذف', 'Delete')),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final k = keyCtrl.text.trim();
                      if (k.isEmpty) return;
                      try {
                        await widget.apiClient.updateEnv(
                          widget.node,
                          _server.targetId,
                          {k: valCtrl.text},
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _snack(t('تم التحديث فورياً (Hot-Swap)',
                            'Hot-swapped .env live'));
                        await _loadEnv();
                      } catch (e) {
                        _snack(e.toString(), isError: true);
                      }
                    },
                    child: Text(t('حفظ وتطبيق فوري', 'Save Hot-Swap')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        shape: const Border(bottom: BorderSide(color: QudsColors.divider)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_siteName, style: const TextStyle(fontSize: 15.5)),
            Text(
              '${_server.host}:${_server.port}',
              textDirection: TextDirection.ltr,
              style: qudsMonoStyle(size: 11.5, color: QudsColors.textSecondary),
            ),
          ],
        ),
        actions: [
          if (_server.running)
            IconButton(
              key: const Key('btn_appbar_open_browser'),
              tooltip: t('فتح الموقع في المتصفح', 'Open Site in Browser'),
              icon: const Icon(
                Icons.open_in_browser_rounded,
                color: QudsColors.sky,
                size: 22,
              ),
              onPressed: () {
                final url = resolveBrowsableServerUrl(widget.node, _server);
                openOrCopyUrlInBrowser(
                  context,
                  url: url,
                  isArabic: widget.isArabic,
                );
              },
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 14),
            child: QudsStatusPill(
              label: _server.running ? 'LIVE' : 'STOPPED',
              color:
                  _server.running ? QudsColors.emerald : QudsColors.textMuted,
              pulsing: _server.running,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: QudsSegmentedControl(
              labels: [
                t('التحكم', 'Controls'),
                t('الملفات', 'Files'),
                t('السجلات', 'Logs'),
                '.env',
                t('النشر', 'Deploy'),
              ],
              selectedIndex: _segment,
              onChanged: _onSegmentChanged,
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _segment,
              children: [
                _buildControlsView(),
                ProjectFilesTab(
                  node: widget.node,
                  server: _server,
                  apiClient: widget.apiClient,
                  isArabic: widget.isArabic,
                  onJumpToEnvTab: () => _onSegmentChanged(3),
                  onBumpCache: () async {
                    final v =
                        'v${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
                    await _runAction(
                      () async => widget.apiClient
                          .bumpCache(widget.node, _server.targetId, v),
                      t('تم تحديث الكاش -> $v', 'Cache bumped -> $v'),
                    );
                  },
                ),
                _buildLogsView(),
                _buildEnvView(),
                _buildDeployView(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Sub-view 1: Controls & Live Resource Gauges
  // -------------------------------------------------------------------------

  Widget _buildControlsView() {
    final canOperate = widget.node.canAtLeast(QudsPanelRole.operator);
    final siteUrl = resolveBrowsableServerUrl(widget.node, _server);
    final ramRatio = _server.maxMemoryMb > 0
        ? (_server.rssMb / _server.maxMemoryMb).clamp(0.0, 1.0)
        : 0.0;
    final ramColor = ramRatio > 0.85
        ? QudsColors.coral
        : ramRatio > 0.65
            ? QudsColors.amber
            : QudsColors.emerald;

    return RefreshIndicator(
      onRefresh: _refreshServer,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Resource Summary Surface
          QudsSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _statCol(
                        t('الطلبات', 'Requests'), '${_server.totalRequests}'),
                    _statCol(t('الكاش', 'Cache Hit'),
                        '${_server.cacheHitPct.toStringAsFixed(0)}%'),
                    _statCol(t('الاتصالات', 'Active'),
                        '${_server.activeConnections}'),
                    _statCol('429/503', '${_server.totalProtectionAlerts}'),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      t('استهلاك الذاكرة (RSS)', 'Memory Usage (RSS)'),
                      style: const TextStyle(
                          fontSize: 12, color: QudsColors.textSecondary),
                    ),
                    Text(
                      '${_server.rssMb.toStringAsFixed(1)} / ${_server.maxMemoryMb == 0 ? "∞" : _server.maxMemoryMb} MB',
                      textDirection: TextDirection.ltr,
                      style: qudsMonoStyle(
                          size: 12, color: ramColor, weight: FontWeight.w600),
                    ),
                  ],
                ),
                if (_server.maxMemoryMb > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _server.running ? ramRatio : 0,
                      minHeight: 6,
                      backgroundColor: QudsColors.bg,
                      valueColor: AlwaysStoppedAnimation(ramColor),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Live Website URL & Open in Browser Card
          QudsSurface(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _server.running
                      ? () => openOrCopyUrlInBrowser(
                            context,
                            url: siteUrl,
                            isArabic: widget.isArabic,
                          )
                      : null,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.language_rounded,
                          size: 18,
                          color: _server.running
                              ? QudsColors.sky
                              : QudsColors.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          siteUrl,
                          key: const Key('server_browsable_url_text'),
                          textDirection: TextDirection.ltr,
                          style: qudsMonoStyle(
                            size: 13.5,
                            color: _server.running
                                ? QudsColors.sky
                                : QudsColors.textMuted,
                            weight: FontWeight.w700,
                          ).copyWith(
                            decoration: _server.running
                                ? TextDecoration.underline
                                : null,
                            decorationColor: QudsColors.sky,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('btn_open_server_browser'),
                      style: FilledButton.styleFrom(
                        backgroundColor: QudsColors.sky,
                        foregroundColor: const Color(0xFF04101D),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                      ),
                      onPressed: _server.running
                          ? () => openOrCopyUrlInBrowser(
                                context,
                                url: siteUrl,
                                isArabic: widget.isArabic,
                              )
                          : null,
                      icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                      label: Text(
                        t('فتح الموقع في المتصفح', 'Open in Browser'),
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_copy_server_url'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        side: const BorderSide(color: QudsColors.border),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: siteUrl));
                        _snack(
                            t('تم نسخ الرابط: $siteUrl', 'Copied: $siteUrl'));
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: Text(
                        t('نسخ الرابط', 'Copy URL'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Responsive Quick Actions Grid
          if (canOperate) ...[
            QudsSectionHeader(title: t('إجراءات التشغيل', 'Server Controls')),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount:
                    MediaQuery.of(context).size.width >= 720 ? 4 : 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 54,
              ),
              children: [
                _controlButton(
                  icon: _server.running
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline_rounded,
                  label: _server.running
                      ? t('إيقاف لطيف', 'Graceful Stop')
                      : t('تشغيل السيرفر', 'Start Server'),
                  color:
                      _server.running ? QudsColors.coral : QudsColors.emerald,
                  onTap: () => _server.running
                      ? _runAction(
                          () => widget.apiClient
                              .stopServer(widget.node, _server.targetId),
                          t('تم إيقاف السيرفر', 'Server stopped'),
                        )
                      : _runAction(
                          () => widget.apiClient.startServer(
                            widget.node,
                            rootDir: _server.rootDir,
                            port: _server.port,
                            host: _server.host,
                            mode: _server.mode,
                            workers: _server.workers,
                            production: _server.production,
                          ),
                          t('تم تشغيل السيرفر', 'Server started'),
                        ),
                ),
                _controlButton(
                  icon: Icons.restart_alt_rounded,
                  label: t('إعادة تشغيل', 'Restart'),
                  color: QudsColors.textPrimary,
                  enabled: _server.running,
                  onTap: () => _runAction(
                    () => widget.apiClient
                        .restartServer(widget.node, _server.targetId),
                    t('تمت إعادة التشغيل', 'Server restarted'),
                  ),
                ),
                _controlButton(
                  icon: Icons.cached_rounded,
                  label: t('تحديث الكاش', 'Bump Cache'),
                  color: QudsColors.sky,
                  enabled: _server.running,
                  onTap: () {
                    final v =
                        'v${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
                    _runAction(
                      () async => widget.apiClient
                          .bumpCache(widget.node, _server.targetId, v),
                      t('تم تحديث الكاش -> $v', 'Cache bumped -> $v'),
                    );
                  },
                ),
                _controlButton(
                  icon: Icons.refresh_rounded,
                  label: t('تحديث القياسات', 'Refresh'),
                  color: QudsColors.textSecondary,
                  onTap: _refreshServer,
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],

          // Grouped Specification Rows
          QudsSectionHeader(title: t('تفاصيل العملية', 'Process Details')),
          QudsListGroup(
            children: [
              _kvRow(
                  t('العنوان', 'Endpoint'), '${_server.host}:${_server.port}',
                  mono: true),
              _kvRow(
                  t('الوضع', 'Mode'),
                  _server.mode == 'apiOnly'
                      ? 'REST API Only'
                      : 'Full Web + API'),
              _kvRow(t('إصدار الكاش', 'Cache Version'), _server.cacheVersion,
                  mono: true),
              _kvRow('PID / Workers', '${_server.pid}  •  ${_server.workers}w',
                  mono: true),
              _kvRow(t('المسار', 'Root Dir'), _server.rootDir, mono: true),
            ],
          ),
          const SizedBox(height: 18),

          // Startup Hook (First-Run + On-Demand Trigger)
          QudsSectionHeader(
            title: t('أمر البدء التلقائي (Startup)', 'Project Startup Hook'),
          ),
          _buildStartupCard(canOperate: canOperate),
        ],
      ),
    );
  }

  Widget _buildStartupCard({required bool canOperate}) {
    final s = _startup;
    final canAdmin = widget.node.canAtLeast(QudsPanelRole.admin);
    final statusColor = s == null
        ? QudsColors.textMuted
        : !s.configured
            ? QudsColors.textMuted
            : s.lastOk == false
                ? QudsColors.coral
                : s.hasRun
                    ? QudsColors.emerald
                    : QudsColors.amber;
    final statusLabel = s == null
        ? '...'
        : !s.configured
            ? t('غير مُعدّ', 'NOT CONFIGURED')
            : s.lastOk == false
                ? t('فشل آخر تشغيل', 'LAST RUN FAILED')
                : s.hasRun
                    ? t('تم التشغيل (${s.runCount}×)', 'RAN (${s.runCount}x)')
                    : t('جاهز لأول تشغيل', 'PENDING FIRST BOOT');

    return QudsSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt_rounded, color: QudsColors.amber, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s?.script?.isNotEmpty == true
                      ? '${s!.script}  •  ${s.mode}'
                      : (s != null && s.commands.isNotEmpty
                          ? '${s.commands.first}  •  ${s.mode}'
                          : t('يعمل عند أول تشغيل أو يدوياً عند الطلب',
                              'Runs on first boot or manually on demand')),
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      qudsMonoStyle(size: 12, color: QudsColors.textSecondary),
                ),
              ),
              QudsStatusPill(label: statusLabel, color: statusColor),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canOperate)
                FilledButton.icon(
                  onPressed: _startupBusy ? null : _triggerStartup,
                  icon: _startupBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Color(0xFF04130D)),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 17),
                  label: Text(t('تفعيل Startup الآن', 'Run Startup Now')),
                ),
              if (canAdmin)
                OutlinedButton.icon(
                  onPressed: _openStartupConfigDialog,
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: Text(t('إعداد Startup', 'Configure')),
                ),
              IconButton(
                tooltip: t('تحديث', 'Refresh'),
                onPressed: _loadStartup,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
          if (s != null && s.lastOutput.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 130),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF05080F),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: QudsColors.border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  s.lastOutput.trim(),
                  textDirection: TextDirection.ltr,
                  style:
                      qudsMonoStyle(size: 11, color: QudsColors.textSecondary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statCol(String label, String value) => Expanded(
        child: Column(
          children: [
            Text(value,
                style: qudsMonoStyle(
                    size: 16,
                    color: QudsColors.textPrimary,
                    weight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    fontSize: 11, color: QudsColors.textSecondary)),
          ],
        ),
      );

  Widget _controlButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    final activeColor = enabled ? color : QudsColors.textMuted;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: enabled && !_busyAction ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: QudsColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: enabled ? color.withValues(alpha: 0.30) : QudsColors.divider,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: activeColor),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: activeColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kvRow(String label, String value, {bool mono = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 13, color: QudsColors.textSecondary)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: mono ? TextDirection.ltr : null,
                style: mono
                    ? qudsMonoStyle(size: 12, color: QudsColors.textPrimary)
                    : const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );

  // -------------------------------------------------------------------------
  // Sub-view 2: Dedicated Live SSE Logs Terminal
  // -------------------------------------------------------------------------

  Widget _buildLogsView() {
    final filtered = _logFilter.isEmpty
        ? _logLines
        : _logLines
            .where((l) => l.toLowerCase().contains(_logFilter.toLowerCase()))
            .toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    hintText: t('بحث في السجلات...', 'Filter logs...'),
                  ),
                  onChanged: (v) => setState(() => _logFilter = v.trim()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: _logsPaused
                    ? t('استئناف', 'Resume')
                    : t('إيقاف مؤقت', 'Pause'),
                onPressed: () => setState(() => _logsPaused = !_logsPaused),
                icon: Icon(
                  _logsPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  size: 19,
                ),
              ),
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: t('مسح', 'Clear'),
                onPressed: () => setState(() => _logLines.clear()),
                icon: const Icon(Icons.delete_sweep_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF05080F),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QudsColors.divider),
              ),
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _server.running
                            ? t('بانتظار السجلات الحية...',
                                'Waiting for logs...')
                            : t('السيرفر متوقف حالياً', 'Server is stopped'),
                        style: const TextStyle(
                            color: QudsColors.textMuted, fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final line = filtered[idx];
                        final color = RegExp(r'(5\d\d|fatal|error)',
                                    caseSensitive: false)
                                .hasMatch(line)
                            ? QudsColors.coral
                            : RegExp(r'(429|503|warn)', caseSensitive: false)
                                    .hasMatch(line)
                                ? QudsColors.amber
                                : RegExp(r'\b200\b').hasMatch(line)
                                    ? QudsColors.emeraldSoft
                                    : QudsColors.sky;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(
                            line,
                            textDirection: TextDirection.ltr,
                            style: qudsMonoStyle(size: 11.5, color: color),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Sub-view 3: Clean Grouped Live .env Editor (Tap-to-Edit Bottom Sheet)
  // -------------------------------------------------------------------------

  Widget _buildEnvView() {
    if (!widget.node.canAtLeast(QudsPanelRole.admin)) {
      return Center(
        child: Text(
          t('تعديل .env يتطلب صلاحية Admin', 'Admin role required for .env'),
          style: const TextStyle(color: QudsColors.textSecondary),
        ),
      );
    }
    if (_envLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final secrets = _envEntries.where((e) => e.secret).toList();
    final settings = _envEntries.where((e) => !e.secret).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              t('اضغط على أي مفتاح لتعديله وتطبيقه فورياً',
                  'Tap any variable to edit & hot-swap live'),
              style: const TextStyle(
                  fontSize: 12, color: QudsColors.textSecondary),
            ),
            TextButton.icon(
              onPressed: () => _openEditEnvSheet(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(t('إضافة', 'Add')),
            ),
          ],
        ),
        if (secrets.isNotEmpty) ...[
          QudsSectionHeader(
              title: t('الأسرار المحمية (للكتابة فقط)', 'Write-Only Secrets')),
          QudsListGroup(
            children: [
              for (final e in secrets) _envRow(e),
            ],
          ),
          const SizedBox(height: 16),
        ],
        QudsSectionHeader(title: t('إعدادات التشغيل الحي', 'Runtime Settings')),
        if (settings.isEmpty)
          QudsSurface(
            child: Text(
              t('لا توجد متغيرات إضافية — اضغط «إضافة» لإدخال متغير.',
                  'No runtime variables yet.'),
              style:
                  const TextStyle(fontSize: 12.5, color: QudsColors.textMuted),
            ),
          )
        else
          QudsListGroup(
            children: [
              for (final e in settings) _envRow(e),
            ],
          ),
      ],
    );
  }

  Widget _envRow(QudsEnvEntry entry) => InkWell(
        onTap: () => _openEditEnvSheet(existing: entry),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Icon(
                entry.secret ? Icons.lock_rounded : Icons.tune_rounded,
                size: 17,
                color: entry.secret ? QudsColors.amber : QudsColors.emerald,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key,
                      textDirection: TextDirection.ltr,
                      style: qudsMonoStyle(size: 12.5, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.secret ? '••••••••' : entry.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: qudsMonoStyle(
                        size: 11.5,
                        color: entry.secret
                            ? QudsColors.amber
                            : QudsColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  size: 19, color: QudsColors.textMuted),
            ],
          ),
        ),
      );

  // -------------------------------------------------------------------------
  // Sub-view 4: Clean Production Deploy Templates
  // -------------------------------------------------------------------------

  Widget _buildDeployView() {
    if (_templates == null) {
      return const Center(child: CircularProgressIndicator());
    }
    const keys = ['systemd', 'caddy', 'nginx'];
    final activeKey = keys[_tplSegment];
    final code = _templates![activeKey] ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        QudsSegmentedControl(
          labels: const ['systemd', 'Caddy', 'Nginx'],
          selectedIndex: _tplSegment,
          onChanged: (i) => setState(() => _tplSegment = i),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF05080F),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: QudsColors.divider),
          ),
          child: SelectableText(
            code,
            textDirection: TextDirection.ltr,
            style: qudsMonoStyle(size: 11.5, color: QudsColors.emeraldSoft),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.copy_rounded, size: 17),
          label: Text(t('نسخ إعداد $activeKey', 'Copy $activeKey Config')),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: code));
            _snack(t('تم نسخ الإعداد', 'Config copied'));
          },
        ),
      ],
    );
  }
}
