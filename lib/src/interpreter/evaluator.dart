/// Cooperative AST evaluator for the embedded Quds interpreter.
///
/// Pure Dart (zero `dart:io` imports). Preserves left-to-right, exactly-once
/// evaluation, original `.quds` [SourceSpan] diagnostics, and yields
/// cooperatively so host UIs (Flutter Desktop/Mobile/Web) stay responsive.
library;

import 'dart:async';
import 'dart:core' hide Pattern;
import 'dart:core' as core show Pattern;
import 'dart:math' as math;

import '../ast.dart';
import '../format_spec.dart';
import '../radix_literals.dart';
import '../regex_groups.dart';
import '../source.dart';
import 'bytecode_vm.dart';
import 'dart_stdlib_bridge.dart';
import 'environment.dart';
import 'exceptions.dart';
import 'fn_bytecode_vm.dart';
import 'profiler.dart';
import 'typed_buffers.dart';
import 'values.dart';

/// Hook invoked before executing a statement (used by debugger & policy).

part 'eval/evaluator_state.dart';
part 'eval/statement_eval.dart';
part 'eval/expression_eval.dart';
part 'eval/class_instance_eval.dart';
part 'eval/invocation_and_patterns_eval.dart';
part 'eval/fast_path_and_vm_bridge_eval.dart';

class QudsEvaluator extends _QudsEvaluatorBase
    with
        _StatementEvalMixin,
        _ExpressionEvalMixin,
        _ClassInstanceEvalMixin,
        _InvocationAndPatternsEvalMixin,
        _FastPathAndVmBridgeEvalMixin {
  QudsEvaluator({
    required super.globalEnv,
    required super.onPrint,
    required super.onOutput,
    super.onStepProgress,
    super.onBeforeStatement,
    super.onBeforeCall,
    super.onBeforeCallRequiresCapabilityOnly = false,
    super.checkCapabilitySync,
    super.trackFrameLocals = true,
    super.onImport,
    super.maxSteps,
    super.timeout,
    super.maxCallDepth = 256,
    super.maxCollectionLength,
    super.maxStringLength,
    super.maxHeapBytes,
    super.maxLoopIterations,
    super.yieldEveryNSteps = 2000,
    super.allowMutation = true,
    super.allowAsync = true,
    super.allowClasses = true,
    super.allowExceptions = true,
    super.allowImports = true,
    super.enableTier1Loops = true,
    super.interactiveInputs = const {},
    super.profiler,
  });
}

final Expando<(QudsClass, QudsUserFunction)> _memberMethodIc =
    Expando<(QudsClass, QudsUserFunction)>('quds_member_method_ic');

class _QudsComputedEntry {
  _QudsComputedEntry(this.name, this.expr, this.env);

  final String name;
  final Expression expr;
  final QudsEnvironment env;
}

class _QudsWatchEntry {
  _QudsWatchEntry(this.expr, this.body, this.env, this.lastValue);

  final Expression expr;
  final List<Statement> body;
  final QudsEnvironment env;
  Object? lastValue;
}

class _WhileLoopMeta {
  _WhileLoopMeta({
    required this.usesLoopContext,
    required this.hasExplicitLocalBindings,
    required this.hasClosuresOrLocalFns,
    required this.hasNonLocalJump,
    required this.implicitBindings,
    required this.outerRefs,
    required this.assignedNames,
    required this.listAddTargets,
  });

  final bool usesLoopContext;
  final bool hasExplicitLocalBindings;
  final bool hasClosuresOrLocalFns;
  final bool hasNonLocalJump;
  final Set<String> implicitBindings;
  final List<String> outerRefs;
  final Set<String> assignedNames;
  final Set<String> listAddTargets;
  final Map<String, QudsCompiledLoopKernel?> compiledKernels = {};
}

