/// Sticky Scroll enclosing scope header computation (Pure Dart).
library;

import '../ast.dart';
import 'editor_source_utils.dart';

/// One pinned header scope shown in the Sticky Scroll strip at the top of the editor.
class QudsStickyScope {
  const QudsStickyScope({
    required this.line,
    required this.endLine,
    required this.kind,
    required this.headerText,
    required this.depth,
  });

  final int line;
  final int endLine;

  /// `'class'`, `'function'`, `'method'`, `'test'`, `'if'`, `'for'`, `'while'`.
  final String kind;
  final String headerText;
  final int depth;
}

/// Computes the nested enclosing scope headers for Sticky Scroll given the
/// 1-based [topVisibleLine] currently scrolled to the top of the editor.
List<QudsStickyScope> computeStickyScrollScopes(
  String source,
  int topVisibleLine, {
  String file = 'main.quds',
  int maxScopes = 4,
}) {
  if (topVisibleLine <= 1 || source.isEmpty) return const [];
  final lines = source.split('\n');
  final prog = tryParseQudsSource(source, file);
  final scopes = <QudsStickyScope>[];

  void addScope(int startLine, String kind, int depth) {
    if (startLine < 1 || startLine > lines.length) return;
    final endLine = computeBlockEndLine(lines, startLine);
    if (startLine < topVisibleLine && endLine >= topVisibleLine) {
      scopes.add(QudsStickyScope(
        line: startLine,
        endLine: endLine,
        kind: kind,
        headerText: lines[startLine - 1].trim(),
        depth: depth,
      ));
    }
  }

  void walkStmts(List<Statement> stmts, int depth) {
    for (final s in stmts) {
      if (s is ClassDeclaration) {
        addScope(s.span.line, 'class', depth);
        for (final m in s.methods) {
          addScope(m.span.line, 'method', depth + 1);
          if (m.body != null) walkStmts(m.body!, depth + 2);
        }
      } else if (s is FunctionDeclaration) {
        addScope(s.span.line, depth == 0 ? 'function' : 'method', depth);
        if (s.body != null) walkStmts(s.body!, depth + 1);
      } else if (s is TestDeclaration) {
        addScope(s.span.line, 'test', depth);
        walkStmts(s.body, depth + 1);
      } else if (s is IfStatement) {
        addScope(s.span.line, 'if', depth);
        walkStmts(s.thenBody, depth + 1);
        walkStmts(s.elseBody, depth + 1);
      } else if (s is ForStatement) {
        addScope(s.span.line, 'for', depth);
        walkStmts(s.body, depth + 1);
      } else if (s is WhileStatement) {
        addScope(s.span.line, 'while', depth);
        walkStmts(s.body, depth + 1);
      } else if (s is TryStatement) {
        walkStmts(s.body, depth + 1);
        for (final c in s.catches) {
          walkStmts(c.body, depth + 1);
        }
        walkStmts(s.finallyBody, depth + 1);
      }
    }
  }

  if (prog != null) {
    walkStmts(prog.statements, 0);
  } else {
    // Indentation fallback when file has a transient syntax error mid-typing.
    for (var ln = 1; ln < topVisibleLine && ln <= lines.length; ln++) {
      final t = lines[ln - 1].trim();
      if (!t.endsWith(':')) continue;
      final endLine = computeBlockEndLine(lines, ln);
      if (endLine < topVisibleLine) continue;
      final kind = t.startsWith('class ')
          ? 'class'
          : t.startsWith('test ')
              ? 'test'
              : t.startsWith('if ')
                  ? 'if'
                  : t.startsWith('for ')
                      ? 'for'
                      : t.startsWith('while ')
                          ? 'while'
                          : 'function';
      scopes.add(QudsStickyScope(
        line: ln,
        endLine: endLine,
        kind: kind,
        headerText: t,
        depth: indentOfLine(lines[ln - 1]) ~/ 2,
      ));
    }
  }

  scopes.sort((a, b) => a.line.compareTo(b.line));
  if (scopes.length <= maxScopes) return scopes;
  return scopes.sublist(scopes.length - maxScopes);
}
