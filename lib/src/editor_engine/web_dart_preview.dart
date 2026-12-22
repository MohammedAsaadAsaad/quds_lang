/// Pure-Dart AST-to-Dart preview emitter for browser playgrounds (QudsPad).
///
/// Uses the real Quds [Lexer] and [Parser] AST with zero `dart:io` dependencies
/// so Flutter Web can display clean, readable equivalent Dart code side-by-side
/// with Quds source — including for scripts using `quds:ui`, `quds:viz`, or
/// `quds:engine3d`.
library;

import '../ast.dart';
import '../interpreter/universal_vm.dart';
import '../lexer.dart';
import '../parser.dart';
import '../radix_literals.dart';

/// Compiles [source] into Quds Universal Register Bytecode and returns its
/// human-readable disassembly (pure Dart, zero `dart:io`).
String disassembleQudsBytecode(String source, {String fileName = 'main.quds'}) {
  try {
    final tokens = const Lexer().tokenize(source, file: fileName);
    final program = Parser(tokens).parse(partial: true);
    final chunk = QudsUniversalCompiler.compile(program, name: fileName);
    return chunk.disassemble(maxInstructions: 200);
  } catch (e) {
    return '// Bytecode disassembly unavailable: $e\n';
  }
}

/// Result of pure-Dart AST transpilation preview for [source].
class QudsDartPreviewResult {
  const QudsDartPreviewResult({
    required this.dartCode,
    this.errors = const [],
  });

  final String dartCode;
  final List<String> errors;
}

/// Parses [source] with the real Quds lexer/parser and emits readable Dart.
QudsDartPreviewResult previewQudsAsDart(
  String source, {
  String fileName = 'main.quds',
}) {
  final errors = <String>[];
  try {
    final tokens = const Lexer().tokenize(source, file: fileName);
    final parser = Parser(tokens);
    final program = parser.parse(partial: true);
    for (final err in parser.errors) {
      errors.add('L${err.span.line}:${err.span.column} ${err.message}');
    }
    final emitter = _WebDartPreviewEmitter();
    final dart = emitter.emitProgram(program);
    return QudsDartPreviewResult(dartCode: dart, errors: errors);
  } on CompilerException catch (e) {
    return QudsDartPreviewResult(
      dartCode: '// Syntax error at L${e.span.line}:${e.span.column}\n'
          '// ${e.code}: ${e.message}\n',
      errors: ['L${e.span.line}:${e.span.column} ${e.message}'],
    );
  } catch (e) {
    return QudsDartPreviewResult(
      dartCode: '// Preview error: $e\n',
      errors: ['$e'],
    );
  }
}

class _WebDartPreviewEmitter {
  final StringBuffer _out = StringBuffer();
  int _indent = 0;

  String get _pad => '  ' * _indent;

  String emitProgram(Program program) {
    _out.writeln('// Generated Dart preview from Quds AST');
    final imports = <ImportDeclaration>[];
    final decls = <Statement>[];
    final topLevelScripts = <Statement>[];

    for (final stmt in program.statements) {
      if (stmt is ImportDeclaration) {
        imports.add(stmt);
      } else if (stmt is FunctionDeclaration ||
          stmt is ClassDeclaration ||
          stmt is AliasDeclaration ||
          stmt is UnitDeclaration ||
          stmt is BijectionDeclaration ||
          stmt is FlagsDeclaration ||
          stmt is LiteralUnionDeclaration ||
          stmt is ExtensionDeclaration) {
        decls.add(stmt);
      } else {
        topLevelScripts.add(stmt);
      }
    }

    for (final imp in imports) {
      _emitImport(imp);
    }
    if (imports.isNotEmpty) _out.writeln();

    for (final decl in decls) {
      _emitStatement(decl);
      _out.writeln();
    }

    if (topLevelScripts.isNotEmpty) {
      final hasMain = decls.any(
        (d) => d is FunctionDeclaration && d.name == 'main',
      );
      if (!hasMain) {
        final needsAsync = _containsAwait(topLevelScripts);
        _out.writeln(
          needsAsync ? 'Future<void> main() async {' : 'void main() {',
        );
        _indent++;
        for (final s in topLevelScripts) {
          _emitStatement(s);
        }
        _indent--;
        _out.writeln('}');
      } else {
        for (final s in topLevelScripts) {
          _emitStatement(s);
        }
      }
    }

    return _out.toString().trimRight() + '\n';
  }

