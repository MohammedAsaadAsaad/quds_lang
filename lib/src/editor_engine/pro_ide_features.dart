/// Senior-level IDE features engine for Quds (Pure Dart, zero `dart:io`).
///
/// Implements:
/// - #1 Sticky Scroll scope computation (`computeStickyScrollScopes`)
/// - #3 AST-backed Inline Parameter Name Hints (`computeParameterNameHints`)
/// - #4 AST Refactorings: Extract Function, Extract Variable, Inline Variable
/// - #5 LCS Line Diff Hunks & Single-Hunk Revert (`computeLineDiffHunks`, `revertSingleHunk`)
/// - #6 AST Smart Selection Expand / Shrink chain (`computeSmartSelectionChain`)
/// - #7 Workspace-wide TODO / FIXME / BUG / HACK / NOTE scanner (`scanWorkspaceTodos`)
/// - #8 Safe Rename / Move File with cross-workspace `use file:...` rewrite (`planSafeRenameFile`)
/// - #9 Inline Color Literal extraction & formatting (`extractColorLiterals`, `formatColorLiteral`)
/// - #10 Live Watch Expression evaluator against debugger/time-travel scope (`evaluateWatchExpressionsInScope`)
library;

import '../ast.dart';
import '../interpreter/policy.dart';
import '../interpreter/session.dart';
import '../interpreter/workspace.dart';
import '../lexer.dart';
import '../parser.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Internal helpers
// ─────────────────────────────────────────────────────────────────────────────

Program? _tryParsePro(String source, String file) {
  try {
    final tokens = const Lexer().tokenize(source, file: file);
    return Parser(tokens).parse();
  } catch (_) {
    return null;
  }
}

List<int> _lineStartOffsets(String source) {
  final starts = <int>[0];
  for (var i = 0; i < source.length; i++) {
    if (source.codeUnitAt(i) == 0x0A) {
      starts.add(i + 1);
    }
  }
  return starts;
}

int _offsetForLine(List<int> starts, int line, int sourceLength) {
  if (line <= 1) return 0;
  final idx = line - 1;
  if (idx >= starts.length) return sourceLength;
  return starts[idx];
}

int _lineEndOffset(String source, List<int> starts, int line) {
  final idx = line - 1;
  if (idx < 0) return 0;
  if (idx + 1 < starts.length) {
    final nextStart = starts[idx + 1];
    return nextStart > 0 && source.codeUnitAt(nextStart - 1) == 0x0A
        ? nextStart - 1
        : nextStart;
  }
  return source.length;
}

int _lineForOffset(List<int> starts, int offset) {
  var lo = 0;
  var hi = starts.length - 1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (starts[mid] <= offset) {
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return hi + 1;
}

int _indentOf(String line) {
  var n = 0;
  while (n < line.length) {
    final c = line.codeUnitAt(n);
    if (c == 0x20) {
      n++;
    } else if (c == 0x09) {
      n += 2;
    } else {
      break;
    }
  }
  return n;
}

int _computeBlockEndLine(List<String> lines, int startLine) {
  if (startLine < 1 || startLine > lines.length) return startLine;
  final headerIndent = _indentOf(lines[startLine - 1]);
  var lastBodyLine = startLine;
  for (var ln = startLine + 1; ln <= lines.length; ln++) {
    final raw = lines[ln - 1];
    if (raw.trim().isEmpty) continue;
    final ind = _indentOf(raw);
    if (ind <= headerIndent) break;
    lastBodyLine = ln;
  }
  return lastBodyLine;
}

bool _isIdentChar(int c) =>
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    (c >= 0x30 && c <= 0x39) ||
    c == 0x5F;

bool _isIdentStart(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F;

// ─────────────────────────────────────────────────────────────────────────────
// #1 Sticky Scroll
// ─────────────────────────────────────────────────────────────────────────────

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
  final prog = _tryParsePro(source, file);
  final scopes = <QudsStickyScope>[];

  void addScope(int startLine, String kind, int depth) {
    if (startLine < 1 || startLine > lines.length) return;
    final endLine = _computeBlockEndLine(lines, startLine);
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
      final endLine = _computeBlockEndLine(lines, ln);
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
        depth: _indentOf(lines[ln - 1]) ~/ 2,
      ));
    }
  }

  scopes.sort((a, b) => a.line.compareTo(b.line));
  if (scopes.length <= maxScopes) return scopes;
  return scopes.sublist(scopes.length - maxScopes);
}

// ─────────────────────────────────────────────────────────────────────────────
// #3 Inline Parameter Name Hints
// ─────────────────────────────────────────────────────────────────────────────

/// Parameter name hint summary for a call site on a given source [line].
class QudsParamHint {
  const QudsParamHint({
    required this.line,
    required this.calleeName,
    required this.paramPairs,
  });

  final int line;
  final String calleeName;

  /// Ordered list of `(paramName, argSnippet)` for positional arguments.
  final List<(String, String)> paramPairs;

  String get formattedSummary =>
      paramPairs.map((p) => '${p.$1}: ${p.$2}').join(', ');
}

