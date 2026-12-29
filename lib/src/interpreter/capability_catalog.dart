/// Canonical, cross-platform capability & permission catalog for Quds `.qapp`
/// packages (pure Dart — zero `dart:io` or Flutter dependencies).
///
/// Every capability is mediated exclusively by the trusted Host (Quds Player /
/// Quds Runtime) and exposed to interpreted `.qapp` code through `quds:runtime`.
library;

/// Logical category grouping for displaying capabilities cleanly in the Host UI.
enum QudsCapabilityGroup {
  system('system', 'System & Lifecycle', 'النظام والتشغيل'),
  network('network', 'Network & Hosting', 'الشبكة والخوادم'),
  storage('storage', 'Storage & Security', 'البيانات والأمان'),
  hardware('hardware', 'Hardware & Media', 'العتاد والوسائط'),
  interpackage(
      'interpackage', 'Inter-Package & Host', 'التواصل والنظام المتقدّم');

  const QudsCapabilityGroup(this.id, this.titleEn, this.titleAr);

  final String id;
  final String titleEn;
  final String titleAr;

  String displayTitle({required bool isArabic}) => isArabic ? titleAr : titleEn;
}

/// Security sensitivity tier for a capability.
enum QudsCapabilityRisk {
  low('low', 'Low', 'منخفض'),
  medium('medium', 'Medium', 'متوسط'),
  high('high', 'Sensitive', 'حساس'),
  critical('critical', 'Elevated', 'متقدّم');

  const QudsCapabilityRisk(this.id, this.labelEn, this.labelAr);

  final String id;
  final String labelEn;
  final String labelAr;

  String displayLabel({required bool isArabic}) => isArabic ? labelAr : labelEn;
}

/// Metadata specification for a single Host-enforced Quds Runtime capability.
class QudsCapabilitySpec {
  const QudsCapabilitySpec({
    required this.id,
    required this.group,
    required this.risk,
    required this.titleEn,
    required this.titleAr,
    required this.descriptionEn,
    required this.descriptionAr,
    required this.iconKey,
    this.defaultAllowed = false,
    this.requiresOsPermission = false,
    this.supportedPlatforms = const {
      'android',
      'ios',
      'linux',
      'macos',
      'windows',
    },
  });

  final String id;
  final QudsCapabilityGroup group;
  final QudsCapabilityRisk risk;
  final String titleEn;
  final String titleAr;
  final String descriptionEn;
  final String descriptionAr;
  final String iconKey;

  /// Whether this capability is allowed by default without explicit opt-in.
  /// Sensitive, background, hardware, and hosting capabilities are ALWAYS
  /// denied by default (`false`).
  final bool defaultAllowed;

  /// Whether the underlying host OS (e.g. Android runtime permissions) also
  /// enforces an OS-level permission gate for this capability.
  final bool requiresOsPermission;

  /// Set of normalized OS names (`android`, `ios`, `linux`, `macos`, `windows`)
  /// where this capability is supported by the runtime.
  final Set<String> supportedPlatforms;

  String displayTitle({required bool isArabic}) => isArabic ? titleAr : titleEn;
  String displayDescription({required bool isArabic}) =>
      isArabic ? descriptionAr : descriptionEn;

  bool isSupportedOn(String platform) =>
      supportedPlatforms.contains(platform.trim().toLowerCase());

  String platformSupportLabel({required bool isArabic}) {
    if (supportedPlatforms.containsAll(
      const {'android', 'linux', 'macos', 'windows'},
    )) {
      return isArabic ? 'الكل (جوال + ديسكتوب)' : 'All (Mobile + Desktop)';
    }
    if (!supportedPlatforms.contains('android') &&
        !supportedPlatforms.contains('ios')) {
      return isArabic ? 'ديسكتوب فقط' : 'Desktop Only';
    }
    if (!supportedPlatforms.contains('linux') &&
        !supportedPlatforms.contains('windows')) {
      return isArabic ? 'جوال فقط' : 'Mobile Only';
    }
    return supportedPlatforms.join(', ');
  }

