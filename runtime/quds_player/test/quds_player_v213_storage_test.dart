// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/interpreter.dart';

import '../.dart_tool/quds/out/lib/player_settings_store.dart';
import '../.dart_tool/quds/out/lib/player_storage_page.dart';
import '../.dart_tool/quds/out/lib/qapp_library_store.dart';

InstalledQappRecord _makeTempPackage({
  required Directory rootDir,
  required String id,
  required String nameEn,
  required String nameAr,
  required int dataBytes,
  int extraAssetBytes = 0,
}) {
  final manifest = QudsAppManifest(
    id: id,
    name: nameEn,
    nameAr: nameAr,
    version: '1.0.0',
    entryPoint: 'main.quds',
  );
  final assets = <String, Uint8List>{};
  if (extraAssetBytes > 0) {
    assets['blob.bin'] = Uint8List(extraAssetBytes);
  }
  final pkg = QappPackage.build(
    manifest: manifest,
    files: const {
      'main.quds': 'render() -> map:\n  return {"type": "text", "text": "ok"}\n',
    },
    assets: assets,
  );
  final raw = QappCodec.encode(pkg);
  final info = QappCodec.inspect(raw);
  final compat = QappCodec.checkCompatibility(
    info.manifest,
    hostRuntimeInfo(),
    hasSourceFallback: info.hasSourceFallback,
  );
  final qappFile = File('${rootDir.path}/$id.qapp')..writeAsBytesSync(raw);
  final workDir = Directory('${rootDir.path}/data/$id')
    ..createSync(recursive: true);
  if (dataBytes > 0) {
    File('${workDir.path}/storage.json')
        .writeAsBytesSync(Uint8List(dataBytes));
  }
  return InstalledQappRecord(
    filePath: qappFile.path,
    workDirPath: workDir.path,
    bytes: raw,
    info: info,
    compatibility: compat,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'v2.13.0 Package Storage Manager: sizes, sorting (data/total/name/date), warning dialogs, clear data & uninstall',
      (tester) async {
    final tempRoot = Directory.systemTemp.createTempSync('quds_storage_test_');
    addTearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    // Alpha: 40 KB data, small .qapp, oldest install date
    final alpha = _makeTempPackage(
      rootDir: tempRoot,
      id: 'pkg_alpha',
      nameEn: 'Alpha Notes',
      nameAr: 'ألفا ملاحظات',
      dataBytes: 40 * 1024,
      extraAssetBytes: 512,
    );
    // Beta: 5 KB data, huge 80 KB .qapp (largest total!), middle install date
    final beta = _makeTempPackage(
      rootDir: tempRoot,
      id: 'pkg_beta',
      nameEn: 'Beta Media',
      nameAr: 'بيتا وسائط',
      dataBytes: 5 * 1024,
      extraAssetBytes: 80 * 1024,
    );
    // Zeta: 0 B data, small .qapp, newest install date
    final zeta = _makeTempPackage(
      rootDir: tempRoot,
      id: 'pkg_zeta',
      nameEn: 'Zeta Calc',
      nameAr: 'زيتا حاسبة',
      dataBytes: 0,
      extraAssetBytes: 256,
    );

    final settings = QudsPlayerSettings()
      ..isArabic = false
      ..isDark = true;
    settings.installedAt['pkg_alpha'] =
        DateTime(2026, 1, 10).millisecondsSinceEpoch;
    settings.installedAt['pkg_beta'] =
        DateTime(2026, 6, 15).millisecondsSinceEpoch;
    settings.installedAt['pkg_zeta'] =
        DateTime(2026, 12, 20).millisecondsSinceEpoch;

    var libraryReloads = 0;

    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: QudsPackageStoragePage(
          initialApps: [zeta, beta, alpha],
          settings: settings,
          isArabic: false,
          isDark: true,
          onSettingsChanged: () {},
          onLibraryChanged: () => libraryReloads += 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('player_storage_page')), findsOneWidget);
    expect(find.text('40.0 KB'), findsWidgets);
    expect(find.text('5.0 KB'), findsWidgets);
    expect(find.text('0 B'), findsWidgets);

    double cardTop(String id) =>
        tester.getTopLeft(find.byKey(Key('storage_pkg_card_$id'))).dy;

    // 1. Default sort: Data Size descending -> Alpha (40 KB), Beta (5 KB), Zeta (0 B)
    expect(cardTop('pkg_alpha'), lessThan(cardTop('pkg_beta')));
    expect(cardTop('pkg_beta'), lessThan(cardTop('pkg_zeta')));

    // 2. Sort by Total Size descending -> Beta (~85 KB), Alpha (~41 KB), Zeta (<2 KB)
    await tester.tap(find.byKey(const Key('storage_sort_total')));
    await tester.pumpAndSettle();
    expect(cardTop('pkg_beta'), lessThan(cardTop('pkg_alpha')));
    expect(cardTop('pkg_alpha'), lessThan(cardTop('pkg_zeta')));

    // 3. Sort by Name ascending -> Alpha, Beta, Zeta
    await tester.tap(find.byKey(const Key('storage_sort_name')));
    await tester.pumpAndSettle();
    expect(cardTop('pkg_alpha'), lessThan(cardTop('pkg_beta')));
    expect(cardTop('pkg_beta'), lessThan(cardTop('pkg_zeta')));

    // Toggle direction -> Name descending -> Zeta, Beta, Alpha
    await tester.tap(find.byKey(const Key('storage_sort_dir_btn')));
    await tester.pumpAndSettle();
    expect(cardTop('pkg_zeta'), lessThan(cardTop('pkg_beta')));
    expect(cardTop('pkg_beta'), lessThan(cardTop('pkg_alpha')));

    // 4. Sort by Install Date descending (newest first) -> Zeta (Dec), Beta (Jun), Alpha (Jan)
    await tester.ensureVisible(find.byKey(const Key('storage_sort_date')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storage_sort_date')));
    await tester.pumpAndSettle();
    expect(cardTop('pkg_zeta'), lessThan(cardTop('pkg_beta')));
    expect(cardTop('pkg_beta'), lessThan(cardTop('pkg_alpha')));

    // 5. Clear Data for Alpha -> warning dialog -> Cancel keeps files intact
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage_clear_data_pkg_alpha')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storage_clear_data_pkg_alpha')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('storage_clear_single_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('storage_clear_single_cancel')));
    await tester.pumpAndSettle();
    expect(File('${alpha.workDirPath}/storage.json').existsSync(), isTrue);

    // 6. Clear Data for Alpha -> Confirm deletes workDir files but keeps .qapp
    await tester.tap(find.byKey(const Key('storage_clear_data_pkg_alpha')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storage_clear_single_confirm')));
    await tester.pumpAndSettle();
    expect(File('${alpha.workDirPath}/storage.json').existsSync(), isFalse);
    expect(File(alpha.filePath).existsSync(), isTrue);
    expect(libraryReloads, greaterThanOrEqualTo(1));

    // 7. Clear All Packages Data -> warning dialog -> Confirm wipes Beta's 5 KB too
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage_clear_all_data_btn')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storage_clear_all_data_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('storage_clear_all_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('storage_clear_all_confirm')));
    await tester.pumpAndSettle();
    expect(File('${beta.workDirPath}/storage.json').existsSync(), isFalse);
    expect(File(beta.filePath).existsSync(), isTrue);

    // 8. Uninstall Beta -> warning dialog -> Confirm removes .qapp and card
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage_uninstall_pkg_beta')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('storage_uninstall_pkg_beta')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('storage_uninstall_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('storage_uninstall_confirm')));
    await tester.pumpAndSettle();
    expect(File(beta.filePath).existsSync(), isFalse);
    expect(find.byKey(const Key('storage_pkg_card_pkg_beta')), findsNothing);
    expect(find.byKey(const Key('storage_pkg_card_pkg_alpha')), findsOneWidget);
  });
}
