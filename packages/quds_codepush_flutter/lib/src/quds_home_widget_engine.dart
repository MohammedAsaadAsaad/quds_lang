/// Universal Flutter Offscreen Home Screen Widget Renderer & Headless Background
/// Engine for Quds `.qapp` packages.
///
/// Any `.qapp` package can expose:
/// - `renderHomeWidget(state: Map, info: Map) -> Map`
/// - `homeWidgetConfigSchema() -> Map` (optional)
///
/// Quds Player renders the returned `quds:ui` SDUI tree directly via Flutter's
/// offscreen `RenderRepaintBoundary` + `PipelineOwner` (no `FlutterView` or
/// `Activity` required!) into a crisp high-DPI PNG sized to the exact Android
/// launcher cell dimensions, both in the foreground and inside a headless
/// background `FlutterEngine`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';

import 'qapp_font_loader.dart';
import 'sdui_renderer.dart';

/// Classifies widget dimensions (in dp) into a responsive layout bucket so
/// `.qapp` packages can adapt cleanly to any resize on the Home Screen.
String classifyQudsWidgetSize(double widthDp, double heightDp) {
  if (widthDp >= 220.0 && heightDp < 115.0) return 'wide';
  if (widthDp < 195.0 && heightDp < 155.0) return 'small';
  if (heightDp >= 225.0) return 'large';
  return 'medium';
}

/// Computes a sharp pixel ratio that stays safely within Android's
/// `RemoteViews.setImageViewBitmap` Binder memory budget on all OEMs.
double computeSafeWidgetPixelRatio(
  double widthDp,
  double heightDp, {
  double targetDpr = 2.5,
}) {
  final w = widthDp.clamp(80.0, 600.0);
  final h = heightDp.clamp(48.0, 600.0);
  var dpr = targetDpr;
  final maxDimDpr = 780.0 / math.max(w, h);
  final maxPxDpr = math.sqrt(360000.0 / (w * h));
  if (maxDimDpr < dpr) dpr = maxDimDpr;
  if (maxPxDpr < dpr) dpr = maxPxDpr;
  return dpr.clamp(1.0, 3.0);
}

/// Result of executing a `.qapp`'s `renderHomeWidget` (or `onHomeWidgetAction`)
/// and rasterizing it to PNG.
class QudsRenderedHomeWidget {
  const QudsRenderedHomeWidget({
    required this.ok,
    this.pngBytes,
    this.uiTree,
    this.nextUpdateMs = 0,
    this.refreshMinutes = 15,
    this.rtl = true,
    this.controls = const [],
    this.seekEnabled = false,
    this.keepLiveProgress = false,
    this.hideRefreshButton = false,
    this.error = '',
  });

  final bool ok;
  final Uint8List? pngBytes;
  final Map<Object?, Object?>? uiTree;
  final int nextUpdateMs;
  final int refreshMinutes;
  final bool rtl;
  final List<Map<String, Object?>> controls;
  final bool seekEnabled;
  final bool keepLiveProgress;
  final bool hideRefreshButton;
  final String error;
}

