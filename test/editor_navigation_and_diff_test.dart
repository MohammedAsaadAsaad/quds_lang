import 'package:quds/editor_engine.dart';
import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Editor Navigation, Hints, Diff, TODO & Color Engines', () {
    test('Sticky Scroll computes enclosing class/method/loop headers', () {
      const src = '''
class InvoiceEngine:
  calcTotal(items: List<int>) -> int:
    var sum = 0
    for n in items:
      if n > 0:
        sum = sum + n
        print(sum)
    return sum
''';
      final scopes = computeStickyScrollScopes(src, 7);
      expect(scopes.map((s) => s.kind), ['class', 'method', 'for', 'if']);
      expect(scopes.first.headerText, contains('class InvoiceEngine'));
      expect(scopes.last.headerText, contains('if n > 0'));
    });

    test(
        'Inline Parameter Name Hints resolves positional args from AST & workspace',
        () {
      const src = '''
drawRect(x: int, y: int, width: int, height: int, filled: bool) -> void:
  print("{x},{y},{width},{height},{filled}")

main() -> void:
  drawRect(10, 20, 300, 120, true)
''';
      final hints = computeParameterNameHints(src);
      expect(hints[5], isNotNull);
      expect(
        hints[5]!.formattedSummary,
        'x: 10, y: 20, width: 300, height: 120, filled: true',
      );
    });

    test('Interactive Diff Hunks & Single-Hunk Revert', () {
      const baseline = 'a = 1\nb = 2\nc = 3\nd = 4\n';
      const current = 'a = 10\nb = 2\nc = 3\nd = 40\ne = 5\n';
      final hunks = computeLineDiffHunks(baseline, current);
      expect(hunks, hasLength(2));
      expect(hunks[0].kind, QudsDiffHunkKind.modified);
      expect(hunks[0].startLine, 1);

      final afterRevert = revertSingleHunk(baseline, current, hunks[0]);
      expect(afterRevert, 'a = 1\nb = 2\nc = 3\nd = 40\ne = 5\n');
    });

    test(
        'Workspace TODO / FIXME / BUG / HACK / NOTE scanner orders by severity',
        () {
      final ws = QudsWorkspace(files: {
        'main.quds': '# TODO: add caching\nx = 1\n# BUG: race condition\n',
        'app/ui.qhtml': '<!-- FIXME: align mobile header -->\n',
      });
      final todos = scanWorkspaceTodoItems(ws);
      expect(todos, hasLength(3));
      expect(todos[0].tag, 'BUG');
      expect(todos[1].tag, 'FIXME');
      expect(todos[2].tag, 'TODO');
    });

    test('Inline Color Literal extraction and format-preserving serialization',
        () {
      const src = '''
primary = Color(0xFF38BDF8)
accentHex = "#F97316"
''';
      final colors = extractColorLiterals(src);
      expect(colors, hasLength(2));
      expect(colors[0].argb, 0xFF38BDF8);
      expect(colors[0].format, QudsColorFormat.argbHex0x);
      expect(colors[1].argb, 0xFFF97316);
      expect(colors[1].format, QudsColorFormat.hashRgb6);
      expect(formatColorLiteral(0xFF10B981, colors[0].format), '0xFF10B981');
      expect(formatColorLiteral(0xFF10B981, colors[1].format), '#10B981');
    });
  });
}
