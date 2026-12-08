import 'dart:io';

import 'package:quds/interpreter.dart';
import 'package:quds/src/qapp_pub_bundler.dart';
import 'package:test/test.dart';

void main() {
  group('General-purpose pub package bundling & interpreter execution', () {
    test(
        'bundles a pure-Dart package into .qapp and executes it via use package:',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('quds_pub_pkg_test_');
      try {
        final pkgDir = Directory('${tempDir.path}/sample_dart_pkg')
          ..createSync(recursive: true);
        File('${pkgDir.path}/pubspec.yaml').writeAsStringSync('''
name: sample_dart_pkg
version: 0.1.0
environment:
  sdk: '>=3.0.0 <4.0.0'
''');
        Directory('${pkgDir.path}/lib/src').createSync(recursive: true);
        File('${pkgDir.path}/lib/sample_dart_pkg.dart').writeAsStringSync('''
export 'src/vector_ops.dart';
export 'src/iterable_ext.dart';
''');
        File('${pkgDir.path}/lib/src/iterable_ext.dart').writeAsStringSync('''
extension SampleIterableExt<T> on Iterable<T> {
  bool get isSingle => length == 1;
}
''');
        File('${pkgDir.path}/lib/src/vector_ops.dart').writeAsStringSync('''
import 'dart:collection';
import 'dart:math' as math;
import 'iterable_ext.dart';

class Vec2 {
  final double x;
  final double y;
  const Vec2(this.x, this.y);
  static Vec2 get unitX => const Vec2(1.0, 0.0);
  double magnitude() => math.sqrt(x * x + y * y);
}

class EvalStack {
  final Queue<double> _q = Queue<double>();
  void push(double v) => _q.addLast(v);
  bool get hasOnlyOne => _q.isSingle;
  double pop() => _q.removeLast();
}
''');

        final bundle = await bundleQappPubDependencies(
          {
            'sample_dart_pkg': {'path': pkgDir.path},
          },
          projectDirPath: tempDir.path,
        );
        expect(bundle.bundledPackages, contains('sample_dart_pkg'));
        expect(
          bundle.files.keys,
          contains('packages/sample_dart_pkg/lib/sample_dart_pkg.quds'),
        );

        final files = <String, String>{
          ...bundle.files,
          'main.quds': '''
use package:sample_dart_pkg/sample_dart_pkg.dart

v = Vec2(3.0, 4.0)
ux = Vec2.unitX
st = EvalStack()
st.push(v.magnitude() + ux.x)
single = st.hasOnlyOne
res = st.pop()
[single, res]
''',
        };

        final pkg = QappPackage.build(
          manifest: QudsAppManifest(
            id: 'com.quds.test.pubbundle',
            name: 'Pub Bundle Test',
            version: '1.0.0',
            entryPoint: 'main.quds',
          ),
          files: files,
        );
        final encoded = QappCodec.encode(pkg);
        final decoded = QappCodec.decode(encoded);
        final ws = decoded.package.toWorkspace();

        final session = QudsSession(
          policy: QudsExecutionPolicy.standard(maxSteps: 1000000),
        );
        session.attachWorkspace(ws);
        final runRes =
            await session.run(ws.readFile('main.quds')!, file: 'main.quds');
        await session.dispose();

        expect(runRes.succeeded, isTrue, reason: '${runRes.error}');
        expect(runRes.value, equals([true, 6.0]));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
