/// Quds Web Control v3.1 — Clean Master-Detail Multi-Node Control Plane for
/// `quds web panel` (`qweb panel`) Remote Servers.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import 'models/panel_node.dart';
import 'pages/apphost_tab.dart';
import 'pages/server_detail_page.dart';
import 'services/browser_launcher.dart';
import 'services/local_panel_controller.dart';
import 'services/node_vault.dart';
import 'services/panel_api_client.dart';
import 'theme/quds_theme.dart';
import 'widgets/local_panel_widgets.dart';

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
    this.localPanel,
  })  : vault = vault ?? QudsNodeVault(),
        apiClient = apiClient ?? QudsPanelApiClient();

  final QudsNodeVault vault;
  final QudsPanelApiClient apiClient;
  final QudsLocalPanelController? localPanel;

  @override
  State<QudsControlApp> createState() => _QudsControlAppState();
}

class _QudsControlAppState extends State<QudsControlApp> {
  bool _isArabic = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quds Web Control',
      debugShowCheckedModeBanner: false,
      theme: buildQudsControlTheme(),
      builder: (context, child) => Directionality(
        textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: QudsControlHome(
        vault: widget.vault,
        apiClient: widget.apiClient,
        localPanel: widget.localPanel,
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
    this.localPanel,
    required this.isArabic,
    required this.onToggleLang,
  });

  final QudsNodeVault vault;
  final QudsPanelApiClient apiClient;
  final QudsLocalPanelController? localPanel;
  final bool isArabic;
  final VoidCallback onToggleLang;

  @override
  State<QudsControlHome> createState() => _QudsControlHomeState();
}

class _QudsControlHomeState extends State<QudsControlHome> {
  late final QudsLocalPanelController _localPanel;
  late final bool _ownsLocalPanel;
  List<QudsControlNode> _nodes = [];
  QudsControlNode? _selectedNode;
  final Map<String, bool> _nodeHealth = {};

  int _tabIndex = 0; // 0: Home, 1: Servers, 2: Security
  int _chartMetric = 0; // 0: RAM MB, 1: Req/s
  bool _loading = true;
  bool _sseConnected = false;
  String? _errorBanner;

  QudsNodeOverview _overview = const QudsNodeOverview();
  List<QudsManagedServer> _servers = const [];
  List<String> _allowedRoots = const [];

  List<Map<String, Object?>> _devices = const [];
  List<Map<String, Object?>> _auditEntries = const [];

  StreamSubscription<QudsLiveTelemetryEvent>? _telemetrySub;

  String t(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _ownsLocalPanel = widget.localPanel == null;
    _localPanel = widget.localPanel ?? QudsLocalPanelController();
    _boot();
  }

  @override
  void dispose() {
    _telemetrySub?.cancel();
    if (_ownsLocalPanel) {
      _localPanel.dispose();
    }
    super.dispose();
  }