/// Renders an arbitrary Flutter [Widget] offscreen to PNG bytes using a
/// standalone [PipelineOwner] + [BuildOwner] + [RenderRepaintBoundary].
///
/// Works identically in foreground UI, unit tests, and headless background
/// `FlutterEngine` isolates where no `FlutterView` / `Activity` is attached.
Future<Uint8List> renderFlutterWidgetOffscreenToPng(
  Widget widget, {
  required double widthDp,
  required double heightDp,
  double? pixelRatio,
  bool isDark = true,
  bool rtl = true,
}) async {
  final w = widthDp.clamp(80.0, 600.0);
  final h = heightDp.clamp(48.0, 600.0);
  final dpr = pixelRatio ?? computeSafeWidgetPixelRatio(w, h);
  final logicalSize = Size(w, h);

  final theme = ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    fontFamily: 'Cairo',
    colorScheme: isDark
        ? const ColorScheme.dark(
            primary: Color(0xFF2DD4BF),
            secondary: Color(0xFFF59E0B),
            surface: Color(0xFF101722),
          )
        : const ColorScheme.light(
            primary: Color(0xFF0D9488),
            secondary: Color(0xFFD97706),
            surface: Color(0xFFFFFFFF),
          ),
  );

  final wrapped = MediaQuery(
    data: MediaQueryData(
      size: logicalSize,
      devicePixelRatio: dpr,
      platformBrightness: isDark ? Brightness.dark : Brightness.light,
    ),
    child: Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Theme(
        data: theme,
        child: Material(
          type: MaterialType.transparency,
          child: SizedBox(
            width: w,
            height: h,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20.0),
              child: widget,
            ),
          ),
        ),
      ),
    ),
  );

  final repaintBoundary = RenderRepaintBoundary();
  final pipelineOwner = PipelineOwner();
  final focusManager = FocusManager();
  final buildOwner = BuildOwner(focusManager: focusManager);

  final rootLayer = OffsetLayer();
  rootLayer.attach(repaintBoundary);
  pipelineOwner.rootNode = repaintBoundary;
  repaintBoundary.scheduleInitialLayout();
  repaintBoundary.scheduleInitialPaint(rootLayer);

  final rootElement = RenderObjectToWidgetAdapter<RenderBox>(
    container: repaintBoundary,
    child: wrapped,
  ).attachToRenderTree(buildOwner);

  try {
    buildOwner.buildScope(rootElement);
    buildOwner.finalizeTree();
    repaintBoundary.layout(BoxConstraints.tight(logicalSize));
    pipelineOwner.flushLayout();
    pipelineOwner.flushCompositingBits();
    pipelineOwner.flushPaint();

    // Allow a brief settle tick in case memory images or fonts finish decoding.
    await Future<void>.delayed(const Duration(milliseconds: 24));
    buildOwner.buildScope(rootElement);
    buildOwner.finalizeTree();
    repaintBoundary.layout(BoxConstraints.tight(logicalSize));
    pipelineOwner.flushLayout();
    pipelineOwner.flushCompositingBits();
    pipelineOwner.flushPaint();

    final image = await repaintBoundary.toImage(pixelRatio: dpr);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode offscreen widget image to PNG.');
      }
      return byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
    } finally {
      image.dispose();
    }
  } finally {
    // Cleanly detach offscreen render tree & focus manager.
    rootElement.update(
      RenderObjectToWidgetAdapter<RenderBox>(container: repaintBoundary),
    );
    buildOwner.finalizeTree();
    if (rootLayer.attached) {
      rootLayer.detach();
    }
    focusManager.dispose();
  }
}

/// Renders a declarative `quds:ui` SDUI node map offscreen to a high-DPI PNG.
Future<Uint8List> renderQudsSduiTreeToPng(
  Map<Object?, Object?> uiTree, {
  required double widthDp,
  required double heightDp,
  double? pixelRatio,
  bool isDark = true,
  bool rtl = true,
  Uint8List? Function(String assetPath)? assetLoader,
  Uint8List? Function(String relPath)? workDirFileLoader,
}) {
  final renderer = QudsSduiRenderer(
    onAction: (_, [__ = const {}]) async {},
    assetLoader: assetLoader,
    fileBytesLoader: workDirFileLoader,
  );
  final widget = Builder(
    builder: (ctx) => renderer.render(ctx, uiTree),
  );
  return renderFlutterWidgetOffscreenToPng(
    widget,
    widthDp: widthDp,
    heightDp: heightDp,
    pixelRatio: pixelRatio,
    isDark: isDark,
    rtl: rtl,
  );
}

