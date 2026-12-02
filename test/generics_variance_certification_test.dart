import 'dart:io';

import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  test(
      'QUDS-024/040/099/100 raw generic superclasses, foreign F-bounded generics, multi-bounds, and sound variance execute identically on VM and JS',
      () async {
    final rawRoot = Directory.systemTemp.createTempSync('quds-gen-var-cert-');
    addTearDown(() => rawRoot.deleteSync(recursive: true));
    final root = Directory(rawRoot.resolveSymbolicLinksSync());

    final apiSrc = File('test/fixtures/generics_variance/api.dart').absolute;
    final apiCopy = File('${root.path}/api.dart')
      ..writeAsStringSync(apiSrc.readAsStringSync());

    const qudsSrc = '''
use "api.dart" as native

class Box<T>:
  value: T required
  read() -> T = value

class NumBox<T: num>:
  amount: T required
  asDouble() -> double = amount.toDouble()

class RawAnyChild extends Box:
  tag: String required

class RawNumChild extends NumBox:
  init(amount: num, this.labelText) super(amount: amount)
  labelText: String

interface Named:
  title() -> String = ""

interface Scored:
  score() -> int = 0

class Entry implements Named, Scored:
  name: String required
  points: int required
  title() -> String = name
  score() -> int = points

describeTop<T: Named & Scored>(item: T) -> String = "{item.title()}:{item.score()}"

class Rank implements Comparable<Rank>:
  tag: String required
  level: int required
  compareTo(other: Rank) -> int = level.compareTo(other.level)

interface Producer<out T>:
  produce() -> T:
    throw "abstract"

class BoxProducer<out T> implements Producer<T>:
  item: T required
  produce() -> T = item

class NestedProducer<out T>:
  inner: Producer<T> required
  emit() -> T = inner.produce()

interface Sink<in T>:
  consume(item: T) -> void:
    return

class IntRecorder implements Sink<int>:
  var total: int = 0
  consume(item: int) -> void:
    total = total + item

class NestedSink<in T>:
  inner: Sink<T> required
  push(item: T) -> void:
    inner.consume(item)

main():
  rawAny = RawAnyChild(value: "hello", tag: "raw")
  rawNum = RawNumChild(3.5, "bounded")
  bestWord = native.pickComparableMax("alpha", "zeta")
  bestNum = native.pickComparableMax<num>(3, 4.5)
  bestRank = native.pickComparableMax(Rank(tag: "bronze", level: 2), Rank(tag: "gold", level: 9))
  nodeA = native.NativeWeightedNode("a", 4)
  nodeB = native.NativeWeightedNode("b", 11)
  strongest = native.pickStrongerNode(nodeA, nodeB)
  nbox = native.NativeBoundedBox<int>(6)
  multi = describeTop(Entry(name: "quds", points: 100))

  intProd: BoxProducer<int> = BoxProducer<int>(item: 42)
  numProd: Producer<num> = intProd
  boxNumProd: BoxProducer<num> = intProd
  nested: NestedProducer<num> = NestedProducer<int>(inner: intProd)
  rec = IntRecorder()
  ns = NestedSink<int>(inner: rec)
  ns.push(7)
  ns.push(5)

  print "{rawAny.read()}:{rawAny.tag}"
  print "{rawNum.asDouble()}:{rawNum.labelText}"
  print "{bestWord}:{bestNum}:{bestRank.tag}"
  print "{strongest.tag}:{strongest.weight}:{nbox.doubled().toStringAsFixed(1)}"
  print multi
  print "{numProd.produce()}:{boxNumProd.produce()}:{nested.emit()}:{rec.total}"
''';

    final mainQuds = File('${root.path}/main.quds')..writeAsStringSync(qudsSrc);
    final compiled = compile(qudsSrc, file: mainQuds.path);
    final mainDart = File('${root.path}/main.dart')
      ..writeAsStringSync(compiled.dart);
    writeSdkBundles(root.path, compiled);

    final analysis = await Process.run(
      Platform.resolvedExecutable,
      ['analyze', mainDart.path, apiCopy.path],
    );
    expect(analysis.exitCode, 0,
        reason: '${analysis.stdout}${analysis.stderr}');

    const expected = 'hello:raw\n'
        '3.5:bounded\n'
        'zeta:4.5:gold\n'
        'b:11:12.0\n'
        'quds:100\n'
        '42:42:42:12\n';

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

  group('QUDS-099/100 negative variance & generic bound diagnostics', () {
    void expectReject(String src, {String? code, String? file}) {
      expect(
        () => compile(src, file: file ?? 'test.quds'),
        throwsA(isA<CompilerException>().having(
          (e) => e.code,
          'code',
          code == null ? isNotEmpty : code,
        )),
      );
    }

    test('E304 rejects out T in mutable field', () {
      expectReject('''
class Bad<out T>:
  var item: T
main():
  print 1
''', code: 'E304');
    });

    test('E304 rejects out T in property setter', () {
      expectReject('''
class Bad<out T>:
  private var stored: T required
  property val: T:
    get = stored
    set(x):
      stored = x
main():
  print 1
''', code: 'E304');
    });

    test('E304 rejects out T passed to invariant superclass Box<T>', () {
      expectReject('''
class Box<T>:
  var item: T
class Bad<out T> extends Box<T>:
  tag: String = "x"
main():
  print 1
''', code: 'E304');
    });

    test('E304 rejects out T passed to contravariant Sink<T> field', () {
      expectReject('''
interface Sink<in T>:
  take(v: T) -> void:
    return
class Bad<out T>:
  sink: Sink<T>
main():
  print 1
''', code: 'E304');
    });

    test('E304 rejects in T in return position and covariant Producer<T> field',
        () {
      expectReject('''
interface BadIn<in T>:
  produce() -> T:
    throw "abstract"
main():
  print 1
''', code: 'E304');

      expectReject('''
interface Producer<out T>:
  get() -> T:
    throw "abstract"
class BadIn2<in T>:
  prod: Producer<T>
main():
  print 1
''', code: 'E304');
    });

    test('E300 rejects reversed out assignment and invariant generic widening',
        () {
      expectReject('''
class Producer<out T>:
  item: T
main():
  p: Producer<num> = Producer<num>(item: 1.5)
  bad: Producer<int> = p
  print bad.item
''', code: 'E300');

      expectReject('''
class InvariantBox<T>:
  item: T
main():
  b: InvariantBox<int> = InvariantBox<int>(item: 1)
  bad: InvariantBox<num> = b
  print bad.item
''', code: 'E300');
    });

    test('rejects non-Comparable type for foreign F-bounded Comparable<T>', () {
      final root = Directory.systemTemp.createTempSync('quds-fbound-neg-');
      addTearDown(() => root.deleteSync(recursive: true));
      final apiSrc = File('test/fixtures/generics_variance/api.dart').absolute;
      File('${root.path}/api.dart')
          .writeAsStringSync(apiSrc.readAsStringSync());
      final entry = File('${root.path}/main.quds');
      const src = '''
use "api.dart" as native
class Plain:
  v: int
main():
  x = native.pickComparableMax(Plain(v: 1), Plain(v: 2))
  print x.v
''';
      entry.writeAsStringSync(src);
      expectReject(src, file: entry.path);
    });
  });
}
