import 'dart:typed_data';

import 'package:quds/interpreter.dart';

/// Reads a `.quds` source file by relative project path (e.g. from Flutter
/// `rootBundle.loadString` in the app or `File.readAsString` in tests).
typedef QudsAssetTextLoader = Future<String> Function(String assetPath);

/// Metadata describing an OTA `.quds` package stored under `quds/ota_releases/`.
class HorizonOtaReleaseSpec {
  const HorizonOtaReleaseSpec({
    required this.version,
    required this.assetDir,
    required this.titleAr,
    required this.titleEn,
    required this.summaryAr,
    required this.summaryEn,
    required this.highlightsAr,
    required this.levelCount,
    required this.badgeColorHex,
    this.isFaultyDemo = false,
  });

  final String version;
  final String assetDir;
  final String titleAr;
  final String titleEn;
  final String summaryAr;
  final String summaryEn;
  final List<String> highlightsAr;
  final int levelCount;
  final int badgeColorHex;
  final bool isFaultyDemo;

  List<String> get qudsFiles => const ['main.quds', 'hud.quds'];
}

/// Catalog of real `.quds` CodePush packages bundled in `quds/ota_releases/`
/// so players and developers can simulate live OTA pushes offline on Android.
const List<HorizonOtaReleaseSpec> horizonOtaCatalog = [
  HorizonOtaReleaseSpec(
    version: '1.1.0',
    assetDir: 'quds/ota_releases/v1_1_0',
    titleAr: 'توسعة العاصفة الشمسية v1.1.0',
    titleEn: 'Solar Storm Expansion v1.1.0',
    summaryAr:
        '+المرحلتان 3 و4 (بركان المدار + قلعة النجوم) + واجهة quds:ui ذهبية + منتقي مراحل وتيربو وكومبو!',
    summaryEn:
        '+Levels 3 & 4 (Lava Core & Star Citadel) + Royal Gold quds:ui HUD + Stage Picker, Turbo & Combo!',
    highlightsAr: [
      'يُحدّث main.quds: إضافة المرحلة 3 (بركان المدار بحمم magma_lava.jpg) والمرحلة 4 (قلعة النجوم)',
      'يُحدّث hud.quds: تغيير واجهة quds:ui بالكامل إلى الثيم الذهبي + منتقي المراحل (1..4)',
      'إضافة زر التيربو ⚡ لتحطيم العقبات وشريط النيترو وشارة COMBO ×5',
    ],
    levelCount: 4,
    badgeColorHex: 0xFFD97706,
  ),
  HorizonOtaReleaseSpec(
    version: '1.2.0',
    assetDir: 'quds/ota_releases/v1_2_0',
    titleAr: 'توسعة النيون السيبراني v1.2.0',
    titleEn: 'Cyber Overdrive v1.2.0',
    summaryAr:
        '+المرحلة 5 السيبرانية + مدفع بلازما 3D لتفجير العقبات + واجهة quds:ui Cyberpunk بنفسجية!',
    summaryEn:
        '+Level 5 Cyber Overdrive + Twin 3D Plasma Laser Cannon + Neon Violet Cyberpunk quds:ui HUD!',
    highlightsAr: [
      'يُحدّث main.quds: إضافة المرحلة 5 (المسار السيبراني بخامة cyber_grid.jpg) ومدفع الليزر 3D',
      'يُحدّث hud.quds: واجهة Cyberpunk البنفسجية + منتقي (1..5) + عدّاد التدمير 💥 + زر 🔥 ليزر 3D',
      'يُطبّق التحديث عبر Delta Patch فعلي على ملفات .quds داخل الحزمة الموقّعة',
    ],
    levelCount: 5,
    badgeColorHex: 0xFF9333EA,
  ),
  HorizonOtaReleaseSpec(
    version: '1.3.0-broken',
    assetDir: 'quds/ota_releases/v1_3_0_broken',
    titleAr: 'تجربة تحديث معطوب v1.3.0 (Auto-Rollback)',
    titleEn: 'Faulty Release Demo v1.3.0 (Auto-Rollback)',
    summaryAr:
        'يدفع ملف main.quds موقّع ينهار وقت التشغيل — لمشاهدة CodePush يحظره ويتراجع تلقائياً!',
    summaryEn:
        'Pushes a signed main.quds that crashes on boot — watch CodePush blacklist it & auto-rollback!',
    highlightsAr: [
      'يجتاز التوقيع Ed25519 ثم ينهار أثناء التشغيل (قسمة على صفر متعمّدة في main.quds)',
      'يلتقط QudsCodePushClient الانهيار، يحظر الإصدار محلياً (Blacklist)، ويسجل Telemetry',
      'يعود فورياً للـ Slot السليم السابق بدون أن يتوقف التطبيق أو تُفقد اللعبة!',
    ],
    levelCount: 5,
    badgeColorHex: 0xFFDC2626,
    isFaultyDemo: true,
  ),
];

