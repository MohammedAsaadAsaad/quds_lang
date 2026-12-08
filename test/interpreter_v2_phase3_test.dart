import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Point 9: Fine-Grained Reactive Signals & Minimal UI Tree Patching',
      () {
    test(
        'tracks signal dependencies lazily, coalesces batched effects, and computes minimal UI patches',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
use quds:signals as sig

price = sig.signal(10)
qty = sig.signal(2)
unrelated = sig.signal("keep")

total = sig.computed(() -> price.get() * qty.get())

var effectLog = []
runEffect() -> void:
  effectLog.add(price.get() + qty.get())

eff = sig.effect(runEffect)

t1 = total.get()
t2 = total.get()
cBefore = total.computeCount

// Updating an unrelated signal must NOT recompute `total`!
unrelated.set("changed")
t3 = total.get()
cAfterUnrelated = total.computeCount

// Batched updates coalesce downstream effect into ONE flush!
doBatch() -> void:
  price.set(25)
  qty.set(4)

sig.batch(doBatch)
t4 = total.get()
cAfterUpdate = total.computeCount

eff.dispose()
price.set(99)

// Structural UI tree diff & patch round-trip
titleNode = map:
  "type": "text"
  "id": "title"
  "text": "Old Title"

oldCountNode = map:
  "type": "badge"
  "id": "count"
  "text": "2"

newCountNode = map:
  "type": "badge"
  "id": "count"
  "text": "100"

btnNode = map:
  "type": "button"
  "id": "go"
  "label": "Run"

oldTree = map:
  "type": "column"
  "id": "root"
  "children": [titleNode, oldCountNode]

newTree = map:
  "type": "column"
  "id": "root"
  "children": [titleNode, newCountNode, btnNode]

patches = sig.diffTree(oldTree, newTree)
patched = sig.applyPatch(oldTree, patches)

[t1, t2, cBefore, t3, cAfterUnrelated, t4, cAfterUpdate, effectLog, patches.length, patched["children"].length, patched["children"][1]["text"]]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], 20);
      expect(out[1], 20);
      expect(out[2], 1); // memoized!
      expect(out[3], 20);
      expect(out[4], 1); // unrelated write did NOT dirty `total`!
      expect(out[5], 100); // 25 * 4
      expect(out[6], 2); // recomputed exactly once!
      expect(
          out[7], [12, 29]); // initial + 1 batched flush (disposed before 99!)
      expect(out[8], 2); // only 2 minimal patch ops: 1 setProp + 1 insertChild!
      expect(out[9], 3);
      expect(out[10], '100');
    });
  });

  group('Point 10: Multi-Core Concurrency via quds:workers', () {
    test(
        'runs isolated workers in parallel with TransferableTypedData for Float32Array',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
use quds:workers as w

buf = Float32Array([1.0, 2.0, 3.0, 4.0])
inp = map:
  "arr": buf

r = w.run("arr.scale(3.0)\\narr", inputs: inp)

mapped = w.mapParallel([10, 20, 30, 40], "item * item + index")

[r["ok"], r["isolated"], r["value"].sum(), mapped, w.completedCount()]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      expect(out[0], isTrue);
      expect(out[1], isTrue); // executed in real Dart Isolate!
      expect(out[2], closeTo(30.0, 1e-5)); // (1+2+3+4)*3 = 30
      expect(out[3], [100, 401, 902, 1603]);
      expect(out[4], greaterThanOrEqualTo(5));
    });
  });

  group('Point 11: Lazy Generators & Async Streams', () {
    test(
        'evaluates infinite lazy sequences on demand without materializing, plus chunked & AsyncChannel',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final res = await session.run('''
use quds:streams as st

// Infinite counter -> filter even -> square -> skip 1 -> take 4 -> chunked(2)
src = st.count(1)
chunks = src.filter((x) -> x % 2 == 0).map((x) -> x * x).skip(1).take(4).chunked(2).toList()

// Infinite Fibonacci via unfold!
fibs = st.unfold([0, 1], (pair) -> [pair[0], [pair[1], pair[0] + pair[1]]]).take(8).toList()

// Async producer/consumer channel
ch = st.asyncChannel()
ch.sendAll([10, 20, 30, 40])
ch.close()
chSum = ch.stream().fold(0, (a, b) -> a + b)

[chunks, src.pulledCount, fibs, chSum]
''');
      expect(res.succeeded, isTrue, reason: '${res.error}');
      final out = res.value as List;
      // Evens: 2,4,6,8,10 -> squares: 4,16,36,64,100 -> skip 1: 16,36,64,100 -> chunked(2)
      expect(out[0], [
        [16, 36],
        [64, 100],
      ]);
      expect(out[1], 10); // pulled ONLY 10 numbers from infinite stream!
      expect(out[2], [0, 1, 1, 2, 3, 5, 8, 13]);
      expect(out[3], 100);
    });
  });
}
