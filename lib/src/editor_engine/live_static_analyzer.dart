/// Pure-Dart live static semantic analyzer for [QudsEditorEngine].
///
/// Detects undefined variables, misspelled identifiers (including inside string
/// interpolations and compound-assignment targets), and local function arity /
/// unknown named-parameter mismatches in real time as the user types, providing
/// exact `.quds` source spans and 1-click Levenshtein Quick Fixes.
///
/// Zero `dart:io` or Flutter dependencies.
library;

import '../ast.dart';
import '../source.dart';
import 'models.dart';

/// Core runtime builtins, typed buffers, core types, and special identifiers
/// always in scope inside Quds programs.
const Set<String> qudsCoreBuiltinIdentifiers = {
  // Quds runtime core builtins (from QudsSession._installCoreBuiltins)
  'print',
  'range',
  'min',
  'max',
  'Ok',
  'Error',
  'present',
  'missing',
  'ConversionError',
  'identical',
  'Exception',
  'ArgumentError',
  'StateError',
  'RangeError',
  'FormatException',
  'UnimplementedError',
  'UnsupportedError',
  'StringBuffer',
  'RegExp',
  'Future',
  'TimeoutException',
  'Duration',
  'DateTime',
  'BigInt',
  'MapEntry',
  // Built-in typed buffers & dart:typed_data views
  'Float32Array',
  'Float64Array',
  'Int32Array',
  'Uint8Array',
  'Float32List',
  'Float64List',
  'Int8List',
  'Uint8List',
  'Uint8ClampedList',
  'Int16List',
  'Uint16List',
  'Int32List',
  'Uint32List',
  'Int64List',
  'Uint64List',
  'ByteData',
  'ByteBuffer',
  'Endian',
  'TypedData',
  // Core types & namespaces
  'int',
  'double',
  'num',
  'bool',
  'String',
  'List',
  'Map',
  'Set',
  'Object',
  'dynamic',
  'void',
  'Never',
  'Null',
  'Symbol',
  'Type',
  'Function',
  'Iterable',
  'Iterator',
  'Stream',
  'Uri',
  'Pattern',
  'Match',
  'StackTrace',
  'Comparable',
  'Stopwatch',
  'Expando',
  'Runes',
  'Record',
  'Enum',
  'Optional',
  'Result',
  'Range',
  'Completer',
  'TypeError',
  'AssertionError',
  'NoSuchMethodError',
  'IndexError',
  // Special language identifiers & annotations
  'true',
  'false',
  'null',
  'this',
  'super',
  '_',
  '\$',
  'it',
  'field',
  'log',
  'override',
  'deprecated',
  'Deprecated',
  'pragma',
};

const Set<String> _testBuiltinIdentifiers = {
  'expect',
  'equals',
  'isTrue',
  'isFalse',
  'isNull',
  'isNotNull',
  'isA',
  'throwsA',
  'throwsException',
  'throwsArgumentError',
  'throwsStateError',
  'throwsRangeError',
  'contains',
  'closeTo',
  'greaterThan',
  'lessThan',
  'greaterThanOrEqualTo',
  'lessThanOrEqualTo',
  'hasLength',
  'isEmpty',
  'isNotEmpty',
  'returnsNormally',
  'same',
  'isNot',
  'anyOf',
  'allOf',
  'startsWith',
  'endsWith',
  'matches',
  'predicate',
  'fail',
  'setUp',
  'tearDown',
  'setUpAll',
  'tearDownAll',
  'group',
  'test',
};

class _LexicalScope {
  _LexicalScope({
    required this.names,
    required this.userNames,
    required this.functions,
    required this.shadowedFns,
    required this.suppressUnknown,
  });

  final Set<String> names;
  final Set<String> userNames;
  final Map<String, List<FunctionDeclaration>> functions;
  final Set<String> shadowedFns;
  final bool suppressUnknown;

  _LexicalScope child({
    bool? suppressUnknown,
    Iterable<String> extraNames = const [],
    Iterable<String> extraUserNames = const [],
    bool shadowExtras = false,
    bool copyFunctions = false,
  }) {
    final nextNames = Set<String>.from(names)..addAll(extraNames);
    final nextUsers = Set<String>.from(userNames)..addAll(extraUserNames);
    final nextShadow = Set<String>.from(shadowedFns);
    if (shadowExtras) {
      nextShadow.addAll(extraNames);
    }
    final nextFns = copyFunctions
        ? <String, List<FunctionDeclaration>>{
            for (final e in functions.entries) e.key: List.of(e.value),
          }
        : functions;
    return _LexicalScope(
      names: nextNames,
      userNames: nextUsers,
      functions: nextFns,
      shadowedFns: nextShadow,
      suppressUnknown: suppressUnknown ?? this.suppressUnknown,
    );
  }

