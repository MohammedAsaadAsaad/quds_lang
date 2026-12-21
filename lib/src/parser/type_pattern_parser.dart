part of '../parser.dart';

mixin _TypePatternParserMixin on _ParserBase {
  /// A parse error ends the current line. Later lines are still parsed, and
  /// every recorded error is reported. The line skip is the recovery point
  /// this version defines; missing tokens are not invented.
  void _record(CompilerException error) {
    errors.add(error);
    if (at(TokenKind.dedent) || at(TokenKind.eof)) return;
    while (!at(TokenKind.eof) && !at(TokenKind.dedent)) {
      final newline = at(TokenKind.newline);
      take();
      if (newline) return;
    }
  }

  /// A function parameter list is empty or `name: Type` entries.
  /// `send(1):` is a call with a named-argument block, not a local function.
  bool _parameterList(int start, int end) {
    var i = start;
    if (i == end) return true;
    while (i < end) {
      if (tokens[i].kind == TokenKind.leftBracket) {
        var close = i + 1;
        var depth = 1;
        for (; close < end; close++) {
          if (tokens[close].kind == TokenKind.leftBracket) depth++;
          if (tokens[close].kind == TokenKind.rightBracket && --depth == 0) {
            break;
          }
        }
        if (close >= end || close == i + 1 || !_parameterList(i + 1, close)) {
          return false;
        }
        i = close + 1;
        if (i < end && tokens[i].kind == TokenKind.comma) {
          i++;
          continue;
        }
        return i == end;
      }
      if (tokens[i].lexeme == 'covariant') i++;
      if (i < end && tokens[i].lexeme == 'var') i++;
      if (i < end && tokens[i].kind == TokenKind.spread) i++;
      if (i >= end || tokens[i].kind != TokenKind.identifier) return false;
      i++;
      if (i >= end || tokens[i].kind != TokenKind.colon) return false;
      i++;
      if (!_skipType(i, end, (next) => i = next)) return false;
      if (i < end && tokens[i].lexeme == 'required') i++;
      if (i < end && tokens[i].kind == TokenKind.equals) {
        i++;
        var depth = 0;
        while (i < end) {
          final kind = tokens[i].kind;
          if (kind == TokenKind.leftParen || kind == TokenKind.leftBracket) {
            depth++;
          }
          if (kind == TokenKind.rightParen || kind == TokenKind.rightBracket) {
            depth--;
          }
          if (depth == 0 && kind == TokenKind.comma) break;
          i++;
        }
      }
      if (i < end && tokens[i].kind == TokenKind.comma) {
        i++;
        continue;
      }
      return i == end;
    }
    return true;
  }

  bool _skipType(int start, int end, void Function(int) move) {
    if (start >= end) return false;
    final token = tokens[start];
    if (token.kind == TokenKind.less) {
      final after = _skipAngles(start);
      if (after < 0 || after >= end) return false;
      return _skipType(after, end, move);
    }
    if (token.kind == TokenKind.leftParen) {
      var depth = 0;
      var i = start;
      while (i < end) {
        if (tokens[i].kind == TokenKind.leftParen) depth++;
        if (tokens[i].kind == TokenKind.rightParen) {
          depth--;
          if (depth == 0) {
            var next = i + 1;
            if (next < end && tokens[next].kind == TokenKind.arrow) {
              next++;
              if (!_skipType(next, end, (moved) => next = moved)) return false;
            }
            if (next < end && tokens[next].kind == TokenKind.question) next++;
            move(next);
            return true;
          }
        }
        i++;
      }
      return false;
    }
    if (token.kind == TokenKind.identifier && token.lexeme == 'readonly') {
      return _skipType(start + 1, end, move);
    }
    if (token.kind != TokenKind.identifier) return false;
    var i = start + 1;
    while (i < end && tokens[i].kind == TokenKind.dot) {
      i++;
      if (i >= end || tokens[i].kind != TokenKind.identifier) return false;
      i++;
    }
    if (i < end && tokens[i].kind == TokenKind.less) {
      var depth = 0;
      while (i < end) {
        if (tokens[i].kind == TokenKind.less) depth++;
        final close = _angleCloseWidth(tokens[i].kind);
        if (close > 0) {
          depth -= close;
          if (depth == 0) {
            i++;
            break;
          }
          if (depth < 0) return false;
        }
        i++;
      }
    }
    if (i < end && tokens[i].kind == TokenKind.question) i++;
    while (i < end &&
        (tokens[i].kind == TokenKind.amp || tokens[i].kind == TokenKind.pipe)) {
      i++;
      if (!_skipType(i, end, (next) => i = next)) return false;
    }
    move(i);
    return true;
  }

  List<Metadata> takeAnnotations() {
    final notes = <Metadata>[];
    while (at(TokenKind.at)) {
      final span = current.span;
      take();
      final segments = <String>[name().lexeme];
      while (match(TokenKind.dot)) {
        segments.add(name().lexeme);
      }
      final fullName = segments.join('.');
      final arguments = <Argument>[];
      var hasCallParens = false;
      if (match(TokenKind.leftParen)) {
        hasCallParens = true;
        if (!at(TokenKind.rightParen)) {
          do {
            String? label;
            final argumentSpan = current.span;
            if (at(TokenKind.colon) && peek().kind == TokenKind.identifier) {
              take();
              final ident = name();
              arguments.add(Argument(ident.lexeme,
                  Identifier(ident.lexeme, ident.span), extent(argumentSpan)));
              continue;
            }
            if (at(TokenKind.identifier) && peek().kind == TokenKind.colon) {
              label = argumentLabel().lexeme;
              take();
            }
            arguments.add(Argument(label, expression(), argumentSpan));
          } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
        }
        expect(TokenKind.rightParen, ')');
      }
      notes.add(Metadata(fullName, arguments, extent(span),
          path: segments, hasCallParens: hasCallParens));
      if (at(TokenKind.newline) && peek().kind == TokenKind.at) endLine();
    }
    if (notes.isNotEmpty && at(TokenKind.newline)) endLine();
    return notes;
  }

  String typeName() {
    var result = intersection();
    while (at(TokenKind.pipe)) {
      take();
      result = '$result | ${intersection()}';
    }
    final parts = result.split(' | ').map((part) => part.trim()).toSet();
    if (parts.length == 2 &&
        parts.contains('int') &&
        parts.contains('double')) {
      return 'num';
    }
    if (parts.length == 2 && parts.contains('Null')) {
      final other = parts.firstWhere((part) => part != 'Null');
      return other.endsWith('?') ? other : '$other?';
    }
    return result;
  }

  bool _typeArgumentsAhead() {
    if (!at(TokenKind.less)) return false;
    final after = _skipAngles(index);
    if (after < 0 || after >= tokens.length) return false;
    final next = tokens[after];
    if (next.kind == TokenKind.dot &&
        after > index &&
        next.span.offset ==
            tokens[after - 1].span.offset + tokens[after - 1].span.length) {
      return true;
    }
    if (next.kind == TokenKind.colon &&
        after + 1 < tokens.length &&
        tokens[after + 1].kind == TokenKind.newline) {
      for (var j = index + 1; j < after - 1; j++) {
        if (tokens[j].kind == TokenKind.newline) return false;
      }
      return true;
    }
    return {
      TokenKind.leftParen,
      TokenKind.newline,
      TokenKind.eof,
      TokenKind.comma,
      TokenKind.rightParen,
      TokenKind.rightBracket,
    }.contains(next.kind);
  }

  AnnotationDeclaration annotationDeclaration(SourceSpan span) {
    take();
    final annotation = name();
    final parameters =
        at(TokenKind.leftParen) ? parameterList() : const <Parameter>[];
    if (match(TokenKind.colon)) {
      if (at(TokenKind.newline)) {
        endLine();
        if (at(TokenKind.indent)) block(colonTaken: true);
      }
    } else {
      endLine();
    }
    return AnnotationDeclaration(annotation.lexeme, parameters, extent(span));
  }

  List<TypeParameter> typeParameterList() {
    if (!match(TokenKind.less)) return const [];
    final parameters = <TypeParameter>[];
    do {
      final span = current.span;
      var variance = '';
      if (word('in') || word('out')) variance = take().lexeme;
      final parameter = name();
      String? bound;
      if (match(TokenKind.colon)) bound = typeName();
      parameters.add(TypeParameter(parameter.lexeme, extent(span),
          variance: variance, bound: bound));
    } while (match(TokenKind.comma) && !atTypeClose());
    expectTypeClose();
    return parameters;
  }

  bool atTypeClose() => _angleCloseWidth(current.kind) > 0;

  bool takeTypeClose() {
    if (match(TokenKind.greater)) return true;
    if (at(TokenKind.shiftRight)) {
      _leaveTypeClose(TokenKind.greater, '>');
      return true;
    }
    if (at(TokenKind.unsignedShiftRight)) {
      _leaveTypeClose(TokenKind.shiftRight, '>>');
      return true;
    }
    return false;
  }

  void _leaveTypeClose(TokenKind kind, String lexeme) {
    final token = current;
    tokens[index] = Token(
        kind,
        lexeme,
        SourceSpan(token.span.line, token.span.column + 1, lexeme.length,
            file: token.span.file, offset: token.span.offset + 1));
  }

  void expectTypeClose() {
    if (!takeTypeClose()) {
      fail('Expected >, found ${current.kind.name}');
    }
  }

  String typeAtom() {
    if (word('readonly')) {
      take();
      return 'readonly ${typeAtom()}';
    }
    if (at(TokenKind.less)) {
      final typeParams = typeParameterList();
      final fn = groupedType();
      if (functionTypeParts(fn) == null) {
        fail('A generic type parameter list must precede a function type');
      }
      final header = typeParams
          .map((p) => p.bound == null ? p.name : '${p.name}: ${p.bound}')
          .join(', ');
      return '<$header>$fn';
    }
    if (at(TokenKind.leftParen)) return groupedType();
    var result = name().lexeme;
    while (match(TokenKind.dot)) {
      result += '.${name().lexeme}';
    }
    if (match(TokenKind.less)) {
      result += '<${typeName()}';
      while (match(TokenKind.comma)) {
        result += ', ${typeName()}';
      }
      expectTypeClose();
      result += '>';
    }
    if (match(TokenKind.question)) result += '?';
    return result;
  }

  String groupedType() {
    expect(TokenKind.leftParen, '(');
    final parameters = <String>[];
    String functionParameter({bool optional = false}) {
      final variadic = match(TokenKind.spread);
      String? label;
      if (at(TokenKind.identifier) && peek().kind == TokenKind.colon) {
        label = name().lexeme;
        take();
      }
      if (variadic && (label == null || optional)) {
        fail('A variadic parameter needs name: Type');
      }
      if (optional && label == null) {
        fail('An optional positional parameter needs name: Type');
      }
      final type = typeName();
      var rendered = label == null ? type : '$label: $type';
      if (word('required')) {
        if (label == null || optional) fail('required needs a named parameter');
        take();
        rendered += ' required';
      }
      if (match(TokenKind.equals)) {
        if (label == null || rendered.endsWith(' required')) {
          fail('A default needs an optional parameter');
        }
        expression();
        // A type records omission, not a replacement declaration default.
        if (!optional) rendered += ' = missing';
      }
      if (variadic) rendered = '...$rendered';
      return optional ? '[$rendered]' : rendered;
    }

    if (!at(TokenKind.rightParen)) {
      do {
        if (match(TokenKind.leftBracket)) {
          do {
            parameters.add(functionParameter(optional: true));
          } while (match(TokenKind.comma) && !at(TokenKind.rightBracket));
          expect(TokenKind.rightBracket, ']');
        } else {
          parameters.add(functionParameter());
        }
      } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
    }
    expect(TokenKind.rightParen, ')');
    if (match(TokenKind.arrow)) {
      return '(${parameters.join(', ')}) -> ${typeName()}';
    }
    if (parameters.length == 1 && !parameters.single.contains(':')) {
      final inner = parameters.single;
      if (!match(TokenKind.question)) return inner;
      return (inner.startsWith('(') || inner.startsWith('<'))
          ? '($inner)?'
          : '$inner?';
    }
    final positional = <String>[];
    final named = <String>[];
    for (final p in parameters) {
      final colon = p.indexOf(':');
      if (colon > 0 && !p.substring(0, colon).contains(' ')) {
        named.add(
            '${p.substring(colon + 1).trim()} ${p.substring(0, colon).trim()}');
      } else {
        positional.add(p);
      }
    }
    final record = named.isEmpty
        ? '(${positional.join(', ')})'
        : positional.isEmpty
            ? '({${named.join(', ')}})'
            : '(${positional.join(', ')}, {${named.join(', ')}})';
    if (match(TokenKind.question)) return '$record?';
    return record;
  }

  ClassDeclaration typeDeclaration(SourceSpan span, List<Metadata> notes,
      {String? forced,
      List<String> modifiers = const [],
      String visibility = ''}) {
    final documentation = current.documentation;
    _checkModifiers(modifiers, span);
    var kind = forced ?? 'class';
    if (forced == 'interface') {
      kind = 'interface';
    } else if (modifiers.isEmpty && word('sealed')) {
      take();
      kind = word('type') ? 'sealedType' : 'sealed';
    } else if (modifiers.isEmpty && word('value')) {
      take();
      kind = 'value';
    } else if (forced != 'interface') {
      if (modifiers.contains('mixin')) kind = 'mixinClass';
      if (modifiers.contains('value')) kind = 'value';
      if (modifiers.contains('sealed') && kind != 'value') kind = 'sealed';
    }
    if (kind == 'sealedType') {
      if (!word('type')) fail('Expected type');
      take();
    } else if (kind == 'augment') {
      take();
    } else if (kind != 'interface') {
      if (!word('class')) fail('Expected class');
      take();
    }
    final typeNameToken = kind == 'augment'
        ? Token(TokenKind.identifier, typeName(), span)
        : name();
    final typeParameters = kind == 'augment'
        ? extensionParameters(typeNameToken.lexeme, span)
        : typeParameterList();
    final fields = <FieldDeclaration>[];
    if (kind != 'interface' &&
        kind != 'sealedType' &&
        kind != 'augment' &&
        match(TokenKind.leftParen)) {
      if (!at(TokenKind.rightParen)) {
        do {
          if (at(TokenKind.rightParen)) break;
          var fieldVisibility = '';
          if (word('private') || word('protected')) {
            fieldVisibility = take().lexeme;
          }
          final mutable = word('var');
          if (mutable) take();
          final fieldName = name();
          expect(TokenKind.colon, ':');
          final fieldType = typeName();
          Expression? initializer;
          if (match(TokenKind.equals)) {
            initializer = expression(bare: true);
          }
          fields.add(FieldDeclaration(
            fieldName.lexeme,
            fieldType,
            mutable,
            initializer == null,
            initializer,
            fieldName.span,
            visibility: fieldVisibility,
          ));
        } while (match(TokenKind.comma));
      }
      expect(TokenKind.rightParen, ')');
    }
    String? superclass;
    final mixins = <String>[];
    final interfaces = <String>[];
    if (word('extends')) {
      take();
      superclass = typeName();
    }
    if (word('with')) {
      take();
      do {
        mixins.add(typeName());
      } while (match(TokenKind.comma));
    }
    final interfaceDelegates = <String, String>{};
    if (word('implements')) {
      take();
      do {
        final iface = typeName();
        interfaces.add(iface);
        if (word('by')) {
          take();
          interfaceDelegates[iface] = name().lexeme;
        }
      } while (match(TokenKind.comma));
    }
    if (!at(TokenKind.colon) &&
        (fields.isNotEmpty || interfaceDelegates.isNotEmpty)) {
      endLine();
      return ClassDeclaration(
        typeNameToken.lexeme,
        kind,
        fields,
        <FunctionDeclaration>[],
        const [],
        notes,
        extent(span),
        superclass: superclass,
        mixins: mixins,
        interfaces: interfaces,
        interfaceDelegates: interfaceDelegates,
        modifiers: modifiers,
        properties: <PropertyDeclaration>[],
        typeParameters: typeParameters,
        documentation: documentation,
        visibility: visibility,
      );
    }
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final methods = <FunctionDeclaration>[];
    final cases = <ClassCase>[];
    final constructors = <ConstructorDeclaration>[];
    final properties = <PropertyDeclaration>[];
    final requirements = <Expression>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      if (kind == 'sealedType' && !functionAhead()) {
        final caseToken = name();
        if (at(TokenKind.leftParen)) {
          take();
          final caseFields = <FieldDeclaration>[];
          if (!at(TokenKind.rightParen)) {
            do {
              final fieldName = name();
              expect(TokenKind.colon, ':');
              final fieldType = typeName();
              caseFields.add(FieldDeclaration(fieldName.lexeme, fieldType,
                  false, true, null, fieldName.span));
            } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
          }
          expect(TokenKind.rightParen, ')');
          endLine();
          cases.add(
              ClassCase(caseToken.lexeme, caseFields, extent(caseToken.span)));
        } else {
          endLine();
          cases.add(ClassCase(caseToken.lexeme, const [], caseToken.span));
        }
        continue;
      }
      if (word('where') && !functionAhead() && peek().kind != TokenKind.colon) {
        if (kind == 'interface' ||
            kind == 'mixin' ||
            kind == 'sealedType' ||
            kind == 'enum') {
          fail('where invariants are only supported on class and value class');
        }
        take();
        requirements.add(expression(bare: true));
        endLine();
        continue;
      }
      if ((word('implicit') || word('explicit')) && peek().lexeme == 'cast') {
        final mode = take().lexeme;
        final method = function(const [], conversionKind: mode);
        if (method.parameters.length != 1 ||
            method.returnType == null ||
            method.isAsync ||
            method.generator.isNotEmpty ||
            method.parameters.any((p) =>
                p.defaultValue != null || p.variadic || p.type == '<infer>')) {
          throw CompilerException(
              'E300',
              'A cast requires one typed parameter, an explicit result and a synchronous body',
              method.span);
        }
        methods.add(method);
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
      var isExternal = false;
      if (word('external') &&
          peek().kind != TokenKind.colon &&
          peek().kind != TokenKind.equals &&
          peek().kind != TokenKind.leftParen &&
          peek().kind != TokenKind.dot) {
        take();
        isExternal = true;
      }
      if (word('property')) {
        properties.add(propertyDeclaration(memberVisibility,
            annotations: memberNotes, isExternal: isExternal));
        continue;
      }
      if (word('operator')) {
        methods.add(operatorDeclaration(
            isExternal: isExternal, annotations: memberNotes));
        continue;
      }
      if (word('init') ||
          (word('factory') && peek().lexeme == 'init') ||
          (word('const') && peek().lexeme == 'init')) {
        constructors.add(constructorDeclaration(
            isExternal: isExternal, annotations: memberNotes));
        continue;
      }
      var isStatic = false;
      if (word('static')) {
        take();
        isStatic = true;
        if (!isExternal &&
            word('external') &&
            peek().kind != TokenKind.colon &&
            peek().kind != TokenKind.equals &&
            peek().kind != TokenKind.leftParen &&
            peek().kind != TokenKind.dot) {
          take();
          isExternal = true;
        }
        if (word('property')) {
          properties.add(propertyDeclaration(memberVisibility,
              annotations: memberNotes,
              isStatic: true,
              isExternal: isExternal));
          continue;
        }
        if (word('const') && peek().lexeme != 'init') {
          fields.add(staticConstant(visibility: memberVisibility));
          continue;
        }
        if (!functionAhead(allowBodyless: isExternal) &&
            !(word('readonly') &&
                functionAhead(from: index + 1, allowBodyless: isExternal))) {
          fields.add(staticField(
              visibility: memberVisibility,
              isExternal: isExternal,
              annotations: memberNotes));
          continue;
        }
      }
      var readonlyMethod = false;
      if (word('readonly') &&
          functionAhead(from: index + 1, allowBodyless: isExternal)) {
        take();
        readonlyMethod = true;
      }
      if (functionAhead(allowBodyless: isExternal)) {
        methods.add(function(memberNotes,
            visibility: memberVisibility,
            readonlyMethod: readonlyMethod,
            isStatic: isStatic,
            isExternal: isExternal));
        continue;
      }
      if (word('event')) {
        if (isStatic) fail('static applies to a field, function, or const');
        if (isExternal) fail('external does not apply to event');
        take();
        final fieldName = name();
        expect(TokenKind.colon, ':');
        final payload = typeName();
        endLine();
        fields.add(FieldDeclaration(fieldName.lexeme, 'Event<$payload>', false,
            false, null, fieldName.span,
            visibility: memberVisibility, isEvent: true));
        continue;
      }
      if (isStatic) fail('static applies to a field, function, or const');
      if (readonlyMethod) fail('readonly applies to a method');
      if (word('lazy') &&
          peek().kind == TokenKind.identifier &&
          (peek(2).kind == TokenKind.equals ||
              peek(2).kind == TokenKind.colon)) {
        take();
        final fieldName = name();
        final fieldType = match(TokenKind.colon) ? typeName() : '<infer>';
        expect(TokenKind.equals, '=');
        final value = expression(bare: true);
        endLine();
        fields.add(FieldDeclaration(
            fieldName.lexeme, fieldType, false, false, null, fieldName.span,
            visibility: memberVisibility,
            lazyBody: [ResultStatement(value, value.span)]));
        continue;
      }
      var isCovariant = false;
      if (word('covariant') &&
          peek().kind != TokenKind.colon &&
          peek().kind != TokenKind.equals &&
          peek().kind != TokenKind.leftParen &&
          peek().kind != TokenKind.dot) {
        take();
        isCovariant = true;
      }
      final mutable = word('var');
      if (mutable) take();
      final fieldName = name();
      expect(TokenKind.colon, ':');
      final fieldType = typeName();
      if (word('by') && peek().lexeme == 'lazy') {
        if (mutable) fail('by lazy is not var');
        take();
        take();
        fields.add(FieldDeclaration(
            fieldName.lexeme, fieldType, false, false, null, fieldName.span,
            visibility: memberVisibility, lazyBody: suite()));
        continue;
      }
      var requiredField = false;
      Expression? initializer;
      if (word('required')) {
        take();
        requiredField = true;
      }
      if (match(TokenKind.equals)) initializer = expression(bare: true);
      if (isExternal && initializer != null) {
        fail('An external field cannot have an initializer');
      }
      endLine();
      fields.add(FieldDeclaration(
          fieldName.lexeme,
          fieldType,
          mutable,
          !isExternal && (requiredField || initializer == null),
          initializer,
          fieldName.span,
          visibility: memberVisibility,
          annotations: memberNotes,
          isCovariant: isCovariant,
          isExternal: isExternal));
    }
    expect(TokenKind.dedent, 'end of block');
    return ClassDeclaration(
        typeNameToken.lexeme, kind, fields, methods, cases, notes, extent(span),
        superclass: superclass,
        mixins: mixins,
        interfaces: interfaces,
        interfaceDelegates: interfaceDelegates,
        modifiers: modifiers,
        constructors: constructors,
        properties: properties,
        requirements: requirements,
        typeParameters: typeParameters,
        documentation: documentation,
        visibility: visibility);
  }

  Statement typeForm(SourceSpan span, {String visibility = ''}) {
    final documentation = current.documentation;
    take();
    final typeNameToken = name();
    if (word('wraps')) {
      take();
      final target = typeName();
      final methods = <FunctionDeclaration>[];
      final requirements = <Expression>[];
      if (word('where')) {
        take();
        requirements.add(expression(bare: true));
      }
      if (at(TokenKind.colon)) {
        take();
        endLine();
        expect(TokenKind.indent, 'indented block');
        while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
          if (word('require')) {
            take();
            requirements.add(expression(bare: true));
            endLine();
            continue;
          }
          if (!functionAhead()) {
            fail('An extension type member must be a function');
          }
          methods.add(function(const []));
        }
        expect(TokenKind.dedent, 'end of extension type');
      } else {
        endLine();
      }
      return ClassDeclaration(
          typeNameToken.lexeme,
          'extensionType',
          [
            FieldDeclaration(
                'value', target, false, true, null, extent(typeNameToken.span))
          ],
          methods,
          const [],
          const [],
          extent(span),
          requirements: requirements,
          visibility: visibility);
    }
    expect(TokenKind.equals, '=');
    if (at(TokenKind.string) ||
        at(TokenKind.number) ||
        (at(TokenKind.minus) && peek().kind == TokenKind.number)) {
      final values = <Expression>[];
      while (true) {
        if (at(TokenKind.string) ||
            at(TokenKind.number) ||
            (at(TokenKind.minus) && peek().kind == TokenKind.number)) {
          values.add(prefix());
        } else {
          fail(
              'Expected string or integer literal in literal union ${typeNameToken.lexeme}');
        }
        if (!match(TokenKind.pipe)) break;
      }
      endLine();
      return LiteralUnionDeclaration(typeNameToken.lexeme, values, extent(span),
          documentation: documentation, visibility: visibility);
    }
    final target = typeName();
    endLine();
    return AliasDeclaration(typeNameToken.lexeme, target, extent(span),
        documentation: documentation, visibility: visibility);
  }

  @override
  Statement unitDeclaration(SourceSpan span, {String visibility = ''}) {
    final documentation = current.documentation;
    take(); // 'unit'
    final unitName = name();
    var underlyingType = 'double';
    if (word('wraps')) {
      take();
      underlyingType = typeName();
    }
    String? formulaLeft;
    String? formulaOp;
    String? formulaRight;
    if (match(TokenKind.equals)) {
      formulaLeft = name().lexeme;
      if (match(TokenKind.slash)) {
        formulaOp = '/';
      } else if (match(TokenKind.star)) {
        formulaOp = '*';
      } else {
        fail('Expected / or * in compound unit formula for ${unitName.lexeme}');
      }
      formulaRight = name().lexeme;
      if (word('wraps')) {
        take();
        underlyingType = typeName();
      }
    }
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final scales = <UnitScale>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final scaleToken = name();
      if (!match(TokenKind.equals) && !match(TokenKind.colon)) {
        fail('Expected = or : after unit scale ${scaleToken.lexeme}');
      }
      final factorExpr = expression(bare: true);
      endLine();
      scales.add(
          UnitScale(scaleToken.lexeme, factorExpr, extent(scaleToken.span)));
    }
    expect(TokenKind.dedent, 'end of unit declaration');
    return UnitDeclaration(
      unitName.lexeme,
      underlyingType,
      scales,
      extent(span),
      formulaLeft: formulaLeft,
      formulaOp: formulaOp,
      formulaRight: formulaRight,
      documentation: documentation,
      visibility: visibility,
    );
  }

  @override
  Statement bijectionDeclaration(SourceSpan span, {String visibility = ''}) {
    final documentation = current.documentation;
    take(); // 'bijection'
    final bijName = name();
    String? leftName;
    String? rightName;
    String? leftTypeHint;
    String? rightTypeHint;
    if (match(TokenKind.leftParen)) {
      leftName = name().lexeme;
      if (match(TokenKind.colon)) {
        leftTypeHint = typeName();
      }
      expect(TokenKind.doubleArrow, '<->');
      rightName = name().lexeme;
      if (match(TokenKind.colon)) {
        rightTypeHint = typeName();
      }
      expect(TokenKind.rightParen, ')');
    }
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final entries = <BijectionEntry>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final entryStart = current.span;
      final leftExpr = expression(bare: true);
      expect(TokenKind.doubleArrow, '<->');
      final rightExpr = expression(bare: true);
      endLine();
      entries.add(BijectionEntry(leftExpr, rightExpr, extent(entryStart)));
    }
    expect(TokenKind.dedent, 'end of bijection declaration');
    return BijectionDeclaration(
      bijName.lexeme,
      entries,
      extent(span),
      leftName: leftName,
      rightName: rightName,
      leftTypeHint: leftTypeHint,
      rightTypeHint: rightTypeHint,
      documentation: documentation,
      visibility: visibility,
    );
  }

  @override
  Statement flagsDeclaration(SourceSpan span, {String visibility = ''}) {
    final documentation = current.documentation;
    take(); // 'flags'
    final flagsName = name();
    expect(TokenKind.colon, ':');
    endLine();
    expect(TokenKind.indent, 'indented block');
    final entries = <FlagEntry>[];
    while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
      final entryToken = name();
      Expression? valueExpr;
      if (match(TokenKind.equals)) {
        valueExpr = expression(bare: true);
      }
      endLine();
      entries.add(
          FlagEntry(entryToken.lexeme, valueExpr, extent(entryToken.span)));
    }
    expect(TokenKind.dedent, 'end of flags declaration');
    return FlagsDeclaration(
      flagsName.lexeme,
      entries,
      extent(span),
      documentation: documentation,
      visibility: visibility,
    );
  }

  List<TypeParameter> extensionParameters(String target, SourceSpan span) {
    const known = {
      'int',
      'double',
      'num',
      'bool',
      'String',
      'Null',
      'Object',
      'dynamic',
      'void',
      'Never',
      'List',
      'Map',
      'Set',
      'Future',
      'Stream',
      'Iterable',
      'Result',
      'Optional',
      'Range'
    };
    final names = <String>[];
    void walk(String type) {
      final open = type.indexOf('<');
      if (open < 0) return;
      final close = type.lastIndexOf('>');
      if (close < open) return;
      final inner = type.substring(open + 1, close);
      var depth = 0;
      final buffer = StringBuffer();
      final parts = <String>[];
      for (final rune in inner.codeUnits) {
        final char = String.fromCharCode(rune);
        if (char == '<') depth++;
        if (char == '>') depth--;
        if (char == ',' && depth == 0) {
          parts.add(buffer.toString());
          buffer.clear();
        } else {
          buffer.write(char);
        }
      }
      parts.add(buffer.toString());
      for (final part in parts) {
        final trimmed = part.trim();
        walk(trimmed);
        if (RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(trimmed) &&
            !known.contains(trimmed) &&
            !names.contains(trimmed)) {
          names.add(trimmed);
        }
      }
    }

    walk(target);
    return [for (final name in names) TypeParameter(name, span)];
  }

  Pattern patternLiteral() {
    var left = patternAnd();
    while (at(TokenKind.pipe)) {
      final span = left.span;
      take();
      left = OrPattern(left, patternAnd(), extent(span));
    }
    return left;
  }

  Pattern patternAnd() {
    var left = patternPostfix();
    while (word('and')) {
      final span = left.span;
      take();
      left = AndPattern(left, patternPostfix(), extent(span));
    }
    return left;
  }

  Pattern patternPostfix() {
    var pattern = patternPrimary();
    while (true) {
      if (word('as')) {
        final span = pattern.span;
        take();
        pattern = CastPattern(pattern, typeName(), extent(span));
        continue;
      }
      if (at(TokenKind.question)) {
        final span = pattern.span;
        take();
        pattern = NullCheckPattern(pattern, extent(span));
        continue;
      }
      if (at(TokenKind.bang)) {
        final span = pattern.span;
        take();
        pattern = NullAssertPattern(pattern, extent(span));
        continue;
      }
      return pattern;
    }
  }

  Pattern patternPrimary() {
    final span = current.span;
    if (relationalAhead()) {
      final operator = take().lexeme;
      return RelationalPattern(operator, expression(minimum: 3), extent(span));
    }
    const typeWords = {'int', 'double', 'num', 'bool', 'String', 'Null'};
    if (at(TokenKind.identifier) && typeWords.contains(current.lexeme)) {
      var type = take().lexeme;
      if (at(TokenKind.question) &&
          (peek().lexeme == 'shadow' ||
              (peek().kind == TokenKind.identifier &&
                  !const {'when', 'and', 'as', 'or', 'if', 'else'}
                      .contains(peek().lexeme)))) {
        take();
        type = '$type?';
      }
      final shadowed = word('shadow');
      if (shadowed) take();
      String? boundName;
      if (at(TokenKind.identifier) &&
          !const {'when', 'and', 'as', 'or', 'if', 'else'}
              .contains(current.lexeme)) {
        final next = name().lexeme;
        boundName = next == '_' ? null : next;
      }
      return TypedPattern(type, boundName, extent(span), shadow: shadowed);
    }
    if (word('shadow')) {
      take();
      final bound = name();
      return BindingPattern(bound.lexeme, bound.span, shadow: true);
    }
    if (at(TokenKind.identifier) && current.lexeme == '_') {
      take();
      return WildcardPattern(span);
    }
    if (at(TokenKind.number) ||
        (at(TokenKind.minus) && peek().kind == TokenKind.number) ||
        at(TokenKind.string) ||
        word('true') ||
        word('false') ||
        word('null')) {
      return LiteralPattern(prefix(), span);
    }
    if (word('map') && peek().kind == TokenKind.leftParen) {
      take();
      take();
      final keys = <Expression>[];
      final values = <Pattern>[];
      if (!at(TokenKind.rightParen)) {
        while (true) {
          keys.add(expression());
          expect(TokenKind.colon, ':');
          values.add(patternLiteral());
          if (!match(TokenKind.comma) || at(TokenKind.rightParen)) break;
        }
      }
      expect(TokenKind.rightParen, ')');
      return MapPattern(keys, values, extent(span));
    }
    if (word('map') && peek().kind == TokenKind.colon) {
      take();
      take();
      endLine();
      expect(TokenKind.indent, 'map pattern');
      final keys = <Expression>[];
      final values = <Pattern>[];
      while (!at(TokenKind.dedent) && !at(TokenKind.eof)) {
        keys.add(expression());
        expect(TokenKind.colon, ':');
        values.add(patternLiteral());
        endLine();
      }
      expect(TokenKind.dedent, 'end of map pattern');
      return MapPattern(keys, values, extent(span));
    }
    if (at(TokenKind.leftParen)) {
      take();
      final fields = <Pattern>[];
      final names = <String?>[];
      var comma = false;
      var hasNamed = false;
      if (!at(TokenKind.rightParen)) {
        while (true) {
          if (at(TokenKind.identifier) && peek().kind == TokenKind.colon) {
            names.add(name().lexeme);
            take();
            fields.add(patternLiteral());
            hasNamed = true;
          } else {
            names.add(null);
            fields.add(patternLiteral());
          }
          if (!match(TokenKind.comma)) break;
          comma = true;
          if (at(TokenKind.rightParen)) break;
        }
      }
      expect(TokenKind.rightParen, ')');
      if (fields.length == 1 && !comma && !hasNamed) return fields.single;
      return ConstructorPattern('', fields, names, extent(span));
    }
    if (at(TokenKind.leftBracket)) {
      take();
      final elements = <Pattern>[];
      if (!at(TokenKind.rightBracket)) {
        while (true) {
          if (at(TokenKind.spread)) {
            final rest = take();
            final shadowed = word('shadow');
            if (shadowed) take();
            String? bound;
            if (at(TokenKind.identifier) &&
                current.lexeme != '_' &&
                current.lexeme != 'when') {
              bound = name().lexeme;
            }
            elements.add(RestPattern(bound, rest.span, shadow: shadowed));
          } else {
            elements.add(patternLiteral());
          }
          if (!match(TokenKind.comma) || at(TokenKind.rightBracket)) break;
        }
      }
      expect(TokenKind.rightBracket, ']');
      return ListPattern(elements, extent(span));
    }
    final typeOrName = name();
    if (at(TokenKind.dot)) {
      Expression target = Identifier(typeOrName.lexeme, typeOrName.span);
      while (match(TokenKind.dot)) {
        final member = name();
        target = MemberAccess(target, member.lexeme, false, extent(span));
      }
      return LiteralPattern(target, extent(span));
    }
    var fullType = typeOrName.lexeme;
    var hasTypeArgs = false;
    if (at(TokenKind.less)) {
      final after = _skipAngles(index);
      if (after > index) {
        final saved = index;
        try {
          index = saved;
          take();
          final args = <String>[];
          do {
            args.add(typeName());
          } while (match(TokenKind.comma));
          expect(TokenKind.greater, '>');
          fullType = '$fullType<${args.join(', ')}>';
          hasTypeArgs = true;
        } catch (_) {
          index = saved;
        }
      }
    }
    if (at(TokenKind.leftParen)) {
      take();
      final fields = <Pattern>[];
      final names = <String?>[];
      if (!at(TokenKind.rightParen)) {
        do {
          if (at(TokenKind.identifier) && peek().kind == TokenKind.colon) {
            names.add(name().lexeme);
            take();
            fields.add(patternLiteral());
          } else {
            names.add(null);
            fields.add(patternLiteral());
          }
        } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
      }
      expect(TokenKind.rightParen, ')');
      return ConstructorPattern(fullType, fields, names, extent(span));
    }
    if (at(TokenKind.question) &&
        (peek().lexeme == 'shadow' ||
            (peek().kind == TokenKind.identifier &&
                !const {'when', 'and', 'as', 'or', 'if', 'else'}
                    .contains(peek().lexeme)))) {
      take();
      fullType = '$fullType?';
      hasTypeArgs = true;
    }
    if (word('shadow') ||
        (at(TokenKind.identifier) &&
            !const {'when', 'and', 'as', 'or', 'if', 'else'}
                .contains(current.lexeme))) {
      final shadowed = word('shadow');
      if (shadowed) take();
      final bound = name().lexeme;
      return TypedPattern(fullType, bound == '_' ? null : bound, extent(span),
          shadow: shadowed);
    }
    if (hasTypeArgs) {
      return TypedPattern(fullType, null, extent(span));
    }
    return BindingPattern(typeOrName.lexeme, typeOrName.span);
  }

  List<Parameter> parameterList() {
    expect(TokenKind.leftParen, '(');
    final parameters = <Parameter>[];
    if (!at(TokenKind.rightParen)) {
      do {
        if (match(TokenKind.leftBracket)) {
          if (at(TokenKind.rightBracket)) {
            fail('An optional parameter group cannot be empty');
          }
          do {
            parameters.add(parameter(optionalPositional: true));
          } while (match(TokenKind.comma) && !at(TokenKind.rightBracket));
          expect(TokenKind.rightBracket, ']');
        } else {
          parameters.add(parameter());
        }
      } while (match(TokenKind.comma) && !at(TokenKind.rightParen));
    }
    expect(TokenKind.rightParen, ')');
    final variadicAt = parameters.indexWhere((item) => item.variadic);
    if (variadicAt >= 0 && variadicAt != parameters.length - 1) {
      throw CompilerException('E503', 'A variadic parameter must be last',
          parameters[variadicAt].span);
    }
    return parameters;
  }

  Parameter parameter({bool optionalPositional = false}) {
    final span = current.span;
    final isCovariant = word('covariant') && peek().kind != TokenKind.colon;
    if (isCovariant) take();
    if (word('this') || word('super')) {
      final kind = take().lexeme;
      expect(TokenKind.dot, '.');
      final field = name();
      var type = '<field>';
      if (match(TokenKind.colon)) type = typeName();
      final requiredNamed = word('required');
      if (requiredNamed) take();
      Expression? defaultValue;
      if (match(TokenKind.equals)) defaultValue = expression();
      return Parameter(field.lexeme, type, false, extent(span),
          defaultValue: parameterDefault(
              defaultValue, optionalPositional, requiredNamed, false, span),
          initializing: kind,
          isCovariant: isCovariant,
          kind: optionalPositional
              ? ParameterKind.optionalPositional
              : requiredNamed
                  ? ParameterKind.requiredNamed
                  : null);
    }
    final variadic = at(TokenKind.spread);
    if (variadic) take();
    final mutable = word('var');
    if (mutable) take();
    final parameterName = name();
    expect(TokenKind.colon, ':');
    final type = typeName();
    final requiredNamed = word('required');
    if (requiredNamed) take();
    Expression? defaultValue;
    if (match(TokenKind.equals)) defaultValue = expression();
    return Parameter(
        parameterName.lexeme, type, mutable, extent(parameterName.span),
        defaultValue: parameterDefault(
            defaultValue, optionalPositional, requiredNamed, variadic, span),
        variadic: variadic,
        isCovariant: isCovariant,
        kind: optionalPositional
            ? ParameterKind.optionalPositional
            : requiredNamed
                ? ParameterKind.requiredNamed
                : null);
  }

  Expression? parameterDefault(Expression? value, bool optionalPositional,
      bool requiredNamed, bool variadic, SourceSpan span) {
    if (requiredNamed && (value != null || optionalPositional || variadic) ||
        variadic && (optionalPositional || value != null)) {
      throw CompilerException('E503',
          'Invalid required, optional or variadic parameter combination', span);
    }
    return value ?? (optionalPositional ? Literal(null, span) : null);
  }

  Parameter lambdaParameter({bool optionalPositional = false}) {
    final mutable = word('var');
    if (mutable) take();
    final parameterName = name();
    var type = '<infer>';
    if (match(TokenKind.colon)) type = typeName();
    final requiredNamed = word('required');
    if (requiredNamed) take();
    Expression? defaultValue;
    if (match(TokenKind.equals)) defaultValue = expression();
    return Parameter(parameterName.lexeme, type, mutable, parameterName.span,
        defaultValue: parameterDefault(defaultValue, optionalPositional,
            requiredNamed, false, parameterName.span),
        kind: optionalPositional
            ? ParameterKind.optionalPositional
            : requiredNamed
                ? ParameterKind.requiredNamed
                : null);
  }
}