  Map<String, Object?> toInfoMap({
    required String platform,
    required bool granted,
  }) =>
      {
        'id': id,
        'group': group.id,
        'risk': risk.id,
        'title': titleEn,
        'titleEn': titleEn,
        'titleAr': titleAr,
        'description': descriptionEn,
        'descriptionEn': descriptionEn,
        'descriptionAr': descriptionAr,
        'defaultAllowed': defaultAllowed,
        'requiresOsPermission': requiresOsPermission,
        'supported': isSupportedOn(platform),
        'supportedOnPlatform': isSupportedOn(platform),
        'granted': granted && isSupportedOn(platform),
        'platforms': supportedPlatforms.toList()..sort(),
      };
}

/// Complete registry of all Quds Runtime capabilities across Android & Desktop.
class QudsCapabilityCatalog {
  QudsCapabilityCatalog._();

  static const Set<String> _allPlatforms = {
    'android',
    'ios',
    'linux',
    'macos',
    'windows',
  };

  static const Set<String> _desktopOnly = {
    'linux',
    'macos',
    'windows',
  };

  static const List<QudsCapabilitySpec> all = [
    // ── 1. System & Lifecycle ───────────────────────────────────────────────
    QudsCapabilitySpec(
      id: 'background',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Background Service Execution',
      titleAr: 'العمل كخدمة في الخلفية',
      descriptionEn:
          'Run service.quds inside a persistent isolated worker even after closing the UI.',
      descriptionAr:
          'تشغيل service.quds داخل معزول خلفي مستمر حتى بعد إغلاق واجهة التطبيق.',
      iconKey: 'service',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'autostart',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Auto-Start on Boot',
      titleAr: 'التشغيل التلقائي عند بدء النظام',
      descriptionEn:
          'Automatically start this package service whenever Quds Player boots with the OS.',
      descriptionAr:
          'بدء خدمة هذه الحزمة تلقائياً عند إقلاع الجهاز وتشغيل مشغّل قدس.',
      iconKey: 'power',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'notifications',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Local Notifications',
      titleAr: 'الإشعارات المحلية',
      descriptionEn:
          'Post native OS notifications from foreground apps or background services.',
      descriptionAr:
          'إرسال إشعارات محلية أصلية على النظام من التطبيق أو الخدمة الخلفية.',
      iconKey: 'notifications',
      defaultAllowed: false,
      requiresOsPermission: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'alarms',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Scheduled Alarms & Timers',
      titleAr: 'المهام المجدولة والمنبّهات',
      descriptionEn:
          'Schedule host-managed timed triggers and deferred service tasks.',
      descriptionAr:
          'جدولة مهام زمنية ومنبّهات يديرها المشغّل لتنفيذ أوامر محددة لاحقاً.',
      iconKey: 'alarm',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'wakelock',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Keep Device Awake (WakeLock)',
      titleAr: 'منع السكون المؤقت (WakeLock)',
      descriptionEn:
          'Temporarily prevent the screen/CPU from sleeping during long operations.',
      descriptionAr:
          'منع الشاشة أو المعالج من السكون مؤقتاً أثناء العمليات الطويلة.',
      iconKey: 'wakelock',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'clipboard.read',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Read Clipboard',
      titleAr: 'قراءة الحافظة (Clipboard)',
      descriptionEn:
          'Read text currently stored in the system clipboard (sensitive).',
      descriptionAr:
          'قراءة النص المنسوخ حالياً في حافظة النظام (صلاحية حساسة للخصوصية).',
      iconKey: 'clipboard_read',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'clipboard.write',
      group: QudsCapabilityGroup.system,
      risk: QudsCapabilityRisk.low,
      titleEn: 'Write Clipboard',
      titleAr: 'النسخ إلى الحافظة',
      descriptionEn: 'Copy text results or links to the system clipboard.',
      descriptionAr: 'نسخ النتائج أو الروابط إلى حافظة النظام.',
      iconKey: 'clipboard_write',
      defaultAllowed: true,
      supportedPlatforms: _allPlatforms,
    ),

    // ── 2. Network & Local Hosting ──────────────────────────────────────────
    QudsCapabilitySpec(
      id: 'network',
      group: QudsCapabilityGroup.network,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Internet / HTTP Access',
      titleAr: 'الوصول للشبكة والإنترنت (quds:http)',
      descriptionEn: 'Perform outbound HTTP/HTTPS requests via quds:http.',
      descriptionAr: 'إجراء طلبات HTTP/HTTPS خارجية عبر مكتبة quds:http.',
      iconKey: 'wifi',
      defaultAllowed: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'network.lan',
      group: QudsCapabilityGroup.network,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Local Area Network (LAN)',
      titleAr: 'الشبكة المحلية (LAN)',
      descriptionEn:
          'Connect to local network devices, printers, and internal LAN services.',
      descriptionAr:
          'الاتصال بالأجهزة والخدمات داخل الشبكة المنزلية أو المكتبية المحلية.',
      iconKey: 'lan',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'server.local',
      group: QudsCapabilityGroup.network,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Local HTTP Server (127.0.0.1)',
      titleAr: 'خادم محلي (127.0.0.1)',
      descriptionEn:
          'Bind a loopback HTTP server port on this device for local web dashboards & APIs.',
      descriptionAr:
          'فتح منفذ خادم HTTP محلي على الجهاز للوحات التحكم والواجهات البرمجية.',
      iconKey: 'server',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'server.lan',
      group: QudsCapabilityGroup.network,
      risk: QudsCapabilityRisk.critical,
      titleEn: 'LAN-Exposed Server (0.0.0.0)',
      titleAr: 'خادم مكشوف للشبكة المحلية (0.0.0.0)',
      descriptionEn:
          'Expose a local server port to other devices on the same Wi-Fi/LAN network.',
      descriptionAr:
          'إتاحة منفذ الخادم لأجهزة أخرى متصلة بنفس شبكة Wi-Fi أو الشبكة المحلية.',
      iconKey: 'server_lan',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),

    // ── 3. Storage, Files & Security ────────────────────────────────────────
    QudsCapabilitySpec(
      id: 'storage',
      group: QudsCapabilityGroup.storage,
      risk: QudsCapabilityRisk.low,
      titleEn: 'Persistent Key-Value Storage',
      titleAr: 'التخزين المحفوظ (quds:storage)',
      descriptionEn:
          'Store isolated per-instance settings & JSON state in storage.json.',
      descriptionAr:
          'حفظ إعدادات وبيانات النسخة المعزولة بشكل دائم في storage.json.',
      iconKey: 'storage',
      defaultAllowed: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'workdir',
      group: QudsCapabilityGroup.storage,
      risk: QudsCapabilityRisk.low,
      titleEn: 'Isolated WorkDir Filesystem',
      titleAr: 'ملفات مجلد العمل المعزول (quds:workdir)',
      descriptionEn:
          'Read and write files strictly inside this instance sandboxed workDir.',
      descriptionAr:
          'قراءة وكتابة الملفات داخل مجلد العمل المعزول لهذه النسخة فقط.',
      iconKey: 'folder',
      defaultAllowed: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'fs.shared',
      group: QudsCapabilityGroup.storage,
      risk: QudsCapabilityRisk.high,
      titleEn: 'User-Picked External Files',
      titleAr: 'ملفات خارجية باختيار المستخدم',
      descriptionEn:
          'Access external files or folders explicitly selected by the user.',
      descriptionAr:
          'الوصول إلى ملفات أو مجلدات خارجية يختارها المستخدم صراحةً.',
      iconKey: 'folder_shared',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'volumes.shared',
      group: QudsCapabilityGroup.storage,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Shared Volumes (Docker-style)',
      titleAr: 'الأحجام المشتركة بين النسخ (Volumes)',
      descriptionEn:
          'Read and write named shared volumes mounted across multiple instances/packages.',
      descriptionAr:
          'مشاركة ملفات وبيانات بين عدة نسخ أو حزم عبر مجلدات Volumes مشتركة.',
      iconKey: 'volumes',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'keystore',
      group: QudsCapabilityGroup.storage,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Encrypted Secrets Keystore',
      titleAr: 'خزنة الأسرار المشفّرة (Keystore)',
      descriptionEn:
          'Store and retrieve encrypted API keys, tokens, and credentials.',
      descriptionAr:
          'حفظ واسترجاع مفاتيح API والرموز السرية داخل خزنة مشفّرة ومحمية.',
      iconKey: 'key',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'biometrics',
      group: QudsCapabilityGroup.storage,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Biometric / Identity Verification',
      titleAr: 'التحقق البيومتري / تأكيد الهوية',
      descriptionEn:
          'Ask Quds Player to verify user identity before sensitive actions.',
      descriptionAr:
          'طلب تأكيد هوية المستخدم عبر المشغّل قبل العمليات الحساسة.',
      iconKey: 'biometrics',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),

    // ── 4. Hardware, Media & Sensors ────────────────────────────────────────
    QudsCapabilitySpec(
      id: 'camera',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Camera',
      titleAr: 'الكاميرا',
      descriptionEn: 'Capture photos, scan QR codes, or stream camera frames.',
      descriptionAr: 'التقاط الصور أو مسح رموز QR أو الوصول لإطارات الكاميرا.',
      iconKey: 'camera',
      defaultAllowed: false,
      requiresOsPermission: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'microphone',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Microphone',
      titleAr: 'الميكروفون',
      descriptionEn: 'Record voice input or analyze live audio waveforms.',
      descriptionAr: 'تسجيل الصوت أو تحليل الإشارات الصوتية الحية.',
      iconKey: 'mic',
      defaultAllowed: false,
      requiresOsPermission: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'location.foreground',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Location (While In Use)',
      titleAr: 'الموقع الجغرافي (أثناء الاستخدام)',
      descriptionEn: 'Read device GPS/network coordinates while app is open.',
      descriptionAr:
          'قراءة إحداثيات الموقع الجغرافي أثناء استخدام التطبيق فقط.',
      iconKey: 'location',
      defaultAllowed: false,
      requiresOsPermission: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'location.background',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.critical,
      titleEn: 'Location (Background)',
      titleAr: 'الموقع الجغرافي (في الخلفية)',
      descriptionEn: 'Receive location updates inside background services.',
      descriptionAr:
          'تلقي تحديثات الموقع الجغرافي أثناء عمل الخدمة في الخلفية.',
      iconKey: 'location_bg',
      defaultAllowed: false,
      requiresOsPermission: true,
      supportedPlatforms: {'android', 'ios'},
    ),
    QudsCapabilitySpec(
      id: 'sensors',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Motion & Device Sensors',
      titleAr: 'حساسات الحركة والجهاز',
      descriptionEn:
          'Read accelerometer, gyroscope, and compass orientation sensors.',
      descriptionAr: 'قراءة حساسات التسارع والجيروسكوب والبوصلة.',
      iconKey: 'sensors',
      defaultAllowed: false,
      supportedPlatforms: {'android', 'ios', 'linux', 'macos'},
    ),
    QudsCapabilitySpec(
      id: 'bluetooth',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Bluetooth / BLE Devices',
      titleAr: 'البلوتوث وأجهزة BLE',
      descriptionEn:
          'Discover and communicate with nearby Bluetooth printers & IoT sensors.',
      descriptionAr:
          'اكتشاف والتواصل مع الطابعات الحرارية وأجهزة IoT عبر البلوتوث.',
      iconKey: 'bluetooth',
      defaultAllowed: false,
      requiresOsPermission: true,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'usb',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.high,
      titleEn: 'USB Peripherals',
      titleAr: 'ملحقات USB والمنافذ التسلسلية',
      descriptionEn:
          'Access connected USB scanners, serial adapters, and hardware controllers.',
      descriptionAr:
          'التواصل مع أجهزة USB المتصلة كالقارئات والمنافذ التسلسلية.',
      iconKey: 'usb',
      defaultAllowed: false,
      supportedPlatforms: {'android', 'linux', 'macos', 'windows'},
    ),
    QudsCapabilitySpec(
      id: 'audio.background',
      group: QudsCapabilityGroup.hardware,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Background Audio Playback',
      titleAr: 'تشغيل الصوت في الخلفية',
      descriptionEn: 'Continue playing audio/synthesized cues when minimized.',
      descriptionAr: 'استمرار تشغيل الصوت أو التنبيهات عند تصغير التطبيق.',
      iconKey: 'audio',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),

    // ── 5. Inter-Package & Desktop Power ────────────────────────────────────
    QudsCapabilitySpec(
      id: 'ipc.connect',
      group: QudsCapabilityGroup.interpackage,
      risk: QudsCapabilityRisk.high,
      titleEn: 'Cross-Package Service IPC',
      titleAr: 'التواصل مع خدمات حزم أخرى (IPC)',
      descriptionEn:
          'Discover and send IPC commands to background services of other .qapp packages.',
      descriptionAr:
          'اكتشاف وإرسال أوامر IPC إلى الخدمات الخلفية لحزم .qapp أخرى.',
      iconKey: 'ipc',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'intent.open',
      group: QudsCapabilityGroup.interpackage,
      risk: QudsCapabilityRisk.medium,
      titleEn: 'Open External Links & Apps',
      titleAr: 'فتح الروابط والتطبيقات الخارجية',
      descriptionEn:
          'Request the OS to open validated web URLs or external handlers.',
      descriptionAr:
          'طلب فتح روابط ويب موثوقة أو تطبيقات خارجية عبر نظام التشغيل.',
      iconKey: 'open_link',
      defaultAllowed: false,
      supportedPlatforms: _allPlatforms,
    ),
    QudsCapabilitySpec(
      id: 'process.exec',
      group: QudsCapabilityGroup.interpackage,
      risk: QudsCapabilityRisk.critical,
      titleEn: 'System Process Execution (Desktop)',
      titleAr: 'تشغيل أدوات النظام (ديسكتوب فقط)',
      descriptionEn:
          'Execute approved external CLI binaries on Linux, macOS, or Windows.',
      descriptionAr:
          'تشغيل أوامر وأدوات خارجية على أنظمة سطح المكتب فقط (Linux/macOS/Windows).',
      iconKey: 'terminal',
      defaultAllowed: false,
      supportedPlatforms: _desktopOnly,
    ),
  ];