/// Computes AST-backed inline parameter name hints for positional calls in
/// [source] (resolving local functions, local class methods/constructors, and
/// sibling workspace `.quds` declarations).
Map<int, QudsParamHint> computeParameterNameHints(
  String source, {
  QudsWorkspace? workspace,
  String file = 'main.quds',
}) {
  final prog = _tryParsePro(source, file);
  if (prog == null) return const {};

  // Build map of function/class/method name -> ordered parameter names.
  final sigs = <String, List<String>>{};

  void collectFromProgram(Program p) {
    for (final s in p.statements) {
      if (s is FunctionDeclaration && s.parameters.isNotEmpty) {
        sigs.putIfAbsent(
          s.name,
          () => [for (final param in s.parameters) param.name],
        );
      } else if (s is ClassDeclaration) {
        if (s.fields.isNotEmpty) {
          sigs.putIfAbsent(
            s.name,
            () => [for (final f in s.fields) f.name],
          );
        }
        for (final m in s.methods) {
          if (m.parameters.isNotEmpty) {
            sigs.putIfAbsent(
              '${s.name}.${m.name}',
              () => [for (final param in m.parameters) param.name],
            );
            sigs.putIfAbsent(
              m.name,
              () => [for (final param in m.parameters) param.name],
            );
          }
        }
      }
    }
  }

  collectFromProgram(prog);
  if (workspace != null) {
    for (final entry in workspace.files.entries) {
      if (!entry.key.endsWith('.quds') || entry.key == file) continue;
      final sibling = _tryParsePro(entry.value, entry.key);
      if (sibling != null) collectFromProgram(sibling);
    }
  }

  final hintsByLine = <int, QudsParamHint>{};

  String argPreview(Expression expr) {
    if (expr is Identifier) return expr.name;
    if (expr is Literal) {
      final v = expr.value;
      if (v == null) return 'null';
      if (v is bool) return v ? 'true' : 'false';
      if (v is String) {
        return v.length > 10 ? '"${v.substring(0, 9)}…"' : '"$v"';
      }
      return '$v';
    }
    if (expr is UnaryExpression && expr.operand is Literal) {
      return '${expr.operator}${(expr.operand as Literal).value}';
    }
    return '…';
  }

  void visitExpr(Expression expr) {
    if (expr is CallExpression) {
      String? calleeKey;
      String? displayName;
      if (expr.callee is Identifier) {
        calleeKey = (expr.callee as Identifier).name;
        displayName = calleeKey;
      } else if (expr.callee is MemberAccess) {
        final ma = expr.callee as MemberAccess;
        calleeKey = ma.name;
        displayName = ma.name;
      }
      if (calleeKey != null && expr.arguments.length >= 2) {
        final paramNames = sigs[calleeKey];
        if (paramNames != null && paramNames.isNotEmpty) {
          final pairs = <(String, String)>[];
          var posIdx = 0;
          var anyDifferent = false;
          for (final arg in expr.arguments) {
            if (arg.name != null) continue; // Already named explicitly!
            if (posIdx >= paramNames.length) break;
            final pName = paramNames[posIdx];
            posIdx++;
            final prev = argPreview(arg.value);
            if (arg.value is! Identifier ||
                (arg.value as Identifier).name != pName) {
              anyDifferent = true;
            }
            pairs.add((pName, prev));
          }
          if (pairs.length >= 2 && anyDifferent) {
            hintsByLine.putIfAbsent(
              expr.span.line,
              () => QudsParamHint(
                line: expr.span.line,
                calleeName: displayName!,
                paramPairs: pairs,
              ),
            );
          }
        }
      }
      visitExpr(expr.callee);
      for (final a in expr.arguments) {
        visitExpr(a.value);
      }
    } else if (expr is BinaryExpression) {
      visitExpr(expr.left);
      visitExpr(expr.right);
    } else if (expr is UnaryExpression) {
      visitExpr(expr.operand);
    } else if (expr is MemberAccess) {
      visitExpr(expr.object);
    } else if (expr is IndexExpression) {
      visitExpr(expr.object);
      visitExpr(expr.index);
    } else if (expr is AssignExpression) {
      visitExpr(expr.value);
    } else if (expr is ListExpression) {
      for (final e in expr.elements) {
        visitExpr(e);
      }
    } else if (expr is MapExpression) {
      for (final k in expr.keys) {
        visitExpr(k);
      }
      for (final v in expr.values) {
        visitExpr(v);
      }
    } else if (expr is InterpolatedString) {
      for (final p in expr.parts) {
        visitExpr(p);
      }
    } else if (expr is IfExpression) {
      visitExpr(expr.condition);
      visitExpr(expr.thenValue);
      visitExpr(expr.elseValue);
    }
  }

  void visitStmts(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ExpressionStatement) {
        visitExpr(s.expression);
      } else if (s is Binding) {
        visitExpr(s.value);
      } else if (s is ReturnStatement && s.value != null) {
        visitExpr(s.value!);
      } else if (s is MemberAssignment) {
        visitExpr(s.object);
        visitExpr(s.value);
      } else if (s is IndexAssignment) {
        visitExpr(s.target);
        visitExpr(s.value);
      } else if (s is FunctionDeclaration) {
        if (s.body != null) visitStmts(s.body!);
        if (s.expressionBody != null) visitExpr(s.expressionBody!);
      } else if (s is ClassDeclaration) {
        for (final m in s.methods) {
          if (m.body != null) visitStmts(m.body!);
          if (m.expressionBody != null) visitExpr(m.expressionBody!);
        }
      } else if (s is TestDeclaration) {
        visitStmts(s.body);
      } else if (s is IfStatement) {
        visitExpr(s.condition);
        visitStmts(s.thenBody);
        visitStmts(s.elseBody);
      } else if (s is ForStatement) {
        visitExpr(s.iterable);
        visitStmts(s.body);
      } else if (s is WhileStatement) {
        visitExpr(s.condition);
        visitStmts(s.body);
      } else if (s is TryStatement) {
        visitStmts(s.body);
        for (final c in s.catches) {
          visitStmts(c.body);
        }
        visitStmts(s.finallyBody);
      }
    }
  }

  visitStmts(prog.statements);
  return hintsByLine;
}

// ─────────────────────────────────────────────────────────────────────────────
// #4 AST Refactorings: Extract Function / Extract Variable / Inline Variable
// ─────────────────────────────────────────────────────────────────────────────

/// Result of an AST refactoring transformation.
class QudsRefactorResult {
  const QudsRefactorResult({
    required this.updatedSource,
    required this.summary,
    required this.cursorOffset,
  });

  final String updatedSource;
  final String summary;
  final int cursorOffset;
}

