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
import '../services/local_embedded_node.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';

class ServerDetailPage extends StatefulWidget {
  const ServerDetailPage({
    super.key,
    required this.node,
    required this.initialServer,
    required this.apiClient,
    required this.isArabic,
    required this.onChanged,
    this.localNode,
    this.isLocal = false,
  });

  final QudsControlNode node;
  final QudsManagedServer initialServer;
  final QudsPanelApiClient apiClient;
  final bool isArabic;
  final Future<void> Function() onChanged;
  final LocalEmbeddedQudsNode? localNode;
  final bool isLocal;

  @override
  State<ServerDetailPage> createState() => _ServerDetailPageState();
}

class _ServerDetailPageState extends State<ServerDetailPage> {
  late QudsManagedServer _server;
  int _segment = 0; // 0: Controls, 1: Logs, 2: .env, 3: Deploy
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
    if (idx == 1 && _logSub == null && _server.running) {
      _connectLogs();
    } else if (idx == 2 && !_envLoaded) {
      _loadEnv();
    } else if (idx == 3 && _templates == null) {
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
          const SizedBox(height: 18),

          // 2x2 Uniform Quick Actions Grid
          if (canOperate) ...[
            QudsSectionHeader(title: t('إجراءات التشغيل', 'Server Controls')),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.35,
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
                if (widget.isLocal && widget.localNode != null)
                  _controlButton(
                    icon: Icons.bolt_rounded,
                    label: t('إرسال 10 طلبات', 'Send 10 Reqs'),
                    color: QudsColors.amber,
                    enabled: _server.running,
                    onTap: () => _runAction(() async {
                      final path = _server.mode == 'apiOnly' ? '/status' : '/';
                      final r = await widget.localNode!.sendRealHttpBurst(
                        _server.port,
                        path: path,
                        count: 10,
                      );
                      _snack(t(
                        'نجح ${r.succeeded}/10 (${r.avgMs.toStringAsFixed(1)} ms/طلب)',
                        '${r.succeeded}/10 OK (${r.avgMs.toStringAsFixed(1)} ms)',
                      ));
                    }, t('تم تحديث القياسات', 'Metrics updated')),
                  )
                else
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
