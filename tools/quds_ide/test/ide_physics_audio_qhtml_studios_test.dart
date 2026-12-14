// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart' as ide;

const _artifactDir =
    '/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d2459b59-ff31-4ae1-8c65-99ea0a1c9c13';

Future<void> _loadFonts() async {
  final cairo = File('assets/fonts/Cairo.ttf');
  if (cairo.existsSync()) {
    final l = FontLoader('Cairo');
    l.addFont(Future.value(ByteData.sublistView(cairo.readAsBytesSync())));
    await l.load();
  }
  final mono = File('assets/fonts/JetBrainsMono-Regular.ttf');
  if (mono.existsSync()) {
    final bytes = mono.readAsBytesSync();
    for (final fam in ['JetBrainsMono', 'monospace']) {
      final l = FontLoader(fam);
      l.addFont(Future.value(ByteData.sublistView(bytes)));
      await l.load();
    }
  }
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  for (final cand in [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/home/antigravity/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final f = File(cand);
    if (f.existsSync()) {
      final l = FontLoader('MaterialIcons');
      l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await l.load();
      break;
    }
  }
}

Future<void> _capturePng(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 160));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  if (Directory(_artifactDir).existsSync()) {
    final out = File('$_artifactDir/$fileName');
    await tester.runAsync(() async {
      await out.writeAsBytes(bytes!);
    });
  }
}

