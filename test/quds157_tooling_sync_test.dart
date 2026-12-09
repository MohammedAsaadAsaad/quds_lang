import 'package:quds/quds.dart';
import 'package:quds/src/editor_engine/highlighter.dart';
import 'package:quds/src/editor_engine/models.dart';
import 'package:test/test.dart';

Set<String> _completeLabels(String uri, String source, int line, int col) {
  final session = LspSession();
  session.handle({
    'method': 'textDocument/didOpen',
    'params': {
      'textDocument': {'uri': uri, 'version': 1, 'text': source},
    },
  });
  final result = session.handle({
    'id': 1,
    'method': 'textDocument/completion',
    'params': {
      'textDocument': {'uri': uri},
      'position': {'line': line, 'character': col},
    },
  }).response!['result'] as Map;
  session.dispose();
  return (result['items'] as List)
      .cast<Map>()
      .map((item) => item['label'] as String)
      .toSet();
}

void main() {
  group('LSP & Highlighter Tooling Sync (QUDS-150..156)', () {
    test('LSP completes QudsRegex methods and parsed named Record fields', () {
      const rxSrc = r'''
main():
  rx = regex"^(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})$"
  x = rx.
''';
      final rxLabels = _completeLabels(
          'file:///tmp/rx_comp.quds', rxSrc, 2, '  x = rx.'.length);
      expect(
        rxLabels,
        containsAll([
          'pattern',
          'raw',
          'matches',
          'exactMatch',
          'parse',
          'parseAll',
          'replaceAll',
          'replaceFirst',
          'split',
        ]),
      );

      const recSrc = r'''
main():
  rx = regex"^(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})$"
  d = rx.parse("2026-12-09")
  y = d.
''';
      final recLabels = _completeLabels(
          'file:///tmp/rec_comp.quds', recSrc, 3, '  y = d.'.length);
      expect(recLabels, containsAll(['year', 'month', 'day']));
    });

    test(
        'LSP completes flags, bijection, LiteralUnion.values, and quds:text::structured',
        () {
      const flagsSrc = '''
flags Perm:
  read
  write
main():
  a = Perm.
''';
      final staticFlags = _completeLabels(
          'file:///tmp/flags_static.quds', flagsSrc, 4, '  a = Perm.'.length);
      expect(staticFlags, containsAll(['read', 'write', 'fromNames']));

      const flagsInstSrc = '''
flags Perm:
  read
  write
main():
  p = Perm.read | Perm.write
  x = p.
''';
      final instFlags = _completeLabels(
          'file:///tmp/flags_inst.quds', flagsInstSrc, 5, '  x = p.'.length);
      expect(instFlags,
          containsAll(['bits', 'isEmpty', 'isNotEmpty', 'names', 'contains']));

      const bijSrc = '''
bijection Codes(code: int <-> label: String):
  200 <-> "OK"
main():
  x = Codes.
''';
      final bijLabels = _completeLabels(
          'file:///tmp/bij_comp.quds', bijSrc, 3, '  x = Codes.'.length);
      expect(
        bijLabels,
        containsAll([
          'forward',
          'backward',
          'lefts',
          'rights',
          'length',
          'containsLeft',
          'containsRight',
          'toCode',
          'toLabel',
        ]),
      );

      const unionSrc = '''
type Method = "GET" | "POST"
main():
  xs = Method.
''';
      final unionLabels = _completeLabels(
          'file:///tmp/union_comp.quds', unionSrc, 2, '  xs = Method.'.length);
      expect(unionLabels, contains('values'));
    });

    test('highlighter recognizes regex literals and new keywords cleanly', () {
      const code = r'''
flags Perm:
  read
bijection Map1(a: int <-> b: String):
  1 <-> "one"
main() async:
  rx = regex"^(?<id>\d+)$"i
  (a, b) = await settled:
    rx.matches("1")
    rx.matches("2")
''';
      final spans = highlightQudsSource(code);
      expect(
        spans.any((s) =>
            s.category == QudsTokenCategory.string &&
            s.text == r'regex"^(?<id>\d+)$"i'),
        isTrue,
      );
      expect(
        spans.any((s) =>
            s.category == QudsTokenCategory.declarationKeyword &&
            s.text == 'flags'),
        isTrue,
      );
      expect(
        spans.any((s) =>
            s.category == QudsTokenCategory.declarationKeyword &&
            s.text == 'bijection'),
        isTrue,
      );
      expect(
        spans.any((s) =>
            s.category == QudsTokenCategory.controlKeyword &&
            s.text == 'settled'),
        isTrue,
      );
    });
  });
}
