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
  final scaff = find.byType(Scaffold);
  if (scaff.evaluate().isNotEmpty) {
    ScaffoldMessenger.maybeOf(tester.element(scaff.first))?.clearSnackBars();
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 220));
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

void main() {
  group('Quds IDE v3.3 Pro Editor Features (#5, #6, #7, #10) — 1280x800 E2E',
      () {
    testWidgets(
      'Verifies gutter test status & coverage, clickable terminal links, rainbow brackets + read/write highlights, and performance heat overlay with 4 desktop screenshots',
      (tester) async {
        await tester.runAsync(_loadFonts);

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ide.QudsIdeApp(),
          ),
        );

        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          if (find
              .byKey(const Key('btn_editor_quick_settings'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        expect(
          find.byKey(const Key('btn_editor_quick_settings')),
          findsOneWidget,
        );

        Future<void> pickQuickSetting(Key itemKey) async {
          await tester.tap(find.byKey(const Key('btn_editor_quick_settings')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          await tester.tap(find.byKey(itemKey));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pump(const Duration(milliseconds: 220));
        }

        QudsCodeEditorView activeEditor() => tester
            .widget<QudsCodeEditorView>(find.byType(QudsCodeEditorView).first);

        // ═══════════════════════════════════════════════════════════════════
        // FEATURE #5: Gutter Test Status, Inline Failure Diff & Live Coverage
        // ═══════════════════════════════════════════════════════════════════
        const testCoverageCode =
            '''# Feature #5: Gutter Test Status, Inline Failure & Live Code Coverage
classifyScore(score: int) -> String:
  if score >= 90:
    return "excellent"
  if score > 0:
    return "positive"
  return "non-positive"

test "valid positive score":
  res = classifyScore(42)
  expect(res, "positive")

test "zero boundary check":
  actual = classifyScore(0)
  expect(actual, "expected-positive")
''';
        activeEditor().controller.text = testCoverageCode;
        await tester.pump(const Duration(milliseconds: 260));

        await pickQuickSetting(const Key('btn_run_tests_coverage'));
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          if (find
              .byKey(const Key('pill_coverage_status'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }

        // Verify gutter test icons (line 9 passed, line 13 failed), coverage bars, and coverage badge
        expect(find.byKey(const Key('pill_coverage_status')), findsOneWidget);
        expect(find.byKey(const Key('gutter_test_btn_9')), findsOneWidget);
        expect(find.byKey(const Key('gutter_test_btn_13')), findsOneWidget);
        expect(activeEditor().testStatuses[9]?.passed, isTrue);
        expect(activeEditor().testStatuses[13]?.passed, isFalse);
        expect(activeEditor().testStatuses[13]?.failureLine, 15);
        expect(activeEditor().coveredLines, isNotEmpty);
        expect(activeEditor().uncoveredLines, contains(4));
        expect(find.byKey(const Key('gutter_cov_miss_4')), findsOneWidget);

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v33_01_gutter_tests_coverage_failure.png',
        );

        // ═══════════════════════════════════════════════════════════════════
        // FEATURE #6: Clickable Stack Traces & Terminal Search / Filter
        // ═══════════════════════════════════════════════════════════════════
        expect(find.byKey(const Key('output_search_input')), findsOneWidget);
        expect(find.byKey(const Key('output_filter_links')), findsOneWidget);

        // Filter to clickable file links only + search for the failing line (:15)
        await tester.tap(find.byKey(const Key('output_filter_links')));
        await tester.pump(const Duration(milliseconds: 180));
        await tester.enterText(
          find.byKey(const Key('output_search_input')),
          ':15',
        );
        await tester.pump(const Duration(milliseconds: 220));

        // Move cursor to line 1 first so jumping to line 15 is unambiguously verified
        activeEditor().controller.selection =
            const TextSelection.collapsed(offset: 0);
        await tester.pump(const Duration(milliseconds: 120));

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v33_02_clickable_terminal_links_search.png',
        );

        // Click the filtered clickable link (contains ":15:1")
        final linkFinder = find.textContaining(':15:1').first;
        expect(linkFinder, findsOneWidget);
        await tester.tap(linkFinder);
        await tester.pump(const Duration(milliseconds: 250));

        final caretAfterJump = activeEditor().controller.selection.extentOffset;
        final jumpedLine = '\n'
                .allMatches(
                  activeEditor().controller.text.substring(0, caretAfterJump),
                )
                .length +
            1;
        expect(jumpedLine, 15);

        // Clear search filter for clean subsequent screens
        await tester.tap(find.byKey(const Key('output_filter_all')));
        await tester.enterText(
            find.byKey(const Key('output_search_input')), '');
        await tester.pump(const Duration(milliseconds: 120));

        // ═══════════════════════════════════════════════════════════════════
        // FEATURE #7: Rainbow Bracket Colorization + Read vs Write Highlights
        // ═══════════════════════════════════════════════════════════════════
        const rwAndBracketsCode =
            '''# Feature #7: Rainbow Brackets + AST Read (Blue) vs Write (Amber) Highlights
computeTotal(items: List<int>, bonus: int) -> int:
  var total = 0
  matrix = [[1, (2 + 3)], [4, (5 + (6 * 2))]]
  for n in items:
    total = total + n + bonus
  scaled = ((total * 2) + (matrix[0][1] + bonus))
  report = "Total={total}, Scaled={scaled}"
  print(report)
  return total + scaled
''';
        activeEditor().controller.text = rwAndBracketsCode;
        await tester.pump(const Duration(milliseconds: 260));

        // Place caret inside `total` on `var total = 0`
        final totalIdx = rwAndBracketsCode.indexOf('total');
        expect(totalIdx, greaterThan(0));
        final rwCtrl = activeEditor().controller;
        rwCtrl.selection = TextSelection.collapsed(offset: totalIdx + 2);
        await tester.pump(const Duration(milliseconds: 260));

        // Verify Read occurrences (sky-blue) and Write occurrences (warm amber) are both populated & distinct,
        // and stale coverage/test overlays from the previous source were cleanly cleared.
        expect(activeEditor().testStatuses, isEmpty);
        expect(activeEditor().coveredLines, isEmpty);
        expect(rwCtrl.writeOccurrences.length, greaterThanOrEqualTo(2));
        expect(rwCtrl.wordOccurrences.length, greaterThanOrEqualTo(3));

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v33_03_rainbow_brackets_read_write.png',
        );

        // ═══════════════════════════════════════════════════════════════════
        // FEATURE #10: In-Editor Performance Heat Overlay (Profile File)
        // ═══════════════════════════════════════════════════════════════════
        const hotBenchCode =
            '''# Feature #10: In-Editor Performance Heat Overlay (QudsProfiler)
warmStep(x: int) -> int:
  return (x * 3) + 7

heavyWorkload(rounds: int) -> int:
  var acc = 0
  for i in 1..rounds:
    step = warmStep(i)
    acc = acc + (step % 17)
  return acc

main() -> void:
  fast = warmStep(10)
  totalScore = heavyWorkload(260)
  print("fast={fast}, total={totalScore}")
''';
        activeEditor().controller.text = hotBenchCode;
        await tester.pump(const Duration(milliseconds: 260));

        await pickQuickSetting(const Key('btn_profile_heat'));
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          if (find.byKey(const Key('pill_heat_status')).evaluate().isNotEmpty) {
            break;
          }
        }

        expect(find.byKey(const Key('pill_heat_status')), findsOneWidget);
        final heatEntries = activeEditor().inlineHeatEntries;
        expect(heatEntries, isNotEmpty);
        expect(heatEntries.any((e) => e.heatLevel == 2), isTrue);

        await _capturePng(
          tester,
          boundaryKey,
          'quds_ide_v33_04_performance_heat_overlay.png',
        );
      },
    );
  });
}
