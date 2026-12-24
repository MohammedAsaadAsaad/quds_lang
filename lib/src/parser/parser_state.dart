part of '../parser.dart';

abstract class _ParserBase {
  _ParserBase(this.tokens);

  final List<Token> tokens;

  final errors = <CompilerException>[];

  final _pending = <Statement>[];

  /// True when [finishBlockValue] left a trailing `if` on the same line.
  var _suffixIf = false;

  /// Labels whose statements are still being parsed.
  final _openLabels = <String>[];

  /// Calls parsed as indented `Callee:` blocks (already terminated by dedent).
  final _blockCalls = Set<Expression>.identity();

  /// Whether an expression-body lambda parsed here may end in an indented `Callee:` block.
  var _allowLambdaNamedBlock = false;

  final Set<Lambda> _inlineStatementLambdas = Set<Lambda>.identity();

  int _pipeTemps = 0;

  int index = 0;

  bool _endsWithBlock(Expression value);

  Token get current;

  Token peek([int n = 1]);

  bool at(TokenKind kind);

  bool word(String value);

  Token take();

  bool match(TokenKind kind);

  Never fail(String message, [SourceSpan? span]);

  Token expect(TokenKind kind, String description);

  Token name();

  Token argumentLabel();

  SourceSpan extent(SourceSpan start);

  void _record(CompilerException error);

  void _finish();

  bool functionAhead({int? from, bool allowBodyless = false});

  bool _parameterList(int start, int end);

  int _skipAngles(int start);

  List<Metadata> takeAnnotations();

  Statement statement({bool topLevel = false, bool member = false});

  Expression collectionLiteral(String kind, SourceSpan span);

  Expression finishCollection(Expression value, {required bool terminated});

  String typeName();

  String intersection();

  bool _typeArgumentsAhead();

  AnnotationDeclaration annotationDeclaration(SourceSpan span);

  ConfigDeclaration configDeclaration(SourceSpan span);

  List<TypeParameter> typeParameterList();

  void _whereClause(List<TypeParameter> parameters);

  int _angleCloseWidth(TokenKind kind);

  bool atTypeClose();

  void expectTypeClose();

  String typeAtom();

  Statement testDeclaration(SourceSpan span);

  Expression stepExpression();

  ImportDeclaration useImport(SourceSpan span);

  ImportDeclaration exportDirective(SourceSpan span);

  (List<String>, List<String>) _combinators();

  String _stripUri(String uri);

  String readUri({bool combinators = true});

  void _checkModifiers(List<String> modifiers, SourceSpan span);

  ClassDeclaration typeDeclaration(SourceSpan span, List<Metadata> notes,
      {String? forced,
      List<String> modifiers = const [],
      String visibility = ''});

  PropertyDeclaration propertyDeclaration(String visibility,
      {List<Metadata> annotations = const <Metadata>[],
      bool isStatic = false,
      bool isExternal = false});

  FunctionDeclaration operatorDeclaration(
      {bool isExternal = false,
      List<Metadata> annotations = const <Metadata>[]});

  ConstructorDeclaration constructorDeclaration(
      {bool isExternal = false,
      List<Metadata> annotations = const <Metadata>[]});

  Statement typeForm(SourceSpan span, {String visibility = ''});
  Statement unitDeclaration(SourceSpan span, {String visibility = ''});
  Statement bijectionDeclaration(SourceSpan span, {String visibility = ''});
  Statement flagsDeclaration(SourceSpan span, {String visibility = ''});

  ClassDeclaration mixinDeclaration(SourceSpan span, List<Metadata> notes,
      {List<String> modifiers = const [], String visibility = ''});

  ExtensionDeclaration extensionDeclaration(
      SourceSpan span, List<Metadata> notes,
      {String visibility = ''});

  List<TypeParameter> extensionParameters(String target, SourceSpan span);

  (List<FieldDeclaration>, List<FunctionDeclaration>) typeMembers(
      List<Metadata> notes);

  Expression _loopValue(Token token);

  bool destructureAhead({int offset = 0});

  bool guardDestructureAhead();

  DestructureStatement destructure(SourceSpan span, {bool mutable = false});

  Pattern patternLiteral();

  bool relationalAhead();

  FieldDeclaration staticField(
      {String visibility = '',
      bool isExternal = false,
      List<Metadata> annotations = const <Metadata>[]});

  FieldDeclaration staticConstant({String visibility = ''});

  FunctionDeclaration function(List<Metadata> notes,
      {String visibility = '',
      String conversionKind = '',
      bool readonlyMethod = false,
      String? operatorName,
      SourceSpan? operatorSpan,
      bool isStatic = false,
      bool isDecorator = false,
      bool isExternal = false});

  List<Parameter> parameterList();

  Parameter parameter({bool optionalPositional = false});

  ClassDeclaration enumDeclaration(SourceSpan span, List<Metadata> notes,
      {String visibility = ''});

  List<Statement> suite();

  List<Statement> block({bool colonTaken = false, bool topLevel = false});

  String _snippet(SourceSpan span);

  List<Statement> _wrapScopedUsing(List<Statement> statements);

  void endLine();

  Expression namedBlock(Expression callee);

  bool _namedArgumentRows({bool requireInlineValue = false});

  Expression readElement({required bool terminated});

  (String, String?) loopNames();

  Expression ifExpression(Token token);

  Expression matchExpression(Token token);

  Expression suiteExpression();

  bool arrowAfterGroup();

  Parameter lambdaParameter({bool optionalPositional = false});

  Expression finishLambda(List<Parameter> parameters, SourceSpan span,
      {bool? allowNamedBlock, bool isAsync = false, String generator = ''});

  Expression pipeline(Expression left, Expression right);

  int precedence(Token token, {bool range = true});

  Expression expression(
      {int minimum = -1,
      bool bare = false,
      bool typeTest = true,
      bool range = true});

  Expression _where(Expression value);

  Expression finishIndex(Expression object, {bool nullAware = false});

  bool _ifExpressionAhead();

  bool startsExpression();

  Expression prefix();

  bool _colonAheadOnLine();

  ({Expression? expr, List<Statement>? stmts, bool isBlock}) _exprOrBlockBody();

  RetryExpression _retryExpression(SourceSpan span);

  DurationLiteral _parseDurationLiteral(Token token);

  List<Argument> _parenArguments();

  CallExpression call(Expression callee);

  Set<int>? _closingDedent(String content, SourceSpan span);

  Expression string(Token token);

  String? _shownText(String hole);
}
