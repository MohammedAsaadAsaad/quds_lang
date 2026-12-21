import 'dart:convert';
import 'ast.dart';
import 'format_spec.dart';
import 'library_uri.dart';
import 'lexer.dart';
import 'type_syntax.dart';

part 'parser/parser_state.dart';
part 'parser/declaration_parser.dart';
part 'parser/statement_parser.dart';
part 'parser/expression_parser.dart';
part 'parser/type_pattern_parser.dart';

class Parser extends _ParserBase
    with
        _DeclarationParserMixin,
        _StatementParserMixin,
        _ExpressionParserMixin,
        _TypePatternParserMixin {
  Parser(super.tokens);

  static const assignments = {
    TokenKind.equals,
    TokenKind.plusEquals,
    TokenKind.minusEquals,
    TokenKind.starEquals,
    TokenKind.starStarEquals,
    TokenKind.slashEquals,
    TokenKind.percentEquals,
    TokenKind.tildeSlashEquals,
    TokenKind.ampEquals,
    TokenKind.pipeEquals,
    TokenKind.caretEquals,
    TokenKind.shiftLeftEquals,
    TokenKind.shiftRightEquals,
    TokenKind.unsignedShiftRightEquals,
    TokenKind.questionQuestionEquals
  };
}