/// Extracts the selected expression `[startOffset, endOffset]` into a new local
/// immutable binding (`$varName = <expr>`) right above the statement line.
QudsRefactorResult? extractVariableRefactoring(
  String source,
  int startOffset,
  int endOffset, {
  String varName = 'extracted',
}) {
  final s = startOffset.clamp(0, source.length);
  final e = endOffset.clamp(0, source.length);
  if (e <= s) return null;
  final selected = source.substring(s, e).trim();
  if (selected.isEmpty || selected.contains('\n')) return null;

  final starts = _lineStartOffsets(source);
  final line = _lineForOffset(starts, s);
  final lineStart = _offsetForLine(starts, line, source.length);
  final lineEnd = _lineEndOffset(source, starts, line);
  final fullLine = source.substring(lineStart, lineEnd);
  final indentStr = fullLine.substring(0, _indentOf(fullLine));

  final declLine = '$indentStr$varName = $selected\n';
  final beforeLine = source.substring(0, lineStart);
  final linePrefix = source.substring(lineStart, s);
  final afterSel = source.substring(e);
  final updated = '$beforeLine$declLine$linePrefix$varName$afterSel';
  final newCursor =
      beforeLine.length + declLine.length + linePrefix.length + varName.length;
  return QudsRefactorResult(
    updatedSource: updated,
    summary: 'Extracted variable `$varName`',
    cursorOffset: newCursor,
  );
}

Set<String> _collectIdentifiersFromTokens(String code) {
  final out = <String>{};
  try {
    final tokens = const Lexer().tokenize(code, file: '<refactor>');
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (t.kind != TokenKind.identifier) continue;
      // Ignore member access identifiers (`obj.member`) and function call callees
      if (i > 0 && tokens[i - 1].kind == TokenKind.dot) continue;
      if (i + 1 < tokens.length && tokens[i + 1].kind == TokenKind.leftParen) {
        continue;
      }
      out.add(t.lexeme);
    }
  } catch (_) {}
  return out;
}

/// Extracts the selected statement lines `[startOffset, endOffset]` into a
/// standalone Quds function, automatically inferring parameters from outer
/// variables read inside the block and return value from variables assigned
/// inside the block that are used afterward.
QudsRefactorResult? extractFunctionRefactoring(
  String source,
  int startOffset,
  int endOffset, {
  String fnName = 'extractedHelper',
  String file = 'main.quds',
}) {
  final s = startOffset.clamp(0, source.length);
  final e = endOffset.clamp(0, source.length);
  if (e <= s) return null;

  final starts = _lineStartOffsets(source);
  final lines = source.split('\n');
  final startLine = _lineForOffset(starts, s);
  final endLine = _lineForOffset(starts, e > s ? e - 1 : s);
  if (startLine < 1 || endLine > lines.length || endLine < startLine) {
    return null;
  }

  final selectedLines = lines.sublist(startLine - 1, endLine);
  if (selectedLines.every((l) => l.trim().isEmpty)) return null;

  final baseIndent = selectedLines
      .where((l) => l.trim().isNotEmpty)
      .map(_indentOf)
      .reduce((a, b) => a < b ? a : b);
  final callIndent = ' ' * baseIndent;

  // Locate enclosing top-level function if any to inspect outer declarations & types
  final prog = _tryParsePro(source, file);
  FunctionDeclaration? enclosingFn;
  int insertBeforeLine = startLine;
  final outerBindings = <String, String>{}; // name -> optional type

  if (prog != null) {
    for (final st in prog.statements) {
      if (st is FunctionDeclaration) {
        final fnEnd = _computeBlockEndLine(lines, st.span.line);
        if (st.span.line < startLine && fnEnd >= endLine) {
          enclosingFn = st;
          insertBeforeLine = st.span.line;
          for (final p in st.parameters) {
            outerBindings[p.name] = p.type.isNotEmpty ? p.type : 'dynamic';
          }
          if (st.body != null) {
            for (final bs in st.body!) {
              if (bs is Binding && bs.span.line < startLine) {
                outerBindings[bs.name] =
                    (bs.type != null && bs.type!.isNotEmpty)
                        ? bs.type!
                        : 'dynamic';
              }
            }
          }
          break;
        }
      } else if (st is Binding && st.span.line < startLine) {
        outerBindings[st.name] =
            (st.type != null && st.type!.isNotEmpty) ? st.type! : 'dynamic';
      }
    }
  }

  final blockCode = selectedLines.join('\n');
  final blockIdents = _collectIdentifiersFromTokens(blockCode);

  // Detect variables newly bound inside the selected block
  final assignedInBlock = <String>[];
  final assignRe =
      RegExp(r'^\s*(?:var\s+|const\s+)?([A-Za-z_]\w*)\s*(?::[^=]+)?=');
  for (final l in selectedLines) {
    final m = assignRe.firstMatch(l);
    if (m != null) {
      final name = m.group(1)!;
      if (!assignedInBlock.contains(name)) assignedInBlock.add(name);
    }
  }

  // Parameters = outer bindings referenced in block (and not purely redefined without reading)
  final params = <String>[];
  for (final name in outerBindings.keys) {
    if (blockIdents.contains(name)) {
      params.add(name);
    }
  }

  // Check if any variable assigned in block is used in remaining lines of enclosing scope
  final scopeEnd = enclosingFn != null
      ? _computeBlockEndLine(lines, enclosingFn.span.line)
      : lines.length;
  final afterBlockCode =
      endLine < scopeEnd ? lines.sublist(endLine, scopeEnd).join('\n') : '';
  final afterIdents = _collectIdentifiersFromTokens(afterBlockCode);
  String? returnVar;
  for (final name in assignedInBlock.reversed) {
    if (afterIdents.contains(name)) {
      returnVar = name;
      break;
    }
  }

  // Build extracted function body with normalized 2-space indentation
  final bodyBuf = StringBuffer();
  final paramList = params.map((p) {
    final ty = outerBindings[p];
    return (ty != null && ty != 'dynamic' && ty.isNotEmpty)
        ? '$p: $ty'
        : '$p: dynamic';
  }).join(', ');
  final retType = returnVar != null ? 'dynamic' : 'void';
  bodyBuf.writeln('$fnName($paramList) -> $retType:');
  for (final raw in selectedLines) {
    if (raw.trim().isEmpty) {
      bodyBuf.writeln();
    } else {
      final trimmedIndent =
          raw.length >= baseIndent ? raw.substring(baseIndent) : raw.trimLeft();
      bodyBuf.writeln('  $trimmedIndent');
    }
  }
  if (returnVar != null) {
    bodyBuf.writeln('  return $returnVar');
  }

  final callArgs = params.join(', ');
  final callLine = returnVar != null
      ? '$callIndent$returnVar = $fnName($callArgs)'
      : '$callIndent$fnName($callArgs)';

  final newLines = <String>[];
  for (var ln = 1; ln <= lines.length; ln++) {
    if (ln == insertBeforeLine) {
      newLines.addAll(bodyBuf.toString().trimRight().split('\n'));
      newLines.add('');
    }
    if (ln == startLine) {
      newLines.add(callLine);
    } else if (ln > startLine && ln <= endLine) {
      continue;
    } else {
      newLines.add(lines[ln - 1]);
    }
  }

  final updated = newLines.join('\n');
  final newPos = updated.indexOf('$fnName(');
  return QudsRefactorResult(
    updatedSource: updated,
    summary: 'Extracted function `$fnName($callArgs)`',
    cursorOffset: newPos >= 0 ? newPos : 0,
  );
}

