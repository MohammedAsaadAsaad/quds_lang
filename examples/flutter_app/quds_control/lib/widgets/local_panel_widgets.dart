/// Interactive Local Panel Controller widgets & dialogs for Quds Control:
/// - 1-click Start / Stop / Settings card (replaces manual terminal command)
/// - Port, remote (`0.0.0.0`) binding, TLS / HTTPS proxy, and IP allowlist dialog
/// - Remote Access Credentials generator (90s Ed25519 pairing + web account)
///   with clear RBAC role permissions (`viewer` / `operator` / `admin`)
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quds/web_server.dart';

import '../models/panel_node.dart';
import '../services/local_panel_controller.dart';
import '../services/panel_api_client.dart';
import '../theme/quds_theme.dart';

/// Human-readable role summary & explicit permission matrix for remote access.
({
  String titleAr,
  String titleEn,
  String descAr,
  String descEn,
  List<(bool, String, String)> permissions,
  Color color,
}) describePanelRole(QudsPanelRole role) {
  switch (role) {
    case QudsPanelRole.viewer:
      return (
        titleAr: 'مراقب (Viewer — قراءة فقط)',
        titleEn: 'Viewer (Read-Only)',
        descAr: 'مراقبة حالة السيرفرات والقياسات الحية والسجلات دون أي تعديل.',
        descEn:
            'Inspect live servers, metrics, and logs without modifications.',
        color: QudsColors.sky,
        permissions: const [
          (
            true,
            'عرض السيرفرات والقياسات الحيّة (SSE)',
            'View live servers & SSE telemetry'
          ),
          (
            true,
            'قراءة السجلات وقائمة الملفات',
            'Read logs & browse project files'
          ),
          (
            false,
            'تشغيل أو إيقاف أو إعادة تشغيل السيرفرات',
            'Start / stop / restart servers'
          ),
          (
            false,
            'تعديل الملفات أو متغيرات .env أو إنشاء مواقع',
            'Edit files, .env, or create sites'
          ),
          (
            false,
            'إدارة الأجهزة المربوطة أو توليد رموز الربط',
            'Manage paired devices or pairing codes'
          ),
        ],
      );
    case QudsPanelRole.operator:
      return (
        titleAr: 'مشغّل (Operator — إدارة المواقع)',
        titleEn: 'Operator (Deploy & Files)',
        descAr:
            'تشغيل وإدارة المواقع والملفات و.env دون صلاحيات الأمان وإلغاء الأجهزة.',
        descEn:
            'Manage sites, files, and .env without security/device administration.',
        color: QudsColors.amber,
        permissions: const [
          (
            true,
            'عرض السيرفرات والقياسات الحيّة والسجلات',
            'View live servers, metrics & logs'
          ),
          (
            true,
            'تشغيل / إيقاف / إعادة تشغيل وتحديث الكاش',
            'Start / stop / restart & bump cache'
          ),
          (
            true,
            'إنشاء مواقع جديدة وتعديل الملفات و.env',
            'Create sites, edit files & .env'
          ),
          (
            false,
            'إلغاء الأجهزة المربوطة أو إدارة المستخدمين',
            'Revoke paired devices or manage users'
          ),
          (
            false,
            'توليد رموز ربط جديدة لأجهزة أخرى',
            'Create pairing codes for other devices'
          ),
        ],
      );
    case QudsPanelRole.admin:
      return (
        titleAr: 'مدير كامل (Admin — جميع الصلاحيات)',
        titleEn: 'Admin (Full Control)',
        descAr:
            'كامل الصلاحيات بما فيها إدارة الأمان، الأجهزة المربوطة، وسجل التدقيق.',
        descEn:
            'Full control including paired devices, pairing codes, and audit logs.',
        color: QudsColors.emerald,
        permissions: const [
          (
            true,
            'كامل صلاحيات المشغّل (مواقع، ملفات، .env، تشغيل)',
            'All Operator actions (sites, files, .env)'
          ),
          (
            true,
            'توليد رموز ربط Ed25519 لأجهزة بعيدة أخرى',
            'Generate Ed25519 pairing codes'
          ),
          (
            true,
            'عرض وإلغاء الأجهزة المربوطة وسجل التدقيق',
            'Revoke paired devices & inspect audit log'
          ),
        ],
      );
  }
}

