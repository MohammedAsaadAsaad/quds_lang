import 'dart:io';

import 'ast.dart';
import 'lexer.dart';
import 'parser.dart';

/// Severity of a Quds lint finding.
enum QudsLintSeverity { info, warning, error }

/// A single diagnostic reported by [lintQudsSource].
class QudsLintDiagnostic {
  const QudsLintDiagnostic({
    required this.rule,
    required this.message,
    required this.file,
    required this.line,
    required this.column,
    this.severity = QudsLintSeverity.warning,
  });

  final String rule;
  final String message;
  final String file;
  final int line;
  final int column;
  final QudsLintSeverity severity;

  @override
  String toString() => '$file:$line:$column: ${severity.name} [$rule] $message';
}

/// Configuration loaded from `quds_lint.yaml` (or defaults).
class QudsLintConfig {
  const QudsLintConfig({
    this.enabledRules = defaultEnabledRules,
    this.maxLineLength = 100,
    this.strict = false,
  });

  static const Set<String> defaultEnabledRules = {
    'unused_local',
    'unused_import',
    'prefer_immutable',
    'prefer_if_let',
    'prefer_value_class',
    'unreachable_code',
    'avoid_empty_catch',
    'max_line_length',
  };

  static const Set<String> allRules = {
    ...defaultEnabledRules,
    'public_member_docs',
  };

  final Set<String> enabledRules;
  final int maxLineLength;
  final bool strict;

  bool isEnabled(String rule) => enabledRules.contains(rule);

  /// Parses a minimal `quds_lint.yaml` configuration file.
  ///
  /// Supported structure:
  /// ```yaml
  /// strict: true
  /// max_line_length: 100
  /// rules:
  ///   unused_local: true
  ///   public_member_docs: true
  ///   max_line_length: false
  /// ```
  factory QudsLintConfig.fromYaml(String yamlText,
      {bool strictOverride = false}) {
    final enabled = Set<String>.from(defaultEnabledRules);
    var maxLine = 100;
    var strict = strictOverride;
    var inRules = false;

    for (final rawLine in yamlText.split('\n')) {
      final hash = rawLine.indexOf('#');
      final cleaned =
          (hash >= 0 ? rawLine.substring(0, hash) : rawLine).trimRight();
      if (cleaned.trim().isEmpty) continue;
      final indent = cleaned.length - cleaned.trimLeft().length;
      final line = cleaned.trim();
      if (indent == 0) {
        inRules = false;
        if (line == 'rules:') {
          inRules = true;
          continue;
        }
        final colon = line.indexOf(':');
        if (colon < 0) continue;
        final key = line.substring(0, colon).trim();
        final value = line.substring(colon + 1).trim();
        if (key == 'strict' && (value == 'true' || value == 'false')) {
          strict = strictOverride || value == 'true';
        } else if (key == 'max_line_length') {
          final parsed = int.tryParse(value);
          if (parsed != null && parsed > 0) maxLine = parsed;
        }
      } else if (inRules) {
        final colon = line.indexOf(':');
        if (colon < 0) continue;
        final rule = line.substring(0, colon).trim();
        final value = line.substring(colon + 1).trim();
        if (value == 'true') {
          enabled.add(rule);
        } else if (value == 'false') {
          enabled.remove(rule);
        }
      }
    }

    return QudsLintConfig(
      enabledRules: enabled,
      maxLineLength: maxLine,
      strict: strict,
    );
  }

  /// Loads `quds_lint.yaml` from [root] if present; otherwise returns defaults.
  static QudsLintConfig loadFor(Directory root, {bool strictOverride = false}) {
    final file = File('${root.path}${Platform.pathSeparator}quds_lint.yaml');
    if (file.existsSync()) {
      return QudsLintConfig.fromYaml(
        file.readAsStringSync(),
        strictOverride: strictOverride,
      );
    }
    return QudsLintConfig(strict: strictOverride);
  }
}

