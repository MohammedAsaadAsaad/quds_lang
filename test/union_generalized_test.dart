import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'nested unions, union callbacks, and class union methods work across libraries on VM and JS',
      () async {
    final root = Directory.systemTemp.createTempSync('quds-union-gen-');
    addTearDown(() => root.deleteSync(recursive: true));

    final providerSrc =
        File('test/fixtures/union_exchange/generalized.quds').absolute;
    final providerDstDir = Directory('${root.path}/fixtures/union_exchange')
      ..createSync(recursive: true);
    final providerCopy = File('${providerDstDir.path}/generalized.quds')
      ..writeAsStringSync(providerSrc.readAsStringSync());

    final consumerSrc = '''
use fixtures.union_exchange.generalized as api

fmt(v: int | String) -> String:
  if v is int:
    return "n{v}"
  return "t{v}"

main() async:
  # 1. Nested List<int | String> parameter and return (sync + async)
  xs: List<int | String> = [3, "abcd", 5]
  total = api.sumList(xs)
  literalTotal = api.sumList([10, "hi"])
  echoed = api.echoList(xs)
  asyncEchoed = await api.asyncList([7, "ok"])

  # 2. Nested Map<String, int | String> parameter and return
  m: Map<String, int | String> = map:
    "a": 4
    "b": "xyz"
  mOut = api.describeMap(m)
  mA = mOut["a"]!
  mB = mOut["b"]!

  # 3. Union callbacks (taking union & returning union)
  cbRes1 = api.applyCallback(6, (x: int | String) -> if x is int: x * 2 else: x.length)
  cbRes2 = api.applyCallback("hello", (x: int | String) -> if x is int: x * 2 else: x.length)
  made1 = api.buildViaCallback(9, (n: int) -> if n > 5: "big:{n}" else: n)
  made2 = api.buildViaCallback(2, (n: int) -> if n > 5: "big:{n}" else: n)

  # 4. Class instance & static union methods across library boundary
  box = api.UnionBox(prefix: "B")
  bFmt1 = box.format(8)
  bFmt2 = box.format("hi")
  packed = box.pack(11)
  sTag = api.UnionBox.tag("st")

  # 5. Generic union functions and generic class union methods
  gExplicit = api.choose<int>(9, 42)
  gInferred = api.choose("abc", true)
  gRet = api.echoWithTag<String>("k", "hello")
  gBox = api.GenericUnionBox<String>(tag: "G")
  gDesc = gBox.describe(15)
  gMethod = gBox.chooseWith<int>("ok", 99)

  print "list:{total}:{literalTotal}:{fmt(echoed[0])},{fmt(echoed[1])}:{fmt(asyncEchoed[0])},{fmt(asyncEchoed[1])}"
  print "map:{fmt(mA)}:{fmt(mB)}"
  print "cb:{cbRes1}:{cbRes2}:{fmt(made1)}:{fmt(made2)}"
  print "class:{bFmt1}:{bFmt2}:{fmt(packed[0])},{fmt(packed[1])}:{fmt(sTag)}"
  print "generic:{gExplicit}:{gInferred}:{fmt(gRet)}:{gDesc}:{gMethod}"
''';

    final consumerQuds = File('${root.path}/main.quds')
      ..writeAsStringSync(consumerSrc);

    final compiledProvider =
        compile(providerCopy.readAsStringSync(), file: providerCopy.path);
    final providerDart = File('${providerDstDir.path}/generalized.dart')
      ..writeAsStringSync(
          relocateGeneratedLibraries(compiledProvider, '../../').dart);
    writeSdkBundles(root.path, compiledProvider);

    final compiledConsumer = compile(consumerSrc, file: consumerQuds.path);
    final consumerDart = File('${root.path}/main.dart')
      ..writeAsStringSync(compiledConsumer.dart);
    writeSdkBundles(root.path, compiledConsumer);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', consumerDart.path, providerDart.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = 'list:12:12:n3,tabcd:n7,tok\n'
        'map:n4:txyz\n'
        'cb:12:5:tbig:9:n2\n'
        'class:B:i:8:B:s:hi:n11,tB:tst\n'
        'generic:42:true:thello:G:i:15:99\n';

    final vm =
        await Process.run(Platform.resolvedExecutable, [consumerDart.path]);
    expect(vm.exitCode, 0, reason: '${vm.stdout}${vm.stderr}');
    expect('${vm.stdout}'.replaceAll('\r\n', '\n'), expected);

    final js = '${root.path}/main.js';
    final build = await Process.run(
      Platform.resolvedExecutable,
      ['compile', 'js', consumerDart.path, '-o', js],
    );
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
    final run = await Process.run(
      'node',
      ['-e', 'globalThis.self = globalThis; require(process.argv[1]);', js],
    );
    expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
    expect('${run.stdout}'.replaceAll('\r\n', '\n'), expected);

    // Invalid foreign Dart element inside List<Object?> must throw ArgumentError
    final providerCode = providerDart.readAsStringSync();
    final sumBridge = RegExp(r'int (\$QudsUnionCall\w+)\(List<Object\?>')
        .firstMatch(providerCode)!
        .group(1)!;
    final badForeign = File('${root.path}/bad_foreign.dart')
      ..writeAsStringSync('''
import 'fixtures/union_exchange/generalized.dart' as p;
void main() {
  try {
    p.$sumBridge(<Object?>[<Object?>[1, false]], <bool>[true]);
  } on ArgumentError {
    print('nested-checked');
    return;
  }
  throw StateError('Invalid nested union element was not rejected');
}
''');
    final badRun =
        await Process.run(Platform.resolvedExecutable, [badForeign.path]);
    expect(badRun.exitCode, 0, reason: '${badRun.stdout}${badRun.stderr}');
    expect('${badRun.stdout}'.trim(), 'nested-checked');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
