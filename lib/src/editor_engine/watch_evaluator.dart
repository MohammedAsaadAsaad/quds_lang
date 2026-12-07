/// Live Watch Expressions evaluator against debugger / time-travel scope (Pure Dart).
library;

import '../interpreter/policy.dart';
import '../interpreter/session.dart';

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