/// Normalizes optional interactive button slots declared by a `.qapp` widget.
List<Map<String, Object?>> _extractWidgetControls(Object? rawControls) {
  if (rawControls is! List) return const [];
  final out = <Map<String, Object?>>[];
  for (final item in rawControls) {
    if (item is! Map) continue;
    final id = '${item['id'] ?? item['action'] ?? ''}'.trim();
    if (id.isEmpty) continue;
    final label = '${item['label'] ?? id}'.trim();
    final payload = <String, Object?>{};
    final rawPay = item['payload'];
    if (rawPay is Map) {
      for (final e in rawPay.entries) {
        payload['${e.key}'] = e.value;
      }
    }
    out.add({
      'id': id,
      'label': label,
      'payload': payload,
    });
    if (out.length >= 5) break;
  }
  return out;
}

/// Extracts a normalized envelope from the raw map returned by a `.qapp`'s
/// `renderHomeWidget(state, info)` or `onHomeWidgetAction(...)`.
Map<String, Object?> _extractHomeWidgetEnvelope(Object? rawTree) {
  if (rawTree is! Map) {
    return {'ok': false, 'error': 'renderHomeWidget did not return a Map.'};
  }
  if (rawTree['ui'] is Map) {
    final nextMs = rawTree['nextUpdateMs'] is num
        ? (rawTree['nextUpdateMs'] as num).toInt()
        : 0;
    final refMin = rawTree['refreshMinutes'] is num
        ? (rawTree['refreshMinutes'] as num).toInt()
        : 15;
    final rtl = rawTree['rtl'] is bool ? rawTree['rtl'] as bool : true;
    final isDark =
        rawTree['isDark'] is bool ? rawTree['isDark'] as bool : true;
    final controls = _extractWidgetControls(rawTree['controls']);
    final seekEnabled = rawTree['seekEnabled'] == true;
    final keepLiveProgress = rawTree['keepLiveProgress'] == true;
    final hideRefreshButton = rawTree['hideRefreshButton'] == true;
    return {
      'ok': true,
      'ui': rawTree['ui'] as Map<Object?, Object?>,
      'nextUpdateMs': nextMs,
      'refreshMinutes': refMin.clamp(1, 720),
      'rtl': rtl,
      'isDark': isDark,
      'controls': controls,
      'seekEnabled': seekEnabled,
      'keepLiveProgress': keepLiveProgress,
      'hideRefreshButton': hideRefreshButton,
    };
  }
  return {
    'ok': true,
    'ui': rawTree,
    'nextUpdateMs': 0,
    'refreshMinutes': 15,
    'rtl': true,
    'isDark': true,
    'controls': const <Map<String, Object?>>[],
    'seekEnabled': false,
    'keepLiveProgress': false,
    'hideRefreshButton': false,
  };
}

class _WarmWidgetRunnerEntry {
  _WarmWidgetRunnerEntry({
    required this.key,
    required this.signature,
    required this.workspace,
    required this.runner,
  });

  final String key;
  final String signature;
  final QudsWorkspace workspace;
  final QappIsolatedRunner runner;
  DateTime lastUsed = DateTime.now();
  Timer? idleTimer;
}

final Map<String, _WarmWidgetRunnerEntry> _warmWidgetRunners = {};
final Map<String, Future<void>> _warmRunnerLocks = {};

Future<T> _synchronizedForKey<T>(String key, Future<T> Function() fn) async {
  final prev = _warmRunnerLocks[key] ?? Future<void>.value();
  final completer = Completer<void>();
  _warmRunnerLocks[key] = prev.catchError((_) {}).then((_) => completer.future);
  await prev.catchError((_) {});
  try {
    return await fn();
  } finally {
    completer.complete();
  }
}

void _evictWarmRunner(String key) {
  final entry = _warmWidgetRunners.remove(key);
  if (entry == null) return;
  entry.idleTimer?.cancel();
  entry.runner.terminate(reason: 'widget_cache_evict').catchError((_) {});
}

void _touchWarmRunner(_WarmWidgetRunnerEntry entry) {
  entry.lastUsed = DateTime.now();
  entry.idleTimer?.cancel();
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return;
  }
  entry.idleTimer = Timer(const Duration(seconds: 45), () {
    _evictWarmRunner(entry.key);
  });
}