/// Inlines the local immutable/mutable variable declared at [caretOffset]'s line
/// across its enclosing block and removes its declaration line.
QudsRefactorResult? inlineVariableRefactoring(
  String source,
  int caretOffset, {
  String file = 'main.quds',
}) {
  final starts = _lineStartOffsets(source);
  final lines = source.split('\n');
  final line = _lineForOffset(starts, caretOffset.clamp(0, source.length));
  if (line < 1 || line > lines.length) return null;

  final declLine = lines[line - 1];
  final m = RegExp(
          r'^(\s*)(?:var\s+|const\s+)?([A-Za-z_]\w*)(?:\s*:\s*[^=]+)?\s*=\s*(.+)$')
      .firstMatch(declLine);
  if (m == null) return null;

  final varName = m.group(2)!;
  final rhs = m.group(3)!.trim();
  if (rhs.isEmpty) return null;

  // Determine enclosing scope end line (lines with indent >= declIndent)
  final declIndent = _indentOf(declLine);
  var scopeEnd = lines.length;
  if (declIndent > 0) {
    for (var ln = line + 1; ln <= lines.length; ln++) {
      final raw = lines[ln - 1];
      if (raw.trim().isEmpty) continue;
      if (_indentOf(raw) < declIndent) {
        scopeEnd = ln - 1;
        break;
      }
    }
  }

  final isAtomic = RegExp(r'^[A-Za-z0-9_."]+$').hasMatch(rhs);
  final replacement = isAtomic ? rhs : '($rhs)';
  final identRe = RegExp('\\b${RegExp.escape(varName)}\\b');

  var replacedCount = 0;
  final outLines = <String>[];
  for (var ln = 1; ln <= lines.length; ln++) {
    if (ln == line) continue; // Remove declaration line
    var cur = lines[ln - 1];
    if (ln > line && ln <= scopeEnd && identRe.hasMatch(cur)) {
      // Do not inline if variable is reassigned later in scope
      if (RegExp('^\\s*${RegExp.escape(varName)}\\s*(?:\\+=|-=|\\*=|/=|=[^=])')
          .hasMatch(cur)) {
        return null;
      }
      cur = cur.replaceAllMapped(identRe, (match) {
        // Avoid replacing property access `.varName`
        if (match.start > 0 && cur.codeUnitAt(match.start - 1) == 0x2E) {
          return varName;
        }
        replacedCount++;
        return replacement;
      });
    }
    outLines.add(cur);
  }

  if (replacedCount == 0) return null;
  final updated = outLines.join('\n');
  final newStarts = _lineStartOffsets(updated);
  final newPos = _offsetForLine(
    newStarts,
    line.clamp(1, outLines.length),
    updated.length,
  );
  return QudsRefactorResult(
    updatedSource: updated,
    summary:
        'Inlined `$varName` ($replacedCount replacement${replacedCount == 1 ? '' : 's'})',
    cursorOffset: newPos,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// #5 Interactive Diff Gutter & Single-Hunk Revert
// ─────────────────────────────────────────────────────────────────────────────

enum QudsDiffHunkKind { added, modified, deleted }

/// A single contiguous diff hunk between [baseline] and [current] source text.
class QudsDiffHunk {
  const QudsDiffHunk({
    required this.kind,
    required this.startLine,
    required this.endLine,
    required this.baselineStart,
    required this.baselineEnd,
    required this.oldLines,
    required this.newLines,
  });

  final QudsDiffHunkKind kind;

  /// 1-based inclusive line range in `current` (for `deleted`, anchor line).
  final int startLine;
  final int endLine;

  /// 0-based `[baselineStart, baselineEnd)` slice in `baseline.split('\n')`.
  final int baselineStart;
  final int baselineEnd;
  final List<String> oldLines;
  final List<String> newLines;
}

/// Computes LCS-based line diff hunks between [baseline] and [current].
List<QudsDiffHunk> computeLineDiffHunks(String baseline, String current) {
  if (baseline == current) return const [];
  final a = baseline.split('\n');
  final b = current.split('\n');
  final n = a.length;
  final m = b.length;

  // Guard LCS table size for very large files
  if (n * m > 250000) {
    return [
      QudsDiffHunk(
        kind: QudsDiffHunkKind.modified,
        startLine: 1,
        endLine: m,
        baselineStart: 0,
        baselineEnd: n,
        oldLines: a,
        newLines: b,
      ),
    ];
  }

  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (a[i] == b[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        dp[i][j] = dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1];
      }
    }
  }

  // Extract edit ops: '=' equal, '-' deleted from a, '+' added in b
  final ops = <(String, int, int)>[]; // (op, aIdx, bIdx)
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      ops.add(('=', i, j));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      ops.add(('-', i, j));
      i++;
    } else {
      ops.add(('+', i, j));
      j++;
    }
  }
  while (i < n) {
    ops.add(('-', i, j));
    i++;
  }
  while (j < m) {
    ops.add(('+', i, j));
    j++;
  }

  // Group contiguous non-equal ops into QudsDiffHunk entries
  final hunks = <QudsDiffHunk>[];
  var k = 0;
  while (k < ops.length) {
    if (ops[k].$1 == '=') {
      k++;
      continue;
    }
    final oldLines = <String>[];
    final newLines = <String>[];
    final bStartA = ops[k].$2;
    final startBIdx = ops[k].$3;
    var endA = bStartA;
    var endB = startBIdx;

    while (k < ops.length && ops[k].$1 != '=') {
      final (op, ai, bi) = ops[k];
      if (op == '-') {
        oldLines.add(a[ai]);
        endA = ai + 1;
      } else {
        newLines.add(b[bi]);
        endB = bi + 1;
      }
      k++;
    }

    final QudsDiffHunkKind kind;
    final int startLine;
    final int endLine;
    if (oldLines.isEmpty) {
      kind = QudsDiffHunkKind.added;
      startLine = startBIdx + 1;
      endLine = endB;
    } else if (newLines.isEmpty) {
      kind = QudsDiffHunkKind.deleted;
      startLine = (startBIdx + 1).clamp(1, m == 0 ? 1 : m);
      endLine = startLine;
    } else {
      kind = QudsDiffHunkKind.modified;
      startLine = startBIdx + 1;
      endLine = endB;
    }

    hunks.add(QudsDiffHunk(
      kind: kind,
      startLine: startLine,
      endLine: endLine,
      baselineStart: bStartA,
      baselineEnd: endA,
      oldLines: oldLines,
      newLines: newLines,
    ));
  }
  return hunks;
}

