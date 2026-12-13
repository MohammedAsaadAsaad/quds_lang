import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

import '../examples/custom_kernel_lab/kernel/signal_kernel.dart';

void main() {
  group('QudsHostHandle & QudsHostHandleStore', () {
    test('zero-copy storage, typed lookup, serialization, and disposal', () {
      final store = QudsHostHandleStore();
      var disposedCount = 0;
      final data = Float64List.fromList([1.0, -1.0, 0.5, -0.5]);

      final handle = store.put<Float64List>(
        'Float64List',
        data,
        meta: {'samples': data.length},
        onDispose: (_) => disposedCount++,
      );

      expect(handle.type, 'Float64List');
      expect(handle.id, startsWith('float64list_'));
      expect(store.count, 1);
      expect(store.has(handle), isTrue);
      expect(identical(store.get<Float64List>(handle), data), isTrue);
      expect(store.get<String>(handle), isNull);

      // Round-trip across Isolate / JSON map serialization
      final serialized = handle.toMap();
      expect(QudsHostHandle.isHandleMap(serialized), isTrue);
      final restored = QudsHostHandle.tryFromMap(serialized);
      expect(restored, isNotNull);
      expect(restored!.id, handle.id);
      expect(restored.type, 'Float64List');
      expect(identical(store.get<Float64List>(serialized), data), isTrue);
      expect(identical(store.get<Float64List>(handle.id), data), isTrue);

      expect(store.release(handle), isTrue);
      expect(disposedCount, 1);
      expect(store.has(handle), isFalse);
      expect(store.get<Float64List>(handle), isNull);
    });
  });

  group('QudsKernel & host:kernel reflection', () {
    test('executes custom host modules with zero-copy handles & reflection',
        () async {
      final kernel = createSignalLabKernel();
      addTearDown(kernel.dispose);

      final session = kernel.createSession();
      addTearDown(session.dispose);

      final res = await session.run('''
use host:signal as sig
use host:kernel as k

w1 = sig.sineWave(4.0, amp: 2.0, samples: 256, sampleRate: 256.0)
w2 = sig.sineWave(8.0, amp: 1.0, samples: 256, sampleRate: 256.0)
sum = sig.addWaves(w1, w2)
scaled = sig.scaleWave(sum, 0.5)

info = k.info()
mods = k.modules()
widgets = k.widgets()
hasScope = k.hasWidget("signal:scope")
hasSig = k.hasModule("host:signal")
rmsVal = sig.rms(w1)
peakVal = sig.peak(scaled)
countVal = sig.sampleCount(scaled)
spec = sig.spectrum(w1, bins: 8)
released = sig.release(w2)

map:
  "kernelId": info["id"]
  "kernelVersion": info["version"]
  "hasScope": hasScope
  "hasSig": hasSig
  "mods": mods
  "widgets": widgets
  "rms": rmsVal
  "peak": peakVal
  "count": countVal
  "bin4": spec[4]
  "released": released
  "handle": scaled
''');

      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as Map;
      expect(out['kernelId'], 'quds_signal_lab');
      expect(out['kernelVersion'], '1.0.0');
      expect(out['hasScope'], isTrue);
      expect(out['hasSig'], isTrue);
      expect(out['mods'], containsAll(['host:signal', 'host:signal_ui']));
      expect(
          out['widgets'], containsAll(['signal:scope', 'signal:split_pane']));
      // RMS of amp*sin = amp / sqrt(2) = 2 / sqrt(2) = sqrt(2)
      expect(out['rms'] as num, closeTo(math.sqrt2, 1e-3));
      expect(out['count'], 256);
      // 4 Hz bin in 256 samples @ 256 Hz has magnitude amp / 2 = 1.0
      expect(out['bin4'] as num, closeTo(1.0, 1e-3));
      expect(out['released'], isTrue);

      // Native host dereferences the returned QudsHostHandle zero-copy!
      final buf = kernel.handles.get<SignalBuffer>(out['handle']);
      expect(buf, isNotNull);
      expect(buf!.length, 256);
    });

    test('enforces deniedCapabilities on custom kernel modules', () async {
      final kernel = createSignalLabKernel();
      addTearDown(kernel.dispose);

      final session = kernel.createSession(
        deniedCapabilities: {'signal.dsp'},
      );
      addTearDown(session.dispose);

      final res = await session.run('''
use host:signal as sig
sig.sineWave(2.0)
''');

      expect(res.succeeded, isFalse);
      expect('${res.error}', contains('signal.dsp'));
    });

    test('createNotebook shares zero-copy handles across reactive cells',
        () async {
      final kernel = createSignalLabKernel();
      addTearDown(kernel.dispose);

      final nb = kernel.createNotebook(title: 'Signal Lab Notebook');
      addTearDown(nb.session.dispose);

      final c1 = nb.addCell(QudsNotebookCellKind.code, '''
use host:signal as sig
wave = sig.sineWave(5.0, amp: 3.0, samples: 128, sampleRate: 128.0)
''');
      final c2 = nb.addCell(QudsNotebookCellKind.code, '''
peakVal = sig.peak(wave)
peakVal
''');

      final r1 = await nb.runCell(c1.id);
      expect(r1.allSucceeded, isTrue, reason: '${r1.results[c1.id]?.error}');
      final r2 = await nb.runCell(c2.id);
      expect(r2.allSucceeded, isTrue, reason: '${r2.results[c2.id]?.error}');
      expect(r2.results[c2.id]!.value as num, closeTo(3.0, 0.05));
    });
  });

  group('QudsKernelSchema & QudsEditorEngine integration', () {
    test(
        'auto-discovers quds_kernel.json from workspace for autocomplete, hover, and zero false errors',
        () {
      final schemaJson = File('examples/custom_kernel_lab/quds_kernel.json')
          .readAsStringSync();
      final meterSrc =
          File('examples/custom_kernel_lab/widgets/meter_widget.quds')
              .readAsStringSync();
      final dashSrc =
          File('examples/custom_kernel_lab/scripts/signal_dashboard.quds')
              .readAsStringSync();

      // Round-trip verify schema JSON
      final parsedSchema = QudsKernelSchema.tryFromJsonString(schemaJson);
      expect(parsedSchema, isNotNull);
      expect(parsedSchema!.kernelId, 'quds_signal_lab');
      expect(parsedSchema.modules.length, 2);
      expect(parsedSchema.widgets.length, 2);

      // Build workspace ONLY with files + quds_kernel.json (NO Dart kernel instance!)
      final ws = QudsWorkspace(
        name: 'signal_lab_ws',
        files: {
          'quds_kernel.json': schemaJson,
          'widgets/meter_widget.quds': meterSrc,
          'scripts/signal_dashboard.quds': dashSrc,
        },
      );

      // Even with default strict sandbox policy, quds_kernel.json unlocks
      // full autocomplete, hover, and clean analysis with zero false P102/E900/E211!
      final engine = QudsEditorEngine(
        workspace: ws,
        policy: QudsExecutionPolicy.strictSandbox(),
      );

      final analysis = engine.analyze(
        dashSrc,
        file: 'scripts/signal_dashboard.quds',
      );
      final errors = analysis.diagnostics
          .where((d) => d.severity == QudsDiagnosticSeverity.error)
          .toList();
      expect(errors, isEmpty, reason: 'Unexpected errors: $errors');

      // 1. Import autocomplete for `use host:`
      const importSnippet = 'use host:';
      final importItems =
          engine.completeAt(importSnippet, importSnippet.length);
      final importLabels = importItems.map((i) => i.label).toSet();
      expect(
        importLabels,
        containsAll(['host:signal', 'host:signal_ui', 'host:kernel']),
      );

      // 2. Member autocomplete for `sig.`
      const memberSnippet = 'use host:signal as sig\nsig.';
      final memberItems =
          engine.completeAt(memberSnippet, memberSnippet.length);
      final memberLabels = memberItems.map((i) => i.label).toSet();
      expect(memberLabels,
          containsAll(['sineWave', 'addWaves', 'rms', 'spectrum']));

      // 3. Custom widget name autocomplete combines kernel widgets AND pure-Quds defineWidget!
      const widgetSnippet = 'use quds:ui as ui\nui.widget("';
      final widgetItems =
          engine.completeAt(widgetSnippet, widgetSnippet.length);
      final widgetLabels = widgetItems.map((i) => i.label).toSet();
      expect(
        widgetLabels,
        containsAll(['signal:scope', 'signal:split_pane', 'lab:meter_card']),
      );

      // 4. Hover on custom kernel member & on quoted custom widget name
      const hoverSnippet =
          'use host:signal as sig\nuse quds:ui as ui\nw = sig.sineWave(4.0)\nv = ui.custom("signal:scope")';
      final memberHover = engine.hoverAt(
        hoverSnippet,
        hoverSnippet.indexOf('sineWave') + 2,
      );
      expect(memberHover, isNotNull);
      expect(memberHover!.documentation, contains('zero-copy'));

      final widgetHover = engine.hoverAt(
        hoverSnippet,
        hoverSnippet.indexOf('signal:scope') + 3,
      );
      expect(widgetHover, isNotNull);
      expect(widgetHover!.title, 'signal:scope');
      expect(widgetHover.documentation, contains('SignalBuffer'));
    });
  });

  group('Manifest targetKernel & minKernelVersion compatibility', () {
    test(
        'QudsAppManifest & QudsPluginManifest round-trip and checkCompatibility',
        () {
      const manifest = QudsAppManifest(
        id: 'com.lab.signal_app',
        name: 'Signal Analyzer',
        version: '1.0.0',
        targetKernel: 'quds_signal_lab',
        minKernelVersion: '1.2.0',
      );
      final restored = QudsAppManifest.fromJson(manifest.toJson());
      expect(restored.targetKernel, 'quds_signal_lab');
      expect(restored.minKernelVersion, '1.2.0');

      const pluginManifest = QudsPluginManifest(
        id: 'com.lab.plugin',
        name: 'Signal Plugin',
        version: '1.0.0',
        hooks: ['render'],
        targetKernel: 'quds_signal_lab',
        minKernelVersion: '1.0.0',
      );
      final restoredPlugin =
          QudsPluginManifest.fromJson(pluginManifest.toJson());
      expect(restoredPlugin.targetKernel, 'quds_signal_lab');
      expect(restoredPlugin.minKernelVersion, '1.0.0');

      // Running on generic Quds Player (no kernelId) -> unsupportedKernel!
      final playerReport = QappCodec.checkCompatibility(
        manifest,
        QudsRuntimeInfo.currentPlayer,
      );
      expect(playerReport.compatible, isFalse);
      expect(playerReport.unsupportedKernel, isTrue);
      expect(playerReport.requiredKernel, 'quds_signal_lab');
      expect(playerReport.userMessage(isArabic: true),
          contains('quds_signal_lab'));
      expect(playerReport.userMessage(isArabic: false),
          contains('quds_signal_lab'));

      // Wrong kernel ID -> unsupportedKernel!
      final wrongKernel =
          QudsKernelBuilder('other_cad_kernel', version: '2.0.0').build();
      final wrongReport = QappCodec.checkCompatibility(
        manifest,
        wrongKernel.toRuntimeInfo(),
      );
      expect(wrongReport.compatible, isFalse);
      expect(wrongReport.unsupportedKernel, isTrue);

      // Matching kernel ID but too-old version -> unsupportedKernel!
      final oldKernel =
          QudsKernelBuilder('quds_signal_lab', version: '1.0.0').build();
      final oldReport = QappCodec.checkCompatibility(
        manifest,
        oldKernel.toRuntimeInfo(),
      );
      expect(oldReport.compatible, isFalse);
      expect(oldReport.unsupportedKernel, isTrue);

      // Matching kernel ID and sufficient version -> compatible!
      final goodKernel =
          QudsKernelBuilder('quds_signal_lab', version: '1.3.0').build();
      final okReport = QappCodec.checkCompatibility(
        manifest,
        goodKernel.toRuntimeInfo(),
      );
      expect(okReport.compatible, isTrue);
      expect(okReport.unsupportedKernel, isFalse);
    });
  });

  group('QappIsolatedRunner Isolate RPC bridge with custom QudsKernel', () {
    test(
        'isolated worker invokes host:signal & host:kernel via RPC and passes zero-copy handles back to host',
        () async {
      final kernel = createSignalLabKernel();
      addTearDown(kernel.dispose);

      final tmpDir = Directory.systemTemp.createTempSync('quds_kernel_rpc_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });

      final ws = QudsWorkspace(
        name: 'isolated_signal_app',
        files: {
          'main.quds': '''
use quds:ui as ui
use host:signal as sig
use host:signal_ui as sui
use host:kernel as k

render(state: Map) -> Map:
  freq = state["freq"] ?? 4.0
  w = sig.sineWave(freq, amp: 2.0, samples: 128, sampleRate: 128.0)
  rmsVal = sig.rms(w)
  info = k.info()
  kid = info["id"]
  return ui.page(
    title: "Isolated {kid}",
    body: ui.column(
      children: [
        ui.text("RMS={rmsVal}"),
        sui.oscilloscope(w, title: "RPC Scope"),
      ],
    ),
  )
''',
        },
      );

      final runner = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: tmpDir.path,
        kernel: kernel,
      );
      addTearDown(runner.dispose);

      final resp = await runner.render({'freq': 6.0});
      expect(resp.ok, isTrue, reason: '${resp.error}');
      expect(resp.uiTree, isNotNull);
      expect(resp.uiTree!['title'], 'Isolated quds_signal_lab');

      // Extract the oscilloscope custom node & dereference its handle on host!
      final body = resp.uiTree!['body'] as Map;
      final children = body['children'] as List;
      final scopeNode = children[1] as Map;
      expect(scopeNode['type'], 'custom');
      expect(scopeNode['name'], 'signal:scope');
      final props = scopeNode['props'] as Map;
      final handleVal = props['signal'];
      expect(QudsHostHandle.isHandleMap(handleVal), isTrue);

      final nativeBuf = kernel.handles.get<SignalBuffer>(handleVal);
      expect(nativeBuf, isNotNull);
      expect(nativeBuf!.length, 128);
      expect(nativeBuf.computeRms(), closeTo(math.sqrt2, 1e-2));
    });

    test('isolated worker enforces deniedCapabilities on kernel RPC calls',
        () async {
      final kernel = createSignalLabKernel();
      addTearDown(kernel.dispose);

      final tmpDir = Directory.systemTemp.createTempSync('quds_kernel_deny_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });

      final ws = QudsWorkspace(
        name: 'denied_signal_app',
        files: {
          'main.quds': '''
use quds:ui as ui
use host:signal as sig

render(state: Map) -> Map:
  w = sig.sineWave(4.0)
  return ui.page(title: "Should fail", body: ui.text("{w}"))
''',
        },
      );

      final runner = await QappIsolatedRunner.spawn(
        workspace: ws,
        workDirPath: tmpDir.path,
        kernel: kernel,
        deniedCapabilities: {'signal.dsp'},
      );
      addTearDown(runner.dispose);

      final resp = await runner.render({});
      expect(resp.ok, isFalse);
      expect('${resp.error}', contains('signal.dsp'));
    });
  });

  group(
      'Pure-Quds Package Custom Display Widgets (ui.defineWidget / ui.widget)',
      () {
    test(
        'supports defineWidget, defaults, overrides, children, aliases, fallback, and session isolation',
        () async {
      final sessionA = QudsSession(policy: QudsExecutionPolicy.standard());
      final sessionB = QudsSession(policy: QudsExecutionPolicy.standard());
      addTearDown(sessionA.dispose);
      addTearDown(sessionB.dispose);

      final resA = await sessionA.run('''
use quds:ui as ui

_badgeCard(props: Map, children: List) -> Map:
  title = props["title"] ?? "Untitled"
  tone = props["tone"] ?? "neutral"
  return ui.card(
    title: "{title}",
    subtitle: "tone={tone}, children={children.length}",
    body: ui.column(children: children),
  )

_zeroArgBanner() -> Map:
  return ui.banner(title: "Static Pure-Quds Widget")

cardDefaults = map:
  "tone": "info"
ui.defineWidget("pkg:card", _badgeCard, defaults: cardDefaults)
ui.defineWidget("pkg:banner", _zeroArgBanner)

hasCard = ui.hasWidget("pkg:card")
allNames = ui.listWidgets()

node1 = ui.widget("pkg:card", title: "Telemetry", key: "k1", children: [ui.text("Inside")])
alertProps = map:
  "title": "Alert"
  "tone": "danger"
node2 = ui.component("pkg:card", props: alertProps)
node3 = ui.widget("pkg:banner")
hostFallback = ui.widget(
  "host:unregistered_gauge",
  value: 42,
  fallback: ui.text("Fallback 42"),
)

removed = ui.undefineWidget("pkg:banner")
hasBannerAfter = ui.hasWidget("pkg:banner")

map:
  "hasCard": hasCard
  "allNames": allNames
  "node1": node1
  "node2": node2
  "node3": node3
  "hostFallback": hostFallback
  "removed": removed
  "hasBannerAfter": hasBannerAfter
''');

      expect(resA.succeeded, isTrue, reason: '${resA.error}');
      final out = resA.value as Map;
      expect(out['hasCard'], isTrue);
      expect(out['allNames'], ['pkg:banner', 'pkg:card']);
      expect(out['removed'], isTrue);
      expect(out['hasBannerAfter'], isFalse);

      final node1 = out['node1'] as Map;
      expect(node1['type'], 'card');
      expect(node1['key'], 'k1');
      expect(node1['title'], 'Telemetry');
      expect(node1['subtitle'], 'tone=info, children=1');

      final node2 = out['node2'] as Map;
      expect(node2['title'], 'Alert');
      expect(node2['subtitle'], 'tone=danger, children=0');

      final node3 = out['node3'] as Map;
      expect(node3['type'], 'banner');
      expect(node3['title'], 'Static Pure-Quds Widget');

      // Unregistered widget gracefully becomes a host `custom` node with `fallback`
      final hostFallback = out['hostFallback'] as Map;
      expect(hostFallback['type'], 'custom');
      expect(hostFallback['name'], 'host:unregistered_gauge');
      expect((hostFallback['props'] as Map)['value'], 42);
      expect((hostFallback['fallback'] as Map)['type'], 'text');

      // Session isolation: Session B must NOT see Session A's pure-Quds widgets
      final resB = await sessionB.run('''
use quds:ui as ui
ui.hasWidget("pkg:card")
''');
      expect(resB.succeeded, isTrue);
      expect(resB.value, isFalse);
    });

    test('guards against infinite recursive custom widget definitions',
        () async {
      final session = QudsSession(policy: QudsExecutionPolicy.standard());
      addTearDown(session.dispose);

      final res = await session.run('''
use quds:ui as ui

_boom(props: Map) -> Map:
  return ui.widget("pkg:infinite")

ui.defineWidget("pkg:infinite", _boom)
ui.widget("pkg:infinite")
''');

      expect(res.succeeded, isFalse);
      expect('${res.error}', contains('maximum nesting depth'));
    });

    test(
        'runs full Signal Lab workspace (meter_widget.quds + signal_dashboard.quds) end-to-end',
        () async {
      final kernel = createSignalLabKernel();
      addTearDown(kernel.dispose);

      final ws = QudsWorkspace(
        name: 'custom_kernel_lab',
        files: {
          'widgets/meter_widget.quds':
              File('examples/custom_kernel_lab/widgets/meter_widget.quds')
                  .readAsStringSync(),
          'scripts/signal_dashboard.quds':
              File('examples/custom_kernel_lab/scripts/signal_dashboard.quds')
                  .readAsStringSync(),
        },
      );

      final session = kernel.createSession(workspace: ws);
      addTearDown(session.dispose);

      final load = await session.run(
        ws.readFile('scripts/signal_dashboard.quds')!,
        file: 'scripts/signal_dashboard.quds',
      );
      expect(load.succeeded, isTrue, reason: '${load.error}');

      final rendered = await session.run('''
st = initState()
tree1 = render(st)
emptyPayload = map:
st2 = onAction("inc_freq", st, emptyPayload)
tree2 = render(st2)
map:
  "tree1": tree1
  "tree2": tree2
  "freq2": st2["freq"]
''');
      expect(rendered.succeeded, isTrue, reason: '${rendered.error}');
      final out = rendered.value as Map;
      expect(out['freq2'], 4.0);

      final tree1 = out['tree1'] as Map;
      expect(tree1['type'], 'page');
      expect(tree1['title'], 'Quds Signal Lab (1.0.0)');
      final colChildren = (tree1['body'] as Map)['children'] as List;
      // 0: native oscilloscope custom widget
      expect((colChildren[0] as Map)['type'], 'custom');
      expect((colChildren[0] as Map)['name'], 'signal:scope');
      // 1: native splitPane hosting expanded pure-Quds `lab:meter_card` cards!
      final split = colChildren[1] as Map;
      expect(split['type'], 'custom');
      expect(split['name'], 'signal:split_pane');
      final splitChildren = split['children'] as List;
      expect(splitChildren.length, 2);
      expect((splitChildren[0] as Map)['type'], 'card');
      expect((splitChildren[0] as Map)['title'], 'RMS Amplitude');
      expect((splitChildren[1] as Map)['type'], 'card');
      expect((splitChildren[1] as Map)['title'], 'Peak Amplitude');
    });
  });
}
