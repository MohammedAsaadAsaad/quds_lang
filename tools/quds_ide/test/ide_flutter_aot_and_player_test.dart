// ignore_for_file: avoid_relative_lib_imports
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds/quds.dart' as qcompiler;

import '../.dart_tool/quds/out/lib/ide_native_aot_builder.dart' as aot;
import '../.dart_tool/quds/out/lib/ide_project_manager.dart' as pm;

void main() {
  test(
      'Point 6: flutter_aot_app template creates valid Flutter AOT Quds 1.4 project that compiles cleanly',
      () async {
    final dir = await pm.createDiskProject(
      'test_flutter_aot_${DateTime.now().millisecondsSinceEpoch}',
      'My AOT App',
      'flutter_aot_app',
    );
    try {
      final pubspec = File('${dir.path}/pubspec.yaml');
      final qudsYaml = File('${dir.path}/quds.yaml');
      final mainQuds = File('${dir.path}/lib/main.quds');
      expect(pubspec.existsSync(), isTrue);
      expect(qudsYaml.existsSync(), isTrue);
      expect(mainQuds.existsSync(), isTrue);
      expect(pubspec.readAsStringSync(), contains('sdk: flutter'));
      expect(qudsYaml.readAsStringSync(), contains('flutter: true'));

      // Verify the generated Quds 1.4 Flutter template compiles cleanly
      final compiled = qcompiler.compile(
        mainQuds.readAsStringSync(),
        file: mainQuds.path,
        targetPlatform: 'flutter',
        flutter: true,
      );
      expect(compiled.dart, contains('class QudsAotApp extends StatelessWidget'));
      expect(compiled.dart, contains('setState('));
    } finally {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });

  test(
      'Point 6: Build dropdown includes run_in_player and launchQappInPlayer handles missing bundle cleanly',
      () async {
    final entries = aot.buildIdeBuildDropdownEntries(
      false,
      Colors.white,
      Colors.grey,
      Colors.teal,
    );
    final values = entries
        .whereType<PopupMenuItem<String>>()
        .map((e) => e.value)
        .whereType<String>()
        .toList();
    expect(values, contains('run_in_player'));
    expect(values, contains('aot_flutter_desktop'));
    expect(values, contains('aot_flutter_apk'));
    expect(values, contains('pack_qapp'));

    final missingRes = await aot.launchQappInPlayer(
      '/tmp/definitely_missing_quds_test_12345.qapp',
      false,
    );
    expect(missingRes.exitCode, isNot(0));
    expect(missingRes.stderrText, contains('Bundle file not found'));
  });
}