/// Runs AST + source lint checks over a single Quds file.
List<QudsLintDiagnostic> lintQudsSource(
  String source, {
  String file = '<input>',
  QudsLintConfig config = const QudsLintConfig(),
}) {
  final diagnostics = <QudsLintDiagnostic>[];
  final sev = config.strict ? QudsLintSeverity.error : QudsLintSeverity.warning;

  // 1. Line-length check
  if (config.isEnabled('max_line_length')) {
    final lines = source.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final lineText = lines[i].endsWith('\r')
          ? lines[i].substring(0, lines[i].length - 1)
          : lines[i];
      if (lineText.length > config.maxLineLength) {
        diagnostics.add(
          QudsLintDiagnostic(
            rule: 'max_line_length',
            message:
                'Line length ${lineText.length} exceeds limit ${config.maxLineLength}.',
            file: file,
            line: i + 1,
            column: config.maxLineLength + 1,
            severity: sev,
          ),
        );
      }
    }
  }

  // 2. Parse AST cleanly
  final tokens = const Lexer().tokenize(source, file: file);
  final program = Parser(tokens).parse();

  // 3. Collect all identifier references in the entire program for unused_import
  final allReferencedNames = <String>{};
  _collectReferencedIdsInStatements(program.statements, allReferencedNames);

  if (config.isEnabled('unused_import')) {
    for (final stmt in program.statements) {
      if (stmt is ImportDeclaration && stmt.prefix != null) {
        if (!allReferencedNames.contains(stmt.prefix)) {
          diagnostics.add(
            QudsLintDiagnostic(
              rule: 'unused_import',
              message:
                  'Imported library prefix `${stmt.prefix}` is never used.',
              file: file,
              line: stmt.span.line,
              column: stmt.span.column,
              severity: sev,
            ),
          );
        }
      }
    }
  }

  // 4. Optional public_member_docs check
  if (config.isEnabled('public_member_docs')) {
    for (final stmt in program.statements) {
      if (stmt is FunctionDeclaration &&
          !stmt.name.startsWith('_') &&
          stmt.name != 'main' &&
          (stmt.documentation == null || stmt.documentation!.trim().isEmpty)) {
        diagnostics.add(
          QudsLintDiagnostic(
            rule: 'public_member_docs',
            message:
                'Public function `${stmt.name}` is missing a `///` doc comment.',
            file: file,
            line: stmt.span.line,
            column: stmt.span.column,
            severity: sev,
          ),
        );
      } else if (stmt is ClassDeclaration &&
          !stmt.name.startsWith('_') &&
          (stmt.documentation == null || stmt.documentation!.trim().isEmpty)) {
        diagnostics.add(
          QudsLintDiagnostic(
            rule: 'public_member_docs',
            message:
                'Public class `${stmt.name}` is missing a `///` doc comment.',
            file: file,
            line: stmt.span.line,
            column: stmt.span.column,
            severity: sev,
          ),
        );
      }
    }
  }

  // 5. Block-level checks: unreachable_code, avoid_empty_catch, unused_local, prefer_immutable
  void inspectBlock(List<Statement> stmts, {required bool isTopLevel}) {
    // unreachable_code
    if (config.isEnabled('unreachable_code')) {
      for (var i = 0; i < stmts.length - 1; i++) {
        final s = stmts[i];
        if (s is ReturnStatement ||
            s is ThrowStatement ||
            s is BreakStatement ||
            s is ContinueStatement) {
          final next = stmts[i + 1];
          diagnostics.add(
            QudsLintDiagnostic(
              rule: 'unreachable_code',
              message: 'Statement is unreachable after terminating statement.',
              file: file,
              line: next.span.line,
              column: next.span.column,
              severity: sev,
            ),
          );
          break;
        }
      }
    }

    // Track local declarations & mutations inside non-top-level blocks
    final declared = <String, Binding>{};
    final reassigned = <String>{};
    final referenced = <String>{};

    for (var i = 0; i < stmts.length; i++) {
      final s = stmts[i];
      if (!isTopLevel && s is Binding) {
        _collectReferencedIdsInExpr(s.value, referenced);
        if (s.mode == BindingMode.mutable ||
            (s.mode == BindingMode.inferred &&
                s.operator == '=' &&
                !declared.containsKey(s.name))) {
          if (declared.containsKey(s.name)) {
            reassigned.add(s.name);
          } else {
            declared[s.name] = s;
          }
        } else if (declared.containsKey(s.name)) {
          reassigned.add(s.name);
        }
      } else {
        _collectReferencedIdsInStatement(s, referenced,
            reassignedOut: reassigned);
      }

      // Recurse into nested structures
      switch (s) {
        case FunctionDeclaration(:final body):
          if (body != null) inspectBlock(body, isTopLevel: false);
        case ClassDeclaration(:final methods):
          if (config.isEnabled('prefer_value_class') &&
              s.kind == 'class' &&
              s.superclass == null &&
              s.mixins.isEmpty &&
              s.interfaces.isEmpty &&
              s.modifiers.isEmpty &&
              s.constructors.isEmpty &&
              s.methods.isEmpty &&
              s.fields.isNotEmpty &&
              s.fields.every((f) => !f.mutable && !f.isStatic)) {
            diagnostics.add(
              QudsLintDiagnostic(
                rule: 'prefer_value_class',
                message:
                    'Class `${s.name}` has only immutable fields; prefer `value class ${s.name}` for automatic equality, copyWith, and toString.',
                file: file,
                line: s.span.line,
                column: s.span.column,
                severity: QudsLintSeverity.info,
              ),
            );
          }
          for (final m in methods) {
            if (m.body != null) inspectBlock(m.body!, isTopLevel: false);
          }
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          if (config.isEnabled('prefer_if_let') &&
              condition is BinaryExpression &&
              condition.operator == '!=') {
            MemberAccess? target;
            if (condition.left is MemberAccess &&
                condition.right is Literal &&
                (condition.right as Literal).value == null) {
              target = condition.left as MemberAccess;
            } else if (condition.right is MemberAccess &&
                condition.left is Literal &&
                (condition.left as Literal).value == null) {
              target = condition.right as MemberAccess;
            }
            if (target != null &&
                target.object is Identifier &&
                !declared.containsKey(target.name) &&
                !target.nullAware) {
              diagnostics.add(
                QudsLintDiagnostic(
                  rule: 'prefer_if_let',
                  message:
                      'Prefer `if let ${target.name} = ${(target.object as Identifier).name}.${target.name}:` over manual null check.',
                  file: file,
                  line: s.span.line,
                  column: s.span.column,
                  severity: QudsLintSeverity.info,
                ),
              );
            }
          }
          inspectBlock(thenBody, isTopLevel: false);
          if (elseBody.isNotEmpty) inspectBlock(elseBody, isTopLevel: false);
        case ForStatement(:final body, :final elseBody):
          inspectBlock(body, isTopLevel: false);
          if (elseBody.isNotEmpty) inspectBlock(elseBody, isTopLevel: false);
        case WhileStatement(:final body, :final elseBody):
          inspectBlock(body, isTopLevel: false);
          if (elseBody.isNotEmpty) inspectBlock(elseBody, isTopLevel: false);
        case TryStatement(:final body, :final catches, :final finallyBody):
          inspectBlock(body, isTopLevel: false);
          for (final c in catches) {
            if (config.isEnabled('avoid_empty_catch') && c.body.isEmpty) {
              diagnostics.add(
                QudsLintDiagnostic(
                  rule: 'avoid_empty_catch',
                  message:
                      'Avoid empty catch blocks; handle or log the caught error.',
                  file: file,
                  line: c.span.line,
                  column: c.span.column,
                  severity: sev,
                ),
              );
            }
            inspectBlock(c.body, isTopLevel: false);
          }
          if (finallyBody.isNotEmpty) {
            inspectBlock(finallyBody, isTopLevel: false);
          }
        default:
          break;
      }
    }

    if (!isTopLevel) {
      for (final entry in declared.entries) {
        final name = entry.key;
        final binding = entry.value;
        if (name.startsWith('_')) continue;
        if (config.isEnabled('unused_local') &&
            !referenced.contains(name) &&
            !reassigned.contains(name)) {
          diagnostics.add(
            QudsLintDiagnostic(
              rule: 'unused_local',
              message: 'Local variable `$name` is declared but never read.',
              file: file,
              line: binding.span.line,
              column: binding.span.column,
              severity: sev,
            ),
          );
        } else if (config.isEnabled('prefer_immutable') &&
            binding.mode == BindingMode.mutable &&
            !reassigned.contains(name)) {
          diagnostics.add(
            QudsLintDiagnostic(
              rule: 'prefer_immutable',
              message:
                  'Mutable variable `var $name` is never reassigned; prefer immutable `$name = ...`.',
              file: file,
              line: binding.span.line,
              column: binding.span.column,
              severity: sev,
            ),
          );
        }
      }
    }
  }

  inspectBlock(program.statements, isTopLevel: true);
  return diagnostics;
}

