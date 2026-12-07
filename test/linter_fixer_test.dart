import 'package:quds/quds.dart';
import 'package:quds/src/linter_fixer.dart';
import 'package:test/test.dart';

void main() {
  group('Wave 2 Pillar 4 — Quds Lint Auto-Fixer & LSP Quick Fixes', () {
    test(
        'autoFixLintIssues fixes prefer_immutable, unused_import, and unreachable_code safely',
        () {
      const source = '''
use "dart:math" as m

compute(n: int) -> int:
  var scale = 3
  var total = 0
  for i in 1..n:
    total += i * scale
  return total
  print("dead code")
''';
      final result = autoFixLintIssues(source, file: 'sample.quds');
      expect(result.changed, isTrue);
      expect(
        result.appliedFixes.map((f) => f.rule),
        containsAll(['unused_import', 'prefer_immutable', 'unreachable_code']),
      );
      expect(result.source, isNot(contains('use "dart:math" as m')));
      expect(result.source, contains('  scale = 3'));
      expect(result.source, contains('  var total = 0'));
      expect(result.source, isNot(contains('dead code')));
      expect(result.remainingDiagnostics, isEmpty);

      // Fixed code must compile cleanly with zero errors and immutable `final` binding.
      final compiled = compile(result.source, file: 'sample.quds');
      expect(compiled.dart, contains('final compute ='));
      expect(compiled.dart, contains('final int '));

      // Second pass must be a no-op (idempotent).
      final second = autoFixLintIssues(result.source, file: 'sample.quds');
      expect(second.changed, isFalse);
      expect(second.appliedFixes, isEmpty);
    });

    test('LSP textDocument/codeAction surfaces lint auto-fix quick action', () {
      final server = LspSession();
      server.handle({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'capabilities': const <String, Object?>{}},
      });
      const uri = 'file:///tmp/lint_sample.quds';
      const source = '''
calc() -> int:
  var x = 10
  return x + 1
''';
      server.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uri,
            'languageId': 'quds',
            'version': 1,
            'text': source,
          },
        },
      });
      final exchange = server.handle({
        'jsonrpc': '2.0',
        'id': 7,
        'method': 'textDocument/codeAction',
        'params': {
          'textDocument': {'uri': uri},
          'range': {
            'start': {'line': 1, 'character': 0},
            'end': {'line': 1, 'character': 10},
          },
          'context': {'diagnostics': const []},
        },
      });
      final response = exchange.response!;
      final actions = (response['result'] as List).cast<Map<String, dynamic>>();
      expect(
        actions.any((a) => (a['title'] as String).contains('prefer_immutable')),
        isTrue,
      );
    });
  });
}