  void bindLocal(String name) {
    if (name.isEmpty || name == '_') return;
    names.add(name);
    userNames.add(name);
    shadowedFns.add(name);
  }
}

/// Runs live undefined-identifier (`E200`) and local function arity / named
/// parameter (`E212`) checks on a parsed list of Quds [statements].
class QudsLiveStaticAnalyzer {
  QudsLiveStaticAnalyzer({
    required this.source,
    required this.lineStarts,
    required this.diagnostics,
    required this.resolveImportExports,
    required this.editDistance,
    this.sessionGlobals = const {},
  });

  final String source;
  final List<int> lineStarts;
  final List<QudsEditorDiagnostic> diagnostics;
  final Set<String>? Function(ImportDeclaration stmt) resolveImportExports;
  final int Function(String a, String b) editDistance;
  final Iterable<String> sessionGlobals;

  final Set<String> _emittedKeys = {};
  final Map<String, ClassDeclaration> _topLevelClasses = {};
  final Set<String> _topLevelBindings = {};

  void analyze(List<Statement> statements) {
    if (statements.isEmpty) return;

    final rootNames = Set<String>.from(qudsCoreBuiltinIdentifiers);
    final userNames = <String>{};
    for (final g in sessionGlobals) {
      rootNames.add(g);
      userNames.add(g);
    }

    var hasOpaqueScope = false;
    final topLevelFunctions = <String, List<FunctionDeclaration>>{};

    for (final stmt in statements) {
      if (stmt is PartDirective && stmt.of) {
        hasOpaqueScope = true;
      } else if (stmt is ImportDeclaration && !stmt.export) {
        if (stmt.prefix != null) {
          rootNames.add(stmt.prefix!);
          userNames.add(stmt.prefix!);
        } else {
          final exports = resolveImportExports(stmt);
          if (exports != null) {
            rootNames.addAll(exports);
            userNames.addAll(exports);
          } else {
            hasOpaqueScope = true;
          }
        }
      } else if (stmt is FunctionDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
        topLevelFunctions.putIfAbsent(stmt.name, () => []).add(stmt);
      } else if (stmt is ClassDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
        if (stmt.kind != 'augment') {
          _topLevelClasses[stmt.name] = stmt;
        }
        if (stmt.kind == 'sealed' || stmt.kind == 'sealedType') {
          for (final c in stmt.cases) {
            rootNames.add(c.name);
            userNames.add(c.name);
          }
        }
      } else if (stmt is AliasDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
      } else if (stmt is AnnotationDeclaration) {
        rootNames.add(stmt.name);
        userNames.add(stmt.name);
      } else if (stmt is ConfigDeclaration) {
        final root = stmt.name.split('.').first;
        rootNames.add(root);
        userNames.add(root);
      } else if (stmt is Binding && stmt.operator == '=') {
        _topLevelBindings.add(stmt.name);
        userNames.add(stmt.name);
      }
    }

    final rootScope = _LexicalScope(
      names: rootNames,
      userNames: userNames,
      functions: topLevelFunctions,
      shadowedFns: <String>{},
      suppressUnknown: hasOpaqueScope,
    );
    _walkBlock(statements, rootScope, isTopLevel: true);
  }

  int _offsetAt(int line, int column) {
    final l = (line - 1).clamp(0, lineStarts.length - 1);
    final c = (column - 1).clamp(0, source.length);
    return (lineStarts[l] + c).clamp(0, source.length);
  }

  String? _findClosest(
    String name,
    Iterable<String> candidates, {
    Set<String>? preferred,
  }) {
    if (name.isEmpty) return null;
    final maxDist = name.length <= 2 ? 1 : 2;
    String? best;
    var bestDist = maxDist + 1;
    var bestPreferred = false;
    for (final c in candidates) {
      if (c.isEmpty || c == '_' || c == '\$' || c == name) continue;
      final d = editDistance(name, c);
      if (d > maxDist) continue;
      final isPref = preferred != null && preferred.contains(c);
      if (d < bestDist || (d == bestDist && isPref && !bestPreferred)) {
        bestDist = d;
        best = c;
        bestPreferred = isPref;
      }
    }
    return best;
  }

