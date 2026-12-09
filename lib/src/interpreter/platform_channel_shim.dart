/// Unified, general-purpose Flutter `MethodChannel` / Platform Plugin Shim
/// Registry & Router for interpreted `.qapp` packages (pure Dart).
///
/// Maps standard `pub.dev` platform-channel packages (`shared_preferences`,
/// `path_provider`, `url_launcher`, `flutter_secure_storage`, `local_auth`,
/// `wakelock_plus`, `flutter_local_notifications`, `geolocator`,
/// `permission_handler`, `share_plus`, `device_info_plus`, `connectivity_plus`,
/// plus Flutter's `flutter/platform` Clipboard channel) directly onto Quds
/// Runtime's Host-enforced 28-capability security bridge.
///
/// Every call strictly enforces permissions outside the isolate via
/// `QappHostCapabilityBridge` — shimmed packages can NEVER bypass Host grants.
library;

import 'dart:async';

import 'host_bridge.dart';
import 'runtime_module.dart';

/// Metadata describing a `pub.dev` platform package supported inside `.qapp`
/// via Quds Runtime's unified Platform Channel Shim.
class QudsShimmedPackageSpec {
  const QudsShimmedPackageSpec({
    required this.packageName,
    required this.channelNames,
    required this.requiredCapabilities,
    required this.summaryEn,
    required this.summaryAr,
    required this.shimEntryPath,
    required this.shimSource,
  });

  final String packageName;
  final List<String> channelNames;
  final List<String> requiredCapabilities;
  final String summaryEn;
  final String summaryAr;
  final String shimEntryPath;
  final String shimSource;

  String displaySummary({required bool isArabic}) =>
      isArabic ? summaryAr : summaryEn;
}

/// Canonical catalog of all `pub.dev` platform-channel packages mediated by
/// Quds Player's unified Host Capability Bridge.
class QudsChannelShimCatalog {
  QudsChannelShimCatalog._();