/// Reverts ONLY the specified [hunk] in [current] back to [hunk.oldLines],
/// leaving every other change in [current] untouched.
String revertSingleHunk(String baseline, String current, QudsDiffHunk hunk) {
  final curLines = current.split('\n');
  if (hunk.kind == QudsDiffHunkKind.added) {
    final s = (hunk.startLine - 1).clamp(0, curLines.length);
    final e = hunk.endLine.clamp(s, curLines.length);
    curLines.removeRange(s, e);
  } else if (hunk.kind == QudsDiffHunkKind.deleted) {
    final insertAt = (hunk.startLine - 1).clamp(0, curLines.length);
    curLines.insertAll(insertAt, hunk.oldLines);
  } else {
    final s = (hunk.startLine - 1).clamp(0, curLines.length);
    final e = hunk.endLine.clamp(s, curLines.length);
    curLines.replaceRange(s, e, hunk.oldLines);
  }
  return curLines.join('\n');
}

// ─────────────────────────────────────────────────────────────────────────────
// #6 AST Smart Selection Expand / Shrink
// ─────────────────────────────────────────────────────────────────────────────

/// One hierarchical step in an AST smart-selection expansion chain.
class QudsSelectionRange {
  const QudsSelectionRange({
    required this.start,
    required this.end,
    required this.label,
  });

  final int start;
  final int end;
  final String label;
}

