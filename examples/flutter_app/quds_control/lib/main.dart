/// Quds Control v3.0 — Clean Master-Detail Multi-Node Control Plane for
/// `quds web panel` (`qweb panel`) and Real On-Device Quds Web Servers.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import 'models/panel_node.dart';
import 'pages/server_detail_page.dart';
import 'services/local_embedded_node.dart';
import 'services/node_vault.dart';
import 'services/panel_api_client.dart';
import 'theme/quds_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: QudsColors.chrome,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(QudsControlApp());
}

class QudsControlApp extends StatefulWidget {
  QudsControlApp({
    super.key,
    QudsNodeVault? vault,
    QudsPanelApiClient? apiClient,
    LocalEmbeddedQudsNode? localNode,
  })  : vault = vault ?? QudsNodeVault(),
        apiClient = apiClient ?? QudsPanelApiClient(),
        localNode = localNode ?? LocalEmbeddedQudsNode();

  final QudsNodeVault vault;
  final QudsPanelApiClient apiClient;
  final LocalEmbeddedQudsNode localNode;

  @override
  State<QudsControlApp> createState() => _QudsControlAppState();
}

class _QudsControlAppState extends State<QudsControlApp> {
  bool _isArabic = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quds Control',
      debugShowCheckedModeBanner: false,
      theme: buildQudsControlTheme(),
      builder: (context, child) => Directionality(
        textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: QudsControlHome(
        vault: widget.vault,
        apiClient: widget.apiClient,
        localNode: widget.localNode,
        isArabic: _isArabic,
        onToggleLang: () => setState(() => _isArabic = !_isArabic),
      ),
    );
  }
}

class QudsControlHome extends StatefulWidget {
  const QudsControlHome({
    super.key,
    required this.vault,
    required this.apiClient,
    required this.localNode,
    required this.isArabic,
    required this.onToggleLang,
  });

  final QudsNodeVault vault;
  final QudsPanelApiClient apiClient;
  final LocalEmbeddedQudsNode localNode;
  final bool isArabic;
  final VoidCallback onToggleLang;

  @override
  State<QudsControlHome> createState() => _QudsControlHomeState();
}

class _QudsControlHomeState extends State<QudsControlHome> {
  List<QudsControlNode> _nodes = [];
  QudsControlNode? _selectedNode;
  final Map<String, bool> _nodeHealth = {};

  int _tabIndex = 0; // 0: Home, 1: Servers, 2: Security
  int _chartMetric = 0; // 0: RAM MB, 1: Req/s
  bool _loading = true;
  bool _startingLocalNode = false;
  bool _sendingTraffic = false;
  bool _sseConnected = false;
  String? _errorBanner;
  String? _localNodeId;

  QudsNodeOverview _overview = const QudsNodeOverview();
  List<QudsManagedServer> _servers = const [];
  List<String> _allowedRoots = const [];

  List<Map<String, Object?>> _devices = const [];
  List<Map<String, Object?>> _auditEntries = const [];