  void _reportUndefined(
    String name,
    SourceSpan span,
    _LexicalScope scope, {
    bool isMutationTarget = false,
  }) {
    if (scope.suppressUnknown || name.isEmpty || name == '_') return;
    final start = _offsetAt(span.line, span.column);
    final end = (start + name.length).clamp(start, source.length);
    if (!_emittedKeys.add('E200:$start:$end:$name')) return;

    final closest = _findClosest(
      name,
      scope.names,
      preferred: scope.userNames,
    );
    final fixes = <QudsQuickFix>[];
    String? help;
    if (closest != null) {
      if (start < end && source.substring(start, end) == name) {
        fixes.add(QudsQuickFix(
          title: 'Did you mean `$closest`?',
          edits: [
            QudsTextEdit(
              startOffset: start,
              endOffset: end,
              replacement: closest,
            ),
          ],
        ));
      }
      help = 'Did you mean `$closest`?';
    } else if (isMutationTarget) {
      help = 'Declare `var $name = ...` before updating it.';
    } else {
      help = 'Check the spelling or define `$name` before using it.';
    }

    diagnostics.add(QudsEditorDiagnostic(
      code: 'E200',
      message: 'Undefined name `$name`.',
      severity: QudsDiagnosticSeverity.error,
      line: span.line,
      column: span.column,
      startOffset: start,
      endOffset: end,
      help: help,
      quickFixes: fixes,
    ));
  }

  String _stripTypeArgs(String typeName) {
    final idx = typeName.indexOf('<');
    final base = idx >= 0 ? typeName.substring(0, idx) : typeName;
    return base.endsWith('?') ? base.substring(0, base.length - 1) : base;
  }

  void _collectClassMembers(
    ClassDeclaration cls,
    Set<String> out, {
    required Set<String> visited,
    required void Function() markExternal,
  }) {
    if (!visited.add(cls.name)) return;
    for (final f in cls.fields) {
      out.add(f.name);
    }
    for (final p in cls.properties) {
      out.add(p.name);
    }
    for (final m in cls.methods) {
      out.add(m.name);
    }
    for (final c in cls.cases) {
      out.add(c.name);
    }
    if (cls.superclass != null && cls.superclass!.isNotEmpty) {
      final superDecl =
          _topLevelClasses[_stripTypeArgs(cls.superclass!.trim())];
      if (superDecl != null) {
        _collectClassMembers(
          superDecl,
          out,
          visited: visited,
          markExternal: markExternal,
        );
      } else {
        markExternal();
      }
    }
    for (final mix in cls.mixins) {
      final mixDecl = _topLevelClasses[_stripTypeArgs(mix.trim())];
      if (mixDecl != null) {
        _collectClassMembers(
          mixDecl,
          out,
          visited: visited,
          markExternal: markExternal,
        );
      } else {
        markExternal();
      }
    }
  }

  void _walkPattern(
    Pattern pat,
    _LexicalScope exprScope,
    _LexicalScope bindScope,
  ) {
    switch (pat) {
      case WildcardPattern():
        return;
      case BindingPattern(:final name):
        bindScope.bindLocal(name);
      case TypedPattern(:final name):
        if (name != null) bindScope.bindLocal(name);
      case RestPattern(:final name):
        if (name != null) bindScope.bindLocal(name);
      case LiteralPattern(:final literal):
        _walkExpr(literal, exprScope);
      case RelationalPattern(:final value):
        _walkExpr(value, exprScope);
      case ConstructorPattern(:final fields):
        for (final f in fields) {
          _walkPattern(f, exprScope, bindScope);
        }
      case ListPattern(:final elements):
        for (final e in elements) {
          _walkPattern(e, exprScope, bindScope);
        }
      case MapPattern(:final keys, :final values):
        for (final k in keys) {
          _walkExpr(k, exprScope);
        }
        for (final v in values) {
          _walkPattern(v, exprScope, bindScope);
        }
      case OrPattern(:final left, :final right):
      case AndPattern(:final left, :final right):
        _walkPattern(left, exprScope, bindScope);
        _walkPattern(right, exprScope, bindScope);
      case CastPattern(:final inner):
      case NullCheckPattern(:final inner):
      case NullAssertPattern(:final inner):
        _walkPattern(inner, exprScope, bindScope);
    }
  }