  bool _containsAwait(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ExpressionStatement && s.expression is AwaitExpression) {
        return true;
      }
      if (s is Binding && s.value is AwaitExpression) return true;
    }
    return false;
  }

  void _emitImport(ImportDeclaration node) {
    final kw = node.export ? 'export' : 'import';
    final uri = node.uri.startsWith('quds:')
        ? "package:quds/${node.uri.substring(5)}.dart"
        : node.uri;
    final buf = StringBuffer("$kw '$uri'");
    if (node.deferred) buf.write(' deferred');
    if (node.prefix != null && node.prefix!.isNotEmpty) {
      buf.write(' as ${node.prefix}');
    }
    if (node.show.isNotEmpty) buf.write(' show ${node.show.join(', ')}');
    if (node.hide.isNotEmpty) buf.write(' hide ${node.hide.join(', ')}');
    buf.write(';');
    _out.writeln(buf);
  }

  String _dartType(String? raw) {
    if (raw == null || raw.isEmpty || raw == '<infer>') return 'dynamic';
    var t = raw.trim();
    if (t.startsWith('readonly ')) t = t.substring(9).trim();
    if (t.contains(' -> ')) {
      final idx = t.indexOf(' -> ');
      final params = t.substring(0, idx).trim();
      final ret = _dartType(t.substring(idx + 4));
      return '$ret Function$params';
    }
    return t;
  }

  void _emitStatement(Statement stmt) {
    switch (stmt) {
      case FunctionDeclaration():
        _emitFunction(stmt);
      case ClassDeclaration():
        _emitClass(stmt);
      case AliasDeclaration():
        _out.writeln(
            '${_pad}typedef ${stmt.name} = ${_dartType(stmt.target)};');
      case UnitDeclaration():
        _emitUnitPreview(stmt);
      case BijectionDeclaration():
        _emitBijectionPreview(stmt);
      case FlagsDeclaration():
        _emitFlagsPreview(stmt);
      case LiteralUnionDeclaration():
        _emitLiteralUnionPreview(stmt);
      case Binding():
        _emitBinding(stmt);
      case DestructureStatement(:final pattern, :final value, :final mutable):
        final kw = mutable ? 'var' : 'final';
        _out.writeln('$_pad$kw ${_pattern(pattern)} = ${_expr(value)};');
      case ReturnStatement():
        if (stmt.value == null) {
          _out.writeln('${_pad}return;');
        } else {
          _out.writeln('${_pad}return ${_expr(stmt.value!)};');
        }
      case ExpressionStatement():
        _out.writeln('${_pad}${_expr(stmt.expression)};');
      case IfStatement():
        _emitIf(stmt);
      case ForStatement():
        final awaitKw = stmt.awaiting ? 'await ' : '';
        if (stmt.index != null) {
          _out.writeln(
            '${_pad}${awaitKw}for (final _entry in ${_expr(stmt.iterable)}.entries) {',
          );
          _indent++;
          _out.writeln('${_pad}final ${stmt.index} = _entry.key;');
          _out.writeln('${_pad}final ${stmt.name} = _entry.value;');
        } else {
          _out.writeln(
            '${_pad}${awaitKw}for (final ${stmt.name} in ${_expr(stmt.iterable)}) {',
          );
          _indent++;
        }
        for (final s in stmt.body) {
          _emitStatement(s);
        }
        _indent--;
        _out.writeln('$_pad}');
      case WhileStatement():
        _out.writeln('${_pad}while (${_expr(stmt.condition)}) {');
        _indent++;
        for (final s in stmt.body) {
          _emitStatement(s);
        }
        _indent--;
        _out.writeln('$_pad}');
      case RepeatStatement():
        if (stmt.count != null) {
          _out.writeln(
            '${_pad}for (var _i = 0; _i < ${_expr(stmt.count!)}; _i++) {',
          );
          _indent++;
          for (final s in stmt.body) {
            _emitStatement(s);
          }
          _indent--;
          _out.writeln('$_pad}');
        } else {
          _out.writeln('${_pad}do {');
          _indent++;
          for (final s in stmt.body) {
            _emitStatement(s);
          }
          _indent--;
          final cond =
              stmt.condition == null ? 'false' : _expr(stmt.condition!);
          _out.writeln('$_pad} while ($cond);');
        }
      case TryStatement():
        _out.writeln('${_pad}try {');
        _indent++;
        for (final s in stmt.body) {
          _emitStatement(s);
        }
        _indent--;
        for (final c in stmt.catches) {
          final onPart = c.type == null ? '' : 'on ${_dartType(c.type)} ';
          final catchPart = c.name.isEmpty ? '' : 'catch (${c.name}) ';
          _out.writeln('$_pad} $onPart$catchPart{');
          _indent++;
          for (final s in c.body) {
            _emitStatement(s);
          }
          _indent--;
        }
        if (stmt.finallyBody.isNotEmpty) {
          _out.writeln('$_pad} finally {');
          _indent++;
          for (final s in stmt.finallyBody) {
            _emitStatement(s);
          }
          _indent--;
        }
        _out.writeln('$_pad}');
      case MatchStatement():
        _out.writeln('${_pad}switch (${_expr(stmt.value)}) {');
        _indent++;
        for (final arm in stmt.arms) {
          final guard = arm.guard == null ? '' : ' when ${_expr(arm.guard!)}';
          _out.writeln('${_pad}case ${_pattern(arm.pattern)}$guard:');
          _indent++;
          for (final s in arm.body) {
            _emitStatement(s);
          }
          _indent--;
        }
        _indent--;
        _out.writeln('$_pad}');
      case MemberAssignment():
        _out.writeln(
          '$_pad${_expr(stmt.object)}.${stmt.name} ${stmt.operator} ${_expr(stmt.value)};',
        );
      case IndexAssignment():
        _out.writeln(
          '$_pad${_expr(stmt.target)} ${stmt.operator} ${_expr(stmt.value)};',
        );
      case ThrowStatement():
        _out.writeln('${_pad}throw ${_expr(stmt.value)};');
      case RethrowStatement():
        _out.writeln('${_pad}rethrow;');
      case BreakStatement():
        _out.writeln('${_pad}break;');
      case ContinueStatement():
        _out.writeln('${_pad}continue;');
      case YieldStatement():
        _out.writeln(
          '${_pad}${stmt.star ? 'yield*' : 'yield'} ${_expr(stmt.value)};',
        );
      case SectionDeclaration():
        _out.writeln('$_pad// :: ${stmt.path}');
      default:
        _out.writeln('$_pad// ${stmt.runtimeType}');
    }
  }

  void _emitIf(IfStatement stmt) {
    _out.writeln('${_pad}if (${_expr(stmt.condition)}) {');
    _indent++;
    for (final s in stmt.thenBody) {
      _emitStatement(s);
    }
    _indent--;
    if (stmt.elseBody.isNotEmpty) {
      if (stmt.elseBody.length == 1 && stmt.elseBody.first is IfStatement) {
        _out.write('$_pad} else ');
        final nested = stmt.elseBody.first as IfStatement;
        final savedPad = _pad;
        _out.writeln('if (${_expr(nested.condition)}) {');
        _indent++;
        for (final s in nested.thenBody) {
          _emitStatement(s);
        }
        _indent--;
        if (nested.elseBody.isNotEmpty) {
          _out.writeln('$savedPad} else {');
          _indent++;
          for (final s in nested.elseBody) {
            _emitStatement(s);
          }
          _indent--;
        }
        _out.writeln('$savedPad}');
        return;
      }
      _out.writeln('$_pad} else {');
      _indent++;
      for (final s in stmt.elseBody) {
        _emitStatement(s);
      }
      _indent--;
    }
    _out.writeln('$_pad}');
  }

  void _emitBinding(Binding stmt) {
    if (stmt.operator != '=') {
      _out.writeln('$_pad${stmt.name} ${stmt.operator} ${_expr(stmt.value)};');
      return;
    }
    final kw = switch (stmt.mode) {
      BindingMode.constant => 'const',
      BindingMode.mutable ||
      BindingMode.shadowMutable =>
        stmt.type == null ? 'var' : _dartType(stmt.type),
      BindingMode.lateFinal =>
        stmt.type == null ? 'late final' : 'late final ${_dartType(stmt.type)}',
      BindingMode.lateMutable =>
        stmt.type == null ? 'late var' : 'late ${_dartType(stmt.type)}',
      _ => stmt.type == null ? 'final' : 'final ${_dartType(stmt.type)}',
    };
    _out.writeln('$_pad$kw ${stmt.name} = ${_expr(stmt.value)};');
  }

  String _params(List<Parameter> params) {
    final pos = <String>[];
    final named = <String>[];
    for (final p in params) {
      final baseType = p.type == '<infer>' ? 'dynamic' : _dartType(p.type);
      final t = p.variadic
          ? 'List<$baseType> '
          : (p.type == '<infer>' ? '' : '$baseType ');
      if (p.isNamed && !p.variadic) {
        final req = p.kind == ParameterKind.requiredNamed ? 'required ' : '';
        final def =
            p.defaultValue == null ? '' : ' = ${_expr(p.defaultValue!)}';
        named.add('$req$t${p.name}$def');
      } else {
        final def = p.variadic ? ' = const []' : '';
        pos.add('$t${p.name}$def');
      }
    }
    if (named.isEmpty) return pos.join(', ');
    if (pos.isEmpty) return '{${named.join(', ')}}';
    return '${pos.join(', ')}, {${named.join(', ')}}';
  }

  void _emitFunction(FunctionDeclaration fn) {
    for (final a in fn.annotations) {
      _out.writeln('$_pad@${a.name}');
    }
    final ret = fn.returnType == null
        ? (fn.isAsync ? 'Future<void>' : 'void')
        : _dartType(fn.returnType);
    final asyncMod = fn.isAsync ? ' async' : '';
    final header = '$_pad$ret ${fn.name}(${_params(fn.parameters)})$asyncMod';
    if (fn.expressionBody != null) {
      _out.writeln('$header => ${_expr(fn.expressionBody!)};');
      return;
    }
    _out.writeln('$header {');
    _indent++;
    for (final s in fn.body ?? const <Statement>[]) {
      _emitStatement(s);
    }
    _indent--;
    _out.writeln('$_pad}');
  }

  void _emitClass(ClassDeclaration cls) {
    for (final a in cls.annotations) {
      _out.writeln('$_pad@${a.name}');
    }
    if (cls.kind == 'sealedType') {
      _out.writeln('${_pad}sealed class ${cls.name} {}');
      for (final c in cls.cases) {
        _out.writeln('${_pad}final class ${c.name} extends ${cls.name} {');
        _indent++;
        for (final f in c.fields) {
          _out.writeln('${_pad}final ${_dartType(f.type)} ${f.name};');
        }
        if (c.fields.isNotEmpty) {
          final ctorParams =
              c.fields.map((f) => 'required this.${f.name}').join(', ');
          _out.writeln('${_pad}const ${c.name}({$ctorParams});');
        } else {
          _out.writeln('${_pad}const ${c.name}();');
        }
        _indent--;
        _out.writeln('$_pad}');
      }
      return;
    }

    if (cls.kind == 'extensionType' && cls.fields.length == 1) {
      final f = cls.fields.single;
      final rep = _dartType(f.type);
      if (cls.requirements.isEmpty) {
        _out.writeln('${_pad}extension type const ${cls.name}($rep value) {}');
      } else {
        _out.writeln('${_pad}extension type const ${cls.name}._($rep value) {');
        final checks = cls.requirements
            .map((r) =>
                'if (!(${_expr(r)})) throw ArgumentError(\'require failed\');')
            .join(' ');
        final tryChecks = cls.requirements
            .map((r) => 'if (!(${_expr(r)})) return null;')
            .join(' ');
        _out.writeln(
            '$_pad  factory ${cls.name}($rep value) { $checks return ${cls.name}._(value); }');
        _out.writeln(
            '$_pad  static ${cls.name}? tryWrap($rep value) { $tryChecks return ${cls.name}._(value); }');
        _out.writeln('$_pad}');
      }
      return;
    }

    final prefix = cls.kind == 'sealed'
        ? 'sealed class'
        : cls.kind == 'mixin'
            ? 'mixin'
            : 'class';
    final ext = cls.superclass == null ? '' : ' extends ${cls.superclass}';
    final impl = cls.interfaces.isEmpty
        ? ''
        : ' implements ${cls.interfaces.join(', ')}';
    _out.writeln('$_pad$prefix ${cls.name}$ext$impl {');
    _indent++;
    for (final entry in cls.interfaceDelegates.entries) {
      _out.writeln('$_pad// Delegates ${entry.key} to ${entry.value}');
    }
    for (final f in cls.fields) {
      final fin = f.mutable ? '' : 'final ';
      final init = f.initializer == null ? '' : ' = ${_expr(f.initializer!)}';
      _out.writeln('$_pad$fin${_dartType(f.type)} ${f.name}$init;');
    }
    if (cls.fields.isNotEmpty && cls.constructors.isEmpty) {
      _out.writeln();
      final ctorPrefix = cls.requirements.isEmpty ? 'const ' : '';
      _out.writeln('$_pad$ctorPrefix${cls.name}({');
      _indent++;
      for (final f in cls.fields) {
        final req = f.initializer == null ? 'required ' : '';
        final def = f.initializer == null ? '' : ' = ${_expr(f.initializer!)}';
        _out.writeln('$_pad${req}this.${f.name}$def,');
      }
      _indent--;
      if (cls.requirements.isEmpty) {
        _out.writeln('$_pad});');
      } else {
        _out.writeln('$_pad}) {');
        _indent++;
        for (final req in cls.requirements) {
          _out.writeln(
              '${_pad}if (!(${_expr(req)})) throw ArgumentError(\'Invariant failed for ${cls.name}\');');
        }
        _indent--;
        _out.writeln('$_pad}');
      }
    }
    if (cls.kind == 'value' && cls.fields.isNotEmpty) {
      _emitValueClassBoilerplate(cls);
    }
    if (hasAnnotation(cls.annotations, 'Json') && cls.fields.isNotEmpty) {
      _emitJsonBoilerplate(cls);
    }
    for (final m in cls.methods) {
      _out.writeln();
      _emitFunction(m);
    }
    _indent--;
    _out.writeln('$_pad}');
  }

  void _emitValueClassBoilerplate(ClassDeclaration cls) {
    final fields = cls.fields;
    // copyWith
    _out.writeln();
    _out.writeln('$_pad${cls.name} copyWith({');
    _indent++;
    for (final f in fields) {
      final t = _dartType(f.type);
      final nullable = t.endsWith('?') ? t : '$t?';
      _out.writeln('$_pad$nullable ${f.name},');
    }
    _indent--;
    _out.writeln('$_pad}) {');
    _indent++;
    _out.writeln('${_pad}return ${cls.name}(');
    _indent++;
    for (final f in fields) {
      _out.writeln('$_pad${f.name}: ${f.name} ?? this.${f.name},');
    }
    _indent--;
    _out.writeln('$_pad);');
    _indent--;
    _out.writeln('$_pad}');

    // operator ==
    _out.writeln();
    _out.writeln('$_pad@override');
    _out.writeln('${_pad}bool operator ==(Object other) =>');
    _indent++;
    _out.writeln('${_pad}identical(this, other) ||');
    _out.writeln('${_pad}other is ${cls.name} &&');
    for (var i = 0; i < fields.length; i++) {
      final f = fields[i];
      final sep = i == fields.length - 1 ? ';' : ' &&';
      _out.writeln('$_pad${f.name} == other.${f.name}$sep');
    }
    _indent--;

    // hashCode
    _out.writeln();
    _out.writeln('$_pad@override');
    final hashArgs = fields.map((f) => f.name).join(', ');
    if (fields.length == 1) {
      _out.writeln('${_pad}int get hashCode => $hashArgs.hashCode;');
    } else {
      _out.writeln('${_pad}int get hashCode => Object.hash($hashArgs);');
    }

    // toString
    _out.writeln();
    _out.writeln('$_pad@override');
    final parts = fields.map((f) => '${f.name}: \$${f.name}').join(', ');
    _out.writeln("${_pad}String toString() => '${cls.name}($parts)';");
  }

  void _emitJsonBoilerplate(ClassDeclaration cls) {
    _out.writeln();
    _out.writeln('${_pad}Map<String, dynamic> toJson() => {');
    _indent++;
    for (final f in cls.fields) {
      _out.writeln("$_pad'${f.name}': ${f.name},");
    }
    _indent--;
    _out.writeln('$_pad};');

    _out.writeln();
    _out.writeln(
      '${_pad}factory ${cls.name}.fromJson(Map<String, dynamic> json) => ${cls.name}(',
    );
    _indent++;
    for (final f in cls.fields) {
      _out.writeln(
          "$_pad${f.name}: json['${f.name}'] as ${_dartType(f.type)},");
    }
    _indent--;
    _out.writeln('$_pad);');
  }

  String _expr(Expression e) {
    return switch (e) {
      Literal(:final value) => switch (value) {
          null => 'null',
          String() => _quoteString(value),
          _ => '$value',
        },
      Identifier(:final name) => name,
      ThisExpression() => 'this',
      UnaryExpression(:final operator, :final operand) => operator == '!'
          ? '${_expr(operand)}!'
          : '${operator == 'not' ? '!' : operator}${_expr(operand)}',
      BinaryExpression(:final left, :final operator, :final right) =>
        operator == '**'
            ? 'math.pow(${_expr(left)}, ${_expr(right)})'
            : '${_expr(left)} ${_dartOp(operator)} ${_expr(right)}',
      MemberAccess(:final object, :final name, :final nullAware) =>
        '${_expr(object)}${nullAware ? '?.' : '.'}$name',
      IndexExpression(:final object, :final index, :final nullAware) => nullAware
          ? '((_q) => _q == null ? null : _q[${_expr(index)}])(${_expr(object)})'
          : '${_expr(object)}[${_expr(index)}]',
      MultiIndexExpression(:final object, :final axes, :final nullAware) =>
        nullAware
            ? '((_q) => _q == null ? null : _q[${axes.map((a) => a.start != null ? _expr(a.start!) : '0').join('][')}])(${_expr(object)})'
            : '${_expr(object)}[${axes.map((a) => a.start != null ? _expr(a.start!) : '0').join('][')}]',
      SliceExpression(
        :final object,
        :final start,
        :final end,
        :final nullAware
      ) =>
        nullAware
            ? '((_q) => _q == null ? null : _q.sublist(${start == null ? '0' : _expr(start)}${end == null ? '' : ', ${_expr(end)}'}))(${_expr(object)})'
            : '${_expr(object)}.sublist(${start == null ? '0' : _expr(start)}${end == null ? '' : ', ${_expr(end)}'})',
      FormatSpecExpression(:final value, :final spec) =>
        '_qFormat(${_expr(value)}, ${_quoteString(spec)})',
      WalrusExpression(:final name, :final value) =>
        '($name = ${_expr(value)})',
      GeneratorExpression(:final body) =>
        '(() sync* { ${_emitGenBody(body)} })()',
      CallExpression(:final callee, :final arguments) =>
        '${_expr(callee)}(${arguments.map((a) => a.name == null ? _expr(a.value) : '${a.name}: ${_expr(a.value)}').join(', ')})',
      TypeApplication(:final callee, :final arguments) =>
        '${_expr(callee)}<${arguments.map(_dartType).join(', ')}>',
      ListExpression(:final elements) =>
        '[${elements.map(_collectionEl).join(', ')}]',
      SetExpression(:final elements) =>
        '{${elements.map(_collectionEl).join(', ')}}',
      MapExpression(:final keys, :final values) =>
        '{${List.generate(keys.length, (i) => '${_expr(keys[i])}: ${_expr(values[i])}').join(', ')}}',
      InterpolatedString(:final parts) => _emitInterpolation(parts),
      AwaitExpression(:final operand) => 'await ${_expr(operand)}',
      AwaitAllExpression(:final arms) =>
        'await Future.wait([${arms.map(_expr).join(', ')}])',
      AwaitRaceExpression(:final arms) =>
        'await Future.any([${arms.map(_expr).join(', ')}])',
      AwaitSettledExpression(:final arms) =>
        'await Future.wait([${arms.map((a) => '(() async { try { return Ok(await ${_expr(a)}); } catch (e) { return Error(e); } })()').join(', ')}])',
      AwaitIsolateExpression(:final call) =>
        'await Isolate.run(() => ${_expr(call)})',
      IfExpression(:final condition, :final thenValue, :final elseValue) =>
        '(${_expr(condition)} ? ${_expr(thenValue)} : ${_expr(elseValue)})',
      Lambda(
        :final parameters,
        :final expressionBody,
        :final body,
        :final isAsync
      ) =>
        _emitLambda(parameters, expressionBody, body, isAsync),
      MatchExpression(:final value, :final arms) =>
        'switch (${_expr(value)}) {\n${arms.map((a) => '$_pad  ${_pattern(a.pattern)} => ${_expr(a.result)},').join('\n')}\n$_pad}',
      WithExpression(:final receiver, :final fields, :final values) =>
        _emitWithPreview(_expr(receiver), fields, values),
      NullSafePipeExpression(:final left, :final tempName, :final call) =>
        '(() { final $tempName = ${_expr(left)}; return $tempName == null ? null : ${_expr(call)}; })()',
      ConversionExpression(:final operand, :final type, :final safe) =>
        _emitConversion(operand, type, safe),
      TypeTestExpression(:final operand, :final operator, :final type) =>
        '${_expr(operand)} $operator ${_dartType(type)}',
      RangeExpression(:final start, :final end, :final inclusive) =>
        'range(${_expr(start)}, ${_expr(end)}, inclusive: $inclusive)',
      RecordExpression(:final fields, :final names) =>
        '(${List.generate(fields.length, (i) => i < names.length && names[i] != null ? '${names[i]}: ${_expr(fields[i])}' : _expr(fields[i])).join(', ')})',
      ChainComparison(:final operands, :final operators) => List.generate(
          operators.length,
          (i) =>
              '${_expr(operands[i])} ${operators[i]} ${_expr(operands[i + 1])}',
        ).join(' && '),
      UnitLiteral(:final raw) => raw,
      RadixLiteral(:final raw) => _previewRadix(raw),
      DecimalLiteral(:final raw) => _previewDecimal(raw),
      RegexLiteral(:final pattern, :final flags) =>
        _previewRegex(pattern, flags),
      _ => e.runtimeType.toString(),
    };
  }

  String _emitGenBody(Expression node) {
    if (node is CollectionFor) {
      final inner = node.body.map(_emitGenBody).join(' ');
      final wrapped = node.filter != null
          ? 'if (${_expr(node.filter!)}) { $inner }'
          : inner;
      return 'for (final ${node.name} in ${_expr(node.iterable)}) { $wrapped }';
    }
    if (node is CollectionIf) {
      final inner = node.thenElements.map(_emitGenBody).join(' ');
      return 'if (${_expr(node.condition)}) { $inner }';
    }
    return 'yield ${_expr(node)};';
  }

  String _previewRadix(String raw) {
    try {
      final info = parseRadixLiteralText(raw);
      return 'RadixNumber(digits: BigInt.from(${info.digits}), scale: ${info.scale}, base: ${info.base})';
    } on FormatException {
      return '/* invalid radix literal: $raw */';
    }
  }

  String _previewDecimal(String raw) {
    try {
      final info = parseDecimalLiteralText(raw);
      return 'Decimal(digits: BigInt.from(${info.digits}), scale: ${info.scale})';
    } on FormatException {
      return '/* invalid decimal literal: $raw */';
    }
  }

  String _previewRegex(String pattern, String flags) {
    final escaped = pattern.replaceAll("'", r"\'");
    final args = <String>[
      "r'$escaped'",
      if (flags.contains('m')) 'multiLine: true',
      if (flags.contains('i')) 'caseSensitive: false',
      if (flags.contains('u')) 'unicode: true',
      if (flags.contains('s')) 'dotAll: true',
    ];
    return 'RegExp(${args.join(', ')})';
  }

  String _emitConversion(Expression operand, String type, bool safe) {
    final target = _dartType(type);
    final inner = _expr(operand);
    if (target == 'double') {
      return safe
          ? 'double.tryParse($inner.toString())'
          : 'double.parse($inner.toString())';
    }
    if (target == 'int') {
      return safe
          ? 'int.tryParse($inner.toString())'
          : 'int.parse($inner.toString())';
    }
    if (target == 'String') {
      return '$inner.toString()';
    }
    return '${safe ? 'tryConvert' : 'convert'}<$target>($inner)';
  }

  String _collectionEl(Expression el) {
    if (el is SpreadElement) {
      return '${el.nullAware ? '...?' : '...'}${_expr(el.operand)}';
    }
    if (el is CollectionIf) {
      final thenPart = el.thenElements.length == 1
          ? _collectionEl(el.thenElements.first)
          : '...[${el.thenElements.map(_collectionEl).join(', ')}]';
      final elsePart = el.elseElements.isEmpty
          ? ''
          : ' else ${el.elseElements.length == 1 ? _collectionEl(el.elseElements.first) : '...[${el.elseElements.map(_collectionEl).join(', ')}]'}';
      return 'if (${_expr(el.condition)}) $thenPart$elsePart';
    }
    if (el is CollectionFor) {
      final body = el.body.length == 1
          ? _collectionEl(el.body.first)
          : '...[${el.body.map(_collectionEl).join(', ')}]';
      return 'for (final ${el.name} in ${_expr(el.iterable)}) $body';
    }
    return _expr(el);
  }

  String _emitLambda(
    List<Parameter> parameters,
    Expression? expressionBody,
    List<Statement>? body,
    bool isAsync,
  ) {
    final asyncKw = isAsync ? ' async' : '';
    final pStr = '(${_params(parameters)})$asyncKw';
    if (expressionBody != null) {
      return '$pStr => ${_expr(expressionBody)}';
    }
    final inner = _WebDartPreviewEmitter().._indent = _indent + 1;
    for (final s in body ?? const <Statement>[]) {
      inner._emitStatement(s);
    }
    return '$pStr {\n${inner._out}$_pad}';
  }

  String _pattern(Pattern p) {
    return switch (p) {
      WildcardPattern() => '_',
      BindingPattern(:final name) => name,
      LiteralPattern(:final literal) => _expr(literal),
      RelationalPattern(:final operator, :final value) =>
        '$operator ${_expr(value)}',
      TypedPattern(:final type, :final name) =>
        name == null ? _dartType(type) : '${_dartType(type)} $name',
      ConstructorPattern(:final typeName, :final fields, :final names) =>
        '$typeName(${List.generate(fields.length, (i) => i < names.length && names[i] != null ? '${names[i]}: ${_pattern(fields[i])}' : _pattern(fields[i])).join(', ')})',
      OrPattern(:final left, :final right) =>
        '${_pattern(left)} || ${_pattern(right)}',
      _ => '_',
    };
  }

  String _dartOp(String op) => switch (op) {
        'and' => '&&',
        'or' => '||',
        _ => op,
      };

  String _quoteString(String s) {
    final esc = s
        .replaceAll('\\', r'\\')
        .replaceAll("'", r"\'")
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\r')
        .replaceAll('\t', r'\t')
        .replaceAll(r'$', r'\$');
    return "'$esc'";
  }

  String _emitInterpolation(List<Expression> parts) {
    final buf = StringBuffer("'");
    for (final part in parts) {
      if (part is Literal && part.value is String) {
        final s = (part.value as String)
            .replaceAll('\\', r'\\')
            .replaceAll("'", r"\'")
            .replaceAll('\n', r'\n')
            .replaceAll(r'$', r'\$');
        buf.write(s);
      } else if (part is Identifier) {
        buf.write('\$${part.name}');
      } else {
        buf.write('\${${_expr(part)}}');
      }
    }
    buf.write("'");
    return buf.toString();
  }

  String _emitWithPreview(
      String receiverExpr, List<String> fields, List<Expression> values) {
    final entries = <(List<String>, Expression)>[
      for (var i = 0; i < fields.length; i++) (fields[i].split('.'), values[i]),
    ];
    String build(String target, List<(List<String>, Expression)> items) {
      final direct = <String, Expression>{};
      final grouped = <String, List<(List<String>, Expression)>>{};
      for (final (segs, expr) in items) {
        if (segs.length == 1) {
          direct[segs.first] = expr;
        } else {
          grouped
              .putIfAbsent(segs.first, () => [])
              .add((segs.sublist(1), expr));
        }
      }
      final args = <String>[
        for (final e in direct.entries) '${e.key}: ${_expr(e.value)}',
        for (final e in grouped.entries)
          '${e.key}: ${build('$target.${e.key}', e.value)}',
      ];
      return '$target.copyWith(${args.join(', ')})';
    }

    return build(receiverExpr, entries);
  }

  void _emitUnitPreview(UnitDeclaration unit) {
    final rep = _dartType(unit.underlyingType);
    if (unit.formulaLeft != null &&
        unit.formulaOp != null &&
        unit.formulaRight != null) {
      _out.writeln(
          '$_pad// Derived unit: ${unit.formulaLeft} ${unit.formulaOp} ${unit.formulaRight}');
    }
    _out.writeln('${_pad}extension type const ${unit.name}($rep value) {');
    _indent++;
    for (final s in unit.scales) {
      final f = _expr(s.factorExpr);
      _out.writeln(
          '${_pad}factory ${unit.name}.${s.name}(${unit.underlyingType == 'int' ? 'int' : 'num'} v) => ${unit.name}(${unit.underlyingType == 'int' ? 'v * ($f)' : 'v.toDouble() * ($f)'});');
    }
    _indent--;
    _out.writeln('$_pad}');
  }

  void _emitBijectionPreview(BijectionDeclaration bij) {
    String cap(String s) =>
        s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
    _out.writeln('${_pad}abstract final class ${bij.name} {');
    _indent++;
    final fwd = bij.entries
        .map((e) => '${_expr(e.left)}: ${_expr(e.right)}')
        .join(', ');
    final bwd = bij.entries
        .map((e) => '${_expr(e.right)}: ${_expr(e.left)}')
        .join(', ');
    _out.writeln('${_pad}static const forward = {$fwd};');
    _out.writeln('${_pad}static const backward = {$bwd};');
    if (bij.rightName != null) {
      final p = bij.leftName ?? 'key';
      _out.writeln(
          '${_pad}static Object? to${cap(bij.rightName!)}(Object $p) => forward[$p];');
    }
    if (bij.leftName != null) {
      final p = bij.rightName ?? 'value';
      _out.writeln(
          '${_pad}static Object? to${cap(bij.leftName!)}(Object $p) => backward[$p];');
    }
    _indent--;
    _out.writeln('$_pad}');
  }

  void _emitFlagsPreview(FlagsDeclaration f) {
    _out.writeln('${_pad}extension type const ${f.name}._(int bits) {');
    _indent++;
    _out.writeln('${_pad}static const ${f.name} none = ${f.name}._(0);');
    var nextBit = 0;
    for (final e in f.entries) {
      if (e.valueExpr == null) {
        _out.writeln(
            '${_pad}static const ${f.name} ${e.name} = ${f.name}._(1 << $nextBit);');
        nextBit++;
      } else {
        _out.writeln(
            '${_pad}static const ${f.name} ${e.name} = ${f.name}._(${_expr(e.valueExpr!)});');
      }
    }
    _indent--;
    _out.writeln('$_pad}');
  }

  void _emitLiteralUnionPreview(LiteralUnionDeclaration u) {
    final first = u.values.isNotEmpty ? u.values.first : null;
    final base = first is Literal && first.value is String ? 'String' : 'int';
    final allowed = u.values.map(_expr).join(' | ');
    _out.writeln('${_pad}typedef ${u.name} = $base; // Allowed: $allowed');
  }
}