  static const List<QudsShimmedPackageSpec> all = [
    QudsShimmedPackageSpec(
      packageName: 'shared_preferences',
      channelNames: ['plugins.flutter.io/shared_preferences'],
      requiredCapabilities: ['storage'],
      summaryEn:
          'Persisted key-value preferences routed to isolated per-app Quds storage.',
      summaryAr:
          'تخزين التفضيلات محلياً عبر مخزن قدس المعزول لكل تطبيق (صلاحية storage).',
      shimEntryPath: 'packages/shared_preferences/lib/shared_preferences.quds',
      shimSource: '''
use quds:channels as ch

getInstance() async -> Map:
  return await ch.invoke("plugins.flutter.io/shared_preferences", "getAll", Map())

setString(key: String, value: String) async -> bool:
  args = Map()
  args["key"] = key
  args["value"] = value
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "setString", args)
  return res["ok"] == true

getString(key: String) async -> Object?:
  args = Map()
  args["key"] = key
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "get", args)
  return res["value"]

setInt(key: String, value: int) async -> bool:
  args = Map()
  args["key"] = key
  args["value"] = value
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "setInt", args)
  return res["ok"] == true

getInt(key: String) async -> Object?:
  args = Map()
  args["key"] = key
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "get", args)
  return res["value"]

setBool(key: String, value: bool) async -> bool:
  args = Map()
  args["key"] = key
  args["value"] = value
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "setBool", args)
  return res["ok"] == true

getBool(key: String) async -> Object?:
  args = Map()
  args["key"] = key
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "get", args)
  return res["value"]

remove(key: String) async -> bool:
  args = Map()
  args["key"] = key
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "remove", args)
  return res["ok"] == true

clear() async -> bool:
  res = await ch.invoke("plugins.flutter.io/shared_preferences", "clear", Map())
  return res["ok"] == true
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'path_provider',
      channelNames: ['plugins.flutter.io/path_provider'],
      requiredCapabilities: ['workdir'],
      summaryEn:
          'Sandboxed documents, support, and cache directories jailed inside app WorkDir.',
      summaryAr:
          'مسارات المستندات والدعم والملفات المؤقتة محصورة بأمان داخل مجلد عمل الحزمة (workdir).',
      shimEntryPath: 'packages/path_provider/lib/path_provider.quds',
      shimSource: '''
use quds:channels as ch

getApplicationDocumentsDirectory() async -> String:
  res = await ch.invoke("plugins.flutter.io/path_provider", "getApplicationDocumentsDirectory", Map())
  return "{res["path"] ?? ""}"

getTemporaryDirectory() async -> String:
  res = await ch.invoke("plugins.flutter.io/path_provider", "getTemporaryDirectory", Map())
  return "{res["path"] ?? ""}"

getApplicationSupportDirectory() async -> String:
  res = await ch.invoke("plugins.flutter.io/path_provider", "getApplicationSupportDirectory", Map())
  return "{res["path"] ?? ""}"
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'url_launcher',
      channelNames: ['plugins.flutter.io/url_launcher'],
      requiredCapabilities: ['intent.open'],
      summaryEn:
          'Validated external URL launching mediated through Host intent.open capability.',
      summaryAr:
          'فتح الروابط الخارجية الموثوقة عبر مشغّل قدس (تتطلب صلاحية intent.open).',
      shimEntryPath: 'packages/url_launcher/lib/url_launcher.quds',
      shimSource: '''
use quds:channels as ch

canLaunchUrl(url: String) async -> bool:
  args = Map()
  args["url"] = url
  res = await ch.invoke("plugins.flutter.io/url_launcher", "canLaunch", args)
  return res["canLaunch"] == true

launchUrl(url: String) async -> Map:
  args = Map()
  args["url"] = url
  return await ch.invoke("plugins.flutter.io/url_launcher", "launch", args)
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'flutter_secure_storage',
      channelNames: ['plugins.it_nomads.com/flutter_secure_storage'],
      requiredCapabilities: ['keystore'],
      summaryEn:
          'Encrypted secret storage backed by Quds authenticated SHA-256 CTR + HMAC Keystore.',
      summaryAr:
          'تخزين آمن مشفّر مرتبط بخزنة قدس المشفّرة (تتطلب صلاحية keystore).',
      shimEntryPath:
          'packages/flutter_secure_storage/lib/flutter_secure_storage.quds',
      shimSource: '''
use quds:channels as ch

write(key: String, value: String) async -> Map:
  args = Map()
  args["key"] = key
  args["value"] = value
  return await ch.invoke("plugins.it_nomads.com/flutter_secure_storage", "write", args)

read(key: String) async -> Map:
  args = Map()
  args["key"] = key
  return await ch.invoke("plugins.it_nomads.com/flutter_secure_storage", "read", args)

delete(key: String) async -> Map:
  args = Map()
  args["key"] = key
  return await ch.invoke("plugins.it_nomads.com/flutter_secure_storage", "delete", args)

readAll() async -> Map:
  return await ch.invoke("plugins.it_nomads.com/flutter_secure_storage", "readAll", Map())
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'local_auth',
      channelNames: ['plugins.flutter.io/local_auth'],
      requiredCapabilities: ['biometrics'],
      summaryEn:
          'Biometric / device owner verification mediated by Host biometrics capability.',
      summaryAr:
          'المصادقة الحيوية بالبصمة/الوجه عبر مشغّل قدس (تتطلب صلاحية biometrics).',
      shimEntryPath: 'packages/local_auth/lib/local_auth.quds',
      shimSource: '''
use quds:channels as ch

authenticate(localizedReason: String = "Confirm your identity") async -> Map:
  args = Map()
  args["localizedReason"] = localizedReason
  return await ch.invoke("plugins.flutter.io/local_auth", "authenticate", args)

isDeviceSupported() async -> bool:
  res = await ch.invoke("plugins.flutter.io/local_auth", "isDeviceSupported", Map())
  return res["supported"] == true
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'wakelock_plus',
      channelNames: ['dev.fluttercommunity.plus/wakelock'],
      requiredCapabilities: ['wakelock'],
      summaryEn: 'Keep screen / CPU awake via Quds Host wakelock capability.',
      summaryAr:
          'منع سكون الشاشة والمعالج عبر مشغّل قدس (تتطلب صلاحية wakelock).',
      shimEntryPath: 'packages/wakelock_plus/lib/wakelock_plus.quds',
      shimSource: '''
use quds:channels as ch

enable() async -> Map:
  args = Map()
  args["enable"] = true
  return await ch.invoke("dev.fluttercommunity.plus/wakelock", "toggle", args)

disable() async -> Map:
  args = Map()
  args["enable"] = false
  return await ch.invoke("dev.fluttercommunity.plus/wakelock", "toggle", args)

toggle(enable: bool) async -> Map:
  args = Map()
  args["enable"] = enable
  return await ch.invoke("dev.fluttercommunity.plus/wakelock", "toggle", args)
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'flutter_local_notifications',
      channelNames: ['dexterous.com/flutter/local_notifications'],
      requiredCapabilities: ['notifications'],
      summaryEn:
          'Native local notifications mediated by Quds Host notifications capability.',
      summaryAr:
          'إشعارات النظام المحلية عبر مشغّل قدس (تتطلب صلاحية notifications).',
      shimEntryPath:
          'packages/flutter_local_notifications/lib/flutter_local_notifications.quds',
      shimSource: '''
use quds:channels as ch

show(id: int, title: String, body: String, action: String = "", payload: Map = Map(), actions: List = []) async -> Map:
  args = Map()
  args["id"] = id
  args["title"] = title
  args["body"] = body
  args["action"] = action
  args["payload"] = payload
  args["actions"] = actions
  return await ch.invoke("dexterous.com/flutter/local_notifications", "show", args)
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'geolocator',
      channelNames: ['flutter.baseflow.com/geolocator'],
      requiredCapabilities: ['location.foreground'],
      summaryEn:
          'Foreground location permission & hardware probes mediated by location.foreground.',
      summaryAr:
          'فحص واستعلام صلاحية الموقع الجغرافي عبر مشغّل قدس (تتطلب location.foreground).',
      shimEntryPath: 'packages/geolocator/lib/geolocator.quds',
      shimSource: '''
use quds:channels as ch

checkPermission() async -> Map:
  return await ch.invoke("flutter.baseflow.com/geolocator", "checkPermission", Map())

isLocationServiceEnabled() async -> bool:
  res = await ch.invoke("flutter.baseflow.com/geolocator", "isLocationServiceEnabled", Map())
  return res["available"] == true

getCurrentPosition() async -> Map:
  return await ch.invoke("flutter.baseflow.com/geolocator", "getCurrentPosition", Map())
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'permission_handler',
      channelNames: ['flutter.baseflow.com/permissions/methods'],
      requiredCapabilities: [],
      summaryEn:
          'Queries Host & OS permission status and routes requests to Quds Player official prompt.',
      summaryAr:
          'الاستعلام عن حالة صلاحيات النظام وطلبها عبر نافذة مشغّل قدس الموثوقة.',
      shimEntryPath: 'packages/permission_handler/lib/permission_handler.quds',
      shimSource: '''
use quds:channels as ch

status(capability: String) async -> Map:
  args = Map()
  args["capability"] = capability
  return await ch.invoke("flutter.baseflow.com/permissions/methods", "checkPermissionStatus", args)

request(capability: String, reason: String = "") async -> Map:
  args = Map()
  args["capability"] = capability
  args["reason"] = reason
  return await ch.invoke("flutter.baseflow.com/permissions/methods", "requestPermission", args)
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'share_plus',
      channelNames: ['dev.fluttercommunity.plus/share'],
      requiredCapabilities: ['clipboard.write'],
      summaryEn:
          'Shares text payloads safely via Quds Host clipboard / intent bridge.',
      summaryAr:
          'مشاركة النصوص بأمان عبر حافظة النظام أو جسر مشغّل قدس (clipboard.write).',
      shimEntryPath: 'packages/share_plus/lib/share_plus.quds',
      shimSource: '''
use quds:channels as ch

share(text: String, subject: String = "") async -> Map:
  args = Map()
  args["text"] = text
  args["subject"] = subject
  return await ch.invoke("dev.fluttercommunity.plus/share", "share", args)
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'device_info_plus',
      channelNames: ['dev.fluttercommunity.plus/device_info'],
      requiredCapabilities: [],
      summaryEn:
          'Safe read-only OS & Quds Runtime metadata without leaking hardware serials.',
      summaryAr:
          'معلومات نظام التشغيل وبيئة قدس للقراءة فقط دون تسريب معرّفات الجهاز الحساسة.',
      shimEntryPath: 'packages/device_info_plus/lib/device_info_plus.quds',
      shimSource: '''
use quds:channels as ch

deviceInfo() async -> Map:
  return await ch.invoke("dev.fluttercommunity.plus/device_info", "deviceInfo", Map())
''',
    ),
    QudsShimmedPackageSpec(
      packageName: 'connectivity_plus',
      channelNames: ['dev.fluttercommunity.plus/connectivity'],
      requiredCapabilities: ['network'],
      summaryEn:
          'Network connectivity status mediated through the Quds network capability.',
      summaryAr: 'فحص حالة اتصال الشبكة عبر صلاحية network في مشغّل قدس.',
      shimEntryPath: 'packages/connectivity_plus/lib/connectivity_plus.quds',
      shimSource: '''
use quds:channels as ch

checkConnectivity() async -> Map:
  return await ch.invoke("dev.fluttercommunity.plus/connectivity", "check", Map())
''',
    ),
  ];

