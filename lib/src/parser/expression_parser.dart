part of '../parser.dart';

mixin _ExpressionParserMixin on _ParserBase {
  Expression collectionLiteral(String kind, SourceSpan span) {
    expect(TokenKind.colon, ':');
    endLine();
    if (!at(TokenKind.indent)) {
      return kind == 'set'
          ? SetExpression(const [], extent(span))
          : MapExpression(const [], const [], extent(span));
    }
    expect(TokenKind.indent, 'collection literal');
    if (kind == 'set') {
      final elements = <Expression>[];
      while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
        elements.add(readElement(terminated: true));
      }
      expect(TokenKind.dedent, 'end of set');
      return SetExpression(elements, extent(span));
    }
    return mapEntries(span);
  }

  MapExpression mapEntries(SourceSpan span) {
    final keys = <Expression>[];
    final values = <Expression>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      if (word('if') ||
          word('for') ||
          at(TokenKind.spread) ||
          at(TokenKind.spreadQuestion)) {
        keys.add(readMapControl());
        values.add(Literal(null, current.span));
        continue;
      }
      keys.add(expression());
      expect(TokenKind.colon, ':');
      values.add(expression(bare: true));
      endLine();
    }
    expect(TokenKind.dedent, 'end of map');
    return MapExpression(keys, values, extent(span));
  }

  Expression readMapControl() {
    if (word('if')) {
      final token = take();
      final condition = expression();
      final thenMap = mapBody();
      MapExpression? elseMap;
      if (word('else')) {
        take();
        elseMap = word('if') ? null : mapBody();
        if (elseMap == null) {
          final nested = readMapControl();
          elseMap = MapExpression(
              [nested], [Literal(null, token.span)], extent(token.span));
        }
      }
      return MapComprehension(
          condition, null, null, thenMap, elseMap, extent(token.span));
    }
    if (word('for')) {
      final token = take();
      final binding = name();
      expect(TokenKind.identifier, 'in');
      if (tokens[index - 1].lexeme != 'in') {
        fail('Expected in', tokens[index - 1].span);
      }
      final iterable = expression();
      return MapComprehension(
          null, binding.lexeme, iterable, mapBody(), null, extent(token.span));
    }
    final token = take();
    var operand = expression(bare: true);
    operand = finishCollection(operand, terminated: true);
    return SpreadElement(
        operand, token.kind == TokenKind.spreadQuestion, extent(token.span));
  }

  MapExpression mapBody() {
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    return mapEntries(current.span);
  }

  Expression stepExpression() {
    if (at(TokenKind.identifier) && Parser.assignments.contains(peek().kind)) {
      final name = this.name();
      final operator = take().lexeme;
      return AssignExpression(
          name.lexeme, operator, expression(), extent(name.span));
    }
    return expression();
  }

  bool _namedArgumentRows({bool requireInlineValue = false}) {
    var i = index;
    var depth = 1;
    var named = true;
    var rows = 0;
    var atRow = true;
    const blocked = {'if', 'for', 'else', 'repeat'};
    while (i < tokens.length && depth > 0) {
      final token = tokens[i];
      if (token.kind == TokenKind.indent) {
        depth++;
        atRow = false;
        i++;
        continue;
      }
      if (token.kind == TokenKind.dedent) {
        depth--;
        atRow = depth == 1;
        i++;
        continue;
      }
      if (depth != 1) {
        i++;
        continue;
      }
      if (token.kind == TokenKind.newline) {
        atRow = true;
        i++;
        continue;
      }
      if (atRow) {
        rows++;
        final next = i + 1 < tokens.length ? tokens[i + 1] : null;
        final after = i + 2 < tokens.length ? tokens[i + 2] : null;
        final shorthand = token.kind == TokenKind.colon &&
            next != null &&
            next.kind == TokenKind.identifier &&
            !blocked.contains(next.lexeme) &&
            (after == null ||
                after.kind == TokenKind.newline ||
                after.kind == TokenKind.dedent);
        final label = shorthand ||
            (token.kind == TokenKind.identifier &&
                !blocked.contains(token.lexeme) &&
                next != null &&
                next.kind == TokenKind.colon &&
                (!requireInlineValue ||
                    (after != null && after.kind != TokenKind.newline)));
        if (!label) named = false;
        atRow = false;
      }
      i++;
    }
    if (rows == 0) fail('A colon block needs a row');
    return named;
  }

  /// A colon followed by one expression, either on this line or indented.
  Expression suiteExpression() {
    expect(TokenKind.colon, ':');
    if (!at(TokenKind.newline)) {
      final inline = expression(bare: true);
      if (at(TokenKind.colon) && peek().kind == TokenKind.newline) {
        return namedBlock(inline);
      }
      return inline;
    }
    endLine();
    expect(TokenKind.indent, 'indented block');
    var value = expression(bare: true);
    if (at(TokenKind.colon) && peek().kind == TokenKind.newline) {
      value = namedBlock(value);
    } else if (!_endsWithBlock(value)) {
      endLine();
    }
    expect(TokenKind.dedent, 'end of block');
    return value;
  }

  Expression expression(
      {int minimum = -1,
      bool bare = false,
      bool typeTest = true,
      bool range = true}) {
    final savedAllowBlock = _allowLambdaNamedBlock;
    _allowLambdaNamedBlock = bare;
    Expression left;
    try {
      left = prefix();
    } finally {
      _allowLambdaNamedBlock = savedAllowBlock;
    }
    while (true) {
      if ((left is Identifier || left is MemberAccess) &&
          _typeArgumentsAhead()) {
        final arguments = <String>[];
        take();
        do {
          arguments.add(typeName());
        } while (match(TokenKind.comma) && !atTypeClose());
        expectTypeClose();
        left = TypeApplication(left, arguments, extent(left.span));
        continue;
      }
      if (at(TokenKind.leftParen)) {
        left = call(left);
        continue;
      }
      if (at(TokenKind.leftBracket)) {
        take();
        left = finishIndex(left);
        continue;
      }
      if (at(TokenKind.dot) || at(TokenKind.questionDot)) {
        final nullAware = take().kind == TokenKind.questionDot;
        if (at(TokenKind.dollar) &&
            peek().kind == TokenKind.number &&
            RegExp(r'^[1-9]\d*$').hasMatch(peek().lexeme)) {
          take();
          final indexToken = take();
          left = MemberAccess(
              left, '\$${indexToken.lexeme}', nullAware, extent(left.span));
          continue;
        }
        final member = argumentLabel();
        left = MemberAccess(left, member.lexeme, nullAware, extent(left.span));
        continue;
      }
      if (at(TokenKind.bang)) {
        take();
        left = UnaryExpression('!', left, extent(left.span));
        continue;
      }
      if (at(TokenKind.question)) {
        if (peek().kind == TokenKind.leftBracket &&
            peek().span.offset == current.span.offset + current.span.length) {
          take();
          take();
          left = finishIndex(left, nullAware: true);
          continue;
        }
        take();
        left = PropagateExpression(left, extent(left.span));
        continue;
      }
      if ((at(TokenKind.arrow) ||
              (word('async') && peek().kind == TokenKind.arrow) ||
              ((word('sync') || word('async')) &&
                  peek().kind == TokenKind.star &&
                  peek(2).kind == TokenKind.arrow)) &&
          left is Identifier) {
        final parameter = Parameter(left.name, '<infer>', false, left.span);
        left = finishLambda([parameter], left.span, allowNamedBlock: bare);
        continue;
      }
      if ((word('to') || at(TokenKind.toQuestion)) && 4 >= minimum) {
        final safe = at(TokenKind.toQuestion);
        take();
        final type = typeName();
        left = ConversionExpression(left, type, safe, extent(left.span));
        continue;
      }
      if ((word('with') || at(TokenKind.withQuestion)) &&
          peek().kind == TokenKind.colon &&
          minimum <= 0) {
        final nullAware = at(TokenKind.withQuestion);
        take();
        left = _parseWithBlock(left, nullAware, left.span);
        continue;
      }
      if (typeTest && (word('is') || word('as')) && 4 >= minimum) {
        var operator = take().lexeme;
        if (operator == 'is' && match(TokenKind.bang)) operator = 'is!';
        final type = typeName();
        left = TypeTestExpression(left, operator, type, extent(left.span));
        continue;
      }
      if ((word('in') || (word('not') && peek().lexeme == 'in')) &&
          4 >= minimum) {
        final negative = word('not');
        if (negative) take();
        take();
        final right = expression(minimum: 5, range: range);
        left = BinaryExpression(
            left, negative ? 'not in' : 'in', right, extent(left.span));
        continue;
      }
      final power = precedence(current, range: range);
      if (power < minimum) break;
      final operator = take();
      // Power operator `**` is right-associative: `2 ** 3 ** 2` == `2 ** (3 ** 2)`.
      final nextMin = operator.kind == TokenKind.starStar ? power : power + 1;
      final right = expression(minimum: nextMin, range: range);
      if (operator.kind == TokenKind.dotDot ||
          operator.kind == TokenKind.dotDotLess) {
        left = RangeExpression(
            left, right, operator.kind == TokenKind.dotDot, extent(left.span));
      } else if (operator.kind == TokenKind.pipeGreater) {
        left = pipeline(left, right);
      } else if (operator.kind == TokenKind.pipeQuestionGreater) {
        final tempName = '__qpipe_${_pipeTemps++}';
        final piped = pipeline(Identifier(tempName, left.span), right);
        left = NullSafePipeExpression(
            left, tempName, piped as CallExpression, extent(left.span));
      } else {
        left =
            BinaryExpression(left, operator.lexeme, right, extent(left.span));
      }
      if (left is BinaryExpression && _comparison(left.operator)) {
        final operands = <Expression>[left.left, left.right];
        final operators = <String>[left.operator];
        while (_comparison(current.lexeme) &&
            precedence(current, range: range) >= minimum) {
          operators.add(take().lexeme);
          operands.add(expression(minimum: 5, range: range));
        }
        if (operators.length > 1) {
          left =
              ChainComparison(operands, operators, extent(operands.first.span));
        }
      }
    }
    if (bare && left is Identifier && startsExpression()) {
      final argument = expression(bare: true);
      left = CallExpression(
          left, [Argument(null, argument, argument.span)], extent(left.span));
    }
    if (bare && left is MemberAccess && startsExpression()) {
      final arguments = <Argument>[];
      do {
        arguments.add(_juxtaposedArgument());
      } while (match(TokenKind.comma));
      left = CallExpression(left, arguments, extent(left.span));
    }
    if (minimum < 0 && word('where')) left = _where(left);
    return left;
  }

  bool _comparison(String operator) =>
      operator == '<' ||
      operator == '<=' ||
      operator == '>' ||
      operator == '>=' ||
      operator == '==' ||
      operator == '!=';

  /// `log.info "Loaded", data: map:` is a call. `map:` and `set:` stay collections.
  /// Also supports `:name` shorthand (`log.info "Loaded", :data`).
  Argument _juxtaposedArgument() {
    String? label;
    final span = current.span;
    if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
      take();
      final ident = name();
      return Argument(
          ident.lexeme, Identifier(ident.lexeme, ident.span), extent(span));
    }
    if (at(TokenKind.identifier) &&
        peek().kind == TokenKind.colon &&
        current.lexeme != 'map' &&
        current.lexeme != 'set') {
      label = argumentLabel().lexeme;
      take();
    }
    final value = expression(bare: true);
    if (value is Identifier &&
        (value.name == 'map' || value.name == 'set') &&
        at(TokenKind.colon)) {
      return Argument(label, collectionLiteral(value.name, value.span), span);
    }
    return Argument(label, value, span);
  }

  bool startsExpression() =>
      at(TokenKind.dollar) ||
      at(TokenKind.number) ||
      at(TokenKind.duration) ||
      at(TokenKind.unitLiteral) ||
      at(TokenKind.radixLiteral) ||
      at(TokenKind.decimalLiteral) ||
      at(TokenKind.regex) ||
      at(TokenKind.string) ||
      at(TokenKind.leftBracket) ||
      at(TokenKind.leftParen) ||
      at(TokenKind.identifier) &&
          !{'else', 'in', 'and', 'or', 'for', 'where'}
              .contains(current.lexeme) &&
          !(word('if') && !_ifExpressionAhead());

  Expression prefix() {
    final token = take();
    if (token.kind == TokenKind.dollar) return Identifier(r'$', token.span);
    if (token.kind == TokenKind.duration) {
      return _parseDurationLiteral(token);
    }
    if (token.kind == TokenKind.radixLiteral) {
      return RadixLiteral(token.lexeme, token.span);
    }
    if (token.kind == TokenKind.decimalLiteral) {
      return DecimalLiteral(token.lexeme, token.span);
    }
    if (token.kind == TokenKind.regex) {
      return _parseRegexLiteral(token);
    }
    if (token.kind == TokenKind.unitLiteral) {
      final raw = token.lexeme;
      final match =
          RegExp(r'^([0-9][0-9_]*(?:\.[0-9_]+)?(?:[eE][+-]?[0-9_]+)?)(.+)$')
              .firstMatch(raw);
      if (match == null) {
        throw CompilerException(
            'E006', 'Invalid unit literal: $raw', token.span);
      }
      final numPart = match.group(1)!.replaceAll('_', '');
      final suffix = match.group(2)!;
      final isFloat = numPart.contains('.') ||
          numPart.contains('e') ||
          numPart.contains('E');
      return UnitLiteral(numPart, suffix, raw, isFloat, token.span);
    }
    if (token.kind == TokenKind.number) {
      final lexeme = token.lexeme.replaceAll('_', '');
      final Object? value;
      if (lexeme.startsWith('0x') || lexeme.startsWith('0X')) {
        value = int.tryParse(lexeme.substring(2), radix: 16);
      } else if (lexeme.contains('.') ||
          lexeme.contains('e') ||
          lexeme.contains('E')) {
        value = double.tryParse(lexeme);
      } else {
        value = int.tryParse(lexeme);
      }
      if (value == null || value is double && !value.isFinite) {
        throw CompilerException(
            'E006',
            'Numeric literal is outside the supported native Dart range',
            token.span);
      }
      return Literal(value, token.span);
    }
    if (token.kind == TokenKind.string) return string(token);
    if (token.kind == TokenKind.minus ||
        token.kind == TokenKind.plus ||
        token.kind == TokenKind.tilde ||
        token.lexeme == 'not') {
      return UnaryExpression(
          token.lexeme, expression(minimum: 12), extent(token.span));
    }
    if (token.lexeme == 'await') {
      if (word('all') && peek().kind == TokenKind.colon) {
        take();
        take();
        endLine();
        expect(TokenKind.indent, 'await all');
        final arms = <Expression>[];
        while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
          arms.add(expression(bare: true));
          endLine();
        }
        expect(TokenKind.dedent, 'end of await all');
        return AwaitAllExpression(arms, extent(token.span));
      }
      if (word('race') && peek().kind == TokenKind.colon) {
        take();
        take();
        endLine();
        expect(TokenKind.indent, 'await race');
        final arms = <Expression>[];
        while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
          arms.add(expression(bare: true));
          endLine();
        }
        expect(TokenKind.dedent, 'end of await race');
        return AwaitRaceExpression(arms, extent(token.span));
      }
      if (word('settled') && peek().kind == TokenKind.colon) {
        take();
        take();
        endLine();
        expect(TokenKind.indent, 'await settled');
        final arms = <Expression>[];
        while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
          arms.add(expression(bare: true));
          endLine();
        }
        expect(TokenKind.dedent, 'end of await settled');
        return AwaitSettledExpression(arms, extent(token.span));
      }
      if (word('isolate') && peek().kind == TokenKind.colon) {
        take();
        take();
        endLine();
        expect(TokenKind.indent, 'await isolate');
        final call = expression(bare: true);
        endLine();
        expect(TokenKind.dedent, 'end of await isolate');
        return AwaitIsolateExpression(call, extent(token.span));
      }
      return AwaitExpression(expression(minimum: 12), extent(token.span));
    }
    if (token.lexeme == 'symbol' && at(TokenKind.string)) {
      final parsed = string(take());
      if (parsed is! Literal || parsed.value is! String) {
        fail('symbol expects a string', token.span);
      }
      return SymbolExpression(parsed.value as String, extent(token.span));
    }
    if (token.lexeme == 'if') return ifExpression(token);
    if (token.lexeme == 'for' ||
        token.lexeme == 'while' ||
        token.lexeme == 'repeat') {
      return _loopValue(token);
    }
    if (token.lexeme == 'match' || token.lexeme == 'switch') {
      return matchExpression(token);
    }
    if (token.lexeme == 'try') {
      final operand = expression();
      if (!word('else')) fail('try expression requires else');
      take();
      final fallback = expression();
      return TryExpression(operand, fallback, extent(token.span));
    }
    if (token.lexeme == 'do') {
      return DoExpression(block(), extent(token.span));
    }
    if (token.lexeme == 'retry' && _colonAheadOnLine()) {
      return _retryExpression(token.span);
    }
    if (token.lexeme == 'timeout' && _colonAheadOnLine()) {
      return _timeoutExpression(token.span);
    }
    if (token.lexeme == 'capture' && at(TokenKind.leftParen)) {
      take();
      final names = <String>[];
      if (!at(TokenKind.rightParen)) {
        do {
          names.add(name().lexeme);
        } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
      }
      expect(TokenKind.rightParen, ')');
      expect(TokenKind.arrow, '->');
      final body = at(TokenKind.colon) ? null : expression(bare: true);
      if (body == null) {
        fail('capture body must be an expression', token.span);
      }
      return CaptureExpression(names, body, extent(token.span));
    }
    if (token.lexeme == 'with' || token.kind == TokenKind.withQuestion) {
      final receiver = expression();
      return _parseWithBlock(
          receiver, token.kind == TokenKind.withQuestion, token.span);
    }
    if (token.kind == TokenKind.dot) {
      final member = word('new') ? (take().lexeme) : name().lexeme;
      List<Argument>? arguments;
      if (at(TokenKind.leftParen)) {
        arguments = call(Identifier(member, token.span)).arguments;
      }
      return DotShorthand(member, arguments, extent(token.span));
    }
    if (token.kind == TokenKind.identifier) {
      if (token.lexeme == 'this') return ThisExpression(token.span);
      if (token.lexeme == 'nameof') {
        final first = name();
        final parts = [first.lexeme];
        Expression target = Identifier(first.lexeme, first.span);
        while (match(TokenKind.dot)) {
          final member = name();
          parts.add(member.lexeme);
          target =
              MemberAccess(target, member.lexeme, false, extent(first.span));
        }
        return NameofExpression(target, parts.join('.'), extent(token.span));
      }
      if (token.lexeme == 'true' ||
          token.lexeme == 'false' ||
          token.lexeme == 'null') {
        return Literal(
            switch (token.lexeme) {
              'true' => true,
              'false' => false,
              _ => null
            },
            token.span);
      }
      if (token.lexeme == 'async' || token.lexeme == 'sync') {
        final isStar = at(TokenKind.star) &&
            (peek().kind == TokenKind.leftParen ||
                (peek().kind == TokenKind.identifier &&
                    peek(2).kind == TokenKind.arrow));
        if (isStar) take();
        final genKind = isStar ? token.lexeme : '';
        final asyncFlag = token.lexeme == 'async' && !isStar;
        if (isStar || token.lexeme == 'async') {
          if (at(TokenKind.leftParen)) {
            take();
            if (arrowAfterGroup()) {
              final parameters = _lambdaParameters();
              expect(TokenKind.rightParen, ')');
              return finishLambda(parameters, token.span,
                  isAsync: asyncFlag, generator: genKind);
            }
            fail(
                'Expected -> after ${token.lexeme}${isStar ? '*' : ''} parameter list',
                token.span);
          }
          if (at(TokenKind.identifier) && peek().kind == TokenKind.arrow) {
            final ident = take();
            final parameter =
                Parameter(ident.lexeme, '<infer>', false, ident.span);
            return finishLambda([parameter], token.span,
                isAsync: asyncFlag, generator: genKind);
          }
        }
      }
      const unsupported = {
        'readonly',
        'capture',
        'return',
        'var',
        'const',
        'shadow',
        'if',
        'else',
        'for',
        'while',
        'class',
        'sealed',
        'use',
        'async',
        'break',
        'continue',
        'label',
        'match',
        'switch',
        'type',
      };
      if (unsupported.contains(token.lexeme)) {
        fail('Unsupported syntax: ${token.lexeme}', token.span);
      }
      return Identifier(token.lexeme, token.span);
    }
    if (token.kind == TokenKind.leftParen) {
      if (arrowAfterGroup()) {
        final parameters = _lambdaParameters();
        expect(TokenKind.rightParen, ')');
        return finishLambda(parameters, token.span);
      }
      if (at(TokenKind.rightParen)) {
        take();
        return RecordExpression(const [], extent(token.span));
      }
      if (at(TokenKind.identifier) && peek().kind == TokenKind.colonEquals) {
        final target = name();
        take();
        final assigned = expression();
        expect(TokenKind.rightParen, ')');
        return WalrusExpression(target.lexeme, assigned, extent(token.span));
      }
      if ((at(TokenKind.identifier) && peek().kind == TokenKind.colon) ||
          (at(TokenKind.colon) && peek().kind == TokenKind.identifier)) {
        final fields = <Expression>[];
        final names = <String?>[];
        do {
          if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
            take();
            final ident = name();
            names.add(ident.lexeme);
            fields.add(Identifier(ident.lexeme, ident.span));
          } else if (at(TokenKind.identifier) &&
              peek().kind == TokenKind.colon) {
            names.add(name().lexeme);
            take();
            fields.add(expression());
          } else {
            names.add(null);
            fields.add(expression());
          }
        } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
        expect(TokenKind.rightParen, ')');
        return RecordExpression(fields, extent(token.span), names: names);
      }
      final value = expression();
      if (word('for')) {
        final body = _parseGeneratorForChain(value);
        expect(TokenKind.rightParen, ')');
        return GeneratorExpression(body, extent(token.span));
      }
      if (at(TokenKind.comma)) {
        final fields = <Expression>[value];
        final names = <String?>[null];
        while (match(TokenKind.comma) && !at(TokenKind.rightParen)) {
          if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
            take();
            final ident = name();
            names.add(ident.lexeme);
            fields.add(Identifier(ident.lexeme, ident.span));
          } else if (at(TokenKind.identifier) &&
              peek().kind == TokenKind.colon) {
            names.add(name().lexeme);
            take();
            fields.add(expression());
          } else {
            names.add(null);
            fields.add(expression());
          }
        }
        expect(TokenKind.rightParen, ')');
        return RecordExpression(fields, extent(token.span), names: names);
      }
      expect(TokenKind.rightParen, ')');
      return value;
    }
    if (token.kind == TokenKind.leftBracket) {
      final values = <Expression>[];
      while (true) {
        while (at(TokenKind.newline) ||
            at(TokenKind.indent) ||
            at(TokenKind.dedent)) {
          take();
        }
        if (at(TokenKind.rightBracket) || at(TokenKind.eof)) break;
        values.add(readElement(terminated: false));
        while (at(TokenKind.newline) ||
            at(TokenKind.indent) ||
            at(TokenKind.dedent)) {
          take();
        }
        if (!match(TokenKind.comma)) break;
      }
      while (at(TokenKind.newline) ||
          at(TokenKind.indent) ||
          at(TokenKind.dedent)) {
        take();
      }
      expect(TokenKind.rightBracket, ']');
      return ListExpression(values, extent(token.span));
    }
    fail('Expected expression', token.span);
  }

  List<Parameter> _lambdaParameters() {
    final parameters = <Parameter>[];
    if (!at(TokenKind.rightParen)) {
      do {
        if (match(TokenKind.leftBracket)) {
          if (at(TokenKind.rightBracket)) {
            fail('An optional parameter group cannot be empty');
          }
          do {
            parameters.add(lambdaParameter(optionalPositional: true));
          } while (match(TokenKind.comma) && !at(TokenKind.rightBracket));
          expect(TokenKind.rightBracket, ']');
        } else {
          parameters.add(lambdaParameter());
        }
      } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
    }
    return parameters;
  }

  TimeoutExpression _timeoutExpression(SourceSpan span) {
    final duration = expression();
    final parsed = _exprOrBlockBody();
    Expression? fallbackExpr;
    List<Statement>? fallbackStmts;
    var isBlock = parsed.isBlock;
    if (word('else')) {
      take();
      final fb = _exprOrBlockBody();
      fallbackExpr = fb.expr;
      fallbackStmts = fb.stmts;
      isBlock = fb.isBlock;
    }
    return TimeoutExpression(
      duration,
      parsed.expr,
      parsed.stmts,
      extent(span),
      fallbackExpr: fallbackExpr,
      fallbackStmts: fallbackStmts,
      block: isBlock,
    );
  }

  CollectionFor _parseGeneratorForChain(Expression element) {
    final clauses = <((String, String?), Expression, Expression?)>[];
    while (word('for')) {
      take();
      final names = loopNames();
      expect(TokenKind.identifier, 'in');
      if (tokens[index - 1].lexeme != 'in') {
        fail('Expected in', tokens[index - 1].span);
      }
      final iterable = expression();
      Expression? filter;
      if (word('if')) {
        take();
        filter = expression();
      }
      clauses.add((names, iterable, filter));
    }
    Expression currentBody = element;
    for (var i = clauses.length - 1; i >= 0; i--) {
      final (names, iterable, filter) = clauses[i];
      currentBody = CollectionFor(
        names.$1,
        iterable,
        [currentBody],
        extent(element.span),
        filter: filter,
        index: names.$2,
      );
    }
    return currentBody as CollectionFor;
  }

  List<Argument> _parenArguments() {
    take();
    final arguments = <Argument>[];
    if (!at(TokenKind.rightParen)) {
      do {
        String? label;
        final span = current.span;
        if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
          take();
          final ident = name();
          arguments.add(Argument(ident.lexeme,
              Identifier(ident.lexeme, ident.span), extent(span)));
        } else if (at(TokenKind.spread) || at(TokenKind.spreadQuestion)) {
          final token = take();
          final operand = expression();
          arguments.add(Argument(
              null,
              SpreadElement(operand, token.kind == TokenKind.spreadQuestion,
                  extent(token.span)),
              span));
        } else if (at(TokenKind.identifier) &&
            peek().kind == TokenKind.colonEquals) {
          final target = name();
          take();
          final assigned = expression();
          arguments.add(Argument(null,
              WalrusExpression(target.lexeme, assigned, extent(span)), span));
        } else {
          if (at(TokenKind.identifier) && peek().kind == TokenKind.colon) {
            label = argumentLabel().lexeme;
            take();
          }
          var val = expression();
          if (label == null && arguments.isEmpty && word('for')) {
            val =
                GeneratorExpression(_parseGeneratorForChain(val), extent(span));
          }
          arguments.add(Argument(label, val, span));
        }
      } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
    }
    expect(TokenKind.rightParen, ')');
    return arguments;
  }

  CallExpression call(Expression callee) {
    final arguments = _parenArguments();
    return CallExpression(callee, arguments, extent(callee.span));
  }

  Expression string(Token token) {
    final raw = token.lexeme.startsWith('r');
    final text = raw ? token.lexeme.substring(1) : token.lexeme;
    final width = text.startsWith(text[0] * 3) ? 3 : 1;
    final content = text.substring(width, text.length - width);
    final parts = <Expression>[];
    final buffer = StringBuffer();
    void flush() {
      if (buffer.isNotEmpty) {
        parts.add(Literal(buffer.toString(), token.span));
        buffer.clear();
      }
    }

    final skips = width == 3 ? _closingDedent(content, token.span) : null;
    if (raw) {
      return Literal(
          [
            for (var i = 0; i < content.length; i++)
              if (skips == null || !skips.contains(i)) content[i]
          ].join(),
          token.span);
    }
    for (var i = 0; i < content.length; i++) {
      if (skips != null && skips.contains(i)) continue;
      final ch = content[i];
      if (ch == '\\') {
        i++;
        buffer.write(switch (content[i]) {
          'n' => '\n',
          'r' => '\r',
          't' => '\t',
          _ => content[i]
        });
      } else if (ch == '{') {
        flush();
        final start = i + 1;
        var depth = 1;
        while (++i < content.length && depth > 0) {
          if (content[i] == '\\') {
            i++;
            continue;
          }
          if (content[i] == '\"' || content[i] == "'") {
            final quote = content[i];
            final delimiter =
                content.startsWith(quote * 3, i) ? quote * 3 : quote;
            i += delimiter.length;
            while (i < content.length && !content.startsWith(delimiter, i)) {
              if (content[i] == '\\') i++;
              i++;
            }
            i += delimiter.length - 1;
            continue;
          }
          if (content[i] == '{') depth++;
          if (content[i] == '}') depth--;
          if (depth == 0) break;
        }
        if (depth != 0) fail('Unclosed interpolation', token.span);
        final hole = content.substring(start, i);
        final (exprHole, formatSpec) = _splitFormatSpec(hole);
        if (formatSpec != null) {
          try {
            parseFormatSpec(formatSpec);
          } on FormatException catch (e) {
            throw CompilerException('E006', e.message, token.span);
          }
        }
        final shown = _shownText(exprHole);
        final prefix = text.substring(0, width + start);
        final lines =
            prefix.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
        final line = token.span.line + lines.length - 1;
        final column = lines.length == 1
            ? token.span.column + prefix.length
            : lines.last.length + 1;
        final offset = token.span.offset + utf8.encode(prefix).length;
        final nestedTokens = Lexer()
            .tokenize(shown ?? exprHole, file: token.span.file)
            .map((t) => Token(
                t.kind,
                t.lexeme,
                SourceSpan(
                    line + t.span.line - 1,
                    t.span.line == 1
                        ? column + t.span.column - 1
                        : t.span.column,
                    t.span.length,
                    file: token.span.file,
                    offset: offset + t.span.offset)))
            .toList();
        final parser = Parser(nestedTokens);
        final value = parser.expression();
        parser.endLine();
        parser.expect(TokenKind.eof, 'end of interpolation');
        if (formatSpec != null) {
          parts.add(FormatSpecExpression(value, formatSpec, value.span,
              shownText: shown));
        } else {
          parts.add(shown == null
              ? value
              : ShownExpression(value, shown, value.span));
        }
      } else if (ch == '}') {
        fail('Escape literal braces with a backslash', token.span);
      } else {
        buffer.write(ch);
      }
    }
    flush();
    if (parts.every((p) => p is Literal)) {
      return Literal(parts.map((p) => (p as Literal).value).join(), token.span);
    }
    return InterpolatedString(parts, token.span);
  }

  (String, String?) _splitFormatSpec(String hole) {
    final trimmed = hole.trimLeft();
    const blockStarters = {
      'if',
      'match',
      'switch',
      'for',
      'while',
      'repeat',
      'do',
      'map',
      'set',
      'retry',
      'timeout',
      'try',
    };
    final headMatch =
        RegExp(r'^([A-Za-z_][A-Za-z0-9_]*)(?:\s|:)').firstMatch(trimmed);
    if (headMatch != null && blockStarters.contains(headMatch.group(1))) {
      return (hole, null);
    }
    var paren = 0;
    var bracket = 0;
    var brace = 0;
    for (var j = 0; j < hole.length; j++) {
      final c = hole[j];
      if (c == '"' || c == "'") {
        final delim = hole.startsWith(c * 3, j) ? c * 3 : c;
        j += delim.length;
        while (j < hole.length && !hole.startsWith(delim, j)) {
          if (hole[j] == '\\') j++;
          j++;
        }
        j += delim.length - 1;
        continue;
      }
      if (c == '(') {
        paren++;
      } else if (c == ')') {
        paren--;
      } else if (c == '[') {
        bracket++;
      } else if (c == ']') {
        bracket--;
      } else if (c == '{') {
        brace++;
      } else if (c == '}') {
        brace--;
      } else if (c == ':' && paren == 0 && bracket == 0 && brace == 0) {
        if (j + 1 < hole.length && hole[j + 1] == '=') {
          j++;
          continue;
        }
        final before = hole.substring(0, j).trimRight();
        if (before.isEmpty) continue;
        if (RegExp(r'(?:^|\s)(?:with\??|else)$').hasMatch(before)) {
          return (hole, null);
        }
        return (hole.substring(0, j), hole.substring(j + 1));
      }
    }
    return (hole, null);
  }

  WithExpression _parseWithBlock(
      Expression receiver, bool nullAware, SourceSpan startSpan) {
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final fields = <String>[];
    final values = <Expression>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      var fieldPath = name().lexeme;
      while (match(TokenKind.dot)) {
        fieldPath += '.${name().lexeme}';
      }
      fields.add(fieldPath);
      if (!match(TokenKind.colon) && !match(TokenKind.equals)) {
        fail('Expected : or =');
      }
      values.add(expression(bare: true));
      endLine();
    }
    expect(TokenKind.dedent, 'end of block');
    return WithExpression(
        receiver, fields, values, nullAware, extent(startSpan));
  }

  RegexLiteral _parseRegexLiteral(Token token) {
    final lexeme = token.lexeme;
    // Format from lexer: regex"..."flags | regex'...'flags | regex"""..."""flags | regex'''...'''flags
    if (!lexeme.startsWith('regex') || lexeme.length < 7) {
      throw CompilerException(
          'E006', 'Invalid regex literal: $lexeme', token.span);
    }
    final rest = lexeme.substring(5);
    final String quote;
    if (rest.startsWith('"""')) {
      quote = '"""';
    } else if (rest.startsWith("'''")) {
      quote = "'''";
    } else if (rest.startsWith('"')) {
      quote = '"';
    } else if (rest.startsWith("'")) {
      quote = "'";
    } else {
      throw CompilerException(
          'E006', 'Invalid regex literal: $lexeme', token.span);
    }
    final endQuoteIdx = rest.lastIndexOf(quote);
    if (endQuoteIdx < quote.length) {
      throw CompilerException('E006', 'Unterminated regex literal', token.span);
    }
    final pattern = rest.substring(quote.length, endQuoteIdx);
    final flags = rest.substring(endQuoteIdx + quote.length);
    return RegexLiteral(pattern, flags, token.span);
  }
}
