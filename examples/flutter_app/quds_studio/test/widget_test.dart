import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_studio/app_screen_renderer.dart';
import 'package:quds_studio/main.dart';
import 'package:quds_studio/presets.dart';
import 'package:quds_studio/project_templates.dart';
import 'package:quds_studio/projects_charts_studio.dart';
import 'package:quds_studio/projects_medical.dart';
import 'package:quds_studio/projects_platform_pillars.dart';
import 'package:quds_studio/viz2_widgets.dart';
import 'package:quds_studio/viz_widgets.dart';

void main() {
  testWidgets(
      'Interactive Geometry preset renders QudsGeometryCanvas, centroid output, and updates live on slider move',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(initialPresetIndex: 0));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    expect(find.byKey(const Key('slider_radius')), findsOneWidget);
    expect(find.textContaining('المركز G = (2.67, 1.50)'), findsOneWidget);

    // Move slider and confirm live recomputation succeeds cleanly
    final slider = find.byKey(const Key('slider_radius'));
    await tester.drag(slider, const Offset(60, 0));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
  });

  testWidgets(
      'Debugger preset pauses at breakpoint, evaluates live expression in frame, and resumes to completion',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const QudsStudioApp(initialPresetIndex: 2, autoRunInitial: false),
    );
    await tester.pumpAndSettle();

    // Breakpoint dot should be visible on line 7
    expect(find.byKey(const Key('bp_dot_7')), findsOneWidget);

    // Run -> pauses at line 7
    await tester.tap(find.byKey(const Key('btn_run')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_continue')), findsOneWidget);
    expect(find.byKey(const Key('btn_step_over')), findsOneWidget);
    expect(find.byKey(const Key('btn_step_into')), findsOneWidget);

    // Evaluate live expression inside paused frame
    await tester.enterText(
        find.byKey(const Key('debug_eval_input')), 'i * 100');
    await tester.tap(find.byKey(const Key('btn_debug_eval')));
    await tester.pumpAndSettle();
    expect(find.textContaining('i * 100 => 100'), findsOneWidget);

    // Clear breakpoint and continue to completion
    await tester.tap(find.byKey(const Key('gutter_line_7')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('btn_continue')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_run')), findsOneWidget);
  });

  testWidgets(
      'Code editor detects E202 immutable reassignment and applies one-click Quick Fix',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const QudsStudioApp(initialPresetIndex: 2, autoRunInitial: false),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('quds_code_textfield')),
      'count = 10\ncount = 20\nprint count\n',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('E202'), findsOneWidget);
    expect(find.byKey(const Key('btn_quick_fix')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_quick_fix')));
    await tester.pumpAndSettle();

    expect(find.textContaining('E202'), findsNothing);
    expect(find.text('سليم'), findsOneWidget);
  });

  testWidgets(
      'Policy bridge preset executes host:sensors under System Bridge and flags library error under Sandbox',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(initialPresetIndex: 3));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.textContaining('قراءة الحساس = 24.5'), findsOneWidget);

    // Switch policy to Strict Sandbox -> editor immediately flags P102!
    await tester.tap(find.text('مقيّد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('P102'), findsOneWidget);
  });

  testWidgets(
      'Mobile phone viewport renders 3-tab bottom NavigationBar without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(initialPresetIndex: 0));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.byKey(const Key('mobile_bottom_nav')), findsOneWidget);
    await tester.tap(find.text('اللوحة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
  });

  testWidgets(
      'Smart Enter auto-indents after colon, Tab/Outdent buttons work, and Custom Policy applies dynamically',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const QudsStudioApp(initialPresetIndex: 2, autoRunInitial: false),
    );
    await tester.pumpAndSettle();

    // 1. Smart Enter after `repeat 10:` indents 2 spaces
    final tfFinder = find.byKey(const Key('quds_code_textfield'));
    final tf = tester.widget<TextField>(tfFinder);
    final afterEnter = tf.inputFormatters!.first.formatEditUpdate(
      const TextEditingValue(
        text: 'repeat 10:',
        selection: TextSelection.collapsed(offset: 10),
      ),
      const TextEditingValue(
        text: 'repeat 10:\n',
        selection: TextSelection.collapsed(offset: 11),
      ),
    );
    expect(afterEnter.text, 'repeat 10:\n  ');
    expect(afterEnter.selection.baseOffset, 13);

    // 2. VS Code-style Tab & Outdent quick-key buttons
    tf.controller!.value = const TextEditingValue(
      text: 'print "hi"',
      selection: TextSelection.collapsed(offset: 0),
    );
    await tester.tap(find.byKey(const Key('studio_btn_indent')));
    await tester.pumpAndSettle();
    expect(tf.controller!.text, '  print "hi"');

    await tester.tap(find.byKey(const Key('studio_btn_outdent')));
    await tester.pumpAndSettle();
    expect(tf.controller!.text, 'print "hi"');

    // 3. Horizontal scrolling is enabled by default and toggles cleanly with Wrap button
    expect(find.byKey(const Key('studio_editor_hscroll')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_toggle_wrap')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('studio_editor_hscroll')), findsNothing);
    await tester.tap(find.byKey(const Key('btn_toggle_wrap')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('studio_editor_hscroll')), findsOneWidget);

    // 4. Open Custom Policy dialog and grant host:sensors dynamically
    await tester.tap(find.byKey(const Key('btn_custom_policy')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switch_allow_sensors')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_apply_custom_policy')));
    await tester.pumpAndSettle();
    expect(find.text('مخصّص'), findsOneWidget);
  });

  testWidgets(
      'Quds Studio showcases 60fps animation, 3D Surface + Vector Field, Graph, Data/FFT, Micro-App Form, Call Tree, Time-Travel, Bytecode VM, and Reactive Notebook',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. Preset 4: 60fps Physics Pendulum + Animation Controls Bar
    await tester.pumpWidget(
        const QudsStudioApp(key: ValueKey(4), initialPresetIndex: 4));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    expect(find.byKey(const Key('quds_animation_bar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_anim_step')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('quds_animation_bar')),
        matching: find.textContaining('#1'),
      ),
      findsOneWidget,
    );

    // 2. Preset 5: 3D Surface + Vector Field
    await tester.pumpWidget(
        const QudsStudioApp(key: ValueKey(5), initialPresetIndex: 5));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_surface3d_canvas')), findsOneWidget);
    expect(find.byKey(const Key('quds_vector_field_canvas')), findsOneWidget);

    // 3. Preset 6: Interactive Graph
    await tester.pumpWidget(
        const QudsStudioApp(key: ValueKey(6), initialPresetIndex: 6));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_graph_canvas')), findsOneWidget);

    // 4. Preset 7: DataTable CSV + FFT Spectrum
    await tester.pumpWidget(
        const QudsStudioApp(key: ValueKey(7), initialPresetIndex: 7));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('متوسط المبيعات حسب المدينة'), findsOneWidget);

    // 5. Preset 8: Micro-App Form Controls
    await tester.pumpWidget(
        const QudsStudioApp(key: ValueKey(8), initialPresetIndex: 8));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_form_output_card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_input_recalc')));
    await tester.pumpAndSettle();
    expect(find.textContaining('(1)'), findsOneWidget);

    // 6. Preset 9: Call Tree Profiler + Time-Travel + Bytecode VM + Notebook tab
    await tester.pumpWidget(
        const QudsStudioApp(key: ValueKey(9), initialPresetIndex: 9));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_profiler_tab')), findsOneWidget);
    expect(find.textContaining('fib(1) => 1'), findsWidgets);

    // Disable Trace -> Bytecode VM is active by default, verify ⚡ VM badge!
    await tester.tap(find.byKey(const Key('chip_profiler_timetravel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_run')));
    await tester.pumpAndSettle();
    expect(find.textContaining('⚡ VM ·'), findsOneWidget);

    // Switch to Notebook tab inside Inspector
    await tester.tap(find.text('الدفتر التفاعلي'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_notebook_panel')), findsOneWidget);
  });

  testWidgets(
      'Quds Studio Multi-File Project Workspace browses nested folders, edits modules, and executes project',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
        key: ValueKey('workspace_test'), autoRunInitial: false));
    await tester.pumpAndSettle();

    // Open the 6th Inspector tab: Project Workspace (scroll TabBar into view first)
    final projTab = find.byKey(const Key('inspector_project_tab'));
    await tester.ensureVisible(projTab);
    await tester.pumpAndSettle();
    await tester.tap(projTab);
    await tester.pumpAndSettle();

    // Verify nested files & folders from orbital_lab template are listed
    expect(find.text('orbital_lab'), findsOneWidget);
    expect(
        find.byKey(const Key('ws_file_core/constants.quds')), findsOneWidget);
    expect(find.byKey(const Key('ws_file_math/vec.quds')), findsOneWidget);

    // Open nested file `core/constants.quds` into editor
    final constantsNode = find.byKey(const Key('ws_file_core/constants.quds'));
    await tester.ensureVisible(constantsNode);
    await tester.pumpAndSettle();
    await tester.tap(constantsNode);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workspace_active_file_bar')), findsOneWidget);
    expect(find.textContaining('orbital_lab / core/constants.quds'),
        findsOneWidget);

    // Run full multi-file project (executes `main.quds` importing physics/index -> integrator -> core/constants + math/vec!)
    await tester.tap(find.byKey(const Key('workspace_run_project_btn')));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Verify live Plot Canvas, Summary Table, and Interactive Sliders rendered from multi-file execution!
    expect(find.byType(QudsPlotCanvas), findsOneWidget);
    expect(find.text('ملخص المحاكاة'), findsOneWidget);
    expect(find.textContaining('السرعة الابتدائية'), findsOneWidget);
  });

  testWidgets(
      'Quds Studio renders live telemetry HUD for Pendulum and progressive gradient Butterfly with timeline scrubber',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. Pendulum preset (index 4): live telemetry HUD + timeline scrubber
    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('pendulum_hud'),
      initialPresetIndex: 4,
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    expect(find.byKey(const Key('quds_telemetry_hud')), findsOneWidget);
    expect(find.byKey(const Key('anim_timeline_scrubber')), findsOneWidget);
    expect(find.textContaining('KE:'), findsOneWidget);
    expect(find.textContaining('PE:'), findsOneWidget);

    // 2. Temple Fay Butterfly preset (index 10): progressive gradient drawing + live progress HUD
    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('butterfly_hud'),
      initialPresetIndex: 10,
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    expect(find.byKey(const Key('quds_telemetry_hud')), findsOneWidget);
    expect(find.textContaining('0.0 %'), findsOneWidget);
    expect(find.textContaining('0/320'), findsOneWidget);

    // Step forward several frames -> percentage and drawn points advance from first point!
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('btn_anim_step')));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('0.0 %'), findsNothing);
    expect(find.textContaining('#4'), findsOneWidget);
  });

  test(
      'All real-time motion presets across all scientific, simulation & game folders execute cleanly across multiple time frames with live telemetry',
      () async {
    final animated = studioPresets.where((p) => p.isAnimated).toList();
    expect(animated.length, greaterThanOrEqualTo(65));

    for (final preset in animated) {
      final session = QudsSession(allowTopLevelRebind: true);
      final frames = await session.runTimeline(
        preset.code,
        frames: 4,
        dt: 0.25,
        file: preset.fileName,
      );
      await session.dispose();

      expect(frames, hasLength(4), reason: 'Preset ${preset.id} frame count');
      for (var i = 0; i < frames.length; i++) {
        final f = frames[i];
        expect(f.succeeded, isTrue,
            reason: 'Preset ${preset.id} failed on frame $i: ${f.error}');
        final scene = f.lastGeometryScene;
        final plot = f.lastPlot;
        final s3 = f.lastSurface3D;
        expect(scene != null || plot != null || s3 != null, isTrue,
            reason: 'Preset ${preset.id} missing visual output on frame $i');
        expect(f.animationSpec, isNotNull,
            reason: 'Preset ${preset.id} missing animation spec on frame $i');
        if (scene != null) {
          expect(scene.readings, isNotEmpty,
              reason:
                  'Preset ${preset.id} missing telemetry readings on frame $i');
        }
      }
    }
  });

  testWidgets(
      'Examples Tree Explorer navigates domains, launches Solar Orbit and Pen presets, and Prev/Next steppers work seamlessly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
        key: ValueKey('gallery_test'), autoRunInitial: false));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('preset_quick_bar')), findsOneWidget);

    // Open Collapsible Tree Explorer -> expand Sciences -> Astronomy -> Solar Orbit
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tree_domain_sciences')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder_card_astronomy')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('gallery_item_solar_orbit')));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Verify Solar Orbit ran live with telemetry HUD
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    expect(find.byKey(const Key('quds_telemetry_hud')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('quds_telemetry_hud')),
        matching: find.textContaining('AU'),
      ),
      findsOneWidget,
    );

    // Reopen Tree -> tap Reveal Active -> Solar Orbit is highlighted as active!
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_reveal_active')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gallery_item_solar_orbit')), findsOneWidget);
    expect(find.byKey(const Key('tree_active_badge')), findsOneWidget);

    // Collapse all -> expand Pen category -> launch quds:pen Islamic Star!
    await tester.tap(find.byKey(const Key('btn_collapse_all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gallery_item_solar_orbit')), findsNothing);
    await tester.tap(find.byKey(const Key('tree_domain_gamesAndSims')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder_card_pen')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('gallery_item_pen_islamic_star')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    expect(find.textContaining('المحاور'), findsWidgets);
  });

  testWidgets(
      'Mobile phone layout keeps compact header, scrollable visual stage with >=300px unobstructed canvas, standalone telemetry HUD, and settings sheet',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // Preset 16: projectile_live (animation + telemetry HUD + multiple sliders)
    await tester.pumpWidget(
      const QudsStudioApp(
          key: ValueKey('mobile_scroll'), initialPresetIndex: 16),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Switch to Canvas tab on mobile bottom NavigationBar
    await tester.tap(find.text('اللوحة'));
    await tester.pumpAndSettle();

    // 1. Visual stage is vertically scrollable and canvas is guaranteed >= 300px tall
    expect(find.byKey(const Key('visual_stage_scroll')), findsOneWidget);
    final canvasSize =
        tester.getSize(find.byKey(const Key('quds_geometry_canvas')));
    expect(canvasSize.height, greaterThanOrEqualTo(300.0));

    // 2. Standalone telemetry HUD renders cleanly below canvas (never overlapping it)
    final canvasRect =
        tester.getRect(find.byKey(const Key('quds_geometry_canvas')));
    final hudRect = tester.getRect(find.byKey(const Key('quds_telemetry_hud')));
    expect(hudRect.top, greaterThanOrEqualTo(canvasRect.bottom));

    // 3. Scroll down inside visual_stage_scroll to verify sliders are smoothly reachable
    await tester.drag(
      find.byKey(const Key('visual_stage_scroll')),
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('slider_v0')), findsOneWidget);

    // 4. Compact mobile settings button opens BottomSheet with Policy & Engine toggles
    await tester.tap(find.byKey(const Key('btn_mobile_settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('policy_selector')), findsOneWidget);
    expect(find.byKey(const Key('btn_custom_policy')), findsOneWidget);
  });

  testWidgets(
      'Line Quality panel controls sharpness, smoothness, glow, and anti-aliasing live, and Chemistry/Math categories run smoothly via Tree',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const QudsStudioApp(
          key: ValueKey('line_quality_test'), initialPresetIndex: 12),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // 1. Open inline Line Quality panel from Visual Stage header
    await tester.tap(find.byKey(const Key('btn_line_quality')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quds_line_quality_panel')), findsOneWidget);

    // 2. Switch to Razor Crisp preset -> verify glow drops to 0.0 and strokeScale updates
    await tester.tap(find.byKey(const Key('line_preset_crisp')));
    await tester.pumpAndSettle();
    var geoCanvas =
        tester.widget<QudsGeometryCanvas>(find.byType(QudsGeometryCanvas));
    expect(geoCanvas.lineStyle, QudsLineStyleSettings.crisp);

    // 3. Toggle Anti-Aliasing -> AA OFF
    await tester.tap(find.byKey(const Key('toggle_line_aa')));
    await tester.pumpAndSettle();
    geoCanvas =
        tester.widget<QudsGeometryCanvas>(find.byType(QudsGeometryCanvas));
    expect(geoCanvas.lineStyle.antiAlias, isFalse);

    // 4. Switch to Soft Glow preset + 120 FPS Ultra smoothness -> verify both persist
    await tester.tap(find.byKey(const Key('fps_chip_120')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('line_preset_softGlow')));
    await tester.pumpAndSettle();
    geoCanvas =
        tester.widget<QudsGeometryCanvas>(find.byType(QudsGeometryCanvas));
    expect(geoCanvas.lineStyle.targetFps, 120);
    expect(geoCanvas.lineStyle.glowIntensity,
        QudsLineStyleSettings.softGlow.glowIntensity);

    // 5. Launch Chemistry Titration pH curve via Collapsible Tree
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tree_domain_sciences')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder_card_chemistry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('gallery_item_chem_titration_ph')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.descendant(
        of: find.byKey(const Key('quds_telemetry_hud')),
        matching: find.textContaining('pH اللحظي'),
      ),
      findsOneWidget,
    );

    // 6. Launch Mathematics Riemann Integral via Collapsible Tree
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tree_domain_mathAndCs')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder_card_mathematics')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const Key('gallery_item_math_riemann_integral')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.descendant(
        of: find.byKey(const Key('quds_telemetry_hud')),
        matching: find.textContaining('مجموع ريمان'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'Collapsible Tree starts all-collapsed, launches full Workspaces directly, tracks active selection, and live-searches across 138 presets + 5 Workspaces',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
        key: ValueKey('folder_hub_test'), autoRunInitial: false));
    await tester.pumpAndSettle();

    // 1. Open Tree Explorer -> ALL root nodes start COLLAPSED cleanly in Dark Mode!
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();
    final dialogCtx =
        tester.element(find.byKey(const Key('quds_examples_tree_dialog')));
    expect(Theme.of(dialogCtx).brightness, Brightness.dark);
    expect(find.byKey(const Key('examples_tree_list')), findsOneWidget);
    expect(find.byKey(const Key('tree_node_workspaces')), findsOneWidget);
    expect(find.byKey(const Key('folder_card_biology')), findsNothing);
    expect(find.byKey(const Key('tree_workspace_quds_shop_pos')), findsNothing);

    // 2. Expand Sciences -> Biology -> verifies SIR Epidemic inside collapsed branch
    await tester.tap(find.byKey(const Key('tree_domain_sciences')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('folder_card_biology')), findsOneWidget);
    await tester.tap(find.byKey(const Key('folder_card_biology')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const Key('gallery_item_bio_sir_epidemic')), findsOneWidget);

    // 3. Live search "ECG" across all presets and launch Live ECG Monitor!
    await tester.enterText(
        find.byKey(const Key('gallery_search_input')), 'ECG');
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const Key('gallery_item_bio_live_ecg_monitor')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.descendant(
        of: find.byKey(const Key('quds_telemetry_hud')),
        matching: find.textContaining('BPM'),
      ),
      findsOneWidget,
    );

    // 4. Direct 1-tap "المشاريع (5)" button opens Workspaces branch & launches POS Shop!
    await tester.tap(find.byKey(const Key('btn_open_workspaces_tree')));
    await tester.pumpAndSettle();
    final posNode = find.byKey(const Key('tree_workspace_quds_shop_pos'));
    expect(posNode, findsOneWidget);
    await tester.ensureVisible(posNode);
    await tester.pumpAndSettle();
    await tester.tap(posNode);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('quds_image_card_assets/banner.bmp')),
        findsOneWidget);
    expect(find.byKey(const Key('quds_form_output_card')), findsOneWidget);
  });

  testWidgets(
      'Benchmarks category compiles all 6 heavy presets to Register VM and displays live timing & 3-run median UI',
      (tester) async {
    // 1. Verify all 6 benchmark presets compile cleanly to QudsBytecodeVm (zero AST fallback!)
    final benches = studioPresets
        .where((p) => p.category == StudioCategory.benchmarks)
        .toList();
    expect(benches, hasLength(6));
    for (final b in benches) {
      final compiled =
          QudsBytecodeCompiler.tryCompileSource(b.code, file: b.fileName);
      expect(compiled, isNotNull,
          reason: 'Benchmark ${b.id} must compile to Register Bytecode VM');
    }

    // 2. Open Quds Studio on phone viewport, expand Quds 1.2 & VM -> Benchmarks -> Fib(30)
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('bench_ui_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tree_domain_languageAndVm')));
    await tester.pumpAndSettle();
    final benchFolder = find.byKey(const Key('folder_card_benchmarks'));
    await tester.ensureVisible(benchFolder);
    await tester.pumpAndSettle();
    await tester.tap(benchFolder);
    await tester.pumpAndSettle();

    // Launch Recursive fib(30) benchmark -> runs automatically on Register VM!
    final fibItem = find.byKey(const Key('gallery_item_bench_fib_30'));
    await tester.ensureVisible(fibItem);
    await tester.pumpAndSettle();
    await tester.tap(fibItem);
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(find.byKey(const Key('quds_benchmark_card')), findsOneWidget);
    expect(find.byKey(const Key('bench_elapsed_readout')), findsOneWidget);
    expect(find.textContaining('832040'), findsWidgets);
    expect(find.textContaining('Quds Register VM'), findsOneWidget);

    // Run 3-run median benchmark directly from UI button
    await tester.tap(find.byKey(const Key('btn_bench_run_3x')));
    await tester.pumpAndSettle(const Duration(seconds: 8));
    expect(find.textContaining('Median of 3 runs'), findsOneWidget);
  });

  testWidgets(
      'Multi-Project Workspace Manager switches between asset-enabled projects, renders binary BMP images, and creates custom JSON assets',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('assets_projects_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Open Project Workspace tab
    final projTab = find.byKey(const Key('inspector_project_tab'));
    await tester.ensureVisible(projTab);
    await tester.pumpAndSettle();
    await tester.tap(projTab);
    await tester.pumpAndSettle();

    // Switch to Quds Shop POS project (JSON catalog + CSV coupons + binary BMP banner)
    await tester.tap(find.byKey(const Key('project_template_quds_shop_pos')));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(
        find.byKey(const Key('ws_file_assets/catalog.json')), findsOneWidget);
    expect(find.byKey(const Key('ws_file_assets/banner.bmp')), findsOneWidget);
    expect(find.byKey(const Key('quds_form_output_card')), findsOneWidget);
    expect(find.byKey(const Key('quds_image_card_assets/banner.bmp')),
        findsOneWidget);

    // Add a custom JSON asset via "+ أصل" dialog
    final newAssetBtn = find.byKey(const Key('workspace_new_asset_btn'));
    await tester.ensureVisible(newAssetBtn);
    await tester.pumpAndSettle();
    await tester.tap(newAssetBtn);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('new_asset_path_field')),
      'assets/promo.json',
    );
    await tester.tap(find.byKey(const Key('confirm_new_asset_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ws_file_assets/promo.json')), findsOneWidget);

    // Switch to Extensions Host project and verify it executes live
    final extChip =
        find.byKey(const Key('project_template_quds_extensions_host'));
    await tester.ensureVisible(extChip);
    await tester.pumpAndSettle();
    await tester.tap(extChip);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
        find.byKey(const Key('ws_file_assets/plugins.json')), findsOneWidget);
    expect(
      find.byKey(const Key('ws_file_extensions/smart_discount.quds')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('quds_form_output_card')), findsOneWidget);
  });

  test(
      'Heavy VM Lab template promotes all 4 nested kernels to Tier-1 and matches AST checksums identically',
      () async {
    final ws = buildHeavyVmLabProject();
    // Use lighter parameters in unit test for fast AST verification while exercising all 4 kernels.
    ws.writeFile('core/config/workload.quds', '''
SUITE_LABEL = "Unit Parity Suite"
SIEVE_LIMIT = 2000
SIEVE_ROUNDS = 2
MATMUL_N = 12
NBODY_COUNT = 12
NBODY_STEPS = 5
MANDEL_SIZE = 24
MANDEL_ITER = 20
''');
    final policy = QudsExecutionPolicy.standard(
      maxSteps: 10000000,
      maxCollectionLength: 50000,
      timeout: const Duration(seconds: 10),
    );
    final astSession = QudsSession(policy: policy, projectWorkspace: ws);
    final vmSession = QudsSession(policy: policy, projectWorkspace: ws);

    final precompiled = vmSession.precompileWorkspace();
    expect(precompiled.length, 8);
    for (final kernel in [
      'math/kernels/sieve.quds',
      'math/kernels/matmul.quds',
      'math/kernels/nbody.quds',
      'math/kernels/mandelbrot.quds',
    ]) {
      final info = vmSession.inspectCompiledWorkspaceFile(kernel);
      expect(info, isNotNull, reason: 'Expected compiled artifact for $kernel');
      expect(info!.tier1Promoted, isTrue,
          reason: '$kernel must promote to Tier-1');
      expect(info.tier1Functions, isNotEmpty);
      expect(info.tier1Disassembly, isNotNull);
      expect(info.isUpToDate, isTrue);
    }

    final astRes = await astSession.runProject(preferBytecode: false);
    final vmRes = await vmSession.runProject(preferBytecode: true);
    expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
    expect(vmRes.succeeded, isTrue, reason: '${vmRes.error}');
    expect(vmRes.stdout, astRes.stdout);

    await astSession.dispose();
    await vmSession.dispose();
  });

  testWidgets(
      'Heavy VM & Compiled Lab UI precompiles nested files, opens .qbc artifact inspector, and runs live CodePush edit',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('heavy_vm_lab_ui_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    final projTab = find.byKey(const Key('inspector_project_tab'));
    await tester.ensureVisible(projTab);
    await tester.pumpAndSettle();
    await tester.tap(projTab);
    await tester.pumpAndSettle();

    // Select Heavy VM & Compiled Lab template
    final labChip = find.byKey(const Key('project_template_heavy_vm_lab'));
    await tester.ensureVisible(labChip);
    await tester.pumpAndSettle();
    expect(labChip, findsOneWidget);
    await tester.tap(labChip);
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(find.byKey(const Key('workspace_compile_lab_card')), findsOneWidget);
    expect(find.byKey(const Key('ws_file_math/kernels/sieve.quds')),
        findsOneWidget);

    // Precompile all 8 .quds files and inspect generated .quds_cache/ tree
    await tester.tap(find.byKey(const Key('lab_precompile_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ws_compiled_cache_folder')), findsOneWidget);

    final sieveQbc = find.byKey(const Key('ws_qbc_math/kernels/sieve.quds'));
    await tester.ensureVisible(sieveQbc);
    await tester.pumpAndSettle();
    await tester.tap(sieveQbc);
    await tester.pumpAndSettle();

    // Compiled Artifact Inspector dialog displays Tier-1 details & disassembly
    expect(find.byKey(const Key('compiled_artifact_dialog')), findsOneWidget);
    expect(find.textContaining('countPrimesRepeated()'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    // Run live CodePush edit and verify surgical single-file recompile summary
    final liveEditBtn = find.byKey(const Key('lab_codepush_edit_btn'));
    await tester.ensureVisible(liveEditBtn);
    await tester.pumpAndSettle();
    await tester.tap(liveEditBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('core/config/workload.quds'), findsWidgets);
  });

  testWidgets(
      'AI Agent Sandbox Lab runs CodeAct, Edge AI FFT, blocks Prompt-Injection, and executes Self-Healing CodePush Skill',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('ai_agent_lab_ui_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Open AI Agent Lab directly from the toolbar
    await tester.tap(find.byKey(const Key('btn_open_ai_lab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_agent_lab_page')), findsOneWidget);

    // 1. Run CodeAct Tool-Calling Agent
    await tester.tap(find.byKey(const Key('ai_lab_run_btn')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('ai_lab_result_banner')), findsOneWidget);
    expect(find.textContaining('CodeAct done | paid=7'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('ai_security_audit_log')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('ai_security_audit_log')), findsOneWidget);

    // Scroll back up to scenario selector chips
    await tester.scrollUntilVisible(
      find.byKey(const Key('ai_scenario_edge_ai_fft')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );

    // 2. Run Edge AI FFT Signal Pipeline
    await tester.tap(find.byKey(const Key('ai_scenario_edge_ai_fft')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai_lab_run_btn')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.textContaining('Edge FFT ready | peak1=bin7'), findsOneWidget);

    // 3. Run Prompt-Injection Defense (blocked by QudsCapability!)
    final injChip = find.byKey(const Key('ai_scenario_prompt_injection'));
    await tester.ensureVisible(injChip);
    await tester.pumpAndSettle();
    await tester.tap(injChip);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai_lab_run_btn')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.textContaining('ai.email.send'), findsWidgets);
    await tester.scrollUntilVisible(
      find.byKey(const Key('ai_security_audit_log')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('BLOCKED'), findsOneWidget);

    // 4. Run Self-Extending AI Skill + Atomic Verifier Loop + inspect vip.qbc
    await tester.scrollUntilVisible(
      find.byKey(const Key('ai_scenario_self_healing_skill')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    final healChip = find.byKey(const Key('ai_scenario_self_healing_skill'));
    await tester.ensureVisible(healChip);
    await tester.pumpAndSettle();
    await tester.tap(healChip);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai_lab_run_btn')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.byKey(const Key('ai_self_heal_timeline')), findsOneWidget);
    expect(find.textContaining('Self-Healed Skill OK'), findsOneWidget);

    final inspectBtn = find.byKey(const Key('ai_inspect_skill_qbc_btn'));
    await tester.ensureVisible(inspectBtn);
    await tester.pumpAndSettle();
    await tester.tap(inspectBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('compiled_artifact_dialog')), findsOneWidget);
    expect(find.textContaining('vipDiscount()'), findsOneWidget);
  });

  testWidgets(
      'Mobile phone visual stage scrolls smoothly across combined plot + form + table + BMP blueprint + animated canvas without clipping',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('mobile_scroll_multi_output_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Open Workspaces tree and launch AI Agent Sandbox (plot + form + table)
    await tester.tap(find.byKey(const Key('btn_open_workspaces_tree')));
    await tester.pumpAndSettle();
    final medEngSec =
        find.byKey(const Key('tree_ws_section_medicalEngineering'));
    await tester.ensureVisible(medEngSec);
    await tester.pumpAndSettle();
    await tester.tap(medEngSec);
    await tester.pumpAndSettle();
    final aiNode = find.byKey(const Key('tree_workspace_ai_agent_sandbox'));
    await tester.ensureVisible(aiNode);
    await tester.pumpAndSettle();
    await tester.tap(aiNode);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Verify visual_stage_scroll scrolls smoothly and renders ALL 3 outputs (plot + form + table)
    final scrollFinder = find.byKey(const Key('visual_stage_scroll'));
    expect(scrollFinder, findsOneWidget);
    expect(find.byKey(const Key('quds_plot_canvas')), findsOneWidget);
    await tester.drag(scrollFinder, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quds_form_output_card')), findsOneWidget);
    await tester.drag(scrollFinder, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.textContaining('ORD-101'), findsOneWidget);

    // Launch 4-Stroke Turbo Engine project (60fps geometry + dyno plot + BMP blueprint + form)
    await tester.tap(find.byKey(const Key('btn_open_workspaces_tree')));
    await tester.pumpAndSettle();
    final engNode = find.byKey(const Key('tree_workspace_v4_turbo_engine'));
    await tester.ensureVisible(engNode);
    await tester.pumpAndSettle();
    await tester.tap(engNode);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const Key('quds_geometry_canvas')), findsOneWidget);
    await tester.drag(scrollFinder, const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('quds_plot_canvas')), findsOneWidget);
    await tester.drag(scrollFinder, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('quds_image_card_assets/engine_blueprint.bmp')),
      findsOneWidget,
    );
  });

  testWidgets(
      'Full-Screen Standalone App mode launches touch-interactive Neon Brick Breaker cleanly on mobile with finger gestures',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('standalone_fullscreen_game_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Launch Neon Brick Breaker directly as a Full-Screen Standalone App from Categorized Games Hub folder
    await tester.tap(find.byKey(const Key('btn_open_workspaces_tree')));
    await tester.pumpAndSettle();
    final gamesSec = find.byKey(const Key('tree_ws_section_gamesHub'));
    await tester.ensureVisible(gamesSec);
    await tester.pumpAndSettle();
    await tester.tap(gamesSec);
    await tester.pumpAndSettle();
    final arcadeGenre = find.byKey(const Key('tree_game_genre_arcadeMind'));
    await tester.ensureVisible(arcadeGenre);
    await tester.pumpAndSettle();
    await tester.tap(arcadeGenre);
    await tester.pumpAndSettle();
    final fullBtn = find.byKey(
      const Key('tree_workspace_fullscreen_neon_brick_breaker'),
    );
    await tester.ensureVisible(fullBtn);
    await tester.pumpAndSettle();
    await tester.tap(fullBtn);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byKey(const Key('quds_standalone_app_page')), findsOneWidget);
    expect(
        find.byKey(const Key('quds_touch_pointer_listener')), findsOneWidget);
    expect(find.byKey(const Key('quds_telemetry_hud')), findsOneWidget);
    expect(find.byKey(const Key('standalone_btn_reset_game')), findsOneWidget);

    // Simulate finger tap + horizontal slide on the full-screen game canvas
    final canvas = find.byKey(const Key('quds_geometry_canvas'));
    expect(canvas, findsOneWidget);
    await tester.tap(canvas);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.drag(canvas, const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 120));

    // Toggle collapsible controls drawer inside standalone app
    await tester.tap(find.byKey(const Key('btn_standalone_controls')));
    await tester.pump(const Duration(milliseconds: 150));

    // Exit standalone full-screen mode back to Quds Studio
    await tester.tap(find.byKey(const Key('btn_exit_standalone_app')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quds_standalone_app_page')), findsNothing);
  });

  testWidgets(
      'Multi-screen Quds Smart Store app navigates across Home, Catalog, Product Detail, Cart, Checkout & Receipt with Sound toggle',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('multiscreen_store_app_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Launch Quds Smart Store directly in Full-Screen Standalone App Mode
    await tester.tap(find.byKey(const Key('btn_open_workspaces_tree')));
    await tester.pumpAndSettle();
    final storeFullBtn = find.byKey(
      const Key('tree_workspace_fullscreen_quds_smart_store_app'),
    );
    await tester.ensureVisible(storeFullBtn);
    await tester.pumpAndSettle();
    await tester.tap(storeFullBtn);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.byKey(const Key('quds_standalone_app_page')), findsOneWidget);
    expect(find.byKey(const Key('quds_multiscreen_app_view')), findsOneWidget);
    expect(find.byKey(const Key('quds_app_bottom_nav')), findsOneWidget);

    // Toggle Sound OFF and back ON via top bar
    await tester.tap(find.byKey(const Key('btn_standalone_sound_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_standalone_sound_toggle')));
    await tester.pumpAndSettle();

    // Screen 1 -> Screen 2 (Catalog tab)
    await tester.tap(find.byKey(const Key('app_tab_catalog')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_card_cat_p1')), findsOneWidget);

    // Screen 2 -> Screen 3 (Product Detail deep screen + Back button!)
    await tester.tap(find.byKey(const Key('app_card_cat_p1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_nav_back_btn')), findsOneWidget);

    // Pop back to Catalog
    await tester.tap(find.byKey(const Key('app_nav_back_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_card_cat_p1')), findsOneWidget);

    // Screen 4 (Cart tab) -> Screen 5 (Checkout) -> Screen 6 (Receipt!)
    await tester.tap(find.byKey(const Key('app_tab_cart')));
    await tester.pumpAndSettle();
    final checkoutBtn = find.byKey(const Key('app_btn_proceed_checkout'));
    await tester.ensureVisible(checkoutBtn);
    await tester.pumpAndSettle();
    await tester.tap(checkoutBtn);
    await tester.pumpAndSettle();

    final confirmBtn = find.byKey(const Key('app_btn_confirm_order'));
    await tester.ensureVisible(confirmBtn);
    await tester.pumpAndSettle();
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('QDS-1001'), findsWidgets);

    // Exit standalone full-screen app cleanly
    await tester.tap(find.byKey(const Key('btn_exit_standalone_app')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quds_standalone_app_page')), findsNothing);
  });

  test(
      '2D & 3D Pro Chart Studio projects execute cleanly across all chart views and styling options',
      () async {
    // 1. 2D Pro Charts Studio: test all 5 views (multi-chart dashboard, combo, donut, radar, static paper)
    final ws2d = buildCharts2DStudioProject();
    final session2d = QudsSession(
      policy: QudsExecutionPolicy.scientific(
        maxSteps: 1000000,
        timeout: const Duration(seconds: 5),
      ),
    );
    session2d.attachWorkspace(ws2d);
    for (final view in [
      'لوحة متكاملة',
      'أعمدة + خط',
      'دونات',
      'رادار AI',
      'تقرير علمي صامت',
    ]) {
      final res = await session2d.runProject(
        interactiveInputs: {'view': view},
      );
      expect(res.succeeded, isTrue,
          reason: '2D Studio view "$view" failed: ${res.error}');
      final plots = res.outputs.whereType<QudsPlot2DOutput>().toList();
      expect(plots, isNotEmpty,
          reason: '2D Studio view "$view" must emit at least one 2D chart');
      if (view == 'لوحة متكاملة') {
        expect(plots.length, 3);
      } else if (view == 'تقرير علمي صامت') {
        expect(plots.first.style.interactive, isFalse);
        expect(plots.first.style.animate, isFalse);
        expect(plots.first.style.theme, 'paper');
      }
    }
    await session2d.dispose();

    // 2. 3D Pro Charts Lab: test all 5 3D models (wave, lorenz, bars, DNA+scatter, static saddle)
    final ws3d = buildCharts3DStudioProject();
    final session3d = QudsSession(
      policy: QudsExecutionPolicy.scientific(
        maxSteps: 1000000,
        timeout: const Duration(seconds: 5),
      ),
    );
    session3d.attachWorkspace(ws3d);
    for (final model in [
      'سطح موجي كمومي',
      'جاذب لورينز 3D',
      'أعمدة إيرادات 3D',
      'حلزون DNA + نقاط',
      'سرج صامت للطباعة',
    ]) {
      final res = await session3d.runProject(
        interactiveInputs: {'model': model},
      );
      expect(res.succeeded, isTrue,
          reason: '3D Lab model "$model" failed: ${res.error}');
      final s3 = res.lastSurface3D;
      expect(s3, isNotNull,
          reason: '3D Lab model "$model" must emit a 3D chart output');
      if (model == 'جاذب لورينز 3D') {
        expect(s3!.curves, hasLength(1));
      } else if (model == 'أعمدة إيرادات 3D') {
        expect(s3!.bars.length, 20);
      } else if (model == 'حلزون DNA + نقاط') {
        expect(s3!.curves.length, 2);
        expect(s3.scatters, hasLength(1));
      } else if (model == 'سرج صامت للطباعة') {
        expect(s3!.interactive, isFalse);
        expect(s3.animate, isFalse);
      }
    }
    await session3d.dispose();
  });

  testWidgets(
      'QudsPlotCanvas & QudsSurface3DCanvas render static vs interactive and one-shot vs animated charts cleanly',
      (tester) async {
    // 1. Static 2D paper chart -> displays "2D · ثابت" and no replay button
    const staticPlot = QudsPlot2DOutput(
      title: 'Static Paper',
      style: QudsChartStyle(
        theme: 'paper',
        interactive: false,
        animate: false,
      ),
      series: [
        QudsPlotSeries(
          xs: [0, 1, 2, 3],
          ys: [10, 24, 18, 35],
          name: 'Signal',
          kind: 'area',
          color: '#1D4ED8',
          smooth: true,
        ),
      ],
    );

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 420,
          height: 300,
          child: QudsPlotCanvas(plot: staticPlot, isDark: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2D · ثابت'), findsOneWidget);
    expect(find.byKey(const Key('btn_chart2d_replay')), findsNothing);

    // 2. Interactive Animated 2D combo chart -> displays "2D · تفاعلي" + replay button
    const animatedPlot = QudsPlot2DOutput(
      title: 'Interactive Combo',
      style: QudsChartStyle(
        theme: 'midnight',
        interactive: true,
        animate: true,
        animateMs: 300,
      ),
      annotations: [
        QudsPlotAnnotation(kind: 'hline', y: 20, text: 'Target'),
      ],
      series: [
        QudsPlotSeries(
          xs: [0, 1, 2],
          ys: [12, 26, 34],
          labels: ['Q1', 'Q2', 'Q3'],
          name: 'Rev',
          kind: 'bar',
          color: '#38BDF8',
          showValues: true,
        ),
      ],
    );
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 420,
          height: 300,
          child: QudsPlotCanvas(plot: animatedPlot, isDark: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2D · تفاعلي'), findsOneWidget);
    expect(find.byKey(const Key('btn_chart2d_replay')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_chart2d_replay')));
    await tester.pumpAndSettle();

    // 3. Static 3D chart -> displays "3D · ثابت"
    const static3d = QudsSurface3DOutput(
      xs: [0, 1],
      ys: [0, 1],
      zs: [
        [0, 1],
        [1, 2],
      ],
      title: 'Static 3D',
      interactive: false,
      animate: false,
    );
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 420,
          height: 320,
          child: QudsSurface3DCanvas(surface: static3d, isDark: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('3D · ثابت'), findsOneWidget);

    // 4. Interactive Animated 3D chart with curve, scatter, bars & auto-rotate toggle
    const interactive3d = QudsSurface3DOutput(
      xs: [],
      ys: [],
      zs: [],
      title: 'Interactive 3D',
      interactive: true,
      animate: true,
      animateMs: 300,
      curves: [
        QudsCurve3D(
          xs: [0, 1, 2],
          ys: [0, 1, 0],
          zs: [0, 1, 2],
          color: '#38BDF8',
          gradientColor: '#F43F5E',
        ),
      ],
      scatters: [
        QudsScatter3D(
            xs: [0.5, 1.5], ys: [0.5, 0.5], zs: [0.6, 1.4], dropLines: true),
      ],
      bars: [
        QudsBar3D(x: 0, y: 0, value: 1.5),
        QudsBar3D(x: 1, y: 0, value: 2.2),
      ],
    );
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 420,
          height: 320,
          child: QudsSurface3DCanvas(surface: interactive3d, isDark: true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('3D · اسحب للتدوير'), findsOneWidget);
    expect(find.byKey(const Key('btn_chart3d_replay')), findsOneWidget);
    expect(find.byKey(const Key('btn_chart3d_autorotate')), findsOneWidget);

    // Toggle auto-rotate ON, step a frame, then turn OFF cleanly
    await tester.tap(find.byKey(const Key('btn_chart3d_autorotate')));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.byKey(const Key('btn_chart3d_autorotate')));
    await tester.pumpAndSettle();
  });

  test(
      'All 4 Platform Pillar Studio projects (SuperApp/CodePush, Plugin Host, AI CodeAct, BI Report Studio) execute across all interactive flows',
      () async {
    // Pillar 2: Super-App CodePush Hub -> Hub -> CodePush -> Push v2 -> Offers
    final s2 = QudsSession(policy: QudsExecutionPolicy.scientific());
    s2.attachWorkspace(buildSuperAppCodePushHubProject());
    final rHub = await s2.runProject();
    expect(rHub.succeeded, isTrue, reason: '${rHub.error}');
    expect(rHub.lastAppScreen?.route, 'hub');
    final rPush = await s2.updateInteractiveInputs({
      '__quds_ui_event': {
        'id': 'btn_push_v2',
        'action': 'tap',
        'seq': 1,
        'navTo': 'offers',
      },
    });
    expect(rPush.succeeded, isTrue, reason: '${rPush.error}');
    expect(rPush.lastAppScreen?.route, 'offers');
    expect(rPush.lastAppScreen?.blocks.first['badge'], 'v2.0 CodePush ⚡');
    await s2.dispose();

    // Pillar 3: Plugin Commerce Engine -> normal + simulated circuit-breaker fault
    final s3 = QudsSession(policy: QudsExecutionPolicy.scientific());
    s3.attachWorkspace(buildPluginCommerceEngineProject());
    final rPlugOk = await s3.runProject(
      interactiveInputs: {'amount': 1000.0, 'region': 'EU', 'vip': true},
    );
    expect(rPlugOk.succeeded, isTrue, reason: '${rPlugOk.error}');
    expect(rPlugOk.lastPlot, isNotNull);
    expect(
        rPlugOk.lastForm?.entries['حكم إضافة الحماية'], contains('APPROVED'));
    final rPlugFault = await s3.runProject(
      interactiveInputs: {'fault': true},
    );
    expect(rPlugFault.succeeded, isTrue);
    expect(
      rPlugFault.lastForm?.entries['حكم إضافة الحماية'],
      contains('CIRCUIT_OPEN'),
    );
    await s3.dispose();

    // Pillar 4: AI CodeAct Workbench -> all 3 scenarios
    final s4 = QudsSession(policy: QudsExecutionPolicy.scientific());
    s4.attachWorkspace(buildAiCodeActWorkbenchProject());
    for (final scen in [
      'مهارة النمو المركّب',
      'كشف الشذوذ الحيّ',
      'اختبار صد Prompt-Injection',
    ]) {
      final rScen = await s4.runProject(interactiveInputs: {'scenario': scen});
      expect(rScen.succeeded, isTrue,
          reason: 'AI scenario "$scen" failed: ${rScen.error}');
    }
    await s4.dispose();

    // Pillar 5: BI Report Studio -> 2D chart + 3D surface + Table + KPIs across branches
    final s5 = QudsSession(policy: QudsExecutionPolicy.scientific());
    s5.attachWorkspace(buildBiReportStudioProject());
    for (final branch in ['القدس', 'الرياض']) {
      final rBi = await s5.runProject(interactiveInputs: {'branch': branch});
      expect(rBi.succeeded, isTrue,
          reason: 'BI branch "$branch" failed: ${rBi.error}');
      expect(rBi.lastPlot, isNotNull);
      expect(rBi.lastSurface3D, isNotNull);
      expect(rBi.outputs.whereType<QudsTableOutput>(), isNotEmpty);
      expect(rBi.lastForm, isNotNull);
    }
    await s5.dispose();
  });

  test(
      'All 4 Medical Simulation Studio projects (ICU Monitor, Surgical Robot Arm, Clinical Pharma Lab, ER Triage App) execute cleanly across clinical scenarios',
      () async {
    // 1. ICU Bedside Monitor: 3 live waveforms + Chest X-Ray BMP + clinical form + audio
    final sIcu = QudsSession(policy: QudsExecutionPolicy.scientific());
    sIcu.attachWorkspace(buildIcuBedsideMonitorProject());
    for (final cName in ['مستقر', 'نقص أكسجة', 'صدمة إنتانية']) {
      final res = await sIcu.runProject(interactiveInputs: {'case': cName});
      expect(res.succeeded, isTrue,
          reason: 'ICU "$cName" failed: ${res.error}');
      expect(res.lastGeometryScene, isNotNull);
      expect(res.lastGeometryScene!.readings.length, greaterThanOrEqualTo(4));
      expect(res.outputs.whereType<QudsImageOutput>(), hasLength(1));
      expect(res.lastForm, isNotNull);
    }
    await sIcu.dispose();

    // 2. Touch Robotic Surgery Arm: finger touch moves IK arm toward target & detects artery proximity
    final sArm = QudsSession(policy: QudsExecutionPolicy.scientific());
    sArm.attachWorkspace(buildSurgicalRobotArmProject());
    final rArm = await sArm.runProject(
      interactiveInputs: {
        '__quds_pointer': {'x': 0.2, 'y': 1.1, 'down': true},
      },
    );
    expect(rArm.succeeded, isTrue, reason: '${rArm.error}');
    expect(rArm.lastGeometryScene, isNotNull);
    expect(rArm.lastGeometryScene!.interactiveTouch, isTrue);
    await sArm.dispose();

    // 3. Clinical Pharmacology PK Lab: 2D PK curve + 3D Renal safety surface + verdict card
    final sPk = QudsSession(policy: QudsExecutionPolicy.scientific());
    sPk.attachWorkspace(buildPharmaDosingLabProject());
    for (final drug in ['Vancomycin (وريدي حرج)', 'Amoxicillin (مضاد حيوي)']) {
      final rPk = await sPk.runProject(
        interactiveInputs: {'drug': drug, 'gfr': 45.0},
      );
      expect(rPk.succeeded, isTrue, reason: 'PK "$drug" failed: ${rPk.error}');
      expect(rPk.lastPlot, isNotNull);
      expect(rPk.lastSurface3D, isNotNull);
      expect(rPk.lastForm, isNotNull);
    }
    await sPk.dispose();

    // 4. 5-Screen ER Triage & NEWS2 App: dashboard -> patients -> case_detail -> triage + Code Blue
    final sEr = QudsSession(policy: QudsExecutionPolicy.scientific());
    sEr.attachWorkspace(buildEmergencyTriageAppProject());
    final rDash = await sEr.runProject();
    expect(rDash.succeeded, isTrue, reason: '${rDash.error}');
    expect(rDash.lastAppScreen?.route, 'dashboard');
    final rTriage = await sEr.updateInteractiveInputs({
      '__quds_ui_event': {
        'id': 'btn_o2_dn',
        'action': 'tap',
        'seq': 1,
        'navTo': 'triage',
      },
    });
    expect(rTriage.succeeded, isTrue, reason: '${rTriage.error}');
    expect(rTriage.lastAppScreen?.route, 'triage');
    expect(rTriage.outputs.whereType<QudsAudioOutput>(), isNotEmpty);
    await sEr.dispose();
  });

  testWidgets(
      'Multi-screen app buttons render human labels (never empty or raw btn_* IDs) on ER Triage & Super-App routes',
      (tester) async {
    void assertAllButtonsHaveReadableLabels(
        QudsAppOutput screen, String contextLabel) {
      for (final block in screen.blocks) {
        if (block['type'] == 'button') {
          final id = '${block['id'] ?? ''}';
          final lbl = '${block['label'] ?? ''}'.trim();
          expect(lbl, isNotEmpty,
              reason: '$contextLabel button "$id" has empty label');
          expect(lbl, isNot(equals(id)),
              reason: '$contextLabel button "$id" fell back to raw id');
        } else if (block['type'] == 'rowButtons') {
          final items = (block['items'] as List? ?? const []).whereType<Map>();
          for (final it in items) {
            final id = '${it['id'] ?? ''}';
            final lbl = '${it['label'] ?? ''}'.trim();
            expect(lbl, isNotEmpty,
                reason: '$contextLabel rowButton "$id" has empty label');
            expect(lbl, isNot(equals(id)),
                reason: '$contextLabel rowButton "$id" fell back to raw id');
          }
        }
      }
    }

    // 1. Verify ER Triage dashboard + triage routes render exact Arabic labels
    final erWs = buildEmergencyTriageAppProject();
    final sEr = QudsSession(policy: QudsExecutionPolicy.scientific());
    sEr.attachWorkspace(erWs);
    final rDash = await sEr.runProject();
    expect(rDash.succeeded, isTrue);
    final dashScreen = rDash.lastAppScreen!;
    assertAllButtonsHaveReadableLabels(dashScreen, 'ER dashboard');

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: QudsMultiScreenAppView(
            screen: dashScreen,
            isDark: true,
            isArabic: true,
            workspace: erWs,
            onEvent: (
                {required id,
                required action,
                value,
                navTo,
                navParam,
                isBack = false,
                isTab = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('عرض قائمة المرضى والفرز'), findsOneWidget);
    expect(find.text('تفعيل / إيقاف إنذار CODE BLUE 🚨'), findsOneWidget);

    final rTriage = await sEr.updateInteractiveInputs({
      '__quds_ui_event': {
        'id': 'tab_triage',
        'action': 'tab',
        'seq': 1,
        'navTo': 'triage',
        'isTab': true,
      },
    });
    expect(rTriage.succeeded, isTrue);
    final triageScreen = rTriage.lastAppScreen!;
    assertAllButtonsHaveReadableLabels(triageScreen, 'ER triage');

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: QudsMultiScreenAppView(
            screen: triageScreen,
            isDark: true,
            isArabic: true,
            workspace: erWs,
            onEvent: (
                {required id,
                required action,
                value,
                navTo,
                navParam,
                isBack = false,
                isTab = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('النبض +10'), findsOneWidget);
    expect(find.text('النبض -10'), findsOneWidget);
    expect(find.text('SpO2 +3%'), findsOneWidget);
    expect(find.text('SpO2 -3%'), findsOneWidget);
    expect(find.text('btn_hr_up'), findsNothing);
    expect(find.text('btn_hr_dn'), findsNothing);
    expect(find.text('btn_o2_up'), findsNothing);
    expect(find.text('btn_o2_dn'), findsNothing);
    await sEr.dispose();

    // 2. Verify Super-App CodePush routes have readable button labels
    final sHub = QudsSession(policy: QudsExecutionPolicy.scientific());
    sHub.attachWorkspace(buildSuperAppCodePushHubProject());
    final rHub = await sHub.runProject();
    expect(rHub.succeeded, isTrue);
    for (final route in ['offers', 'codepush']) {
      final r = await sHub.updateInteractiveInputs({
        '__quds_ui_event': {
          'id': 'tab_$route',
          'action': 'tab',
          'seq': route == 'offers' ? 1 : 2,
          'navTo': route,
          'isTab': true,
        },
      });
      expect(r.succeeded, isTrue);
      assertAllButtonsHaveReadableLabels(r.lastAppScreen!, 'SuperApp $route');
    }
    await sHub.dispose();

    // 3. Verify viz.app backward-compatible aliases (`text:`, `primary:`, `imagePath:`)
    final sAlias = QudsSession(policy: QudsExecutionPolicy.scientific());
    final rAlias = await sAlias.run(r'''
use quds:viz as viz
app = viz.app(title: "Alias Test", route: "home")
app.button(id: "btn_a", text: "زر نصي", primary: false, color: "#10B981")
rowItem = map:
    "id": "btn_r1"
    "text": "زر صف"
    "primary": true
app.rowButtons([rowItem])
app.render()
''');
    expect(rAlias.succeeded, isTrue, reason: '${rAlias.error}');
    assertAllButtonsHaveReadableLabels(rAlias.lastAppScreen!, 'Alias test');
    expect(rAlias.lastAppScreen!.blocks[0]['style'], 'tonal');
    expect(rAlias.lastAppScreen!.blocks[0]['color'], '#10B981');
    await sAlias.dispose();
  });

  testWidgets(
      'Examples Tree Explorer serves curated distinct presets across 26 categories and clearly distinguishes opened vs unopened items with filters',
      (tester) async {
    expect(studioPresets.length, greaterThanOrEqualTo(320));
    expect(studioProjectTemplates.length, greaterThanOrEqualTo(47));
    expect(StudioCategory.values.length, 26);
    expect(StudioDomain.values.length, 6);

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const QudsStudioApp(
      key: ValueKey('opened_tracking_tree_test'),
      autoRunInitial: false,
    ));
    await tester.pumpAndSettle();

    // Open Tree Explorer
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quds_examples_tree_dialog')), findsOneWidget);
    expect(
        find.byKey(const Key('gallery_opened_progress_bar')), findsOneWidget);
    expect(find.byKey(const Key('chip_filter_all')), findsOneWidget);
    expect(find.byKey(const Key('chip_filter_unopened')), findsOneWidget);
    expect(find.byKey(const Key('chip_filter_opened')), findsOneWidget);

    // Search for a brand-new Machine Learning preset -> must show as Unopened ("جديد")
    await tester.enterText(
        find.byKey(const Key('gallery_search_input')), 'ml_act_sigmoid');
    await tester.pumpAndSettle();

    expect(
        find.byKey(const Key('gallery_item_ml_act_sigmoid')), findsOneWidget);
    expect(find.byKey(const Key('preset_status_unopened_ml_act_sigmoid')),
        findsOneWidget);

    // Open it!
    await tester.tap(find.byKey(const Key('gallery_item_ml_act_sigmoid')));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Reopen Tree Explorer, filter by Opened ("تم فتحه"), and verify both initial preset & ml_act_sigmoid are tracked
    await tester.tap(find.byKey(const Key('btn_preset_gallery')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('chip_filter_opened')));
    await tester.pumpAndSettle();

    // Initial preset (interactive_geometry) is no longer active, so it must show the emerald Opened pill ("✓ فُتح")
    await tester.enterText(
        find.byKey(const Key('gallery_search_input')), 'interactive_geometry');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gallery_item_interactive_geometry')),
        findsOneWidget);
    expect(find.byKey(const Key('preset_status_opened_interactive_geometry')),
        findsOneWidget);

    // Switching to Unopened filter must hide interactive_geometry!
    await tester.tap(find.byKey(const Key('chip_filter_unopened')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gallery_item_interactive_geometry')),
        findsNothing);
  });
}