  static final Map<String, QudsShimmedPackageSpec> _byPackageMap = {
    for (final s in all) s.packageName: s,
  };

  static final Map<String, QudsShimmedPackageSpec> _byChannelMap = {
    for (final s in all)
      for (final ch in s.channelNames) ch: s,
  };

  /// Looks up a shimmed `pub.dev` package by exact package name.
  static QudsShimmedPackageSpec? byPackage(String packageName) =>
      _byPackageMap[packageName.trim().toLowerCase()];

  /// Looks up a shimmed package by its Flutter `MethodChannel` name.
  static QudsShimmedPackageSpec? byChannel(String channelName) =>
      _byChannelMap[channelName.trim()];

  /// Whether [packageName] is directly supported inside `.qapp` via Host Shims.
  static bool isShimmedPackage(String packageName) =>
      byPackage(packageName) != null;

  /// All supported shimmed `pub.dev` package names.
  static List<String> get supportedPackageNames =>
      [for (final s in all) s.packageName];
}

/// Callback reading/writing isolated per-app storage (used by `shared_preferences` shim).
typedef QudsShimStorageOp = Future<Map<String, Object?>> Function(
  String op,
  Map<String, Object?> args,
);

/// Builds the `quds:channels` host module inside an isolated `.qapp`, providing
/// general-purpose `MethodChannel` invocation backed by Quds Host capabilities.
QudsHostModule buildQudsChannelsModule({
  required String packageId,
  required String instanceId,
  required String platform,
  required String workDirPath,
  required Set<String> Function() getDeniedCapabilities,
  required QudsCapabilityInvokeCallback? onCapabilityInvoke,
  QudsPermissionPromptCallback? onRequestPermission,
  QudsShimStorageOp? onStorageOp,
}) {
  final normPlatform = platform.trim().toLowerCase();
  final memPrefs = <String, Object?>{};

  Future<Map<String, Object?>> callCap(
    String cap,
    String action,
    Map<String, Object?> payload,
  ) async {
    if (onCapabilityInvoke == null) {
      return {
        'ok': false,
        'capability': cap,
        'error': 'Host capability bridge is not attached.',
      };
    }
    return await onCapabilityInvoke(cap, action, payload);
  }

  Map<String, Object?> toStrMap(Object? raw) {
    final out = <String, Object?>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        out['${e.key}'] = e.value;
      }
    }
    return out;
  }

  Future<Map<String, Object?>> dispatchChannel(
    String channel,
    String method,
    Map<String, Object?> args,
  ) async {
    final ch = channel.trim();
    final m = method.trim();
    final denied = getDeniedCapabilities();

    // 1. shared_preferences
    if (ch == 'plugins.flutter.io/shared_preferences') {
      if (denied.contains('storage')) {
        return {
          'ok': false,
          'denied': true,
          'capability': 'storage',
          'error': 'Capability "storage" denied by Quds Player Host.',
        };
      }
      if (onStorageOp != null) {
        return await onStorageOp(m, args);
      }
      if (m == 'getAll') {
        return {'ok': true, 'values': Map<String, Object?>.from(memPrefs)};
      }
      if (m == 'get') {
        final k = '${args['key'] ?? ''}';
        return {
          'ok': true,
          'exists': memPrefs.containsKey(k),
          'value': memPrefs[k]
        };
      }
      if (m == 'setString' ||
          m == 'setInt' ||
          m == 'setBool' ||
          m == 'setDouble') {
        final k = '${args['key'] ?? ''}';
        memPrefs[k] = args['value'];
        return {'ok': true, 'key': k};
      }
      if (m == 'remove') {
        final k = '${args['key'] ?? ''}';
        memPrefs.remove(k);
        return {'ok': true};
      }
      if (m == 'clear') {
        memPrefs.clear();
        return {'ok': true};
      }
      return {
        'ok': false,
        'error': 'Unsupported shared_preferences method: $m'
      };
    }

    // 2. path_provider (jailed strictly inside app's private workDirPath!)
    if (ch == 'plugins.flutter.io/path_provider') {
      if (denied.contains('workdir')) {
        return {
          'ok': false,
          'denied': true,
          'capability': 'workdir',
          'error': 'Capability "workdir" denied by Quds Player Host.',
        };
      }
      final base = workDirPath.isEmpty ? '/sandbox' : workDirPath;
      if (m == 'getApplicationDocumentsDirectory') {
        return {'ok': true, 'path': '$base/documents'};
      }
      if (m == 'getTemporaryDirectory') {
        return {'ok': true, 'path': '$base/tmp'};
      }
      if (m == 'getApplicationSupportDirectory') {
        return {'ok': true, 'path': '$base/support'};
      }
      return {'ok': true, 'path': base};
    }

    // 3. url_launcher
    if (ch == 'plugins.flutter.io/url_launcher') {
      final url = '${args['url'] ?? ''}'.trim();
      if (m == 'canLaunch') {
        final valid = url.startsWith('https://') || url.startsWith('http://');
        return {
          'ok': true,
          'canLaunch': valid && !denied.contains('intent.open')
        };
      }
      return await callCap('intent.open', 'open_external_url', {'url': url});
    }

    // 4. flutter_secure_storage -> Quds Encrypted Keystore!
    if (ch == 'plugins.it_nomads.com/flutter_secure_storage') {
      final k = '${args['key'] ?? ''}';
      if (m == 'write') {
        return await callCap('keystore', 'secret_set', {
          'key': k,
          'value': '${args['value'] ?? ''}',
        });
      }
      if (m == 'read') {
        return await callCap('keystore', 'secret_get', {'key': k});
      }
      if (m == 'delete') {
        return await callCap('keystore', 'secret_delete', {'key': k});
      }
      if (m == 'readAll') {
        return await callCap('keystore', 'secret_keys', const {});
      }
      return {
        'ok': false,
        'error': 'Unsupported flutter_secure_storage method: $m'
      };
    }

    // 5. local_auth -> Host biometrics
    if (ch == 'plugins.flutter.io/local_auth') {
      if (m == 'isDeviceSupported') {
        return {
          'ok': true,
          'supported': !denied.contains('biometrics'),
        };
      }
      return await callCap('biometrics', 'biometric_auth', {
        'reason': '${args['localizedReason'] ?? 'Confirm your identity'}',
      });
    }

    // 6. wakelock_plus -> Host wakelock
    if (ch == 'dev.fluttercommunity.plus/wakelock') {
      final en = args['enable'] == true;
      return await callCap('wakelock', 'wakelock_set', {'enabled': en});
    }

    // 7. flutter_local_notifications -> Host notifications
    if (ch == 'dexterous.com/flutter/local_notifications') {
      return await callCap('notifications', 'notify', {
        'id': args['id'] ?? 0,
        'title': '${args['title'] ?? ''}',
        'body': '${args['body'] ?? ''}',
        if (args['action'] != null) 'action': '${args['action']}',
        if (args['payload'] is Map) 'payload': args['payload'],
        if (args['actions'] is List) 'actions': args['actions'],
      });
    }

    // 8. geolocator -> Host location.foreground
    if (ch == 'flutter.baseflow.com/geolocator') {
      if (m == 'checkPermission') {
        return await callCap('', 'check_os_permission', {
          'capability': 'location.foreground',
        });
      }
      return await callCap('location.foreground', 'hardware_status', {
        'capability': 'location.foreground',
      });
    }

    // 9. permission_handler -> Host check_os_permission / requestPermission
    if (ch == 'flutter.baseflow.com/permissions/methods') {
      final cap = '${args['capability'] ?? ''}'.trim().toLowerCase();
      final os = await callCap('', 'check_os_permission', {'capability': cap});
      final osGranted = os['osGranted'] != false;
      final pkgGranted = cap.isNotEmpty && !denied.contains(cap);
      if (m == 'requestPermission') {
        final reason = '${args['reason'] ?? ''}'.trim();
        final fullyGranted = pkgGranted && osGranted;
        if (!fullyGranted && cap.isNotEmpty) {
          onRequestPermission?.call(cap, reason);
        }
        return {
          'ok': true,
          'granted': fullyGranted,
          'hostGranted': pkgGranted,
          'osGranted': osGranted,
          'requested': !fullyGranted,
        };
      }
      return {
        ...os,
        'hostGranted': pkgGranted,
        'granted': pkgGranted && osGranted,
      };
    }

    // 10. share_plus -> clipboard.write
    if (ch == 'dev.fluttercommunity.plus/share') {
      final text = '${args['text'] ?? ''}';
      return await callCap(
          'clipboard.write', 'clipboard_write', {'text': text});
    }

    // 11. device_info_plus -> safe read-only platform info
    if (ch == 'dev.fluttercommunity.plus/device_info') {
      return {
        'ok': true,
        'platform': normPlatform,
        'runtime': 'Quds Player',
        'packageId': packageId,
        'instanceId': instanceId,
        'isPhysicalDevice': true,
      };
    }

    // 12. connectivity_plus -> network capability check
    if (ch == 'dev.fluttercommunity.plus/connectivity') {
      final allowed = !denied.contains('network');
      return {
        'ok': true,
        'connected': allowed,
        'types': allowed ? ['wifi'] : ['none'],
      };
    }

    // 13. Flutter core Clipboard channel (`flutter/platform`)
    if (ch == 'flutter/platform') {
      if (m == 'Clipboard.setData') {
        return await callCap('clipboard.write', 'clipboard_write', {
          'text': '${args['text'] ?? ''}',
        });
      }
      if (m == 'Clipboard.getData') {
        return await callCap('clipboard.read', 'clipboard_read', const {});
      }
    }

    return {
      'ok': false,
      'unsupportedChannel': true,
      'channel': ch,
      'method': m,
      'error':
          'Platform channel "$ch" is not supported inside interpreted .qapp. Export as a compiled Quds/Flutter app for custom native channels.',
    };
  }

  final b = QudsHostModule.builder(
    'quds:channels',
    description:
        'Unified Flutter MethodChannel Shim router backed by Quds Host-enforced 28-capability security bridge.',
  );

  b.function(
    'invoke',
    (pos, named, ctx) {
      final ch = pos.isNotEmpty ? '${pos[0]}' : '${named['channel'] ?? ''}';
      final method = pos.length > 1 ? '${pos[1]}' : '${named['method'] ?? ''}';
      final rawArgs = pos.length > 2 ? pos[2] : named['arguments'];
      return dispatchChannel(ch, method, toStrMap(rawArgs));
    },
    signature:
        'invoke(channel: String, method: String, arguments: Map = {}) -> Future<Map>',
  );

  b.function(
    'supportedPackages',
    (pos, named, ctx) => QudsChannelShimCatalog.supportedPackageNames,
    signature: 'supportedPackages() -> List<String>',
  );

  b.function(
    'supportedChannels',
    (pos, named, ctx) => [
      for (final s in QudsChannelShimCatalog.all) ...s.channelNames,
      'flutter/platform',
    ],
    signature: 'supportedChannels() -> List<String>',
  );

  return b.build();
}