/// Snapshot of the latest declarative `quds:ui` HUD & screen trees published by `hud.quds`.
class HorizonUiSnapshot {
  const HorizonUiSnapshot({
    this.introScreen,
    this.topHud,
    this.bottomControls,
    this.gameOverCard,
    this.theme = const {
      'version': '1.0.0',
      'editionAr': 'الإصدار الأصلي v1.0',
      'editionEn': 'Baseline v1.0',
      'primary': 0xFF06B6D4,
      'accent': 0xFF14B8A6,
      'maxStages': 2,
    },
  });

  final Map<Object?, Object?>? introScreen;
  final Map<Object?, Object?>? topHud;
  final Map<Object?, Object?>? bottomControls;
  final Map<Object?, Object?>? gameOverCard;
  final Map<String, Object?> theme;

  String get version => '${theme['version'] ?? '1.0.0'}';
  String get editionAr => '${theme['editionAr'] ?? 'الإصدار الأصلي v1.0'}';
  String get editionEn => '${theme['editionEn'] ?? 'Baseline v1.0'}';
  int get primaryHex => (theme['primary'] as num?)?.toInt() ?? 0xFF06B6D4;
  int get accentHex => (theme['accent'] as num?)?.toInt() ?? 0xFF14B8A6;
  int get maxStages => (theme['maxStages'] as num?)?.toInt() ?? 2;
}

/// Thin native bridge registered as `host:horizon` inside [QudsSession].
/// Survives `session.clear()` during CodePush hot-swaps and rollbacks!
class HorizonHostBridge {
  HorizonHostBridge({
    required this.textures,
    this.onHaptic,
    this.language = 'ar',
  });

  final Map<String, String> textures;
  final void Function(String kind)? onHaptic;
  String language;

  String _pendingCommand = '';
  HorizonUiSnapshot latestUi = const HorizonUiSnapshot();

  void enqueueCommand(String cmd) {
    _pendingCommand = cmd;
  }

  QudsHostModule toHostModule() {
    final b = QudsHostModule.builder(
      'host:horizon',
      description:
          'Native texture, input, haptic, and quds:ui bridge for Quds Horizon 3D.',
    );

    b.function('tex', (pos, named, _) {
      final name = '${named['name'] ?? (pos.isNotEmpty ? pos[0] : 'road')}';
      return textures[name] ?? textures['road'] ?? '';
    });

    b.function('pollCommand', (pos, named, _) {
      final cmd = _pendingCommand;
      _pendingCommand = '';
      return cmd;
    });

    b.function('lang', (pos, named, _) => language);

    b.function('haptic', (pos, named, _) {
      final kind = '${named['kind'] ?? (pos.isNotEmpty ? pos[0] : 'light')}';
      onHaptic?.call(kind);
      return null;
    });

    b.function('publishUi', (pos, named, _) {
      final top = pos.isNotEmpty && pos[0] is Map
          ? Map<Object?, Object?>.from(pos[0] as Map)
          : null;
      final bottom = pos.length > 1 && pos[1] is Map
          ? Map<Object?, Object?>.from(pos[1] as Map)
          : null;
      final over = pos.length > 2 && pos[2] is Map
          ? Map<Object?, Object?>.from(pos[2] as Map)
          : null;
      final rawTheme = pos.length > 3 && pos[3] is Map ? pos[3] as Map : null;
      final intro = pos.length > 4 && pos[4] is Map
          ? Map<Object?, Object?>.from(pos[4] as Map)
          : null;
      final theme = <String, Object?>{
        ...latestUi.theme,
        if (rawTheme != null)
          for (final e in rawTheme.entries) '${e.key}': e.value,
      };
      latestUi = HorizonUiSnapshot(
        introScreen: intro,
        topHud: top,
        bottomControls: bottom,
        gameOverCard: over,
        theme: theme,
      );
      return null;
    });

    return b.build();
  }
}

/// Real in-process CodePush Server + Transport backed by real `.quds` project
/// files, RFC 8032 Ed25519 signed `.qbc` binary bundles, and compact Delta patches.
class HorizonSimulatedCodePushServer implements QudsCodePushTransport {
  HorizonSimulatedCodePushServer._({
    required this.keys,
    required this.loadText,
    required Uint8List baselineBytes,
    required QbcBundle baselineBundle,
  }) : _baselineBytes = baselineBytes {
    _rawBundles['1.0.0'] = baselineBundle;
    _bundles['1.0.0'] = baselineBytes;
  }

  /// Loads `quds/baseline/main.quds` and `quds/baseline/hud.quds` and compiles
  /// the signed baseline `.qbc` bundle.
  static Future<HorizonSimulatedCodePushServer> create(
    QudsAssetTextLoader loadText,
  ) async {
    final keys = generateEd25519KeyPair();
    final baselineFiles = await _loadQudsDirectory(loadText, 'quds/baseline');
    final bundle = QbcBundle.compileFromSources(
      entryPoint: 'main.quds',
      files: baselineFiles,
      metadata: {'name': 'quds_horizon_3d', 'version': '1.0.0'},
    );
    final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
    return HorizonSimulatedCodePushServer._(
      keys: keys,
      loadText: loadText,
      baselineBytes: bytes,
      baselineBundle: bundle,
    );
  }