  Future<void> _boot() async {
    unawaited(_localPanel.initialize());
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

  Future<void> _startLocalPanel({QudsLocalPanelConfig? overrideConfig}) async {
    try {
      final paired = await _localPanel.start(
        overrideConfig: overrideConfig,
        apiClient: widget.apiClient,
        autoPairLocalAdmin: true,
      );
      if (!mounted) return;
      if (paired != null) {
        final updated = [
          paired,
          ..._nodes.where(
            (n) =>
                n.baseUrl != paired.baseUrl &&
                !n.label.startsWith('Local Panel ('),
          ),
        ];
        await widget.vault.saveNodes(updated);
        if (!mounted) return;
        setState(() {
          _nodes = updated;
          _nodeHealth[paired.id] = true;
        });
        await _selectNode(paired);
      }
      _snack(
        t('تم تشغيل لوحة التحكم المحلية على المنفذ ${_localPanel.server?.boundPort ?? _localPanel.config.port}',
            'Local panel started on port ${_localPanel.server?.boundPort ?? _localPanel.config.port}'),
      );
    } catch (e) {
      if (!mounted) return;
      _snack('$e'.replaceFirst('Bad state: ', ''), isError: true);
    }
  }

  Future<void> _stopLocalPanel() async {
    await _localPanel.stop();
    if (!mounted) return;
    _snack(t('تم إيقاف لوحة التحكم المحلية', 'Local panel stopped'));
    _probeAllNodes();
  }

  Future<void> _openLocalPanelSettings() async {
    final nextCfg = await showLocalPanelConfigDialog(
      context: context,
      controller: _localPanel,
      isArabic: widget.isArabic,
    );
    if (nextCfg == null || !mounted) return;
    await _startLocalPanel(overrideConfig: nextCfg);
  }

  Future<void> _openRemoteAccessDialog() async {
    await showRemoteAccessDialog(
      context: context,
      isArabic: widget.isArabic,
      localController: _localPanel.isRunning ? _localPanel : null,
      remoteAdminNode: _selectedNode?.canAtLeast(QudsPanelRole.admin) == true
          ? _selectedNode
          : null,
      apiClient: widget.apiClient,
    );
    if (_tabIndex == 2 && mounted) {
      await _loadSecurityTab();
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
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _openPairDialog();
                },
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: Text(t('ربط سيرفر بعيد (QR / Ed25519)',
                    'Pair Remote Node (QR / Ed25519)')),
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
    final deviceCtrl = TextEditingController(text: 'Quds Web Control');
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
                        await widget.vault.saveNodes(updated);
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

  Future<void> _openDeploySheet({bool startInCreateMode = true}) async {
    final node = _selectedNode;
    if (node == null) return;
    final nameCtrl = TextEditingController();
    final appNameCtrl = TextEditingController();
    final dirCtrl = TextEditingController(
      text: _allowedRoots.isNotEmpty ? _allowedRoots.first : '',
    );
    final portCtrl = TextEditingController(text: '8082');
    final memCtrl = TextEditingController(text: '512');
    var sheetMode =
        startInCreateMode ? 0 : 1; // 0: Create New, 1: Start Existing
    var selectedRoot = _allowedRoots.isNotEmpty ? _allowedRoots.first : '';
    var mode = 'full';
    var production = true;
    var autoStart = true;
    var busy = false;
    String? sheetError;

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
                  sheetMode == 0
                      ? t('إنشاء مشروع موقع قدس جديد', 'Create New Quds Site')
                      : t('تشغيل موقع قدس موجود', 'Start Existing Quds Site'),
                  style: const TextStyle(
                      fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                QudsSegmentedControl(
                  labels: [
                    t('إنشاء مشروع جديد', 'Create New'),
                    t('تشغيل مشروع موجود', 'Start Existing'),
                  ],
                  selectedIndex: sheetMode,
                  onChanged: (i) => setLocal(() {
                    sheetMode = i;
                    sheetError = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (sheetMode == 0) ...[
                  TextField(
                    controller: nameCtrl,
                    style: qudsMonoStyle(size: 13),
                    decoration: InputDecoration(
                      labelText:
                          t('اسم مجلد المشروع (إنجليزي)', 'Site Folder Name'),
                      hintText: 'my_portal',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: appNameCtrl,
                    decoration: InputDecoration(
                      labelText: t('اسم الموقع (اختياري)',
                          'Display App Name (optional)'),
                      hintText: t('بوابة قدس', 'Quds Portal'),
                    ),
                  ),
                  if (_allowedRoots.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: _allowedRoots.contains(selectedRoot)
                          ? selectedRoot
                          : _allowedRoots.first,
                      isExpanded: true,
                      dropdownColor: QudsColors.surface,
                      decoration: InputDecoration(
                        labelText:
                            t('المسار الأب المسموح به', 'Allowed Parent Root'),
                      ),
                      items: [
                        for (final r in _allowedRoots)
                          DropdownMenuItem(
                            value: r,
                            child: Text(
                              r,
                              textDirection: TextDirection.ltr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: qudsMonoStyle(size: 12),
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => selectedRoot = v);
                      },
                    ),
                  ],
                ] else ...[
                  TextField(
                    controller: dirCtrl,
                    style: qudsMonoStyle(size: 12.5),
                    decoration: InputDecoration(
                      labelText: t('مجلد المشروع', 'Project Directory'),
                    ),
                  ),
                ],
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
                if (sheetMode == 0)
                  SwitchListTile(
                    value: autoStart,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      t('تشغيل السيرفر فور الإنشاء',
                          'Start server immediately'),
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    onChanged: (v) => setLocal(() => autoStart = v),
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
                if (sheetError != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    sheetError!,
                    style:
                        const TextStyle(fontSize: 12, color: QudsColors.coral),
                  ),
                ],
                const SizedBox(height: 8),
                FilledButton.icon(
                  icon: Icon(
                    sheetMode == 0
                        ? Icons.create_new_folder_rounded
                        : Icons.rocket_launch_rounded,
                    size: 18,
                  ),
                  label: Text(
                    busy
                        ? t('جاري التنفيذ...', 'Working...')
                        : sheetMode == 0
                            ? t('إنشاء المشروع', 'Create Site Project')
                            : t('تشغيل الآن', 'Start Server'),
                  ),
                  onPressed: busy
                      ? null
                      : () async {
                          final portNum =
                              int.tryParse(portCtrl.text.trim()) ?? 8082;
                          final memMb =
                              int.tryParse(memCtrl.text.trim()) ?? 512;
                          setLocal(() {
                            busy = true;
                            sheetError = null;
                          });
                          try {
                            if (sheetMode == 0) {
                              final siteName = nameCtrl.text.trim();
                              if (siteName.isEmpty) {
                                setLocal(() {
                                  busy = false;
                                  sheetError = t('أدخل اسم مجلد المشروع',
                                      'Enter a site folder name');
                                });
                                return;
                              }
                              final created = await widget.apiClient.createSite(
                                node,
                                name: siteName,
                                appName: appNameCtrl.text.trim().isEmpty
                                    ? null
                                    : appNameCtrl.text.trim(),
                                parentRoot:
                                    selectedRoot.isEmpty ? null : selectedRoot,
                                port: portNum,
                                mode: mode,
                                production: production,
                                maxMemoryMb: memMb,
                                autoStart: autoStart,
                              );
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              _snack(t(
                                'تم إنشاء المشروع (${created.createdFiles.length} ملفات)',
                                'Site created (${created.createdFiles.length} files)',
                              ));
                              await _refreshNodeData();
                            } else {
                              await widget.apiClient.startServer(
                                node,
                                rootDir: dirCtrl.text.trim(),
                                port: portNum,
                                mode: mode,
                                production: production,
                                maxMemoryMb: memMb,
                              );
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              _snack(
                                  t('تم تشغيل الموقع بنجاح', 'Server started'));
                              await _refreshNodeData();
                            }
                          } catch (e) {
                            setLocal(() {
                              busy = false;
                              sheetError = e.toString();
                            });
                          }
                        },
                ),
              ],
            ),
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
      (Icons.hub_rounded, t('الاستضافة', 'AppHost')),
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
                                  QudsAppHostTab(
                                    node: _selectedNode!,
                                    apiClient: widget.apiClient,
                                    isArabic: widget.isArabic,
                                    allowedRoots: _allowedRoots,
                                  ),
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
                      const Text('Quds Web Control',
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
            if (_localPanel.isDesktopSupported && _selectedNode != null) ...[
              LocalPanelControlCard(
                controller: _localPanel,
                isArabic: widget.isArabic,
                compact: true,
                onStartOrRestart: _startLocalPanel,
                onStop: _stopLocalPanel,
                onOpenSettings: _openLocalPanelSettings,
                onOpenRemoteAccess: _openRemoteAccessDialog,
              ),
              const SizedBox(height: 10),
            ],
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
                      Text('Quds Web Control',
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
                        t('مرحباً في Quds Web Control',
                            'Welcome to Quds Web Control'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 23, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t(
                          'إدارة آمنة ومباشرة لخوادم قدس (qweb panel) عبر التوقيع الرقمي Ed25519 بدون كلمة مرور وبث القياسات والسجلات الحي SSE.',
                          'Manage remote Quds Web (`qweb panel`) servers securely with zero-password Ed25519 signing and live SSE telemetry.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: QudsColors.textSecondary,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (_localPanel.isDesktopSupported) ...[
                        LocalPanelControlCard(
                          controller: _localPanel,
                          isArabic: widget.isArabic,
                          onStartOrRestart: _startLocalPanel,
                          onStop: _stopLocalPanel,
                          onOpenSettings: _openLocalPanelSettings,
                          onOpenRemoteAccess: _openRemoteAccessDialog,
                        ),
                        const SizedBox(height: 14),
                      ],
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

  QudsHostSpecsInfo? _manualHostSpecs;
  bool _refreshingHost = false;

  Future<void> _refreshHostSpecs() async {
    final node = _selectedNode;
    if (node == null || _refreshingHost) return;
    setState(() => _refreshingHost = true);
    try {
      final specs = await widget.apiClient.fetchHostSpecs(node, refresh: true);
      if (!mounted) return;
      setState(() {
        _manualHostSpecs = specs;
        _refreshingHost = false;
      });
    } catch (_) {
      if (mounted) setState(() => _refreshingHost = false);
    }
  }

  String _formatUptime(int seconds) {
    if (seconds <= 0) return '—';
    final d = seconds ~/ 86400;
    final h = (seconds % 86400) ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (d > 0) return '${d}d ${h}h';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  Widget _buildHostSpecsSection() {
    final host = _manualHostSpecs ?? _overview.hostSpecs;
    if (host == null) return const SizedBox.shrink();

    final healthColor = switch (host.healthStatus) {
      'critical' => QudsColors.coral,
      'elevated' => QudsColors.amber,
      _ => QudsColors.emerald,
    };
    final healthLabel = switch (host.healthStatus) {
      'critical' => t('حرج', 'CRITICAL'),
      'elevated' => t('ضغط مرتفع', 'ELEVATED'),
      _ => t('سليم', 'HEALTHY'),
    };

    Widget barRow(String label, String detail, double pct) {
      final color = pct >= 90
          ? QudsColors.coral
          : pct >= 75
              ? QudsColors.amber
              : QudsColors.emerald;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 12, color: QudsColors.textSecondary)),
              const Spacer(),
              Text(
                detail,
                textDirection: TextDirection.ltr,
                style: qudsMonoStyle(
                    size: 11.5, color: color, weight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (pct / 100.0).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: QudsColors.bg,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QudsSectionHeader(
          title: t('مواصفات وحالة جهاز السيرفر', 'Server Host Specs & Health'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              QudsStatusPill(label: healthLabel, color: healthColor),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _refreshingHost ? null : _refreshHostSpecs,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 17,
                    color:
                        _refreshingHost ? QudsColors.textMuted : QudsColors.sky,
                  ),
                ),
              ),
            ],
          ),
        ),
        QudsSurface(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.memory_rounded,
                      size: 20, color: QudsColors.sky),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${host.hostname}  •  ${host.osPrettyName}',
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${host.cpuModel} (${host.cpuCores} cores • ${host.architecture})  •  Dart ${host.dartVersion}  •  Up ${_formatUptime(host.uptimeSeconds)}',
                          textDirection: TextDirection.ltr,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: qudsMonoStyle(
                              size: 11, color: QudsColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              barRow(
                t('المعالج (CPU Load)', 'CPU Load'),
                '${host.cpuUsagePct.toStringAsFixed(1)}%  (load ${host.loadAvg1m.toStringAsFixed(2)})',
                host.cpuUsagePct,
              ),
              if (host.memTotalMb > 0) ...[
                const SizedBox(height: 10),
                barRow(
                  t('الذاكرة (RAM)', 'RAM'),
                  '${host.memUsedMb} / ${host.memTotalMb} MB (${host.memUsagePct.toStringAsFixed(0)}%)',
                  host.memUsagePct,
                ),
              ],
              if (host.diskTotalGb > 0) ...[
                const SizedBox(height: 10),
                barRow(
                  t('القرص (Disk)', 'Disk Storage'),
                  '${host.diskUsedGb.toStringAsFixed(1)} / ${host.diskTotalGb.toStringAsFixed(1)} GB (${host.diskUsagePct.toStringAsFixed(0)}%)',
                  host.diskUsagePct,
                ),
              ],
              if (host.healthNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final note in host.healthNotes)
                  Text(
                    '• $note',
                    style: const TextStyle(
                        fontSize: 11.5, color: QudsColors.amber),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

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
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. Clean 2x2 Metrics Grid
          QudsSectionHeader(title: t('القياسات الحية', 'Live Telemetry')),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: MediaQuery.of(context).size.width >= 720 ? 4 : 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 96,
            ),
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

          // 3.5. Host Machine Hardware Specifications & Live Health Status
          _buildHostSpecsSection(),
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
    final canOperate =
        _selectedNode?.canAtLeast(QudsPanelRole.operator) == true;

    return RefreshIndicator(
      onRefresh: _refreshNodeData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (canOperate) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openDeploySheet(startInCreateMode: true),
                    icon: const Icon(Icons.create_new_folder_rounded, size: 18),
                    label: Text(t('إنشاء موقع جديد', 'New Site Project')),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () => _openDeploySheet(startInCreateMode: false),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(t('تشغيل موجود', 'Start Existing')),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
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
            if (s.running)
              IconButton(
                key: Key('btn_row_open_browser_${s.port}'),
                tooltip: t('فتح الموقع في المتصفح', 'Open Site in Browser'),
                icon: const Icon(
                  Icons.open_in_browser_rounded,
                  color: QudsColors.sky,
                  size: 21,
                ),
                onPressed: () {
                  final url = resolveBrowsableServerUrl(node, s);
                  openOrCopyUrlInBrowser(
                    context,
                    url: url,
                    isArabic: widget.isArabic,
                  );
                },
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
          if (_localPanel.isDesktopSupported) ...[
            QudsSectionHeader(
              title: t('لوحة التحكم المحلية والاتصال البعيد',
                  'Local Panel & Remote Access'),
            ),
            LocalPanelControlCard(
              controller: _localPanel,
              isArabic: widget.isArabic,
              onStartOrRestart: _startLocalPanel,
              onStop: _stopLocalPanel,
              onOpenSettings: _openLocalPanelSettings,
              onOpenRemoteAccess: _openRemoteAccessDialog,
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
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (node.canAtLeast(QudsPanelRole.admin))
                  TextButton.icon(
                    onPressed: _openRemoteAccessDialog,
                    icon: const Icon(Icons.vpn_key_rounded, size: 16),
                    label: Text(t('توليد دخول لبعيد', 'Grant Remote Access')),
                  ),
                TextButton(
                  onPressed: _loadSecurityTab,
                  child: Text(t('تحديث', 'Refresh')),
                ),
              ],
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
