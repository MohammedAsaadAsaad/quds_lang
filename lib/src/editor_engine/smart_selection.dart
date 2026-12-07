/// AST Smart Selection Expand / Shrink range chain computation (Pure Dart).
library;

import '../ast.dart';
import 'editor_source_utils.dart';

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
  final starts = lineStartOffsets(source);
  final lines = source.split('\n');
  final line = lineForOffset(starts, pos);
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
  while (ws > 0 && isIdentChar(source.codeUnitAt(ws - 1))) {
    ws--;
  }
  var we = pos;
  while (we < source.length && isIdentChar(source.codeUnitAt(we))) {
    we++;
  }
  if (we > ws && isIdentStart(source.codeUnitAt(ws))) {
    addRange(ws, we, 'identifier');
  }

  // 2. Enclosing string literal or parenthesized / bracketed expressions on line
  final lineStart = offsetForLine(starts, line, source.length);
  final lineEnd = lineEndOffset(source, starts, line);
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
            while (cs > lineStart && isIdentChar(source.codeUnitAt(cs - 1))) {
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
  final lead = indentOfLine(rawLine);
  if (rawLine.trim().isNotEmpty) {
    addRange(lineStart + lead, lineEnd, 'statement');
  }
  addRange(lineStart, lineEnd, 'line');

  // 4. Enclosing AST blocks (If/For/While -> Function/Test -> Class)
  final prog = tryParseQudsSource(source, file);
  void addBlockRange(int blkStartLine, String label) {
    final blkEndLine = computeBlockEndLine(lines, blkStartLine);
    if (line >= blkStartLine && line <= blkEndLine) {
      final bs = offsetForLine(starts, blkStartLine, source.length);
      final be = lineEndOffset(source, starts, blkEndLine);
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
