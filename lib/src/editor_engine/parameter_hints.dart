/// AST-backed inline parameter name hints for positional calls (Pure Dart).
library;

import '../ast.dart';
import '../interpreter/workspace.dart';
import 'editor_source_utils.dart';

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
  final prog = tryParseQudsSource(source, file);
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
      if (!entry.key.endsWith('.quds') ||
          entry.key == file ||
          isExternalPackageWorkspacePath(entry.key)) {
        continue;
      }
      final sibling = tryParseQudsSource(entry.value, entry.key);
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