  static Future<Map<String, String>> _loadQudsDirectory(
    QudsAssetTextLoader loadText,
    String dir,
  ) async {
    final mainSrc = await loadText('$dir/main.quds');
    final hudSrc = await loadText('$dir/hud.quds');
    return {
      'main.quds': mainSrc,
      'hud.quds': hudSrc,
    };
  }

  final QudsEd25519KeyPair keys;
  final QudsAssetTextLoader loadText;
  final Uint8List _baselineBytes;

  Uint8List get baselineBytes => _baselineBytes;

  final Map<String, QudsCodePushReleaseManifest> _manifests = {};
  final Map<String, Uint8List> _bundles = {};
  final Map<String, QbcBundle> _rawBundles = {};
  String? _activeReleaseId;

  final List<String> telemetryLog = [];

  /// Loads the real `.quds` files from [spec.assetDir], compiles them into a
  /// signed `.qbc` bundle, signs the release manifest with Ed25519, and marks
  /// it live on the simulated CodePush server.
  Future<QudsCodePushReleaseManifest> publishSpec(
    HorizonOtaReleaseSpec spec,
  ) async {
    final files = await _loadQudsDirectory(loadText, spec.assetDir);
    final bundle = QbcBundle.compileFromSources(
      entryPoint: 'main.quds',
      files: files,
      metadata: {'name': 'quds_horizon_3d', 'version': spec.version},
    );
    final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
    final manifest = QudsCodePushReleaseManifest(
      appId: 'quds_horizon_3d',
      channel: 'prod',
      releaseId: spec.version,
      version: spec.version,
      minNativeVersion: '1.0.0',
      rolloutPercent: 100,
      activationMode: QudsCodePushActivationMode.immediateHotSwap,
      bundleSha256: qudsSha256Hex(bytes),
      bundleSizeBytes: bytes.length,
      fileHashes: bundle.computeFileHashes(),
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
    ).sign(keys.seed);

    _rawBundles[spec.version] = bundle;
    _manifests[spec.version] = manifest;
    _bundles[spec.version] = bytes;
    _activeReleaseId = spec.version;
    return manifest;
  }

  void clearActiveRemoteRelease() {
    _activeReleaseId = null;
  }

  @override
  Future<QudsCodePushCheckResponse> checkUpdate({
    required String appId,
    required String channel,
    required String nativeVersion,
    required int hostApiVersion,
    required String deviceId,
    String? currentReleaseId,
    Set<String> blacklistedReleases = const {},
  }) async {
    final id = _activeReleaseId;
    if (id == null ||
        id == currentReleaseId ||
        blacklistedReleases.contains(id)) {
      return const QudsCodePushCheckResponse(updateAvailable: false);
    }
    final manifest = _manifests[id];
    if (manifest == null) {
      return const QudsCodePushCheckResponse(updateAvailable: false);
    }
    final canDelta =
        currentReleaseId != null && _rawBundles.containsKey(currentReleaseId);
    return QudsCodePushCheckResponse(
      updateAvailable: true,
      manifest: manifest,
      downloadPath: '/releases/$id.qbc',
      deltaPath: canDelta ? '/delta/$currentReleaseId/$id' : null,
    );
  }

  @override
  Future<Uint8List> downloadReleaseBytes({
    required String appId,
    required String releaseId,
    int rangeStartByte = 0,
  }) async {
    final bytes = _bundles[releaseId];
    if (bytes == null) return Uint8List(0);
    if (rangeStartByte <= 0) return bytes;
    if (rangeStartByte >= bytes.length) return Uint8List(0);
    return Uint8List.sublistView(bytes, rangeStartByte);
  }

  @override
  Future<QudsCodePushDeltaPatch?> downloadDeltaPatch({
    required String appId,
    required String fromReleaseId,
    required String toReleaseId,
  }) async {
    final fromB = _rawBundles[fromReleaseId];
    final toB = _rawBundles[toReleaseId];
    if (fromB == null || toB == null) return null;
    return QudsCodePushDeltaPatch.compute(
      fromReleaseId: fromReleaseId,
      toReleaseId: toReleaseId,
      base: fromB,
      target: toB,
    );
  }

  @override
  Future<void> reportBootOutcome({
    required String appId,
    required String channel,
    required String releaseId,
    required String deviceId,
    required bool succeeded,
    String? errorMessage,
  }) async {
    final tag = succeeded ? 'BOOT_OK' : 'ROLLBACK';
    telemetryLog.insert(
      0,
      '[$tag] v$releaseId${errorMessage != null ? ' — $errorMessage' : ''}',
    );
  }
}