  static final Map<String, QudsCapabilitySpec> _byIdMap = {
    for (final spec in all) spec.id: spec,
  };

  /// Looks up a capability specification by ID (case-insensitive).
  static QudsCapabilitySpec? byId(String id) =>
      _byIdMap[id.trim().toLowerCase()];

  /// All registered capability IDs.
  static List<String> get allIds => [for (final s in all) s.id];

  /// Capabilities supported on [platform] (`android`, `linux`, `macos`, `windows`, `ios`).
  static List<QudsCapabilitySpec> forPlatform(String platform) => [
        for (final s in all)
          if (s.isSupportedOn(platform)) s
      ];

  /// Capabilities belonging to [group].
  static List<QudsCapabilitySpec> byGroup(QudsCapabilityGroup group) => [
        for (final s in all)
          if (s.group == group) s
      ];

  /// Whether [id] is supported on [platform].
  static bool isSupportedOn(String id, String platform) =>
      byId(id)?.isSupportedOn(platform) ?? false;

  /// Whether [id] is allowed by default (`true`) or strictly opt-in (`false`).
  static bool isDefaultAllowed(String id) => byId(id)?.defaultAllowed ?? false;

  /// Extracts all runtime capability IDs declared in a package manifest's
  /// `requiredCapabilities` + `optionalCapabilities` (ignoring module version
  /// pins like `quds:ui@1`, while automatically mapping `quds:storage@1` ->
  /// `storage`, `quds:workdir@1` -> `workdir`, `quds:http@1` -> `network`, and
  /// `mode: service|hybrid` -> `background`, `autoStart` -> `autostart`).
  static List<QudsCapabilitySpec> declaredForManifest({
    required List<String> requiredCapabilities,
    required List<String> optionalCapabilities,
    bool hasBackgroundService = false,
    bool autoStart = false,
  }) {
    final ids = <String>{};
    if (hasBackgroundService) ids.add('background');
    if (autoStart) ids.add('autostart');

    void addEntry(String raw) {
      final clean = raw.trim().toLowerCase();
      if (clean.isEmpty) return;
      final base = clean.contains('@') ? clean.split('@').first : clean;
      if (_byIdMap.containsKey(base)) {
        ids.add(base);
        return;
      }
      if (base == 'quds:storage') ids.add('storage');
      if (base == 'quds:workdir') ids.add('workdir');
      if (base == 'quds:http' || base == 'quds:net') ids.add('network');
      if (base == 'quds:lan') ids.add('network.lan');
      if (base == 'quds:audio') ids.add('audio.background');
    }

    for (final c in requiredCapabilities) {
      addEntry(c);
    }
    for (final c in optionalCapabilities) {
      addEntry(c);
    }

    // Always include baseline sandbox capabilities if none declared
    if (ids.isEmpty) {
      ids.addAll(const ['storage', 'workdir', 'network']);
    }

    return [
      for (final s in all)
        if (ids.contains(s.id)) s
    ];
  }
}