  void _checkCallArity(CallExpression call, _LexicalScope scope) {
    if (call.callee is! Identifier) return;
    final fnName = (call.callee as Identifier).name;
    if (scope.shadowedFns.contains(fnName)) return;
    final overloads = scope.functions[fnName];
    if (overloads == null || overloads.length != 1) return;
    final fn = overloads.first;
    if (fn.parameters.any((p) => p.variadic)) return;
    if (call.arguments.any((a) => a.value is SpreadElement)) return;

    final paramNames = {for (final p in fn.parameters) p.name};
    var posCount = 0;
    var namedCount = 0;
    for (final arg in call.arguments) {
      if (arg.name == null) {
        posCount++;
      } else {
        namedCount++;
        if (!paramNames.contains(arg.name!)) {
          final start = _offsetAt(arg.span.line, arg.span.column);
          final end = (start + arg.name!.length).clamp(start, source.length);
          if (_emittedKeys.add('E212:$start:$end:${arg.name}')) {
            final closest = _findClosest(arg.name!, paramNames);
            final fixes = <QudsQuickFix>[];
            if (closest != null &&
                start < end &&
                source.substring(start, end) == arg.name!) {
              fixes.add(QudsQuickFix(
                title: 'Did you mean `$closest`?',
                edits: [
                  QudsTextEdit(
                    startOffset: start,
                    endOffset: end,
                    replacement: closest,
                  ),
                ],
              ));
            }
            diagnostics.add(QudsEditorDiagnostic(
              code: 'E212',
              message:
                  'Function `$fnName` has no parameter named `${arg.name}`.',
              severity: QudsDiagnosticSeverity.error,
              line: arg.span.line,
              column: arg.span.column,
              startOffset: start,
              endOffset: end,
              help: closest != null
                  ? 'Did you mean `$closest`?'
                  : 'Available parameters: ${fn.parameters.map((p) => p.name).join(', ')}',
              quickFixes: fixes,
            ));
          }
        }
      }
    }

    final minRequired = fn.parameters
        .where((p) =>
            p.defaultValue == null &&
            p.kind != ParameterKind.optionalPositional &&
            p.kind != ParameterKind.optionalNamed &&
            !p.type.startsWith('Optional'))
        .length;
    // Under QUDS-081 unified call syntax, defaulted parameters may be passed
    // positionally or by name; only requiredNamed parameters are named-only.
    final maxPositional = fn.parameters
        .where((p) => p.kind != ParameterKind.requiredNamed)
        .length;
    final totalArgs = posCount + namedCount;

    String? arityMsg;
    if (posCount > maxPositional) {
      arityMsg =
          'Too many positional arguments for `$fnName`: expected at most $maxPositional, got $posCount.';
    } else if (totalArgs > fn.parameters.length) {
      arityMsg =
          'Too many arguments for `$fnName`: expected at most ${fn.parameters.length}, got $totalArgs.';
    } else if (totalArgs < minRequired) {
      arityMsg =
          'Too few arguments for `$fnName`: expected at least $minRequired, got $totalArgs.';
    }

    if (arityMsg != null) {
      final start = _offsetAt(call.span.line, call.span.column);
      final end = (start + fnName.length).clamp(start, source.length);
      if (_emittedKeys.add('E212:$start:$end:$arityMsg')) {
        final sig = fn.parameters
            .map((p) => p.type == '<infer>' ? p.name : '${p.name}: ${p.type}')
            .join(', ');
        diagnostics.add(QudsEditorDiagnostic(
          code: 'E212',
          message: arityMsg,
          severity: QudsDiagnosticSeverity.error,
          line: call.span.line,
          column: call.span.column,
          startOffset: start,
          endOffset: end,
          help: 'Signature: `$fnName($sig)`',
        ));
      }
    }
  }

