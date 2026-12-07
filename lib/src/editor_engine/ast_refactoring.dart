/// AST-based code refactorings: Extract Variable, Extract Function, Inline Variable.
library;

import '../ast.dart';
import '../lexer.dart';
import 'editor_source_utils.dart';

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

  final starts = lineStartOffsets(source);
  final line = lineForOffset(starts, s);
  final lineStart = offsetForLine(starts, line, source.length);
  final lineEnd = lineEndOffset(source, starts, line);
  final fullLine = source.substring(lineStart, lineEnd);
  final indentStr = fullLine.substring(0, indentOfLine(fullLine));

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

  final starts = lineStartOffsets(source);
  final lines = source.split('\n');
  final startLine = lineForOffset(starts, s);
  final endLine = lineForOffset(starts, e > s ? e - 1 : s);
  if (startLine < 1 || endLine > lines.length || endLine < startLine) {
    return null;
  }

  final selectedLines = lines.sublist(startLine - 1, endLine);
  if (selectedLines.every((l) => l.trim().isEmpty)) return null;

  final baseIndent = selectedLines
      .where((l) => l.trim().isNotEmpty)
      .map(indentOfLine)
      .reduce((a, b) => a < b ? a : b);
  final callIndent = ' ' * baseIndent;

  // Locate enclosing top-level function if any to inspect outer declarations & types
  final prog = tryParseQudsSource(source, file);
  FunctionDeclaration? enclosingFn;
  int insertBeforeLine = startLine;
  final outerBindings = <String, String>{}; // name -> optional type

  if (prog != null) {
    for (final st in prog.statements) {
      if (st is FunctionDeclaration) {
        final fnEnd = computeBlockEndLine(lines, st.span.line);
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
      ? computeBlockEndLine(lines, enclosingFn.span.line)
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
  final starts = lineStartOffsets(source);
  final lines = source.split('\n');
  final line = lineForOffset(starts, caretOffset.clamp(0, source.length));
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
  final declIndent = indentOfLine(declLine);
  var scopeEnd = lines.length;
  if (declIndent > 0) {
    for (var ln = line + 1; ln <= lines.length; ln++) {
      final raw = lines[ln - 1];
      if (raw.trim().isEmpty) continue;
      if (indentOfLine(raw) < declIndent) {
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
  final newStarts = lineStartOffsets(updated);
  final newPos = offsetForLine(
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
