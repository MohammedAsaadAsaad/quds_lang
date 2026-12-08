import 'package:quds/quds.dart';
import 'package:quds/src/linter_fixer.dart';
import 'package:test/test.dart';

void main() {
  group('Package 3 — Match exhaustiveness & smart lint auto-fixes', () {
    test(
        'match checks bool and nullable finite exhaustiveness with missing case names',
        () {
      const incompleteBool = '''
describe(flag: bool) -> String:
  return match flag:
    true: "yes"
''';
      expect(
        () => compile(incompleteBool, file: 'bool_match.quds'),
        throwsA(
          isA<CompilerException>()
              .having((e) => e.code, 'code', 'E314')
              .having((e) => e.message, 'message', contains('missing: false')),
        ),
      );

      const completeBool = '''
describe(flag: bool) -> String:
  return match flag:
    true: "yes"
    false: "no"
''';
      expect(
        () => compile(completeBool, file: 'bool_ok.quds'),
        returnsNormally,
      );

      const incompleteNullableSealed = '''
sealed type Status:
  Ready
  Busy

label(s: Status?) -> String:
  return match s:
    Ready: "ready"
    Busy: "busy"
''';
      expect(
        () => compile(incompleteNullableSealed, file: 'sealed_null.quds'),
        throwsA(
          isA<CompilerException>()
              .having((e) => e.code, 'code', 'E314')
              .having((e) => e.message, 'message', contains('missing: null')),
        ),
      );

      const completeNullableSealed = '''
sealed type Status:
  Ready
  Busy

label(s: Status?) -> String:
  return match s:
    Ready: "ready"
    Busy: "busy"
    null: "none"
''';
      expect(
        () => compile(completeNullableSealed, file: 'sealed_null_ok.quds'),
        returnsNormally,
      );
    });

    test(
        'fixQudsSource inserts missing match arms for E314 and produces compiling code',
        () {
      const source = '''
sealed type Payment:
  Pending
  Paid
  Failed

describe(p: Payment) -> String:
  return match p:
    Pending: "waiting"
''';
      final fixed = fixQudsSource(source, file: 'pay.quds');
      expect(fixed.changed, isTrue);
      expect(fixed.fixes.any((f) => f.code == 'E314'), isTrue);
      expect(fixed.source, contains('Failed: do:'));
      expect(fixed.source, contains('Paid: do:'));
      expect(() => compile(fixed.source, file: 'pay.quds'), returnsNormally);
    });

    test(
        'autoFixLintIssues converts immutable class to value class and if x.y != null to if let',
        () {
      const source = '''
class User:
  name: String
  nickname: String?

greet(user: User) -> String:
  if user.nickname != null:
    return "Hi {user.nickname}"
  return "Hello {user.name}"
''';
      final fixed = autoFixLintIssues(source, file: 'smart_lint.quds');
      expect(fixed.changed, isTrue);
      expect(
        fixed.appliedFixes.map((f) => f.rule),
        containsAll(['prefer_value_class', 'prefer_if_let']),
      );
      expect(fixed.source, contains('value class User:'));
      expect(fixed.source, contains('if let nickname = user.nickname:'));
      expect(fixed.source, contains('return "Hi {nickname}"'));
      expect(fixed.remainingDiagnostics, isEmpty);
      expect(() => compile(fixed.source, file: 'smart_lint.quds'),
          returnsNormally);

      // Idempotent on second pass.
      final again = autoFixLintIssues(fixed.source, file: 'smart_lint.quds');
      expect(again.changed, isFalse);
    });
  });
}
