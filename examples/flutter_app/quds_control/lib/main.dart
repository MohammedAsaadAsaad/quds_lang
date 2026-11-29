/// Quds Control — Hardened Multi-Node Flutter Desktop & Mobile Control Plane
/// Client for `quds web panel` (`qweb panel`).
///
/// Features:
/// - Multi-Node switcher (Production VPS / Staging / Localhost)
/// - Zero-password QR/Ed25519 device pairing + optional SHA-256 TLS pinning
/// - Real-time SSE telemetry sparklines (RAM MB, RPS, Cache Hit %, 429/503)
/// - Server lifecycle actions (Start, Stop, Restart, Bump Cache, Deploy, Templates)
/// - Live `.env` Hot-Swap editor with write-only secret masking
/// - Live SSE color-coded log console
/// - Paired devices & Append-Only Audit Log security center
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import 'models/panel_node.dart';
import 'services/local_embedded_node.dart';
import 'services/node_vault.dart';
import 'services/panel_api_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(QudsControlApp());
}

/// Root widget for Quds Control. Accepts injectable [vault], [apiClient], and
/// [localNode] for deterministic testing.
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
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF10B981),
      brightness: Brightness.dark,
      surface: const Color(0xFF0E1525),
    );
    return MaterialApp(
      title: 'Quds Control',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFF090E19),
        cardTheme: CardThemeData(
          color: const Color(0xFF121A2B),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.blueGrey.withValues(alpha: 0.22)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0B1120),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide:
                BorderSide(color: Colors.blueGrey.withValues(alpha: 0.3)),
          ),
          isDense: true,
        ),
      ),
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

  int _tabIndex = 0;
  bool _loading = true;
  bool _startingLocalNode = false;
  bool _sendingTraffic = false;
  bool _sseConnected = false;
  String? _errorBanner;
  String? _localNodeId;

  QudsNodeOverview _overview = const QudsNodeOverview();
  List<QudsManagedServer> _servers = const [];
  List<String> _allowedRoots = const [];

  // Live .env tab state
  String? _envTarget;
  List<QudsEnvEntry> _envEntries = [];
  bool _envLoading = false;

  // Live Logs tab state
  String? _logTarget;
  final List<String> _logLines = [];
  String _logFilter = '';
  bool _logsPaused = false;

  // Security & Audit tab state
  List<Map<String, Object?>> _devices = const [];
  List<Map<String, Object?>> _auditEntries = const [];

  StreamSubscription<QudsLiveTelemetryEvent>? _telemetrySub;
  StreamSubscription<String>? _logSub;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _telemetrySub?.cancel();
    _logSub?.cancel();
    unawaited(widget.localNode.stop());
    super.dispose();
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
      final updated = [paired, ...filtered];
      setState(() {
        _localNodeId = paired.id;
        _nodes = updated;
        _startingLocalNode = false;
      });
      await _selectNode(paired);
      _snack(t(
        'تم تشغيل سيرفر قدس حقيقي على جهازك (${paired.baseUrl}) وربطه بـ Ed25519!',
        'Real on-device Quds Panel started at ${paired.baseUrl} (Ed25519 paired)!',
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
      _snack(t('لا يوجد سيرفر نشط حالياً', 'No running server to test'),
          isError: true);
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
        'تم إرسال $totalOk طلب HTTP حقيقي (متوسط ${avgMs.toStringAsFixed(1)} ms/طلب)',
        'Sent $totalOk real HTTP requests (avg ${avgMs.toStringAsFixed(1)} ms/req)',
      ));
    } finally {
      if (mounted) setState(() => _sendingTraffic = false);
    }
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

  Future<void> _selectNode(QudsControlNode node) async {
    await _telemetrySub?.cancel();
    await _logSub?.cancel();
    if (!mounted) return;
    setState(() {
      _selectedNode = node;
      _errorBanner = null;
      _sseConnected = false;
      _overview = const QudsNodeOverview();
      _servers = const [];
      _allowedRoots = const [];
      _envTarget = null;
      _envEntries = [];
      _logTarget = null;
      _logLines.clear();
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
        if (_envTarget == null && _servers.isNotEmpty) {
          _envTarget = _servers.first.targetId;
        }
        final firstLive = _servers.where((s) => s.running).firstOrNull;
        if (_logTarget == null && firstLive != null) {
          _logTarget = firstLive.targetId;
        }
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

  void _connectLogStream() {
    _logSub?.cancel();
    final node = _selectedNode;
    final target = _logTarget;
    if (node == null || target == null || target.isEmpty) return;
    setState(() => _logLines.clear());
    _logSub = widget.apiClient.streamLogs(node, target).listen(
      (line) {
        if (!mounted || _logsPaused) return;
        setState(() {
          _logLines.add(line);
          if (_logLines.length > 500) _logLines.removeAt(0);
        });
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => _logLines.add('[SSE error] $e'));
      },
    );
  }

  Future<void> _loadEnvForSelected() async {
    final node = _selectedNode;
    final target = _envTarget;
    if (node == null || target == null || target.isEmpty) return;
    setState(() => _envLoading = true);
    try {
      final entries = await widget.apiClient.fetchEnv(node, target);
      if (!mounted) return;
      setState(() {
        _envEntries = entries;
        _envLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _envLoading = false);
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _loadSecurityTab() async {
    final node = _selectedNode;
    if (node == null) return;
    try {
      final results = await Future.wait([
        widget.apiClient.fetchDevices(node),
        widget.apiClient.fetchAudit(node, limit: 60),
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

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? const Color(0xFFB91C1C) : const Color(0xFF047857),
      ),
    );
  }

  Future<void> _openPairDialog() async {
    final qrCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'http://127.0.0.1:9090');
    final codeCtrl = TextEditingController();
    final labelCtrl = TextEditingController(text: 'Production VPS');
    final deviceCtrl = TextEditingController(text: 'Quds Control Desktop');
    final pinCtrl = TextEditingController();
    var busy = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF121A2B),
          title: Text(t('ربط سيرفر قدس جديد (QR / Ed25519)',
              'Pair Quds Panel Node (QR / Ed25519)')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t(
                      'الصق حمولة QR من لوحة الويب أو أدخل العنوان ورمز الربط المؤقت (90 ثانية). يتم توليد مفتاح Ed25519 محلياً دون إرسال كلمة مرور.',
                      'Paste the QR JSON payload from the web panel or enter URL + 90s one-time pairing code. An Ed25519 keypair is generated locally (zero password).',
                    ),
                    style:
                        const TextStyle(fontSize: 12.5, color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qrCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: t('حمولة QR JSON (اختياري — تعبئة تلقائية)',
                          'QR JSON Payload (optional auto-fill)'),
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
                      labelText: t('عنوان لوحة التحكم (URL)', 'Panel URL'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: codeCtrl,
                    decoration: InputDecoration(
                      labelText:
                          t('رمز الربط لمرة واحدة', 'One-Time Pairing Code'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: labelCtrl,
                          decoration: InputDecoration(
                            labelText: t('اسم السيرفر', 'Node Label'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: deviceCtrl,
                          decoration: InputDecoration(
                            labelText: t('اسم هذا الجهاز', 'Device Name'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pinCtrl,
                    decoration: InputDecoration(
                      labelText: t('بصمة شهادة TLS SHA-256 (اختياري)',
                          'Pinned TLS Cert SHA-256 (optional)'),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      dialogError!,
                      style: const TextStyle(
                          color: Color(0xFFFCA5A5), fontSize: 12.5),
                    ),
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
                        await widget.vault.saveNodes(updated);
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        setState(() => _nodes = updated);
                        await _selectNode(node);
                        _snack(t(
                          'تم ربط السيرفر بنجاح (${node.fingerprint})',
                          'Paired node (${node.fingerprint})',
                        ));
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          dialogError = e.toString();
                        });
                      }
                    },
              icon: const Icon(Icons.verified_user, size: 18),
              label: Text(busy
                  ? t('جاري الربط...', 'Pairing...')
                  : t('ربط آمن الآن', 'Pair Securely')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDeployDialog() async {
    final node = _selectedNode;
    if (node == null) return;
    final dirCtrl = TextEditingController(
      text: _allowedRoots.isNotEmpty ? _allowedRoots.first : '',
    );
    final portCtrl = TextEditingController(text: '8080');
    final workersCtrl = TextEditingController(text: '1');
    final memCtrl = TextEditingController(text: '512');
    var mode = 'full';
    var production = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: const Color(0xFF121A2B),
          title: Text(t('تشغيل موقع قدس جديد', 'Deploy / Start Quds Site')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: dirCtrl,
                  decoration: InputDecoration(
                    labelText: t('مجلد المشروع (ضمن المسارات المسموحة)',
                        'Project Root Directory'),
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
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: workersCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            InputDecoration(labelText: t('العمال', 'Workers')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: mode,
                        items: const [
                          DropdownMenuItem(
                              value: 'full', child: Text('Full Web + API')),
                          DropdownMenuItem(
                              value: 'api', child: Text('API Only')),
                        ],
                        onChanged: (v) => setLocal(() => mode = v ?? 'full'),
                        decoration:
                            InputDecoration(labelText: t('الوضع', 'Mode')),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                const SizedBox(height: 8),
                SwitchListTile(
                  value: production,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('وضع الإنتاج (Gzip + Security Headers)',
                      'Production Mode')),
                  onChanged: (v) => setLocal(() => production = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.apiClient.startServer(
                    node,
                    rootDir: dirCtrl.text.trim(),
                    port: int.tryParse(portCtrl.text.trim()) ?? 8080,
                    workers: int.tryParse(workersCtrl.text.trim()) ?? 1,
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
              child: Text(t('تشغيل', 'Start')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTemplatesModal(String target) async {
    final node = _selectedNode;
    if (node == null) return;
    try {
      final tpls = await widget.apiClient.fetchDeployTemplates(node, target);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF121A2B),
          title: Text(t(
              'قوالب النشر (systemd • Caddy • Nginx)', 'Production Templates')),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final entry in tpls.entries) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          entry.key.toUpperCase(),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.copy, size: 15),
                          label: Text(t('نسخ', 'Copy')),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: entry.value));
                            _snack(t('تم النسخ', 'Copied'));
                          },
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF070B13),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        entry.value,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t('إغلاق', 'Close')),
            ),
          ],
        ),
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  void _onTabChanged(int index) {
    setState(() => _tabIndex = index);
    if (index == 2) _loadEnvForSelected();
    if (index == 3) _connectLogStream();
    if (index == 4) _loadSecurityTab();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 860;
    final navItems = [
      (Icons.dashboard_rounded, t('لوحة القيادة', 'Overview')),
      (Icons.dns_rounded, t('السيرفرات', 'Servers')),
      (Icons.tune_rounded, t('محرر .env', 'Live .env')),
      (Icons.terminal_rounded, t('السجلات', 'Live Logs')),
      (Icons.shield_rounded, t('الأمان', 'Security')),
    ];

    final sidebar = _buildSidebar(navItems);

    return Scaffold(
      drawer: isWide ? null : Drawer(child: sidebar),
      appBar: isWide
          ? null
          : AppBar(
              backgroundColor: const Color(0xFF0E1525),
              title: Text(_selectedNode?.label ?? 'Quds Control'),
              actions: [
                if (widget.localNode.isRunning &&
                    _selectedNode?.id == _localNodeId)
                  IconButton(
                    tooltip: t('إرسال 20 طلب HTTP حقيقي',
                        'Send 20 Real HTTP Requests'),
                    onPressed: _sendingTraffic ? null : _sendRealTrafficBurst,
                    icon: const Icon(Icons.bolt, color: Color(0xFFFCD34D)),
                  ),
                IconButton(
                  tooltip: t('تحديث', 'Refresh'),
                  onPressed: _refreshNodeData,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: t('ربط سيرفر جديد', 'Pair Node'),
                  onPressed: _openPairDialog,
                  icon: const Icon(Icons.add_link),
                ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                if (isWide) SizedBox(width: 270, child: sidebar),
                Expanded(
                  child: _selectedNode == null
                      ? _buildEmptyOnboarding()
                      : Column(
                          children: [
                            if (isWide) _buildDesktopTopbar(),
                            if (_errorBanner != null)
                              Container(
                                width: double.infinity,
                                color: const Color(0xFF7F1D1D),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                child: Text(
                                  _errorBanner!,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            Expanded(
                              child: IndexedStack(
                                index: _tabIndex,
                                children: [
                                  _buildOverviewTab(),
                                  _buildServersTab(),
                                  _buildEnvTab(),
                                  _buildLogsTab(),
                                  _buildSecurityTab(),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
      bottomNavigationBar: isWide || _selectedNode == null
          ? null
          : NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: _onTabChanged,
              destinations: [
                for (final item in navItems)
                  NavigationDestination(
                    icon: Icon(item.$1),
                    label: item.$2,
                  ),
              ],
            ),
    );
  }

  Widget _buildSidebar(List<(IconData, String)> navItems) {
    return Material(
      color: const Color(0xFF0D1423),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF38BDF8)],
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'ق',
                    style: TextStyle(
                      color: Color(0xFF051319),
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Quds Control',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        t('إدارة متعددة السيرفرات', 'Multi-Node Ed25519'),
                        style: const TextStyle(
                            fontSize: 11.5, color: Colors.white60),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    t('السيرفرات المربوطة', 'PAIRED NODES'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.white54,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('ربط سيرفر جديد', 'Pair New Node'),
                  onPressed: _openPairDialog,
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 185),
              child: _nodes.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        t('لا توجد سيرفرات مربوطة بعد', 'No paired nodes yet'),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white54),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _nodes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) {
                        final n = _nodes[idx];
                        final selected = _selectedNode?.id == n.id;
                        final healthy = _nodeHealth[n.id];
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _selectNode(n),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: selected
                                  ? const Color(0xFF10B981)
                                      .withValues(alpha: 0.16)
                                  : const Color(0xFF141E33),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFF10B981)
                                        .withValues(alpha: 0.55)
                                    : Colors.white10,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: healthy == true
                                        ? const Color(0xFF10B981)
                                        : healthy == false
                                            ? const Color(0xFFEF4444)
                                            : Colors.amber,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        n.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        '${n.role} • ${n.fingerprint.substring(0, 8)}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: Colors.white54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const Divider(height: 24, color: Colors.white12),
            for (var i = 0; i < navItems.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  selected: _tabIndex == i,
                  selectedTileColor:
                      const Color(0xFF10B981).withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  leading: Icon(navItems[i].$1, size: 20),
                  title: Text(navItems[i].$2,
                      style: const TextStyle(fontSize: 13.5)),
                  onTap: () => _onTabChanged(i),
                ),
              ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onToggleLang,
                    icon: const Icon(Icons.language, size: 16),
                    label: Text(widget.isArabic ? 'English' : 'العربية'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopTopbar() {
    final node = _selectedNode!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: const BoxDecoration(
        color: Color(0xFF0E1525),
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.label,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${node.baseUrl}  •  ${_sseConnected ? t("● بث حي SSE متصل", "● SSE Connected") : t("○ اتصال غير نشط", "○ Reconnecting")}',
                  style: TextStyle(
                    fontSize: 12,
                    color: _sseConnected
                        ? const Color(0xFF6EE7B7)
                        : Colors.white60,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: _refreshNodeData,
            icon: const Icon(Icons.refresh, size: 17),
            label: Text(t('تحديث', 'Refresh')),
          ),
          const SizedBox(width: 10),
          if (node.canAtLeast(QudsPanelRole.operator))
            FilledButton.icon(
              onPressed: _openDeployDialog,
              icon: const Icon(Icons.rocket_launch, size: 17),
              label: Text(t('+ تشغيل موقع', '+ Deploy Site')),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyOnboarding() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Card(
          margin: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.verified_user_rounded,
                  size: 54,
                  color: Color(0xFF10B981),
                ),
                const SizedBox(height: 14),
                Text(
                  t('مرحباً في Quds Control', 'Welcome to Quds Control'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'شغّل سيرفر قدس ولوحة تحكم حقيقية 100% مباشرة على جهازك الآن، أو اربط سيرفر VPS بعيد عبر رمز QR وتوقيع Ed25519.',
                    'Start a 100% real Quds Web server & hardened control panel right on this device, or pair a remote VPS node over QR/Ed25519.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13.5),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _startingLocalNode ? null : _startRealLocalNode,
                  icon: _startingLocalNode
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_circle_filled),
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
                  icon: const Icon(Icons.qr_code_2),
                  label: Text(t('ربط سيرفر بعيد (QR / Ed25519)',
                      'Pair Remote Node (QR / Ed25519)')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    final ramSeries = _overview.history.map((e) => e.rssMb).toList();
    final rpsSeries = _overview.history.map((e) => e.rps).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpiCard(
              t('السيرفرات النشطة', 'Live Servers'),
              '${_overview.liveServers}',
              '${_overview.totalWorkers} workers',
              const Color(0xFF10B981),
            ),
            _kpiCard(
              t('إجمالي الطلبات', 'Total Requests'),
              '${_overview.totalRequests}',
              '${_overview.requestsPerSec.toStringAsFixed(1)} req/s',
              const Color(0xFF38BDF8),
            ),
            _kpiCard(
              t('الذاكرة المستهلكة', 'Total RSS RAM'),
              '${_overview.totalRssMb.toStringAsFixed(1)} MB',
              '${_overview.activeConnections} active',
              const Color(0xFFA78BFA),
            ),
            _kpiCard(
              t('الكاش والحماية', 'Cache & Guards'),
              '${_overview.cacheHitRatePct.toStringAsFixed(1)}%',
              _overview.totalAlerts == 0
                  ? t('سليم 100%', '0 alerts')
                  : '429:${_overview.rateLimited429} / 503:${_overview.overloaded503 + _overview.memoryShed503}',
              _overview.totalAlerts == 0
                  ? const Color(0xFF34D399)
                  : const Color(0xFFF59E0B),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, constraints) {
            final twoCol = constraints.maxWidth >= 700;
            final c1 = _chartCard(
              t('الذاكرة الحية عبر الزمن (MB)', 'Live RSS Memory (MB)'),
              '${_overview.totalRssMb.toStringAsFixed(1)} MB',
              ramSeries,
              const Color(0xFF10B981),
            );
            final c2 = _chartCard(
              t('معدل الطلبات الحي (Req/s)', 'Live Requests/sec'),
              '${_overview.requestsPerSec.toStringAsFixed(1)} /s',
              rpsSeries,
              const Color(0xFF38BDF8),
            );
            return twoCol
                ? Row(
                    children: [
                      Expanded(child: c1),
                      const SizedBox(width: 12),
                      Expanded(child: c2),
                    ],
                  )
                : Column(children: [c1, const SizedBox(height: 12), c2]);
          },
        ),
      ],
    );
  }

  Widget _kpiCard(String title, String value, String sub, Color accent) {
    return SizedBox(
      width: 210,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(fontSize: 12, color: Colors.white60)),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(sub,
                  style:
                      const TextStyle(fontSize: 11.5, color: Colors.white54)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chartCard(
    String title,
    String latest,
    List<double> values,
    Color strokeColor,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(latest,
                    style: TextStyle(color: strokeColor, fontSize: 12.5)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: CustomPaint(
                painter: _SparklinePainter(values: values, color: strokeColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServersTab() {
    final node = _selectedNode!;
    if (_servers.isEmpty) {
      return Center(
        child: Text(
          t('لا توجد سيرفرات قدس مسجلة على هذه العقدة حالياً.',
              'No Quds Web servers on this node yet.'),
          style: const TextStyle(color: Colors.white60),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _servers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, idx) {
        final s = _servers[idx];
        final ramRatio = (s.maxMemoryMb > 0)
            ? (s.rssMb / s.maxMemoryMb).clamp(0.0, 1.0)
            : 0.0;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: s.running
                            ? const Color(0xFF10B981).withValues(alpha: 0.18)
                            : Colors.white10,
                      ),
                      child: Text(
                        s.running ? 'LIVE • PID ${s.pid}' : 'STOPPED',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: s.running
                              ? const Color(0xFF6EE7B7)
                              : Colors.white60,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${s.host}:${s.port}  (${s.mode})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      'Cache ${s.cacheVersion}',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white60),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.rootDir,
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
                if (s.running) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      Text('Req: ${s.totalRequests}',
                          style: const TextStyle(fontSize: 12)),
                      Text('Cache Hit: ${s.cacheHitPct.toStringAsFixed(1)}%',
                          style: const TextStyle(fontSize: 12)),
                      Text(
                          'RAM: ${s.rssMb} / ${s.maxMemoryMb == 0 ? "∞" : s.maxMemoryMb} MB',
                          style: const TextStyle(fontSize: 12)),
                      Text(
                          'Conn: ${s.activeConnections}/${s.maxConcurrentRequests}',
                          style: const TextStyle(fontSize: 12)),
                      Text('429/503: ${s.totalProtectionAlerts}',
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  if (s.maxMemoryMb > 0) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: ramRatio,
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (node.canAtLeast(QudsPanelRole.operator) &&
                        s.running) ...[
                      OutlinedButton.icon(
                        icon: const Icon(Icons.cached, size: 16),
                        label: Text(t('تحديث الكاش', 'Bump Cache')),
                        onPressed: () async {
                          try {
                            final v =
                                'v${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
                            await widget.apiClient
                                .bumpCache(node, s.targetId, v);
                            _snack(t('تم تحديث الكاش -> $v', 'Bumped -> $v'));
                            await _refreshNodeData();
                          } catch (e) {
                            _snack(e.toString(), isError: true);
                          }
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.restart_alt, size: 16),
                        label: Text(t('إعادة تشغيل', 'Restart')),
                        onPressed: () async {
                          try {
                            await widget.apiClient
                                .restartServer(node, s.targetId);
                            _snack(t('تمت إعادة التشغيل', 'Restarted'));
                            await _refreshNodeData();
                          } catch (e) {
                            _snack(e.toString(), isError: true);
                          }
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.stop_circle_outlined, size: 16),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFCA5A5),
                        ),
                        label: Text(t('إيقاف', 'Stop')),
                        onPressed: () async {
                          try {
                            await widget.apiClient.stopServer(node, s.targetId);
                            _snack(t('تم إيقاف السيرفر', 'Stopped'));
                            await _refreshNodeData();
                          } catch (e) {
                            _snack(e.toString(), isError: true);
                          }
                        },
                      ),
                    ],
                    if (node.canAtLeast(QudsPanelRole.operator) && !s.running)
                      FilledButton.icon(
                        icon: const Icon(Icons.play_arrow, size: 16),
                        label: Text(t('تشغيل', 'Start')),
                        onPressed: () async {
                          try {
                            await widget.apiClient.startServer(
                              node,
                              rootDir: s.rootDir,
                              port: s.port,
                              host: s.host,
                              mode: s.mode,
                              workers: s.workers,
                              production: s.production,
                            );
                            _snack(t('تم التشغيل', 'Started'));
                            await _refreshNodeData();
                          } catch (e) {
                            _snack(e.toString(), isError: true);
                          }
                        },
                      ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('systemd / Nginx'),
                      onPressed: () => _showTemplatesModal(s.targetId),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEnvTab() {
    final node = _selectedNode!;
    if (!node.canAtLeast(QudsPanelRole.admin)) {
      return Center(
        child: Text(
          t('تعديل ملف .env يتطلب صلاحية Admin.',
              'Admin role is required to manage .env.'),
          style: const TextStyle(color: Colors.white60),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    child: DropdownButtonFormField<String>(
                      initialValue:
                          _servers.any((s) => s.targetId == _envTarget)
                              ? _envTarget
                              : null,
                      items: [
                        for (final s in _servers)
                          DropdownMenuItem(
                            value: s.targetId,
                            child: Text(':${s.port} — ${s.rootDir}',
                                overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() => _envTarget = v);
                        _loadEnvForSelected();
                      },
                      decoration:
                          InputDecoration(labelText: t('الموقع', 'Site')),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _envEntries
                          .add(QudsEnvEntry(key: '', value: '', secret: false));
                    }),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(t('مفتاح جديد', 'Add Key')),
                  ),
                  FilledButton.icon(
                    onPressed: _envTarget == null
                        ? null
                        : () async {
                            final updates = <String, String>{};
                            for (final e in _envEntries) {
                              if (e.key.trim().isNotEmpty) {
                                updates[e.key.trim()] = e.value;
                              }
                            }
                            try {
                              final changed = await widget.apiClient
                                  .updateEnv(node, _envTarget!, updates);
                              _snack(t(
                                'تم حفظ .env وتطبيقه فوراً (${changed.length})',
                                'Hot-swapped .env (${changed.length} changes)',
                              ));
                              await _loadEnvForSelected();
                            } catch (e) {
                              _snack(e.toString(), isError: true);
                            }
                          },
                    icon: const Icon(Icons.save, size: 17),
                    label: Text(t('حفظ وتطبيق فوري', 'Save Hot-Swap')),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _envLoading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.separated(
                        itemCount: _envEntries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final entry = _envEntries[idx];
                          return Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  initialValue: entry.key,
                                  decoration: const InputDecoration(
                                      hintText: 'QUDS_WEB_...'),
                                  onChanged: (v) => entry.key = v,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  initialValue: entry.value,
                                  obscureText: entry.secret,
                                  decoration: InputDecoration(
                                    hintText:
                                        entry.secret ? '••••••••' : 'value',
                                  ),
                                  onChanged: (v) => entry.value = v,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Color(0xFFFCA5A5)),
                                onPressed: () =>
                                    setState(() => _envEntries.removeAt(idx)),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogsTab() {
    final liveServers = _servers.where((s) => s.running).toList();
    final filtered = _logFilter.isEmpty
        ? _logLines
        : _logLines
            .where((l) => l.toLowerCase().contains(_logFilter.toLowerCase()))
            .toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String>(
                      initialValue:
                          liveServers.any((s) => s.targetId == _logTarget)
                              ? _logTarget
                              : null,
                      items: [
                        for (final s in liveServers)
                          DropdownMenuItem(
                            value: s.targetId,
                            child: Text(':${s.port} (PID ${s.pid})'),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() => _logTarget = v);
                        _connectLogStream();
                      },
                      decoration:
                          InputDecoration(labelText: t('السيرفر', 'Server')),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search, size: 18),
                        hintText: t('بحث في السجلات...', 'Filter logs...'),
                      ),
                      onChanged: (v) => setState(() => _logFilter = v.trim()),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => setState(() => _logsPaused = !_logsPaused),
                    child: Text(_logsPaused
                        ? t('استئناف', 'Resume')
                        : t('إيقاف مؤقت', 'Pause')),
                  ),
                  OutlinedButton(
                    onPressed: () => setState(() => _logLines.clear()),
                    child: Text(t('مسح', 'Clear')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF060A12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final line = filtered[idx];
                      final color =
                          RegExp(r'(5\d\d|fatal|error)', caseSensitive: false)
                                  .hasMatch(line)
                              ? const Color(0xFFFCA5A5)
                              : RegExp(r'(429|503|warn)', caseSensitive: false)
                                      .hasMatch(line)
                                  ? const Color(0xFFFCD34D)
                                  : const Color(0xFF93C5FD);
                      return Text(
                        line,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: color,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecurityTab() {
    final node = _selectedNode!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.localNode.isRunning &&
            _selectedNode?.id == _localNodeId) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('لوحة الويب الحقيقية على هذا الجهاز (افتحها في Chrome)',
                        'Real On-Device Web Panel (Open in Chrome)'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    'URL: ${widget.localNode.panelUri}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Color(0xFF6EE7B7)),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    'User: ${widget.localNode.adminUsername}  |  Pass: ${widget.localNode.webAdminPassword ?? ''}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(t('نسخ رابط لوحة الويب', 'Copy Web Panel URL')),
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: '${widget.localNode.panelUri}'),
                      );
                      _snack(t('تم نسخ الرابط — الصقه في Chrome',
                          'Copied URL — paste in Chrome'));
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('هوية هذا الجهاز (Ed25519)',
                      'Local Paired Identity (Ed25519)'),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Text('Device ID: ${node.deviceId}',
                    style: const TextStyle(fontSize: 12.5)),
                Text('Fingerprint: ${node.fingerprint}',
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xFF6EE7B7))),
                Text('Role: ${node.role}',
                    style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFCA5A5),
                  ),
                  icon: const Icon(Icons.link_off, size: 17),
                  label: Text(
                      t('إزالة العقدة من هذا التطبيق', 'Remove Node from App')),
                  onPressed: () async {
                    final next = _nodes.where((n) => n.id != node.id).toList();
                    await widget.vault.saveNodes(next);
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
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      t('الأجهزة المربوطة بالسيرفر', 'Paired Devices on Node'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    IconButton(
                      onPressed: _loadSecurityTab,
                      icon: const Icon(Icons.refresh, size: 18),
                    ),
                  ],
                ),
                for (final d in _devices)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${d['name']} (${d['role']})'),
                    subtitle: Text(
                      'FP: ${d['fingerprint']} • ${d['revoked'] == true ? 'REVOKED' : (d['lastIp'] ?? '-')}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: d['revoked'] == true ||
                            !node.canAtLeast(QudsPanelRole.admin)
                        ? null
                        : TextButton(
                            onPressed: () async {
                              try {
                                await widget.apiClient
                                    .revokeDevice(node, '${d['id']}');
                                _snack(t('تم إلغاء الجهاز', 'Device revoked'));
                                await _loadSecurityTab();
                              } catch (e) {
                                _snack(e.toString(), isError: true);
                              }
                            },
                            child: Text(t('إلغاء', 'Revoke')),
                          ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('سجل التدقيق الأمني (Append-Only Audit Log)',
                      'Security Audit Trail'),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                for (final e in _auditEntries.take(25))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${e['ok'] == true ? '✓' : '✕'} [${e['timestampIso']}] ${e['event']} — ${e['actor']} (${e['role']}) @ ${e['ip']} ${e['target'] ?? ''}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFF090E19);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      bgPaint,
    );
    if (values.isEmpty) return;
    final maxVal = values.reduce((a, b) => a > b ? a : b);
    final ceiling = maxVal <= 0 ? 1.0 : maxVal;
    final pad = 10.0;
    final stepX =
        values.length > 1 ? (size.width - pad * 2) / (values.length - 1) : 0.0;

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = pad + i * stepX;
      final y =
          size.height - pad - ((values[i] / ceiling) * (size.height - pad * 2));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
