part of '../parser.dart';

mixin _DeclarationParserMixin on _ParserBase {
  Program parse({bool partial = false}) {
    final span = current.span;
    final statements = <Statement>[];
    while (_pending.isNotEmpty || !at(TokenKind.eof)) {
      try {
        statements.add(statement(topLevel: true));
      } on CompilerException catch (error) {
        _record(error);
      }
    }
    if (!partial) _finish();
    return Program(statements, extent(span));
  }

  bool functionAhead({int? from, bool allowBodyless = false}) {
    final start = from ?? index;
    if (start >= tokens.length || tokens[start].kind != TokenKind.identifier) {
      return false;
    }
    const nonFunctionKeywords = {
      'return',
      'throw',
      'yield',
      'result',
      'if',
      'while',
      'for',
      'when',
      'require',
      'ensure',
      'check',
      'assert',
      'defer',
      'print',
      'match',
      'switch',
    };
    if (nonFunctionKeywords.contains(tokens[start].lexeme)) {
      return false;
    }
    var open = start + 1;
    if (open < tokens.length && tokens[open].kind == TokenKind.less) {
      final after = _skipAngles(open);
      if (after < 0) return false;
      open = after;
    }
    if (open >= tokens.length || tokens[open].kind != TokenKind.leftParen) {
      return false;
    }
    var depth = 0;
    for (var j = open; j < tokens.length; j++) {
      if (tokens[j].kind == TokenKind.leftParen) depth++;
      if (tokens[j].kind == TokenKind.rightParen) {
        depth--;
        if (depth == 0) {
          var k = j + 1;
          if (tokens[k].kind == TokenKind.identifier &&
              (tokens[k].lexeme == 'async' || tokens[k].lexeme == 'sync')) {
            k++;
            if (k < tokens.length && tokens[k].kind == TokenKind.star) k++;
          }
          final next = tokens[k].kind;
          final isInlineContract = next == TokenKind.identifier &&
              (tokens[k].lexeme == 'require' || tokens[k].lexeme == 'ensure');
          final isIndentedContract = next == TokenKind.newline &&
              k + 2 < tokens.length &&
              tokens[k + 1].kind == TokenKind.indent &&
              tokens[k + 2].kind == TokenKind.identifier &&
              (tokens[k + 2].lexeme == 'require' ||
                  tokens[k + 2].lexeme == 'ensure');
          if (next != TokenKind.colon &&
              next != TokenKind.arrow &&
              next != TokenKind.equals &&
              !isInlineContract &&
              !isIndentedContract &&
              !(allowBodyless &&
                  (next == TokenKind.newline ||
                      next == TokenKind.eof ||
                      next == TokenKind.dedent))) {
            return false;
          }
          return _parameterList(open + 1, j);
        }
      }
    }
    return false;
  }

  ConfigDeclaration configDeclaration(SourceSpan span) {
    take();
    final secret = word('secret');
    if (secret) take();
    final parts = <String>[name().lexeme];
    while (match(TokenKind.dot)) {
      parts.add(name().lexeme);
    }
    expect(TokenKind.colon, ':');
    final type = typeName();
    Expression? value;
    if (match(TokenKind.equals)) value = expression(bare: true);
    endLine();
    return ConfigDeclaration(
        parts.join('.'), type, value, secret, extent(span));
  }

  Statement testDeclaration(SourceSpan span) {
    final kind = take().lexeme;
    final parsed = string(take());
    if (parsed is! Literal || parsed.value is! String) {
      fail('Test title must be a string literal', span);
    }
    final async = word('async');
    if (async) take();
    return TestDeclaration(
        kind, parsed.value as String, async, block(), extent(span));
  }

  ImportDeclaration useImport(SourceSpan span) {
    take();
    final buffer = StringBuffer();
    while (!at(TokenKind.newline) && !at(TokenKind.eof)) {
      if (buffer.isNotEmpty &&
          (word('as') ||
              word('when') ||
              word('show') ||
              word('hide') ||
              word('deferred'))) {
        break;
      }
      if (buffer.isEmpty && (word('as') || word('when'))) break;
      buffer.write(take().lexeme);
    }
    String? prefix;
    var deferred = false;
    if (word('deferred')) {
      take();
      deferred = true;
    }
    if (word('as')) {
      take();
      prefix = name().lexeme;
    }
    final show = <String>[];
    final hide = <String>[];
    final before = _combinators();
    show.addAll(before.$1);
    hide.addAll(before.$2);
    if (!deferred && word('deferred')) {
      take();
      deferred = true;
      final after = _combinators();
      show.addAll(after.$1);
      hide.addAll(after.$2);
    }
    if (deferred && prefix == null) {
      fail('A deferred import needs a prefix');
    }
    Expression? condition;
    if (word('when')) {
      take();
      condition = expression();
    }
    endLine();
    if (buffer.isEmpty) fail('Expected import uri', span);
    return ImportDeclaration(
        normalizeImportUri(_stripUri(buffer.toString())), prefix, extent(span),
        condition: condition, deferred: deferred, show: show, hide: hide);
  }

  ImportDeclaration exportDirective(SourceSpan span) {
    take();
    final uri = normalizeImportUri(_stripUri(readUri()));
    final filters = _combinators();
    endLine();
    return ImportDeclaration(uri, null, extent(span),
        export: true, show: filters.$1, hide: filters.$2);
  }

  PropertyDeclaration propertyDeclaration(String visibility,
      {List<Metadata> annotations = const <Metadata>[],
      bool isStatic = false,
      bool isExternal = false}) {
    final token = take();
    final propertyName = name();
    expect(TokenKind.colon, ':');
    final type = typeName();
    Expression? getter;
    List<Statement>? getterBody;
    String? setter;
    List<Statement>? setterBody;
    var externalHasGetter = false;
    var externalHasSetter = false;
    if (isExternal) {
      if (match(TokenKind.colon)) {
        endLine();
        expect(TokenKind.indent, 'indented block');
        while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
          if (word('get')) {
            take();
            if (at(TokenKind.equals) || at(TokenKind.colon)) {
              fail('An external property getter cannot have a body');
            }
            externalHasGetter = true;
            endLine();
          } else if (word('set')) {
            take();
            if (match(TokenKind.leftParen)) {
              setter = at(TokenKind.identifier) ? name().lexeme : 'value';
              expect(TokenKind.rightParen, ')');
            } else {
              setter = 'value';
            }
            if (at(TokenKind.colon) || at(TokenKind.equals)) {
              fail('An external property setter cannot have a body');
            }
            externalHasSetter = true;
            endLine();
          } else {
            fail('An external property suite contains get or set');
          }
        }
        expect(TokenKind.dedent, 'end of property');
      } else {
        externalHasGetter = true;
        endLine();
      }
      return PropertyDeclaration(propertyName.lexeme, type, getter, getterBody,
          setter, setterBody, extent(token.span),
          visibility: visibility,
          annotations: annotations,
          isStatic: isStatic,
          isExternal: true,
          externalHasGetter: externalHasGetter,
          externalHasSetter: externalHasSetter);
    }
    if (match(TokenKind.colon)) {
      endLine();
      expect(TokenKind.indent, 'indented block');
      while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
        if (word('get')) {
          take();
          if (match(TokenKind.equals)) {
            getter = expression(bare: true);
            endLine();
          } else {
            getterBody = block();
          }
        } else if (word('set')) {
          take();
          expect(TokenKind.leftParen, '(');
          setter = at(TokenKind.identifier) ? name().lexeme : 'value';
          expect(TokenKind.rightParen, ')');
          setterBody = block();
        } else {
          fail('A property suite contains get or set');
        }
      }
      expect(TokenKind.dedent, 'end of property');
    } else {
      endLine();
    }
    return PropertyDeclaration(propertyName.lexeme, type, getter, getterBody,
        setter, setterBody, extent(token.span),
        visibility: visibility, annotations: annotations, isStatic: isStatic);
  }

  FunctionDeclaration operatorDeclaration(
      {bool isExternal = false,
      List<Metadata> annotations = const <Metadata>[]}) {
    final token = take();
    if (at(TokenKind.newline) || at(TokenKind.eof)) fail('Expected operator');
    final op = take();
    var opName = op.lexeme;
    if (op.kind == TokenKind.leftBracket && match(TokenKind.rightBracket)) {
      opName = match(TokenKind.equals) ? '[]=' : '[]';
    }
    return function(annotations,
        operatorName: opName,
        operatorSpan: extent(token.span),
        isExternal: isExternal);
  }

  ConstructorDeclaration constructorDeclaration(
      {bool isExternal = false,
      List<Metadata> annotations = const <Metadata>[]}) {
    final span = current.span;
    var factory = false;
    var constant = false;
    if (word('factory')) {
      take();
      factory = true;
    }
    if (word('const')) {
      take();
      constant = true;
    }
    if (!word('init')) fail('Expected init');
    take();
    String? ctorName;
    if (at(TokenKind.identifier) && peek().kind == TokenKind.leftParen) {
      ctorName = name().lexeme;
    }
    if (at(TokenKind.equals)) {
      if (isExternal) fail('An external constructor cannot have a body');
      take();
      final value = expression(bare: true);
      endLine();
      return ConstructorDeclaration(
          ctorName, const [], null, value, extent(span),
          factory: factory, constant: constant, annotations: annotations);
    }
    final parameters = parameterList();
    SuperConstructorCall? superCall;
    if (word('super') || word('this')) {
      final isRedirect = current.lexeme == 'this';
      final superSpan = take().span;
      String? superName;
      if (match(TokenKind.dot)) {
        superName = name().lexeme;
      }
      if (!at(TokenKind.leftParen)) {
        fail(
            'Expected ( after ${isRedirect ? 'this' : 'super'} constructor reference');
      }
      final superArgs = _parenArguments();
      superCall = SuperConstructorCall(superName, superArgs, extent(superSpan),
          isRedirect: isRedirect);
    }
    if (match(TokenKind.arrow)) typeName();
    if (isExternal) {
      if (at(TokenKind.colon) || at(TokenKind.equals)) {
        fail('An external constructor cannot have a body');
      }
      endLine();
      return ConstructorDeclaration(
          ctorName, parameters, null, null, extent(span),
          factory: factory,
          constant: constant,
          superCall: superCall,
          isExternal: true,
          annotations: annotations);
    }
    if (!at(TokenKind.colon) && !at(TokenKind.equals)) {
      endLine();
      return ConstructorDeclaration(
          ctorName, parameters, null, null, extent(span),
          factory: factory,
          constant: constant,
          superCall: superCall,
          annotations: annotations);
    }
    if (match(TokenKind.equals)) {
      final value = expression(bare: true);
      endLine();
      return ConstructorDeclaration(
          ctorName, parameters, null, value, extent(span),
          factory: factory,
          constant: constant,
          superCall: superCall,
          annotations: annotations);
    }
    return ConstructorDeclaration(
        ctorName, parameters, block(), null, extent(span),
        factory: factory,
        constant: constant,
        superCall: superCall,
        annotations: annotations);
  }

  ClassDeclaration mixinDeclaration(SourceSpan span, List<Metadata> notes,
      {List<String> modifiers = const [], String visibility = ''}) {
    _checkModifiers([...modifiers, 'mixin'], span);
    take();
    final typeNameToken = name();
    String? onType;
    if (word('on')) {
      take();
      onType = typeName();
    }
    final body = typeMembers(const []);
    return ClassDeclaration(typeNameToken.lexeme, 'mixin', body.$1, body.$2,
        const [], notes, extent(span),
        onType: onType,
        modifiers: [...modifiers, 'mixin'],
        visibility: visibility);
  }

  ExtensionDeclaration extensionDeclaration(
      SourceSpan span, List<Metadata> notes,
      {String visibility = ''}) {
    take();
    final explicitParams =
        at(TokenKind.less) ? typeParameterList() : const <TypeParameter>[];
    final target = typeName();
    final typeParameters = explicitParams.isNotEmpty
        ? [...explicitParams]
        : extensionParameters(target, span);
    String? extensionName;
    if (at(TokenKind.identifier) &&
        !word('where') &&
        (peek().kind == TokenKind.colon || peek().lexeme == 'where')) {
      extensionName = name().lexeme;
    }
    _whereClause(typeParameters);
    final methods = <FunctionDeclaration>[];
    final properties = <PropertyDeclaration>[];
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final memberNotes = takeAnnotations();
      if (word('property')) {
        properties.add(propertyDeclaration('', annotations: memberNotes));
        continue;
      }
      if (word('operator')) {
        methods.add(operatorDeclaration());
        continue;
      }
      final readonlyMethod = word('readonly');
      if (readonlyMethod) take();
      if (!functionAhead()) fail('An extension member must be a function');
      methods.add(
          function([...notes, ...memberNotes], readonlyMethod: readonlyMethod));
    }
    expect(TokenKind.dedent, 'end of extension');
    return ExtensionDeclaration(extensionName, target, methods, extent(span),
        typeParameters: typeParameters,
        properties: properties,
        visibility: visibility);
  }

  bool destructureAhead({int offset = 0}) {
    var depth = 0;
    for (var j = index + offset; j < tokens.length; j++) {
      final kind = tokens[j].kind;
      if (kind == TokenKind.leftParen || kind == TokenKind.leftBracket) {
        depth++;
      }
      if (kind == TokenKind.rightParen || kind == TokenKind.rightBracket) {
        depth--;
      }
      if (depth == 0 && kind == TokenKind.equals) return true;
      if (depth == 0 && kind == TokenKind.newline) return false;
    }
    return false;
  }

  bool guardDestructureAhead() {
    var depth = 0;
    var sawEquals = false;
    var elseOwners = 0;
    for (var j = index; j < tokens.length; j++) {
      final token = tokens[j];
      final kind = token.kind;
      if (kind == TokenKind.leftParen || kind == TokenKind.leftBracket) {
        depth++;
      } else if (kind == TokenKind.rightParen ||
          kind == TokenKind.rightBracket) {
        depth--;
        if (depth < 0) return false;
      } else if (depth == 0) {
        if (kind == TokenKind.newline || kind == TokenKind.eof) return false;
        if (!sawEquals) {
          if (kind == TokenKind.equals) {
            if (j == index) return false;
            sawEquals = true;
          }
        } else {
          if (kind == TokenKind.identifier &&
              (token.lexeme == 'if' ||
                  token.lexeme == 'try' ||
                  token.lexeme == 'for' ||
                  token.lexeme == 'while' ||
                  token.lexeme == 'repeat' ||
                  token.lexeme == 'loop' ||
                  token.lexeme == 'timeout')) {
            elseOwners++;
          } else if (kind == TokenKind.identifier && token.lexeme == 'else') {
            if (elseOwners > 0) {
              elseOwners--;
            } else if (j + 1 < tokens.length &&
                tokens[j + 1].kind == TokenKind.colon) {
              return true;
            }
          }
        }
      }
    }
    return false;
  }

  DestructureStatement destructure(SourceSpan span, {bool mutable = false}) {
    final Pattern pattern;
    if (word('let') &&
        peek().kind == TokenKind.identifier &&
        peek(2).kind == TokenKind.equals) {
      take();
      final bound = name();
      pattern = NullCheckPattern(
          BindingPattern(bound.lexeme, bound.span), bound.span);
    } else {
      pattern = patternLiteral();
    }
    expect(TokenKind.equals, '=');
    final value = expression(bare: true);
    List<Statement>? elseBody;
    if (word('else')) {
      take();
      elseBody = suite();
    }
    return DestructureStatement(pattern, value, extent(span),
        elseBody: elseBody, mutable: mutable);
  }

  FieldDeclaration staticField(
      {String visibility = '',
      bool isExternal = false,
      List<Metadata> annotations = const <Metadata>[]}) {
    final isLazy = word('lazy') &&
        peek().kind == TokenKind.identifier &&
        (peek(2).kind == TokenKind.equals || peek(2).kind == TokenKind.colon);
    if (isLazy) {
      if (isExternal) fail('external does not apply to lazy fields');
      take();
      final fieldName = name();
      final type = match(TokenKind.colon) ? typeName() : '<infer>';
      expect(TokenKind.equals, '=');
      final value = expression(bare: true);
      endLine();
      return FieldDeclaration(
          fieldName.lexeme, type, false, false, null, fieldName.span,
          visibility: visibility,
          isStatic: true,
          lazyBody: [ResultStatement(value, value.span)]);
    }
    final mutable = word('var');
    if (mutable) take();
    final fieldName = name();
    var type = '<infer>';
    if (match(TokenKind.colon)) type = typeName();
    if (word('by') && peek().lexeme == 'lazy') {
      if (mutable) fail('by lazy is not var');
      if (isExternal) fail('external does not apply to lazy fields');
      take();
      take();
      return FieldDeclaration(
          fieldName.lexeme, type, false, false, null, fieldName.span,
          visibility: visibility, isStatic: true, lazyBody: suite());
    }
    if (isExternal) {
      if (at(TokenKind.equals)) {
        fail('An external field cannot have an initializer');
      }
      if (type == '<infer>') {
        fail('An external field requires a type annotation');
      }
      endLine();
      return FieldDeclaration(
          fieldName.lexeme, type, mutable, false, null, fieldName.span,
          visibility: visibility,
          isStatic: true,
          isExternal: true,
          annotations: annotations);
    }
    expect(TokenKind.equals, '=');
    final value = expression(bare: true);
    endLine();
    return FieldDeclaration(
        fieldName.lexeme, type, mutable, false, value, fieldName.span,
        visibility: visibility, isStatic: true, annotations: annotations);
  }

  FunctionDeclaration function(List<Metadata> notes,
      {String visibility = '',
      String conversionKind = '',
      bool readonlyMethod = false,
      String? operatorName,
      SourceSpan? operatorSpan,
      bool isStatic = false,
      bool isDecorator = false,
      bool isExternal = false}) {
    final documentation = operatorName == null ? current.documentation : null;
    final token = operatorName == null ? name() : null;
    final nameText = operatorName ?? token!.lexeme;
    final span = operatorSpan ?? token!.span;
    final typeParameters = operatorName == null
        ? List<TypeParameter>.of(typeParameterList())
        : <TypeParameter>[];
    final parameters = parameterList();
    var isAsync = false;
    var generator = '';
    if (word('async') || word('sync')) {
      final marker = take().lexeme;
      if (match(TokenKind.star)) {
        generator = marker;
        isAsync = marker == 'async';
      } else if (marker == 'async') {
        isAsync = true;
      } else {
        fail('sync requires *');
      }
    }
    if (generator.isEmpty &&
        notes.any((n) => !n.isQualified && n.name == 'contextmanager')) {
      generator = 'sync';
    }
    String? returnType;
    if (match(TokenKind.arrow)) returnType = typeName();
    _whereClause(typeParameters);

    final requires = <ContractClause>[];
    final ensures = <ContractClause>[];
    var seenEnsure = false;
    var indentedHeaderContracts = false;

    bool isContractKeywordHere() {
      if (word('ensure')) {
        if (peek().kind == TokenKind.bang) return true;
        return !functionAhead() &&
            peek().kind != TokenKind.equals &&
            peek().kind != TokenKind.colon &&
            peek().kind != TokenKind.dot;
      }
      if (word('require')) {
        return !functionAhead() &&
            peek().kind != TokenKind.equals &&
            peek().kind != TokenKind.colon &&
            peek().kind != TokenKind.dot;
      }
      return false;
    }

    List<ContractClause> parseContractClauses(String kind, SourceSpan cSpan) {
      final exprs = <Expression>[expression()];
      while (match(TokenKind.comma)) {
        exprs.add(expression());
      }
      Expression? msg;
      if (word('else')) {
        take();
        msg = expression();
      } else if (exprs.length == 2 &&
          ((exprs[1] is Literal && (exprs[1] as Literal).value is String) ||
              exprs[1] is InterpolatedString)) {
        // Backwards-compatible legacy form: `require cond, "message"`.
        msg = exprs.removeLast();
      }
      return [
        for (final cond in exprs)
          ContractClause(
            cond,
            extent(cSpan),
            kind: kind,
            message: msg,
            source: _snippet(cond.span),
          ),
      ];
    }

    void consumeHeaderContractLine({required bool consumeNewline}) {
      final cSpan = current.span;
      final kw = take().lexeme;
      final isStrict = kw == 'ensure' && match(TokenKind.bang);
      final kind = kw == 'require'
          ? 'require'
          : isStrict
              ? 'ensure!'
              : 'ensure';
      if (kind == 'require' && seenEnsure) {
        fail('require contracts must appear before ensure / ensure!', cSpan);
      }
      if (kind != 'require') seenEnsure = true;
      final parsed = parseContractClauses(kind, cSpan);
      if (kind == 'require') {
        requires.addAll(parsed);
      } else {
        ensures.addAll(parsed);
      }
      if (consumeNewline) endLine();
    }

    // Inline header contracts before `=` or `:` (e.g. `f(x: int) -> int require x > 0 ensure result >= 0 = x`)
    while (!isExternal && isContractKeywordHere()) {
      consumeHeaderContractLine(consumeNewline: false);
    }

    // Multi-line indented header contracts before `=` (e.g. `f(x: int) -> int\n  require ...\n  ensure ...\n  = expr`)
    if (!isExternal &&
        at(TokenKind.newline) &&
        peek(1).kind == TokenKind.indent &&
        (peek(2).lexeme == 'require' || peek(2).lexeme == 'ensure')) {
      indentedHeaderContracts = true;
      take(); // newline
      take(); // indent
      while (isContractKeywordHere()) {
        consumeHeaderContractLine(consumeNewline: true);
      }
    }

    if (isExternal) {
      if (at(TokenKind.equals) || at(TokenKind.colon)) {
        fail('An external function cannot have a body');
      }
      endLine();
      return FunctionDeclaration(
          nameText, parameters, returnType, null, null, extent(span),
          isAsync: isAsync,
          annotations: notes,
          generator: generator,
          visibility: visibility,
          isOperator: operatorName != null,
          conversionKind: conversionKind,
          readonlyMethod: readonlyMethod,
          isStatic: isStatic,
          typeParameters: typeParameters,
          documentation: documentation,
          isDecorator: isDecorator,
          isExternal: true,
          requires: requires,
          ensures: ensures);
    }
    if (match(TokenKind.equals)) {
      if (generator.isNotEmpty) fail('A generator body is a suite');
      final value = expression(bare: true);
      if (value is! MatchExpression &&
          value is! DoExpression &&
          value is! WithExpression &&
          !(value is IfExpression && !at(TokenKind.newline))) {
        endLine();
      }
      if (indentedHeaderContracts) {
        expect(TokenKind.dedent, 'end of contract header');
      }
      return FunctionDeclaration(
          nameText, parameters, returnType, null, value, extent(span),
          isAsync: isAsync,
          annotations: notes,
          generator: generator,
          visibility: visibility,
          isOperator: operatorName != null,
          conversionKind: conversionKind,
          readonlyMethod: readonlyMethod,
          isStatic: isStatic,
          typeParameters: typeParameters,
          documentation: documentation,
          isDecorator: isDecorator,
          requires: requires,
          ensures: ensures);
    }
    if (indentedHeaderContracts) {
      fail('Expected = after indented contract header');
    }

    // Block-bodied function: enforce leading contracts before any body statement,
    // and strictly require before ensure / ensure!.
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final body = <Statement>[];
    var seenBodyStatement = false;
    final hasParams = parameters.isNotEmpty;

    while (
        _pending.isNotEmpty || (!at(TokenKind.dedent) && !at(TokenKind.eof))) {
      try {
        if (_pending.isEmpty && word('ensure') && isContractKeywordHere()) {
          final cSpan = current.span;
          if (seenBodyStatement) {
            fail(
                'ensure / ensure! contracts must appear at the start of the function body before any statements',
                cSpan);
          }
          take();
          final isStrict = match(TokenKind.bang);
          final kind = isStrict ? 'ensure!' : 'ensure';
          seenEnsure = true;
          ensures.addAll(parseContractClauses(kind, cSpan));
          endLine();
          continue;
        }
        if (_pending.isEmpty && word('require') && isContractKeywordHere()) {
          final cSpan = current.span;
          if (seenEnsure) {
            fail(
                'require contracts must appear before ensure / ensure!', cSpan);
          }
          if (!seenBodyStatement) {
            // In parameterless `main()`, keep leading `require` statements as
            // ordinary body assertions unless `else` or multiple clauses are used,
            // OR let them be promoted as preconditions when the function has parameters
            // or `ensure` follows. Promoting leading `require` in ALL functions works
            // cleanly as long as parameterless `main()` can still have mid-body `require`.
            take();
            requires.addAll(parseContractClauses('require', cSpan));
            endLine();
            continue;
          }
          // `require` appeared AFTER a regular body statement:
          // Reject for any parameterized function or any function with `ensure` contracts!
          if (hasParams || ensures.isNotEmpty) {
            fail(
                'Function require contracts must appear at the start of the function body before any statements',
                cSpan);
          }
          // Also reject `require ... else "..."` anywhere mid-body even in 0-param functions.
          var hasElseOnLine = false;
          for (var look = 1; index + look < tokens.length; look++) {
            final tk = tokens[index + look];
            if (tk.kind == TokenKind.newline || tk.kind == TokenKind.eof) break;
            if (tk.kind == TokenKind.identifier && tk.lexeme == 'else') {
              hasElseOnLine = true;
              break;
            }
          }
          if (hasElseOnLine) {
            fail(
                'Function require contracts must appear at the start of the function body before any statements',
                cSpan);
          }
        }
        seenBodyStatement = true;
        body.add(statement());
      } on CompilerException catch (error) {
        _record(error);
      }
    }
    expect(TokenKind.dedent, 'end of block');
    final wrappedBody = _wrapScopedUsing(body);

    return FunctionDeclaration(
        nameText, parameters, returnType, wrappedBody, null, extent(span),
        isAsync: isAsync,
        annotations: notes,
        generator: generator,
        visibility: visibility,
        isOperator: operatorName != null,
        conversionKind: conversionKind,
        readonlyMethod: readonlyMethod,
        isStatic: isStatic,
        typeParameters: typeParameters,
        documentation: documentation,
        isDecorator: isDecorator,
        requires: requires,
        ensures: ensures);
  }

  ClassDeclaration enumDeclaration(SourceSpan span, List<Metadata> notes,
      {String visibility = ''}) {
    take();
    final typeNameToken = name();
    final typeParameters = typeParameterList();
    final mixins = <String>[];
    final interfaces = <String>[];
    if (word('with')) {
      take();
      do {
        mixins.add(typeName());
      } while (match(TokenKind.comma));
    }
    if (word('implements')) {
      take();
      do {
        interfaces.add(typeName());
      } while (match(TokenKind.comma));
    }
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final cases = <ClassCase>[];
    final fields = <FieldDeclaration>[];
    final methods = <FunctionDeclaration>[];
    final constructors = <ConstructorDeclaration>[];
    final properties = <PropertyDeclaration>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final isMemberStart = at(TokenKind.at) ||
          word('private') ||
          word('protected') ||
          (word('internal') &&
              peek().kind != TokenKind.colon &&
              peek().kind != TokenKind.equals &&
              peek().kind != TokenKind.leftParen &&
              peek().kind != TokenKind.dot) ||
          word('property') ||
          word('operator') ||
          word('init') ||
          (word('factory') && peek().lexeme == 'init') ||
          (word('const') && peek().lexeme == 'init') ||
          word('static') ||
          (word('readonly') && functionAhead(from: index + 1)) ||
          word('var') ||
          word('late') ||
          word('event') ||
          (word('lazy') &&
              peek().kind == TokenKind.identifier &&
              (peek(2).kind == TokenKind.equals ||
                  peek(2).kind == TokenKind.colon)) ||
          (at(TokenKind.identifier) && peek().kind == TokenKind.colon) ||
          functionAhead();
      if (!isMemberStart) {
        final value = name();
        final caseTypeArgs = <String>[];
        if (at(TokenKind.less)) {
          take();
          do {
            caseTypeArgs.add(typeName());
          } while (match(TokenKind.comma));
          expect(TokenKind.greater, '>');
        }
        String? ctorName;
        if (match(TokenKind.dot)) {
          ctorName = name().lexeme;
        }
        final caseArgs =
            at(TokenKind.leftParen) ? _parenArguments() : const <Argument>[];
        endLine();
        cases.add(ClassCase(value.lexeme, const [], extent(value.span),
            arguments: caseArgs,
            constructorName: ctorName,
            typeArguments: caseTypeArgs));
        continue;
      }
      final memberNotes = takeAnnotations();
      var memberVisibility = '';
      if (word('private') ||
          word('protected') ||
          (word('internal') &&
              peek().kind != TokenKind.colon &&
              peek().kind != TokenKind.equals &&
              peek().kind != TokenKind.leftParen &&
              peek().kind != TokenKind.dot)) {
        memberVisibility = take().lexeme;
      }
      if (word('property')) {
        properties.add(
            propertyDeclaration(memberVisibility, annotations: memberNotes));
        continue;
      }
      if (word('operator')) {
        methods.add(operatorDeclaration());
        continue;
      }
      if (word('init') ||
          (word('factory') && peek().lexeme == 'init') ||
          (word('const') && peek().lexeme == 'init')) {
        constructors.add(constructorDeclaration());
        continue;
      }
      var isStatic = false;
      if (word('static')) {
        take();
        isStatic = true;
        if (word('const') && peek().lexeme != 'init') {
          fields.add(staticConstant(visibility: memberVisibility));
          continue;
        }
        if (!functionAhead() &&
            !(word('readonly') && functionAhead(from: index + 1))) {
          fields.add(staticField(visibility: memberVisibility));
          continue;
        }
      }
      var readonlyMethod = false;
      if (word('readonly') && functionAhead(from: index + 1)) {
        take();
        readonlyMethod = true;
      }
      if (functionAhead()) {
        methods.add(function(memberNotes,
            visibility: memberVisibility,
            readonlyMethod: readonlyMethod,
            isStatic: isStatic));
        continue;
      }
      if (isStatic) fail('static applies to a field, function, or const');
      if (readonlyMethod) fail('readonly applies to a method');
      final mutable = word('var');
      if (mutable) take();
      final fieldName = name();
      expect(TokenKind.colon, ':');
      final fieldType = typeName();
      var requiredField = false;
      Expression? initializer;
      if (word('required')) {
        take();
        requiredField = true;
      }
      if (match(TokenKind.equals)) initializer = expression(bare: true);
      endLine();
      fields.add(FieldDeclaration(fieldName.lexeme, fieldType, mutable,
          requiredField, initializer, fieldName.span,
          visibility: memberVisibility, annotations: memberNotes));
    }
    expect(TokenKind.dedent, 'end of enum');
    if (cases.isEmpty) fail('An enum needs a value', span);
    return ClassDeclaration(
      typeNameToken.lexeme,
      'enum',
      fields,
      methods,
      cases,
      notes,
      extent(span),
      mixins: mixins,
      interfaces: interfaces,
      constructors: constructors,
      properties: properties,
      typeParameters: typeParameters,
      visibility: visibility,
    );
  }

  DurationLiteral _parseDurationLiteral(Token token) {
    final raw = token.lexeme;
    String unit;
    String numPart;
    if (raw.endsWith('ms') || raw.endsWith('us')) {
      unit = raw.substring(raw.length - 2);
      numPart = raw.substring(0, raw.length - 2).replaceAll('_', '');
    } else {
      unit = raw.substring(raw.length - 1);
      numPart = raw.substring(0, raw.length - 1).replaceAll('_', '');
    }
    final factor = switch (unit) {
      'us' => 1,
      'ms' => 1000,
      's' => 1000000,
      'm' => 60 * 1000000,
      'h' => 3600 * 1000000,
      'd' => 86400 * 1000000,
      _ => throw CompilerException(
          'E006', 'Unknown duration unit: $unit', token.span),
    };
    final int microseconds;
    if (numPart.contains('.') ||
        numPart.contains('e') ||
        numPart.contains('E')) {
      final value = double.tryParse(numPart);
      if (value == null || !value.isFinite) {
        throw CompilerException('E006', 'Invalid duration literal', token.span);
      }
      microseconds = (value * factor).round();
    } else {
      final value = int.tryParse(numPart);
      if (value == null) {
        throw CompilerException('E006', 'Invalid duration literal', token.span);
      }
      microseconds = value * factor;
    }
    return DurationLiteral(microseconds, raw, token.span);
  }
}
