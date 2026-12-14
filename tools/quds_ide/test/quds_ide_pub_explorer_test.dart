// ignore_for_file: avoid_relative_lib_imports
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter_isolate.dart';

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
  final bd =
      await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  img!.dispose();
  if (Directory(_artifactDir).existsSync()) {
    File('$_artifactDir/$fileName').writeAsBytesSync(bd!.buffer.asUint8List());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    QudsPubRegistryClient.testHttpGetter = null;
  });

  testWidgets(
      'Quds IDE v2.1 Smart pub.dev Search, Package Description, Versions List & Quds Compatibility Inspector',
      (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(2160, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    QudsPubRegistryClient.testHttpGetter = (Uri uri) async {
      final p = uri.path;
      if (p.endsWith('/api/search')) {
        return jsonEncode({
          'packages': [
            {'package': 'quds_formula_parser'},
            {'package': 'flutter_secure_storage'},
            {'package': 'camera'},
          ],
        });
      }
      if (p.endsWith('/api/packages/quds_formula_parser')) {
        return jsonEncode({
          'name': 'quds_formula_parser',
          'latest': {
            'version': '0.2.0',
            'pubspec': {
              'name': 'quds_formula_parser',
              'description':
                  'Fast pure-Dart scientific math expression parser & evaluator supporting symbolic variables and functions.',
              'environment': {'sdk': '^3.3.0'},
            },
          },
          'versions': [
            {
              'version': '0.0.8',
              'published': '2022-04-12T00:00:00Z',
              'pubspec': {
                'environment': {'sdk': '>=2.12.0 <3.0.0'},
              },
            },
            {
              'version': '0.1.0',
              'published': '2025-09-20T00:00:00Z',
              'pubspec': {
                'environment': {'sdk': '>=3.0.0 <4.0.0'},
              },
            },
            {
              'version': '0.2.0',
              'published': '2026-01-18T00:00:00Z',
              'pubspec': {
                'environment': {'sdk': '^3.3.0'},
              },
            },
          ],
        });
      }
      if (p.endsWith('/api/packages/quds_formula_parser/score')) {
        return jsonEncode({
          'likeCount': 92,
          'grantedPoints': 160,
          'maxPoints': 160,
          'tags': ['publisher:quds.dev'],
        });
      }
      if (p.endsWith('/api/packages/flutter_secure_storage')) {
        return jsonEncode({
          'name': 'flutter_secure_storage',
          'latest': {
            'version': '9.2.4',
            'pubspec': {
              'name': 'flutter_secure_storage',
              'description':
                  'A Flutter plugin to store data in secure encrypted storage (Keychain / Keystore).',
              'environment': {'sdk': '^3.3.0'},
              'dependencies': {
                'flutter': {'sdk': 'flutter'},
              },
              'flutter': {'plugin': {}},
            },
          },
          'versions': [
            {
              'version': '9.2.4',
              'published': '2026-01-22T00:00:00Z',
              'pubspec': {
                'name': 'flutter_secure_storage',
                'environment': {'sdk': '^3.3.0'},
                'dependencies': {
                  'flutter': {'sdk': 'flutter'},
                },
                'flutter': {'plugin': {}},
              },
            },
          ],
        });
      }
      if (p.endsWith('/api/packages/flutter_secure_storage/score')) {
        return jsonEncode({
          'likeCount': 4820,
          'grantedPoints': 160,
          'maxPoints': 160,
          'tags': ['publisher:juliansteenbakker.nl'],
        });
      }
      if (p.endsWith('/api/packages/camera')) {
        return jsonEncode({
          'name': 'camera',
          'latest': {
            'version': '0.11.0',
            'pubspec': {
              'name': 'camera',
              'description':
                  'A Flutter plugin for controlling the camera and capturing pictures & video.',
              'environment': {'sdk': '^3.4.0'},
              'dependencies': {
                'flutter': {'sdk': 'flutter'},
              },
            },
          },
          'versions': [
            {
              'version': '0.11.0',
              'published': '2026-02-01T00:00:00Z',
              'pubspec': {
                'environment': {'sdk': '^3.4.0'},
                'dependencies': {
                  'flutter': {'sdk': 'flutter'},
                },
              },
            },
          ],
        });
      }
      if (p.endsWith('/api/packages/camera/score')) {
        return jsonEncode({
          'likeCount': 3120,
          'grantedPoints': 160,
          'maxPoints': 160,
          'tags': ['publisher:flutter.dev'],
        });
      }
      return null;
    };

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: QudsIdeApp(),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    }

    // 1. Switch sidebar to Pub (الحزم) tab via VS Code Activity Bar
    final pubTab = find.byKey(const Key('ide_act_packages'));
    expect(pubTab, findsOneWidget);
    await tester.tap(pubTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 2. Open Smart pub.dev Explorer Sheet
    final explorerBtn = find.byKey(const Key('ide_pub_explorer_btn'));
    expect(explorerBtn, findsOneWidget);
    await tester.tap(explorerBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('ide_pub_explorer_sheet')), findsOneWidget);

    // 3. Search -> displays Pure Dart 3 (Green), Host Shim (Sky Blue), and Flutter Compiled Only (Amber)!
    await tester.enterText(
      find.byKey(const Key('pub_explorer_search_input')),
      'storage',
    );
    await tester.tap(find.byKey(const Key('pub_explorer_search_btn')));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 60));
      if (find.byKey(const Key('pub_explorer_hit_quds_formula_parser')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('pub_explorer_hit_quds_formula_parser')), findsOneWidget);
    expect(find.byKey(const Key('pub_explorer_hit_flutter_secure_storage')), findsOneWidget);
    expect(find.byKey(const Key('pub_explorer_hit_camera')), findsOneWidget);
    await _capture(tester, boundaryKey, 'quds_ide_v22_pub_4tier_search.png');

    // 4. Inspect flutter_secure_storage -> displays Host Shim auto-capabilities banner (`keystore`)!
    await tester.tap(find.byKey(const Key('pub_explorer_hit_flutter_secure_storage')));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 60));
      if (find.byKey(const Key('pub_explorer_shim_caps_banner')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('pub_explorer_shim_caps_banner')), findsOneWidget);
    expect(find.byKey(const Key('pub_explorer_add_ver_9.2.4')), findsOneWidget);
    await _capture(tester, boundaryKey, 'quds_ide_v22_pub_shim_compat.png');

    // 5. Add flutter_secure_storage (^9.2.4) -> closes sheet & adds dependency!
    await tester.tap(find.byKey(const Key('pub_explorer_add_ver_9.2.4')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ide_pub_explorer_sheet')), findsNothing);
    expect(find.text('flutter_secure_storage'), findsWidgets);
    expect(find.textContaining('^9.2.4'), findsWidgets);
    expect(find.byKey(const Key('ide_dep_insert_use_flutter_secure_storage')), findsOneWidget);
  });
}
