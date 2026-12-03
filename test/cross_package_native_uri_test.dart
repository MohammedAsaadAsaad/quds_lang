import 'dart:convert';
import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'cross-package Quds dependency resolves _qNative Dart imports to package: URIs using origin packageConfigFrom',
      () {
    final temp = Directory.systemTemp.createTempSync('quds_cross_pkg_uri_');
    addTearDown(() => temp.deleteSync(recursive: true));

    // Package C: Dart package in a separate directory (simulating .pub-cache/git/...).
    final pkgC = Directory('${temp.path}/pub_cache/pkg_c')
      ..createSync(recursive: true);
    File('${pkgC.path}/pubspec.yaml').writeAsStringSync('''
name: pkg_c
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
    Directory('${pkgC.path}/lib/src').createSync(recursive: true);
    File('${pkgC.path}/lib/src/spec.dart').writeAsStringSync('''
class ReleaseSpec {
  const ReleaseSpec({required this.version});
  final String version;
}
''');
    File('${pkgC.path}/lib/pkg_c.dart').writeAsStringSync('''
export 'src/spec.dart';
import 'src/spec.dart';

String describeSpecs(List<ReleaseSpec> specs) =>
    specs.map((s) => s.version).join(',');
''');

    // Package B: Quds package WITHOUT its own .dart_tool/package_config.json (exact CI layout!).
    final pkgB = Directory('${temp.path}/workspace/pkg_b')
      ..createSync(recursive: true);
    File('${pkgB.path}/pubspec.yaml').writeAsStringSync('''
name: pkg_b
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
    File('${pkgB.path}/quds.yaml').writeAsStringSync('''
language: "1.2"
name: pkg_b
''');
    Directory('${pkgB.path}/lib').createSync(recursive: true);
    final pkgBMain = File('${pkgB.path}/lib/main.quds')..writeAsStringSync('''
use package:pkg_c/pkg_c.dart

buildSpecs() -> List<ReleaseSpec>:
  return [ReleaseSpec(version: "1.0.0")]

summary() -> String:
  return describeSpecs(buildSpecs())
''');

    // Package A: Consumer app that owns .dart_tool/package_config.json.
    final appA = Directory('${temp.path}/workspace/app_a')
      ..createSync(recursive: true);
    File('${appA.path}/pubspec.yaml').writeAsStringSync('''
name: app_a
environment:
  sdk: '>=3.3.0 <4.0.0'
''');
    File('${appA.path}/quds.yaml').writeAsStringSync('''
language: "1.2"
name: app_a
''');
    Directory('${appA.path}/.dart_tool').createSync(recursive: true);
    File('${appA.path}/.dart_tool/package_config.json').writeAsStringSync(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'app_a',
            'rootUri': '../',
            'packageUri': 'lib/',
            'languageVersion': '3.3',
          },
          {
            'name': 'pkg_b',
            'rootUri': pkgB.uri.toString(),
            'packageUri': 'lib/',
            'languageVersion': '3.3',
          },
          {
            'name': 'pkg_c',
            'rootUri': pkgC.uri.toString(),
            'packageUri': 'lib/',
            'languageVersion': '3.3',
          },
        ],
      }),
    );
    Directory('${appA.path}/lib').createSync(recursive: true);
    final appAMain = File('${appA.path}/lib/main.quds')..writeAsStringSync('''
use package:pkg_b/main as b

main() -> void:
  print(b.summary())
''');

    // Compile pkg_b/lib/main.quds using app_a's packageConfigFrom (exact cross-package CLI path).
    final compiledB = compile(
      pkgBMain.readAsStringSync(),
      file: pkgBMain.path,
      packageConfigFrom: appAMain.path,
    );

    final nonDartUris = compiledB.semantics.backendTypeImports.values
        .where((u) => !u.startsWith('dart:'))
        .toList();
    expect(
      nonDartUris,
      isNotEmpty,
      reason: 'Expected _qNative import for ReleaseSpec',
    );
    for (final uri in nonDartUris) {
      expect(
        uri,
        startsWith('package:pkg_c/'),
        reason: 'Must emit package: URI rather than raw file:// path, got $uri',
      );
      expect(uri.contains('file://'), isFalse);
    }
    expect(compiledB.dart, contains("import 'package:pkg_c/src/spec.dart'"));
    expect(compiledB.dart, isNot(contains('pub_cache')));
  });
}
