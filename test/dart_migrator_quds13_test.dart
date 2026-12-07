import 'package:quds/migrate.dart';
import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  group('Wave 2 Pillar 5 — Dart-to-Quds Migrator Quds 1.3 Idioms', () {
    test(
        'migrates single-statement void assignment lambdas to Quds 1.3 inline syntax',
        () {
      const dartSource = '''
void runCallback(void Function() fn) {
  fn();
}

int testAssignments() {
  var count = 0;
  runCallback(() {
    count += 5;
  });
  runCallback(() {
    count = count * 2;
  });
  return count;
}
''';
      final result = convertDartToQuds(
        dartSource,
        currentRelativePath: 'assign_lambda.dart',
      );
      expect(result.issues, isEmpty, reason: '${result.issues}');
      final quds = result.qudsSource!;
      expect(quds, contains('() -> count += 5'));
      expect(quds, contains('() -> count = count * 2'));
      expect(quds, isNot(contains('_qfn')));

      final compiled = compile(quds, file: 'assign_lambda.quds');
      expect(compiled.dart, contains('testAssignments'));
    });

    test(
        'migrates MapEntry and 2-tuple pattern loops to Quds 1.3 for (k, v) in ...',
        () {
      const dartSource = '''
int summarize(Map<String, int> scores, List<(String, int)> pairs) {
  var total = 0;
  for (final MapEntry(key: k, value: v) in scores.entries) {
    if (k.isNotEmpty) {
      total += v;
    }
  }
  for (final (tag, amount) in pairs) {
    if (tag.isNotEmpty) {
      total += amount;
    }
  }
  return total;
}
''';
      final result = convertDartToQuds(
        dartSource,
        currentRelativePath: 'for_pairs.dart',
      );
      expect(result.issues, isEmpty, reason: '${result.issues}');
      final quds = result.qudsSource!;
      expect(quds, contains('for (k, v) in scores:'));
      expect(quds, contains('for (tag, amount) in pairs:'));
      expect(quds, isNot(contains('_qItem')));

      final compiled = compile(quds, file: 'for_pairs.quds');
      expect(compiled.dart, contains('summarize'));
    });
  });
}