_WhileLoopMeta _analyzeWhileLoop(WhileStatement stmt) {
  var usesLoopCtx = false;
  var hasExplicitLocals = false;
  var hasClosures = false;
  var hasNonLocalJump = false;
  final explicitLocals = <String>{};
  final implicitBindings = <String>{};
  final refsOrdered = <String>[];
  final refsSeen = <String>{};
  final assignedNames = <String>{};
  final listAddTargets = <String>{};

  void addRef(String name) {
    if (name == r'$') {
      usesLoopCtx = true;
      return;
    }
    if (explicitLocals.contains(name)) return;
    if (refsSeen.add(name)) {
      refsOrdered.add(name);
    }
  }

  void walkExpr(Expression expr) {
    switch (expr) {
      case Identifier(:final name):
        addRef(name);
      case ThisExpression():
        addRef('this');
      case BinaryExpression(:final left, :final right):
        walkExpr(left);
        walkExpr(right);
      case UnaryExpression(:final operand):
        walkExpr(operand);
      case IfExpression(:final condition, :final thenValue, :final elseValue):
        walkExpr(condition);
        walkExpr(thenValue);
        walkExpr(elseValue);
      case IndexExpression(:final object, :final index):
        walkExpr(object);
        walkExpr(index);
      case MemberAccess(:final object):
        walkExpr(object);
      case CallExpression(:final callee, :final arguments):
        if (callee is MemberAccess &&
            callee.name == 'add' &&
            callee.object is Identifier &&
            arguments.length == 1) {
          final targetName = (callee.object as Identifier).name;
          listAddTargets.add(targetName);
          addRef(targetName);
        } else {
          walkExpr(callee);
        }
        for (final a in arguments) {
          walkExpr(a.value);
        }
      case ListExpression(:final elements):
        for (final e in elements) {
          walkExpr(e);
        }
      case SetExpression(:final elements):
        for (final e in elements) {
          walkExpr(e);
        }
      case MapExpression(:final keys, :final values):
        for (var i = 0; i < keys.length; i++) {
          walkExpr(keys[i]);
          walkExpr(values[i]);
        }
      case InterpolatedString(:final parts):
        for (final p in parts) {
          walkExpr(p);
        }
      case TypeApplication(:final callee):
        walkExpr(callee);
      case TypeTestExpression(:final operand):
        walkExpr(operand);
      case ConversionExpression(:final operand):
        walkExpr(operand);
      case RangeExpression(:final start, :final end):
        walkExpr(start);
        walkExpr(end);
      case SpreadElement(:final operand):
        walkExpr(operand);
      case NullAwareElement(:final value):
        walkExpr(value);
      case Lambda():
        hasClosures = true;
      case Literal():
      case DurationLiteral():
      case UnitLiteral():
      case RadixLiteral():
      case DecimalLiteral():
      case RegexLiteral():
        break;
      default:
        // Unknown/complex expression (e.g. match, try, await, collection-for)
        hasClosures = true;
    }
  }

  void walkStmts(List<Statement> stmts) {
    for (final s in stmts) {
      switch (s) {
        case Binding(:final name, :final mode, :final value, :final operator):
          walkExpr(value);
          if (mode != BindingMode.inferred) {
            hasExplicitLocals = true;
            explicitLocals.add(name);
          } else {
            if (operator != '=') {
              assignedNames.add(name);
              addRef(name);
            } else {
              implicitBindings.add(name);
              assignedNames.add(name);
              addRef(name);
            }
          }
        case ExpressionStatement(:final expression):
          walkExpr(expression);
        case IndexAssignment(:final target, :final value):
          walkExpr(target.object);
          walkExpr(target.index);
          walkExpr(value);
        case MemberAssignment(:final object, :final value):
          walkExpr(object);
          walkExpr(value);
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          walkExpr(condition);
          walkStmts(thenBody);
          walkStmts(elseBody);
        case WhenStatement(:final condition, :final body):
          walkExpr(condition);
          walkStmts(body);
        case GuardStatement(:final condition, :final elseBody):
          walkExpr(condition);
          walkStmts(elseBody);
        case WhileStatement(:final condition, :final body, :final elseBody):
          walkExpr(condition);
          walkStmts(body);
          walkStmts(elseBody);
        case ReturnStatement():
          hasNonLocalJump = true;
        case ThrowStatement():
          hasNonLocalJump = true;
        case BreakStatement(:final label):
          if (label != null) hasNonLocalJump = true;
        case ContinueStatement(:final label):
          if (label != null) hasNonLocalJump = true;
        case FunctionDeclaration():
        case DeferStatement():
        case ClassDeclaration():
          hasClosures = true;
        default:
          hasClosures = true;
          hasNonLocalJump = true;
      }
    }
  }

  walkExpr(stmt.condition);
  walkStmts(stmt.body);

  return _WhileLoopMeta(
    usesLoopContext: usesLoopCtx,
    hasExplicitLocalBindings: hasExplicitLocals,
    hasClosuresOrLocalFns: hasClosures,
    hasNonLocalJump: hasNonLocalJump,
    implicitBindings: implicitBindings,
    outerRefs: refsOrdered,
    assignedNames: assignedNames,
    listAddTargets: listAddTargets,
  );
}
