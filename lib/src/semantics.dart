import 'type_syntax.dart';
import 'dart:io';
import 'dart:convert';

import 'hash.dart';

import 'ast.dart';
import 'checks.dart';
import 'constants.dart';
import 'dart_api.dart';
import 'format_spec.dart';
import 'libraries.dart';
import 'radix_literals.dart';
import 'regex_groups.dart';
import 'sdk.dart';
import 'source.dart';
import 'walk.dart';

part 'semantics/bridge_contracts.dart';
part 'semantics/semantic_model.dart';
part 'semantics/analyzer_state.dart';
part 'semantics/declaration_analyzer.dart';
part 'semantics/import_interop_analyzer.dart';
part 'semantics/statement_analyzer.dart';
part 'semantics/lambda_and_metadata_analyzer.dart';
part 'semantics/expression_analyzer.dart';
part 'semantics/call_and_overload_analyzer.dart';
part 'semantics/type_system_analyzer.dart';

class Analyzer extends _AnalyzerBase
    with
        _DeclarationAnalyzer,
        _ImportInteropAnalyzer,
        _StatementAnalyzer,
        _LambdaAndMetadataAnalyzer,
        _ExpressionAnalyzer,
        _CallAndOverloadAnalyzer,
        _TypeSystemAnalyzer {
  Analyzer(
      {super.library,
      String? file,
      super.targetPlatform,
      super.flutter,
      String? packageConfigFrom,
      super.testing})
      : super(file: file, packageConfigFrom: packageConfigFrom);
}
