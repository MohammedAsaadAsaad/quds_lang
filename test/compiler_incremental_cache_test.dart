import 'dart:io';

import 'package:quds/quds.dart';
import 'package:quds/src/dart_api.dart';
import 'package:test/test.dart';

void main() {
  group('Pillar 1 — Compiler Speed & Smart Transitive Dependency Cache', () {
    test(
      'persistent DartSurface disk cache loads and invalidates on transitive Dart edit',
      () {
        final dir = Directory.systemTemp.createTempSync('quds-dart-cache-');
        addTearDown(() => dir.deleteSync(recursive: true));

        File('${dir.path}/pubspec.yaml').writeAsStringSync(
          'name: cache_demo\nenvironment:\n  sdk: ">=3.0.0 <4.0.0"\n',
        );
        Directory('${dir.path}/lib/src').createSync(recursive: true);
        final helperA = File('${dir.path}/lib/src/helper_a.dart')
          ..writeAsStringSync('int alphaValue() => 10;\n');
        final helperB = File('${dir.path}/lib/src/helper_b.dart')
          ..writeAsStringSync('int betaValue() => 20;\n');
        final barrel = File('${dir.path}/lib/cache_demo.dart')
          ..writeAsStringSync(
            "export 'src/helper_a.dart';\nexport 'src/helper_b.dart';\n",
          );

        clearDartApiMemoryCache();
        final s1 = readDartFile(barrel, from: barrel.path);
        expect(s1, isNotNull);
        expect(s1!.names.containsKey('alphaValue'), isTrue);
        expect(s1.names.containsKey('betaValue'), isTrue);

        // Verify disk cache directory was created under .dart_tool/quds/dart_api_cache
        final cacheDir =
            Directory('${dir.path}/.dart_tool/quds/dart_api_cache');
        expect(cacheDir.existsSync(), isTrue);
        expect(cacheDir.listSync(), isNotEmpty);

        // Clearing memory cache should hydrate cleanly from disk cache
        clearDartApiMemoryCache();
        final s2 = readDartFile(barrel, from: barrel.path);
        expect(s2, isNotNull);
        expect(s2!.names.containsKey('alphaValue'), isTrue);
        expect(s2.names.containsKey('betaValue'), isTrue);

        // Editing a transitive exported file MUST invalidate the disk cache automatically
        helperA.writeAsStringSync(
          'int alphaValue() => 10;\nint gammaValue() => 30;\n',
        );
        // Ensure distinct mtime/size
        helperA.setLastModifiedSync(
          DateTime.now().add(const Duration(seconds: 2)),
        );
        clearDartApiMemoryCache();
        final s3 = readDartFile(barrel, from: barrel.path);
        expect(s3, isNotNull);
        expect(s3!.names.containsKey('gammaValue'), isTrue);
        expect(helperB.existsSync(), isTrue);
      },
    );

    test(
      'Compilation.dependencies tracks local transitive Dart package files',
      () {
        final wb = File('tools/quds_ide/lib/ide_workbench_page.quds').absolute;
        final result = compile(wb.readAsStringSync(), file: wb.path);
        expect(
          result.dependencies.any((p) => p.endsWith('sticky_scroll.dart')),
          isTrue,
          reason:
              'Transitive local Dart exports must be tracked for automatic incremental invalidation',
        );
      },
    );
  });
}