  void _walkExpr(Expression expr, _LexicalScope scope) {
    switch (expr) {
      case Identifier(:final name, :final span):
        if (!scope.names.contains(name)) {
          _reportUndefined(name, span, scope);
        }
      case AssignExpression(:final name, :final value, :final span):
        _walkExpr(value, scope);
        if (!scope.names.contains(name)) {
          _reportUndefined(name, span, scope, isMutationTarget: true);
        }
      case CallExpression(:final callee, :final arguments):
        _walkExpr(callee, scope);
        for (final a in arguments) {
          _walkExpr(a.value, scope);
        }
        _checkCallArity(expr, scope);
      case InterpolatedString(:final parts):
        for (final p in parts) {
          _walkExpr(p, scope);
        }
      case ShownExpression(:final value):
        _walkExpr(value, scope);
      case UnaryExpression(:final operand):
      case TypeTestExpression(:final operand):
      case ConversionExpression(:final operand):
      case AwaitExpression(:final operand):
      case PropagateExpression(:final operand):
      case SpreadElement(:final operand):
        _walkExpr(operand, scope);
      case BinaryExpression(:final left, :final right):
        _walkExpr(left, scope);
        _walkExpr(right, scope);
      case ChainComparison(:final operands):
        for (final op in operands) {
          _walkExpr(op, scope);
        }
      case ListExpression(:final elements):
      case SetExpression(:final elements):
        for (final e in elements) {
          _walkExpr(e, scope);
        }
      case MapExpression(:final keys, :final values):
        for (var i = 0; i < keys.length; i++) {
          _walkExpr(keys[i], scope);
          _walkExpr(values[i], scope);
        }
      case RecordExpression(:final fields):
        for (final f in fields) {
          _walkExpr(f, scope);
        }
      case RangeExpression(:final start, :final end):
        _walkExpr(start, scope);
        _walkExpr(end, scope);
      case MemberAccess(:final object):
        _walkExpr(object, scope);
      case IndexExpression(:final object, :final index):
        _walkExpr(object, scope);
        _walkExpr(index, scope);
      case SliceExpression(:final object, :final start, :final end):
        _walkExpr(object, scope);
        if (start != null) _walkExpr(start, scope);
        if (end != null) _walkExpr(end, scope);
      case AwaitAllExpression(:final arms):
        for (final a in arms) {
          _walkExpr(a, scope);
        }
      case AwaitIsolateExpression(:final call):
        _walkExpr(call, scope);
      case NullAwareElement(:final value):
        _walkExpr(value, scope);
      case TypeApplication(:final callee):
        _walkExpr(callee, scope);
      case WithExpression(:final receiver, :final values):
        _walkExpr(receiver, scope);
        for (final v in values) {
          _walkExpr(v, scope);
        }
      case DotShorthand(:final arguments):
        if (arguments != null) {
          for (final a in arguments) {
            _walkExpr(a.value, scope);
          }
        }
      case IfExpression(:final condition, :final thenValue, :final elseValue):
        _walkExpr(condition, scope);
        _walkExpr(thenValue, scope);
        _walkExpr(elseValue, scope);
      case TryExpression(:final operand, :final fallback):
        _walkExpr(operand, scope);
        _walkExpr(fallback, scope);
      case Lambda(:final parameters, :final expressionBody, :final body):
        final lamScope = scope.child();
        for (final p in parameters) {
          if (p.defaultValue != null) _walkExpr(p.defaultValue!, lamScope);
          lamScope.bindLocal(p.name);
        }
        if (expressionBody != null) _walkExpr(expressionBody, lamScope);
        if (body != null) _walkBlock(body, lamScope, isTopLevel: false);
      case CaptureExpression(:final names, :final body, :final span):
        for (final n in names) {
          if (!scope.names.contains(n)) _reportUndefined(n, span, scope);
        }
        _walkExpr(body, scope);
      case DoExpression(:final body):
        _walkBlock(body, scope.child(), isTopLevel: false);
      case LoopExpression(:final loop, :final fallback):
        _walkBlock([loop], scope.child(), isTopLevel: false);
        if (fallback != null) _walkExpr(fallback, scope);
      case WhereExpression(:final value, :final bindings):
        final wScope = scope.child();
        _walkBlock(bindings, wScope, isTopLevel: false);
        _walkExpr(value, wScope);
      case MatchExpression(:final value, :final arms):
        _walkExpr(value, scope);
        for (final arm in arms) {
          final armScope = scope.child();
          _walkPattern(arm.pattern, scope, armScope);
          if (arm.guard != null) _walkExpr(arm.guard!, armScope);
          _walkExpr(arm.result, armScope);
        }
      case CollectionIf(
          :final condition,
          :final pattern,
          :final guard,
          :final thenElements,
          :final elseElements,
        ):
        _walkExpr(condition, scope);
        final thenScope = scope.child();
        if (pattern != null) _walkPattern(pattern, scope, thenScope);
        if (guard != null) _walkExpr(guard, thenScope);
        for (final e in thenElements) {
          _walkExpr(e, thenScope);
        }
        for (final e in elseElements) {
          _walkExpr(e, scope);
        }
      case CollectionFor(
          :final name,
          :final index,
          :final iterable,
          :final filter,
          :final body,
        ):
        _walkExpr(iterable, scope);
        final fScope = scope.child();
        fScope.bindLocal(name);
        if (index != null) fScope.bindLocal(index);
        if (filter != null) _walkExpr(filter, fScope);
        for (final e in body) {
          _walkExpr(e, fScope);
        }
      case MapComprehension(
          :final condition,
          :final name,
          :final iterable,
          :final thenMap,
          :final elseMap,
        ):
        if (iterable != null) _walkExpr(iterable, scope);
        final mScope = scope.child();
        if (name != null) mScope.bindLocal(name);
        if (condition != null) _walkExpr(condition, mScope);
        _walkExpr(thenMap, mScope);
        if (elseMap != null) _walkExpr(elseMap, scope);
      case RetryExpression(
          :final attempts,
          :final delay,
          :final backoff,
          :final whenErrorName,
          :final whenCondition,
          :final bodyExpr,
          :final bodyStmts,
        ):
        _walkExpr(attempts, scope);
        if (delay != null) _walkExpr(delay, scope);
        if (backoff != null) _walkExpr(backoff, scope);
        if (whenCondition != null) {
          final wScope = scope.child();
          if (whenErrorName != null) wScope.bindLocal(whenErrorName);
          _walkExpr(whenCondition, wScope);
        }
        if (bodyExpr != null) _walkExpr(bodyExpr, scope);
        if (bodyStmts != null) {
          _walkBlock(bodyStmts, scope.child(), isTopLevel: false);
        }
      case TimeoutExpression(
          :final duration,
          :final bodyExpr,
          :final bodyStmts,
          :final fallbackExpr,
          :final fallbackStmts,
        ):
        _walkExpr(duration, scope);
        if (bodyExpr != null) _walkExpr(bodyExpr, scope);
        if (bodyStmts != null) {
          _walkBlock(bodyStmts, scope.child(), isTopLevel: false);
        }
        if (fallbackExpr != null) _walkExpr(fallbackExpr, scope);
        if (fallbackStmts != null) {
          _walkBlock(fallbackStmts, scope.child(), isTopLevel: false);
        }
      case Literal():
      case DurationLiteral():
      case ThisExpression():
      case NameofExpression():
      case SymbolExpression():
        return;
    }
  }