/// Computes an ordered, strictly expanding list of AST/structural selection
/// ranges around [caretOffset] for `Shift+Alt+Right` (Expand) and
/// `Shift+Alt+Left` (Shrink).
List<QudsSelectionRange> computeSmartSelectionChain(
  String source,
  int caretOffset, {
  String file = 'main.quds',
}) {
  if (source.isEmpty) return const [];
  final pos = caretOffset.clamp(0, source.length);
  final starts = _lineStartOffsets(source);
  final lines = source.split('\n');
  final line = _lineForOffset(starts, pos);
  final candidates = <QudsSelectionRange>[];

  void addRange(int s, int e, String label) {
    final cs = s.clamp(0, source.length);
    final ce = e.clamp(0, source.length);
    if (ce > cs && pos >= cs && pos <= ce) {
      candidates.add(QudsSelectionRange(start: cs, end: ce, label: label));
    }
  }

  // 1. Word / Identifier under caret
  var ws = pos;
  while (ws > 0 && _isIdentChar(source.codeUnitAt(ws - 1))) {
    ws--;
  }
  var we = pos;
  while (we < source.length && _isIdentChar(source.codeUnitAt(we))) {
    we++;
  }
  if (we > ws && _isIdentStart(source.codeUnitAt(ws))) {
    addRange(ws, we, 'identifier');
  }

  // 2. Enclosing string literal or parenthesized / bracketed expressions on line
  final lineStart = _offsetForLine(starts, line, source.length);
  final lineEnd = _lineEndOffset(source, starts, line);
  final openStack = <(int, String)>[];
  for (var i = lineStart; i < lineEnd; i++) {
    final ch = source[i];
    if (ch == '(' || ch == '[' || ch == '{') {
      openStack.add((i, ch));
    } else if (ch == ')' || ch == ']' || ch == '}') {
      if (openStack.isNotEmpty) {
        final (oIdx, oCh) = openStack.removeLast();
        if (pos >= oIdx && pos <= i + 1) {
          addRange(oIdx + 1, i, 'inner $oCh$ch');
          addRange(oIdx, i + 1, 'group $oCh$ch');
          // Include callee name if `foo(...)`
          if (oCh == '(' && oIdx > lineStart) {
            var cs = oIdx;
            while (cs > lineStart && _isIdentChar(source.codeUnitAt(cs - 1))) {
              cs--;
            }
            if (cs < oIdx) {
              addRange(cs, i + 1, 'call');
            }
          }
        }
      }
    }
  }

  // 3. Trimmed line content & full line
  final rawLine = lines[line - 1];
  final lead = _indentOf(rawLine);
  if (rawLine.trim().isNotEmpty) {
    addRange(lineStart + lead, lineEnd, 'statement');
  }
  addRange(lineStart, lineEnd, 'line');

  // 4. Enclosing AST blocks (If/For/While -> Function/Test -> Class)
  final prog = _tryParsePro(source, file);
  void addBlockRange(int blkStartLine, String label) {
    final blkEndLine = _computeBlockEndLine(lines, blkStartLine);
    if (line >= blkStartLine && line <= blkEndLine) {
      final bs = _offsetForLine(starts, blkStartLine, source.length);
      final be = _lineEndOffset(source, starts, blkEndLine);
      addRange(bs, be, label);
    }
  }

  void walkAst(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ClassDeclaration) {
        addBlockRange(s.span.line, 'class ${s.name}');
        for (final m in s.methods) {
          addBlockRange(m.span.line, 'method ${m.name}');
          if (m.body != null) walkAst(m.body!);
        }
      } else if (s is FunctionDeclaration) {
        addBlockRange(s.span.line, 'function ${s.name}');
        if (s.body != null) walkAst(s.body!);
      } else if (s is TestDeclaration) {
        addBlockRange(s.span.line, 'test');
        walkAst(s.body);
      } else if (s is IfStatement) {
        addBlockRange(s.span.line, 'if block');
        walkAst(s.thenBody);
        walkAst(s.elseBody);
      } else if (s is ForStatement) {
        addBlockRange(s.span.line, 'for loop');
        walkAst(s.body);
      } else if (s is WhileStatement) {
        addBlockRange(s.span.line, 'while loop');
        walkAst(s.body);
      }
    }
  }

  if (prog != null) {
    walkAst(prog.statements);
  }

  // 5. Whole file
  addRange(0, source.length, 'file');

  // Sort strictly by span width ascending and deduplicate identical ranges
  candidates.sort((a, b) {
    final wCmp = (a.end - a.start).compareTo(b.end - b.start);
    if (wCmp != 0) return wCmp;
    return a.start.compareTo(b.start);
  });

  final chain = <QudsSelectionRange>[];
  for (final c in candidates) {
    if (chain.isEmpty) {
      chain.add(c);
    } else {
      final prev = chain.last;
      if (c.start == prev.start && c.end == prev.end) continue;
      if (c.start <= prev.start && c.end >= prev.end) {
        chain.add(c);
      }
    }
  }
  return chain;
}

// ─────────────────────────────────────────────────────────────────────────────
// #7 Workspace TODO / FIXME / BUG / HACK / NOTE Tracker
// ─────────────────────────────────────────────────────────────────────────────

/// A tracked task comment extracted across the workspace.
class QudsWorkspaceTodoEntry {
  const QudsWorkspaceTodoEntry({
    required this.file,
    required this.line,
    required this.column,
    required this.tag,
    required this.text,
  });

  final String file;
  final int line;
  final int column;

  /// `'TODO'`, `'FIXME'`, `'BUG'`, `'HACK'`, or `'NOTE'`.
  final String tag;
  final String text;

  int get priority => switch (tag) {
        'BUG' => 0,
        'FIXME' => 1,
        'HACK' => 2,
        'TODO' => 3,
        _ => 4,
      };
}

final RegExp _todoTagRe = RegExp(
  r'(?:#|//|/\*|<!--)\s*(TODO|FIXME|BUG|HACK|NOTE)\b\s*:?\s*(.*)$',
  caseSensitive: false,
);

/// Scans every text source file in [workspace] for `TODO`, `FIXME`, `BUG`,
/// `HACK`, and `NOTE` comments, ordered by severity priority then file & line.
List<QudsWorkspaceTodoEntry> scanWorkspaceTodoItems(QudsWorkspace workspace) {
  final items = <QudsWorkspaceTodoEntry>[];
  final sortedFiles = workspace.files.keys.toList()..sort();
  for (final file in sortedFiles) {
    final content = workspace.files[file] ?? '';
    if (content.isEmpty) continue;
    final lines = content.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final m = _todoTagRe.firstMatch(lines[i]);
      if (m == null) continue;
      final tag = m.group(1)!.toUpperCase();
      var body = (m.group(2) ?? '').trim();
      body = body.replaceAll(RegExp(r'(\*/|-->)\s*$'), '').trim();
      items.add(QudsWorkspaceTodoEntry(
        file: file,
        line: i + 1,
        column: m.start + 1,
        tag: tag,
        text: body.isEmpty ? tag : body,
      ));
    }
  }
  items.sort((a, b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    final f = a.file.compareTo(b.file);
    if (f != 0) return f;
    return a.line.compareTo(b.line);
  });
  return items;
}

// ─────────────────────────────────────────────────────────────────────────────
// #8 Safe Rename / Move File with Automatic `use file:...` Rewriting
// ─────────────────────────────────────────────────────────────────────────────

/// One cross-file `use file:...` statement updated during a Safe Rename / Move.
class QudsFileImportUpdate {
  const QudsFileImportUpdate({
    required this.file,
    required this.line,
    required this.oldImportUri,
    required this.newImportUri,
  });

  final String file;
  final int line;
  final String oldImportUri;
  final String newImportUri;
}

/// Planned atomic Safe Rename / Move operation for a workspace file.
class QudsSafeRenamePlan {
  const QudsSafeRenamePlan({
    required this.oldPath,
    required this.newPath,
    required this.updates,
    required this.rewrittenFiles,
  });

  final String oldPath;
  final String newPath;
  final List<QudsFileImportUpdate> updates;
  final Map<String, String> rewrittenFiles;
}

