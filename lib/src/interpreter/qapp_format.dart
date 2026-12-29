/// **Quds `.qapp` Executable Application Package Format (`QAPP1`)** — 100% Pure Dart.
///
/// Compact, tamper-evident runtime bundle designed for end-user execution on
/// **Quds Runtime Core** (headless CLI/Web) and **Quds Player** (Flutter UI / 2D / 3D
/// on Android, iOS, Windows, Linux, and macOS).
///
/// Distinct from `.qpkg` (editable developer/library source package):
/// - Embeds an **O(1) fast-extractable PNG app icon** directly in the binary header
///   so OS file managers (Windows/Linux/macOS thumbnails) and Quds Player libraries
///   can display each `.qapp`'s custom icon without decoding the payload.
/// - Enforces strict **runtime version & capability compatibility** (`minRuntime`,
///   `maxRuntime`, `languageSpec`, `bytecodeAbi`, `runtimeType`, `profile`,
///   `requiredCapabilities`, `optionalCapabilities`) before executing a single line.
/// - Supports **automatic ABI upgrade**: when a newer runtime opens an older `.qapp`
///   containing `.quds` fallback sources, it recompiles `.qbc` seamlessly.
///
/// Binary layout (`QAPP1`, 46-byte fixed header + icon + payload + optional Ed25519 trailer):
/// - `[0..4]`         Magic header: `Q A P P 0x01` (5 bytes)
/// - `[5]`            Flags:
///                      `bit0` = Ed25519 signed
///                      `bit1` = has Tier-1 compiled bytecode
///                      `bit2` = has embedded PNG app icon
///                      `bit3` = includes `.quds` source fallback for ABI upgrades
/// - `[6..37]`        SHA-256 of canonical payload (32 bytes)
/// - `[38..41]`       `uint32` BE embedded PNG icon byte length `I` (0 if none)
/// - `[42..45]`       `uint32` BE canonical payload byte length `L`
/// - `[46..46+I-1]`   Raw embedded PNG icon bytes (fast-path readable in O(1))
/// - `[46+I..+L-1]`   Canonical payload:
///                      - `manifestJson` (`uint32` len + UTF-8 JSON)
///                      - `metadataJson` (`uint32` len + UTF-8 JSON)
///                      - `createdAtIso` (`uint32` len + UTF-8)
///                      - `qbcBytes`     (`uint32` len + embedded `.qbc` bundle bytes)
///                      - `assets`       (`uint32` count, sorted by path: path + raw bytes)
/// - Optional trailer (when `bit0 == 1`, 96 bytes):
///   - `[+0..+31]`    Ed25519 signer public key (32 bytes)
///   - `[+32..+95]`   Ed25519 signature over `bytes[0 .. 46+I+L-1]` (64 bytes)
library;

import 'dart:convert';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import 'capability_catalog.dart';
import 'qbc_format.dart';
import 'workspace.dart';

/// Current Quds Runtime identity used for `.qapp` / `.qpkg` compatibility checks.
class QudsRuntimeInfo {
  const QudsRuntimeInfo({
    required this.runtimeVersion,
    this.languageSpec = '1.2',
    this.bytecodeAbi = 1,
    this.hostType = QudsRuntimeType.ui,
    this.profile = 'arcade',
    this.capabilities = const {
      'quds:math': 1,
      'quds:viz': 2,
      'quds:engine3d': 2,
      'quds:physics': 1,
      'quds:audio': 1,
      'quds:assets': 1,
      'quds:ui': 1,
      'quds:storage': 1,
      'quds:workdir': 1,
      'quds:lan': 1,
      'quds:data': 1,
      'quds:game': 1,
      'quds:pen': 1,
      'quds:web': 1,
      'quds:runtime': 1,
      'quds:channels': 1,
      'quds:replay': 1,
      'quds:signals': 1,
      'quds:workers': 1,
      'quds:streams': 1,
      'quds:table': 1,
      'quds:shader': 1,
      'quds:audit': 1,
      'quds:mcp': 1,
      // Canonical Host-enforced capabilities (QudsCapabilityCatalog)
      'background': 1,
      'autostart': 1,
      'notifications': 1,
      'alarms': 1,
      'wakelock': 1,
      'clipboard.read': 1,
      'clipboard.write': 1,
      'network': 1,
      'network.lan': 1,
      'server.local': 1,
      'server.lan': 1,
      'storage': 1,
      'workdir': 1,
      'fs.shared': 1,
      'volumes.shared': 1,
      'keystore': 1,
      'biometrics': 1,
      'camera': 1,
      'microphone': 1,
      'location.foreground': 1,
      'location.background': 1,
      'sensors': 1,
      'bluetooth': 1,
      'usb': 1,
      'audio.background': 1,
      'ipc.connect': 1,
      'intent.open': 1,
      'process.exec': 1,
    },
    this.targetPlatform,
    this.kernelId,
    this.kernelVersion,
  });

  /// Default current Quds Player (full Flutter UI + 2D/3D/Audio) runtime info.
  static const QudsRuntimeInfo currentPlayer = QudsRuntimeInfo(
    runtimeVersion: '1.2.0',
    languageSpec: '1.2',
    bytecodeAbi: 1,
    hostType: QudsRuntimeType.ui,
    profile: 'arcade',
  );

  /// Default current Quds Runtime Core (headless CLI/Web, zero Flutter).
  static const QudsRuntimeInfo currentCore = QudsRuntimeInfo(
    runtimeVersion: '1.2.0',
    languageSpec: '1.2',
    bytecodeAbi: 1,
    hostType: QudsRuntimeType.core,
    profile: 'core',
    capabilities: {
      'quds:math': 1,
      'quds:data': 1,
      'quds:assets': 1,
      'quds:storage': 1,
      'quds:workdir': 1,
      'quds:lan': 1,
      'quds:web': 1,
      'quds:runtime': 1,
      'quds:replay': 1,
      'quds:signals': 1,
      'quds:workers': 1,
      'quds:streams': 1,
      'quds:table': 1,
      'quds:shader': 1,
      'quds:audit': 1,
      'quds:mcp': 1,
      'background': 1,
      'autostart': 1,
      'alarms': 1,
      'network': 1,
      'network.lan': 1,
      'server.local': 1,
      'server.lan': 1,
      'storage': 1,
      'workdir': 1,
      'volumes.shared': 1,
      'keystore': 1,
      'ipc.connect': 1,
      'process.exec': 1,
    },
  );

  /// Returns a copy bound to a specific host OS platform (`android`, `ios`,
  /// `windows`, `linux`, `macos`, `web`) for strict platform enforcement.
  QudsRuntimeInfo withPlatform(String platform) {
    final norm = platform.trim().toLowerCase();
    final filteredCaps = <String, int>{};
    for (final e in capabilities.entries) {
      final spec = QudsCapabilityCatalog.byId(e.key);
      if (spec != null && !spec.isSupportedOn(norm)) {
        continue;
      }
      filteredCaps[e.key] = e.value;
    }
    return QudsRuntimeInfo(
      runtimeVersion: runtimeVersion,
      languageSpec: languageSpec,
      bytecodeAbi: bytecodeAbi,
      hostType: hostType,
      profile: profile,
      capabilities: filteredCaps,
      targetPlatform: norm,
      kernelId: kernelId,
      kernelVersion: kernelVersion,
    );
  }

