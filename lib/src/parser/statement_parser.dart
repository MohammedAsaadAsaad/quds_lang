part of '../parser.dart';

mixin _StatementParserMixin on _ParserBase {
  bool _canBeNamedBlockCallee(Expression value) =>
      value is Identifier ||
      value is MemberAccess ||
      value is TypeApplication ||
      value is CallExpression ||
      (value is AwaitExpression && _canBeNamedBlockCallee(value.operand));

  bool _endsWithBlock(Expression value) =>
      _blockCalls.contains(value) ||
      value is MapExpression ||
      value is SetExpression ||
      value is DoExpression ||
      value is WithExpression ||
      value is MatchExpression ||
      value is AwaitAllExpression ||
      value is AwaitRaceExpression ||
      value is AwaitSettledExpression ||
      value is AwaitIsolateExpression ||
      value is LoopExpression ||
      (value is WhereExpression && value.block) ||
      (value is RetryExpression && value.block) ||
      (value is TimeoutExpression && value.block) ||
      (value is IfExpression && !at(TokenKind.newline)) ||
      (value is Lambda &&
          ((value.body != null && !_inlineStatementLambdas.contains(value)) ||
              (value.expressionBody != null &&
                  _endsWithBlock(value.expressionBody!))));

  Token get current => tokens[index];

  Token peek([int n = 1]) => tokens[(index + n).clamp(0, tokens.length - 1)];

  bool at(TokenKind kind) => current.kind == kind;

  bool word(String value) =>
      at(TokenKind.identifier) && current.lexeme == value;

  Token take() => tokens[index++];

  bool match(TokenKind kind) {
    if (!at(kind)) return false;
    take();
    return true;
  }

  Never fail(String message, [SourceSpan? span]) =>
      throw CompilerException('E100', message, span ?? current.span);

  Token expect(TokenKind kind, String description) {
    if (!at(kind)) fail('Expected $description, found ${current.kind.name}');
    return take();
  }

  Token name() {
    final token = expect(TokenKind.identifier, 'identifier');
    const reserved = {
      'if',
      'else',
      'for',
      'in',
      'return',
      'var',
      'const',
      'shadow',
      'true',
      'false',
      'null',
      'and',
      'or',
      'not',
      'while',
      'break',
      'continue',
      'match',
      'switch',
      'class',
      'sealed',
      'use',
      'await',
      'async',
      'type',
    };
    if (reserved.contains(token.lexeme)) {
      fail('Reserved word cannot be a name', token.span);
    }
    return token;
  }

  /// Accepts any valid identifier name plus Quds-only keywords that are legal
  /// Dart named-parameter labels (e.g. `type:` in `Material(type: ...)` or
  /// `QudsWidgetPropSpec(type: ...)`).
  Token argumentLabel() {
    const interopLabels = {
      'type',
      'use',
      'match',
      'sealed',
      'async',
      'shadow',
      'and',
      'or',
      'not',
    };
    if (at(TokenKind.identifier) && interopLabels.contains(current.lexeme)) {
      return take();
    }
    return name();
  }

  SourceSpan extent(SourceSpan start) {
    final last = tokens[index == 0 ? 0 : index - 1].span;
    return SourceSpan(
        start.line, start.column, last.offset + last.length - start.offset,
        file: start.file, offset: start.offset);
  }

  void _finish() {
    if (errors.isEmpty) return;
    if (errors.length == 1) throw errors.single;
    throw CompilerException(errors.first.code,
        errors.map((error) => '$error').join('\n'), errors.first.span);
  }

  /// Index just after a `<...>` group, or `-1` when the brackets do not close.
  int _skipAngles(int start) {
    var depth = 0;
    for (var i = start; i < tokens.length; i++) {
      final kind = tokens[i].kind;
      if (kind == TokenKind.less) {
        depth++;
        continue;
      }
      final close = _angleCloseWidth(kind);
      if (close > 0) {
        depth -= close;
        if (depth == 0) return i + 1;
        if (depth < 0) return -1;
        continue;
      }
      if (kind == TokenKind.newline ||
          kind == TokenKind.indent ||
          kind == TokenKind.dedent ||
          kind == TokenKind.eof ||
          kind == TokenKind.number ||
          kind == TokenKind.string ||
          kind == TokenKind.plus ||
          kind == TokenKind.minus ||
          kind == TokenKind.star ||
          kind == TokenKind.slash ||
          kind == TokenKind.percent ||
          kind == TokenKind.equals ||
          kind == TokenKind.equalEqual ||
          kind == TokenKind.bangEqual ||
          kind == TokenKind.lessEqual ||
          kind == TokenKind.greaterEqual) {
        return -1;
      }
    }
    return -1;
  }

  Statement statement({bool topLevel = false, bool member = false}) {
    _suffixIf = false;
    if (_pending.isNotEmpty) return _pending.removeAt(0);
    final span = current.span;
    if (topLevel && at(TokenKind.colon) && peek().kind == TokenKind.colon) {
      return sectionHeader(span);
    }
    final notes = takeAnnotations();
    var topVisibility = '';
    if (topLevel &&
        word('internal') &&
        peek().kind != TokenKind.colon &&
        peek().kind != TokenKind.equals &&
        peek().kind != TokenKind.leftParen &&
        peek().kind != TokenKind.dot &&
        peek().kind != TokenKind.newline &&
        peek().kind != TokenKind.eof) {
      topVisibility = take().lexeme;
    }
    if (topLevel && topVisibility.isEmpty && word('use')) {
      return useImport(span);
    }
    if (topLevel && topVisibility.isEmpty && word('export')) {
      return exportDirective(span);
    }
    if (topLevel && topVisibility.isEmpty && word('part')) {
      return partDirective(span);
    }
    if (topVisibility.isEmpty && word('annotation')) {
      return annotationDeclaration(span);
    }
    if (word('decorator') && peek().kind == TokenKind.identifier) {
      take();
      return function(notes, visibility: topVisibility, isDecorator: true);
    }
    if (topLevel && topVisibility.isEmpty && word('config')) {
      return configDeclaration(span);
    }
    if (topLevel && word('augment') && peek().kind == TokenKind.identifier) {
      return typeDeclaration(span, notes,
          forced: 'augment', visibility: topVisibility);
    }
    if (word('extend')) {
      return extensionDeclaration(span, notes, visibility: topVisibility);
    }
    if (word('type') && peek().kind == TokenKind.identifier) {
      return typeForm(span, visibility: topVisibility);
    }
    if (word('unit') &&
        peek().kind == TokenKind.identifier &&
        (peek(2).kind == TokenKind.colon ||
            peek(2).lexeme == 'wraps' ||
            peek(2).kind == TokenKind.equals)) {
      return unitDeclaration(span, visibility: topVisibility);
    }
    if (word('bijection') &&
        peek().kind == TokenKind.identifier &&
        (peek(2).kind == TokenKind.colon ||
            peek(2).kind == TokenKind.leftParen)) {
      return bijectionDeclaration(span, visibility: topVisibility);
    }
    if (word('flags') &&
        peek().kind == TokenKind.identifier &&
        peek(2).kind == TokenKind.colon) {
      return flagsDeclaration(span, visibility: topVisibility);
    }
    if (word('enum')) {
      return enumDeclaration(span, notes, visibility: topVisibility);
    }
    if (word('sealed') && peek().lexeme == 'type') {
      return typeDeclaration(span, notes, visibility: topVisibility);
    }
    final modifiers = <String>[];
    const modifierWords = {
      'abstract',
      'base',
      'interface',
      'final',
      'sealed',
      'mixin',
      'value',
      'singleton',
    };
    while (modifierWords.contains(current.lexeme)) {
      final next = peek().lexeme;
      if (next != 'class' && !modifierWords.contains(next)) break;
      modifiers.add(take().lexeme);
    }
    if (word('mixin')) {
      return mixinDeclaration(span, notes,
          modifiers: modifiers, visibility: topVisibility);
    }
    if (word('interface') && peek().kind == TokenKind.identifier) {
      take();
      return typeDeclaration(span, notes,
          forced: 'interface', visibility: topVisibility);
    }
    if (word('class') || modifiers.isNotEmpty) {
      return typeDeclaration(span, notes,
          modifiers: modifiers, visibility: topVisibility);
    }
    if (topLevel &&
        word('external') &&
        functionAhead(from: index + 1, allowBodyless: true)) {
      take();
      return function(notes, visibility: topVisibility, isExternal: true);
    }
    if (functionAhead()) return function(notes, visibility: topVisibility);
    if (topVisibility.isNotEmpty) {
      fail('internal must precede a declaration', span);
    }
    if (notes.isNotEmpty) {
      fail('Annotation is not attached to a declaration', span);
    }
    if (word('if')) return ifStatement();
    if ((word('test') || word('group')) && peek().kind == TokenKind.string) {
      return testDeclaration(span);
    }
    if (word('await') && peek().lexeme == 'for') {
      take();
      return forStatement(span, awaiting: true);
    }
    if (word('watch')) {
      take();
      final value = expression();
      return WatchStatement(value, block(), extent(span));
    }
    if (word('batch') && peek().kind == TokenKind.colon) {
      take();
      return BatchStatement(block(), extent(span));
    }
    if (word('for')) return forStatement(span);
    if (word('try')) return tryStatement(span);
    if (word('ensure') &&
        (peek().kind == TokenKind.bang ||
            (!functionAhead() &&
                peek().kind != TokenKind.equals &&
                peek().kind != TokenKind.colon &&
                peek().kind != TokenKind.dot))) {
      fail(
          'ensure / ensure! contracts must appear at the start of the function body before any statements',
          span);
    }
    if (word('require') || word('check') || word('assert')) {
      final kind = take().lexeme;
      final condition = expression(bare: true);
      Expression? message;
      if (match(TokenKind.comma)) message = expression(bare: true);
      return finishLine(RequireStatement(condition, extent(span),
          message: message, kind: kind, source: _snippet(condition.span)));
    }
    if (word('task') && peek().lexeme == 'group') {
      return taskGroup(span);
    }
    if (word('spawn')) {
      throw CompilerException(
          'E107', 'spawn is only valid inside task group', span);
    }
    if (word('throw')) {
      take();
      final value = expression(bare: true);
      return finishLine(ThrowStatement(value, extent(span)));
    }
    if (word('raise') && peek().kind == TokenKind.identifier) {
      take();
      final eventName = name();
      final arguments = at(TokenKind.leftParen)
          ? call(Identifier(eventName.lexeme, eventName.span)).arguments
          : const <Argument>[];
      return finishLine(
          RaiseStatement(eventName.lexeme, arguments, extent(span)));
    }
    if (word('rethrow')) {
      take();
      return finishLine(RethrowStatement(extent(span)));
    }
    if (word('yield')) {
      take();
      final star = match(TokenKind.star);
      final value = expression(bare: true);
      return finishLine(YieldStatement(value, star, extent(span)));
    }
    if (word('repeat')) return repeatStatement(span);
    if (word('once') && peek().kind == TokenKind.colon) {
      take();
      return OnceStatement(suite(), extent(span));
    }
    if (word('result')) {
      take();
      final value = expression(bare: true);
      return finishLine(ResultStatement(value, extent(span)));
    }
    if (word('while')) return whileStatement(span);
    if (word('when') && !Parser.assignments.contains(peek().kind)) {
      take();
      final condition = expression();
      return WhenStatement(condition, block(topLevel: topLevel), extent(span));
    }
    if (word('using')) return usingStatement(span);
    if (word('lock') &&
        !Parser.assignments.contains(peek().kind) &&
        peek().kind != TokenKind.leftParen &&
        peek().kind != TokenKind.colon &&
        peek().kind != TokenKind.dot) {
      return lockStatement(span);
    }
    if (word('guard') &&
        !Parser.assignments.contains(peek().kind) &&
        peek().kind != TokenKind.leftParen &&
        peek().kind != TokenKind.colon &&
        peek().kind != TokenKind.dot) {
      return guardStatement(span);
    }
    if (word('defer') && !Parser.assignments.contains(peek().kind)) {
      take();
      final value = expression(bare: true);
      return finishLine(DeferStatement(value, extent(span)));
    }
    if (word('break') || word('continue')) {
      final keyword = take().lexeme;
      String? label;
      Expression? value;
      final labeled = at(TokenKind.identifier) &&
          !word('if') &&
          _openLabels.contains(current.lexeme) &&
          !_continuesBreakValue();
      if (labeled) {
        label = name().lexeme;
      } else if (keyword == 'break' && startsExpression()) {
        value = expression(bare: true);
      } else if (at(TokenKind.identifier) && !word('if')) {
        label = name().lexeme;
      }
      return finishLine(keyword == 'break'
          ? BreakStatement(label, extent(span), value: value)
          : ContinueStatement(label, extent(span)));
    }
    if (word('label')) {
      take();
      final label = name().lexeme;
      endLine();
      _openLabels.add(label);
      final child = statement();
      _openLabels.removeLast();
      return LabelStatement(label, child, extent(span));
    }
    if (word('match') || word('switch')) return matchStatement(span);
    if (guardDestructureAhead()) {
      return destructure(span);
    }
    if (word('var') &&
        (peek().kind == TokenKind.leftParen ||
            peek().kind == TokenKind.leftBracket) &&
        destructureAhead(offset: 1)) {
      take();
      final d = destructure(span, mutable: true);
      return _ownsLine(d.value) || d.elseBody != null ? d : finishLine(d);
    }
    if ((at(TokenKind.leftParen) || at(TokenKind.leftBracket)) &&
        destructureAhead()) {
      final d = destructure(span);
      return _ownsLine(d.value) || d.elseBody != null ? d : finishLine(d);
    }
    if (commaAssignAhead()) return finishLine(parallelAssign(span));
    if (word('return')) {
      take();
      if (word('if')) return finishLine(ReturnStatement(null, extent(span)));
      var value = at(TokenKind.newline) ? null : expression(bare: true);
      if (value is Identifier &&
          at(TokenKind.colon) &&
          (value.name == 'map' || value.name == 'set')) {
        value = collectionLiteral(value.name, value.span);
      } else if (value != null &&
          at(TokenKind.colon) &&
          peek().kind == TokenKind.newline) {
        value = namedBlock(value);
      }
      final returned = ReturnStatement(value, extent(span));
      if (value != null && _endsWithBlock(value)) {
        return returned;
      }
      return finishLine(returned);
    }
    var mode = BindingMode.inferred;
    var requireInitializer = false;
    if (word('state')) {
      take();
      mode = BindingMode.state;
    } else if (word('computed')) {
      take();
      mode = BindingMode.computed;
    } else if (word('lazy') &&
        peek().kind == TokenKind.identifier &&
        (peek(2).kind == TokenKind.equals || peek(2).kind == TokenKind.colon)) {
      take();
      mode = BindingMode.lateFinal;
      requireInitializer = true;
    }
    if (word('late')) {
      take();
      if (word('var')) {
        take();
        mode = BindingMode.lateMutable;
      } else {
        mode = BindingMode.lateFinal;
      }
    }
    if (word('var') || word('const') || word('shadow')) {
      final keyword = take().lexeme;
      if (keyword == 'shadow' && word('var')) {
        take();
        mode = BindingMode.shadowMutable;
      } else {
        mode = switch (keyword) {
          'var' => BindingMode.mutable,
          'const' => BindingMode.constant,
          _ => BindingMode.shadow,
        };
      }
    }
    final bindingAhead = at(TokenKind.identifier) &&
        (Parser.assignments.contains(peek().kind) ||
            peek().kind == TokenKind.colon &&
                (peek(2).kind == TokenKind.identifier ||
                    peek(2).kind == TokenKind.leftParen));
    if (bindingAhead || mode != BindingMode.inferred) {
      final bindings = _bindingLine(span, mode);
      if (requireInitializer && bindings.any((b) => b.open)) {
        fail('lazy binding requires an initializer (= expression)', span);
      }
      _pending.addAll(bindings.skip(1));
      if (_suffixIf && word('if')) {
        if (bindings.length != 1) {
          fail('A trailing condition follows one statement');
        }
        return finishLine(bindings.first);
      }
      return bindings.first;
    }
    if (word('this') &&
        peek().kind == TokenKind.dot &&
        peek(2).kind == TokenKind.identifier &&
        Parser.assignments.contains(peek(3).kind)) {
      final token = take();
      take();
      final member = name();
      final operator = take().lexeme;
      final value = expression(bare: true);
      return finishLine(MemberAssignment(ThisExpression(token.span),
          member.lexeme, operator, value, extent(span)));
    }
    if (at(TokenKind.identifier) &&
        peek().kind == TokenKind.dot &&
        peek(2).kind == TokenKind.identifier &&
        Parser.assignments.contains(peek(3).kind)) {
      final object = name();
      take();
      final member = name();
      final operator = take().lexeme;
      final value = expression(bare: true);
      return finishLine(MemberAssignment(Identifier(object.lexeme, object.span),
          member.lexeme, operator, value, extent(span)));
    }
    var value = expression(bare: true);
    if (value is MultiIndexExpression &&
        Parser.assignments.contains(current.kind)) {
      if (value.nullAware) fail('Cannot assign through ?[');
      if (value.axes.any((a) => a.isSlice)) {
        fail('Cannot assign to a multidimensional slice');
      }
      Expression nested = value.object;
      for (final axis in value.axes) {
        nested = IndexExpression(nested, axis.start!, extent(span));
      }
      value = nested;
    }
    if (value is IndexExpression && Parser.assignments.contains(current.kind)) {
      if (value.nullAware) fail('Cannot assign through ?[');
      final operator = take().lexeme;
      final written = finishBlockValue(expression(bare: true));
      final assigned = IndexAssignment(value, operator, written, extent(span));
      return _suffixIf && word('if') ? finishLine(assigned) : assigned;
    }
    if (value is MemberAccess && Parser.assignments.contains(current.kind)) {
      if (value.nullAware) fail('Cannot assign through ?.');
      final operator = take().lexeme;
      final written = expression(bare: true);
      return finishLine(MemberAssignment(
          value.object, value.name, operator, written, extent(span)));
    }
    value = finishBlockValue(value);
    final written = ExpressionStatement(value, extent(span));
    if (_suffixIf && word('if')) return finishLine(written);
    return written;
  }

  /// `var whole = 0.0, fraction = 0.0` is two bindings. The keyword applies to
  /// every name. A block value ends the line, and a trailing comma is an error.
  List<Binding> _bindingLine(SourceSpan span, BindingMode mode) {
    final bindings = <Binding>[];
    while (true) {
      final start = bindings.isEmpty ? span : current.span;
      final bindingName = name();
      String? type;
      if (match(TokenKind.colon)) type = typeName();
      if (!Parser.assignments.contains(current.kind)) {
        if (mode == BindingMode.lateFinal || mode == BindingMode.lateMutable) {
          bindings.add(Binding(bindingName.lexeme, mode, type, '=',
              Literal(null, bindingName.span), extent(start),
              open: true));
          if (match(TokenKind.comma)) continue;
          endLine();
          return bindings;
        }
        fail('Expected binding initializer or assignment');
      }
      final operator = take().lexeme;
      var value = expression(bare: true);
      if (!_ownsLine(value) && match(TokenKind.comma)) {
        bindings.add(Binding(
            bindingName.lexeme, mode, type, operator, value, extent(start)));
        continue;
      }
      value = finishBlockValue(value);
      bindings.add(Binding(
          bindingName.lexeme, mode, type, operator, value, extent(start)));
      return bindings;
    }
  }

  bool _ownsLine(Expression value) {
    if (value is DoExpression ||
        value is WithExpression ||
        value is MatchExpression ||
        value is AwaitAllExpression ||
        value is AwaitRaceExpression ||
        value is AwaitSettledExpression ||
        value is AwaitIsolateExpression ||
        value is LoopExpression ||
        value is WhereExpression && value.block ||
        value is RetryExpression && value.block ||
        value is TimeoutExpression && value.block ||
        value is MapExpression ||
        value is SetExpression ||
        value is Lambda &&
            value.body != null &&
            !_inlineStatementLambdas.contains(value)) {
      return true;
    }
    if (value is CallExpression) {
      if (at(TokenKind.newline)) return false;
      return value.arguments.any((argument) => _ownsLine(argument.value));
    }
    return false;
  }

  Expression finishBlockValue(Expression value) {
    if (at(TokenKind.colon) &&
        value is Identifier &&
        (value.name == 'map' || value.name == 'set')) {
      return collectionLiteral(value.name, value.span);
    }
    if (at(TokenKind.colon) && value is MemberAccess && value.name == 'add') {
      final body = suite();
      final handler = Lambda(const [], null, body, extent(value.span));
      return CallExpression(
          value, [Argument(null, handler, handler.span)], extent(value.span));
    }
    if (at(TokenKind.colon)) return namedBlock(value);
    if (value is DoExpression ||
        value is WithExpression ||
        value is MatchExpression ||
        value is AwaitAllExpression ||
        value is AwaitRaceExpression ||
        value is AwaitSettledExpression ||
        value is AwaitIsolateExpression ||
        _ownsLine(value)) {
      return value;
    }
    if (value is IfExpression && !at(TokenKind.newline)) return value;
    if (word('if')) {
      _suffixIf = true;
      return value;
    }
    _suffixIf = false;
    endLine();
    return value;
  }

  Expression finishCollection(Expression value, {required bool terminated}) {
    if (value is Identifier &&
        (value.name == 'map' || value.name == 'set') &&
        at(TokenKind.colon)) {
      return collectionLiteral(value.name, value.span);
    }
    if (terminated && at(TokenKind.colon)) return namedBlock(value);
    if (terminated) endLine();
    return value;
  }

  String intersection() {
    var result = typeAtom();
    while (at(TokenKind.amp)) {
      take();
      result = '$result & ${typeAtom()}';
    }
    return result;
  }

  TaskGroupStatement taskGroup(SourceSpan span) {
    take();
    take();
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'task group');
    final children = <Node>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      if (word('task') && peek().lexeme == 'group') {
        children.add(taskGroup(current.span));
        continue;
      }
      if (!word('spawn')) fail('task group contains spawn');
      take();
      children.add(expression(bare: true));
      endLine();
    }
    expect(TokenKind.dedent, 'end of task group');
    return TaskGroupStatement(children, extent(span));
  }

  /// `where T is Numeric` sets the bound. `Numeric` means `num`.
  void _whereClause(List<TypeParameter> parameters) {
    if (!word('where')) return;
    take();
    do {
      final parameter = name();
      if (!word('is')) fail('Expected is');
      take();
      final boundName = name().lexeme;
      final bound = boundName == 'Numeric' ? 'num' : boundName;
      final index =
          parameters.indexWhere((item) => item.name == parameter.lexeme);
      if (index < 0) {
        fail('Unknown type parameter ${parameter.lexeme}', parameter.span);
      }
      final current = parameters[index];
      parameters[index] = TypeParameter(current.name, current.span,
          variance: current.variance, bound: bound);
    } while (match(TokenKind.comma));
  }

  /// Tokens of [span], separated by spaces. Indentation is not part of the text.
  String _snippet(SourceSpan span) {
    final parts = <String>[];
    for (final token in tokens) {
      if (token.kind == TokenKind.newline ||
          token.kind == TokenKind.indent ||
          token.kind == TokenKind.dedent ||
          token.kind == TokenKind.eof) {
        continue;
      }
      final start = token.span.offset;
      if (start + token.span.length <= span.offset) continue;
      if (start >= span.offset + span.length) break;
      if (token.lexeme.isEmpty) continue;
      parts.add(token.lexeme);
    }
    return parts.join(' ');
  }

  /// `>>` and `>>>` are one token. In a type argument they close two or three
  /// argument lists, one `>` at a time.
  int _angleCloseWidth(TokenKind kind) => switch (kind) {
        TokenKind.greater => 1,
        TokenKind.shiftRight => 2,
        TokenKind.unsignedShiftRight => 3,
        _ => 0,
      };

  Statement forStatement(SourceSpan span,
      {bool awaiting = false,
      bool keywordTaken = false,
      bool asValue = false}) {
    if (!keywordTaken) take();
    if (at(TokenKind.leftParen) &&
        peek().kind == TokenKind.identifier &&
        peek(2).kind == TokenKind.comma &&
        peek(3).kind == TokenKind.identifier &&
        peek(4).kind == TokenKind.rightParen &&
        peek(5).lexeme == 'in') {
      take(); // (
      final first = name();
      take(); // ,
      final second = name();
      take(); // )
      take(); // in
      final iterable = expression();
      Expression? step;
      if (word('step')) {
        take();
        step = expression();
      }
      final body = block();
      final elseBody = asValue ? const <Statement>[] : _statementElse();
      return ForStatement(second.lexeme, iterable, body, extent(span),
          awaiting: awaiting,
          index: first.lexeme,
          step: step,
          elseBody: elseBody);
    }
    // Multi-variable parenthesized record/tuple pattern or list pattern before `in`:
    // e.g. `for (n, L, W, c, s) in layers:`, `for (x: a, y: b) in pts:`, `for [a, b, c] in rows:`
    if ((at(TokenKind.leftParen) || at(TokenKind.leftBracket)) &&
        _forPatternInAhead()) {
      final patSpan = current.span;
      final parsedPattern = patternLiteral();
      if (!word('in')) fail('Expected in');
      take();
      final iterable = expression();
      Expression? step;
      if (word('step')) {
        take();
        step = expression();
      }
      final body = block();
      final elseBody = asValue ? const <Statement>[] : _statementElse();
      final synthName = '__quds_for_item_${span.offset}';
      final destruct = DestructureStatement(
        parsedPattern,
        Identifier(synthName, patSpan),
        parsedPattern.span,
        declareNew: true,
      );
      return ForStatement(
        synthName,
        iterable,
        [destruct, ...body],
        extent(span),
        awaiting: awaiting,
        step: step,
        elseBody: elseBody,
      );
    }
    if (at(TokenKind.identifier) &&
        (peek().lexeme == 'in' || peek().kind == TokenKind.comma)) {
      final patStart = current.span;
      final firstTok = name();
      if (match(TokenKind.comma)) {
        final secondTok = name();
        // 3+ unparenthesized comma-separated bindings: `for n, L, W, c, s in layers:`
        if (at(TokenKind.comma)) {
          final fields = <Pattern>[
            firstTok.lexeme == '_'
                ? WildcardPattern(firstTok.span)
                : BindingPattern(firstTok.lexeme, firstTok.span),
            secondTok.lexeme == '_'
                ? WildcardPattern(secondTok.span)
                : BindingPattern(secondTok.lexeme, secondTok.span),
          ];
          while (match(TokenKind.comma)) {
            if (word('in')) break;
            final tok = name();
            fields.add(tok.lexeme == '_'
                ? WildcardPattern(tok.span)
                : BindingPattern(tok.lexeme, tok.span));
          }
          final patSpan = extent(patStart);
          if (!word('in')) fail('Expected in');
          take();
          final iterable = expression();
          Expression? step;
          if (word('step')) {
            take();
            step = expression();
          }
          final body = block();
          final elseBody = asValue ? const <Statement>[] : _statementElse();
          final synthName = '__quds_for_item_${span.offset}';
          final pattern = ConstructorPattern(
            '',
            fields,
            List<String?>.filled(fields.length, null),
            patSpan,
          );
          final destruct = DestructureStatement(
            pattern,
            Identifier(synthName, patSpan),
            patSpan,
            declareNew: true,
          );
          return ForStatement(
            synthName,
            iterable,
            [destruct, ...body],
            extent(span),
            awaiting: awaiting,
            step: step,
            elseBody: elseBody,
          );
        }
        if (!word('in')) fail('Expected in');
        take();
        final iterable = expression();
        Expression? step;
        if (word('step')) {
          take();
          step = expression();
        }
        final body = block();
        final elseBody = asValue ? const <Statement>[] : _statementElse();
        return ForStatement(secondTok.lexeme, iterable, body, extent(span),
            awaiting: awaiting,
            index: firstTok.lexeme,
            step: step,
            elseBody: elseBody);
      }
      if (!word('in')) fail('Expected in');
      take();
      final iterable = expression();
      Expression? step;
      if (word('step')) {
        take();
        step = expression();
      }
      final body = block();
      final elseBody = asValue ? const <Statement>[] : _statementElse();
      return ForStatement(firstTok.lexeme, iterable, body, extent(span),
          awaiting: awaiting, step: step, elseBody: elseBody);
    }
    if (awaiting) fail('await for expects one name');
    final initSpan = current.span;
    var mode = BindingMode.inferred;
    if (word('var')) {
      take();
      mode = BindingMode.mutable;
    }
    final bindingName = name();
    String? type;
    if (match(TokenKind.colon)) type = typeName();
    if (!match(TokenKind.equals)) fail('Expected =');
    final value = expression();
    final init =
        Binding(bindingName.lexeme, mode, type, '=', value, extent(initSpan));
    if (!word('while')) fail('Expected while');
    take();
    final condition = expression();
    Expression? step;
    if (word('step')) {
      take();
      step = stepExpression();
    }
    final body = block();
    final elseBody = asValue ? const <Statement>[] : _statementElse();
    return CForStatement(init, condition, step, body, extent(span),
        elseBody: elseBody);
  }

  /// Checks whether the current `(` or `[` starts a balanced pattern followed by `in`.
  bool _forPatternInAhead() {
    final open = current.kind;
    final close = open == TokenKind.leftParen
        ? TokenKind.rightParen
        : TokenKind.rightBracket;
    var depth = 0;
    for (var j = index; j < tokens.length; j++) {
      final k = tokens[j].kind;
      if (k == TokenKind.newline || k == TokenKind.eof) return false;
      if (k == open) {
        depth++;
      } else if (k == close) {
        depth--;
        if (depth == 0) {
          return j + 1 < tokens.length &&
              tokens[j + 1].kind == TokenKind.identifier &&
              tokens[j + 1].lexeme == 'in';
        }
      }
    }
    return false;
  }

  Statement repeatStatement(SourceSpan span,
      {bool keywordTaken = false, bool asValue = false}) {
    if (!keywordTaken) take();
    if (at(TokenKind.colon)) {
      final body = block();
      if (!word('while')) fail('Expected while');
      take();
      final condition = expression();
      endLine();
      final elseBody = asValue ? const <Statement>[] : _statementElse();
      return RepeatStatement(body, condition, extent(span), elseBody: elseBody);
    }
    final count = expression();
    final body = suite();
    final elseBody = asValue ? const <Statement>[] : _statementElse();
    return RepeatStatement(body, null, extent(span),
        count: count, elseBody: elseBody);
  }

  /// `:: graph`, `:: graph::weighted`, or a bare `::` back to the library root.
  Statement sectionHeader(SourceSpan span) {
    take();
    take();
    if (at(TokenKind.newline) || at(TokenKind.eof)) {
      if (at(TokenKind.newline)) endLine();
      return SectionDeclaration('', extent(span));
    }
    final parts = <String>[name().lexeme];
    while (at(TokenKind.colon) && peek().kind == TokenKind.colon) {
      take();
      take();
      parts.add(name().lexeme);
    }
    endLine();
    return SectionDeclaration(parts.join('::'), extent(span));
  }

  (List<String>, List<String>) _combinators() {
    final show = <String>[];
    final hide = <String>[];
    while (word('show') || word('hide')) {
      final hiding = word('hide');
      take();
      final target = hiding ? hide : show;
      target.add(name().lexeme);
      while (match(TokenKind.comma)) {
        target.add(name().lexeme);
      }
    }
    return (show, hide);
  }

  String _stripUri(String uri) {
    if (uri.length >= 2 &&
        ((uri.startsWith('"') && uri.endsWith('"')) ||
            (uri.startsWith("'") && uri.endsWith("'")))) {
      return uri.substring(1, uri.length - 1);
    }
    return uri;
  }

  PartDirective partDirective(SourceSpan span) {
    take();
    final of = word('of');
    if (of) take();
    // Quoted paths retain their literal spelling for backward compatibility.
    // Unquoted module paths follow the same dotted normalization as use/export.
    final quoted = at(TokenKind.string);
    final raw = readUri(combinators: false);
    final uri = quoted ? raw : normalizeImportUri(raw);
    endLine();
    return PartDirective(uri, of, extent(span));
  }

  String readUri({bool combinators = true}) {
    if (at(TokenKind.string)) {
      final token = take().lexeme;
      return token.length >= 2 ? token.substring(1, token.length - 1) : token;
    }
    final buffer = StringBuffer();
    while (!at(TokenKind.newline) && !at(TokenKind.eof)) {
      if (combinators &&
          buffer.isNotEmpty &&
          (word('as') || word('when') || word('show') || word('hide'))) {
        break;
      }
      if (combinators && buffer.isEmpty && (word('as') || word('when'))) break;
      buffer.write(take().lexeme);
    }
    if (buffer.isEmpty) fail('Expected a uri');
    return buffer.toString();
  }

  UsingStatement usingStatement(SourceSpan span) {
    take();
    final async = word('async');
    if (async) take();
    final entries = <(Token, Expression)>[];
    do {
      final resource = name();
      expect(TokenKind.equals, '=');
      final value = expression();
      entries.add((resource, value));
    } while (match(TokenKind.comma));
    final isBlock = at(TokenKind.colon);
    var body = isBlock ? block() : const <Statement>[];
    if (!isBlock) endLine();
    final fullSpan = extent(span);
    late UsingStatement result;
    for (var i = entries.length - 1; i >= 0; i--) {
      final (resource, value) = entries[i];
      result = UsingStatement(
        resource.lexeme,
        value,
        body,
        fullSpan,
        async: async,
        scoped: !isBlock,
      );
      body = [result];
    }
    return result;
  }

  void _checkModifiers(List<String> modifiers, SourceSpan span) {
    if (modifiers.toSet().length != modifiers.length) {
      throw CompilerException('E720', 'Class modifiers are repeated', span);
    }
    const extras = {'abstract', 'value', 'singleton'};
    const core = {'base', 'interface', 'final', 'sealed', 'mixin'};
    if (modifiers
        .any((item) => !extras.contains(item) && !core.contains(item))) {
      throw CompilerException(
          'E720', 'Class modifiers are not a combination Dart accepts', span);
    }
    final chosen = modifiers.where(core.contains).toSet();
    final legal = chosen.length <= 1 ||
        chosen.length == 2 &&
            chosen.contains('base') &&
            chosen.contains('mixin');
    if (!legal || chosen.contains('sealed') && modifiers.contains('abstract')) {
      throw CompilerException(
          'E720', 'Class modifiers are not a combination Dart accepts', span);
    }
  }

  (List<FieldDeclaration>, List<FunctionDeclaration>) typeMembers(
      List<Metadata> notes) {
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final fields = <FieldDeclaration>[];
    final methods = <FunctionDeclaration>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      if (functionAhead()) {
        methods.add(function(notes));
        continue;
      }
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
      fields.add(FieldDeclaration(fieldName.lexeme, fieldType, false,
          requiredField || initializer == null, initializer, fieldName.span));
    }
    expect(TokenKind.dedent, 'end of block');
    return (fields, methods);
  }

  Statement whileStatement(SourceSpan span,
      {bool keywordTaken = false, bool asValue = false}) {
    if (!keywordTaken) take();
    if (word('let') &&
        peek().kind == TokenKind.identifier &&
        peek(2).kind == TokenKind.equals) {
      take();
      final bound = name();
      expect(TokenKind.equals, '=');
      final value = expression();
      final body = block();
      final elseBody = asValue ? const <Statement>[] : _statementElse();
      return WhileStatement(value, body, extent(span),
          letName: bound.lexeme, elseBody: elseBody);
    }
    final condition = expression(typeTest: false);
    if (word('is')) {
      take();
      final pattern = patternLiteral();
      final body = block();
      final elseBody = asValue ? const <Statement>[] : _statementElse();
      return WhileStatement(condition, body, extent(span),
          pattern: pattern, elseBody: elseBody);
    }
    final body = block();
    final elseBody = asValue ? const <Statement>[] : _statementElse();
    return WhileStatement(condition, body, extent(span), elseBody: elseBody);
  }

  /// `else:` after a loop statement. `else if` stays an if-statement form.
  List<Statement> _statementElse() {
    if (!word('else')) return const [];
    take();
    if (word('if')) fail('A loop else is a block');
    return suite();
  }

  /// `else:` after a loop expression. One expression, indented or on the line.
  Expression? _valueElse() {
    if (!word('else')) return null;
    take();
    final value = suiteExpression();
    if (at(TokenKind.newline)) endLine();
    return value;
  }

  Expression _loopValue(Token token) {
    final Statement loop;
    if (token.lexeme == 'for') {
      loop = forStatement(token.span, keywordTaken: true, asValue: true);
    } else if (token.lexeme == 'while') {
      loop = whileStatement(token.span, keywordTaken: true, asValue: true);
    } else {
      loop = repeatStatement(token.span, keywordTaken: true, asValue: true);
    }
    return LoopExpression(loop, _valueElse(), extent(token.span));
  }

  /// An active label followed by more expression syntax is a value, not a label.
  bool _continuesBreakValue() {
    final next = peek();
    return next.kind != TokenKind.newline &&
        next.kind != TokenKind.dedent &&
        next.kind != TokenKind.eof &&
        next.kind != TokenKind.comma &&
        next.lexeme != 'if' &&
        next.lexeme != 'else';
  }

  /// A trailing `if` guards [node]. The condition, including `let` and `is`,
  /// is parsed before the newline.
  Statement finishLine(Statement node) {
    _suffixIf = false;
    if (!word('if')) {
      endLine();
      return node;
    }
    take();
    if (word('let') &&
        peek().kind == TokenKind.identifier &&
        peek(2).kind == TokenKind.equals) {
      take();
      final bound = name();
      expect(TokenKind.equals, '=');
      final value = expression(bare: true);
      final alternate = _guardElse();
      endLine();
      return GuardedStatement(node, value, extent(node.span),
          letName: bound.lexeme, alternate: alternate);
    }
    final condition = expression(typeTest: false);
    if (word('is')) {
      take();
      final pattern = patternLiteral();
      final alternate = _guardElse();
      endLine();
      return GuardedStatement(node, condition, extent(node.span),
          pattern: pattern, alternate: alternate);
    }
    final alternate = _guardElse();
    endLine();
    return GuardedStatement(node, condition, extent(node.span),
        alternate: alternate);
  }

  /// The expression after a same-line `else` on a trailing condition.
  Expression? _guardElse() {
    if (!word('else')) return null;
    take();
    return expression(bare: true);
  }

  bool commaAssignAhead() {
    if (word('var') ||
        word('const') ||
        word('late') ||
        word('state') ||
        word('computed')) {
      return false;
    }
    if (!at(TokenKind.identifier) && !word('shadow')) return false;
    var depth = 0;
    var comma = false;
    for (var j = index; j < tokens.length; j++) {
      final kind = tokens[j].kind;
      if (kind == TokenKind.leftParen ||
          kind == TokenKind.leftBracket ||
          kind == TokenKind.less) {
        depth++;
      }
      if (kind == TokenKind.rightParen ||
          kind == TokenKind.rightBracket ||
          kind == TokenKind.greater) {
        depth--;
      }
      if (depth == 0 && kind == TokenKind.comma) comma = true;
      if (depth == 0 && kind == TokenKind.equals) return comma;
      if (depth == 0 && kind == TokenKind.newline) return false;
      if (depth < 0) return false;
    }
    return false;
  }

  ParallelAssignment parallelAssign(SourceSpan span) {
    final targets = <Pattern>[];
    while (true) {
      if (word('shadow')) {
        take();
        final bound = name();
        targets.add(BindingPattern(bound.lexeme, bound.span, shadow: true));
      } else if (at(TokenKind.identifier) && current.lexeme == '_') {
        targets.add(WildcardPattern(take().span));
      } else {
        final bound = name();
        targets.add(BindingPattern(bound.lexeme, bound.span));
      }
      if (!match(TokenKind.comma) || at(TokenKind.equals)) break;
    }
    expect(TokenKind.equals, '=');
    final values = <Expression>[expression(bare: true)];
    while (match(TokenKind.comma) && !at(TokenKind.newline)) {
      values.add(expression(bare: true));
    }
    return ParallelAssignment(targets, values, extent(span));
  }

  Statement guardStatement(SourceSpan span) {
    take();
    if (word('let') &&
        peek().kind == TokenKind.identifier &&
        peek(2).kind == TokenKind.equals) {
      take();
      final bound = name();
      expect(TokenKind.equals, '=');
      final value = expression(bare: true);
      if (!word('else')) fail('guard requires else:');
      take();
      final elseBody = suite();
      return DestructureStatement(
          NullCheckPattern(
              BindingPattern(bound.lexeme, bound.span), bound.span),
          value,
          extent(span),
          elseBody: elseBody);
    }
    final savedStart = index;
    var condition = expression(typeTest: false);
    if (word('is')) {
      take();
      try {
        final pattern = patternLiteral();
        final isPlainTypeOnly = pattern is TypedPattern && pattern.name == null;
        if (!isPlainTypeOnly && word('else')) {
          take();
          final elseBody = suite();
          return DestructureStatement(
            pattern,
            condition,
            extent(span),
            elseBody: elseBody,
          );
        }
      } on CompilerException {
        // Fall back to standard boolean expression guard.
      }
      index = savedStart;
      condition = expression(bare: true);
    } else if (word('as')) {
      index = savedStart;
      condition = expression(bare: true);
    }
    if (!word('else')) fail('guard requires else:');
    take();
    final elseBody = suite();
    return GuardStatement(condition, elseBody, extent(span));
  }

  MatchStatement matchStatement(SourceSpan span) {
    take();
    final value = expression();
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final arms = <MatchArm>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final armSpan = current.span;
      String? armLabel;
      if (word('label')) {
        take();
        armLabel = name().lexeme;
        if (at(TokenKind.colon) && peek().kind == TokenKind.newline) {
          take();
          endLine();
        } else if (at(TokenKind.newline)) {
          endLine();
        }
      }
      final pattern = patternLiteral();
      Expression? guard;
      if (word('when')) {
        take();
        guard = expression();
      }
      final body = block();
      arms.add(MatchArm(pattern, body, extent(armSpan),
          guard: guard, label: armLabel));
    }
    expect(TokenKind.dedent, 'end of block');
    return MatchStatement(value, arms, extent(span));
  }

  bool relationalAhead() =>
      at(TokenKind.less) ||
      at(TokenKind.lessEqual) ||
      at(TokenKind.greater) ||
      at(TokenKind.greaterEqual) ||
      at(TokenKind.equalEqual) ||
      at(TokenKind.bangEqual);

  FieldDeclaration staticConstant({String visibility = ''}) {
    take();
    final fieldName = name();
    var type = '<infer>';
    if (match(TokenKind.colon)) type = typeName();
    expect(TokenKind.equals, '=');
    final value = expression(bare: true);
    endLine();
    return FieldDeclaration(
        fieldName.lexeme, type, false, false, value, fieldName.span,
        visibility: visibility, isStatic: true, isConst: true);
  }

  Statement tryStatement(SourceSpan span) {
    take();
    if (!at(TokenKind.colon)) {
      final operand = expression();
      if (!word('else')) fail('try expression requires else');
      take();
      final fallback = expression(bare: true);
      endLine();
      return ExpressionStatement(
          TryExpression(operand, fallback, extent(span)), extent(span));
    }
    final body = block();
    final catches = <CatchClause>[];
    while (word('catch')) {
      final token = take();
      final caught = name();
      String? type;
      String? trace;
      if (match(TokenKind.comma)) {
        trace = name().lexeme;
      } else if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
        take();
        type = typeName();
        if (match(TokenKind.comma)) trace = name().lexeme;
      }
      catches.add(
          CatchClause(caught.lexeme, type, trace, block(), extent(token.span)));
    }
    final elseBody = <Statement>[];
    if (word('else')) {
      if (catches.isEmpty) fail('try else needs catch');
      take();
      elseBody.addAll(block());
    }
    final finallyBody = <Statement>[];
    if (word('finally')) {
      take();
      finallyBody.addAll(block());
    }
    if (catches.isEmpty && finallyBody.isEmpty) {
      fail('try needs catch or finally', span);
    }
    return TryStatement(body, catches, finallyBody, extent(span),
        elseBody: elseBody);
  }

  Statement ifStatement() {
    final token = take();
    if (word('let')) {
      take();
      final bound = name();
      expect(TokenKind.equals, '=');
      final value = expression();
      final body = suite();
      final otherwise = <Statement>[];
      if (word('else')) {
        take();
        if (word('if')) {
          otherwise.add(ifStatement());
        } else {
          otherwise.addAll(suite());
        }
      }
      return IfLetStatement(
          bound.lexeme, value, body, otherwise, extent(token.span));
    }
    final condition = expression(typeTest: false);
    if (word('is')) {
      take();
      final pattern = patternLiteral();
      Expression? guard;
      if (word('when')) {
        take();
        guard = expression();
      }
      final body = suite();
      final otherwise = <Statement>[];
      if (word('else')) {
        take();
        if (word('if')) {
          otherwise.add(ifStatement());
        } else {
          otherwise.addAll(suite());
        }
      }
      return IfCaseStatement(condition, pattern, body, extent(token.span),
          guard: guard, elseBody: otherwise);
    }
    final body = suite();
    final otherwise = <Statement>[];
    if (word('else')) {
      take();
      if (word('if')) {
        otherwise.add(ifStatement());
      } else {
        otherwise.addAll(suite());
      }
    }
    return IfStatement(condition, body, otherwise, extent(token.span));
  }

  /// A colon and either one statement on that line, or an indented block.
  List<Statement> suite() {
    expect(TokenKind.colon, ':');
    if (at(TokenKind.newline) || at(TokenKind.dedent) || at(TokenKind.eof)) {
      return block(colonTaken: true);
    }
    final line = <Statement>[statement()];
    line.addAll(_pending);
    _pending.clear();
    return line;
  }

  List<Statement> block({bool colonTaken = false, bool topLevel = false}) {
    if (!colonTaken) expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final body = <Statement>[];
    while (
        _pending.isNotEmpty || (!at(TokenKind.dedent) && !at(TokenKind.eof))) {
      try {
        body.add(statement(topLevel: topLevel));
      } on CompilerException catch (error) {
        _record(error);
      }
    }
    expect(TokenKind.dedent, 'end of block');
    return topLevel ? body : _wrapScopedUsing(body);
  }

  LockStatement lockStatement(SourceSpan span) {
    take();
    final mutex = expression();
    if (at(TokenKind.colon)) {
      return LockStatement(mutex, suite(), extent(span));
    }
    endLine();
    return LockStatement(mutex, const [], extent(span), scoped: true);
  }

  List<Statement> _wrapScopedUsing(List<Statement> statements) {
    UsingStatement? injectScopedTail(
        UsingStatement stmt, List<Statement> tail, SourceSpan span) {
      if (!stmt.scoped) return null;
      if (stmt.body.isEmpty) {
        return UsingStatement(
          stmt.name,
          stmt.value,
          tail,
          span,
          async: stmt.async,
          scoped: true,
        );
      }
      if (stmt.body.length == 1 && stmt.body.single is UsingStatement) {
        final inner =
            injectScopedTail(stmt.body.single as UsingStatement, tail, span);
        if (inner != null) {
          return UsingStatement(
            stmt.name,
            stmt.value,
            [inner],
            span,
            async: stmt.async,
            scoped: true,
          );
        }
      }
      return null;
    }

    var result = statements;
    for (var i = result.length - 1; i >= 0; i--) {
      final stmt = result[i];
      if (stmt is UsingStatement && stmt.scoped) {
        final tail = result.sublist(i + 1);
        final span = tail.isEmpty
            ? stmt.span
            : SourceSpan(
                stmt.span.line,
                stmt.span.column,
                (tail.last.span.offset + tail.last.span.length) -
                    stmt.span.offset,
                file: stmt.span.file,
                offset: stmt.span.offset,
              );
        final wrapped = injectScopedTail(stmt, tail, span);
        if (wrapped != null) {
          result = [...result.sublist(0, i), wrapped];
        }
      } else if (stmt is LockStatement && stmt.scoped && stmt.body.isEmpty) {
        final tail = result.sublist(i + 1);
        final span = tail.isEmpty
            ? stmt.span
            : SourceSpan(
                stmt.span.line,
                stmt.span.column,
                (tail.last.span.offset + tail.last.span.length) -
                    stmt.span.offset,
                file: stmt.span.file,
                offset: stmt.span.offset,
              );
        final wrapped = LockStatement(
          stmt.mutex,
          tail,
          span,
          scoped: true,
        );
        result = [...result.sublist(0, i), wrapped];
      }
    }
    return result;
  }

  void endLine() => expect(TokenKind.newline, 'end of line');

  Expression namedBlock(Expression callee) {
    if (callee is AwaitExpression) {
      final awaitedCall = namedBlock(callee.operand);
      final wrapped = AwaitExpression(awaitedCall, extent(callee.span));
      _blockCalls.add(wrapped);
      return wrapped;
    }
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    if (_namedArgumentRows()) {
      final arguments = <Argument>[];
      while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
        if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
          final colonSpan = take().span;
          final ident = name();
          endLine();
          arguments.add(Argument(
            ident.lexeme,
            Identifier(ident.lexeme, ident.span),
            extent(colonSpan),
          ));
          continue;
        }
        final argument = argumentLabel();
        expect(TokenKind.colon, ':');
        final Expression value;
        if (at(TokenKind.newline)) {
          value = indentedBlock();
        } else {
          final expressionValue = expression(bare: true);
          if (at(TokenKind.colon)) {
            value = namedBlock(expressionValue);
          } else {
            value = expressionValue;
            if (!_endsWithBlock(value)) endLine();
          }
        }
        arguments.add(Argument(argument.lexeme, value, argument.span));
      }
      expect(TokenKind.dedent, 'end of named argument block');
      final result = callee is CallExpression
          ? CallExpression(callee.callee, [...callee.arguments, ...arguments],
              extent(callee.span))
          : CallExpression(callee, arguments, extent(callee.span));
      _blockCalls.add(result);
      return result;
    }
    final list = collectionRows(callee.span);
    final argument = Argument(null, list, list.span);
    final result = callee is CallExpression
        ? CallExpression(
            callee.callee, [...callee.arguments, argument], extent(callee.span))
        : CallExpression(callee, [argument], extent(callee.span));
    _blockCalls.add(result);
    return result;
  }

  /// A value written as an indented block after a named argument's colon.
  Expression indentedBlock() {
    endLine();
    expect(TokenKind.indent, 'indented block');
    if (_namedArgumentRows(requireInlineValue: true)) {
      fail('A nested label block needs its callee before the colon');
    }
    return collectionRows(current.span);
  }

  ListExpression collectionRows(SourceSpan span) {
    final elements = <Expression>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      elements.add(readElement(terminated: true));
    }
    expect(TokenKind.dedent, 'end of block');
    return ListExpression(elements, extent(span));
  }

  Expression readElement({required bool terminated}) {
    if (word('if')) return collectionIf();
    if (word('for')) return collectionFor();
    if (at(TokenKind.spread) || at(TokenKind.spreadQuestion)) {
      final token = take();
      final operand = expression(bare: terminated);
      if (terminated) endLine();
      return SpreadElement(
          operand, token.kind == TokenKind.spreadQuestion, extent(token.span));
    }
    final aware = match(TokenKind.question);
    var value = expression(bare: terminated);
    if (!aware && word('for')) {
      return trailingComprehension(value, terminated: terminated);
    }
    value = finishCollection(value, terminated: terminated);
    return aware ? NullAwareElement(value, value.span) : value;
  }

  /// `value for name in iterable if condition` (with optional chained `for` clauses).
  Expression trailingComprehension(Expression element,
      {required bool terminated}) {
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
        filter = expression(bare: terminated);
      }
      clauses.add((names, iterable, filter));
    }
    if (terminated) endLine();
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
    return currentBody;
  }

  CollectionIf collectionIf() {
    final token = take();
    final condition = expression(typeTest: false);
    Pattern? pattern;
    Expression? guard;
    if (word('is')) {
      take();
      pattern = patternLiteral();
      if (word('when')) {
        take();
        guard = expression();
      }
    }
    final thenElements = elementBlock();
    final elseElements = <Expression>[];
    if (word('else')) {
      take();
      if (word('if')) {
        elseElements.add(collectionIf());
      } else {
        elseElements.addAll(elementBlock());
      }
    }
    return CollectionIf(
        condition, thenElements, elseElements, extent(token.span),
        pattern: pattern, guard: guard);
  }

  CollectionFor collectionFor() {
    final token = take();
    final names = loopNames();
    expect(TokenKind.identifier, 'in');
    if (tokens[index - 1].lexeme != 'in') {
      fail('Expected in', tokens[index - 1].span);
    }
    final iterable = expression();
    return CollectionFor(names.$1, iterable, elementBlock(), extent(token.span),
        index: names.$2);
  }

  /// `name` or `index, name` before `in`.
  (String, String?) loopNames() {
    final first = name();
    if (!match(TokenKind.comma)) return (first.lexeme, null);
    return (name().lexeme, first.lexeme);
  }

  Expression ifExpression(Token token) {
    final condition = expression();
    final thenValue = suiteExpression();
    if (!word('else')) fail('if expression requires else');
    take();
    final elseValue = word('if') ? ifExpression(take()) : suiteExpression();
    return IfExpression(condition, thenValue, elseValue, extent(token.span));
  }

  Expression matchExpression(Token token) {
    final value = expression();
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final arms = <MatchExprArm>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final armSpan = current.span;
      final pattern = patternLiteral();
      Expression? guard;
      if (word('when')) {
        take();
        guard = expression();
      }
      final result = suiteExpression();
      if (at(TokenKind.newline)) endLine();
      arms.add(MatchExprArm(pattern, result, extent(armSpan), guard: guard));
    }
    expect(TokenKind.dedent, 'end of match');
    return MatchExpression(value, arms, extent(token.span));
  }

  List<Expression> elementBlock() {
    expect(TokenKind.colon, ':');
    if (!at(TokenKind.newline)) return [readElement(terminated: false)];
    endLine();
    expect(TokenKind.indent, 'indented block');
    return collectionRows(current.span).elements;
  }

  bool arrowAfterGroup() {
    var depth = 1;
    for (var j = index; j < tokens.length; j++) {
      if (tokens[j].kind == TokenKind.leftParen) depth++;
      if (tokens[j].kind == TokenKind.rightParen) {
        depth--;
        if (depth == 0) {
          if (j + 1 < tokens.length && tokens[j + 1].kind == TokenKind.arrow) {
            return true;
          }
          if (j + 2 < tokens.length &&
              tokens[j + 1].kind == TokenKind.identifier &&
              tokens[j + 1].lexeme == 'async' &&
              tokens[j + 2].kind == TokenKind.arrow) {
            return true;
          }
          if (j + 3 < tokens.length &&
              tokens[j + 1].kind == TokenKind.identifier &&
              (tokens[j + 1].lexeme == 'sync' ||
                  tokens[j + 1].lexeme == 'async') &&
              tokens[j + 2].kind == TokenKind.star &&
              tokens[j + 3].kind == TokenKind.arrow) {
            return true;
          }
          return false;
        }
      }
    }
    return false;
  }

  Expression finishLambda(List<Parameter> parameters, SourceSpan span,
      {bool? allowNamedBlock, bool isAsync = false, String generator = ''}) {
    if (generator.isEmpty &&
        !isAsync &&
        (word('sync') || word('async')) &&
        peek().kind == TokenKind.star &&
        peek(2).kind == TokenKind.arrow) {
      generator = take().lexeme;
      take();
    } else if (generator.isEmpty &&
        !isAsync &&
        word('async') &&
        peek().kind == TokenKind.arrow) {
      take();
      isAsync = true;
    }
    expect(TokenKind.arrow, '->');
    if (at(TokenKind.colon)) {
      return Lambda(parameters, null, block(), extent(span),
          isAsync: isAsync, generator: generator);
    }
    if (generator.isNotEmpty) {
      fail('A $generator* lambda requires a block body with yield');
    }
    final allowBlock = allowNamedBlock ?? _allowLambdaNamedBlock;
    var body = expression(bare: allowBlock);
    if (Parser.assignments.contains(current.kind)) {
      Statement? stmt;
      if (body is Identifier) {
        final operator = take().lexeme;
        final rhs = expression(bare: allowBlock);
        stmt = Binding(body.name, BindingMode.inferred, null, operator, rhs,
            extent(body.span));
      } else if (body is MemberAccess) {
        if (body.nullAware) fail('Cannot assign through ?.');
        final operator = take().lexeme;
        final rhs = expression(bare: allowBlock);
        stmt = MemberAssignment(
            body.object, body.name, operator, rhs, extent(body.span));
      } else if (body is MultiIndexExpression) {
        if (body.nullAware) fail('Cannot assign through ?[');
        if (body.axes.any((a) => a.isSlice)) {
          fail('Cannot assign to a multidimensional slice');
        }
        Expression nested = body.object;
        for (final axis in body.axes) {
          nested = IndexExpression(nested, axis.start!, extent(body.span));
        }
        final operator = take().lexeme;
        final rhs = expression(bare: allowBlock);
        stmt = IndexAssignment(
            nested as IndexExpression, operator, rhs, extent(body.span));
      } else if (body is IndexExpression) {
        if (body.nullAware) fail('Cannot assign through ?[');
        final operator = take().lexeme;
        final rhs = expression(bare: allowBlock);
        stmt = IndexAssignment(body, operator, rhs, extent(body.span));
      }
      if (stmt != null) {
        final lambda =
            Lambda(parameters, null, [stmt], extent(span), isAsync: isAsync);
        _inlineStatementLambdas.add(lambda);
        return lambda;
      }
    }
    if (allowBlock &&
        _canBeNamedBlockCallee(body) &&
        at(TokenKind.colon) &&
        peek().kind == TokenKind.newline) {
      body = namedBlock(body);
    }
    return Lambda(parameters, body, null, extent(span), isAsync: isAsync);
  }

  Expression pipeline(Expression left, Expression right) {
    if (right is Identifier || right is MemberAccess) {
      return CallExpression(
          right, [Argument(null, left, left.span)], extent(left.span));
    }
    if (right is CallExpression) {
      final arguments = [...right.arguments];
      final hole = arguments.indexWhere((argument) =>
          argument.value is Identifier &&
          (argument.value as Identifier).name == '_');
      if (hole < 0) {
        arguments.insert(0, Argument(null, left, left.span));
      } else {
        arguments[hole] = Argument(arguments[hole].name, left, left.span);
      }
      return CallExpression(right.callee, arguments, extent(left.span));
    }
    fail('Pipeline target must be a function', right.span);
  }

  int precedence(Token token, {bool range = true}) {
    if (token.kind == TokenKind.pipeGreater ||
        token.kind == TokenKind.pipeQuestionGreater) {
      return -1;
    }
    if (token.kind == TokenKind.questionQuestion) return 0;
    if (token.kind == TokenKind.dotDot || token.kind == TokenKind.dotDotLess) {
      return range ? 5 : -2;
    }
    if (token.kind == TokenKind.tildeSlash) return 11;
    if (token.kind == TokenKind.starStar) return 13;
    return switch (token.lexeme) {
      'or' => 1,
      'and' => 2,
      '==' || '!=' || '<' || '<=' || '>' || '>=' => 4,
      '|' => 6,
      '^' => 7,
      '&' => 8,
      '<<' || '>>' || '>>>' => 9,
      '+' || '-' => 10,
      '*' || '/' || '%' => 11,
      _ => -2,
    };
  }

  /// `expr where name = value, other = value` or an indented `where:` block.
  Expression _where(Expression value) {
    final span = value.span;
    take();
    final bindings = <Binding>[];
    if (at(TokenKind.colon)) {
      take();
      endLine();
      expect(TokenKind.indent, 'indented block');
      while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
        bindings.add(_whereBinding());
        endLine();
      }
      expect(TokenKind.dedent, 'end of block');
      return WhereExpression(value, bindings, extent(span), block: true);
    }
    bindings.add(_whereBinding());
    while (match(TokenKind.comma)) {
      bindings.add(_whereBinding());
    }
    return WhereExpression(value, bindings, extent(span));
  }

  Binding _whereBinding() {
    final start = current.span;
    final bindingName = name();
    expect(TokenKind.equals, '=');
    final init = expression();
    return Binding(bindingName.lexeme, BindingMode.inferred, null, '=', init,
        extent(start));
  }

  /// `items[1]`, `text[1..]`, `items[0..10 step 2]`, `M[i, j]`, `M[0..2, 1..3 step 2]`.
  ///
  /// A bound stops before `..`, so the range is the slice rather than a value
  /// used as an index. Comparisons inside the brackets stay part of a bound.
  Expression finishIndex(Expression object, {bool nullAware = false}) {
    final span = object.span;
    IndexAxis parseAxis() {
      final axisStart = current.span;
      if (at(TokenKind.dotDot) || at(TokenKind.dotDotLess)) {
        final inclusive = take().kind == TokenKind.dotDot;
        final end =
            (at(TokenKind.rightBracket) || at(TokenKind.comma) || word('step'))
                ? null
                : expression(range: false);
        Expression? step;
        if (word('step')) {
          take();
          step = expression(range: false);
        }
        return IndexAxis(
          start: null,
          end: end,
          inclusive: inclusive,
          step: step,
          isSlice: true,
          span: extent(axisStart),
        );
      }
      final start = expression(range: false);
      if (at(TokenKind.dotDot) || at(TokenKind.dotDotLess)) {
        final inclusive = take().kind == TokenKind.dotDot;
        final end =
            (at(TokenKind.rightBracket) || at(TokenKind.comma) || word('step'))
                ? null
                : expression(range: false);
        Expression? step;
        if (word('step')) {
          take();
          step = expression(range: false);
        }
        return IndexAxis(
          start: start,
          end: end,
          inclusive: inclusive,
          step: step,
          isSlice: true,
          span: extent(axisStart),
        );
      }
      return IndexAxis(start: start, isSlice: false, span: start.span);
    }

    final first = parseAxis();
    if (!match(TokenKind.comma)) {
      expect(TokenKind.rightBracket, ']');
      if (first.isSlice) {
        return SliceExpression(
            object, first.start, first.end, first.inclusive, extent(span),
            step: first.step, nullAware: nullAware);
      }
      return IndexExpression(object, first.start!, extent(span),
          nullAware: nullAware);
    }
    final axes = <IndexAxis>[first];
    while (true) {
      axes.add(parseAxis());
      if (!match(TokenKind.comma)) break;
    }
    expect(TokenKind.rightBracket, ']');
    return MultiIndexExpression(object, axes, extent(span),
        nullAware: nullAware);
  }

  /// `if` without a `:` on this line is a trailing condition, not an argument.
  bool _ifExpressionAhead() {
    var depth = 0;
    for (var j = index + 1; j < tokens.length; j++) {
      final kind = tokens[j].kind;
      if (kind == TokenKind.leftParen || kind == TokenKind.leftBracket) {
        depth++;
      }
      if (kind == TokenKind.rightParen || kind == TokenKind.rightBracket) {
        depth--;
      }
      if (depth == 0 && kind == TokenKind.colon) return true;
      if (depth == 0 &&
          (kind == TokenKind.newline || kind == TokenKind.equals)) {
        return false;
      }
      if (depth < 0) return false;
    }
    return false;
  }

  bool _colonAheadOnLine() {
    const nonOperandWords = {
      'and',
      'or',
      'in',
      'is',
      'as',
      'to',
      'else',
      'where',
      'then',
      'catch',
      'finally',
      'on',
      'not',
    };
    final okStart = current.kind == TokenKind.number ||
        current.kind == TokenKind.duration ||
        current.kind == TokenKind.unitLiteral ||
        current.kind == TokenKind.string ||
        current.kind == TokenKind.dollar ||
        (current.kind == TokenKind.identifier &&
            !nonOperandWords.contains(current.lexeme));
    if (!okStart) return false;
    var depth = 0;
    for (var j = index; j < tokens.length; j++) {
      final kind = tokens[j].kind;
      if (kind == TokenKind.leftParen || kind == TokenKind.leftBracket) {
        depth++;
      } else if (kind == TokenKind.rightParen ||
          kind == TokenKind.rightBracket) {
        depth--;
        if (depth < 0) return false;
      } else if (depth == 0) {
        if (kind == TokenKind.colon) return true;
        if (kind == TokenKind.newline || kind == TokenKind.eof) return false;
      }
    }
    return false;
  }

  ({Expression? expr, List<Statement>? stmts, bool isBlock})
      _exprOrBlockBody() {
    expect(TokenKind.colon, ':');
    if (at(TokenKind.newline) || at(TokenKind.dedent) || at(TokenKind.eof)) {
      final body = block(colonTaken: true);
      if (body.length == 1 && body.single is ExpressionStatement) {
        return (
          expr: (body.single as ExpressionStatement).expression,
          stmts: null,
          isBlock: true,
        );
      }
      return (expr: null, stmts: body, isBlock: true);
    }
    return (expr: expression(bare: true), stmts: null, isBlock: false);
  }

  RetryExpression _retryExpression(SourceSpan span) {
    final attempts = expression();
    Expression? delay;
    Expression? backoff;
    String? whenErrorName;
    Expression? whenCondition;
    while (match(TokenKind.comma)) {
      if (word('delay') && peek().kind == TokenKind.colon) {
        if (delay != null) fail('Duplicate delay: clause in retry');
        take();
        take();
        delay = expression();
      } else if (word('backoff') && peek().kind == TokenKind.colon) {
        if (backoff != null) fail('Duplicate backoff: clause in retry');
        take();
        take();
        backoff = expression();
      } else if (word('when')) {
        if (whenCondition != null) fail('Duplicate when clause in retry');
        take();
        if (at(TokenKind.identifier) &&
            peek().kind == TokenKind.identifier &&
            peek().lexeme == 'is') {
          whenErrorName = current.lexeme;
        }
        whenCondition = expression();
      } else {
        fail('Expected delay:, backoff:, or when clause in retry');
      }
    }
    final parsed = _exprOrBlockBody();
    return RetryExpression(
      attempts,
      parsed.expr,
      parsed.stmts,
      extent(span),
      delay: delay,
      backoff: backoff,
      whenErrorName: whenErrorName,
      whenCondition: whenCondition,
      block: parsed.isBlock,
    );
  }

  /// Spaces removed from a triple-quoted block, using the closing line as the margin.
  Set<int>? _closingDedent(String content, SourceSpan span) {
    final lastNl = content.lastIndexOf('\n');
    if (lastNl < 0) return null;
    var suffix = content.substring(lastNl + 1);
    if (suffix.endsWith('\r')) suffix = suffix.substring(0, suffix.length - 1);
    if (suffix.codeUnits.any((unit) => unit != 0x20)) return null;
    final margin = suffix.length;
    final skips = <int>{};
    var index = 0;
    if (content.startsWith('\r\n')) {
      skips.add(0);
      skips.add(1);
      index = 2;
    } else if (content.startsWith('\n')) {
      skips.add(0);
      index = 1;
    }
    while (index < lastNl) {
      final start = index;
      while (index < lastNl && content[index] != '\n') {
        index++;
      }
      var end = index;
      if (end > start && content[end - 1] == '\r') end--;
      final line = content.substring(start, end);
      var spaces = 0;
      while (spaces < line.length && line.codeUnitAt(spaces) == 0x20) {
        spaces++;
      }
      final whitespace =
          line.codeUnits.every((unit) => unit == 0x20 || unit == 0x09);
      if (whitespace && spaces < margin) {
        for (var cursor = start; cursor < end; cursor++) {
          skips.add(cursor);
        }
      } else if (spaces < margin) {
        fail('A line is less indented than the closing quotes', span);
      } else {
        for (var cursor = 0; cursor < margin; cursor++) {
          skips.add(start + cursor);
        }
      }
      if (index < lastNl && content[index] == '\n') index++;
    }
    for (var cursor = lastNl; cursor < content.length; cursor++) {
      skips.add(cursor);
    }
    return skips;
  }

  /// `{age=}` keeps the expression text. `{a == b}` stays a comparison.
  String? _shownText(String hole) {
    final trimmed = hole.trimRight();
    if (trimmed.length < 2 || !trimmed.endsWith('=')) return null;
    final before = trimmed[trimmed.length - 2];
    if (before == '=' || before == '<' || before == '>' || before == '!') {
      return null;
    }
    return trimmed.substring(0, trimmed.length - 1).trim();
  }
}