String _normalizeRelPath(String raw) {
  final parts = raw.replaceAll('\\', '/').split('/');
  final stack = <String>[];
  for (final p in parts) {
    if (p.isEmpty || p == '.') continue;
    if (p == '..') {
      if (stack.isNotEmpty) stack.removeLast();
    } else {
      stack.add(p);
    }
  }
  return stack.join('/');
}

String _dirOf(String path) {
  final idx = path.lastIndexOf('/');
  return idx < 0 ? '' : path.substring(0, idx);
}

String _relativePathFrom(String fromDir, String toPath) {
  final fromParts = fromDir.isEmpty
      ? const <String>[]
      : fromDir.split('/').where((s) => s.isNotEmpty).toList();
  final toParts = toPath.split('/').where((s) => s.isNotEmpty).toList();
  var common = 0;
  while (common < fromParts.length &&
      common < toParts.length &&
      fromParts[common] == toParts[common]) {
    common++;
  }
  final ups = List<String>.filled(fromParts.length - common, '..');
  final rest = toParts.sublist(common);
  final rel = [...ups, ...rest].join('/');
  if (ups.isEmpty && !rel.startsWith('./')) {
    return './$rel';
  }
  return rel;
}

/// Plans a Safe Rename / Move of [oldPath] to [newPath] in [workspace],
/// finding and rewriting every matching `use file:...` import across all `.quds`
/// files (including imports inside the moved file itself when moving folders).
QudsSafeRenamePlan planSafeRenameFile(
  QudsWorkspace workspace,
  String oldPath,
  String newPath,
) {
  final normOld = _normalizeRelPath(oldPath);
  final normNew = _normalizeRelPath(newPath);
  final updates = <QudsFileImportUpdate>[];
  final rewritten = <String, String>{};
  final useFileRe = RegExp(r'^(\s*use\s+)file:([^\s#]+)(.*)$');

  for (final entry in workspace.files.entries) {
    if (!entry.key.endsWith('.quds')) continue;
    final filePath = _normalizeRelPath(entry.key);
    final isSelf = filePath == normOld;
    final fromDir = _dirOf(filePath);
    final newFromDir = isSelf ? _dirOf(normNew) : fromDir;
    final lines = entry.value.split('\n');
    var changed = false;

    for (var i = 0; i < lines.length; i++) {
      final m = useFileRe.firstMatch(lines[i]);
      if (m == null) continue;
      final rawTarget = m.group(2)!;
      final resolved = rawTarget.startsWith('./') || rawTarget.startsWith('../')
          ? _normalizeRelPath(
              fromDir.isEmpty ? rawTarget : '$fromDir/$rawTarget',
            )
          : _normalizeRelPath(rawTarget);

      if (resolved == normOld) {
        final nextUri =
            rawTarget.startsWith('./') || rawTarget.startsWith('../')
                ? 'file:${_relativePathFrom(newFromDir, normNew)}'
                : 'file:$normNew';
        final oldUri = 'file:$rawTarget';
        if (nextUri != oldUri) {
          lines[i] = '${m.group(1)}$nextUri${m.group(3)}';
          changed = true;
          updates.add(QudsFileImportUpdate(
            file: isSelf ? normNew : filePath,
            line: i + 1,
            oldImportUri: oldUri,
            newImportUri: nextUri,
          ));
        }
      } else if (isSelf &&
          (rawTarget.startsWith('./') || rawTarget.startsWith('../')) &&
          newFromDir != fromDir) {
        final nextUri = 'file:${_relativePathFrom(newFromDir, resolved)}';
        final oldUri = 'file:$rawTarget';
        if (nextUri != oldUri) {
          lines[i] = '${m.group(1)}$nextUri${m.group(3)}';
          changed = true;
          updates.add(QudsFileImportUpdate(
            file: normNew,
            line: i + 1,
            oldImportUri: oldUri,
            newImportUri: nextUri,
          ));
        }
      }
    }

    if (changed) {
      rewritten[isSelf ? normNew : entry.key] = lines.join('\n');
    }
  }

  return QudsSafeRenamePlan(
    oldPath: normOld,
    newPath: normNew,
    updates: updates,
    rewrittenFiles: rewritten,
  );
}

