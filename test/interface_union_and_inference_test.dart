import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'QUDS-045/094/113 cross-library interface union contracts, chained multi-constraint lambda inference, and supertype generic lifting execute identically on VM and JS',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-iface-union-inf-');
    addTearDown(() => root.deleteSync(recursive: true));

    const providerSrc = '''
interface UnionCodec:
  encode(value: int | String) -> String | int:
    throw "abstract"
  fetch(key: int | String) async -> int | String:
    throw "abstract"
  batch(items: List<int | String>) -> List<String | int>:
    throw "abstract"

class StandardCodec implements UnionCodec:
  prefix: String required
  encode(value: int | String) -> String | int:
    if value is int:
      return "{prefix}:{value * 2}"
    return value.length
  fetch(key: int | String) async -> int | String:
    if key is int:
      return "id={key}"
    return key.length + 10
  batch(items: List<int | String>) -> List<String | int>:
    out: List<String | int> = []
    for item in items:
      out.add(encode(item))
    return out

makeCodec(prefix: String) -> UnionCodec = StandardCodec(prefix: prefix)
''';

    const mainSrc = '''
use "codec.quds" as api

interface Box<T>:
  read() -> T:
    throw "abstract"

class IntBox implements Box<int>:
  val: int required
  read() -> int = val

pipe2<A, B, C>(seed: A, f: (A) -> B, g: (B) -> C) -> C = g(f(seed))

mapBox<A, B>(box: Box<A>, f: (A) -> B) -> B = f(box.read())

formatUnion(v: String | int) -> String:
  if v is int:
    return "I:{v}"
  else:
    return "S:{v}"

main() async:
  codec: api.UnionCodec = api.makeCodec("Q")
  e1 = codec.encode(21)
  e2 = codec.encode("hello")
  f1 = await codec.fetch(9)
  f2 = await codec.fetch("quds")
  batched = codec.batch([3, "ab"])

  chained = pipe2(10, x -> x * 3, y -> "res={y}")
  lifted = mapBox(IntBox(val: 19), n -> n + 23)

  print "{formatUnion(e1)}|{formatUnion(e2)}"
  print "{formatUnion(f1)}|{formatUnion(f2)}"
  print "{formatUnion(batched[0])}|{formatUnion(batched[1])}"
  print "{chained}|{lifted}"
''';

    final codecQuds = File('${root.path}/codec.quds')
      ..writeAsStringSync(providerSrc);
    final mainQuds = File('${root.path}/main.quds')..writeAsStringSync(mainSrc);

    final compiledProvider = compile(providerSrc, file: codecQuds.path);
    final compiledMain = compile(mainSrc, file: mainQuds.path);

    final codecDart = File('${root.path}/codec.dart')
      ..writeAsStringSync(compiledProvider.dart);
    final mainDart = File('${root.path}/main.dart')
      ..writeAsStringSync(compiledMain.dart);
    writeSdkBundles(root.path, compiledProvider);
    writeSdkBundles(root.path, compiledMain);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', mainDart.path, codecDart.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = 'S:Q:42|I:5\n'
        'S:id=9|I:14\n'
        'S:Q:6|I:2\n'
        'res=30|42\n';

    final vm = await Process.run(Platform.resolvedExecutable, [mainDart.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    final js = '${root.path}/main.js';
    final build = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', mainDart.path, '-o', js],
    );
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
    final node = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', js],
    );
    expect(node.exitCode, 0, reason: '${node.stdout}${node.stderr}');
    expect('${node.stdout}'.replaceAll('\r\n', '\n'), expected);
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('QUDS-045/094/113 negative diagnostics', () {
    void expectReject(String src, String code, {String? file}) {
      expect(
        () => compile(src, file: file ?? 'test.quds'),
        throwsA(isA<CompilerException>().having((e) => e.code, 'code', code)),
      );
    }

    test('E302 rejects unannotated lambda when parameter type is unconstrained',
        () {
      expectReject('''
main():
  f = x -> x
  print f
''', 'E302');
    });

    test('E500 rejects wrong union arm on imported interface union contract',
        () {
      final root = Directory.systemTemp.createTempSync('quds-iface-union-neg-');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/codec.quds').writeAsStringSync('''
interface Codec:
  encode(v: int | String) -> String:
    return "x"
class Impl implements Codec:
  encode(v: int | String) -> String = "ok"
make() -> Codec = Impl()
''');
      const mainSrc = '''
use "codec.quds" as api
main():
  c: api.Codec = api.make()
  print c.encode(true)
''';
      final mainFile = File('${root.path}/main.quds')
        ..writeAsStringSync(mainSrc);
      expectReject(mainSrc, 'E500', file: mainFile.path);
    });

    test('E910 rejects open type-variable union arm across library boundary',
        () {
      final root = Directory.systemTemp.createTempSync('quds-open-union-neg-');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/api.quds').writeAsStringSync('''
wrap<T>(x: T | String) -> String = "ok"
''');
      const mainSrc = '''
use "api.quds" as api
main():
  print api.wrap<int>(1)
''';
      final mainFile = File('${root.path}/main.quds')
        ..writeAsStringSync(mainSrc);
      expectReject(mainSrc, 'E910', file: mainFile.path);
    });
  });
}
