// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

import '../.dart_tool/quds/out/lib/widget_config_page.dart';

void main() {
  testWidgets(
    'QudsWidgetConfigPage renders config UI, discovers widget-capable .qapp, and generates live PNG preview',
    (tester) async {
      final appsDir = Directory('${Directory.systemTemp.path}/quds_apps');
      if (!appsDir.existsSync()) appsDir.createSync(recursive: true);
      final pkgFile = File('${appsDir.path}/org_quds_test_widget_v224.qapp');

      const src = '''
use quds:ui as ui

homeWidgetConfigSchema() -> Map:
  opt1 = map:
    "value": "emerald"
    "label": "زمردي"
  opt2 = map:
    "value": "night"
    "label": "ليلي"
  f1 = map:
    "key": "theme"
    "label": "المظهر"
    "type": "select"
    "default": "emerald"
    "options": [opt1, opt2]
  f2 = map:
    "key": "showDate"
    "label": "إظهار التاريخ"
    "type": "bool"
    "default": true
  return map:
    "title": "ودجت تجريبي"
    "defaultRefreshMinutes": 15
    "fields": [f1, f2]

renderHomeWidget(st: Map, info: Map) -> Map:
  cfg = info["config"]
  th = if cfg is Map: "{cfg['theme'] ?? 'emerald'}" else: "emerald"
  sc = "{info['sizeClass'] ?? 'medium'}"
  bg = if th == "night": "#0F172A" else: "#064E3B"
  return map:
    "ui": ui.box(
      px: 12,
      py: 10,
      radius: 18,
      bg: bg,
      child: ui.column(
        gap: 4,
        children: [
          ui.text("ودجت قدس ({sc})", size: 15, bold: true, color: "#FFFFFF"),
          ui.text("ثيم: {th}", size: 12, color: "#A7F3D0")
        ]
      )
    )
    "refreshMinutes": 15
    "nextUpdateMs": DateTime.now().millisecondsSinceEpoch + 900000
    "rtl": true
    "isDark": true

render(st: Map) -> Map:
  return ui.text("hello")
''';

      final pkg = QappPackage.build(
        manifest: QudsAppManifest(
          id: 'org.quds.test_widget_v224',
          name: 'Widget Demo',
          nameAr: 'ودجت تجريبي',
          version: '1.0.0',
          entryPoint: 'main.quds',
          hostType: QudsRuntimeType.ui,
        ),
        files: const {'main.quds': src},
        includeBytecode: true,
        includeSourceFallback: true,
      );
      pkgFile.writeAsBytesSync(QappCodec.encode(pkg));

      try {
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: QudsWidgetConfigPage(
                widgetId: 99,
                widthDp: 320.0,
                heightDp: 170.0,
                preselectPackageId: 'org.quds.test_widget_v224',
                isArabic: true,
                isDark: true,
              ),
            ),
          );
          // Allow async package scan + schema + offscreen PNG preview
          for (var i = 0; i < 20; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 120));
            await tester.pump();
            if (find.text('المظهر').evaluate().isNotEmpty) break;
          }
        });
        await tester.pump();

        expect(find.text('إعداد ودجت الشاشة الرئيسية'), findsOneWidget);
        expect(find.text('ودجت تجريبي'), findsWidgets);
        expect(find.text('المظهر'), findsOneWidget);
        expect(find.text('إظهار التاريخ'), findsOneWidget);
        expect(find.text('حفظ وإضافة للشاشة الرئيسية'), findsOneWidget);

        // Verify direct offscreen PNG rasterization produces a real PNG
        final rendered = await tester.runAsync(() async {
          return renderQappHomeWidget(
            qappPath: pkgFile.path,
            workDirPath: '${appsDir.path}/data/org.quds.test_widget_v224',
            packageId: 'org.quds.test_widget_v224',
            widthDp: 320,
            heightDp: 170,
            config: const {'theme': 'night', 'showDate': true},
            widgetId: 99,
            isDark: true,
            rasterizePng: true,
          );
        });
        expect(rendered, isNotNull);
        expect(rendered!.ok, isTrue, reason: 'error=${rendered.error}');
        expect(rendered.pngBytes, isNotNull);
        expect(rendered.pngBytes!.length, greaterThan(200));
        expect(rendered.pngBytes!.sublist(0, 4), equals([0x89, 0x50, 0x4E, 0x47]));
      } finally {
        if (pkgFile.existsSync()) {
          pkgFile.deleteSync();
        }
      }
    },
  );
}
