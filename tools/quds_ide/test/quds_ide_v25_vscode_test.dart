// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/editor_engine.dart';
import 'package:quds_studio/editor_widget.dart';

import '../.dart_tool/quds/out/lib/main.dart';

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
    final l = FontLoader('JetBrainsMono');
    l.addFont(Future.value(ByteData.sublistView(mono.readAsBytesSync())));
    await l.load();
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

Future<void> _capture(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 140));
  final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final img = await tester.runAsync(() => b.toImage(pixelRatio: 2.0));
  final bd = await tester
      .runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  if (Directory(_artifactDir).existsSync()) {
    File('$_artifactDir/$fileName').writeAsBytesSync(bd!.buffer.asUint8List());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VS Code Editor Pure Text Operations & Auto-Closing Pairs', () {
    test('Bracket matching finds nested (), [], {} pairs accurately', () {
      const code = 'fn(arr[1 + (2 * 3)])';
      expect(findMatchingBracketPair(code, 2), equals((2, 19)));
      expect(findMatchingBracketPair(code, 3), equals((2, 19)));
      expect(findMatchingBracketPair(code, 7), equals((6, 18)));
      expect(findMatchingBracketPair(code, 12), equals((11, 17)));
      expect(findMatchingBracketPair(code, 18), equals((11, 17)));
    });

    test('Word occurrences highlights repeated identifiers only', () {
      const code = 'total = 1\ntotal = total + 2\nuniqueVar = 9';
      final hits = findWordOccurrences(code, 2);
      expect(hits.length, equals(3));
      expect(findWordOccurrences(code, code.indexOf('uniqueVar')), isEmpty);
    });

    test('Find matches supports plain, case-sensitive, and regex search', () {
      const code = 'alpha Beta ALPHA beta123';
      expect(findTextMatches(code, 'alpha').length, equals(2));
      expect(
        findTextMatches(code, 'alpha', caseSensitive: true).length,
        equals(1),
      );
      expect(
        findTextMatches(code, r'beta\d+', useRegex: true).length,
        equals(1),
      );
    });

    test('Move line up/down, duplicate line, delete line, and select line', () {
      const code = 'line1\nline2\nline3';
      final movedUp = moveLinesOperation(code, 7, 7, up: true)!;
      expect(movedUp.text, equals('line2\nline1\nline3'));

      final movedDown = moveLinesOperation(code, 1, 1, up: false)!;
      expect(movedDown.text, equals('line2\nline1\nline3'));

      final dupDown = duplicateLinesOperation(code, 7, 7, up: false);
      expect(dupDown.text, equals('line1\nline2\nline2\nline3'));

      final del = deleteLinesOperation(code, 7, 7);
      expect(del.text, equals('line1\nline3'));

      final sel = selectLineOperation(code, 7, 7);
      expect(code.substring(sel.start, sel.end), equals('line2\n'));
    });

    test(
        'QudsSmartEditFormatter auto-closes pairs, overtypes, and pair-backspaces',
        () {
      final fmt = QudsSmartEditFormatter(QudsEditorEngine());

      // Auto-close '(' -> '()' with cursor inside
      final openRes = fmt.formatEditUpdate(
        const TextEditingValue(
          text: 'print',
          selection: TextSelection.collapsed(offset: 5),
        ),
        const TextEditingValue(
          text: 'print(',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      expect(openRes.text, equals('print()'));
      expect(openRes.selection.baseOffset, equals(6));

      // Overtype ')' skips over existing ')'
      final overtypeRes = fmt.formatEditUpdate(
        const TextEditingValue(
          text: 'print()',
          selection: TextSelection.collapsed(offset: 6),
        ),
        const TextEditingValue(
          text: 'print())',
          selection: TextSelection.collapsed(offset: 7),
        ),
      );
      expect(overtypeRes.text, equals('print()'));
      expect(overtypeRes.selection.baseOffset, equals(7));

      // Backspace between empty '()' deletes both
      final bsRes = fmt.formatEditUpdate(
        const TextEditingValue(
          text: 'print()',
          selection: TextSelection.collapsed(offset: 6),
        ),
        const TextEditingValue(
          text: 'print)',
          selection: TextSelection.collapsed(offset: 5),
        ),
      );
      expect(bsRes.text, equals('print'));
      expect(bsRes.selection.baseOffset, equals(5));
    });
  });

  testWidgets(
    'Quds IDE v2.5 VS Code Workbench: Activity Bar, Breadcrumbs, Minimap, Status Bar, Find & Replace, Global Search, and Command Palette',
    (tester) async {
      await tester.runAsync(_loadFonts);
      tester.view.physicalSize = const Size(2560, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: QudsIdeApp(),
        ),
      );
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)));
        if (find.byKey(const Key('ide_activity_bar')).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pump();

      // 1. Core VS Code chrome present on desktop
      expect(find.byKey(const Key('ide_activity_bar')), findsOneWidget);
      expect(find.byKey(const Key('ide_breadcrumbs_bar')), findsOneWidget);
      expect(find.byKey(const Key('ide_status_bar')), findsOneWidget);
      expect(find.byKey(const Key('editor_minimap')), findsOneWidget);
      expect(find.byKey(const Key('ide_cmd_palette_trigger')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v25_vscode_dark.png');

      // 2. Open VS Code inline Find & Replace bar, search, verify match counter!
      await tester.tap(find.byKey(const Key('btn_editor_quick_settings')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('ide_ed_find_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('editor_find_bar')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('editor_find_input')), 'web');
      await tester.pump();
      expect(find.byKey(const Key('editor_find_count')), findsOneWidget);

      // Switch Activity Bar to Global Workspace Search and search across project files
      await tester.tap(find.byKey(const Key('ide_act_search')));
      await tester.pump();
      expect(find.byKey(const Key('ide_global_search_input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('ide_global_search_input')),
        'quds',
      );
      await tester.pump();
      expect(find.byKey(const Key('ide_search_hit_0')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v25_find_and_search.png');

      // Close Find bar cleanly
      await tester.tap(find.byKey(const Key('editor_find_close_btn')));
      await tester.pump();
      expect(find.byKey(const Key('editor_find_bar')), findsNothing);

      // 3. Open VS Code Command Palette (`>`) and verify commands + shortcuts + fuzzy filtering
      await tester.tap(find.byKey(const Key('ide_act_palette')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('ide_command_palette')), findsOneWidget);
      expect(find.byKey(const Key('ide_cmd_format')), findsOneWidget);
      await _capture(tester, boundaryKey, 'quds_ide_v25_command_palette.png');

      await tester.enterText(
          find.byKey(const Key('ide_palette_input')), '>minimap');
      await tester.pump();
      expect(find.byKey(const Key('ide_cmd_minimap')), findsOneWidget);

      // Switch to Go to Line (`:5`) and verify cursor jumps to Ln 5 in Status Bar!
      await tester.enterText(find.byKey(const Key('ide_palette_input')), ':5');
      await tester.pump();
      expect(
          find.byKey(const Key('ide_palette_goto_line_row')), findsOneWidget);
      await tester.tap(find.byKey(const Key('ide_palette_goto_line_row')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.textContaining('Ln 5, Col 1'), findsOneWidget);

      // 4. Toggle Minimap off and back on via Status Bar
      await tester.tap(find.byKey(const Key('ide_status_minimap')));
      await tester.pump();
      expect(find.byKey(const Key('editor_minimap')), findsNothing);
      await tester.tap(find.byKey(const Key('ide_status_minimap')));
      await tester.pump();
      expect(find.byKey(const Key('editor_minimap')), findsOneWidget);
    },
  );
}
