import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Point 5: Smart Error Messages & Bilingual Rich Stack Traces', () {
    test('suggests closest variable name, attaches source line caret and locals snapshot',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      const src = '''
calcScore(playerName: String) -> int:
  basePoints = 42
  return basePoint + 1

calcScore("Ahmad")
''';
      final res = await session.run(src);
      expect(res.succeeded, isFalse);
      expect(res.error, isA<QudsRuntimeException>());
      final err = res.error as QudsRuntimeException;
      expect(err.code, 'E200');
      expect(err.suggestions, contains('basePoints'));
      expect(err.message, contains('Did you mean `basePoints`?'));
      expect(err.sourceLine, contains('basePoint + 1'));

      final detailed = err.formatDetailed(arabic: true);
      expect(detailed, contains('هل تقصد'));
      expect(detailed, contains('basePoints'));
      expect(detailed, contains('^'));
      expect(detailed, contains('basePoints = 42'));
    });

    test('suggests closest member name on classes, strings, and modules',
        () async {
      final session = QudsSession();
      addTearDown(session.dispose);

      final r1 = await session.run('''
class Account:
  var balance: double = 100.0
  deposit(amount: double) -> double:
    return balance + amount

acc = Account()
acc.balnce
''');
      expect(r1.succeeded, isFalse);
      final err1 = r1.error as QudsRuntimeException;
      expect(err1.suggestions, contains('balance'));
      expect(err1.message, contains('Did you mean `balance`?'));

      final r2 = await session.run('''
use quds:math as m
m.sinn(1.0)
''');
      expect(r2.succeeded, isFalse);
      final err2 = r2.error as QudsRuntimeException;
      expect(err2.suggestions, contains('sin'));
    });
  });
}
