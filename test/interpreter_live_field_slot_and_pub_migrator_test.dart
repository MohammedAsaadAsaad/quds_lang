import 'package:quds/interpreter.dart';
import 'package:quds/src/dart_migrator.dart';
import 'package:test/test.dart';

void main() {
  group('Live QudsFieldSlot nested instance method mutations', () {
    test('helper method mutating var field is preserved when caller returns',
        () async {
      final session = QudsSession();
      final res = await session.run('''
class BitBox:
  var _length: int = 0
  _buf: List<int> = List<int>.empty(growable: true)

  property length: int:
    get = _length

  put(n: int) -> int:
    for i in 0..<n:
      putBit(i % 2 == 0)
    return _length

  putBit(b: bool) -> void:
    _buf.add(if b: 1 else: 0)
    _length += 1

box = BitBox()
box.putBit(true)
mid = box.put(4)
print("{mid},{box.length}")
''');
      expect(res.error, isNull);
      expect(res.stdout.trim(), '5,5');
    });

    test('parameter shadowing a field name does not overwrite field on exit',
        () async {
      final session = QudsSession();
      final res = await session.run('''
class Counter:
  var count: int = 10

  addTwice(count: int) -> void:
    bump(count)
    bump(count)

  bump(delta: int) -> void:
    count += delta

c = Counter()
c.addTwice(3)
print("{c.count}")
''');
      expect(res.error, isNull);
      expect(res.stdout.trim(), '16');
    });
  });

  group('Dart-to-Quds migrator pub.dev compatibility regressions', () {
    test(
        'converts indexed bitwise |=, postfix ++, arrow switch, static self-refs, and lazy top-level vars',
        () async {
      const dartSrc = r'''
import 'dart:convert';

final List<int> _tableB = _buildB();
final List<int> _tableA = _buildA();

List<int> _buildA() => [1, 2, 4, 8];
List<int> _buildB() {
  final out = <int>[];
  for (var i = 0; i < 4; i++) {
    out.add(_tableA[i] * 10);
  }
  return out;
}

class Level {
  static const int L = 1;
  static const int M = 0;
  static const List<int> all = [L, M];

  static String name(int v) => switch (v) {
        L => 'Low',
        M => 'Med',
        _ => 'Other',
      };
}

class Acc {
  final _buf = <int>[0];
  int _idx = 0;

  void setBit(int bit) {
    RangeError.checkValueInInterval(bit, 0, 7, 'bit');
    _buf[0] |= 1 << bit;
  }

  int nextVal() {
    final out = (_idx++).isEven ? 10 : 20;
    return out;
  }

  int encodedLen(String s) => utf8.encoder.convert(s).length;
}
''';
      final converted = convertDartToQuds(dartSrc, autoRenameKeywords: true);
      expect(converted.qudsSource, isNotNull,
          reason: converted.issues.join('\n'));

      final session = QudsSession();
      final res = await session.run('''
${converted.qudsSource!}

acc = Acc()
acc.setBit(2)
a = acc.nextVal()
b = acc.nextVal()
print("{_tableB[2]}|{Level.name(Level.L)}|{Level.all.length}|{acc._buf[0]}|{a},{b}|{acc.encodedLen('Quds')}")
''');
      expect(res.error, isNull);
      expect(res.stdout.trim(), '40|Low|2|4|10,20|4');
    });
  });
}