void _collectReferencedIdsInStatements(
  List<Statement> stmts,
  Set<String> out, {
  Set<String>? reassignedOut,
}) {
  for (final s in stmts) {
    _collectReferencedIdsInStatement(s, out, reassignedOut: reassignedOut);
  }
}

void _collectReferencedIdsInStatement(
  Statement s,
  Set<String> out, {
  Set<String>? reassignedOut,
}) {
  switch (s) {
    case ExpressionStatement(:final expression):
      _collectReferencedIdsInExpr(expression, out,
          reassignedOut: reassignedOut);
    case Binding(:final name, :final operator, :final value, :final mode):
      _collectReferencedIdsInExpr(value, out, reassignedOut: reassignedOut);
      if (operator != '=' || mode == BindingMode.inferred) {
        reassignedOut?.add(name);
      }
    case ReturnStatement(:final value):
      if (value != null) {
        _collectReferencedIdsInExpr(value, out, reassignedOut: reassignedOut);
      }
    case ThrowStatement(:final value):
      _collectReferencedIdsInExpr(value, out, reassignedOut: reassignedOut);
    case MemberAssignment(:final object, :final value):
      _collectReferencedIdsInExpr(object, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(value, out, reassignedOut: reassignedOut);
    case IndexAssignment(:final target, :final value):
      _collectReferencedIdsInExpr(target, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(value, out, reassignedOut: reassignedOut);
    case IfStatement(:final condition, :final thenBody, :final elseBody):
      _collectReferencedIdsInExpr(condition, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInStatements(thenBody, out,
          reassignedOut: reassignedOut);
      _collectReferencedIdsInStatements(elseBody, out,
          reassignedOut: reassignedOut);
    case ForStatement(
        :final iterable,
        :final step,
        :final body,
        :final elseBody
      ):
      _collectReferencedIdsInExpr(iterable, out, reassignedOut: reassignedOut);
      if (step != null) {
        _collectReferencedIdsInExpr(step, out, reassignedOut: reassignedOut);
      }
      _collectReferencedIdsInStatements(body, out,
          reassignedOut: reassignedOut);
      _collectReferencedIdsInStatements(elseBody, out,
          reassignedOut: reassignedOut);
    case WhileStatement(:final condition, :final body, :final elseBody):
      _collectReferencedIdsInExpr(condition, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInStatements(body, out,
          reassignedOut: reassignedOut);
      _collectReferencedIdsInStatements(elseBody, out,
          reassignedOut: reassignedOut);
    case TryStatement(:final body, :final catches, :final finallyBody):
      _collectReferencedIdsInStatements(body, out,
          reassignedOut: reassignedOut);
      for (final c in catches) {
        _collectReferencedIdsInStatements(c.body, out,
            reassignedOut: reassignedOut);
      }
      if (finallyBody.isNotEmpty) {
        _collectReferencedIdsInStatements(finallyBody, out,
            reassignedOut: reassignedOut);
      }
    case FunctionDeclaration(:final body, :final expressionBody):
      if (expressionBody != null) {
        _collectReferencedIdsInExpr(expressionBody, out,
            reassignedOut: reassignedOut);
      }
      if (body != null) {
        _collectReferencedIdsInStatements(body, out,
            reassignedOut: reassignedOut);
      }
    case ClassDeclaration(:final fields, :final methods):
      for (final f in fields) {
        if (f.initializer != null) {
          _collectReferencedIdsInExpr(f.initializer!, out,
              reassignedOut: reassignedOut);
        }
      }
      for (final m in methods) {
        _collectReferencedIdsInStatement(m, out, reassignedOut: reassignedOut);
      }
    case TestDeclaration(:final body):
      _collectReferencedIdsInStatements(body, out,
          reassignedOut: reassignedOut);
    default:
      break;
  }
}

void _collectReferencedIdsInExpr(
  Expression e,
  Set<String> out, {
  Set<String>? reassignedOut,
}) {
  switch (e) {
    case Identifier(:final name):
      out.add(name);
    case BinaryExpression(:final left, :final right):
      _collectReferencedIdsInExpr(left, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(right, out, reassignedOut: reassignedOut);
    case UnaryExpression(:final operand):
      _collectReferencedIdsInExpr(operand, out, reassignedOut: reassignedOut);
    case MemberAccess(:final object):
      _collectReferencedIdsInExpr(object, out, reassignedOut: reassignedOut);
    case IndexExpression(:final object, :final index):
      _collectReferencedIdsInExpr(object, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(index, out, reassignedOut: reassignedOut);
    case CallExpression(:final callee, :final arguments):
      _collectReferencedIdsInExpr(callee, out, reassignedOut: reassignedOut);
      for (final a in arguments) {
        _collectReferencedIdsInExpr(a.value, out, reassignedOut: reassignedOut);
      }
    case ListExpression(:final elements):
      for (final el in elements) {
        _collectReferencedIdsInExpr(el, out, reassignedOut: reassignedOut);
      }
    case SetExpression(:final elements):
      for (final el in elements) {
        _collectReferencedIdsInExpr(el, out, reassignedOut: reassignedOut);
      }
    case MapExpression(:final keys, :final values):
      for (final k in keys) {
        _collectReferencedIdsInExpr(k, out, reassignedOut: reassignedOut);
      }
      for (final v in values) {
        _collectReferencedIdsInExpr(v, out, reassignedOut: reassignedOut);
      }
    case RecordExpression(:final fields):
      for (final f in fields) {
        _collectReferencedIdsInExpr(f, out, reassignedOut: reassignedOut);
      }
    case InterpolatedString(:final parts):
      for (final p in parts) {
        _collectReferencedIdsInExpr(p, out, reassignedOut: reassignedOut);
      }
    case Lambda(:final expressionBody, :final body):
      if (expressionBody != null) {
        _collectReferencedIdsInExpr(expressionBody, out,
            reassignedOut: reassignedOut);
      }
      if (body != null) {
        _collectReferencedIdsInStatements(body, out,
            reassignedOut: reassignedOut);
      }
    case IfExpression(:final condition, :final thenValue, :final elseValue):
      _collectReferencedIdsInExpr(condition, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(thenValue, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(elseValue, out, reassignedOut: reassignedOut);
    case RangeExpression(:final start, :final end):
      _collectReferencedIdsInExpr(start, out, reassignedOut: reassignedOut);
      _collectReferencedIdsInExpr(end, out, reassignedOut: reassignedOut);
    case ConversionExpression(:final operand):
      _collectReferencedIdsInExpr(operand, out, reassignedOut: reassignedOut);
    case TypeTestExpression(:final operand):
      _collectReferencedIdsInExpr(operand, out, reassignedOut: reassignedOut);
    case AwaitExpression(:final operand):
      _collectReferencedIdsInExpr(operand, out, reassignedOut: reassignedOut);
    default:
      break;
  }
}
