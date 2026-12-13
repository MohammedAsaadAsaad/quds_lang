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

/// Extracts all candidate enclosing scopes for Sticky Scroll once per [source]
/// version so scroll listeners can filter in O(scopes) with zero re-parsing.
List<QudsStickyScope> extractStickyScrollScopes(
  String source, {
  String file = 'main.quds',
}) {
  if (source.isEmpty) return const [];
  final lines = source.split('\n');
  final prog = tryParseQudsSource(source, file);
  final scopes = <QudsStickyScope>[];
  final seenLines = <int>{};

  void addScope(int startLine, String kind, int depth) {
    if (startLine < 1 || startLine > lines.length) return;
    if (!seenLines.add(startLine)) return;
    final endLine = computeBlockEndLine(lines, startLine);
    if (endLine > startLine) {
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
      } else if (s is IfCaseStatement) {
        addScope(s.span.line, 'if', depth);
        walkStmts(s.body, depth + 1);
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
    for (var ln = 1; ln <= lines.length; ln++) {
      final t = lines[ln - 1].trim();
      if (!t.endsWith(':')) continue;
      if (!seenLines.add(ln)) continue;
      final endLine = computeBlockEndLine(lines, ln);
      if (endLine <= ln) continue;
      final kind = t.startsWith('class ')
          ? 'class'
          : t.startsWith('test ')
              ? 'test'
              : (t.startsWith('if ') ||
                      t.startsWith('else if ') ||
                      t == 'else:')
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
  return scopes;
}

/// Filters pre-extracted [allScopes] for the 1-based [topVisibleLine].
List<QudsStickyScope> filterStickyScrollScopes(
  List<QudsStickyScope> allScopes,
  int topVisibleLine, {
  int maxScopes = 4,
}) {
  if (topVisibleLine <= 1 || allScopes.isEmpty) return const [];
  final active = <QudsStickyScope>[];
  for (final s in allScopes) {
    if (s.line >= topVisibleLine) break;
    if (s.endLine >= topVisibleLine) {
      active.add(s);
    }
  }
  if (active.length <= maxScopes) return active;
  return active.sublist(active.length - maxScopes);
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
  return filterStickyScrollScopes(
    extractStickyScrollScopes(source, file: file),
    topVisibleLine,
    maxScopes: maxScopes,
  );
}
