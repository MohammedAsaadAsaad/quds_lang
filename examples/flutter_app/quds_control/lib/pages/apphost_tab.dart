/// IIS-equivalent AppHost, Application Pools, Multi-Site Host Bindings,
/// Zero-Downtime Recycle, and Headless OS Service / Windows IIS Exporter tab
/// for Quds Control.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';

class QudsAppHostTab extends StatefulWidget {
  const QudsAppHostTab({
    super.key,
    required this.node,
    required this.apiClient,
    required this.isArabic,
    required this.allowedRoots,
  });

  final QudsControlNode node;
  final QudsPanelApiClient apiClient;
  final bool isArabic;
  final List<String> allowedRoots;

  @override
  State<QudsAppHostTab> createState() => _QudsAppHostTabState();
}

class _QudsAppHostTabState extends State<QudsAppHostTab> {
  bool _loading = true;
  String? _error;
  Map<String, Object?> _gateway = const {};
  List<Map<String, Object?>> _sites = const [];
  List<Map<String, Object?>> _pools = const [];

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant QudsAppHostTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.id != widget.node.id) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final gw = await widget.apiClient.fetchHostGateway(widget.node);
      final sitesRes = await widget.apiClient.fetchHostSites(widget.node);
      final poolsRes = await widget.apiClient.fetchHostPools(widget.node);
      if (!mounted) return;
      setState(() {
        _gateway = (gw['gateway'] as Map?)?.cast<String, Object?>() ?? const {};
        _sites = [
          for (final item in (sitesRes['sites'] as List? ?? const []))
            if (item is Map) item.cast<String, Object?>(),
        ];
        _pools = [
          for (final item in (poolsRes['pools'] as List? ?? const []))
            if (item is Map) item.cast<String, Object?>(),
        ];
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

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: isError ? QudsColors.coral : QudsColors.emerald,
        ),
      );
  }

  Future<void> _reloadGateway() async {
    try {
      await widget.apiClient.reloadHostGateway(widget.node);
      _snack(t('تمت إعادة تحميل البوابة بنجاح', 'Gateway reloaded'));
      await _load();
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _runSiteAction(String name, String action) async {
    try {
      await widget.apiClient.hostSiteAction(widget.node, name, action);
      _snack(
        t('تم تنفيذ ($action) على الموقع $name', 'Executed $action on $name'),
      );
      await _load();
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _recyclePool(String poolName) async {
    try {
      await widget.apiClient.recycleHostPool(widget.node, poolName);
      _snack(
        t('تم تدوير التجمع $poolName بدون توقف',
            'Recycled pool $poolName with zero downtime'),
      );
      await _load();
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _showAddSiteDialog() async {
    final nameCtrl = TextEditingController();
    final rootCtrl = TextEditingController(
      text: widget.allowedRoots.isNotEmpty ? widget.allowedRoots.first : '',
    );
    final hostCtrl = TextEditingController(text: 'shop.local:8080');
    var selectedPool = _pools.isNotEmpty
        ? '${_pools.first['name'] ?? 'DefaultAppPool'}'
        : 'DefaultAppPool';
    var forceHttps = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: QudsColors.surface,
          title: Text(t('إضافة موقع IIS AppHost', 'Add AppHost Site')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: qudsMonoStyle(size: 13),
                  decoration: InputDecoration(
                    labelText: t('اسم الموقع (معرّف)', 'Site Name'),
                    hintText: 'shop',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rootCtrl,
                  style: qudsMonoStyle(size: 12.5),
                  decoration: InputDecoration(
                    labelText: t('المسار الفيزيائي', 'Physical Root Path'),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: hostCtrl,
                  style: qudsMonoStyle(size: 12.5),
                  decoration: InputDecoration(
                    labelText: t('ربط النطاق (Host Binding)', 'Host Binding'),
                    hintText: 'shop.example.com:80',
                  ),
                ),
                const SizedBox(height: 10),
                if (_pools.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedPool,
                    dropdownColor: QudsColors.surface,
                    decoration: InputDecoration(
                      labelText: t('تجمع التطبيقات (App Pool)', 'App Pool'),
                    ),
                    items: [
                      for (final p in _pools)
                        DropdownMenuItem(
                          value: '${p['name']}',
                          child: Text('${p['name']}'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => selectedPool = v);
                    },
                  ),
                SwitchListTile(
                  value: forceHttps,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t('إجبار التحويل إلى HTTPS (301)', 'Force HTTPS (301)'),
                    style: const TextStyle(fontSize: 13),
                  ),
                  onChanged: (v) => setLocal(() => forceHttps = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final root = rootCtrl.text.trim();
                if (name.isEmpty || root.isEmpty) return;
                try {
                  final binding = QudsSiteBinding.parse(
                    hostCtrl.text.trim().isEmpty
                        ? '$name.local:80'
                        : hostCtrl.text.trim(),
                  );
                  await widget.apiClient.upsertHostSite(widget.node, {
                    'name': name,
                    'rootDir': root,
                    'pool': selectedPool,
                    'forceHttps': forceHttps,
                    'bindings': [binding.toJson()],
                    'autoStart': true,
                    'enabled': true,
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  _snack(e.toString(), isError: true);
                }
              },
              child: Text(t('حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      _snack(t('تم تسجيل الموقع في apphost.json', 'Site registered'));
      await _load();
    }
  }

  Future<void> _showAddPoolDialog() async {
    final nameCtrl = TextEditingController();
    final workersCtrl = TextEditingController(text: '2');
    final memCtrl = TextEditingController(text: '512');
    final rapidCtrl = TextEditingController(text: '5');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: QudsColors.surface,
        title:
            Text(t('إنشاء Application Pool جديد', 'Create Application Pool')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                style: qudsMonoStyle(size: 13),
                decoration: InputDecoration(
                  labelText: t('اسم التجمع', 'Pool Name'),
                  hintText: 'ShopPool',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: workersCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t('عدد العمال (Workers)', 'Workers'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: memCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t('سقف الذاكرة للتدوير التلقائي (MB)',
                      'Max Memory Recycle (MB)'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rapidCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t('حد Rapid-Fail (أقصى انهيارات / 5د)',
                      'Rapid-Fail Max Crashes / 5m'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              try {
                await widget.apiClient.upsertHostPool(widget.node, {
                  'name': name,
                  'workers': int.tryParse(workersCtrl.text.trim()) ?? 1,
                  'maxMemoryMb': int.tryParse(memCtrl.text.trim()) ?? 0,
                  'rapidFailMaxCrashes':
                      int.tryParse(rapidCtrl.text.trim()) ?? 5,
                });
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                _snack(e.toString(), isError: true);
              }
            },
            child: Text(t('إنشاء', 'Create')),
          ),
        ],
      ),
    );
    if (saved == true) {
      _snack(t('تم إنشاء التجمع بنجاح', 'App pool saved'));
      await _load();
    }
  }

  Future<void> _showExportDialog(String target, String label) async {
    try {
      final res = await widget.apiClient
          .exportHostService(widget.node, target: target, httpPort: 80);
      final content = '${res['content'] ?? ''}';
      final filename = '${res['filename'] ?? target}';
      final hint = '${res['installHint'] ?? ''}';
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: QudsColors.surface,
          title: Text('$label — $filename'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hint.isNotEmpty) ...[
                    Text(
                      hint,
                      style: const TextStyle(
                        fontSize: 12,
                        color: QudsColors.emeraldSoft,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: QudsColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: QudsColors.border),
                    ),
                    child: SelectableText(
                      content,
                      textDirection: TextDirection.ltr,
                      style: qudsMonoStyle(size: 11.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: Text(t('نسخ', 'Copy')),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: content));
                _snack(t('تم نسخ الملف للحافظة', 'Copied to clipboard'));
              },
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('إغلاق', 'Close')),
            ),
          ],
        ),
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canOperate = widget.node.canAtLeast(QudsPanelRole.operator);
    final gwRunning = _gateway['running'] == true;
    final gwStats =
        (_gateway['stats'] as Map?)?.cast<String, Object?>() ?? const {};

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: QudsColors.coral.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: QudsColors.coral.withValues(alpha: 0.4)),
              ),
              child: Text(_error!,
                  style:
                      const TextStyle(color: QudsColors.coral, fontSize: 12.5)),
            ),

          // Edge Gateway Status Banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: QudsColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: QudsColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.hub_rounded,
                      color: gwRunning ? QudsColors.emerald : QudsColors.amber,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('بوابة قدس متعددة المواقع (Edge Gateway)',
                                'Quds Multi-Site Edge Gateway'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            gwRunning
                                ? 'HTTP :${_gateway['httpPort']} • PID ${_gateway['pid']} • ${gwStats['totalRequests'] ?? 0} reqs'
                                : t(
                                    'متوقفة — شغّلها عبر: quds web gateway start --http-port 8080',
                                    'Stopped — run: quds web gateway start --http-port 8080',
                                  ),
                            style: qudsMonoStyle(
                              size: 11.5,
                              color: QudsColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canOperate && gwRunning)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: Text(t('إعادة تحميل', 'Reload')),
                        onPressed: _reloadGateway,
                      ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: t('تحديث', 'Refresh'),
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Application Pools Section
          Row(
            children: [
              Text(
                t('تجمعات التطبيقات (Application Pools)', 'Application Pools'),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if (canOperate)
                TextButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t('تجمع جديد', 'New Pool')),
                  onPressed: _showAddPoolDialog,
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final pool in _pools)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: QudsColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QudsColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.layers_rounded,
                      color: QudsColors.sky, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${pool['name']}',
                          style: qudsMonoStyle(
                              size: 13.5, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Workers: ${pool['workers']} • MaxMem: ${pool['maxMemoryMb']}MB • RapidFail: ${pool['rapidFailMaxCrashes']}/${pool['rapidFailWindowSeconds']}s • Health: ${pool['healthCheckPath']}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: QudsColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canOperate)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.autorenew_rounded, size: 16),
                      label: Text(t('تدوير', 'Recycle')),
                      onPressed: () => _recyclePool('${pool['name']}'),
                    ),
                ],
              ),
            ),

          const SizedBox(height: 18),

          // IIS AppHost Sites Section
          Row(
            children: [
              Text(
                t('المواقع المسجلة (IIS AppHost Sites)',
                    'Registered AppHost Sites'),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if (canOperate)
                FilledButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t('موقع جديد', 'Add Site')),
                  onPressed: _showAddSiteDialog,
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_sites.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: QudsColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: QudsColors.border),
              ),
              child: Text(
                t(
                  'لا توجد مواقع مسجلة بعد. أضف موقعاً من هنا أو عبر الطرفية:\nquds web site add shop --root ./shop --host shop.local:8080',
                  'No AppHost sites yet. Add one here or headless via CLI:\nquds web site add shop --root ./shop --host shop.local:8080',
                ),
                style: const TextStyle(
                    fontSize: 12.5, color: QudsColors.textSecondary),
              ),
            )
          else
            for (final site in _sites) _buildSiteCard(site, canOperate),

          const SizedBox(height: 18),

          // OS Services & Windows IIS Exporter
          Text(
            t('تصدير خدمات النظام وتكامل Windows IIS',
                'OS Services & Windows IIS Exporter'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.terminal_rounded, size: 17),
                label: const Text('Linux systemd'),
                onPressed: () =>
                    _showExportDialog('systemd', 'Linux systemd Unit'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.window_rounded, size: 17),
                label: const Text('Windows Service'),
                onPressed: () =>
                    _showExportDialog('windows', 'Windows Service Script'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.laptop_mac_rounded, size: 17),
                label: const Text('macOS launchd'),
                onPressed: () =>
                    _showExportDialog('launchd', 'macOS launchd plist'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.cloud_done_rounded, size: 17),
                label: const Text('IIS web.config (HttpPlatform)'),
                onPressed: () =>
                    _showExportDialog('iis-http', 'IIS HttpPlatformHandler'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.alt_route_rounded, size: 17),
                label: const Text('IIS web.config (ARR Proxy)'),
                onPressed: () =>
                    _showExportDialog('iis-proxy', 'IIS ARR Reverse Proxy'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSiteCard(Map<String, Object?> site, bool canOperate) {
    final name = '${site['name'] ?? ''}';
    final live = (site['live'] as Map?)?.cast<String, Object?>();
    final state = '${live?['state'] ?? site['state'] ?? 'stopped'}';
    final bindings = (site['bindings'] as List? ?? const [])
        .whereType<Map>()
        .map((b) => '${b['protocol']}://${b['host']}:${b['port']}')
        .toList();
    final vdirsCount = (site['virtualDirs'] as List? ?? const []).length;
    final rulesCount = (site['rewriteRules'] as List? ?? const []).length;
    final stateColor = switch (state) {
      'running' => QudsColors.emerald,
      'failed' => QudsColors.coral,
      'recycling' || 'starting' => QudsColors.amber,
      _ => QudsColors.textMuted,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: QudsColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: QudsColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: stateColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(name,
                  style: qudsMonoStyle(size: 14, weight: FontWeight.w700)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: stateColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  state.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: stateColor,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Pool: ${site['pool']}',
                style: qudsMonoStyle(size: 11.5, color: QudsColors.sky),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${site['rootDir']}',
            textDirection: TextDirection.ltr,
            style: qudsMonoStyle(size: 11.5, color: QudsColors.textSecondary),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final b in bindings)
                Chip(
                  label: Text(b, style: qudsMonoStyle(size: 11)),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: QudsColors.bg,
                  side: const BorderSide(color: QudsColors.border),
                ),
              if (vdirsCount > 0)
                Chip(
                  label: Text('VDirs: $vdirsCount',
                      style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
              if (rulesCount > 0)
                Chip(
                  label: Text('Rewrites: $rulesCount',
                      style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          if (canOperate) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: Text(t('تشغيل', 'Start')),
                  onPressed: () => _runSiteAction(name, 'start'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.autorenew_rounded, size: 17),
                  label: Text(t('تدوير بلا توقف', 'Recycle')),
                  onPressed: () => _runSiteAction(name, 'recycle'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.stop_rounded, size: 17),
                  label: Text(t('إيقاف', 'Stop')),
                  onPressed: () => _runSiteAction(name, 'stop'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
