import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('classifyQudsWidgetSize maps dimensions into 4 responsive buckets', () {
    expect(classifyQudsWidgetSize(150, 110), 'small');
    expect(classifyQudsWidgetSize(340, 85), 'wide');
    expect(classifyQudsWidgetSize(340, 170), 'medium');
    expect(classifyQudsWidgetSize(340, 310), 'large');
  });

  test('computeSafeWidgetPixelRatio keeps bitmap within RemoteViews budget', () {
    for (final dims in const [
      (150.0, 110.0),
      (340.0, 85.0),
      (340.0, 170.0),
      (340.0, 340.0),
    ]) {
      final dpr = computeSafeWidgetPixelRatio(dims.$1, dims.$2);
      final pxW = dims.$1 * dpr;
      final pxH = dims.$2 * dpr;
      expect(pxW, lessThanOrEqualTo(785.0));
      expect(pxH, lessThanOrEqualTo(785.0));
      expect(pxW * pxH, lessThanOrEqualTo(370000.0));
    }
  });

  testWidgets('renderQudsSduiTreeToPng rasterizes RTL Quds SDUI tree offscreen',
      (tester) async {
    final uiTree = <String, Object?>{
      'type': 'box',
      'gradient': ['#052E23', '#0D6B4B'],
      'radius': 20,
      'padding': 14,
      'child': {
        'type': 'column',
        'gap': 6,
        'children': [
          {
            'type': 'text',
            'text': 'مواقيت الصلاة · خان يونس',
            'size': 15,
            'weight': 'bold',
            'color': '#FDE68A',
          },
          {
            'type': 'text',
            'text': 'الظهر ١٢:٠٠ · متبقي ٤٥ د',
            'size': 13,
            'color': '#FFFFFF',
          },
          {
            'type': 'progress',
            'value': 0.65,
            'color': '#F59E0B',
            'bg': '#22FFFFFF',
            'height': 6,
          },
        ],
      },
    };

    final png = await tester.runAsync(
      () => renderQudsSduiTreeToPng(
        uiTree,
        widthDp: 340,
        heightDp: 170,
        isDark: true,
        rtl: true,
      ),
    );
    expect(png, isNotNull);
    expect(png!.length, greaterThan(1000));
    // Verify PNG magic signature \x89PNG\r\n\x1a\n
    expect(png.sublist(0, 8), equals([137, 80, 78, 71, 13, 10, 26, 10]));
  });

  testWidgets('renderQappHomeWidget & inspectQappHomeWidgetSchema E2E on real .qapp',
      (tester) async {
    final tmpDir = Directory.systemTemp.createTempSync('quds_widget_e2e_');
    try {
      const src = r'''
use quds:ui as ui

mkMap(pairs: List) -> Map:
  var out = map:
    "__k": 0
  out.remove("__k")
  var i = 0
  while i + 1 < pairs.length:
    out[pairs[i]] = pairs[i + 1]
    i += 2
  return out

homeWidgetConfigSchema() -> Map:
  return mkMap([
    "title", "ودجت تجريبي",
    "defaultRefreshMinutes", 15,
    "fields", [
      mkMap([
        "key", "theme",
        "label", "المظهر",
        "type", "select",
        "default", "emerald",
        "options", [
          mkMap(["value", "emerald", "label", "زمردي"]),
          mkMap(["value", "night", "label", "ليلي"])
        ]
      ])
    ]
  ])

render(state: Map) -> Map:
  return ui.page(body: ui.text("app"))

renderHomeWidget(state: Map, info: Map) -> Map:
  sz = "{info['sizeClass'] ?? 'medium'}"
  rawCfg = info["config"]
  th = if (rawCfg is Map): "{(rawCfg as Map)['theme'] ?? 'emerald'}" else: "emerald"
  bg = if th == "night": ["#081229", "#13294B"] else: ["#063B2A", "#0E6B4D"]
  tree = ui.box(
    gradient: bg,
    radius: 18,
    padding: 12,
    child: ui.column(gap: 6, children: [
      ui.text("حجم الودجت: {sz}", size: 15, weight: "bold", color: "#FDE68A"),
      ui.text("المظهر: {th}", size: 12, color: "#FFFFFF")
    ])
  )
  return mkMap([
    "ui", tree,
    "refreshMinutes", 15,
    "nextUpdateMs", 1900000000000,
    "rtl", true
  ])
''';
      final manifest = QudsAppManifest(
        id: 'org.quds.widget_demo',
        name: 'Widget Demo',
        nameAr: 'تجربة الودجت',
        version: '1.0.0',
        entryPoint: 'main.quds',
      );
      final pkg = QappPackage.build(
        manifest: manifest,
        files: {'main.quds': src},
      );
      final raw = QappCodec.encode(pkg);
      expect(qappBytesSupportHomeWidget(raw), isTrue);

      final qappFile = File('${tmpDir.path}/demo.qapp')..writeAsBytesSync(raw);
      final workDir = Directory('${tmpDir.path}/work')..createSync();

      final schema = await tester.runAsync(
        () => inspectQappHomeWidgetSchema(
          qappPath: qappFile.path,
          workDirPath: workDir.path,
          packageId: manifest.id,
        ),
      );
      expect(schema?['title'], 'ودجت تجريبي');
      expect((schema?['fields'] as List).length, 1);

      final rendered = await tester.runAsync(
        () => renderQappHomeWidget(
          qappPath: qappFile.path,
          workDirPath: workDir.path,
          packageId: manifest.id,
          widthDp: 340,
          heightDp: 170,
          config: const {'theme': 'night'},
          widgetId: 42,
        ),
      );
      expect(rendered, isNotNull);
      expect(rendered!.ok, isTrue, reason: rendered.error);
      expect(rendered.pngBytes, isNotNull);
      expect(rendered.pngBytes!.length, greaterThan(500));
      expect(rendered.pngBytes!.sublist(0, 4), equals([137, 80, 78, 71]));
      expect(rendered.refreshMinutes, 15);
      expect(rendered.nextUpdateMs, 1900000000000);
    } finally {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    }
  });

  testWidgets('dispatchQappHomeWidgetAction executes interactive buttons & seek without launching app', (tester) async {
    final tmpDir = Directory.systemTemp.createTempSync('quds_widget_act_test_');
    try {
      const src = '''
use quds:ui as ui
use quds:storage as storage

mkMap(pairs: List) -> Map:
  var out = map:
    "__k": 0
  out.remove("__k")
  var i = 0
  while i + 1 < pairs.length:
    out[pairs[i]] = pairs[i + 1]
    i += 2
  return out

render(state: Map) -> Map:
  return ui.page(body: ui.text("app"))

renderHomeWidget(state: Map, info: Map) -> Map:
  raw = storage.get("w_player")
  pm = if raw is Map: raw as Map else: mkMap(["playing", false, "track", 1, "pos", 0.0])
  playing = pm["playing"] == true
  track = (pm["track"] as num? ?? 1).toInt()
  pos = (pm["pos"] as num? ?? 0.0).toDouble()
  tree = ui.box(
    bg: "#063B2A",
    radius: 18,
    padding: 10,
    child: ui.column(gap: 6, children: [
      ui.text("سورة {track} · {if playing: 'يعمل' else: 'متوقف'}", size: 14, weight: "bold", color: "#FFFFFF"),
      ui.progress(value: pos, color: "#F5C451", height: 5.0)
    ])
  )
  return mkMap([
    "ui", tree,
    "controls", [
      mkMap(["id", "prev", "label", "السابق"]),
      mkMap(["id", "toggle_play", "label", "تشغيل"]),
      mkMap(["id", "next", "label", "التالي"])
    ],
    "seekEnabled", true,
    "keepLiveProgress", playing,
    "hideRefreshButton", true,
    "refreshMinutes", 30,
    "rtl", true
  ])

onHomeWidgetAction(state: Map, info: Map, action: String, payload: Map) -> Map:
  raw = storage.get("w_player")
  pm = if raw is Map: raw as Map else: mkMap(["playing", false, "track", 1, "pos", 0.0])
  var playing = pm["playing"] == true
  var track = (pm["track"] as num? ?? 1).toInt()
  var pos = (pm["pos"] as num? ?? 0.0).toDouble()
  if action == "toggle_play":
    playing = not playing
  else if action == "next":
    track += 1
    playing = true
  else if action == "widget_seek":
    pos = (payload["fraction"] as num? ?? 0.5).toDouble()
  storage.set("w_player", mkMap(["playing", playing, "track", track, "pos", pos]))
  return renderHomeWidget(state, info)
''';
      final manifest = QudsAppManifest(
        id: 'org.quds.widget_audio_demo',
        name: 'Audio Widget Demo',
        nameAr: 'مشغّل ودجت تجريبي',
        version: '1.0.0',
        entryPoint: 'main.quds',
      );
      final pkg = QappPackage.build(
        manifest: manifest,
        files: {'main.quds': src},
      );
      final raw = QappCodec.encode(pkg);
      final qappFile = File('${tmpDir.path}/audio_demo.qapp')
        ..writeAsBytesSync(raw);
      final workDir = Directory('${tmpDir.path}/work')..createSync();

      final r1 = await tester.runAsync(
        () => dispatchQappHomeWidgetAction(
          qappPath: qappFile.path,
          workDirPath: workDir.path,
          packageId: manifest.id,
          widthDp: 340,
          heightDp: 170,
          action: 'toggle_play',
          widgetId: 77,
        ),
      );
      expect(r1, isNotNull);
      expect(r1!.ok, isTrue, reason: r1.error);
      expect(r1.controls.length, 3);
      expect(r1.controls[1]['id'], 'toggle_play');
      expect(r1.seekEnabled, isTrue);
      expect(r1.keepLiveProgress, isTrue);
      expect(r1.hideRefreshButton, isTrue);
      expect(r1.pngBytes, isNotNull);
      expect(r1.pngBytes!.sublist(0, 4), equals([137, 80, 78, 71]));

      final r2 = await tester.runAsync(
        () => handleNativeHomeWidgetAction({
          'widgetId': 77,
          'qappPath': qappFile.path,
          'workDirPath': workDir.path,
          'packageId': manifest.id,
          'widthDp': 340,
          'heightDp': 170,
          'action': 'widget_seek',
          'payloadJson': '{"fraction":0.6}',
          'isDark': true,
        }),
      );
      expect(r2, isNotNull);
      expect(r2!['ok'], isTrue);
      expect(r2['seekEnabled'], isTrue);
      expect(r2['hideRefreshButton'], isTrue);
      expect((r2['controlsJson'] as String).contains('toggle_play'), isTrue);
    } finally {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    }
  });
}
