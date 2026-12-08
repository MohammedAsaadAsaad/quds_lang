import 'package:quds/quds.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Package 5 — Pro LSP (Inlay Hints, References, Symbols, Call Hierarchy)',
      () {
    LspSession createSession() {
      final lsp = LspSession();
      final init = lsp.handle({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'capabilities': const <String, Object?>{}},
      });
      final caps = (init.response!['result'] as Map)['capabilities'] as Map;
      expect(caps['inlayHintProvider'], isTrue);
      expect(caps['referencesProvider'], isTrue);
      expect(caps['documentSymbolProvider'], isTrue);
      expect(caps['workspaceSymbolProvider'], isTrue);
      expect(caps['callHierarchyProvider'], isTrue);
      return lsp;
    }

    test(
        'textDocument/inlayHint returns inferred binding types and parameter names',
        () {
      final lsp = createSession();
      const uri = 'file:///tmp/inlay.quds';
      const src = '''
area(width: double, height: double) -> double:
  return width * height

main() -> void:
  box = area(12.5, 4.0)
  print(box)
''';
      lsp.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uri,
            'languageId': 'quds',
            'version': 1,
            'text': src,
          },
        },
      });
      final resp = lsp.handle({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'textDocument/inlayHint',
        'params': {
          'textDocument': {'uri': uri},
          'range': {
            'start': {'line': 0, 'character': 0},
            'end': {'line': 10, 'character': 0},
          },
        },
      });
      final hints =
          (resp.response!['result'] as List).cast<Map<String, dynamic>>();
      expect(
          hints.any((h) => h['label'] == ': double' && h['kind'] == 1), isTrue);
      expect(
          hints.any((h) => h['label'] == 'width:' && h['kind'] == 2), isTrue);
      expect(
          hints.any((h) => h['label'] == 'height:' && h['kind'] == 2), isTrue);
    });

    test('textDocument/references finds usages across open documents', () {
      final lsp = createSession();
      const uriA = 'file:///tmp/math_a.quds';
      const uriB = 'file:///tmp/app_b.quds';
      lsp.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uriA,
            'languageId': 'quds',
            'version': 1,
            'text': 'scale(v: int) -> int = v * 2\n',
          },
        },
      });
      lsp.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uriB,
            'languageId': 'quds',
            'version': 1,
            'text': 'run() -> int:\n  return scale(10) + scale(20)\n',
          },
        },
      });

      final allRefs = lsp.handle({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'textDocument/references',
        'params': {
          'textDocument': {'uri': uriA},
          'position': {'line': 0, 'character': 2},
          'context': {'includeDeclaration': true},
        },
      });
      final locs =
          (allRefs.response!['result'] as List).cast<Map<String, dynamic>>();
      expect(locs.length, equals(3));
      expect(locs.where((l) => l['uri'] == uriA).length, equals(1));
      expect(locs.where((l) => l['uri'] == uriB).length, equals(2));
    });

    test(
        'documentSymbol and workspace/symbol build hierarchical outline & search',
        () {
      final lsp = createSession();
      const uri = 'file:///tmp/models.quds';
      const src = '''
value class Invoice:
  id: String
  amount: double
  describe() -> String = "{id}:{amount}"

formatInvoice(inv: Invoice) -> String = inv.describe()
''';
      lsp.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uri,
            'languageId': 'quds',
            'version': 1,
            'text': src,
          },
        },
      });

      final docSyms = (lsp.handle({
        'jsonrpc': '2.0',
        'id': 4,
        'method': 'textDocument/documentSymbol',
        'params': {
          'textDocument': {'uri': uri},
        },
      }).response!['result'] as List)
          .cast<Map<String, dynamic>>();
      expect(docSyms.map((s) => s['name']),
          containsAll(['Invoice', 'formatInvoice']));
      final invoice = docSyms.firstWhere((s) => s['name'] == 'Invoice');
      final children =
          (invoice['children'] as List).cast<Map<String, dynamic>>();
      expect(children.map((c) => c['name']),
          containsAll(['id', 'amount', 'describe']));

      final wsSyms = (lsp.handle({
        'jsonrpc': '2.0',
        'id': 5,
        'method': 'workspace/symbol',
        'params': {'query': 'inv'},
      }).response!['result'] as List)
          .cast<Map<String, dynamic>>();
      expect(wsSyms.map((s) => s['name']),
          containsAll(['Invoice', 'formatInvoice']));
    });

    test('Call Hierarchy resolves prepare, incomingCalls, and outgoingCalls',
        () {
      final lsp = createSession();
      const uri = 'file:///tmp/calls.quds';
      const src = '''
area(w: int, h: int) -> int = w * h

totalArea() -> int:
  return area(3, 4) + area(5, 6)

main() -> void:
  print(totalArea())
''';
      lsp.handle({
        'jsonrpc': '2.0',
        'method': 'textDocument/didOpen',
        'params': {
          'textDocument': {
            'uri': uri,
            'languageId': 'quds',
            'version': 1,
            'text': src,
          },
        },
      });

      final prepared = (lsp.handle({
        'jsonrpc': '2.0',
        'id': 6,
        'method': 'textDocument/prepareCallHierarchy',
        'params': {
          'textDocument': {'uri': uri},
          'position': {'line': 2, 'character': 3},
        },
      }).response!['result'] as List)
          .cast<Map<String, dynamic>>();
      expect(prepared.length, equals(1));
      expect(prepared.first['name'], equals('totalArea'));

      final incoming = (lsp.handle({
        'jsonrpc': '2.0',
        'id': 7,
        'method': 'callHierarchy/incomingCalls',
        'params': {'item': prepared.first},
      }).response!['result'] as List)
          .cast<Map<String, dynamic>>();
      expect(incoming.map((c) => (c['from'] as Map)['name']), contains('main'));

      final outgoing = (lsp.handle({
        'jsonrpc': '2.0',
        'id': 8,
        'method': 'callHierarchy/outgoingCalls',
        'params': {'item': prepared.first},
      }).response!['result'] as List)
          .cast<Map<String, dynamic>>();
      expect(outgoing.map((c) => (c['to'] as Map)['name']), contains('area'));
      expect((outgoing.first['fromRanges'] as List).length, equals(2));
    });
  });
}