/// Interactive Local Panel launcher & status card shown on onboarding, sidebar,
/// and security views.
class LocalPanelControlCard extends StatelessWidget {
  const LocalPanelControlCard({
    super.key,
    required this.controller,
    required this.isArabic,
    required this.onStartOrRestart,
    required this.onStop,
    required this.onOpenSettings,
    required this.onOpenRemoteAccess,
    this.compact = false,
  });

  final QudsLocalPanelController controller;
  final bool isArabic;
  final VoidCallback onStartOrRestart;
  final VoidCallback onStop;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenRemoteAccess;
  final bool compact;

  String t(String ar, String en) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final running = controller.isRunning;
        final busy = controller.isBusy;
        final cfg = controller.config;
        final port = controller.server?.boundPort ?? cfg.port;
        final securityMode = !cfg.allowRemote
            ? t('محلي فقط (127.0.0.1)', 'Loopback only (127.0.0.1)')
            : cfg.hasTls
                ? t('اتصال بعيد مشفّر (0.0.0.0 · HTTPS/TLS)',
                    'Remote HTTPS/TLS (0.0.0.0)')
                : t('اتصال بعيد خلف وكيل HTTPS (0.0.0.0)',
                    'Remote via HTTPS Proxy (0.0.0.0)');

        return Container(
          padding: EdgeInsets.all(compact ? 12 : 16),
          decoration: BoxDecoration(
            color: QudsColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: running
                  ? QudsColors.emerald.withValues(alpha: 0.45)
                  : QudsColors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          running ? QudsColors.emerald : QudsColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      running
                          ? t('لوحة التحكم المحلية تعمل',
                              'Local Control Panel Running')
                          : t('لوحة التحكم المحلية (qweb panel)',
                              'Local Control Panel (qweb panel)'),
                      style: TextStyle(
                        fontSize: compact ? 12.5 : 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: QudsColors.bg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: QudsColors.border),
                    ),
                    child: Text(
                      ':$port',
                      textDirection: TextDirection.ltr,
                      style: qudsMonoStyle(
                        size: 11.5,
                        color: QudsColors.emeraldSoft,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                securityMode +
                    (cfg.allowedIps.isNotEmpty
                        ? ' • IP Allowlist (${cfg.allowedIps.length})'
                        : ''),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: QudsColors.textSecondary,
                ),
              ),
              if (controller.lastError != null && !running) ...[
                const SizedBox(height: 8),
                Text(
                  controller.lastError!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: QudsColors.coral,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (!running)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('btn-start-local-panel'),
                        onPressed: busy ? null : onStartOrRestart,
                        icon: busy
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded, size: 19),
                        label: Text(
                          busy
                              ? t('جاري التشغيل...', 'Starting...')
                              : t('تشغيل محلياً الآن', 'Start Local Panel'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      key: const Key('btn-local-panel-settings'),
                      tooltip: t('إعدادات البورت والاتصال البعيد والحماية',
                          'Port, Remote & Security Settings'),
                      onPressed: busy ? null : onOpenSettings,
                      icon: const Icon(Icons.tune_rounded, size: 19),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const Key('btn-generate-remote-access'),
                      onPressed: busy ? null : onOpenRemoteAccess,
                      icon: const Icon(Icons.vpn_key_rounded, size: 17),
                      label: Text(
                        t('توليد دخول لجهاز بعيد', 'Remote Access'),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn-local-panel-settings'),
                      onPressed: busy ? null : onOpenSettings,
                      icon: const Icon(Icons.tune_rounded, size: 17),
                      label: Text(t('البورت والحماية', 'Settings')),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn-stop-local-panel'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: QudsColors.coral,
                        side: BorderSide(
                            color: QudsColors.coral.withValues(alpha: 0.45)),
                      ),
                      onPressed: busy ? null : onStop,
                      icon: const Icon(Icons.stop_rounded, size: 17),
                      label: Text(t('إيقاف', 'Stop')),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Dialog for configuring local panel port, sites root, remote (`0.0.0.0`)
/// access, TLS / reverse-proxy transport security, and IP/CIDR allowlist.
Future<QudsLocalPanelConfig?> showLocalPanelConfigDialog({
  required BuildContext context,
  required QudsLocalPanelController controller,
  required bool isArabic,
}) async {
  String t(String ar, String en) => isArabic ? ar : en;
  final initial = controller.config;
  final portCtrl = TextEditingController(text: '${initial.port}');
  final sitesRootCtrl = TextEditingController(
    text: initial.sitesRoot.isEmpty
        ? controller.defaultSitesRoot
        : initial.sitesRoot,
  );
  final allowedIpsCtrl = TextEditingController(
    text: initial.allowedIps.join(', '),
  );
  final certCtrl = TextEditingController(text: initial.tlsCertPath ?? '');
  final keyCtrl = TextEditingController(text: initial.tlsKeyPath ?? '');
  final publicUrlCtrl = TextEditingController(text: initial.publicUrl ?? '');

  var allowRemote = initial.allowRemote;
  // 0 = Behind HTTPS Proxy/Tunnel, 1 = Native TLS Cert/Key
  var transportMode = initial.hasTls ? 1 : 0;
  var generatingTls = false;
  String? errorText;

  return showDialog<QudsLocalPanelConfig>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) {
        final lanIps = controller.lanIps;
        final lanSubnet = lanIps.isNotEmpty
            ? '${lanIps.first.split('.').take(3).join('.')}.0/24'
            : null;

        return AlertDialog(
          backgroundColor: QudsColors.surface,
          title: Row(
            children: [
              const Icon(Icons.tune_rounded,
                  color: QudsColors.emerald, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t('إعدادات لوحة التحكم المحلية والحماية',
                      'Local Panel & Remote Security Settings'),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: portCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: t('المنفذ (Port)', 'Port'),
                            hintText: '9090',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 4,
                        child: TextField(
                          controller: sitesRootCtrl,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText:
                                t('مجلد المواقع المسموح', 'Allowed Sites Root'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: QudsColors.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: QudsColors.border),
                    ),
                    child: SwitchListTile(
                      value: allowRemote,
                      onChanged: (v) => setD(() {
                        allowRemote = v;
                        errorText = null;
                      }),
                      title: Text(
                        t('السماح باتصال أجهزة بعيدة (0.0.0.0)',
                            'Allow Remote Devices (0.0.0.0)'),
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        allowRemote
                            ? t('مفتوح للشبكة مع إلزام التشفير (HTTPS/TLS أو نفق آمن) وتوقيع Ed25519.',
                                'Listening on 0.0.0.0 with mandatory TLS/HTTPS proxy & Ed25519.')
                            : t('مغلق على هذا الجهاز فقط (127.0.0.1) — الأكثر أماناً للاستخدام المحلي.',
                                'Bound strictly to 127.0.0.1 (local machine only).'),
                        style: const TextStyle(
                            fontSize: 11.5, color: QudsColors.textSecondary),
                      ),
                    ),
                  ),
                  if (allowRemote) ...[
                    const SizedBox(height: 14),
                    Text(
                      t('طبقة التشفير الإلزامية للاتصال البعيد',
                          'Mandatory Remote Transport Security'),
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: QudsColors.emeraldSoft),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          icon: const Icon(Icons.shield_rounded, size: 16),
                          label: Text(
                            t('خلف وكيل HTTPS / نفق', 'HTTPS Proxy / Tunnel'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        ButtonSegment(
                          value: 1,
                          icon: const Icon(Icons.lock_rounded, size: 16),
                          label: Text(
                            t('شهادة TLS مباشرة', 'Direct TLS Cert'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                      selected: {transportMode},
                      onSelectionChanged: (s) => setD(() {
                        transportMode = s.first;
                        errorText = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                    if (transportMode == 0)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: QudsColors.sky.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: QudsColors.sky.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          t('مناسب للاستخدام خلف Nginx / Caddy / Cloudflare Tunnel / Tailscale أو شبكة LAN موثوقة، مع تفعيل توقيع Ed25519 ومنع إعادة الإرسال وحماية القوة الغاشمة.',
                              'Ideal behind Nginx, Caddy, Cloudflare Tunnel, Tailscale, or trusted LAN with Ed25519 signing, anti-replay, and brute-force lockout.'),
                          style: const TextStyle(
                              fontSize: 11.5, color: QudsColors.textSecondary),
                        ),
                      )
                    else ...[
                      TextField(
                        controller: certCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText:
                              t('مسار شهادة TLS (PEM)', 'TLS Certificate PEM'),
                          hintText: r'C:\...\panel_cert.pem',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: keyCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText:
                              t('مسار المفتاح الخاص (PEM)', 'TLS Private Key'),
                          hintText: r'C:\...\panel_key.pem',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: generatingTls
                              ? null
                              : () async {
                                  setD(() {
                                    generatingTls = true;
                                    errorText = null;
                                  });
                                  try {
                                    final pair = await controller
                                        .generateSelfSignedTls();
                                    setD(() {
                                      certCtrl.text = pair.certPath;
                                      keyCtrl.text = pair.keyPath;
                                    });
                                  } catch (e) {
                                    setD(() => errorText =
                                        '$e'.replaceFirst('Bad state: ', ''));
                                  } finally {
                                    setD(() => generatingTls = false);
                                  }
                                },
                          icon:
                              const Icon(Icons.auto_fix_high_rounded, size: 16),
                          label: Text(
                            generatingTls
                                ? t('جاري توليد الشهادة...', 'Generating...')
                                : t('توليد شهادة TLS محلية (Self-Signed)',
                                    'Generate Local Self-Signed TLS Cert'),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: allowedIpsCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: t(
                          'قائمة IP / CIDR المسموحة (اختياري — اتركه فارغاً للكل)',
                          'Allowed IPs / CIDR (optional, comma-separated)',
                        ),
                        hintText: '127.0.0.1, 192.168.1.0/24',
                      ),
                    ),
                    if (lanSubnet != null) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            label: Text(
                              t('حصر على الشبكة المحلية ($lanSubnet)',
                                  'Restrict to LAN ($lanSubnet)'),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onPressed: () {
                              setD(() {
                                allowedIpsCtrl.text = '127.0.0.1, $lanSubnet';
                              });
                            },
                          ),
                          for (final ip in lanIps.take(2))
                            Chip(
                              label: Text(
                                'LAN IP: $ip',
                                textDirection: TextDirection.ltr,
                                style: qudsMonoStyle(
                                    size: 11, color: QudsColors.emeraldSoft),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: publicUrlCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: t(
                          'الرابط العام / الشبكي للمشاركة (اختياري)',
                          'Public / LAN URL for remote pairing (optional)',
                        ),
                        hintText: lanIps.isNotEmpty
                            ? '${transportMode == 1 ? 'https' : 'http'}://${lanIps.first}:${portCtrl.text.trim()}'
                            : 'https://panel.example.com',
                      ),
                    ),
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: const TextStyle(
                          fontSize: 12, color: QudsColors.coral),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: () {
                final parsedPort = int.tryParse(portCtrl.text.trim());
                if (parsedPort == null ||
                    parsedPort < 1024 ||
                    parsedPort > 65535) {
                  setD(() => errorText = t(
                      'أدخل منفذاً صالحاً بين 1024 و 65535.',
                      'Enter a valid port between 1024 and 65535.'));
                  return;
                }
                if (allowRemote &&
                    transportMode == 1 &&
                    (certCtrl.text.trim().isEmpty ||
                        keyCtrl.text.trim().isEmpty)) {
                  setD(() => errorText = t(
                      'حدد ملف شهادة TLS والمفتاح الخاص أو اختر وضع الوكيل/النفق.',
                      'Provide TLS cert & key paths or choose HTTPS Proxy mode.'));
                  return;
                }
                final ips = allowedIpsCtrl.text
                    .split(RegExp(r'[,;\s]+'))
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();
                final next = QudsLocalPanelConfig(
                  port: parsedPort,
                  allowRemote: allowRemote,
                  behindTlsProxy: allowRemote && transportMode == 0,
                  tlsCertPath: allowRemote && transportMode == 1
                      ? certCtrl.text.trim()
                      : null,
                  tlsKeyPath: allowRemote && transportMode == 1
                      ? keyCtrl.text.trim()
                      : null,
                  allowedIps: ips,
                  sitesRoot: sitesRootCtrl.text.trim().isEmpty
                      ? controller.defaultSitesRoot
                      : sitesRootCtrl.text.trim(),
                  publicUrl: publicUrlCtrl.text.trim().isEmpty
                      ? null
                      : publicUrlCtrl.text.trim(),
                );
                Navigator.pop(ctx, next);
              },
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(
                controller.isRunning
                    ? t('حفظ وإعادة التشغيل', 'Save & Restart')
                    : t('حفظ وتشغيل', 'Save & Start'),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Dialog for generating hardened remote access credentials (90s single-use
/// Ed25519 pairing payload OR PBKDF2 web user account) with explicit RBAC role
/// permissions (`viewer` / `operator` / `admin`).
Future<void> showRemoteAccessDialog({
  required BuildContext context,
  required bool isArabic,
  QudsLocalPanelController? localController,
  QudsControlNode? remoteAdminNode,
  QudsPanelApiClient? apiClient,
}) async {
  String t(String ar, String en) => isArabic ? ar : en;

  final isLocal = localController != null && localController.isRunning;
  final labelCtrl =
      TextEditingController(text: isArabic ? 'جهاز بعيد' : 'Remote Device');
  final urlCtrl = TextEditingController(
    text: isLocal
        ? localController.suggestedRemoteUrl
        : (remoteAdminNode?.baseUrl ?? 'http://127.0.0.1:9090'),
  );
  final webUserCtrl = TextEditingController(text: 'operator1');

  var selectedRole = QudsPanelRole.operator;
  var mode = 0; // 0 = Ed25519 App Pairing (90s), 1 = Web Dashboard Account
  var busy = false;
  String? errorText;
  QudsRemotePairingBundle? pairingBundle;
  QudsRemoteWebUserCredential? webCred;
  Timer? countdownTimer;
  var remainingSec = 0;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) {
        final roleMeta = describePanelRole(selectedRole);

        void startCountdown(DateTime expiresAt) {
          countdownTimer?.cancel();
          void tick() {
            final diff = expiresAt.difference(DateTime.now().toUtc()).inSeconds;
            if (diff <= 0) {
              countdownTimer?.cancel();
              if (ctx.mounted) setD(() => remainingSec = 0);
            } else if (ctx.mounted) {
              setD(() => remainingSec = diff);
            }
          }

          tick();
          countdownTimer =
              Timer.periodic(const Duration(seconds: 1), (_) => tick());
        }

        void copy(String value, String msg) {
          Clipboard.setData(ClipboardData(text: value));
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: QudsColors.emerald,
              duration: const Duration(seconds: 2),
            ),
          );
        }

        return AlertDialog(
          backgroundColor: QudsColors.surface,
          title: Row(
            children: [
              const Icon(Icons.vpn_key_rounded,
                  color: QudsColors.emerald, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t('توليد بيانات دخول لجهاز بعيد',
                      'Generate Remote Device Access'),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isLocal && !localController.config.allowRemote)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: QudsColors.amber.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: QudsColors.amber.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        t('تنبيه: اللوحة المحلية تعمل حالياً على 127.0.0.1 فقط. لاستقبال اتصال من جهاز آخر، فعّل "السماح باتصال أجهزة بعيدة (0.0.0.0)" من إعدادات البورت والحماية.',
                            'Note: Local panel is currently bound to 127.0.0.1 only. Enable "Allow Remote Devices (0.0.0.0)" in Settings to accept external connections.'),
                        style: const TextStyle(
                            fontSize: 11.5, color: QudsColors.amber),
                      ),
                    ),

                  // 1. RBAC Role Selector + Explicit Permissions Matrix
                  Text(
                    t('1. اختر صلاحية الجهاز البعيد (RBAC)',
                        '1. Choose Remote Device Permissions (RBAC)'),
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: QudsColors.emeraldSoft),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<QudsPanelRole>(
                    segments: [
                      ButtonSegment(
                        value: QudsPanelRole.viewer,
                        label: Text(t('مراقب', 'Viewer'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: QudsPanelRole.operator,
                        label: Text(t('مشغّل', 'Operator'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: QudsPanelRole.admin,
                        label: Text(t('مدير', 'Admin'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                    selected: {selectedRole},
                    onSelectionChanged: (s) => setD(() {
                      selectedRole = s.first;
                      pairingBundle = null;
                      webCred = null;
                      errorText = null;
                    }),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: QudsColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: roleMeta.color.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t(roleMeta.titleAr, roleMeta.titleEn),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: roleMeta.color,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final p in roleMeta.permissions)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                Icon(
                                  p.$1
                                      ? Icons.check_circle_rounded
                                      : Icons.cancel_rounded,
                                  size: 14,
                                  color: p.$1
                                      ? QudsColors.emerald
                                      : QudsColors.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t(p.$2, p.$3),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: p.$1
                                          ? QudsColors.textPrimary
                                          : QudsColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),

                  // 2. Method Selector (App Ed25519 Pairing vs Web User Account)
                  if (isLocal) ...[
                    const SizedBox(height: 14),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                          label: Text(
                            t('ربط تطبيق Quds Web Control (Ed25519)',
                                'App Pairing (Ed25519)'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        ButtonSegment(
                          value: 1,
                          icon: const Icon(Icons.public_rounded, size: 16),
                          label: Text(
                            t('حساب متصفح للوحة الويب', 'Web Browser Account'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (s) => setD(() {
                        mode = s.first;
                        errorText = null;
                      }),
                    ),
                  ],

                  const SizedBox(height: 12),
                  if (mode == 0) ...[
                    TextField(
                      controller: labelCtrl,
                      decoration: InputDecoration(
                        labelText:
                            t('اسم/وصف الجهاز البعيد', 'Remote Device Label'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: urlCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: t('رابط الاتصال الذي سيستخدمه الجهاز البعيد',
                            'Reachable Panel URL for Remote Device'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const Key('btn-create-pairing-now'),
                      onPressed: busy
                          ? null
                          : () async {
                              setD(() {
                                busy = true;
                                errorText = null;
                              });
                              try {
                                if (isLocal) {
                                  final b =
                                      localController.generateRemotePairing(
                                    role: selectedRole,
                                    label: labelCtrl.text,
                                    overrideUrl: urlCtrl.text,
                                  );
                                  setD(() => pairingBundle = b);
                                  startCountdown(b.expiresAt);
                                } else if (remoteAdminNode != null &&
                                    apiClient != null) {
                                  final res =
                                      await apiClient.createPairingChallenge(
                                    remoteAdminNode,
                                    role: selectedRole,
                                    label: labelCtrl.text,
                                  );
                                  final b = QudsRemotePairingBundle(
                                    code: res.pairingCode,
                                    url: urlCtrl.text.trim().isNotEmpty
                                        ? urlCtrl.text.trim()
                                        : res.url,
                                    role: selectedRole,
                                    label: labelCtrl.text.trim(),
                                    expiresAt: res.expiresAt,
                                    qrPayloadJson: res.qrPayloadJson,
                                  );
                                  setD(() => pairingBundle = b);
                                  startCountdown(b.expiresAt);
                                }
                              } catch (e) {
                                setD(() => errorText =
                                    '$e'.replaceFirst('Bad state: ', ''));
                              } finally {
                                setD(() => busy = false);
                              }
                            },
                      icon: const Icon(Icons.key_rounded, size: 18),
                      label: Text(
                        t('توليد رمز ربط مؤقت لمرة واحدة (90 ثانية)',
                            'Generate Single-Use 90s Pairing Code'),
                      ),
                    ),
                    if (pairingBundle != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: QudsColors.emerald.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: QudsColors.emerald.withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  t('رمز الربط (يُستخدم مرة واحدة فقط):',
                                      'Single-Use Pairing Code:'),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  remainingSec > 0
                                      ? t('صالح لـ $remainingSec ث',
                                          'Expires in ${remainingSec}s')
                                      : t('منتهي — ولّد رمزاً جديداً',
                                          'Expired — regenerate'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: remainingSec > 0
                                        ? QudsColors.emeraldSoft
                                        : QudsColors.coral,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    pairingBundle!.code,
                                    textDirection: TextDirection.ltr,
                                    style: qudsMonoStyle(
                                      size: 16,
                                      weight: FontWeight.w800,
                                      color: QudsColors.emeraldSoft,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: t('نسخ الرمز', 'Copy code'),
                                  onPressed: () => copy(
                                    pairingBundle!.code,
                                    t('تم نسخ رمز الربط',
                                        'Pairing code copied'),
                                  ),
                                  icon:
                                      const Icon(Icons.copy_rounded, size: 18),
                                ),
                              ],
                            ),
                            const Divider(height: 14),
                            Text(
                              t('حزمة الربط الكاملة (الصقها في الجهاز البعيد داخل "ربط سيرفر بعيد"):',
                                  'Full JSON Pairing Payload (paste into Remote Quds Web Control -> Pair Node):'),
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  color: QudsColors.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: QudsColors.bg,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: SelectableText(
                                pairingBundle!.qrPayloadJson,
                                textDirection: TextDirection.ltr,
                                style: qudsMonoStyle(
                                    size: 11, color: QudsColors.textPrimary),
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => copy(
                                pairingBundle!.qrPayloadJson,
                                t('تم نسخ حزمة الربط الكاملة للجهاز البعيد',
                                    'Full pairing JSON copied'),
                              ),
                              icon:
                                  const Icon(Icons.copy_all_rounded, size: 17),
                              label: Text(t('نسخ حزمة الربط الكاملة (JSON)',
                                  'Copy Full Pairing JSON')),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ] else ...[
                    TextField(
                      controller: webUserCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: t('اسم المستخدم الجديد', 'New Username'),
                        hintText: 'operator1',
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () {
                        setD(() => errorText = null);
                        try {
                          final c = localController!.generateRemoteWebUser(
                            username: webUserCtrl.text,
                            role: selectedRole,
                            overrideUrl: urlCtrl.text,
                          );
                          setD(() => webCred = c);
                        } catch (e) {
                          setD(() =>
                              errorText = '$e'.replaceFirst('Bad state: ', ''));
                        }
                      },
                      icon: const Icon(Icons.person_add_rounded, size: 18),
                      label: Text(t('إنشاء حساب بكلمة مرور قوية عشوائية',
                          'Create Account with Strong Random Password')),
                    ),
                    if (webCred != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: QudsColors.sky.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: QudsColors.sky.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              t('بيانات الدخول للوحة الويب (تُعرض مرة واحدة — مخزّنة بـ PBKDF2-HMAC-SHA256):',
                                  'Web Login Credentials (shown once — PBKDF2-HMAC-SHA256 hashed):'),
                              style: const TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              'URL:      ${webCred!.panelUrl}\n'
                              'Username: ${webCred!.username}\n'
                              'Password: ${webCred!.password}\n'
                              'Role:     ${webCred!.role.name}',
                              textDirection: TextDirection.ltr,
                              style: qudsMonoStyle(
                                  size: 12, color: QudsColors.emeraldSoft),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => copy(
                                'URL: ${webCred!.panelUrl}\nUsername: ${webCred!.username}\nPassword: ${webCred!.password}\nRole: ${webCred!.role.name}',
                                t('تم نسخ بيانات الدخول', 'Credentials copied'),
                              ),
                              icon: const Icon(Icons.copy_rounded, size: 17),
                              label: Text(
                                  t('نسخ بيانات الدخول', 'Copy Credentials')),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],

                  // Active security guarantees footer
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: QudsColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: QudsColors.divider),
                    ),
                    child: Text(
                      t('إجراءات الحماية المفعّلة: توقيع رقمي Ed25519 + منع إعادة الإرسال (Timestamp/Nonce) + رمز لمرة واحدة (90 ثانية) + قفل القوة الغاشمة + سجل تدقيق أمني + عزل مسار المواقع (allowedSiteRoots).',
                          'Active Protections: RFC 8032 Ed25519 signing, Timestamp/Nonce anti-replay, 90s single-use code, brute-force lockout, audit trail, and canonical site-root isolation.'),
                      style: const TextStyle(
                          fontSize: 11, color: QudsColors.textMuted),
                    ),
                  ),

                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: const TextStyle(
                          fontSize: 12, color: QudsColors.coral),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('إغلاق', 'Close')),
            ),
          ],
        );
      },
    ),
  );
  countdownTimer?.cancel();
}