Future<_WarmWidgetRunnerEntry> _acquireWarmWidgetRunner({
  required String qappPath,
  required String workDirPath,
  required String packageId,
  required int widgetId,
}) async {
  final file = File(qappPath);
  final stat = await file.stat();
  final sig = '${stat.size}_${stat.modified.millisecondsSinceEpoch}';
  final cacheKey = '$qappPath|$workDirPath';
  final existing = _warmWidgetRunners[cacheKey];
  if (existing != null && existing.signature == sig && existing.runner.isAlive) {
    _touchWarmRunner(existing);
    return existing;
  }
  if (existing != null) {
    _evictWarmRunner(cacheKey);
  }

  // Keep memory footprint tiny: cap warm widget isolates at 2 packages (LRU).
  while (_warmWidgetRunners.length >= 2) {
    String? oldestKey;
    DateTime? oldestTime;
    for (final e in _warmWidgetRunners.entries) {
      if (oldestTime == null || e.value.lastUsed.isBefore(oldestTime)) {
        oldestTime = e.value.lastUsed;
        oldestKey = e.key;
      }
    }
    if (oldestKey == null) break;
    _evictWarmRunner(oldestKey);
  }

  final rawBytes = await file.readAsBytes();
  final decoded = QappCodec.decode(rawBytes);
  final ws = decoded.package.toWorkspace();
  final m = decoded.package.manifest;
  final effPkgId = packageId.isNotEmpty ? packageId : m.id;
  final workDir = Directory(workDirPath);
  if (!workDir.existsSync()) {
    workDir.createSync(recursive: true);
  }

  // Load bundled fonts once per package load.
  await registerQappBundledFonts(ws.binaryAssets);

  final runner = await QappIsolatedRunner.spawn(
    workspace: ws,
    workDirPath: workDirPath,
    instanceId: 'widget_${effPkgId}_$widgetId',
    instanceName: m.displayName(isArabic: true),
    env: m.defaultEnv,
  );
  final entry = _WarmWidgetRunnerEntry(
    key: cacheKey,
    signature: sig,
    workspace: ws,
    runner: runner,
  );
  _warmWidgetRunners[cacheKey] = entry;
  _touchWarmRunner(entry);
  return entry;
}