  final String runtimeVersion;
  final String languageSpec;
  final int bytecodeAbi;
  final QudsRuntimeType hostType;
  final String profile;

  /// Map of capability URI -> supported API version (e.g. `{'quds:viz': 2}`).
  final Map<String, int> capabilities;

  /// Optional normalized OS identifier (`android`, `ios`, `windows`, `linux`, `macos`, `web`).
  final String? targetPlatform;

  /// Optional custom host kernel identifier (e.g. `'quds_matlab'`).
  final String? kernelId;

  /// Optional custom host kernel SemVer (e.g. `'1.0.0'`).
  final String? kernelVersion;
}

/// Target runtime host class required by a `.qapp` package.
enum QudsRuntimeType {
  /// Headless CLI / Server / Web runtime (does not require Flutter UI).
  core('core'),

  /// Visual Flutter UI + 2D/3D/Audio Player runtime (`Quds Player`).
  ui('ui');

  const QudsRuntimeType(this.id);
  final String id;

  static QudsRuntimeType fromId(String? raw) {
    if (raw == 'core') return QudsRuntimeType.core;
    return QudsRuntimeType.ui;
  }
}

/// Execution mode of a `.qapp` package image.
enum QudsAppMode {
  /// Standard interactive foreground application (default).
  app('app'),

  /// Pure headless background service (no foreground UI; managed via Services).
  service('service'),

  /// Dual-part package: persistent background service (`serviceEntry`) paired
  /// with an interactive control UI (`entryPoint`) connected via host IPC.
  hybrid('hybrid');

  const QudsAppMode(this.id);
  final String id;

  static QudsAppMode fromId(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'service':
        return QudsAppMode.service;
      case 'hybrid':
        return QudsAppMode.hybrid;
      default:
        return QudsAppMode.app;
    }
  }
}

/// Automatic restart policy for background service instances (Docker/systemd style).
enum QudsRestartPolicy {
  no('no'),
  onFailure('onFailure'),
  always('always');

  const QudsRestartPolicy(this.id);
  final String id;

  static QudsRestartPolicy fromId(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'always':
        return QudsRestartPolicy.always;
      case 'onfailure':
      case 'on-failure':
      case 'on_failure':
        return QudsRestartPolicy.onFailure;
      default:
        return QudsRestartPolicy.no;
    }
  }
}

/// Declarative runtime & ABI compatibility constraints inside a `.qapp` or `.qpkg` manifest.
class QudsRuntimeCompatibility {
  const QudsRuntimeCompatibility({
    this.minRuntime = '1.2.0',
    this.maxRuntime,
    this.languageSpec = '1.2',
    this.bytecodeAbi = 1,
  });

  /// Minimum Quds Runtime version required (inclusive SemVer, e.g. `'1.2.0'`).
  final String minRuntime;

  /// Optional upper bound (exclusive if prefixed with `<`, e.g. `'<2.0.0'`, or inclusive).
  final String? maxRuntime;

  /// Quds language specification target (e.g. `'1.2'`).
  final String languageSpec;

  /// Bytecode instruction-set ABI version used when precompiling `.qbc`.
  final int bytecodeAbi;

  Map<String, Object?> toJson() => {
        'minRuntime': minRuntime,
        if (maxRuntime != null) 'maxRuntime': maxRuntime,
        'languageSpec': languageSpec,
        'bytecodeAbi': bytecodeAbi,
      };

