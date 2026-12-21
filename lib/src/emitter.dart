import 'dart:convert';
import 'hash.dart';
import 'type_syntax.dart';
import 'readonly_helpers.dart';
import 'function_value_cache.dart';
import 'ast.dart';
import 'constants.dart';
import 'dart_api.dart';
import 'format_spec.dart';
import 'libraries.dart';
import 'semantics.dart';
import 'source.dart';
import 'sdk.dart';
import 'walk.dart';

part 'emitter/emitter_state.dart';
part 'emitter/bridge_and_readonly_emitter.dart';
part 'emitter/declaration_emitter.dart';
part 'emitter/statement_emitter.dart';
part 'emitter/expression_emitter.dart';

class DartEmitter extends _DartEmitterBase
    with
        _BridgeAndReadonlyEmitter,
        _DeclarationEmitter,
        _StatementEmitter,
        _ExpressionEmitter {
  DartEmitter(super.model);
}