  StreamSubscription<QudsLiveTelemetryEvent>? _telemetrySub;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  bool get _isSelectedLocal =>
      widget.localNode.isRunning && _selectedNode?.id == _localNodeId;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _telemetrySub?.cancel();
    unawaited(widget.localNode.stop());
    super.dispose();
  }

  Future<void> _boot() async {
    final loaded = await widget.vault.loadNodes();
    if (!mounted) return;
    setState(() {
      _nodes = loaded;
      _selectedNode = loaded.isNotEmpty ? loaded.first : null;
      _loading = false;
    });
    _probeAllNodes();
    if (_selectedNode != null) {
      await _selectNode(_selectedNode!);
    }
  }

  Future<void> _probeAllNodes() async {
    for (final node in _nodes) {
      final ok = await widget.apiClient.checkHealth(node);
      if (!mounted) return;
      setState(() => _nodeHealth[node.id] = ok);
    }
  }

  Future<void> _startRealLocalNode() async {
    if (_startingLocalNode) return;
    setState(() {
      _startingLocalNode = true;
      _errorBanner = null;
    });
    try {
      final paired = await widget.localNode.startAndPair(widget.apiClient);
      if (!mounted) return;
      final filtered = _nodes.where((n) => n.id != _localNodeId).toList();
      setState(() {
        _localNodeId = paired.id;
        _nodes = [paired, ...filtered];
        _startingLocalNode = false;
      });
      await _selectNode(paired);
      _snack(t(
        'تم تشغيل السيرفر المحلي الحقيقي (${paired.baseUrl})',
        'Real on-device node live at ${paired.baseUrl}',
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _startingLocalNode = false;
        _errorBanner = e.toString();
      });
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _sendRealTrafficBurst() async {
    if (_sendingTraffic || !widget.localNode.isRunning) return;
    final live = _servers.where((s) => s.running).toList();
    if (live.isEmpty) {
      _snack(t('لا يوجد سيرفر نشط حالياً', 'No running server'), isError: true);
      return;
    }
    setState(() => _sendingTraffic = true);
    try {
      var totalOk = 0;
      var totalAvg = 0.0;
      for (final s in live) {
        final path = s.mode == 'apiOnly' ? '/status' : '/';
        final r = await widget.localNode
            .sendRealHttpBurst(s.port, path: path, count: 10);
        totalOk += r.succeeded;
        totalAvg += r.avgMs;
      }
      final avgMs = totalAvg / live.length;
      await _refreshNodeData();
      _snack(t(
        'أُرسل $totalOk طلب HTTP حقيقي (${avgMs.toStringAsFixed(1)} ms/طلب)',
        'Sent $totalOk real HTTP requests (${avgMs.toStringAsFixed(1)} ms/req)',
      ));
    } finally {
      if (mounted) setState(() => _sendingTraffic = false);
    }
  }

  Future<void> _selectNode(QudsControlNode node) async {
    await _telemetrySub?.cancel();
    if (!mounted) return;
    setState(() {
      _selectedNode = node;
      _errorBanner = null;
      _sseConnected = false;
      _overview = const QudsNodeOverview();
      _servers = const [];
      _allowedRoots = const [];
      _devices = const [];
      _auditEntries = const [];
    });
    await _refreshNodeData();
    _connectTelemetrySse(node);
  }

  Future<void> _refreshNodeData() async {
    final node = _selectedNode;
    if (node == null) return;
    try {
      final ov = await widget.apiClient.fetchOverview(node);
      final sv = await widget.apiClient.fetchServers(node);
      if (!mounted || _selectedNode?.id != node.id) return;
      setState(() {
        _overview = ov;
        _servers = sv.servers;
        _allowedRoots = sv.allowedRoots;
        _nodeHealth[node.id] = true;
        _errorBanner = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _nodeHealth[node.id] = false;
        _errorBanner = e.toString();
      });
    }
  }

  void _connectTelemetrySse(QudsControlNode node) {
    _telemetrySub?.cancel();
    _telemetrySub = widget.apiClient.streamTelemetry(node).listen(
      (event) {
        if (!mounted || _selectedNode?.id != node.id) return;
        setState(() {
          _sseConnected = true;
          _overview = event.overview;
          _servers = event.servers;
          _allowedRoots = event.allowedRoots;
          _nodeHealth[node.id] = true;
          _errorBanner = null;
        });
      },
      onError: (_) {
        if (!mounted || _selectedNode?.id != node.id) return;
        setState(() => _sseConnected = false);
      },
      onDone: () {
        if (!mounted || _selectedNode?.id != node.id) return;
        setState(() => _sseConnected = false);
      },
    );
  }

  Future<void> _loadSecurityTab() async {
    final node = _selectedNode;
    if (node == null) return;
    try {
      final results = await Future.wait([
        widget.apiClient.fetchDevices(node),
        widget.apiClient.fetchAudit(node, limit: 40),
      ]);
      if (!mounted) return;
      setState(() {
        _devices = results[0];
        _auditEntries = results[1];
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  void _onTabChanged(int idx) {
    setState(() => _tabIndex = idx);
    if (idx == 2) _loadSecurityTab();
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

  void _openServerDetail(QudsManagedServer server) {
    final node = _selectedNode;
    if (node == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServerDetailPage(
          node: node,
          initialServer: server,
          apiClient: widget.apiClient,
          isArabic: widget.isArabic,
          onChanged: _refreshNodeData,
          localNode: _isSelectedLocal ? widget.localNode : null,
          isLocal: _isSelectedLocal,
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Sheets & Dialogs
  // -------------------------------------------------------------------------

  Future<void> _openNodeSwitcherSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: QudsColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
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
                t('العقد المربوطة', 'Paired Nodes'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (_nodes.isNotEmpty)
                QudsListGroup(
                  children: [
                    for (final n in _nodes)
                      _nodeRow(n, onTap: () {
                        Navigator.of(ctx).pop();
                        _selectNode(n);
                      }),
                  ],
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (!widget.localNode.isRunning) ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _startRealLocalNode();
                        },
                        icon: const Icon(Icons.play_circle_filled_rounded,
                            size: 18),
                        label: Text(t('سيرفر محلي', 'Local Node')),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openPairDialog();
                      },
                      icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                      label: Text(t('ربط سيرفر بعيد', 'Pair Remote')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPairDialog() async {
    final qrCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://panel.example.com');
    final codeCtrl = TextEditingController();
    final labelCtrl = TextEditingController(text: 'Production VPS');
    final deviceCtrl = TextEditingController(text: 'Quds Control');
    final pinCtrl = TextEditingController();
    var busy = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: QudsColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: QudsColors.border),
          ),
          title: Text(
            t('ربط سيرفر قدس جديد (QR / Ed25519)',
                'Pair Quds Panel Node (QR / Ed25519)'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t(
                      'الصق حمولة QR من لوحة الويب أو أدخل العنوان ورمز الربط المؤقت (90 ثانية). يتم توليد مفتاح Ed25519 محلياً بدون كلمة مرور.',
                      'Paste QR JSON from web panel or enter URL + 90s pairing code. Ed25519 keypair is generated locally.',
                    ),
                    style: const TextStyle(
                        fontSize: 12.5, color: QudsColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qrCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: t('حمولة QR JSON (تعبئة تلقائية)',
                          'QR JSON Payload (auto-fill)'),
                    ),
                    onChanged: (raw) {
                      final parsed = QudsPairingPayload.tryParse(raw);
                      if (parsed != null) {
                        urlCtrl.text = parsed.url;
                        codeCtrl.text = parsed.code;
                        if (parsed.label != null && parsed.label!.isNotEmpty) {
                          labelCtrl.text = parsed.label!;
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: urlCtrl,
                    decoration: InputDecoration(
                        labelText: t('عنوان لوحة التحكم', 'Panel URL')),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: codeCtrl,
                    decoration: InputDecoration(
                        labelText: t('رمز الربط لمرة واحدة', 'Pairing Code')),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: labelCtrl,
                          decoration: InputDecoration(
                              labelText: t('اسم السيرفر', 'Node Label')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: deviceCtrl,
                          decoration: InputDecoration(
                              labelText: t('اسم الجهاز', 'Device Name')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pinCtrl,
                    decoration: InputDecoration(
                      labelText: t('بصمة TLS SHA-256 (اختياري)',
                          'TLS Cert SHA-256 Pin (optional)'),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Text(dialogError!,
                        style: const TextStyle(
                            color: QudsColors.coral, fontSize: 12.5)),
                  ],
                ],
              ),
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
                      setLocal(() {
                        busy = true;
                        dialogError = null;
                      });
                      try {
                        final node = await widget.apiClient.pairWithNode(
                          baseUrl: urlCtrl.text,
                          code: codeCtrl.text,
                          deviceName: deviceCtrl.text,
                          nodeLabel: labelCtrl.text,
                          pinnedCertSha256: pinCtrl.text.trim().isEmpty
                              ? null
                              : pinCtrl.text.trim(),
                        );
                        final updated = [..._nodes, node];
                        await widget.vault.saveNodes(
                          updated.where((n) => n.id != _localNodeId).toList(),
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        setState(() => _nodes = updated);
                        await _selectNode(node);
                        _snack(t(
                          'تم الربط بنجاح (${node.fingerprint})',
                          'Paired (${node.fingerprint})',
                        ));
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          dialogError = e.toString();
                        });
                      }
                    },
              icon: const Icon(Icons.verified_user_rounded, size: 17),
              label: Text(busy
                  ? t('جاري الربط...', 'Pairing...')
                  : t('ربط آمن', 'Pair')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDeploySheet() async {
    final node = _selectedNode;
    if (node == null) return;
    final dirCtrl = TextEditingController(
      text: _allowedRoots.isNotEmpty ? _allowedRoots.first : '',
    );
    final portCtrl = TextEditingController(text: '8082');
    final memCtrl = TextEditingController(text: '512');
    var mode = 'full';
    var production = true;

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
                t('تشغيل موقع قدس جديد', 'Deploy New Quds Site'),
                style: const TextStyle(
                    fontSize: 16.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: dirCtrl,
                decoration: InputDecoration(
                  labelText: t('مجلد المشروع', 'Project Directory'),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          InputDecoration(labelText: t('المنفذ', 'Port')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: memCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                          labelText: t('حد الذاكرة MB', 'Max RAM MB')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              QudsSegmentedControl(
                labels: const ['Full Web + API', 'REST API Only'],
                selectedIndex: mode == 'api' ? 1 : 0,
                onChanged: (i) =>
                    setLocal(() => mode = i == 1 ? 'api' : 'full'),
              ),
              SwitchListTile(
                value: production,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t('وضع الإنتاج (Gzip + حماية)', 'Production Mode'),
                  style: const TextStyle(fontSize: 13.5),
                ),
                onChanged: (v) => setLocal(() => production = v),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                label: Text(t('تشغيل الآن', 'Start Server')),
                onPressed: () async {
                  try {
                    await widget.apiClient.startServer(
                      node,
                      rootDir: dirCtrl.text.trim(),
                      port: int.tryParse(portCtrl.text.trim()) ?? 8082,
                      mode: mode,
                      production: production,
                      maxMemoryMb: int.tryParse(memCtrl.text.trim()) ?? 512,
                    );
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    _snack(t('تم تشغيل الموقع بنجاح', 'Server started'));
                    await _refreshNodeData();
                  } catch (e) {
                    _snack(e.toString(), isError: true);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Main Scaffold (Clean 3-Tab Shell)
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 880;
    final tabs = [
      (Icons.space_dashboard_rounded, t('الرئيسية', 'Home')),
      (Icons.dns_rounded, t('السيرفرات', 'Servers')),
      (Icons.shield_rounded, t('الأمان', 'Security')),
    ];

    return Scaffold(
      appBar: isWide || _selectedNode == null ? null : _buildMobileAppBar(),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                if (isWide) SizedBox(width: 268, child: _buildSidebar(tabs)),
                Expanded(
                  child: _selectedNode == null
                      ? _buildOnboarding(isWide: isWide)
                      : Column(
                          children: [
                            if (isWide) _buildDesktopTopbar(),
                            if (_errorBanner != null)
                              Container(
                                width: double.infinity,
                                color: QudsColors.coral.withValues(alpha: 0.14),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                child: Text(
                                  _errorBanner!,
                                  style: const TextStyle(
                                      fontSize: 12.5, color: QudsColors.coral),
                                ),
                              ),
                            Expanded(
                              child: IndexedStack(
                                index: _tabIndex,
                                children: [
                                  _buildHomeTab(),
                                  _buildServersTab(),
                                  _buildSecurityTab(),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
      bottomNavigationBar:
          isWide || _selectedNode == null ? null : _buildBottomBar(tabs),
    );
  }

  PreferredSizeWidget _buildMobileAppBar() {
    final node = _selectedNode!;
    return AppBar(
      toolbarHeight: 60,
      backgroundColor: QudsColors.chrome,
      shape: const Border(bottom: BorderSide(color: QudsColors.divider)),
      titleSpacing: 14,
      title: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _openNodeSwitcherSheet,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const QudsBrandIcon(size: 32),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          node.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down_rounded,
                          size: 18, color: QudsColors.textSecondary),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QudsPulseDot(
                        color: _sseConnected
                            ? QudsColors.emerald
                            : QudsColors.amber,
                        size: 6,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _sseConnected
                            ? t('متصل • بث حي SSE', 'Connected • SSE')
                            : t('جاري الاتصال...', 'Connecting...'),
                        style: const TextStyle(
                            fontSize: 11, color: QudsColors.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (_tabIndex == 1 && node.canAtLeast(QudsPanelRole.operator))
          IconButton(
            tooltip: t('تشغيل موقع جديد', 'Deploy Site'),
            onPressed: _openDeploySheet,
            icon: const Icon(Icons.add_rounded, size: 24),
          ),
        IconButton(
          tooltip: t('تحديث', 'Refresh'),
          onPressed: _refreshNodeData,
          icon: const Icon(Icons.refresh_rounded, size: 21),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildBottomBar(List<(IconData, String)> tabs) {
    return Container(
      decoration: const BoxDecoration(
        color: QudsColors.chrome,
        border: Border(top: BorderSide(color: QudsColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _onTabChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: _tabIndex == i
                            ? QudsColors.emerald.withValues(alpha: 0.13)
                            : Colors.transparent,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            tabs[i].$1,
                            size: 20,
                            color: _tabIndex == i
                                ? QudsColors.emeraldSoft
                                : QudsColors.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tabs[i].$2,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: _tabIndex == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _tabIndex == i
                                  ? QudsColors.emeraldSoft
                                  : QudsColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nodeRow(QudsControlNode n, {required VoidCallback onTap}) {
    final selected = _selectedNode?.id == n.id;
    final healthy = _nodeHealth[n.id];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            QudsPulseDot(
              color: healthy == true
                  ? QudsColors.emerald
                  : healthy == false
                      ? QudsColors.coral
                      : QudsColors.amber,
              size: 7.5,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  Text(
                    '${n.role.toUpperCase()} • ${n.fingerprint.substring(0, 8)}',
                    style: qudsMonoStyle(
                        size: 11, color: QudsColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_rounded,
                  size: 19, color: QudsColors.emerald),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(List<(IconData, String)> tabs) {
    return Material(
      color: QudsColors.chrome,
      child: Container(
        decoration: const BoxDecoration(
          border: BorderDirectional(end: BorderSide(color: QudsColors.divider)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const QudsBrandIcon(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Quds Control',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15.5)),
                      Text(
                        t('إدارة سيرفرات قدس', 'Server Control Plane'),
                        style: const TextStyle(
                            fontSize: 11.5, color: QudsColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('العقد المربوطة', 'PAIRED NODES'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: QudsColors.textMuted),
                  ),
                ),
                IconButton(
                  tooltip: t('ربط سيرفر بعيد', 'Pair Remote'),
                  onPressed: _openPairDialog,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                ),
              ],
            ),
            if (_nodes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  t('لا توجد عقد بعد', 'No nodes paired'),
                  style: const TextStyle(
                      fontSize: 12, color: QudsColors.textMuted),
                ),
              )
            else
              QudsListGroup(
                children: [
                  for (final n in _nodes)
                    _nodeRow(n, onTap: () => _selectNode(n)),
                ],
              ),
            const Divider(height: 24),
            for (var i = 0; i < tabs.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  selected: _tabIndex == i,
                  selectedTileColor: QudsColors.emerald.withValues(alpha: 0.13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11)),
                  leading: Icon(
                    tabs[i].$1,
                    size: 20,
                    color: _tabIndex == i
                        ? QudsColors.emeraldSoft
                        : QudsColors.textSecondary,
                  ),
                  title: Text(
                    tabs[i].$2,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          _tabIndex == i ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  onTap: () => _onTabChanged(i),
                ),
              ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: widget.onToggleLang,
              icon: const Icon(Icons.language_rounded, size: 16),
              label: Text(widget.isArabic ? 'English' : 'العربية'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopTopbar() {
    final node = _selectedNode!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: const BoxDecoration(
        color: QudsColors.chrome,
        border: Border(bottom: BorderSide(color: QudsColors.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(node.label,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(width: 12),
                QudsStatusPill(
                  label: _sseConnected
                      ? t('بث حي SSE', 'SSE Live')
                      : t('إعادة الاتصال', 'Reconnecting'),
                  color: _sseConnected ? QudsColors.emerald : QudsColors.amber,
                  pulsing: _sseConnected,
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: _refreshNodeData,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: Text(t('تحديث', 'Refresh')),
          ),
          const SizedBox(width: 10),
          if (node.canAtLeast(QudsPanelRole.operator))
            FilledButton.icon(
              onPressed: _openDeploySheet,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(t('تشغيل موقع', 'Deploy Site')),
            ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Clean Hero Onboarding
  // -------------------------------------------------------------------------

  Widget _buildOnboarding({required bool isWide}) {
    return SafeArea(
      child: Column(
        children: [
          if (!isWide)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      QudsBrandIcon(size: 30),
                      SizedBox(width: 8),
                      Text('Quds Control',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                    ],
                  ),
                  TextButton(
                    onPressed: widget.onToggleLang,
                    child: Text(widget.isArabic ? 'English' : 'العربية'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: QudsBrandIcon(size: 84, glow: true)),
                      const SizedBox(height: 22),
                      Text(
                        t('مرحباً في Quds Control', 'Welcome to Quds Control'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 23, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t(
                          'إدارة آمنة ومباشرة لسيرفرات قدس على جهازك أو على خوادمك البعيدة بتوقيع Ed25519 وبث حي SSE.',
                          'Manage Quds Web servers on this device or remote VPS nodes with zero-password Ed25519 & live SSE.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: QudsColors.textSecondary,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 28),
                      FilledButton.icon(
                        onPressed:
                            _startingLocalNode ? null : _startRealLocalNode,
                        icon: _startingLocalNode
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF04130D),
                                ),
                              )
                            : const Icon(Icons.play_circle_filled_rounded),
                        label: Text(
                          _startingLocalNode
                              ? t('جاري تشغيل السيرفر المحلي الحقيقي...',
                                  'Starting real on-device node...')
                              : t('تشغيل سيرفر قدس محلي حقيقي الآن',
                                  'Start Real On-Device Quds Node'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _openPairDialog,
                        icon: const Icon(Icons.qr_code_2_rounded),
                        label: Text(t('ربط سيرفر بعيد (QR / Ed25519)',
                            'Pair Remote Node (QR / Ed25519)')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 1: Home (Calm Executive Summary + Tap-to-Inspect Servers)
  // -------------------------------------------------------------------------

  Widget _buildHomeTab() {
    final healthy = _overview.totalAlerts == 0;
    final ramSeries = _overview.history.map((e) => e.rssMb).toList();
    final rpsSeries = _overview.history.map((e) => e.rps).toList();

    return RefreshIndicator(
      onRefresh: _refreshNodeData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // 1. Compact Status Strip
          QudsSurface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                QudsPulseDot(
                  color: healthy ? QudsColors.emerald : QudsColors.amber,
                  size: 9,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        healthy
                            ? t('جميع السيرفرات تعمل بكفاءة',
                                'All Systems Operational')
                            : t('تنبيهات حماية نشطة (${_overview.totalAlerts})',
                                '${_overview.totalAlerts} Guard Alerts'),
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        t(
                          '${_overview.liveServers} مواقع نشطة • ${_overview.totalRequests} طلب • ${_overview.totalRssMb.toStringAsFixed(0)} MB',
                          '${_overview.liveServers} live • ${_overview.totalRequests} reqs • ${_overview.totalRssMb.toStringAsFixed(0)} MB',
                        ),
                        style: const TextStyle(
                            fontSize: 12, color: QudsColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (_isSelectedLocal)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      backgroundColor:
                          QudsColors.emerald.withValues(alpha: 0.14),
                      foregroundColor: QudsColors.emeraldSoft,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                    onPressed: _sendingTraffic ? null : _sendRealTrafficBurst,
                    icon: const Icon(Icons.bolt_rounded, size: 17),
                    label:
                        Text(_sendingTraffic ? '...' : t('اختبار حي', 'Test')),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. Clean 2x2 Metrics Grid
          QudsSectionHeader(title: t('القياسات الحية', 'Live Telemetry')),
          GridView.count(
            crossAxisCount: MediaQuery.of(context).size.width >= 720 ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.75,
            children: [
              _metricCell(
                label: t('إجمالي الطلبات', 'Requests'),
                value: '${_overview.totalRequests}',
                detail: '${_overview.requestsPerSec.toStringAsFixed(1)} /s',
              ),
              _metricCell(
                label: t('الذاكرة RSS', 'Memory RSS'),
                value: '${_overview.totalRssMb.toStringAsFixed(1)} MB',
                detail: '${_overview.activeConnections} active',
              ),
              _metricCell(
                label: t('إصابة الكاش', 'Cache Hit'),
                value: '${_overview.cacheHitRatePct.toStringAsFixed(0)}%',
                detail: '${_overview.compressedResponses} gzip',
              ),
              _metricCell(
                label: t('الحماية 429/503', 'Guards'),
                value: '${_overview.totalAlerts}',
                detail: healthy ? t('سليم', 'Clean') : t('نشط', 'Triggered'),
                accent: healthy ? QudsColors.emeraldSoft : QudsColors.amber,
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 3. Single Clean Segmented Chart Card
          QudsSectionHeader(
            title: t('المخطط الزمني', 'Live Activity'),
            trailing: Text(
              _chartMetric == 0
                  ? '${_overview.totalRssMb.toStringAsFixed(1)} MB'
                  : '${_overview.requestsPerSec.toStringAsFixed(1)} req/s',
              textDirection: TextDirection.ltr,
              style: qudsMonoStyle(
                size: 12,
                color:
                    _chartMetric == 0 ? QudsColors.emeraldSoft : QudsColors.sky,
                weight: FontWeight.w600,
              ),
            ),
          ),
          QudsSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                QudsSegmentedControl(
                  labels: [
                    t('الذاكرة (MB)', 'Memory (MB)'),
                    t('الطلبات / ثانية', 'Requests / sec'),
                  ],
                  selectedIndex: _chartMetric,
                  onChanged: (i) => setState(() => _chartMetric = i),
                ),
                const SizedBox(height: 12),
                QudsAreaSparkline(
                  values: _chartMetric == 0 ? ramSeries : rpsSeries,
                  color:
                      _chartMetric == 0 ? QudsColors.emerald : QudsColors.sky,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 4. Active Servers Quick Access List (Tap to open ServerDetailPage!)
          QudsSectionHeader(
            title: t('السيرفرات (اضغط للتفاصيل والتحكم)',
                'Servers (Tap to inspect)'),
            trailing: TextButton(
              onPressed: () => _onTabChanged(1),
              child: Text(t('الكل', 'See all')),
            ),
          ),
          if (_servers.isEmpty)
            QudsSurface(
              child: Text(
                t('لا توجد سيرفرات نشطة حالياً.', 'No servers yet.'),
                style: const TextStyle(color: QudsColors.textMuted),
              ),
            )
          else
            QudsListGroup(
              children: [
                for (final s in _servers) _serverListRow(s),
              ],
            ),
        ],
      ),
    );
  }

  Widget _metricCell({
    required String label,
    required String value,
    required String detail,
    Color? accent,
  }) {
    return QudsSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 11.5, color: QudsColors.textSecondary),
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.ltr,
            style: qudsMonoStyle(
              size: 19,
              color: accent ?? QudsColors.textPrimary,
              weight: FontWeight.w700,
            ),
          ),
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.ltr,
            style: qudsMonoStyle(size: 11, color: QudsColors.textMuted),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 2: Servers Grouped List (Master -> ServerDetailPage)
  // -------------------------------------------------------------------------

  Widget _buildServersTab() {
    final running = _servers.where((s) => s.running).toList();
    final stopped = _servers.where((s) => !s.running).toList();

    return RefreshIndicator(
      onRefresh: _refreshNodeData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (_servers.isEmpty)
            QudsSurface(
              child: Column(
                children: [
                  const Icon(Icons.dns_outlined,
                      size: 36, color: QudsColors.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    t('لا توجد سيرفرات قدس مسجلة بعد', 'No Quds servers yet'),
                    style: const TextStyle(color: QudsColors.textSecondary),
                  ),
                ],
              ),
            ),
          if (running.isNotEmpty) ...[
            QudsSectionHeader(
                title: t('تعمل الآن (${running.length})',
                    'Running (${running.length})')),
            QudsListGroup(
              children: [
                for (final s in running)
                  _serverListRow(s, showQuickToggle: true),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (stopped.isNotEmpty) ...[
            QudsSectionHeader(
                title: t('متوقفة (${stopped.length})',
                    'Stopped (${stopped.length})')),
            QudsListGroup(
              children: [
                for (final s in stopped)
                  _serverListRow(s, showQuickToggle: true),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _serverListRow(QudsManagedServer s, {bool showQuickToggle = false}) {
    final name = s.rootDir
            .split(RegExp(r'[/\\]'))
            .where((p) => p.isNotEmpty)
            .lastOrNull ??
        'site';
    final node = _selectedNode!;
    final ramRatio =
        s.maxMemoryMb > 0 ? (s.rssMb / s.maxMemoryMb).clamp(0.0, 1.0) : 0.0;

    return InkWell(
      onTap: () => _openServerDetail(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            QudsPulseDot(
              color: s.running ? QudsColors.emerald : QudsColors.textMuted,
              size: 8.5,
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
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ':${s.port}',
                        textDirection: TextDirection.ltr,
                        style: qudsMonoStyle(
                          size: 12,
                          color: QudsColors.sky,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.running
                        ? '${s.rssMb.toStringAsFixed(0)} MB  •  ${s.totalRequests} req  •  ${s.cacheHitPct.toStringAsFixed(0)}% cache'
                        : '${s.mode == 'apiOnly' ? 'REST API' : 'Full Web'}  •  Stopped',
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: qudsMonoStyle(
                        size: 11, color: QudsColors.textSecondary),
                  ),
                  if (s.running && s.maxMemoryMb > 0) ...[
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: ramRatio,
                        minHeight: 3.5,
                        backgroundColor: QudsColors.bg,
                        valueColor: AlwaysStoppedAnimation(
                          ramRatio > 0.85
                              ? QudsColors.coral
                              : ramRatio > 0.65
                                  ? QudsColors.amber
                                  : QudsColors.emerald,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (showQuickToggle && node.canAtLeast(QudsPanelRole.operator))
              IconButton(
                tooltip: s.running ? t('إيقاف', 'Stop') : t('تشغيل', 'Start'),
                icon: Icon(
                  s.running
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline_rounded,
                  color: s.running ? QudsColors.coral : QudsColors.emerald,
                  size: 22,
                ),
                onPressed: () async {
                  try {
                    if (s.running) {
                      await widget.apiClient.stopServer(node, s.targetId);
                      _snack(t('تم إيقاف :${s.port}', 'Stopped :${s.port}'));
                    } else {
                      await widget.apiClient.startServer(
                        node,
                        rootDir: s.rootDir,
                        port: s.port,
                        host: s.host,
                        mode: s.mode,
                        workers: s.workers,
                        production: s.production,
                      );
                      _snack(t('تم تشغيل :${s.port}', 'Started :${s.port}'));
                    }
                    await _refreshNodeData();
                  } catch (e) {
                    _snack(e.toString(), isError: true);
                  }
                },
              ),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: QudsColors.textMuted),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 3: Clean Grouped Security & Settings
  // -------------------------------------------------------------------------

  Widget _buildSecurityTab() {
    final node = _selectedNode!;
    return RefreshIndicator(
      onRefresh: _loadSecurityTab,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (_isSelectedLocal) ...[
            QudsSectionHeader(
                title: t('لوحة الويب على هذا الجهاز (Chrome)',
                    'On-Device Web Dashboard')),
            QudsListGroup(
              children: [
                _actionListRow(
                  icon: Icons.public_rounded,
                  iconColor: QudsColors.sky,
                  title: '${widget.localNode.panelUri}',
                  subtitle:
                      '${widget.localNode.adminUsername}  /  ${widget.localNode.webAdminPassword ?? ''}',
                  monoTitle: true,
                  trailing: const Icon(Icons.copy_rounded,
                      size: 18, color: QudsColors.textSecondary),
                  onTap: () {
                    Clipboard.setData(
                      ClipboardData(text: '${widget.localNode.panelUri}'),
                    );
                    _snack(t('تم نسخ الرابط — الصقه في Chrome',
                        'URL copied — open in Chrome'));
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          QudsSectionHeader(
              title: t('هوية التوقيع الرقمي (Ed25519)', 'Ed25519 Identity')),
          QudsListGroup(
            children: [
              _plainKvRow(t('بصمة المفتاح', 'Fingerprint'), node.fingerprint,
                  valueColor: QudsColors.emeraldSoft),
              _plainKvRow(t('الصلاحية', 'Role'), node.role.toUpperCase()),
              _plainKvRow(t('معرّف الجهاز', 'Device ID'), node.deviceId),
            ],
          ),
          const SizedBox(height: 18),
          QudsSectionHeader(
            title: t('الأجهزة المربوطة', 'Paired Devices'),
            trailing: TextButton(
              onPressed: _loadSecurityTab,
              child: Text(t('تحديث', 'Refresh')),
            ),
          ),
          if (_devices.isEmpty)
            QudsSurface(
              child: Text(
                t('اسحب للتحديث لعرض الأجهزة المربوطة.',
                    'Pull to refresh paired devices.'),
                style: const TextStyle(
                    fontSize: 12.5, color: QudsColors.textMuted),
              ),
            )
          else
            QudsListGroup(
              children: [
                for (final d in _devices)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.devices_rounded,
                            size: 19, color: QudsColors.sky),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${d['name']} (${d['role']})',
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600)),
                              Text(
                                '${d['fingerprint']} • ${d['revoked'] == true ? 'REVOKED' : (d['lastIp'] ?? '-')}',
                                textDirection: TextDirection.ltr,
                                style: qudsMonoStyle(
                                    size: 11, color: QudsColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        if (d['revoked'] != true &&
                            node.canAtLeast(QudsPanelRole.admin))
                          TextButton(
                            style: TextButton.styleFrom(
                                foregroundColor: QudsColors.coral),
                            onPressed: () async {
                              try {
                                await widget.apiClient
                                    .revokeDevice(node, '${d['id']}');
                                _snack(t('تم إلغاء الجهاز', 'Revoked'));
                                await _loadSecurityTab();
                              } catch (e) {
                                _snack(e.toString(), isError: true);
                              }
                            },
                            child: Text(t('إلغاء', 'Revoke')),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 18),
          QudsSectionHeader(
              title: t('سجل التدقيق الأمني', 'Security Audit Log')),
          if (_auditEntries.isEmpty)
            QudsSurface(
              child: Text(
                t('لا توجد أحداث بعد.', 'No audit entries yet.'),
                style: const TextStyle(
                    fontSize: 12.5, color: QudsColors.textMuted),
              ),
            )
          else
            QudsListGroup(
              children: [
                for (final e in _auditEntries.take(15))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11),
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: e['ok'] == true
                                ? QudsColors.emerald
                                : QudsColors.coral,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${e['event']}',
                                textDirection: TextDirection.ltr,
                                style: qudsMonoStyle(
                                    size: 12, weight: FontWeight.w600),
                              ),
                              Text(
                                '${e['actor']} • ${e['ip']} ${e['target'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: QudsColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${e['timestampIso']}'
                              .split('T')
                              .last
                              .split('.')
                              .first,
                          style: qudsMonoStyle(
                              size: 10.5, color: QudsColors.textMuted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 18),
          QudsSectionHeader(
              title: t('العقدة والتفضيلات', 'Node & Preferences')),
          QudsListGroup(
            children: [
              _actionListRow(
                icon: Icons.language_rounded,
                iconColor: QudsColors.textSecondary,
                title: t('اللغة', 'Language'),
                subtitle: widget.isArabic ? 'العربية (RTL)' : 'English (LTR)',
                trailing: const Icon(Icons.swap_horiz_rounded,
                    size: 19, color: QudsColors.textMuted),
                onTap: widget.onToggleLang,
              ),
              _actionListRow(
                icon: Icons.qr_code_2_rounded,
                iconColor: QudsColors.emerald,
                title: t('ربط سيرفر بعيد جديد', 'Pair Remote Node'),
                subtitle: 'QR / Ed25519',
                trailing: const Icon(Icons.chevron_right_rounded,
                    size: 20, color: QudsColors.textMuted),
                onTap: _openPairDialog,
              ),
              _actionListRow(
                icon: Icons.link_off_rounded,
                iconColor: QudsColors.coral,
                title: t('فصل هذه العقدة', 'Disconnect This Node'),
                titleColor: QudsColors.coral,
                onTap: () async {
                  final next = _nodes.where((n) => n.id != node.id).toList();
                  await widget.vault.saveNodes(
                    next.where((n) => n.id != _localNodeId).toList(),
                  );
                  setState(() {
                    _nodes = next;
                    _selectedNode = next.isNotEmpty ? next.first : null;
                  });
                  if (_selectedNode != null) {
                    await _selectNode(_selectedNode!);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _plainKvRow(String label, String value, {Color? valueColor}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 13, color: QudsColors.textSecondary)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                style: qudsMonoStyle(
                  size: 12,
                  color: valueColor ?? QudsColors.textPrimary,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _actionListRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    Color? titleColor,
    bool monoTitle = false,
    Widget? trailing,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 19, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: monoTitle ? TextDirection.ltr : null,
                      style: monoTitle
                          ? qudsMonoStyle(
                              size: 13,
                              color: titleColor ?? QudsColors.emeraldSoft,
                              weight: FontWeight.w600,
                            )
                          : TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: titleColor ?? QudsColors.textPrimary,
                            ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11.5, color: QudsColors.textSecondary),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      );
}