Future<QudsRenderedHomeWidget> _runQappHomeWidgetPipeline({
  required String qappPath,
  required String workDirPath,
  required String packageId,
  required double widthDp,
  required double heightDp,
  required Map<String, Object?> config,
  required int widgetId,
  required bool isDark,
  required bool rasterizePng,
  double? pixelRatio,
  String? action,
  Map<String, Object?> actionPayload = const {},
}) async {
  final file = File(qappPath);
  if (!file.existsSync()) {
    return QudsRenderedHomeWidget(
      ok: false,
      error: 'Package file not found: $qappPath',
    );
  }
  final cacheKey = '$qappPath|$workDirPath';
  final keepWarm = !Platform.environment.containsKey('FLUTTER_TEST');

  return _synchronizedForKey<QudsRenderedHomeWidget>(cacheKey, () async {
    try {
      final entry = await _acquireWarmWidgetRunner(
        qappPath: qappPath,
        workDirPath: workDirPath,
        packageId: packageId,
        widgetId: widgetId,
      );
      final ws = entry.workspace;
      final runner = entry.runner;

      try {
        final w = widthDp.clamp(80.0, 600.0);
        final h = heightDp.clamp(48.0, 600.0);
        final info = <String, Object?>{
          'widgetId': widgetId,
          'width': w,
          'height': h,
          'sizeClass': classifyQudsWidgetSize(w, h),
          'config': config,
          'isDark': isDark,
          'nowMs': DateTime.now().millisecondsSinceEpoch,
        };
        final baseState = <String, Object?>{
          'ar': true,
          '_platform': Platform.operatingSystem,
          '_workDir': workDirPath,
        };
        final resp = (action != null && action.isNotEmpty)
            ? await runner.dispatchHomeWidgetAction(
                baseState,
                info,
                action,
                actionPayload,
              )
            : await runner.renderHomeWidget(baseState, info);
        if (!resp.ok || resp.uiTree == null) {
          return QudsRenderedHomeWidget(
            ok: false,
            error: resp.error ?? 'renderHomeWidget failed.',
          );
        }

        final env = _extractHomeWidgetEnvelope(resp.uiTree);
        if (env['ok'] != true) {
          return QudsRenderedHomeWidget(
            ok: false,
            error: '${env['error'] ?? 'Invalid widget envelope'}',
          );
        }
        final uiTree = env['ui'] as Map<Object?, Object?>;
        final nextUpdateMs = (env['nextUpdateMs'] as int?) ?? 0;
        final refreshMinutes = (env['refreshMinutes'] as int?) ?? 15;
        final rtl = (env['rtl'] as bool?) ?? true;
        final treeDark = (env['isDark'] as bool?) ?? isDark;
        final controls =
            (env['controls'] as List<Map<String, Object?>>?) ?? const [];
        final seekEnabled = env['seekEnabled'] == true;
        final keepLiveProgress = env['keepLiveProgress'] == true;
        final hideRefreshButton = env['hideRefreshButton'] == true;

        Uint8List? png;
        if (rasterizePng) {
          png = await renderQudsSduiTreeToPng(
            uiTree,
            widthDp: w,
            heightDp: h,
            pixelRatio: pixelRatio,
            isDark: treeDark,
            rtl: rtl,
            assetLoader: (assetPath) => ws.readAssetBytes(assetPath),
            workDirFileLoader: (relPath) {
              final clean = relPath.replaceAll('\\', '/').trim();
              if (clean.isEmpty || clean.contains('..')) return null;
              final f = File('$workDirPath/$clean');
              return f.existsSync() ? f.readAsBytesSync() : null;
            },
          );
        }

        return QudsRenderedHomeWidget(
          ok: true,
          pngBytes: png,
          uiTree: uiTree,
          nextUpdateMs: nextUpdateMs,
          refreshMinutes: refreshMinutes,
          rtl: rtl,
          controls: controls,
          seekEnabled: seekEnabled,
          keepLiveProgress: keepLiveProgress,
          hideRefreshButton: hideRefreshButton,
        );
      } catch (e) {
        _evictWarmRunner(cacheKey);
        return QudsRenderedHomeWidget(ok: false, error: '$e');
      } finally {
        if (!keepWarm) {
          _evictWarmRunner(cacheKey);
        } else {
          _touchWarmRunner(entry);
        }
      }
    } catch (e) {
      _evictWarmRunner(cacheKey);
      return QudsRenderedHomeWidget(ok: false, error: '$e');
    }
  });
}

/// Executes `renderHomeWidget(state, info)` inside an isolated `.qapp` worker
/// and returns both the raw SDUI tree and (optionally) the rasterized PNG.
Future<QudsRenderedHomeWidget> renderQappHomeWidget({
  required String qappPath,
  required String workDirPath,
  required String packageId,
  required double widthDp,
  required double heightDp,
  Map<String, Object?> config = const {},
  int widgetId = 0,
  bool isDark = true,
  bool rasterizePng = true,
  double? pixelRatio,
}) {
  return _runQappHomeWidgetPipeline(
    qappPath: qappPath,
    workDirPath: workDirPath,
    packageId: packageId,
    widthDp: widthDp,
    heightDp: heightDp,
    config: config,
    widgetId: widgetId,
    isDark: isDark,
    rasterizePng: rasterizePng,
    pixelRatio: pixelRatio,
  );
}