  void _checkFunctionBody(
    FunctionDeclaration fn,
    _LexicalScope enclosing, {
    required bool includeTopLevelBindings,
  }) {
    for (final note in fn.annotations) {
      for (final arg in note.arguments) {
        _walkExpr(arg.value, enclosing);
      }
    }
    final fnScope = enclosing.child(
      extraNames: [
        if (includeTopLevelBindings) ..._topLevelBindings,
        for (final tp in fn.typeParameters) tp.name,
      ],
      extraUserNames: includeTopLevelBindings ? _topLevelBindings : const [],
    );
    for (final p in fn.parameters) {
      if (p.defaultValue != null) _walkExpr(p.defaultValue!, fnScope);
      fnScope.bindLocal(p.name);
    }
    if (fn.expressionBody != null) _walkExpr(fn.expressionBody!, fnScope);
    if (fn.body != null) _walkBlock(fn.body!, fnScope, isTopLevel: false);
  }

  void _walkBlock(
    List<Statement> stmts,
    _LexicalScope outerScope, {
    required bool isTopLevel,
  }) {
    final scope = isTopLevel
        ? outerScope
        : _LexicalScope(
            names: outerScope.names,
            userNames: outerScope.userNames,
            functions: {
              for (final e in outerScope.functions.entries)
                e.key: List.of(e.value),
            },
            shadowedFns: outerScope.shadowedFns,
            suppressUnknown: outerScope.suppressUnknown,
          );

    if (!isTopLevel) {
      for (final s in stmts) {
        if (s is FunctionDeclaration) {
          scope.names.add(s.name);
          scope.userNames.add(s.name);
          final existing = outerScope.functions.containsKey(s.name)
              ? const <FunctionDeclaration>[]
              : (scope.functions[s.name] ?? const <FunctionDeclaration>[]);
          scope.functions[s.name] = [...existing, s];
          scope.shadowedFns.remove(s.name);
        } else if (s is ClassDeclaration) {
          scope.names.add(s.name);
          scope.userNames.add(s.name);
          if (s.kind == 'sealed' || s.kind == 'sealedType') {
            for (final c in s.cases) {
              scope.names.add(c.name);
              scope.userNames.add(c.name);
            }
          }
        } else if (s is AliasDeclaration) {
          scope.names.add(s.name);
          scope.userNames.add(s.name);
        }
      }
    }

    for (final stmt in stmts) {
      switch (stmt) {
        case Binding(:final name, :final operator, :final value, :final span):
          if (operator == '=' && value is Lambda) {
            final recScope = scope.child(
              extraNames: [name],
              extraUserNames: [name],
              shadowExtras: true,
            );
            _walkExpr(value, recScope);
          } else {
            _walkExpr(value, scope);
          }
          if (operator != '=') {
            if (!scope.names.contains(name)) {
              _reportUndefined(name, span, scope, isMutationTarget: true);
            }
          } else {
            scope.bindLocal(name);
          }
        case ParallelAssignment(:final targets, :final values):
          for (final v in values) {
            _walkExpr(v, scope);
          }
          for (final t in targets) {
            _walkPattern(t, scope, scope);
          }
        case DestructureStatement(
            :final pattern,
            :final value,
            :final elseBody
          ):
          _walkExpr(value, scope);
          if (elseBody != null) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
          _walkPattern(pattern, scope, scope);
        case ExpressionStatement(:final expression):
          _walkExpr(expression, scope);
        case ReturnStatement(:final value):
          if (value != null) _walkExpr(value, scope);
        case ResultStatement(:final value):
        case ThrowStatement(:final value):
        case YieldStatement(:final value):
          _walkExpr(value, scope);
        case DeferStatement(:final expression):
          _walkExpr(expression, scope);
        case RequireStatement(:final condition, :final message):
          _walkExpr(condition, scope);
          if (message != null) _walkExpr(message, scope);
        case RaiseStatement(:final name, :final arguments, :final span):
          if (!scope.names.contains(name)) {
            _reportUndefined(name, span, scope);
          }
          for (final a in arguments) {
            _walkExpr(a.value, scope);
          }
        case IndexAssignment(:final target, :final value):
          _walkExpr(target, scope);
          _walkExpr(value, scope);
        case MemberAssignment(:final object, :final value):
          _walkExpr(object, scope);
          _walkExpr(value, scope);
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          _walkExpr(condition, scope);
          _walkBlock(thenBody, scope.child(), isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case IfLetStatement(
            :final name,
            :final value,
            :final thenBody,
            :final elseBody,
          ):
          _walkExpr(value, scope);
          final thenScope = scope.child()..bindLocal(name);
          _walkBlock(thenBody, thenScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case IfCaseStatement(
            :final scrutinee,
            :final pattern,
            :final guard,
            :final body,
            :final elseBody,
          ):
          _walkExpr(scrutinee, scope);
          final caseScope = scope.child();
          _walkPattern(pattern, scope, caseScope);
          if (guard != null) _walkExpr(guard, caseScope);
          _walkBlock(body, caseScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case GuardStatement(:final condition, :final elseBody):
          _walkExpr(condition, scope);
          _walkBlock(elseBody, scope.child(), isTopLevel: false);
        case GuardedStatement(
            :final statement,
            :final condition,
            :final letName,
            :final pattern,
            :final alternate,
          ):
          _walkExpr(condition, scope);
          final gScope = scope.child();
          if (letName != null) gScope.bindLocal(letName);
          if (pattern != null) _walkPattern(pattern, scope, gScope);
          _walkBlock([statement], gScope, isTopLevel: false);
          if (alternate != null) _walkExpr(alternate, scope);
        case WhenStatement(:final condition, :final body):
          _walkExpr(condition, scope);
          _walkBlock(body, scope.child(), isTopLevel: false);
        case ForStatement(
            :final name,
            :final index,
            :final iterable,
            :final step,
            :final body,
            :final elseBody,
          ):
          _walkExpr(iterable, scope);
          if (step != null) _walkExpr(step, scope);
          final loopScope = scope.child(extraNames: const ['\$'])
            ..bindLocal(name);
          if (index != null) loopScope.bindLocal(index);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case CForStatement(
            :final init,
            :final condition,
            :final step,
            :final body,
            :final elseBody,
          ):
          final loopScope = scope.child(extraNames: const ['\$']);
          _walkBlock([init], loopScope, isTopLevel: false);
          _walkExpr(condition, loopScope);
          if (step != null) _walkExpr(step, loopScope);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case WhileStatement(
            :final condition,
            :final letName,
            :final pattern,
            :final body,
            :final elseBody,
          ):
          _walkExpr(condition, scope);
          final loopScope = scope.child(extraNames: const ['\$']);
          if (letName != null) loopScope.bindLocal(letName);
          if (pattern != null) _walkPattern(pattern, scope, loopScope);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case RepeatStatement(
            :final count,
            :final body,
            :final condition,
            :final elseBody,
          ):
          if (count != null) _walkExpr(count, scope);
          final loopScope = scope.child(extraNames: const ['\$']);
          _walkBlock(body, loopScope, isTopLevel: false);
          if (condition != null) _walkExpr(condition, loopScope);
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
        case UsingStatement(
            :final name,
            :final value,
            :final body,
            :final scoped
          ):
          _walkExpr(value, scope);
          if (scoped) scope.bindLocal(name);
          if (body.isNotEmpty) {
            final uScope = scope.child()..bindLocal(name);
            _walkBlock(body, uScope, isTopLevel: false);
          }
        case LockStatement(:final mutex, :final body):
          _walkExpr(mutex, scope);
          _walkBlock(body, scope.child(), isTopLevel: false);
        case WatchStatement(:final value, :final body):
          _walkExpr(value, scope);
          _walkBlock(body, scope.child(), isTopLevel: false);
        case BatchStatement(:final body):
        case OnceStatement(:final body):
          _walkBlock(body, scope.child(), isTopLevel: false);
        case LabelStatement(:final statement):
          _walkBlock([statement], scope, isTopLevel: false);
        case TryStatement(
            :final body,
            :final catches,
            :final elseBody,
            :final finallyBody,
          ):
          _walkBlock(body, scope.child(), isTopLevel: false);
          for (final c in catches) {
            final cScope = scope.child();
            if (c.name.isNotEmpty) cScope.bindLocal(c.name);
            if (c.trace != null && c.trace!.isNotEmpty) {
              cScope.bindLocal(c.trace!);
            }
            _walkBlock(c.body, cScope, isTopLevel: false);
          }
          if (elseBody.isNotEmpty) {
            _walkBlock(elseBody, scope.child(), isTopLevel: false);
          }
          if (finallyBody.isNotEmpty) {
            _walkBlock(finallyBody, scope.child(), isTopLevel: false);
          }
        case MatchStatement(:final value, :final arms):
          _walkExpr(value, scope);
          for (final arm in arms) {
            final armScope = scope.child();
            _walkPattern(arm.pattern, scope, armScope);
            if (arm.guard != null) _walkExpr(arm.guard!, armScope);
            _walkBlock(arm.body, armScope, isTopLevel: false);
          }
        case FunctionDeclaration():
          _checkFunctionBody(stmt, scope, includeTopLevelBindings: isTopLevel);
        case ClassDeclaration():
          var hasExternalSuper = stmt.kind == 'augment';
          final members = <String>{};
          _collectClassMembers(
            stmt,
            members,
            visited: <String>{},
            markExternal: () => hasExternalSuper = true,
          );
          final clsScope = scope.child(
            suppressUnknown: scope.suppressUnknown || hasExternalSuper,
            extraNames: [
              ..._topLevelBindings,
              ...members,
              for (final tp in stmt.typeParameters) tp.name,
            ],
            extraUserNames: [..._topLevelBindings, ...members],
            shadowExtras: true,
          );
          for (final f in stmt.fields) {
            if (f.initializer != null) _walkExpr(f.initializer!, clsScope);
            if (f.lazyBody != null) {
              _walkBlock(f.lazyBody!, clsScope.child(), isTopLevel: false);
            }
          }
          for (final req in stmt.requirements) {
            _walkExpr(req, clsScope);
          }
          for (final c in stmt.cases) {
            for (final a in c.arguments) {
              _walkExpr(a.value, clsScope);
            }
          }
          for (final ctor in stmt.constructors) {
            final ctorScope = clsScope.child();
            for (final p in ctor.parameters) {
              if (p.defaultValue != null) {
                _walkExpr(p.defaultValue!, ctorScope);
              }
              ctorScope.bindLocal(p.name);
            }
            if (ctor.superCall != null) {
              for (final a in ctor.superCall!.arguments) {
                _walkExpr(a.value, ctorScope);
              }
            }
            if (ctor.expressionBody != null) {
              _walkExpr(ctor.expressionBody!, ctorScope);
            }
            if (ctor.body != null) {
              _walkBlock(ctor.body!, ctorScope, isTopLevel: false);
            }
          }
          for (final prop in stmt.properties) {
            if (prop.getter != null) _walkExpr(prop.getter!, clsScope);
            if (prop.getterBody != null) {
              _walkBlock(prop.getterBody!, clsScope.child(), isTopLevel: false);
            }
            if (prop.setterBody != null) {
              final setScope = clsScope.child();
              if (prop.setter != null && prop.setter!.isNotEmpty) {
                setScope.bindLocal(prop.setter!);
              }
              _walkBlock(prop.setterBody!, setScope, isTopLevel: false);
            }
          }
          for (final m in stmt.methods) {
            _checkFunctionBody(m, clsScope, includeTopLevelBindings: false);
          }
        case ExtensionDeclaration(:final methods, :final properties):
          final extScope = scope.child(
            suppressUnknown: true,
            extraNames: _topLevelBindings,
            extraUserNames: _topLevelBindings,
          );
          for (final prop in properties) {
            if (prop.getter != null) _walkExpr(prop.getter!, extScope);
            if (prop.getterBody != null) {
              _walkBlock(prop.getterBody!, extScope.child(), isTopLevel: false);
            }
            if (prop.setterBody != null) {
              _walkBlock(prop.setterBody!, extScope.child(), isTopLevel: false);
            }
          }
          for (final m in methods) {
            _checkFunctionBody(m, extScope, includeTopLevelBindings: false);
          }
        case TestDeclaration(:final body):
          final testScope = scope.child(extraNames: _testBuiltinIdentifiers);
          _walkBlock(body, testScope, isTopLevel: false);
        case TaskGroupStatement(:final children):
          for (final child in children) {
            if (child is Statement) {
              _walkBlock([child], scope, isTopLevel: false);
            } else if (child is Expression) {
              _walkExpr(child, scope);
            }
          }
        case ConfigDeclaration(:final name, :final value):
          if (value != null) _walkExpr(value, scope);
          final root = name.split('.').first;
          scope.names.add(root);
          scope.userNames.add(root);
        case BreakStatement(:final value):
          if (value != null) _walkExpr(value, scope);
        case ImportDeclaration(:final condition):
          if (condition != null) _walkExpr(condition, scope);
        case ContinueStatement():
        case RethrowStatement():
        case PartDirective():
        case SectionDeclaration():
        case AliasDeclaration():
        case AnnotationDeclaration():
          break;
      }
    }
  }
}