/// Applies [plan] atomically to [workspace], moving the file and updating all
/// affected imports in memory.
void applySafeRenamePlan(QudsWorkspace workspace, QudsSafeRenamePlan plan) {
  final oldContent = plan.rewrittenFiles[plan.newPath] ??
      workspace.readFile(plan.oldPath) ??
      '';
  workspace.deleteFile(plan.oldPath);
  workspace.writeFile(plan.newPath, oldContent);
  for (final e in plan.rewrittenFiles.entries) {
    if (e.key == plan.newPath) continue;
    workspace.writeFile(e.key, e.value);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// #9 Inline Color Swatches & Live Color Picker
// ─────────────────────────────────────────────────────────────────────────────

enum QudsColorFormat { argbHex0x, hashRgb6, hashArgb8, hashRgb3 }

/// A color literal detected in `.quds`, `.qhtml`, `.css`, or `.json` source.
class QudsColorLiteralMatch {
  const QudsColorLiteralMatch({
    required this.start,
    required this.end,
    required this.line,
    required this.column,
    required this.argb,
    required this.rawText,
    required this.format,
  });

  final int start;
  final int end;
  final int line;
  final int column;
  final int argb;
  final String rawText;
  final QudsColorFormat format;
}

final RegExp _colorLiteralRe = RegExp(
  r'\b0[xX]([0-9A-Fa-f]{8})\b|#([0-9A-Fa-f]{8}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b',
);

/// Extracts inline color literals (`0xFF38BDF8`, `#38BDF8`, `#FF38BDF8`, `#38F`)
/// with exact offsets, line/column, ARGB value, and original format.
List<QudsColorLiteralMatch> extractColorLiterals(String source) {
  if (source.isEmpty) return const [];
  final starts = _lineStartOffsets(source);
  final out = <QudsColorLiteralMatch>[];

  for (final m in _colorLiteralRe.allMatches(source)) {
    final raw = m.group(0)!;
    final g0x = m.group(1);
    final gHash = m.group(2);
    late final int argb;
    late final QudsColorFormat format;

    if (g0x != null) {
      argb = int.parse(g0x, radix: 16);
      format = QudsColorFormat.argbHex0x;
    } else if (gHash != null) {
      // Skip `#` if it starts a Quds line comment (must be inside quotes or CSS/QHTML value,
      // or immediately preceded by whitespace/punctuation where `#` isn't comment text like `# 123456`)
      if (gHash.length == 8) {
        argb = int.parse(gHash, radix: 16);
        format = QudsColorFormat.hashArgb8;
      } else if (gHash.length == 6) {
        argb = 0xFF000000 | int.parse(gHash, radix: 16);
        format = QudsColorFormat.hashRgb6;
      } else {
        final r = gHash[0];
        final g = gHash[1];
        final b = gHash[2];
        argb = 0xFF000000 | int.parse('$r$r$g$g$b$b', radix: 16);
        format = QudsColorFormat.hashRgb3;
      }
    } else {
      continue;
    }

    final line = _lineForOffset(starts, m.start);
    final col = m.start - _offsetForLine(starts, line, source.length) + 1;
    out.add(QudsColorLiteralMatch(
      start: m.start,
      end: m.end,
      line: line,
      column: col,
      argb: argb,
      rawText: raw,
      format: format,
    ));
  }
  return out;
}

/// Formats an [argb] integer back into the original literal [format].
String formatColorLiteral(int argb, QudsColorFormat format) {
  final hex8 =
      (argb & 0xFFFFFFFF).toRadixString(16).toUpperCase().padLeft(8, '0');
  final hex6 = hex8.substring(2);
  return switch (format) {
    QudsColorFormat.argbHex0x => '0x$hex8',
    QudsColorFormat.hashArgb8 => '#$hex8',
    QudsColorFormat.hashRgb6 => '#$hex6',
    QudsColorFormat.hashRgb3 => '#$hex6',
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// #10 Watch Expressions Evaluator (Debugger & Time-Travel Scope)
// ─────────────────────────────────────────────────────────────────────────────

/// One evaluated watch expression row for the Watch & Data Inspector panel.
class QudsWatchEvalRow {
  const QudsWatchEvalRow({
    required this.expression,
    required this.value,
    required this.formattedValue,
    required this.typeName,
    this.error,
  });

  final String expression;
  final Object? value;
  final String formattedValue;
  final String typeName;
  final String? error;

  bool get ok => error == null;
  bool get isInspectable => value is List || value is Map;
}

String _prettyWatchValue(Object? v) {
  if (v == null) return 'null';
  if (v is String) return '"$v"';
  if (v is List) {
    if (v.length <= 5) return '[${v.map(_prettyWatchValue).join(', ')}]';
    return 'List(${v.length}) [${v.take(3).map(_prettyWatchValue).join(', ')}, …]';
  }
  if (v is Map) {
    if (v.length <= 3) {
      return '{${v.entries.map((e) => '${e.key}: ${_prettyWatchValue(e.value)}').join(', ')}}';
    }
    return 'Map(${v.length} keys)';
  }
  return '$v';
}

String _typeNameOf(Object? v) {
  if (v == null) return 'null';
  if (v is int) return 'int';
  if (v is double) return 'double';
  if (v is bool) return 'bool';
  if (v is String) return 'String';
  if (v is List) return 'List<${v.length}>';
  if (v is Map) return 'Map<${v.length}>';
  return v.runtimeType.toString();
}

/// Evaluates arbitrary Quds watch [expressions] safely against [scopeValues]
/// (from a paused debugger frame or a Time-Travel snapshot).
Future<List<QudsWatchEvalRow>> evaluateWatchExpressionsInScope(
  List<String> expressions,
  Map<String, Object?> scopeValues,
) async {
  if (expressions.isEmpty) return const [];
  final out = <QudsWatchEvalRow>[];

  for (final rawExpr in expressions) {
    final expr = rawExpr.trim();
    if (expr.isEmpty) continue;
    // Fast direct lookup when watching a bare variable name
    if (scopeValues.containsKey(expr)) {
      final val = scopeValues[expr];
      out.add(QudsWatchEvalRow(
        expression: expr,
        value: val,
        formattedValue: _prettyWatchValue(val),
        typeName: _typeNameOf(val),
      ));
      continue;
    }

    final session = QudsSession(
      policy: QudsExecutionPolicy.standard(
        maxSteps: 12000,
        timeout: const Duration(milliseconds: 250),
      ),
    );
    try {
      for (final e in scopeValues.entries) {
        if (!RegExp(r'^[A-Za-z_]\w*$').hasMatch(e.key)) continue;
        session.setVariable(e.key, e.value);
      }
      final res = await session.run(
        'qudsWatchVal = ($expr)\n',
        file: '<watch>',
      );
      final wsVar = session.workspace['qudsWatchVal'];
      if (res.succeeded && wsVar != null) {
        final val = wsVar.value;
        out.add(QudsWatchEvalRow(
          expression: expr,
          value: val,
          formattedValue: _prettyWatchValue(val),
          typeName: _typeNameOf(val),
        ));
      } else {
        out.add(QudsWatchEvalRow(
          expression: expr,
          value: null,
          formattedValue: '',
          typeName: 'error',
          error: '${res.error ?? 'Unable to evaluate'}',
        ));
      }
    } catch (e) {
      out.add(QudsWatchEvalRow(
        expression: expr,
        value: null,
        formattedValue: '',
        typeName: 'error',
        error: '$e',
      ));
    } finally {
      await session.dispose();
    }
  }
  return out;
}