Future<void> _openStudio(WidgetTester tester, String itemSubstring) async {
  await tester.tap(find.byKey(const Key('ide_v29_power_menu')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  final itemFinder = find.descendant(
    of: find.byType(PopupMenuItem<String>),
    matching: find.textContaining(itemSubstring),
  );
  expect(itemFinder, findsWidgets);
  await tester.tap(itemFinder.first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('Quds IDE v3.0.0 Creative Studios — Pure Engine Unit Tests', () {
    test(
        '#3 createDefaultPhysicsLabWorld steps real QudsPhysicsWorld & emits code',
        () {
      final world = createDefaultPhysicsLabWorld();
      expect(world.bodies.length, greaterThanOrEqualTo(4));
      expect(world.springs, isNotEmpty);
      final initialY = world.bodies['ball_1']!.y;
      for (var i = 0; i < 30; i++) {
        world.step(1.0 / 60.0);
      }
      expect(world.bodies['ball_1']!.y, isNot(equals(initialY)));

      final code = generateQudsPhysicsCode(world);
      expect(code, contains('use quds:physics as phys'));
      expect(code, contains('phys.addSpring'));
      expect(code, contains('phys.step(world'));
    });

    test(
        '#4 synthesizeQudsSfxSamples & encodeQudsWav16 produce valid RIFF/WAVE',
        () {
      final p = qudsBuiltInSfxPresets.first;
      final samples = synthesizeQudsSfxSamples(
        waveform: p.waveform,
        freqHz: p.freqHz,
        slideHz: p.slideHz,
        durationMs: p.durationMs,
        attack: p.attack,
        decay: p.decay,
        sustain: p.sustain,
        release: p.release,
      );
      expect(samples.length, greaterThan(1000));
      final wav = encodeQudsWav16(samples);
      expect(wav.length, 44 + samples.length * 2);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');

      final code = generateQudsAudioSynthCode(
        presetId: p.id,
        waveform: p.waveform,
        freqHz: p.freqHz,
        slideHz: p.slideHz,
        durationMs: p.durationMs,
        attack: p.attack,
        decay: p.decay,
        sustain: p.sustain,
        release: p.release,
      );
      expect(code, contains('use quds:audio as audio'));
      expect(code, contains('audio.synth'));
    });

    test('#6 renderQhtmlTemplatePreview interpolates {{}}, {% if %}, {% for %}',
        () {
      const tpl = '''
<section>
  <span class="badge">{{ badge }}</span>
  <h1>{{ title }}</h1>
  {% if active %}<p>{{ desc }}</p>{% endif %}
  <ul>{% for x in rows %}<li>{{ x.k }}: {{ x.v }}</li>{% endfor %}</ul>
</section>
''';
      const ctx = '''
{
  "badge": "Quds Web",
  "title": "مرحباً قدس",
  "active": true,
  "desc": "معاينة حية",
  "rows": [{"k": "A", "v": "1"}, {"k": "B", "v": "2"}]
}
''';
      final res = renderQhtmlTemplatePreview(tpl, ctx);
      expect(res.error, isNull);
      expect(res.headings, ['مرحباً قدس']);
      expect(res.paragraphs, ['معاينة حية']);
      expect(res.listItems, ['A: 1', 'B: 2']);
      expect(res.badges, ['Quds Web']);
      expect(res.renderedHtml, contains('<h1>مرحباً قدس</h1>'));
    });
  });

  group('Quds IDE v3.0.0 Desktop E2E + 6 HiDPI Screenshots (1280x800)', () {
    testWidgets(
      'verifies #3 Physics Lab, #4 Audio SFX Synth, #6 QHTML Studio & captures 6 PNGs',
      (WidgetTester tester) async {
        await tester.runAsync(_loadFonts);
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final captureKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: captureKey,
            child: ide.QudsIdeApp(),
          ),
        );

        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          if (find
              .byKey(const Key('ide_v29_power_menu'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        await tester.pump();
        expect(find.byKey(const Key('ide_v29_power_menu')), findsOneWidget);

        // SHOT 1: #3a 2D Physics & Colliders Lab — Initial Simulation + Spring + Ramp
        await _openStudio(tester, 'الفيزياء');
        expect(find.byKey(const Key('ide_physics_lab_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_01_physics_lab_simulation.png',
        );

        // SHOT 2: #3b 2D Physics Lab — Spawn Extra Ball & Box + Impulse Burst
        await tester.tap(find.byKey(const Key('ide_physics_add_ball_btn')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(find.byKey(const Key('ide_physics_add_box_btn')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tap(find.byKey(const Key('ide_physics_impulse_btn')));
        await tester.pump(const Duration(milliseconds: 160));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_02_physics_lab_impulse_burst.png',
        );

        // SHOT 3: #4a Procedural Audio SFX & Waveform Synth Studio — Laser Preset
        await _openStudio(tester, 'الصوتية');
        expect(find.byKey(const Key('ide_audio_sfx_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_03_audio_sfx_laser_synth.png',
        );

        // SHOT 4: #4b Audio SFX Studio — Explosion Preset + Real 16-bit WAV Export
        await tester.tap(find.byKey(const Key('ide_sfx_preset_explosion')));
        await tester.pump(const Duration(milliseconds: 140));
        await tester.tap(find.byKey(const Key('ide_audio_export_wav_btn')));
        await tester.pump(const Duration(milliseconds: 160));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_04_audio_sfx_explosion_wav.png',
        );

        // SHOT 5: #6a QHTML Responsive Studio — Desktop Live Preview
        await _openStudio(tester, 'QHTML');
        expect(find.byKey(const Key('ide_qhtml_studio_view')), findsOneWidget);
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_05_qhtml_responsive_desktop.png',
        );

        // SHOT 6: #6b QHTML Responsive Studio — Mobile Frame Preview
        await tester.tap(find.text('هاتف'));
        await tester.pump(const Duration(milliseconds: 300));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_06_qhtml_responsive_mobile.png',
        );

        // SHOT 7: #6c QHTML Compiled HTML Output Inspector
        await tester.tap(find.byKey(const Key('ide_qhtml_toggle_html_btn')));
        await tester.pump(const Duration(milliseconds: 180));
        await _capturePng(
          tester,
          captureKey,
          'quds_ide_v30_07_qhtml_compiled_html.png',
        );
      },
    );
  });
}