/// Executes `onHomeWidgetAction(state, info, action, payload)` inside an
/// isolated `.qapp` worker and immediately rasterizes the updated widget PNG
/// in the same worker session without opening the app.
Future<QudsRenderedHomeWidget> dispatchQappHomeWidgetAction({
  required String qappPath,
  required String workDirPath,
  required String packageId,
  required double widthDp,
  required double heightDp,
  required String action,
  Map<String, Object?> payload = const {},
  Map<String, Object?> config = const {},
  int widgetId = 0,
  bool isDark = true,
  bool rasterizePng = true,
  double? pixelRatio,
}) {
  return _runQappHomeWidgetPipeline(
    qappPath: qappPath,
    workDirPath: workDirPath,
    packageId: packageId,
    widthDp: widthDp,
    heightDp: heightDp,
    config: config,
    widgetId: widgetId,
    isDark: isDark,
    rasterizePng: rasterizePng,
    pixelRatio: pixelRatio,
    action: action,
    actionPayload: payload,
  );
}

/// Queries optional `homeWidgetConfigSchema()` from a `.qapp` package.
Future<Map<String, Object?>> inspectQappHomeWidgetSchema({
  required String qappPath,
  required String workDirPath,
  required String packageId,
}) async {
  final file = File(qappPath);
  if (!file.existsSync()) return const {};
  try {
    final rawBytes = await file.readAsBytes();
    final decoded = QappCodec.decode(rawBytes);
    final ws = decoded.package.toWorkspace();
    final m = decoded.package.manifest;
    final runner = await QappIsolatedRunner.spawn(
      workspace: ws,
      workDirPath: workDirPath,
      instanceId: 'widget_schema_${packageId.isNotEmpty ? packageId : m.id}',
      instanceName: m.displayName(isArabic: true),
      env: m.defaultEnv,
    );
    try {
      final resp = await runner.getHomeWidgetConfigSchema();
      if (resp.ok) {
        return Map<String, Object?>.from(resp.extra);
      }
      return const {};
    } finally {
      await runner.terminate(reason: 'widget_schema_done');
    }
  } catch (_) {
    return const {};
  }
}

/// Checks quickly whether a `.qapp` package source/workspace declares
/// `renderHomeWidget(`.
bool qappBytesSupportHomeWidget(Uint8List qappBytes) {
  try {
    final decoded = QappCodec.decode(qappBytes);
    final ws = decoded.package.toWorkspace();
    final entry = ws.readFile(ws.entryPoint) ?? '';
    return entry.contains('renderHomeWidget(');
  } catch (_) {
    return false;
  }
}

Map<String, Object?> _decodeJsonObjectMap(Object? raw) {
  final out = <String, Object?>{};
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final dec = jsonDecode(raw);
      if (dec is Map) {
        for (final e in dec.entries) {
          out['${e.key}'] = e.value;
        }
      }
    } catch (_) {}
  } else if (raw is Map) {
    for (final e in raw.entries) {
      out['${e.key}'] = e.value;
    }
  }
  return out;
}

Map<String, Object?> _serializeNativeWidgetResult(
  int widgetId,
  QudsRenderedHomeWidget rendered,
) {
  return {
    'widgetId': widgetId,
    'ok': rendered.ok,
    'pngBytes': rendered.pngBytes,
    'nextUpdateMs': rendered.nextUpdateMs,
    'refreshMinutes': rendered.refreshMinutes,
    'controlsJson': jsonEncode(rendered.controls),
    'seekEnabled': rendered.seekEnabled,
    'keepLiveProgress': rendered.keepLiveProgress,
    'hideRefreshButton': rendered.hideRefreshButton,
    'error': rendered.error,
  };
}

/// Shared handler processing a batch of widget render requests from Android
/// (used by both the foreground `MainActivity` engine and headless background
/// `FlutterEngine`).
Future<List<Map<String, Object?>>> handleNativeHomeWidgetRenderBatch(
  List<dynamic> requests,
) async {
  final results = <Map<String, Object?>>[];
  for (final raw in requests) {
    if (raw is! Map) continue;
    final req = Map<Object?, Object?>.from(raw);
    final widgetId =
        req['widgetId'] is num ? (req['widgetId'] as num).toInt() : 0;
    final qappPath = '${req['qappPath'] ?? ''}'.trim();
    final workDirPath = '${req['workDirPath'] ?? ''}'.trim();
    final packageId = '${req['packageId'] ?? ''}'.trim();
    final widthDp =
        req['widthDp'] is num ? (req['widthDp'] as num).toDouble() : 320.0;
    final heightDp =
        req['heightDp'] is num ? (req['heightDp'] as num).toDouble() : 160.0;
    final isDark = req['isDark'] == true;
    final config = _decodeJsonObjectMap(req['configJson'] ?? req['config']);

    final rendered = await renderQappHomeWidget(
      qappPath: qappPath,
      workDirPath: workDirPath,
      packageId: packageId,
      widthDp: widthDp,
      heightDp: heightDp,
      config: config,
      widgetId: widgetId,
      isDark: isDark,
      rasterizePng: true,
    );

    results.add(_serializeNativeWidgetResult(widgetId, rendered));
  }
  return results;
}

