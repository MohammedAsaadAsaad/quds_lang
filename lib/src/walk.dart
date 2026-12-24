import 'ast.dart';

bool Function(Node node)? _skipWalkChildren;

/// Visits [node] and every node it owns, parents before children.
///
/// [skipChildren] keeps the node itself and leaves its children unvisited.
/// A nested walk keeps the active predicate.
void walkAst(Node node, void Function(Node node) visit,
    {bool Function(Node node)? skipChildren}) {
  final previous = _skipWalkChildren;
  if (skipChildren != null) _skipWalkChildren = skipChildren;
  try {
    visit(node);
    if (_skipWalkChildren != null && _skipWalkChildren!(node)) return;
    switch (node) {
      case Program(:final statements):
        _nodes(statements, visit);
      case FunctionDeclaration(
          :final parameters,
          :final body,
          :final expressionBody,
          :final annotations,
          :final typeParameters,
          :final requires,
          :final ensures,
        ):
        _nodes(parameters, visit);
        _nodes(annotations, visit);
        _nodes(typeParameters, visit);
        _nodes(requires, visit);
        _nodes(ensures, visit);
        _optional(expressionBody, visit);
        _nodes(body, visit);
      case ContractClause(:final condition, :final message):
        visit(condition);
        _optional(message, visit);
      case Metadata(:final arguments):
        _nodes(arguments, visit);
      case Parameter(:final defaultValue):
        _optional(defaultValue, visit);
      case Binding(:final value):
        walkAst(value, visit);
      case IfStatement(:final condition, :final thenBody, :final elseBody):
        walkAst(condition, visit);
        _nodes(thenBody, visit);
        _nodes(elseBody, visit);
      case ForStatement(
          :final iterable,
          :final body,
          :final step,
          :final elseBody
        ):
        walkAst(iterable, visit);
        if (step != null) walkAst(step, visit);
        _nodes(body, visit);
        _nodes(elseBody, visit);
      case ReturnStatement(:final value):
        _optional(value, visit);
      case BreakStatement(:final value):
        _optional(value, visit);
      case ExpressionStatement(:final expression):
        walkAst(expression, visit);
      case Literal():
      case Identifier():
      case ThisExpression():
      case ContinueStatement():
      case RethrowStatement():
      case WildcardPattern():
      case SymbolExpression():
      case AliasDeclaration():
      case PartDirective():
      case SectionDeclaration():
      case TypeParameter():
        break;
      case UnitDeclaration(:final scales):
        for (final s in scales) {
          walkAst(s.factorExpr, visit);
        }
      case BijectionDeclaration(:final entries):
        for (final entry in entries) {
          walkAst(entry.left, visit);
          walkAst(entry.right, visit);
        }
      case FlagsDeclaration(:final entries):
        for (final entry in entries) {
          if (entry.valueExpr != null) walkAst(entry.valueExpr!, visit);
        }
      case LiteralUnionDeclaration(:final values):
        _nodes(values, visit);
      case UnaryExpression(:final operand):
        walkAst(operand, visit);
      case BinaryExpression(:final left, :final right):
        walkAst(left, visit);
        walkAst(right, visit);
      case TypeTestExpression(:final operand):
        walkAst(operand, visit);
      case ListExpression(:final elements):
        _nodes(elements, visit);
      case Argument(:final value):
        walkAst(value, visit);
      case CallExpression(:final callee, :final arguments):
        walkAst(callee, visit);
        _nodes(arguments, visit);
      case InterpolatedString(:final parts):
        _nodes(parts, visit);
      case ShownExpression(:final value):
        walkAst(value, visit);
      case FormatSpecExpression(:final value):
        walkAst(value, visit);
      case WalrusExpression(:final value):
        walkAst(value, visit);
      case GeneratorExpression(:final body):
        walkAst(body, visit);
      case WhileStatement(
          :final condition,
          :final body,
          :final pattern,
          :final elseBody
        ):
        walkAst(condition, visit);
        if (pattern != null) walkAst(pattern, visit);
        _nodes(body, visit);
        _nodes(elseBody, visit);
      case GuardedStatement(
          :final statement,
          :final condition,
          :final pattern,
          :final alternate
        ):
        walkAst(condition, visit);
        if (pattern != null) walkAst(pattern, visit);
        walkAst(statement, visit);
        _optional(alternate, visit);
      case LoopExpression(:final loop, :final fallback):
        walkAst(loop, visit);
        _optional(fallback, visit);
      case WhereExpression(:final value, :final bindings):
        _nodes(bindings, visit);
        walkAst(value, visit);
      case ParallelAssignment(:final targets, :final values):
        _nodes(targets, visit);
        _nodes(values, visit);
      case LabelStatement(:final statement):
        walkAst(statement, visit);
      case ImportDeclaration(:final condition):
        _optional(condition, visit);
      case FieldDeclaration(
          :final initializer,
          :final lazyBody,
          :final annotations
        ):
        _optional(initializer, visit);
        _nodes(lazyBody, visit);
        _nodes(annotations, visit);
      case PropertyDeclaration(
          :final getter,
          :final getterBody,
          :final setterBody,
          :final annotations,
        ):
        _optional(getter, visit);
        _nodes(getterBody, visit);
        _nodes(setterBody, visit);
        _nodes(annotations, visit);
      case SuperConstructorCall(:final arguments):
        _nodes(arguments, visit);
      case ConstructorDeclaration(
          :final parameters,
          :final body,
          :final expressionBody,
          :final superCall,
        ):
        _nodes(parameters, visit);
        _optional(superCall, visit);
        _nodes(body, visit);
        _optional(expressionBody, visit);
      case ClassCase(:final fields, :final arguments):
        _nodes(fields, visit);
        _nodes(arguments, visit);
      case ClassDeclaration(
          :final fields,
          :final methods,
          :final cases,
          :final annotations,
          :final requirements,
          :final constructors,
          :final properties,
          :final typeParameters,
        ):
        _nodes(fields, visit);
        _nodes(methods, visit);
        _nodes(cases, visit);
        _nodes(annotations, visit);
        _nodes(requirements, visit);
        _nodes(constructors, visit);
        _nodes(properties, visit);
        _nodes(typeParameters, visit);
      case IfLetStatement(:final value, :final thenBody, :final elseBody):
        walkAst(value, visit);
        _nodes(thenBody, visit);
        _nodes(elseBody, visit);
      case DeferStatement(:final expression):
        walkAst(expression, visit);
      case IfCaseStatement(
          :final scrutinee,
          :final pattern,
          :final guard,
          :final body,
          :final elseBody
        ):
        walkAst(scrutinee, visit);
        walkAst(pattern, visit);
        _optional(guard, visit);
        _nodes(body, visit);
        _nodes(elseBody, visit);
      case WhenStatement(:final condition, :final body):
        walkAst(condition, visit);
        _nodes(body, visit);
      case UsingStatement(:final value, :final body):
        walkAst(value, visit);
        _nodes(body, visit);
      case LockStatement(:final mutex, :final body):
        walkAst(mutex, visit);
        _nodes(body, visit);
      case IndexAssignment(:final target, :final value):
        walkAst(target, visit);
        walkAst(value, visit);
      case MemberAssignment(:final object, :final value):
        walkAst(object, visit);
        walkAst(value, visit);
      case RequireStatement(:final condition, :final message):
        walkAst(condition, visit);
        _optional(message, visit);
      case RaiseStatement(:final arguments):
        _nodes(arguments, visit);
      case NameofExpression(:final target):
        walkAst(target, visit);
      case ExtensionDeclaration(
          :final methods,
          :final typeParameters,
          :final properties
        ):
        _nodes(methods, visit);
        _nodes(typeParameters, visit);
        _nodes(properties, visit);
      case WatchStatement(:final value, :final body):
        walkAst(value, visit);
        _nodes(body, visit);
      case BatchStatement(:final body):
        _nodes(body, visit);
      case OnceStatement(:final body):
        _nodes(body, visit);
      case Lambda(:final parameters, :final expressionBody, :final body):
        _nodes(parameters, visit);
        _optional(expressionBody, visit);
        _nodes(body, visit);
      case MemberAccess(:final object):
        walkAst(object, visit);
      case IndexExpression(:final object, :final index):
        walkAst(object, visit);
        walkAst(index, visit);
      case SliceExpression(
          :final object,
          :final start,
          :final end,
          :final step
        ):
        walkAst(object, visit);
        _optional(start, visit);
        _optional(end, visit);
        _optional(step, visit);
      case MultiIndexExpression(:final object, :final axes):
        walkAst(object, visit);
        for (final axis in axes) {
          _optional(axis.start, visit);
          _optional(axis.end, visit);
          _optional(axis.step, visit);
        }
      case ChainComparison(:final operands):
        _nodes(operands, visit);
      case MapExpression(:final keys, :final values):
        _nodes(keys, visit);
        _nodes(values, visit);
      case SetExpression(:final elements):
        _nodes(elements, visit);
      case RecordExpression(:final fields):
        _nodes(fields, visit);
      case RangeExpression(:final start, :final end):
        walkAst(start, visit);
        walkAst(end, visit);
      case AwaitExpression(:final operand):
        walkAst(operand, visit);
      case PropagateExpression(:final operand):
        walkAst(operand, visit);
      case SpreadElement(:final operand):
        walkAst(operand, visit);
      case NullAwareElement(:final value):
        walkAst(value, visit);
      case BindingPattern():
      case RestPattern():
        break;
      case LiteralPattern(:final literal):
        walkAst(literal, visit);
      case ConstructorPattern(:final fields):
        _nodes(fields, visit);
      case ListPattern(:final elements):
        _nodes(elements, visit);
      case MatchArm(:final pattern, :final body, :final guard):
        walkAst(pattern, visit);
        _optional(guard, visit);
        _nodes(body, visit);
      case TypedPattern():
        break;
      case DoExpression(:final body):
        _nodes(body, visit);
      case ResultStatement(:final value):
      case ThrowStatement(:final value):
      case YieldStatement(:final value):
        walkAst(value, visit);
      case CaptureExpression(:final body):
        walkAst(body, visit);
      case ConversionExpression(:final operand):
        walkAst(operand, visit);
      case WithExpression(:final receiver, :final values):
        walkAst(receiver, visit);
        _nodes(values, visit);
      case NullSafePipeExpression(:final left, :final call):
        walkAst(left, visit);
        walkAst(call, visit);
      case DotShorthand(:final arguments):
        _nodes(arguments, visit);
      case AssignExpression(:final value):
        walkAst(value, visit);
      case TestDeclaration(:final body):
        _nodes(body, visit);
      case CForStatement(
          :final init,
          :final condition,
          :final step,
          :final body,
          :final elseBody
        ):
        walkAst(init, visit);
        walkAst(condition, visit);
        _optional(step, visit);
        _nodes(body, visit);
        _nodes(elseBody, visit);
      case RepeatStatement(
          :final body,
          :final condition,
          :final count,
          :final elseBody
        ):
        _nodes(body, visit);
        _optional(condition, visit);
        _optional(count, visit);
        _nodes(elseBody, visit);
      case MatchStatement(:final value, :final arms):
        walkAst(value, visit);
        _nodes(arms, visit);
      case MapComprehension(
          :final condition,
          :final iterable,
          :final thenMap,
          :final elseMap,
        ):
        _optional(condition, visit);
        _optional(iterable, visit);
        walkAst(thenMap, visit);
        _optional(elseMap, visit);
      case IfExpression(:final condition, :final thenValue, :final elseValue):
        walkAst(condition, visit);
        walkAst(thenValue, visit);
        walkAst(elseValue, visit);
      case MatchExprArm(:final pattern, :final result, :final guard):
        walkAst(pattern, visit);
        _optional(guard, visit);
        walkAst(result, visit);
      case MatchExpression(:final value, :final arms):
        walkAst(value, visit);
        _nodes(arms, visit);
      case TryExpression(:final operand, :final fallback):
        walkAst(operand, visit);
        walkAst(fallback, visit);
      case TryStatement(
          :final body,
          :final catches,
          :final elseBody,
          :final finallyBody
        ):
        _nodes(body, visit);
        _nodes(catches, visit);
        _nodes(elseBody, visit);
        _nodes(finallyBody, visit);
      case CatchClause(:final body):
        _nodes(body, visit);
      case DestructureStatement(:final pattern, :final value, :final elseBody):
        walkAst(pattern, visit);
        walkAst(value, visit);
        if (elseBody != null) _nodes(elseBody, visit);
      case GuardStatement(:final condition, :final elseBody):
        walkAst(condition, visit);
        _nodes(elseBody, visit);
      case DurationLiteral():
      case UnitLiteral():
      case RadixLiteral():
      case DecimalLiteral():
      case RegexLiteral():
        break;
      case RetryExpression(
          :final attempts,
          :final delay,
          :final backoff,
          :final whenCondition,
          :final bodyExpr,
          :final bodyStmts
        ):
        walkAst(attempts, visit);
        if (delay != null) walkAst(delay, visit);
        if (backoff != null) walkAst(backoff, visit);
        if (whenCondition != null) walkAst(whenCondition, visit);
        if (bodyExpr != null) walkAst(bodyExpr, visit);
        if (bodyStmts != null) _nodes(bodyStmts, visit);
      case TimeoutExpression(
          :final duration,
          :final bodyExpr,
          :final bodyStmts,
          :final fallbackExpr,
          :final fallbackStmts
        ):
        walkAst(duration, visit);
        if (bodyExpr != null) walkAst(bodyExpr, visit);
        if (bodyStmts != null) _nodes(bodyStmts, visit);
        if (fallbackExpr != null) walkAst(fallbackExpr, visit);
        if (fallbackStmts != null) _nodes(fallbackStmts, visit);
      case CollectionIf(
          :final condition,
          :final pattern,
          :final guard,
          :final thenElements,
          :final elseElements
        ):
        walkAst(condition, visit);
        _optional(pattern, visit);
        _optional(guard, visit);
        _nodes(thenElements, visit);
        _nodes(elseElements, visit);
      case CollectionFor(:final iterable, :final body, :final filter):
        walkAst(iterable, visit);
        if (filter != null) walkAst(filter, visit);
        _nodes(body, visit);
      case MapPattern(:final keys, :final values):
        _nodes(keys, visit);
        _nodes(values, visit);
      case OrPattern(:final left, :final right):
      case AndPattern(:final left, :final right):
        walkAst(left, visit);
        walkAst(right, visit);
      case RelationalPattern(:final value):
        walkAst(value, visit);
      case CastPattern(:final inner):
      case NullCheckPattern(:final inner):
      case NullAssertPattern(:final inner):
        walkAst(inner, visit);
      case TypeApplication(:final callee):
        walkAst(callee, visit);
      case AwaitAllExpression(:final arms):
        _nodes(arms, visit);
      case AwaitRaceExpression(:final arms):
        _nodes(arms, visit);
      case AwaitSettledExpression(:final arms):
        _nodes(arms, visit);
      case AwaitIsolateExpression(:final call):
        walkAst(call, visit);
      case TaskGroupStatement(:final children):
        _nodes(children, visit);
      case AnnotationDeclaration(:final parameters):
        _nodes(parameters, visit);
      case ConfigDeclaration(:final value):
        _optional(value, visit);
    }
  } finally {
    _skipWalkChildren = previous;
  }
}

void _nodes(Iterable<Node>? nodes, void Function(Node) visit) {
  if (nodes == null) return;
  for (final node in nodes) {
    walkAst(node, visit);
  }
}

void _optional(Node? node, void Function(Node) visit) {
  if (node != null) walkAst(node, visit);
}
