/// Quds Control v2.0 — Flagship Multi-Node Flutter Mobile & Desktop Control
/// Plane for `quds web panel` (`qweb panel`) + Real On-Device Quds Servers.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import 'models/panel_node.dart';
import 'services/local_embedded_node.dart';
import 'services/node_vault.dart';
import 'services/panel_api_client.dart';
import 'theme/quds_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: QudsColors.sidebar,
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

  int _tabIndex = 0;
  bool _loading = true;
  bool _startingLocalNode = false;
  bool _sendingTraffic = false;
  bool _sseConnected = false;
  String? _errorBanner;
  String? _localNodeId;
  double? _lastBurstAvgMs;

  QudsNodeOverview _overview = const QudsNodeOverview();
  List<QudsManagedServer> _servers = const [];
  List<String> _allowedRoots = const [];

  String? _envTarget;
  List<QudsEnvEntry> _envEntries = [];
  bool _envLoading = false;

  String? _logTarget;
  final List<String> _logLines = [];
  String _logFilter = '';
  bool _logsPaused = false;

  List<Map<String, Object?>> _devices = const [];
  List<Map<String, Object?>> _auditEntries = const [];

  StreamSubscription<QudsLiveTelemetryEvent>? _telemetrySub;
  StreamSubscription<String>? _logSub;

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
    _logSub?.cancel();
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
      final updated = [paired, ...filtered];
      setState(() {
        _localNodeId = paired.id;
        _nodes = updated;
        _startingLocalNode = false;
      });
      await _selectNode(paired);
      _snack(t(
        'تم تشغيل سيرفر قدس حقيقي على جهازك (${paired.baseUrl})',
        'Real on-device Quds Panel live at ${paired.baseUrl}',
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
      if (mounted) setState(() => _lastBurstAvgMs = avgMs);
      await _refreshNodeData();
      _snack(t(
        'تم إرسال $totalOk طلب HTTP حقيقي (${avgMs.toStringAsFixed(1)} ms/طلب)',
        'Sent $totalOk real HTTP requests (${avgMs.toStringAsFixed(1)} ms/req)',
      ));
    } finally {
      if (mounted) setState(() => _sendingTraffic = false);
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

  void _onTabChanged(int index) {
    setState(() => _tabIndex = index);
    if (index == 2) _loadEnvForSelected();
    if (index == 3) _connectLogStream();
    if (index == 4) _loadSecurityTab();
  }

  // -------------------------------------------------------------------------
  // Sheets & Dialogs (Node Switcher, QR Pairing, Deploy Site, Templates)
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
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: QudsColors.borderGlow,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t('العقد والسيرفرات المربوطة', 'Paired Panel Nodes'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      widget.onToggleLang();
                    },
                    icon: const Icon(Icons.language, size: 17),
                    label: Text(widget.isArabic ? 'English' : 'العربية'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final n in _nodes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildNodeTile(n, onTap: () {
                    Navigator.of(ctx).pop();
                    _selectNode(n);
                  }),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (!widget.localNode.isRunning) ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _startRealLocalNode();
                        },
                        icon: const Icon(Icons.play_circle_filled, size: 18),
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
                      icon: const Icon(Icons.qr_code_2, size: 18),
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
          title: Row(
            children: [
              const Icon(Icons.qr_code_2, color: QudsColors.emerald),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t('ربط سيرفر قدس جديد (QR / Ed25519)',
                      'Pair Quds Panel Node (QR / Ed25519)'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t(
                      'الصق حمولة QR من لوحة الويب أو أدخل العنوان ورمز الربط المؤقت (90 ثانية). يتم توليد مفتاح Ed25519 محلياً دون إرسال كلمة مرور.',
                      'Paste QR JSON from the web panel or enter URL + 90s pairing code. An Ed25519 keypair is generated locally.',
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
                      labelText: t('بصمة شهادة TLS SHA-256 (اختياري)',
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
              icon: const Icon(Icons.verified_user, size: 18),
              label: Text(busy
                  ? t('جاري الربط...', 'Pairing...')
                  : t('ربط آمن', 'Pair')),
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
            MediaQuery.of(ctx).viewInsets.bottom + 22,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: QudsColors.borderGlow,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                t('تشغيل موقع قدس جديد', 'Deploy / Start Quds Site'),
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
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
              DropdownButtonFormField<String>(
                initialValue: mode,
                items: const [
                  DropdownMenuItem(
                      value: 'full', child: Text('Full Web + API')),
                  DropdownMenuItem(value: 'api', child: Text('API Only')),
                ],
                onChanged: (v) => setLocal(() => mode = v ?? 'full'),
                decoration: InputDecoration(labelText: t('الوضع', 'Mode')),
              ),
              SwitchListTile(
                value: production,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t('وضع الإنتاج (Gzip + ترويسات الأمان)', 'Production Mode'),
                  style: const TextStyle(fontSize: 13),
                ),
                onChanged: (v) => setLocal(() => production = v),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.rocket_launch, size: 18),
                label: Text(t('تشغيل الموقع الآن', 'Start Server')),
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

  Future<void> _showTemplatesModal(String target) async {
    final node = _selectedNode;
    if (node == null) return;
    try {
      final tpls = await widget.apiClient.fetchDeployTemplates(node, target);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: QudsColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                t('قوالب النشر الإنتاجي (systemd • Caddy • Nginx)',
                    'Production Templates'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              for (final entry in tpls.entries) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    QudsStatusPill(
                      label: entry.key.toUpperCase(),
                      color: QudsColors.cyan,
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: Text(t('نسخ', 'Copy')),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: entry.value));
                        _snack(t('تم النسخ', 'Copied'));
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: QudsColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: QudsColors.border),
                  ),
                  child: SelectableText(
                    entry.value,
                    textDirection: TextDirection.ltr,
                    style: qudsMonoStyle(
                        size: 11.5, color: QudsColors.emeraldSoft),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  // -------------------------------------------------------------------------
  // Main Scaffold
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 880;
    final navItems = [
      (Icons.space_dashboard_rounded, t('القيادة', 'Overview')),
      (Icons.dns_rounded, t('السيرفرات', 'Servers')),
      (Icons.tune_rounded, t('.env الحي', 'Live .env')),
      (Icons.terminal_rounded, t('السجلات', 'Logs')),
      (Icons.shield_rounded, t('الأمان', 'Security')),
    ];

    return Scaffold(
      appBar: isWide || _selectedNode == null ? null : _buildMobileAppBar(),
      floatingActionButton: _selectedNode != null &&
              _tabIndex == 1 &&
              _selectedNode!.canAtLeast(QudsPanelRole.operator)
          ? FloatingActionButton.extended(
              backgroundColor: QudsColors.emerald,
              foregroundColor: const Color(0xFF04130D),
              onPressed: _openDeployDialog,
              icon: const Icon(Icons.rocket_launch_rounded),
              label: Text(
                t('تشغيل موقع', 'Deploy'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                if (isWide)
                  SizedBox(width: 276, child: _buildSidebar(navItems)),
                Expanded(
                  child: _selectedNode == null
                      ? _buildEmptyOnboarding(isWide: isWide)
                      : Column(
                          children: [
                            if (isWide) _buildDesktopTopbar(),
                            if (_errorBanner != null)
                              Container(
                                width: double.infinity,
                                color: QudsColors.coral.withValues(alpha: 0.16),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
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
          : _buildDockedMobileNav(navItems),
    );
  }

  PreferredSizeWidget _buildMobileAppBar() {
    final node = _selectedNode!;
    return AppBar(
      toolbarHeight: 64,
      backgroundColor: QudsColors.sidebar,
      shape: const Border(bottom: BorderSide(color: QudsColors.border)),
      titleSpacing: 14,
      title: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _openNodeSwitcherSheet,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              const QudsBrandIcon(size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            node.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 18, color: QudsColors.textSecondary),
                      ],
                    ),
                    Row(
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
                              ? t('بث حي SSE • Ed25519', 'SSE Live • Ed25519')
                              : t('إعادة الاتصال...', 'Reconnecting...'),
                          style: TextStyle(
                            fontSize: 11,
                            color: _sseConnected
                                ? QudsColors.emeraldSoft
                                : QudsColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (_isSelectedLocal)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: IconButton.filledTonal(
              style: IconButton.styleFrom(
                backgroundColor: QudsColors.amber.withValues(alpha: 0.16),
                foregroundColor: QudsColors.amber,
              ),
              tooltip: t('إرسال 20 طلب HTTP حقيقي', 'Send 20 Real HTTP Reqs'),
              onPressed: _sendingTraffic ? null : _sendRealTrafficBurst,
              icon: _sendingTraffic
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bolt_rounded, size: 20),
            ),
          ),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: IconButton(
            tooltip: t('تحديث', 'Refresh'),
            onPressed: _refreshNodeData,
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
        ),
      ],
    );
  }

  Widget _buildDockedMobileNav(List<(IconData, String)> items) {
    return Container(
      decoration: const BoxDecoration(
        color: QudsColors.sidebar,
        border: Border(top: BorderSide(color: QudsColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _onTabChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: _tabIndex == i
                            ? QudsColors.emerald.withValues(alpha: 0.16)
                            : Colors.transparent,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            items[i].$1,
                            size: 21,
                            color: _tabIndex == i
                                ? QudsColors.emeraldSoft
                                : QudsColors.textMuted,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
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

  Widget _buildNodeTile(QudsControlNode n, {required VoidCallback onTap}) {
    final selected = _selectedNode?.id == n.id;
    final healthy = _nodeHealth[n.id];
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? QudsColors.emerald.withValues(alpha: 0.14)
              : QudsColors.bg,
          border: Border.all(
            color: selected
                ? QudsColors.emerald.withValues(alpha: 0.55)
                : QudsColors.border,
          ),
        ),
        child: Row(
          children: [
            QudsPulseDot(
              color: healthy == true
                  ? QudsColors.emerald
                  : healthy == false
                      ? QudsColors.coral
                      : QudsColors.amber,
              size: 8,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  Text(
                    '${n.role.toUpperCase()} • ${n.fingerprint.substring(0, 8)}',
                    style: qudsMonoStyle(
                        size: 10.5, color: QudsColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded,
                  size: 18, color: QudsColors.emerald),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(List<(IconData, String)> navItems) {
    return Material(
      color: QudsColors.sidebar,
      child: Container(
        decoration: const BoxDecoration(
          border: BorderDirectional(end: BorderSide(color: QudsColors.border)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const QudsBrandIcon(size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Quds Control',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      Text(
                        t('إدارة سيرفرات قدس', 'Multi-Node Control'),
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
                      color: QudsColors.textMuted,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('ربط سيرفر بعيد', 'Pair Remote Node'),
                  onPressed: _openPairDialog,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 175),
              child: _nodes.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        t('لا توجد عقد مربوطة بعد', 'No paired nodes yet'),
                        style: const TextStyle(
                            fontSize: 12, color: QudsColors.textMuted),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _nodes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) => _buildNodeTile(
                        _nodes[idx],
                        onTap: () => _selectNode(_nodes[idx]),
                      ),
                    ),
            ),
            const Divider(height: 24),
            for (var i = 0; i < navItems.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  selected: _tabIndex == i,
                  selectedTileColor: QudsColors.emerald.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  leading: Icon(
                    navItems[i].$1,
                    size: 20,
                    color: _tabIndex == i
                        ? QudsColors.emeraldSoft
                        : QudsColors.textSecondary,
                  ),
                  title: Text(
                    navItems[i].$2,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          _tabIndex == i ? FontWeight.w700 : FontWeight.w500,
                      color: _tabIndex == i
                          ? QudsColors.emeraldSoft
                          : QudsColors.textPrimary,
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
        color: QudsColors.sidebar,
        border: Border(bottom: BorderSide(color: QudsColors.border)),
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
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    QudsStatusPill(
                      label: _sseConnected
                          ? t('بث حي SSE متصل', 'SSE Connected')
                          : t('إعادة الاتصال...', 'Reconnecting'),
                      color:
                          _sseConnected ? QudsColors.emerald : QudsColors.amber,
                      pulsing: _sseConnected,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        node.baseUrl,
                        overflow: TextOverflow.ellipsis,
                        style: qudsMonoStyle(
                            size: 12, color: QudsColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_isSelectedLocal) ...[
            OutlinedButton.icon(
              onPressed: _sendingTraffic ? null : _sendRealTrafficBurst,
              icon: const Icon(Icons.bolt_rounded,
                  size: 18, color: QudsColors.amber),
              label: Text(_sendingTraffic
                  ? t('جاري الإرسال...', 'Sending...')
                  : t('20 طلب HTTP حقيقي', '20 Real HTTP Reqs')),
            ),
            const SizedBox(width: 10),
          ],
          OutlinedButton.icon(
            onPressed: _refreshNodeData,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(t('تحديث', 'Refresh')),
          ),
          const SizedBox(width: 10),
          if (node.canAtLeast(QudsPanelRole.operator))
            FilledButton.icon(
              onPressed: _openDeployDialog,
              icon: const Icon(Icons.rocket_launch_rounded, size: 18),
              label: Text(t('تشغيل موقع', 'Deploy Site')),
            ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Hero Onboarding Screen
  // -------------------------------------------------------------------------

  Widget _buildEmptyOnboarding({required bool isWide}) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.55),
          radius: 1.15,
          colors: [Color(0xFF0E2534), QudsColors.bg],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            if (!isWide)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        QudsBrandIcon(size: 32),
                        SizedBox(width: 8),
                        Text(
                          'Quds Control',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ],
                    ),
                    TextButton.icon(
                      onPressed: widget.onToggleLang,
                      icon: const Icon(Icons.language, size: 16),
                      label: Text(widget.isArabic ? 'English' : 'العربية'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: QudsGlassCard(
                      padding: const EdgeInsets.all(26),
                      borderColor: QudsColors.emerald.withValues(alpha: 0.35),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: QudsBrandIcon(size: 86, glow: true),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            t('مرحباً في Quds Control',
                                'Welcome to Quds Control'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            t(
                              'مركز قيادة محصّن لإدارة سيرفرات قدس العاملة على جهازك أو على السحابة بربط Ed25519 بدون كلمة مرور وبث حي SSE.',
                              'Hardened zero-password control cockpit for Quds Web servers — on-device or multi-node VPS over Ed25519 + SSE.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: QudsColors.textSecondary,
                              fontSize: 13.5,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              QudsStatusPill(
                                label: 'Ed25519',
                                color: QudsColors.emerald,
                                icon: Icons.verified_user_rounded,
                              ),
                              QudsStatusPill(
                                label: 'SSE Live',
                                color: QudsColors.cyan,
                                icon: Icons.bolt_rounded,
                              ),
                              QudsStatusPill(
                                label: 'Hot-Swap .env',
                                color: QudsColors.violet,
                                icon: Icons.tune_rounded,
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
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
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 1: Overview Cockpit
  // -------------------------------------------------------------------------

  Widget _buildOverviewTab() {
    final ramSeries = _overview.history.map((e) => e.rssMb).toList();
    final rpsSeries = _overview.history.map((e) => e.rps).toList();
    final healthy = _overview.totalAlerts == 0;

    return RefreshIndicator(
      onRefresh: _refreshNodeData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // Executive Live Hero Banner
          QudsGlassCard(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                QudsColors.emerald.withValues(alpha: 0.16),
                QudsColors.surface,
              ],
            ),
            borderColor: QudsColors.emerald.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    QudsStatusPill(
                      label: healthy
                          ? t('الحالة ممتازة', 'All Systems Healthy')
                          : t('تنبيهات حماية نشطة', 'Guard Alerts Active'),
                      color: healthy ? QudsColors.emerald : QudsColors.amber,
                      pulsing: true,
                    ),
                    const Spacer(),
                    if (_lastBurstAvgMs != null)
                      QudsStatusPill(
                        label: '${_lastBurstAvgMs!.toStringAsFixed(1)} ms',
                        color: QudsColors.cyan,
                        icon: Icons.speed_rounded,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  t(
                    '${_overview.liveServers} سيرفر قدس يعمل فعلياً الآن',
                    '${_overview.liveServers} Live Quds Servers Running',
                  ),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  t(
                    'التواصل مؤمّن بتوقيع Ed25519 • ذاكرة حية ${_overview.totalRssMb.toStringAsFixed(1)} MB • ${_overview.totalRequests} طلب معالج',
                    'Ed25519 signed • ${_overview.totalRssMb.toStringAsFixed(1)} MB RSS • ${_overview.totalRequests} requests served',
                  ),
                  style: const TextStyle(
                      fontSize: 12.5, color: QudsColors.textSecondary),
                ),
                if (_isSelectedLocal) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              _sendingTraffic ? null : _sendRealTrafficBurst,
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: Text(_sendingTraffic
                              ? t('جاري الاختبار...', 'Testing...')
                              : t('اختبار 20 طلب HTTP حقيقي',
                                  'Send 20 Real HTTP Requests')),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Responsive 2x2 (mobile) / 4x1 (desktop) KPI Grid
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth >= 720 ? 4 : 2;
              return GridView.count(
                crossAxisCount: cols,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: c.maxWidth >= 720 ? 1.45 : 1.32,
                children: [
                  _kpiTile(
                    icon: Icons.dns_rounded,
                    color: QudsColors.emerald,
                    label: t('السيرفرات', 'Live Sites'),
                    value: '${_overview.liveServers}',
                    sub: '${_overview.totalWorkers} workers',
                  ),
                  _kpiTile(
                    icon: Icons.swap_vert_rounded,
                    color: QudsColors.cyan,
                    label: t('الطلبات', 'Requests'),
                    value: '${_overview.totalRequests}',
                    sub: '${_overview.requestsPerSec.toStringAsFixed(1)} req/s',
                  ),
                  _kpiTile(
                    icon: Icons.memory_rounded,
                    color: QudsColors.violet,
                    label: t('الذاكرة RSS', 'RSS RAM'),
                    value: '${_overview.totalRssMb.toStringAsFixed(0)} MB',
                    sub: '${_overview.activeConnections} active',
                  ),
                  _kpiTile(
                    icon: Icons.bolt_rounded,
                    color: healthy ? QudsColors.emeraldSoft : QudsColors.amber,
                    label: t('إصابة الكاش', 'Cache Hit'),
                    value: '${_overview.cacheHitRatePct.toStringAsFixed(0)}%',
                    sub: '429/503: ${_overview.totalAlerts}',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // Smooth Area Sparklines
          LayoutBuilder(
            builder: (_, c) {
              final sideBySide = c.maxWidth >= 720;
              final ramCard = _chartCard(
                title:
                    t('الذاكرة الحية عبر الزمن (MB)', 'Live RSS Memory (MB)'),
                latest: '${_overview.totalRssMb.toStringAsFixed(1)} MB',
                series: ramSeries,
                color: QudsColors.emerald,
              );
              final rpsCard = _chartCard(
                title: t('معدل الطلبات الحي (Req/s)', 'Live Requests/sec'),
                latest: '${_overview.requestsPerSec.toStringAsFixed(1)} /s',
                series: rpsSeries,
                color: QudsColors.cyan,
              );
              return sideBySide
                  ? Row(
                      children: [
                        Expanded(child: ramCard),
                        const SizedBox(width: 12),
                        Expanded(child: rpsCard),
                      ],
                    )
                  : Column(
                      children: [ramCard, const SizedBox(height: 12), rpsCard]);
            },
          ),
        ],
      ),
    );
  }

  Widget _kpiTile({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    required String sub,
  }) {
    return QudsGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: QudsColors.textSecondary),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: qudsMonoStyle(size: 11, color: QudsColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _chartCard({
    required String title,
    required String latest,
    required List<double> series,
    required Color color,
  }) {
    return QudsGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700)),
              Text(latest,
                  style: qudsMonoStyle(
                      size: 12.5, color: color, weight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          QudsAreaSparkline(values: series, color: color),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 2: Flagship Server Control Cards
  // -------------------------------------------------------------------------

  Widget _buildServersTab() {
    final node = _selectedNode!;
    if (_servers.isEmpty) {
      return Center(
        child: Text(
          t('لا توجد سيرفرات مسجلة على هذه العقدة حالياً.',
              'No Quds servers on this node yet.'),
          style: const TextStyle(color: QudsColors.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshNodeData,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
        itemCount: _servers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, idx) {
          final s = _servers[idx];
          final folderName = s.rootDir
                  .split(RegExp(r'[/\\]'))
                  .where((p) => p.isNotEmpty)
                  .lastOrNull ??
              'site';
          final ramRatio = (s.maxMemoryMb > 0)
              ? (s.rssMb / s.maxMemoryMb).clamp(0.0, 1.0)
              : 0.0;
          final ramColor = ramRatio > 0.85
              ? QudsColors.coral
              : ramRatio > 0.65
                  ? QudsColors.amber
                  : QudsColors.emerald;

          return QudsGlassCard(
            borderColor: s.running
                ? QudsColors.emerald.withValues(alpha: 0.30)
                : QudsColors.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: QudsColors.bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: QudsColors.borderGlow),
                      ),
                      child: Text(
                        ':${s.port}',
                        style: qudsMonoStyle(
                          size: 14,
                          color: QudsColors.cyan,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            folderName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${s.mode == 'apiOnly' ? 'REST API' : 'Full Web + API'} • Cache ${s.cacheVersion}',
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: QudsColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    QudsStatusPill(
                      label: s.running ? 'LIVE' : 'STOPPED',
                      color:
                          s.running ? QudsColors.emerald : QudsColors.textMuted,
                      pulsing: s.running,
                    ),
                  ],
                ),
                if (s.running) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: QudsColors.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: QudsColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _miniMetric(
                                t('الطلبات', 'Reqs'), '${s.totalRequests}'),
                            _miniMetric(t('إصابة الكاش', 'Cache'),
                                '${s.cacheHitPct.toStringAsFixed(0)}%'),
                            _miniMetric('PID', '${s.pid}'),
                            _miniMetric(
                                '429/503', '${s.totalProtectionAlerts}'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              t('استهلاك الذاكرة (RSS)', 'Memory (RSS)'),
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: QudsColors.textSecondary),
                            ),
                            Text(
                              '${s.rssMb.toStringAsFixed(1)} / ${s.maxMemoryMb == 0 ? "∞" : s.maxMemoryMb} MB',
                              style: qudsMonoStyle(size: 11, color: ramColor),
                            ),
                          ],
                        ),
                        if (s.maxMemoryMb > 0) ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: ramRatio,
                              minHeight: 6,
                              backgroundColor: QudsColors.surfaceElevated,
                              valueColor: AlwaysStoppedAnimation(ramColor),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (node.canAtLeast(QudsPanelRole.operator) &&
                        s.running) ...[
                      _actionChip(
                        icon: Icons.cached_rounded,
                        label: t('تحديث الكاش', 'Bump Cache'),
                        color: QudsColors.cyan,
                        onTap: () async {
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
                      _actionChip(
                        icon: Icons.restart_alt_rounded,
                        label: t('إعادة تشغيل', 'Restart'),
                        color: QudsColors.textPrimary,
                        onTap: () async {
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
                      _actionChip(
                        icon: Icons.stop_circle_outlined,
                        label: t('إيقاف', 'Stop'),
                        color: QudsColors.coral,
                        onTap: () async {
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
                      _actionChip(
                        icon: Icons.play_arrow_rounded,
                        label: t('تشغيل الآن', 'Start'),
                        color: QudsColors.emerald,
                        filled: true,
                        onTap: () async {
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
                    if (s.running)
                      _actionChip(
                        icon: Icons.terminal_rounded,
                        label: t('السجلات', 'Logs'),
                        color: QudsColors.violet,
                        onTap: () {
                          setState(() => _logTarget = s.targetId);
                          _onTabChanged(3);
                        },
                      ),
                    _actionChip(
                      icon: Icons.description_outlined,
                      label: 'Nginx/systemd',
                      color: QudsColors.textSecondary,
                      onTap: () => _showTemplatesModal(s.targetId),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _miniMetric(String label, String value) => Column(
        children: [
          Text(value,
              style: qudsMonoStyle(
                  size: 13,
                  color: QudsColors.textPrimary,
                  weight: FontWeight.w700)),
          Text(label,
              style:
                  const TextStyle(fontSize: 10.5, color: QudsColors.textMuted)),
        ],
      );

  Widget _actionChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: filled ? color : color.withValues(alpha: 0.11),
          border: Border.all(
            color: filled ? color : color.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 15, color: filled ? const Color(0xFF04130D) : color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: filled ? const Color(0xFF04130D) : color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 3: Live .env Hot-Swap Studio
  // -------------------------------------------------------------------------

  Widget _buildEnvTab() {
    final node = _selectedNode!;
    if (!node.canAtLeast(QudsPanelRole.admin)) {
      return Center(
        child: Text(
          t('تعديل ملف .env يتطلب صلاحية Admin.',
              'Admin role is required to manage .env.'),
          style: const TextStyle(color: QudsColors.textSecondary),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final s in _servers)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(':${s.port}'),
                            selected: _envTarget == s.targetId,
                            selectedColor:
                                QudsColors.emerald.withValues(alpha: 0.22),
                            onSelected: (_) {
                              setState(() => _envTarget = s.targetId);
                              _loadEnvForSelected();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton.outlined(
                tooltip: t('إضافة مفتاح', 'Add Key'),
                onPressed: () => setState(() {
                  _envEntries
                      .add(QudsEnvEntry(key: '', value: '', secret: false));
                }),
                icon: const Icon(Icons.add_rounded, size: 20),
              ),
            ],
          ),
        ),
        Expanded(
          child: _envLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  itemCount: _envEntries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final entry = _envEntries[idx];
                    return QudsGlassCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (entry.secret)
                                Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(end: 8),
                                  child: QudsStatusPill(
                                    label: t('سر محمي', 'Write-Only'),
                                    color: QudsColors.amber,
                                    icon: Icons.lock_rounded,
                                  ),
                                ),
                              Expanded(
                                child: TextFormField(
                                  key: ValueKey('k_${_envTarget}_$idx'),
                                  initialValue: entry.key,
                                  style: qudsMonoStyle(
                                      size: 12.5, weight: FontWeight.w600),
                                  decoration: const InputDecoration(
                                      hintText: 'QUDS_WEB_...'),
                                  onChanged: (v) => entry.key = v,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: QudsColors.coral, size: 20),
                                onPressed: () =>
                                    setState(() => _envEntries.removeAt(idx)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            key: ValueKey('v_${_envTarget}_$idx'),
                            initialValue: entry.value,
                            obscureText: entry.secret,
                            style: qudsMonoStyle(
                                size: 12.5, color: QudsColors.emeraldSoft),
                            decoration: InputDecoration(
                              hintText: entry.secret
                                  ? '•••••••• (write-only)'
                                  : 'value',
                            ),
                            onChanged: (v) => entry.value = v,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: QudsColors.sidebar,
            border: Border(top: BorderSide(color: QudsColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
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
                              'تم حفظ .env وتطبيقه فورياً (${changed.length} تعديل)',
                              'Hot-swapped .env (${changed.length} changes)',
                            ));
                            await _loadEnvForSelected();
                          } catch (e) {
                            _snack(e.toString(), isError: true);
                          }
                        },
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                      t('حفظ وتطبيق فوري (Hot-Swap)', 'Save Live Hot-Swap')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 4: Authentic Live SSE Log Terminal
  // -------------------------------------------------------------------------

  Widget _buildLogsTab() {
    final liveServers = _servers.where((s) => s.running).toList();
    final filtered = _logFilter.isEmpty
        ? _logLines
        : _logLines
            .where((l) => l.toLowerCase().contains(_logFilter.toLowerCase()))
            .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final s in liveServers)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(':${s.port}'),
                            selected: _logTarget == s.targetId,
                            selectedColor:
                                QudsColors.cyan.withValues(alpha: 0.22),
                            onSelected: (_) {
                              setState(() => _logTarget = s.targetId);
                              _connectLogStream();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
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
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              hintText: t('فلترة السجلات (مثلاً 200 أو 503)...',
                  'Filter live logs (e.g. 200, 503)...'),
            ),
            onChanged: (v) => setState(() => _logFilter = v.trim()),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF050810),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: QudsColors.border),
              ),
              child: Column(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: const BoxDecoration(
                      color: QudsColors.surface,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(15)),
                      border:
                          Border(bottom: BorderSide(color: QudsColors.border)),
                    ),
                    child: Row(
                      children: [
                        _termDot(QudsColors.coral),
                        const SizedBox(width: 6),
                        _termDot(QudsColors.amber),
                        const SizedBox(width: 6),
                        _termDot(QudsColors.emerald),
                        const SizedBox(width: 12),
                        Text(
                          'SSE STREAM  •  :${_logTarget ?? '-'}',
                          style: qudsMonoStyle(
                              size: 11, color: QudsColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              t('بانتظار تدفّق السجلات الحية...',
                                  'Waiting for live log lines...'),
                              style: const TextStyle(
                                  color: QudsColors.textMuted, fontSize: 12.5),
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
                                  : RegExp(r'(429|503|warn)',
                                              caseSensitive: false)
                                          .hasMatch(line)
                                      ? QudsColors.amber
                                      : RegExp(r'\b200\b').hasMatch(line)
                                          ? QudsColors.emeraldSoft
                                          : QudsColors.cyan;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  line,
                                  textDirection: TextDirection.ltr,
                                  style:
                                      qudsMonoStyle(size: 11.5, color: color),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _termDot(Color c) => Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(shape: BoxShape.circle, color: c),
      );

  // -------------------------------------------------------------------------
  // TAB 5: Security Vault & Audit Timeline
  // -------------------------------------------------------------------------

  Widget _buildSecurityTab() {
    final node = _selectedNode!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (_isSelectedLocal) ...[
          QudsGlassCard(
            borderColor: QudsColors.cyan.withValues(alpha: 0.45),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                QudsColors.cyan.withValues(alpha: 0.14),
                QudsColors.surface,
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.public_rounded,
                        color: QudsColors.cyan, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t('لوحة الويب الحقيقية على هاتفك (افتحها في Chrome)',
                            'Real On-Device Web Panel (Open in Chrome)'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: QudsColors.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: QudsColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        '${widget.localNode.panelUri}',
                        textDirection: TextDirection.ltr,
                        style: qudsMonoStyle(
                            size: 13,
                            color: QudsColors.emeraldSoft,
                            weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        'User: ${widget.localNode.adminUsername}   |   Pass: ${widget.localNode.webAdminPassword ?? ''}',
                        textDirection: TextDirection.ltr,
                        style: qudsMonoStyle(
                            size: 11.5, color: QudsColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(t('نسخ رابط لوحة الويب', 'Copy Panel URL')),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: '${widget.localNode.panelUri}'),
                    );
                    _snack(t('تم نسخ الرابط — افتحه في Chrome',
                        'Copied — open in Chrome'));
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Ed25519 Cryptographic Identity Card
        QudsGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_user_rounded,
                      color: QudsColors.emerald, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t('هوية التوقيع الرقمي (Ed25519)',
                          'Ed25519 Cryptographic Identity'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14.5),
                    ),
                  ),
                  QudsStatusPill(
                    label: node.role.toUpperCase(),
                    color: QudsColors.emerald,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text('Device ID: ${node.deviceId}',
                  style: qudsMonoStyle(
                      size: 11.5, color: QudsColors.textSecondary)),
              const SizedBox(height: 4),
              Text('Fingerprint: ${node.fingerprint}',
                  style: qudsMonoStyle(
                      size: 12,
                      color: QudsColors.emeraldSoft,
                      weight: FontWeight.w600)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: QudsColors.coral,
                  side: BorderSide(
                      color: QudsColors.coral.withValues(alpha: 0.45)),
                ),
                icon: const Icon(Icons.link_off_rounded, size: 17),
                label: Text(t('فصل هذه العقدة', 'Disconnect Node')),
                onPressed: () async {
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
        ),
        const SizedBox(height: 12),

        // Paired Devices
        QudsGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t('الأجهزة المربوطة بالعقدة', 'Paired Devices'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  IconButton(
                    onPressed: _loadSecurityTab,
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ],
              ),
              for (final d in _devices)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: QudsColors.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: QudsColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.devices_rounded,
                          size: 20, color: QudsColors.cyan),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${d['name']} (${d['role']})',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            Text(
                              'FP: ${d['fingerprint']} • ${d['revoked'] == true ? 'REVOKED' : (d['lastIp'] ?? '-')}',
                              style: qudsMonoStyle(
                                  size: 10.5, color: QudsColors.textMuted),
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
        ),
        const SizedBox(height: 12),

        // Structured Timeline Audit Log
        QudsGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('سجل التدقيق الأمني (Append-Only)', 'Security Audit Log'),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              const SizedBox(height: 10),
              for (final e in _auditEntries.take(25))
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: QudsColors.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      right: BorderSide(
                        color: e['ok'] == true
                            ? QudsColors.emerald
                            : QudsColors.coral,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${e['event']}',
                            style: qudsMonoStyle(
                              size: 12,
                              color: e['ok'] == true
                                  ? QudsColors.emeraldSoft
                                  : QudsColors.coral,
                              weight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${e['timestampIso']}'
                                .replaceFirst('T', ' ')
                                .split('.')
                                .first,
                            style: qudsMonoStyle(
                                size: 10, color: QudsColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${e['actor']} (${e['role']}) • ${e['ip']} ${e['target'] ?? ''} ${e['detail'] ?? ''}',
                        style: const TextStyle(
                            fontSize: 11.5, color: QudsColors.textSecondary),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
