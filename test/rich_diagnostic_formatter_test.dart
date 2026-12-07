import 'dart:convert';

import 'package:quds/quds.dart';
import 'package:quds/src/rich_diagnostic_formatter.dart';
import 'package:test/test.dart';

void main() {
  group('Wave 2 Pillar 6 — Rust-Grade Rich Diagnostics & JSON Formatter', () {
    test(
        'renders multi-line Rust-style context snippet with caret and fix-it hint',
        () {
      const source = '''
main():
  count = 10
  count = 20
  print(count)
''';
      CompilerException? caught;
      try {
        compile(source, file: 'demo.quds');
      } on CompilerException catch (err) {
        caught = err;
      }
      expect(caught, isNotNull);
      final diag = QudsRichDiagnostic.fromCompilerException(caught!);
      final rendered = renderRustStyleDiagnostic(diag, source);

      expect(rendered, contains('error[E202]:'));
      expect(rendered, contains('--> demo.quds:3:'));
      expect(rendered, contains('2 |   count = 10'));
      expect(rendered, contains('3 |   count = 20'));
      expect(rendered, contains('4 |   print(count)'));
      expect(rendered, contains('^'));
      expect(rendered, contains('= help:'));
      expect(rendered, contains('`var`'));
    });

    test(
        'provides targeted suggestions for E308, E203, braces, and Dart import',
        () {
      expect(
        suggestFixForCompilerError(
            'E308', 'Cannot access member on nullable value'),
        contains('??'),
      );
      expect(
        suggestFixForCompilerError('E203', 'Cannot shadow outer binding'),
        contains('shadow'),
      );
      expect(
        suggestFixForCompilerError('E100', 'Unexpected character: {'),
        contains('indentation'),
      );
      expect(
        suggestFixForCompilerError(
          'E100',
          'Unexpected token',
          sourceLine: 'import "dart:math";',
        ),
        contains('use "uri" as alias'),
      );
    });

    test('encodes structured JSON diagnostics for CI and IDE tooling', () {
      const diag = QudsRichDiagnostic(
        code: 'E202',
        severity: 'error',
        message: 'Cannot reassign immutable variable `count`.',
        span: SourceSpan(3, 3, 5, file: 'app.quds', offset: 18),
        suggestion:
            'Declare the variable with `var` if it needs to be reassigned.',
      );
      final jsonStr = formatRichDiagnosticsJson([diag]);
      final decoded = jsonDecode(jsonStr) as Map<String, Object?>;
      final list =
          (decoded['diagnostics'] as List).cast<Map<String, Object?>>();
      expect(list, hasLength(1));
      expect(list.first['code'], 'E202');
      expect(list.first['file'], 'app.quds');
      expect(list.first['line'], 3);
      expect(list.first['column'], 3);
      expect(list.first['suggestion'], contains('`var`'));
    });
  });
}