/// Shared handler executing an interactive widget button/seek tap directly in
/// Dart/Quds without launching the UI Activity, returning the updated widget
/// PNG and interactive overlay metadata.
Future<Map<String, Object?>> handleNativeHomeWidgetAction(
  Map<dynamic, dynamic> rawReq,
) async {
  final widgetId =
      rawReq['widgetId'] is num ? (rawReq['widgetId'] as num).toInt() : 0;
  final qappPath = '${rawReq['qappPath'] ?? ''}'.trim();
  final workDirPath = '${rawReq['workDirPath'] ?? ''}'.trim();
  final packageId = '${rawReq['packageId'] ?? ''}'.trim();
  final widthDp =
      rawReq['widthDp'] is num ? (rawReq['widthDp'] as num).toDouble() : 320.0;
  final heightDp = rawReq['heightDp'] is num
      ? (rawReq['heightDp'] as num).toDouble()
      : 160.0;
  final isDark = rawReq['isDark'] == true;
  final action = '${rawReq['action'] ?? ''}'.trim();
  final config = _decodeJsonObjectMap(rawReq['configJson'] ?? rawReq['config']);
  final payload =
      _decodeJsonObjectMap(rawReq['payloadJson'] ?? rawReq['payload']);

  final rendered = await dispatchQappHomeWidgetAction(
    qappPath: qappPath,
    workDirPath: workDirPath,
    packageId: packageId,
    widthDp: widthDp,
    heightDp: heightDp,
    action: action,
    payload: payload,
    config: config,
    widgetId: widgetId,
    isDark: isDark,
    rasterizePng: true,
  );
  return _serializeNativeWidgetResult(widgetId, rendered);
}

