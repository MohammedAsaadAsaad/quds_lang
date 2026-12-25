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

/// Result of executing a `.qapp`'s `renderHomeWidget` and rasterizing it to PNG.
class QudsRenderedHomeWidget {
  const QudsRenderedHomeWidget({
    required this.ok,
    this.pngBytes,
    this.uiTree,
    this.nextUpdateMs = 0,
    this.refreshMinutes = 15,
    this.rtl = true,
    this.error = '',
  });

  final bool ok;
  final Uint8List? pngBytes;
  final Map<Object?, Object?>? uiTree;
  final int nextUpdateMs;
  final int refreshMinutes;
  final bool rtl;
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

/// Extracts a normalized `{ui, nextUpdateMs, refreshMinutes, rtl}` envelope
/// from the raw map returned by a `.qapp`'s `renderHomeWidget(state, info)`.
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
    return {
      'ok': true,
      'ui': rawTree['ui'] as Map<Object?, Object?>,
      'nextUpdateMs': nextMs,
      'refreshMinutes': refMin.clamp(1, 720),
      'rtl': rtl,
      'isDark': isDark,
    };
  }
  return {
    'ok': true,
    'ui': rawTree,
    'nextUpdateMs': 0,
    'refreshMinutes': 15,
    'rtl': true,
    'isDark': true,
  };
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
}) async {
  final file = File(qappPath);
  if (!file.existsSync()) {
    return QudsRenderedHomeWidget(
      ok: false,
      error: 'Package file not found: $qappPath',
    );
  }
  try {
    final rawBytes = await file.readAsBytes();
    final decoded = QappCodec.decode(rawBytes);
    final ws = decoded.package.toWorkspace();
    final m = decoded.package.manifest;
    final effPkgId = packageId.isNotEmpty ? packageId : m.id;
    final workDir = Directory(workDirPath);
    if (!workDir.existsSync()) {
      workDir.createSync(recursive: true);
    }

    // Load any bundled custom fonts before rasterizing.
    await registerQappBundledFonts(ws.binaryAssets);

    final runner = await QappIsolatedRunner.spawn(
      workspace: ws,
      workDirPath: workDirPath,
      instanceId: 'widget_${effPkgId}_$widgetId',
      instanceName: m.displayName(isArabic: true),
      env: m.defaultEnv,
    );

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
      final resp = await runner.renderHomeWidget(
        <String, Object?>{
          'ar': true,
          '_platform': Platform.operatingSystem,
          '_workDir': workDirPath,
        },
        info,
      );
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
      );
    } finally {
      await runner.terminate(reason: 'widget_render_done');
    }
  } catch (e) {
    return QudsRenderedHomeWidget(ok: false, error: '$e');
  }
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
    final config = <String, Object?>{};
    final rawCfg = req['configJson'];
    if (rawCfg is String && rawCfg.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCfg);
        if (decoded is Map) {
          for (final e in decoded.entries) {
            config['${e.key}'] = e.value;
          }
        }
      } catch (_) {}
    } else if (req['config'] is Map) {
      for (final e in (req['config'] as Map).entries) {
        config['${e.key}'] = e.value;
      }
    }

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

    results.add({
      'widgetId': widgetId,
      'ok': rendered.ok,
      'pngBytes': rendered.pngBytes,
      'nextUpdateMs': rendered.nextUpdateMs,
      'refreshMinutes': rendered.refreshMinutes,
      'error': rendered.error,
    });
  }
  return results;
}

/// Runtime reference ensuring Dart release AOT never tree-shakes
/// [qudsHomeWidgetBackgroundMain] even when `assert(...)` is stripped.
@pragma('vm:entry-point')
final Future<void> Function() qudsHomeWidgetBackgroundEntrypointRef =
    qudsHomeWidgetBackgroundMain;

/// Ensures AOT tree-shaker retains [qudsHomeWidgetBackgroundMain] and registers
/// the foreground render handler on `quds.runtime/home_widgets`.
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
    return null;
  });
}

/// Headless background Flutter entrypoint launched by Android's
/// `QudsWidgetRenderService` when rendering Home Screen Widgets while Quds
/// Player is completely closed in the background.
@pragma('vm:entry-point')
Future<void> qudsHomeWidgetBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('quds.runtime/home_widgets_bg');
  ch.setMethodCallHandler((call) async {
    if (call.method == 'renderWidgetsBatch') {
      final list = call.arguments is List ? call.arguments as List : const [];
      return handleNativeHomeWidgetRenderBatch(list);
    }
    return null;
  });
  try {
    await ch.invokeMethod<void>('backgroundEngineReady');
  } catch (_) {}
}