  static QudsRuntimeCompatibility fromJson(Map<String, Object?>? json) {
    if (json == null) return const QudsRuntimeCompatibility();
    return QudsRuntimeCompatibility(
      minRuntime: '${json['minRuntime'] ?? '1.0.0'}',
      maxRuntime: json['maxRuntime'] as String?,
      languageSpec: '${json['languageSpec'] ?? '1.2'}',
      bytecodeAbi: (json['bytecodeAbi'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Result of checking whether a `.qapp` / `.qpkg` can run on a given [QudsRuntimeInfo].
class QudsCompatibilityReport {
  const QudsCompatibilityReport({
    required this.compatible,
    this.errors = const [],
    this.warnings = const [],
    this.missingRequiredCapabilities = const [],
    this.missingOptionalCapabilities = const [],
    this.needsRuntimeUpgrade = false,
    this.needsSourceRecompile = false,
    this.unsupportedPlatform = false,
    this.unsupportedKernel = false,
    this.requiredMinRuntime,
    this.installedRuntime,
    this.requiredPlatforms = const [],
    this.currentPlatform,
    this.requiredKernel,
    this.activeKernel,
  });

  final bool compatible;
  final List<String> errors;
  final List<String> warnings;
  final List<String> missingRequiredCapabilities;
  final List<String> missingOptionalCapabilities;
  final bool needsRuntimeUpgrade;
  final bool needsSourceRecompile;
  final bool unsupportedPlatform;
  final bool unsupportedKernel;
  final String? requiredMinRuntime;
  final String? installedRuntime;
  final List<String> requiredPlatforms;
  final String? currentPlatform;
  final String? requiredKernel;
  final String? activeKernel;

  String userMessage({bool isArabic = false}) {
    if (compatible) {
      if (needsSourceRecompile) {
        return isArabic
            ? 'متوافق (سيُعاد ترجمة الكود تلقائياً لنسخة المشغّل الحديثة $installedRuntime)'
            : 'Compatible (auto-recompiling bytecode for runtime $installedRuntime)';
      }
      return isArabic ? 'متوافق تماماً مع هذا المشغّل' : 'Fully compatible';
    }
    if (unsupportedKernel) {
      final active = (activeKernel == null || activeKernel!.isEmpty)
          ? (isArabic ? 'المشغّل العام' : 'generic Quds Runtime')
          : activeKernel!;
      return isArabic
          ? 'تتطلب هذه الحزمة نواة `$requiredKernel`، بينما النواة النشطة حالياً هي `$active`.'
          : 'This package requires host kernel `$requiredKernel`, but active host is `$active`.';
    }
    if (unsupportedPlatform) {
      final allowed = requiredPlatforms.join(', ');
      return isArabic
          ? 'هذه الحزمة مخصّصة للبيئات: ($allowed) فقط — جهازك الحالي يعمل على ($currentPlatform).'
          : 'This package targets ($allowed) only — your current host platform is ($currentPlatform).';
    }
    if (needsRuntimeUpgrade) {
      return isArabic
          ? 'تتطلب هذه الحزمة مشغّل قدس $requiredMinRuntime أو أحدث (المثبّت لديك: $installedRuntime). يُرجى تحديث المشغّل.'
          : 'This app requires Quds Runtime $requiredMinRuntime or newer (installed: $installedRuntime). Please update Quds Runtime.';
    }
    return errors.join('; ');
  }
}

/// Machine-readable exception thrown when decoding, verifying, or validating a `.qapp`.
class QappException implements Exception {
  const QappException(this.code, this.message);

  /// Error codes:
  /// - `QAPP01`: Invalid magic / unsupported container version / truncated header
  /// - `QAPP02`: Corrupt payload or SHA-256 checksum mismatch
  /// - `QAPP03`: Missing, invalid, or untrusted Ed25519 signature
  /// - `QAPP04`: Invalid manifest or missing entry point
  /// - `QAPP05`: Embedded `.qbc` bundle or bytecode verification failed
  /// - `QAPP06`: Capability grant policy violation
  /// - `QAPP07`: Runtime version, runtimeType, or ABI incompatibility
  final String code;
  final String message;

  @override
  String toString() => 'QappException($code): $message';
}

/// Declarative application manifest embedded inside every `.qapp` file.
class QudsAppManifest {
  const QudsAppManifest({
    required this.id,
    required this.name,
    this.nameAr = '',
    required this.version,
    this.author = '',
    this.description = '',
    this.descriptionAr = '',
    this.category = 'app',
    this.tags = const [],
    this.accentColor = '#2DD4BF',
    this.entryPoint = 'main.quds',
    this.hostType = QudsRuntimeType.ui,
    this.profile = 'ui',
    this.compatibility = const QudsRuntimeCompatibility(),
    this.requiredCapabilities = const [],
    this.optionalCapabilities = const [],
    this.supportedPlatforms = allPlatforms,
    this.compactControls = false,
    this.preferredOrientation = 'auto',
    this.iconPath,
    this.mode = QudsAppMode.app,
    this.serviceEntry,
    this.autoStart = false,
    this.showInLauncher = true,
    this.multiInstance = false,
    this.restartPolicy = QudsRestartPolicy.no,
    this.defaultEnv = const {},
    this.targetKernel,
    this.minKernelVersion,
  });

  /// Canonical list of all supported Quds host platforms.
  static const List<String> allPlatforms = [
    'android',
    'ios',
    'windows',
    'linux',
    'macos',
  ];

  /// Trims, strips leading `#`, and deduplicates tag strings case-insensitively.
  static List<String> normalizeTags(Iterable<String> raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final entry in raw) {
      var clean = entry.trim();
      while (clean.startsWith('#')) {
        clean = clean.substring(1).trim();
      }
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (seen.add(key)) {
        out.add(clean);
      }
    }
    return out;
  }

  /// Parses a comma/Arabic-comma/semicolon-separated tag string into clean tags.
  static List<String> parseTagsString(String raw) {
    if (raw.trim().isEmpty) return const [];
    final parts = raw.split(RegExp(r'[,،;\n]+'));
    return normalizeTags(parts);
  }

  final String id;
  final String name;
  final String nameAr;
  final String version;
  final String author;
  final String description;
  final String descriptionAr;
  final String category;

  /// Optional general-purpose tags for organizing and filtering `.qapp` bundles
  /// inside Quds Player (e.g. `['math', '3d', 'tools']` or `['رياضيات', 'تعليمي']`).
  final List<String> tags;
  final String accentColor;
  final String entryPoint;
  final QudsRuntimeType hostType;
  final String profile;
  final QudsRuntimeCompatibility compatibility;

  /// Required capabilities, optionally versioned with `@api` (e.g. `quds:viz@2`).
  final List<String> requiredCapabilities;

  /// Optional capabilities that degrade gracefully when absent.
  final List<String> optionalCapabilities;

  /// Target platforms where this `.qapp` is allowed to run (e.g. `['windows']`,
  /// `['android', 'ios']`, or all 5 platforms).
  final List<String> supportedPlatforms;
  final bool compactControls;
  final String preferredOrientation;
  final String? iconPath;

  /// Execution mode: standard foreground `app`, pure headless `service`, or
  /// dual-part `hybrid` (persistent background service + interactive control UI).
  final QudsAppMode mode;

  /// Entry point `.quds` file for the background service isolate when [mode]
  /// is `service` or `hybrid` (e.g. `'service.quds'`).
  final String? serviceEntry;

  /// Requests automatic start when Quds Player boots (only honored if the user
  /// grants the `autostart` + `background` host permissions in Quds Player).
  final bool autoStart;

  /// Controls whether this package appears in the main launcher app grid.
  /// Pure background services can set this to `false` to live cleanly inside
  /// the Services & Instances manager.
  final bool showInLauncher;

  /// Allows instantiating multiple isolated Docker-style instances (each with
  /// its own `instanceId`, `workDir`, `storage.json`, and `env`) from this image.
  final bool multiInstance;

  /// Automatic restart policy for background service isolates.
  final QudsRestartPolicy restartPolicy;

  /// Default key/value environment configuration template for instances of this image.
  final Map<String, String> defaultEnv;

  /// Optional custom host kernel ID required by this `.qapp` (e.g. `'quds_matlab'`).
  final String? targetKernel;

  /// Optional minimum SemVer version of [targetKernel] (e.g. `'1.0.0'`).
  final String? minKernelVersion;

  bool get hasBackgroundService =>
      mode == QudsAppMode.service || mode == QudsAppMode.hybrid;

  bool get hasForegroundUi =>
      mode == QudsAppMode.app || mode == QudsAppMode.hybrid;

  String get effectiveServiceEntry =>
      (serviceEntry != null && serviceEntry!.trim().isNotEmpty)
          ? serviceEntry!.trim()
          : (mode == QudsAppMode.service ? entryPoint : 'service.quds');

  bool supportsPlatform(String? platform) {
    if (platform == null || platform.trim().isEmpty) return true;
    if (supportedPlatforms.isEmpty) return true;
    final p = platform.trim().toLowerCase();
    for (final raw in supportedPlatforms) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'all' || norm == '*' || norm == p) return true;
      if (norm == 'desktop' &&
          (p == 'windows' || p == 'linux' || p == 'macos')) {
        return true;
      }
      if (norm == 'mobile' && (p == 'android' || p == 'ios')) {
        return true;
      }
    }
    return false;
  }

  String platformBadge({bool isArabic = false}) {
    final norm = supportedPlatforms.map((e) => e.toLowerCase()).toSet();
    final hasMobile = norm.contains('all') ||
        norm.contains('mobile') ||
        norm.contains('android') ||
        norm.contains('ios');
    final hasDesktop = norm.contains('all') ||
        norm.contains('desktop') ||
        norm.contains('windows') ||
        norm.contains('linux') ||
        norm.contains('macos');
    if (norm.contains('all') || (hasMobile && hasDesktop && norm.length >= 4)) {
      return isArabic ? 'جوال + ديسكتوب' : 'Mobile + Desktop';
    }
    return supportedPlatforms.join(' · ');
  }

  String displayName({bool isArabic = false}) =>
      (isArabic && nameAr.trim().isNotEmpty) ? nameAr : name;

  String displayDescription({bool isArabic = false}) =>
      (isArabic && descriptionAr.trim().isNotEmpty)
          ? descriptionAr
          : description;

  Map<String, Object?> toJson() => {
        'format': 'qapp',
        'id': id,
        'name': name,
        if (nameAr.isNotEmpty) 'nameAr': nameAr,
        'version': version,
        'author': author,
        'description': description,
        if (descriptionAr.isNotEmpty) 'descriptionAr': descriptionAr,
        'category': category,
        if (tags.isNotEmpty) 'tags': normalizeTags(tags),
        'accentColor': accentColor,
        'entryPoint': entryPoint,
        'runtimeType': hostType.id,
        'profile': profile,
        'compatibility': compatibility.toJson(),
        'requiredCapabilities': requiredCapabilities,
        'optionalCapabilities': optionalCapabilities,
        'supportedPlatforms': supportedPlatforms,
        'compactControls': compactControls,
        'preferredOrientation': preferredOrientation,
        if (iconPath != null) 'iconPath': iconPath,
        if (mode != QudsAppMode.app) 'mode': mode.id,
        if (serviceEntry != null && serviceEntry!.trim().isNotEmpty)
          'serviceEntry': serviceEntry!.trim(),
        if (autoStart) 'autoStart': true,
        if (!showInLauncher) 'showInLauncher': false,
        if (multiInstance) 'multiInstance': true,
        if (restartPolicy != QudsRestartPolicy.no)
          'restartPolicy': restartPolicy.id,
        if (defaultEnv.isNotEmpty) 'defaultEnv': defaultEnv,
        if (targetKernel != null && targetKernel!.trim().isNotEmpty)
          'targetKernel': targetKernel!.trim(),
        if (minKernelVersion != null && minKernelVersion!.trim().isNotEmpty)
          'minKernelVersion': minKernelVersion!.trim(),
      };

  static QudsAppManifest fromJson(Map<String, Object?> json) {
    final rawTags = json['tags'];
    final List<String> parsedTags;
    if (rawTags is List) {
      parsedTags = normalizeTags([for (final t in rawTags) '$t']);
    } else if (rawTags is String) {
      parsedTags = parseTagsString(rawTags);
    } else {
      parsedTags = const [];
    }
    final rawEnv = json['defaultEnv'];
    final parsedEnv = <String, String>{};
    if (rawEnv is Map) {
      for (final e in rawEnv.entries) {
        final k = '${e.key}'.trim();
        if (k.isNotEmpty) parsedEnv[k] = '${e.value ?? ''}';
      }
    }
    final parsedMode = QudsAppMode.fromId(json['mode'] as String?);
    final rawServiceEntry = json['serviceEntry'] as String?;
    final showLauncherRaw = json['showInLauncher'];
    final parsedShowInLauncher = showLauncherRaw is bool
        ? showLauncherRaw
        : (parsedMode != QudsAppMode.service);
    final rawTargetKernel = json['targetKernel'] as String?;
    final rawMinKernelVersion = json['minKernelVersion'] as String?;

    return QudsAppManifest(
      id: '${json['id'] ?? 'quds_app'}',
      name: '${json['name'] ?? 'Quds App'}',
      nameAr: '${json['nameAr'] ?? ''}',
      version: '${json['version'] ?? '1.0.0'}',
      author: '${json['author'] ?? ''}',
      description: '${json['description'] ?? ''}',
      descriptionAr: '${json['descriptionAr'] ?? ''}',
      category: '${json['category'] ?? 'app'}',
      tags: parsedTags,
      accentColor: '${json['accentColor'] ?? '#2DD4BF'}',
      entryPoint: '${json['entryPoint'] ?? 'main.quds'}',
      hostType: QudsRuntimeType.fromId(json['runtimeType'] as String?),
      profile: '${json['profile'] ?? 'ui'}',
      compatibility: QudsRuntimeCompatibility.fromJson(
        json['compatibility'] is Map
            ? Map<String, Object?>.from(json['compatibility'] as Map)
            : null,
      ),
      requiredCapabilities: [
        for (final c in (json['requiredCapabilities'] as List? ?? const []))
          '$c',
      ],
      optionalCapabilities: [
        for (final c in (json['optionalCapabilities'] as List? ?? const []))
          '$c',
      ],
      supportedPlatforms: json['supportedPlatforms'] is List &&
              (json['supportedPlatforms'] as List).isNotEmpty
          ? [
              for (final p in (json['supportedPlatforms'] as List))
                '$p'.trim().toLowerCase(),
            ]
          : allPlatforms,
      compactControls: json['compactControls'] == true,
      preferredOrientation: '${json['preferredOrientation'] ?? 'auto'}',
      iconPath: json['iconPath'] as String?,
      mode: parsedMode,
      serviceEntry:
          (rawServiceEntry != null && rawServiceEntry.trim().isNotEmpty)
              ? rawServiceEntry.trim()
              : null,
      autoStart: json['autoStart'] == true,
      showInLauncher: parsedShowInLauncher,
      multiInstance: json['multiInstance'] == true,
      restartPolicy: QudsRestartPolicy.fromId(json['restartPolicy'] as String?),
      defaultEnv: parsedEnv,
      targetKernel:
          (rawTargetKernel != null && rawTargetKernel.trim().isNotEmpty)
              ? rawTargetKernel.trim()
              : null,
      minKernelVersion:
          (rawMinKernelVersion != null && rawMinKernelVersion.trim().isNotEmpty)
              ? rawMinKernelVersion.trim()
              : null,
    );
  }
}

/// In-memory representation of a Quds `.qapp` executable bundle.
class QappPackage {
  QappPackage({
    required this.manifest,
    required this.bundle,
    Uint8List? iconPng,
    Map<String, Uint8List> assets = const {},
    Map<String, Object?> metadata = const {},
    this.includeSourceFallback = true,
    String? createdAtIso,
  })  : iconPng = iconPng == null ? null : Uint8List.fromList(iconPng),
        assets = Map.unmodifiable({
          for (final e in assets.entries) e.key: Uint8List.fromList(e.value),
        }),
        metadata = Map.unmodifiable(metadata),
        createdAtIso = createdAtIso ?? DateTime.now().toUtc().toIso8601String();

  /// Builds a `.qapp` package directly from source files, assets, and an optional
  /// PNG app icon.
  factory QappPackage.build({
    required QudsAppManifest manifest,
    required Map<String, String> files,
    Uint8List? iconPng,
    Map<String, Uint8List> assets = const {},
    Map<String, Object?> metadata = const {},
    bool includeBytecode = true,
    bool includeSourceFallback = true,
    String? createdAtIso,
  }) {
    if (manifest.hasForegroundUi && !files.containsKey(manifest.entryPoint)) {
      throw QappException(
        'QAPP04',
        'App entry point `${manifest.entryPoint}` is missing from files.',
      );
    }
    if (manifest.hasBackgroundService &&
        !files.containsKey(manifest.effectiveServiceEntry)) {
      throw QappException(
        'QAPP04',
        'Service entry point `${manifest.effectiveServiceEntry}` is missing from files.',
      );
    }
    final primaryEntry = manifest.hasForegroundUi
        ? manifest.entryPoint
        : manifest.effectiveServiceEntry;
    final bundle = QbcBundle.compileFromSources(
      entryPoint: primaryEntry,
      files: files,
      precompileTier1: includeBytecode,
    );
    return QappPackage(
      manifest: manifest,
      bundle: bundle,
      iconPng: iconPng,
      assets: assets,
      metadata: metadata,
      includeSourceFallback: includeSourceFallback,
      createdAtIso: createdAtIso,
    );
  }

  /// Builds a `.qapp` package directly from an existing [QudsWorkspace].
  factory QappPackage.fromWorkspace({
    required QudsAppManifest manifest,
    required QudsWorkspace workspace,
    Uint8List? iconPng,
    Map<String, Object?> metadata = const {},
    bool includeBytecode = true,
    bool includeSourceFallback = true,
  }) {
    final files = <String, String>{};
    final assets = <String, Uint8List>{};
    for (final e in workspace.files.entries) {
      if (e.key.endsWith('.quds')) {
        files[e.key] = e.value;
      } else {
        assets[e.key] = Uint8List.fromList(utf8.encode(e.value));
      }
    }
    for (final e in workspace.binaryAssets.entries) {
      assets[e.key] = Uint8List.fromList(e.value);
    }
    final resolvedIcon = iconPng ??
        (manifest.iconPath != null
            ? workspace.binaryAssets[manifest.iconPath!]
            : null);
    return QappPackage.build(
      manifest: manifest,
      files: files,
      iconPng: resolvedIcon,
      assets: assets,
      metadata: metadata,
      includeBytecode: includeBytecode,
      includeSourceFallback: includeSourceFallback,
    );
  }

  final QudsAppManifest manifest;
  final QbcBundle bundle;
  final Uint8List? iconPng;
  final Map<String, Uint8List> assets;
  final Map<String, Object?> metadata;
  final bool includeSourceFallback;
  final String createdAtIso;

  /// Reconstructs a runnable [QudsWorkspace] from this `.qapp` package.
  QudsWorkspace toWorkspace() {
    final ws = QudsWorkspace(
      name: manifest.id,
      packageName: manifest.id,
      entryPoint: manifest.entryPoint,
    );
    for (final e in bundle.files.entries) {
      ws.writeFile(e.key, e.value);
    }
    for (final e in assets.entries) {
      if (_isTextAssetPath(e.key)) {
        ws.writeFile(e.key, utf8.decode(e.value, allowMalformed: true));
      } else {
        ws.writeAssetBytes(e.key, e.value);
      }
    }
    if (iconPng != null) {
      final path = manifest.iconPath ?? 'assets/icon.png';
      if (!ws.binaryAssets.containsKey(path)) {
        ws.writeAssetBytes(path, iconPng!);
      }
    }
    return ws;
  }

  static bool _isTextAssetPath(String path) {
    final low = path.toLowerCase();
    return low.endsWith('.json') ||
        low.endsWith('.yaml') ||
        low.endsWith('.yml') ||
        low.endsWith('.txt') ||
        low.endsWith('.md') ||
        low.endsWith('.csv') ||
        low.endsWith('.obj') ||
        low.endsWith('.mtl') ||
        low.endsWith('.svg') ||
        low.endsWith('.qhtml') ||
        low.endsWith('.html') ||
        low.endsWith('.css') ||
        low.endsWith('.js');
  }
}

/// Verified decode result returned by [QappCodec.decode].
class QappDecodeResult {
  const QappDecodeResult({
    required this.package,
    required this.payloadSha256Hex,
    required this.isSigned,
    required this.signatureVerified,
    required this.trustedSigner,
    required this.hasEmbeddedIcon,
    required this.hasSourceFallback,
    this.signerPublicKey,
  });

  final QappPackage package;
  final String payloadSha256Hex;
  final bool isSigned;
  final bool signatureVerified;
  final bool trustedSigner;
  final bool hasEmbeddedIcon;
  final bool hasSourceFallback;
  final Uint8List? signerPublicKey;

  String? get signerPublicKeyHex =>
      signerPublicKey == null ? null : QappCodec._toHex(signerPublicKey!);
}

/// High-level inspection metadata returned by [QappCodec.inspect].
class QappInspectInfo {
  const QappInspectInfo({
    required this.manifest,
    required this.totalBytes,
    required this.iconBytesLength,
    required this.payloadSha256Hex,
    required this.isSigned,
    required this.signatureVerified,
    required this.trustedSigner,
    required this.hasEmbeddedIcon,
    required this.hasSourceFallback,
    required this.sourceFileCount,
    required this.assetPaths,
    required this.hasTier1Bytecode,
    required this.bytecodeFunctionCount,
    required this.createdAtIso,
    required this.metadata,
    this.signerPublicKeyHex,
  });

  final QudsAppManifest manifest;
  final int totalBytes;
  final int iconBytesLength;
  final String payloadSha256Hex;
  final bool isSigned;
  final bool signatureVerified;
  final bool trustedSigner;
  final bool hasEmbeddedIcon;
  final bool hasSourceFallback;
  final String? signerPublicKeyHex;
  final int sourceFileCount;
  final List<String> assetPaths;
  final bool hasTier1Bytecode;
  final int bytecodeFunctionCount;
  final String createdAtIso;
  final Map<String, Object?> metadata;

  int get assetCount => assetPaths.length;

  Map<String, Object?> toJson() => {
        'manifest': manifest.toJson(),
        'totalBytes': totalBytes,
        'iconBytesLength': iconBytesLength,
        'hasEmbeddedIcon': hasEmbeddedIcon,
        'hasSourceFallback': hasSourceFallback,
        'payloadSha256': payloadSha256Hex,
        'isSigned': isSigned,
        'signatureVerified': signatureVerified,
        'trustedSigner': trustedSigner,
        if (signerPublicKeyHex != null)
          'signerPublicKeyHex': signerPublicKeyHex,
        'sourceFileCount': sourceFileCount,
        'assetCount': assetCount,
        'assetPaths': assetPaths,
        'hasTier1Bytecode': hasTier1Bytecode,
        'bytecodeFunctionCount': bytecodeFunctionCount,
        'createdAtIso': createdAtIso,
        'metadata': metadata,
      };
}

/// Deterministic binary encoder, decoder, icon extractor, and compatibility
/// checker for `.qapp` executable packages (`QAPP1`).
abstract final class QappCodec {
  static const List<int> _magic = [0x51, 0x41, 0x50, 0x50, 0x01]; // QAPP\x01
  static const int _headerSize =
      46; // 5 magic + 1 flags + 32 sha256 + 4 iconLen + 4 payloadLen
  static const int _flagSigned = 0x01;
  static const int _flagHasBytecode = 0x02;
  static const int _flagHasIcon = 0x04;
  static const int _flagHasSource = 0x08;

  /// Returns `true` if [bytes] begins with the `QAPP1` magic header.
  static bool isQappBytes(Uint8List bytes) {
    if (bytes.length < 5) return false;
    for (var i = 0; i < 5; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  /// Fast-path O(1) icon extractor — reads only the 46-byte header + icon slice
  /// without decoding or decompressing the rest of the `.qapp` payload.
  ///
  /// Ideal for OS thumbnail providers, launchers, and library grids.
  static Uint8List? extractIcon(Uint8List bytes) {
    if (bytes.length < _headerSize || !isQappBytes(bytes)) return null;
    final flags = bytes[5];
    if ((flags & _flagHasIcon) == 0) return null;
    final iconLen = _readUint32(bytes, 38);
    if (iconLen == 0 || _headerSize + iconLen > bytes.length) return null;
    return Uint8List.fromList(
      Uint8List.sublistView(bytes, _headerSize, _headerSize + iconLen),
    );
  }

  /// Encodes [package] into canonical `.qapp` bytes (`QAPP1`).
  static Uint8List encode(
    QappPackage package, {
    Uint8List? signingSeed,
  }) {
    if (package.manifest.hasForegroundUi &&
        !package.bundle.files.containsKey(package.manifest.entryPoint)) {
      throw QappException(
        'QAPP04',
        'Manifest entry point `${package.manifest.entryPoint}` not found in bundle.',
      );
    }
    if (package.manifest.hasBackgroundService &&
        !package.bundle.files
            .containsKey(package.manifest.effectiveServiceEntry)) {
      throw QappException(
        'QAPP04',
        'Manifest service entry `${package.manifest.effectiveServiceEntry}` not found in bundle.',
      );
    }

    final qbcBytes = QbcCodec.encodeBundle(package.bundle);
    final payload = _encodePayload(package, qbcBytes);
    final digest = qudsSha256Bytes(payload);
    final iconBytes = package.iconPng ?? Uint8List(0);

    var flags = 0;
    if (signingSeed != null) flags |= _flagSigned;
    if (package.bundle.compiledPrograms.isNotEmpty) {
      flags |= _flagHasBytecode;
    }
    if (iconBytes.isNotEmpty) flags |= _flagHasIcon;
    if (package.includeSourceFallback) flags |= _flagHasSource;

    final bodyLen = _headerSize + iconBytes.length + payload.length;
    final body = Uint8List(bodyLen);
    body.setRange(0, 5, _magic);
    body[5] = flags;
    body.setRange(6, 38, digest);
    _writeUint32(body, 38, iconBytes.length);
    _writeUint32(body, 42, payload.length);
    if (iconBytes.isNotEmpty) {
      body.setRange(_headerSize, _headerSize + iconBytes.length, iconBytes);
    }
    body.setRange(_headerSize + iconBytes.length, bodyLen, payload);

    if (signingSeed == null) return body;

    final pubKey = ed25519PublicKeyFromSeed(signingSeed);
    final sig = ed25519Sign(signingSeed, body);
    final out = Uint8List(bodyLen + 96);
    out.setRange(0, bodyLen, body);
    out.setRange(bodyLen, bodyLen + 32, pubKey);
    out.setRange(bodyLen + 32, bodyLen + 96, sig);
    return out;
  }

  /// Decodes, verifies integrity/signature, and optionally validates runtime
  /// compatibility against [runtimeInfo].
  static QappDecodeResult decode(
    Uint8List bytes, {
    List<Uint8List>? trustedPublicKeys,
    bool requireSignature = false,
    bool verifyEmbeddedBytecode = true,
    QudsRuntimeInfo? enforceRuntime,
  }) {
    if (bytes.length < _headerSize) {
      throw const QappException(
        'QAPP01',
        'Truncated .qapp header (expected at least 46 bytes).',
      );
    }
    if (!isQappBytes(bytes)) {
      throw const QappException(
        'QAPP01',
        'Invalid .qapp magic header or unsupported format version.',
      );
    }

    final flags = bytes[5];
    final isSigned = (flags & _flagSigned) != 0;
    final hasEmbeddedIcon = (flags & _flagHasIcon) != 0;
    final hasSourceFallback = (flags & _flagHasSource) != 0;
    final expectedSha = Uint8List.sublistView(bytes, 6, 38);
    final iconLen = _readUint32(bytes, 38);
    final payloadLen = _readUint32(bytes, 42);
    final bodyLen = _headerSize + iconLen + payloadLen;
    final expectedTotal = isSigned ? bodyLen + 96 : bodyLen;

    if (bytes.length != expectedTotal) {
      throw QappException(
        'QAPP01',
        'Invalid .qapp length: expected $expectedTotal bytes, got ${bytes.length}.',
      );
    }

    final iconBytes = iconLen > 0
        ? Uint8List.fromList(
            Uint8List.sublistView(bytes, _headerSize, _headerSize + iconLen),
          )
        : null;
    final payload = Uint8List.sublistView(
      bytes,
      _headerSize + iconLen,
      bodyLen,
    );
    final actualSha = qudsSha256Bytes(payload);
    if (!constantTimeBytesEqual(expectedSha, actualSha)) {
      throw const QappException(
        'QAPP02',
        'Corrupt .qapp payload: SHA-256 integrity digest mismatch.',
      );
    }

    var signatureVerified = false;
    var trustedSigner = false;
    Uint8List? signerPublicKey;

    if (isSigned) {
      final body = Uint8List.sublistView(bytes, 0, bodyLen);
      signerPublicKey = Uint8List.fromList(
        Uint8List.sublistView(bytes, bodyLen, bodyLen + 32),
      );
      final sig = Uint8List.sublistView(bytes, bodyLen + 32, bodyLen + 96);
      if (!ed25519Verify(signerPublicKey, body, sig)) {
        throw const QappException(
          'QAPP03',
          'Invalid Ed25519 signature on .qapp package.',
        );
      }
      signatureVerified = true;
      if (trustedPublicKeys != null) {
        for (final trusted in trustedPublicKeys) {
          if (constantTimeBytesEqual(trusted, signerPublicKey)) {
            trustedSigner = true;
            break;
          }
        }
        if (!trustedSigner) {
          throw const QappException(
            'QAPP03',
            'Valid Ed25519 signature, but signer key is not trusted.',
          );
        }
      }
    } else if (requireSignature) {
      throw const QappException(
        'QAPP03',
        'Unsigned .qapp rejected: Ed25519 signature is required.',
      );
    }

    final pkg = _decodePayload(
      payload,
      iconPng: iconBytes,
      hasSourceFallback: hasSourceFallback,
      verifyEmbeddedBytecode: verifyEmbeddedBytecode,
    );

    if (enforceRuntime != null) {
      final report = checkCompatibility(
        pkg.manifest,
        enforceRuntime,
        hasSourceFallback: hasSourceFallback,
      );
      if (!report.compatible) {
        throw QappException('QAPP07', report.userMessage());
      }
    }

    return QappDecodeResult(
      package: pkg,
      payloadSha256Hex: _toHex(actualSha),
      isSigned: isSigned,
      signatureVerified: signatureVerified,
      trustedSigner: trustedSigner,
      hasEmbeddedIcon: hasEmbeddedIcon && iconBytes != null,
      hasSourceFallback: hasSourceFallback,
      signerPublicKey: signerPublicKey,
    );
  }

  /// Inspects a `.qapp` binary artifact without executing any code.
  static QappInspectInfo inspect(
    Uint8List bytes, {
    List<Uint8List>? trustedPublicKeys,
  }) {
    final decoded = decode(bytes, trustedPublicKeys: trustedPublicKeys);
    final pkg = decoded.package;
    var fnCount = 0;
    for (final prog in pkg.bundle.compiledPrograms.values) {
      fnCount += prog.functions.length;
    }
    return QappInspectInfo(
      manifest: pkg.manifest,
      totalBytes: bytes.length,
      iconBytesLength: pkg.iconPng?.length ?? 0,
      payloadSha256Hex: decoded.payloadSha256Hex,
      isSigned: decoded.isSigned,
      signatureVerified: decoded.signatureVerified,
      trustedSigner: decoded.trustedSigner,
      hasEmbeddedIcon: decoded.hasEmbeddedIcon,
      hasSourceFallback: decoded.hasSourceFallback,
      signerPublicKeyHex: decoded.signerPublicKeyHex,
      sourceFileCount: pkg.bundle.files.length,
      assetPaths: pkg.assets.keys.toList()..sort(),
      hasTier1Bytecode: pkg.bundle.compiledPrograms.isNotEmpty,
      bytecodeFunctionCount: fnCount,
      createdAtIso: pkg.createdAtIso,
      metadata: pkg.metadata,
    );
  }

  /// Evaluates whether [manifest] can safely execute on [runtime].
  static QudsCompatibilityReport checkCompatibility(
    QudsAppManifest manifest,
    QudsRuntimeInfo runtime, {
    bool hasSourceFallback = true,
  }) {
    final errors = <String>[];
    final warnings = <String>[];
    final missingReq = <String>[];
    final missingOpt = <String>[];
    var needsUpgrade = false;
    var needsRecompile = false;

    final compat = manifest.compatibility;

    // 1. Runtime SemVer minimum check
    if (compareSemVer(runtime.runtimeVersion, compat.minRuntime) < 0) {
      needsUpgrade = true;
      errors.add(
        'Requires Quds Runtime >= ${compat.minRuntime} (installed: ${runtime.runtimeVersion}).',
      );
    }

    // 2. Optional maximum runtime bound check
    if (compat.maxRuntime != null && compat.maxRuntime!.trim().isNotEmpty) {
      final rawMax = compat.maxRuntime!.trim();
      final exclusive = rawMax.startsWith('<');
      final maxVer = exclusive ? rawMax.substring(1).trim() : rawMax;
      final cmp = compareSemVer(runtime.runtimeVersion, maxVer);
      if ((exclusive && cmp >= 0) || (!exclusive && cmp > 0)) {
        errors.add(
          'Package supports up to $rawMax, but installed runtime is ${runtime.runtimeVersion}.',
        );
      }
    }

    // 3. Runtime type check (`ui` app cannot run on headless `core` runtime)
    if (manifest.hostType == QudsRuntimeType.ui &&
        runtime.hostType == QudsRuntimeType.core) {
      errors.add(
        'App requires visual Quds Player (`ui` runtime), not headless `core` runtime.',
      );
    }

    // 3b. Target host OS platform enforcement (e.g. windows-only vs android)
    var badPlatform = false;
    if (runtime.targetPlatform != null &&
        runtime.targetPlatform!.trim().isNotEmpty &&
        !manifest.supportsPlatform(runtime.targetPlatform)) {
      badPlatform = true;
      errors.add(
        'App targets platforms (${manifest.supportedPlatforms.join(", ")}), '
        'which excludes current host platform (${runtime.targetPlatform}).',
      );
    }

    // 3c. Target custom host kernel enforcement (e.g. `quds_matlab` >= 1.0.0)
    var badKernel = false;
    final reqKernel = manifest.targetKernel?.trim();
    if (reqKernel != null && reqKernel.isNotEmpty) {
      final activeKernel = runtime.kernelId?.trim();
      if (activeKernel != reqKernel) {
        badKernel = true;
        errors.add(
          'Package targets custom host kernel `$reqKernel`, '
          'but active host is `${activeKernel ?? 'generic'}`.',
        );
      } else if (manifest.minKernelVersion != null &&
          manifest.minKernelVersion!.trim().isNotEmpty) {
        final activeVer = runtime.kernelVersion ?? '0.0.0';
        if (compareSemVer(activeVer, manifest.minKernelVersion!) < 0) {
          badKernel = true;
          errors.add(
            'Package requires kernel `$reqKernel` >= ${manifest.minKernelVersion} '
            '(active: $activeVer).',
          );
        }
      }
    }

    // 4. Bytecode ABI check with automatic source-fallback upgrade
    if (compat.bytecodeAbi > runtime.bytecodeAbi) {
      needsUpgrade = true;
      errors.add(
        'Bytecode ABI v${compat.bytecodeAbi} is newer than runtime ABI v${runtime.bytecodeAbi}.',
      );
    } else if (compat.bytecodeAbi < runtime.bytecodeAbi) {
      if (hasSourceFallback) {
        needsRecompile = true;
        warnings.add(
          'Bytecode ABI v${compat.bytecodeAbi} will be auto-recompiled to v${runtime.bytecodeAbi}.',
        );
      } else {
        errors.add(
          'Bytecode-only app ABI v${compat.bytecodeAbi} does not match runtime ABI v${runtime.bytecodeAbi}.',
        );
      }
    }

    // 5. Required & optional capability negotiation (`uri` or `uri@minApi`)
    for (final cap in manifest.requiredCapabilities) {
      if (!_hasCapability(runtime, cap)) {
        missingReq.add(cap);
        errors.add('Missing required capability `$cap`.');
      }
    }
    for (final cap in manifest.optionalCapabilities) {
      if (!_hasCapability(runtime, cap)) {
        missingOpt.add(cap);
        warnings
            .add('Optional capability `$cap` unavailable (fallback active).');
      }
    }

    return QudsCompatibilityReport(
      compatible: errors.isEmpty,
      errors: errors,
      warnings: warnings,
      missingRequiredCapabilities: missingReq,
      missingOptionalCapabilities: missingOpt,
      needsRuntimeUpgrade: needsUpgrade,
      needsSourceRecompile: needsRecompile,
      unsupportedPlatform: badPlatform,
      unsupportedKernel: badKernel,
      requiredMinRuntime: compat.minRuntime,
      installedRuntime: runtime.runtimeVersion,
      requiredPlatforms: manifest.supportedPlatforms,
      currentPlatform: runtime.targetPlatform,
      requiredKernel: reqKernel,
      activeKernel: runtime.kernelId,
    );
  }

  /// Compares two semantic version strings (`major.minor.patch`).
  /// Returns `< 0` if `a < b`, `0` if equal, `> 0` if `a > b`.
  static int compareSemVer(String a, String b) {
    final pa = _parseSemVer(a);
    final pb = _parseSemVer(b);
    for (var i = 0; i < 3; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }

  static List<int> _parseSemVer(String raw) {
    final clean = raw.trim().split('-').first.split('+').first;
    final parts = clean.split('.');
    int part(int i) => i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0;
    return [part(0), part(1), part(2)];
  }

  static bool _hasCapability(QudsRuntimeInfo runtime, String spec) {
    final idx = spec.indexOf('@');
    if (idx < 0) {
      return runtime.capabilities.containsKey(spec);
    }
    final uri = spec.substring(0, idx);
    final minApi = int.tryParse(spec.substring(idx + 1)) ?? 1;
    final supported = runtime.capabilities[uri];
    return supported != null && supported >= minApi;
  }

  static Uint8List _encodePayload(QappPackage pkg, Uint8List qbcBytes) {
    final builder = BytesBuilder(copy: false);
    _writeUtf8(builder, jsonEncode(pkg.manifest.toJson()));
    _writeUtf8(builder, jsonEncode(pkg.metadata));
    _writeUtf8(builder, pkg.createdAtIso);
    _writeBytes(builder, qbcBytes);

    final sortedKeys = pkg.assets.keys.toList()..sort();
    _writeUint32To(builder, sortedKeys.length);
    for (final path in sortedKeys) {
      _writeUtf8(builder, path);
      _writeBytes(builder, pkg.assets[path]!);
    }
    return builder.toBytes();
  }

  static QappPackage _decodePayload(
    Uint8List payload, {
    required Uint8List? iconPng,
    required bool hasSourceFallback,
    required bool verifyEmbeddedBytecode,
  }) {
    final reader = _QappReader(payload);
    try {
      final manifestStr = reader.readUtf8();
      final metaStr = reader.readUtf8();
      final createdAtIso = reader.readUtf8();
      final qbcBytes = reader.readBytes();
      final assetCount = reader.readUint32();

      final assets = <String, Uint8List>{};
      for (var i = 0; i < assetCount; i++) {
        final path = reader.readUtf8();
        final data = reader.readBytes();
        assets[path] = Uint8List.fromList(data);
      }
      if (!reader.isAtEnd) {
        throw const QappException(
          'QAPP02',
          'Trailing unexpected bytes in .qapp payload.',
        );
      }

      final manifestObj = jsonDecode(manifestStr);
      if (manifestObj is! Map) {
        throw const QappException('QAPP04', 'Manifest JSON must be an object.');
      }
      final manifest =
          QudsAppManifest.fromJson(Map<String, Object?>.from(manifestObj));

      final metaObj = jsonDecode(metaStr);
      final metadata = metaObj is Map
          ? Map<String, Object?>.from(metaObj)
          : const <String, Object?>{};

      final QbcDecodedBundle decodedBundle;
      try {
        decodedBundle = QbcCodec.decodeBundle(
          qbcBytes,
          verifyEmbeddedBytecode: verifyEmbeddedBytecode,
        );
      } on QbcException catch (e) {
        throw QappException('QAPP05', 'Embedded .qbc error: ${e.message}');
      }

      if (manifest.hasForegroundUi &&
          !decodedBundle.bundle.files.containsKey(manifest.entryPoint)) {
        throw QappException(
          'QAPP04',
          'Manifest entry point `${manifest.entryPoint}` missing from embedded bundle.',
        );
      }
      if (manifest.hasBackgroundService &&
          !decodedBundle.bundle.files
              .containsKey(manifest.effectiveServiceEntry)) {
        throw QappException(
          'QAPP04',
          'Service entry point `${manifest.effectiveServiceEntry}` missing from embedded bundle.',
        );
      }

      return QappPackage(
        manifest: manifest,
        bundle: decodedBundle.bundle,
        iconPng: iconPng,
        assets: assets,
        metadata: metadata,
        includeSourceFallback: hasSourceFallback,
        createdAtIso: createdAtIso,
      );
    } on QappException {
      rethrow;
    } catch (e) {
      throw QappException('QAPP02', 'Failed to decode .qapp payload: $e');
    }
  }

  static void _writeUtf8(BytesBuilder b, String s) =>
      _writeBytes(b, Uint8List.fromList(utf8.encode(s)));

  static void _writeBytes(BytesBuilder b, Uint8List data) {
    _writeUint32To(b, data.length);
    b.add(data);
  }

  static void _writeUint32To(BytesBuilder b, int value) {
    final buf = Uint8List(4);
    _writeUint32(buf, 0, value);
    b.add(buf);
  }

  static void _writeUint32(Uint8List dst, int offset, int value) {
    dst[offset] = (value >> 24) & 0xFF;
    dst[offset + 1] = (value >> 16) & 0xFF;
    dst[offset + 2] = (value >> 8) & 0xFF;
    dst[offset + 3] = value & 0xFF;
  }

  static int _readUint32(Uint8List src, int offset) =>
      (src[offset] << 24) |
      (src[offset + 1] << 16) |
      (src[offset + 2] << 8) |
      src[offset + 3];

  static String _toHex(Uint8List bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}

class _QappReader {
  _QappReader(this._bytes);

  final Uint8List _bytes;
  int _pos = 0;

  bool get isAtEnd => _pos == _bytes.length;

  int readUint32() {
    if (_pos + 4 > _bytes.length) {
      throw const QappException('QAPP02', 'Unexpected EOF reading uint32.');
    }
    final v = (_bytes[_pos] << 24) |
        (_bytes[_pos + 1] << 16) |
        (_bytes[_pos + 2] << 8) |
        _bytes[_pos + 3];
    _pos += 4;
    return v;
  }

  Uint8List readBytes() {
    final len = readUint32();
    if (_pos + len > _bytes.length) {
      throw const QappException('QAPP02', 'Unexpected EOF reading byte slice.');
    }
    final slice = Uint8List.sublistView(_bytes, _pos, _pos + len);
    _pos += len;
    return slice;
  }

  String readUtf8() => utf8.decode(readBytes());
}