/// Wires essential headless Android capabilities (native media playback, seek,
/// pause, resume, speed, stop, and haptics) when widgets run inside the
/// background `FlutterEngine` while Quds Player's foreground UI is closed.
void _installHeadlessBackgroundCapabilityDelegate() {
  if (!Platform.isAndroid || Platform.environment.containsKey('FLUTTER_TEST')) {
    return;
  }
  const alarmsCh = MethodChannel('quds.runtime/alarms');
  QappHostCapabilityBridge.setPlatformDelegate(
    QappPlatformCapabilityDelegate(
      onPlayAlarmSound: (pkgId, soundPath, title, body, stopLabel) async {
        try {
          final res = await alarmsCh.invokeMethod<dynamic>('playAlarmSound', {
            'packageId': pkgId,
            'soundPath': soundPath,
            'title': title,
            'body': body,
            'stopLabel': stopLabel,
            'startMs': 0,
          });
          if (res is Map) return Map<String, Object?>.from(res);
          return {'ok': true};
        } catch (e) {
          return {'ok': false, 'error': '$e'};
        }
      },
      onPlayMediaSeekable:
          (pkgId, soundPath, title, body, stopLabel, startMs) async {
        try {
          final res = await alarmsCh.invokeMethod<dynamic>('playAlarmSound', {
            'packageId': pkgId,
            'soundPath': soundPath,
            'title': title,
            'body': body,
            'stopLabel': stopLabel,
            'startMs': startMs,
          });
          if (res is Map) return Map<String, Object?>.from(res);
          return {'ok': true};
        } catch (e) {
          return {'ok': false, 'error': '$e'};
        }
      },
      onStopAlarmSound: () async {
        try {
          return (await alarmsCh.invokeMethod<bool>('stopAlarmSound')) == true;
        } catch (_) {
          return false;
        }
      },
      onGetAudioStatus: () async {
        try {
          final res = await alarmsCh.invokeMethod<dynamic>('getAudioStatus');
          if (res is Map) return Map<String, Object?>.from(res);
        } catch (_) {}
        return {'ok': false, 'playing': false};
      },
      onSeekAudio: (posMs) async {
        try {
          return (await alarmsCh.invokeMethod<bool>(
                'seekAudio',
                {'positionMs': posMs},
              )) ==
              true;
        } catch (_) {
          return false;
        }
      },
      onPauseAudio: () async {
        try {
          return (await alarmsCh.invokeMethod<bool>('pauseAudio')) == true;
        } catch (_) {
          return false;
        }
      },
      onResumeAudio: () async {
        try {
          return (await alarmsCh.invokeMethod<bool>('resumeAudio')) == true;
        } catch (_) {
          return false;
        }
      },
      onSetAudioSpeed: (spd) async {
        try {
          return (await alarmsCh.invokeMethod<bool>(
                'setAudioSpeed',
                {'speed': spd},
              )) ==
              true;
        } catch (_) {
          return false;
        }
      },
      onHaptic: (style) async {
        try {
          if (style == 'heavy') {
            await HapticFeedback.heavyImpact();
          } else if (style == 'medium') {
            await HapticFeedback.mediumImpact();
          } else {
            await HapticFeedback.lightImpact();
          }
          return true;
        } catch (_) {
          return false;
        }
      },
    ),
  );
}

/// Runtime reference ensuring Dart release AOT never tree-shakes
/// [qudsHomeWidgetBackgroundMain] even when `assert(...)` is stripped.
@pragma('vm:entry-point')
final Future<void> Function() qudsHomeWidgetBackgroundEntrypointRef =
    qudsHomeWidgetBackgroundMain;

/// Ensures AOT tree-shaker retains [qudsHomeWidgetBackgroundMain] and registers
/// the foreground render & interactive action handlers on
/// `quds.runtime/home_widgets`.
void registerQudsHomeWidgetForegroundBridge() {
  if (qudsHomeWidgetBackgroundEntrypointRef.hashCode == -1) {
    return;
  }
  if (!Platform.isAndroid || Platform.environment.containsKey('FLUTTER_TEST')) {
    return;
  }
  const ch = MethodChannel('quds.runtime/home_widgets');
  ch.setMethodCallHandler((call) async {
    if (call.method == 'renderWidgetsBatch') {
      final list = call.arguments is List ? call.arguments as List : const [];
      return handleNativeHomeWidgetRenderBatch(list);
    }
    if (call.method == 'dispatchWidgetAction') {
      final map = call.arguments is Map ? call.arguments as Map : const {};
      return handleNativeHomeWidgetAction(map);
    }
    return null;
  });
}

/// Headless background Flutter entrypoint launched by Android's
/// `QudsWidgetRenderManager` when rendering or handling interactive button taps
/// on Home Screen Widgets while Quds Player is closed in the background.
@pragma('vm:entry-point')
Future<void> qudsHomeWidgetBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installHeadlessBackgroundCapabilityDelegate();
  const ch = MethodChannel('quds.runtime/home_widgets_bg');
  ch.setMethodCallHandler((call) async {
    if (call.method == 'renderWidgetsBatch') {
      final list = call.arguments is List ? call.arguments as List : const [];
      return handleNativeHomeWidgetRenderBatch(list);
    }
    if (call.method == 'dispatchWidgetAction') {
      final map = call.arguments is Map ? call.arguments as Map : const {};
      return handleNativeHomeWidgetAction(map);
    }
    return null;
  });
  try {
    await ch.invokeMethod<void>('backgroundEngineReady');
  } catch (_) {}
}
