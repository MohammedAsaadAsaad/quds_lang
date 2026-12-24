part of '../bytecode_vm.dart';

/// Compiles a pure-Quds [Program] AST into a typed 3-address register
/// [QudsBytecodeProgram]. Returns `null` when unsupported dynamic features
/// require the AST evaluator.
class QudsBytecodeCompiler {
  QudsBytecodeCompiler._(this._file);

  final String _file;
  final Map<String, int> _fnIndices = {};
  final Map<String, FunctionDeclaration> _fnDecls = {};
  final Map<String, List<_RegKind>> _fnParamKinds = {};
  final Map<String, _RegKind> _fnReturnKinds = {};
  final Map<String, int> _globalSlots = {};
  final List<String> _globalNames = [];
  final Set<String> _sharedGlobals = {};
  final Set<String> _mathPrefixes = {};

  static QudsBytecodeProgram? tryCompile(
    Program program, {
    String file = '<bytecode>',
  }) {
    final compiler = QudsBytecodeCompiler._(file);
    try {
      return compiler._compileProgram(program);
    } on _UnsupportedBytecode {
      return null;
    }
  }

  /// Compiles the maximal subset of pure-compute functions from [allFns] into a
  /// Tier-1 unboxed register [QudsBytecodeProgram] so Universal VM scripts (such
  /// as `quds:viz` animations or multi-file projects) can execute hot numeric
  /// kernels at full 90M+ ops/sec speed.
  static QudsBytecodeProgram? tryCompilePureFunctions(
    List<FunctionDeclaration> allFns, {
    String file = '<bytecode>',
    Set<String> mathPrefixes = const {},
  }) {
    if (allFns.isEmpty) return null;
    final nameCounts = <String, int>{};
    for (final fn in allFns) {
      nameCounts[fn.name] = (nameCounts[fn.name] ?? 0) + 1;
    }
    final candidates = <FunctionDeclaration>[];
    for (final fn in allFns) {
      if ((nameCounts[fn.name] ?? 0) > 1) {
        continue; // Overloads use Universal VM
      }
      if (fn.isAsync ||
          fn.isDecorator ||
          fn.annotations.isNotEmpty ||
          fn.generator.isNotEmpty ||
          fn.typeParameters.isNotEmpty ||
          fn.requires.isNotEmpty ||
          fn.ensures.isNotEmpty ||
          fn.parameters.any(
            (p) => p.isNamed || p.variadic || p.defaultValue != null,
          )) {
        continue;
      }
      candidates.add(fn);
    }
    if (candidates.isEmpty) return null;

    // First try compiling all candidates together (supports mutual calls).
    final synthetic = <Statement>[
      for (final p in mathPrefixes)
        ImportDeclaration('dart:math', p, candidates.first.span),
      if (mathPrefixes.isEmpty)
        ImportDeclaration('dart:math', null, candidates.first.span),
      ...candidates,
    ];
    final combined = tryCompile(
      Program(synthetic, candidates.first.span),
      file: file,
    );
    if (combined != null) return combined;

    // Otherwise greedily compile individual self-contained pure functions.
    final accepted = <FunctionDeclaration>[];
    for (final fn in candidates) {
      final probe = tryCompile(
        Program([
          for (final p in mathPrefixes)
            ImportDeclaration('dart:math', p, fn.span),
          if (mathPrefixes.isEmpty)
            ImportDeclaration('dart:math', null, fn.span),
          ...accepted,
          fn,
        ], fn.span),
        file: file,
      );
      if (probe != null) {
        accepted.add(fn);
      }
    }
    if (accepted.isEmpty) return null;
    return tryCompile(
      Program([
        for (final p in mathPrefixes)
          ImportDeclaration('dart:math', p, accepted.first.span),
        if (mathPrefixes.isEmpty)
          ImportDeclaration('dart:math', null, accepted.first.span),
        ...accepted,
      ], accepted.first.span),
      file: file,
    );
  }

  static QudsBytecodeProgram? tryCompileSource(
    String source, {
    String file = '<bytecode>',
  }) {
    final tokens = const Lexer().tokenize(source, file: file);
    final program = Parser(tokens).parse();
    return tryCompile(program, file: file);
  }

  /// Compiles a pure-compute [WhileStatement] found inside an otherwise
  /// general-purpose function (e.g. a function that later calls `quds:math`,
  /// `quds:viz`, or `quds:web`) into a standalone Tier-1 unboxed register VM
  /// kernel.
  ///
  /// - [scalarParamNames] / [scalarParamTypes] capture outer scalars (`int`,
  ///   `double`, `bool`).
  /// - [emptyListNames] capture outer empty `List`s populated inside the loop,
  ///   activating Tier-1 unboxed `Int64List` / `Float64List` specialization.
  /// - [mutatedScalarNames] are returned alongside [emptyListNames] so the
  ///   caller can commit updated values back into the enclosing environment.
  static QudsCompiledLoopKernel? tryCompileWhileLoop(
    WhileStatement stmt, {
    required List<String> scalarParamNames,
    required List<String> scalarParamTypes,
    required List<String> emptyListNames,
    required List<String> mutatedScalarNames,
    Set<String> mathPrefixes = const {},
    String file = '<loop-kernel>',
  }) {
    if (stmt.elseBody.isNotEmpty) return null;
    final span = stmt.span;
    final mutatedSet = mutatedScalarNames.toSet();
    final params = <Parameter>[
      for (var i = 0; i < scalarParamNames.length; i++)
        Parameter(
          scalarParamNames[i],
          scalarParamTypes[i],
          mutatedSet.contains(scalarParamNames[i]),
          span,
        ),
    ];

    final body = <Statement>[
      for (final listName in emptyListNames)
        Binding(
          listName,
          BindingMode.mutable,
          null,
          '=',
          ListExpression(const [], span),
          span,
        ),
      stmt,
      ReturnStatement(
        ListExpression(
          [
            for (final listName in emptyListNames) Identifier(listName, span),
            for (final scalarName in mutatedScalarNames)
              Identifier(scalarName, span),
          ],
          span,
        ),
        span,
      ),
    ];

    final syntheticFn = FunctionDeclaration(
      '__quds_loop_kernel__',
      params,
      null,
      body,
      null,
      span,
    );

    final syntheticProgram = Program(
      [
        for (final p in mathPrefixes) ImportDeclaration('dart:math', p, span),
        if (mathPrefixes.isEmpty) ImportDeclaration('dart:math', null, span),
        syntheticFn,
      ],
      span,
    );

    final compiled = tryCompile(syntheticProgram, file: file);
    if (compiled == null || compiled.functions.isEmpty) return null;
    return QudsCompiledLoopKernel(
      program: compiled,
      fnIndex: 0,
      scalarParamNames: List.unmodifiable(scalarParamNames),
      emptyListNames: List.unmodifiable(emptyListNames),
      mutatedScalarNames: List.unmodifiable(mutatedScalarNames),
    );
  }

  int _ensureGlobal(String name) {
    final existing = _globalSlots[name];
    if (existing != null) return existing;
    final slot = _globalNames.length;
    _globalNames.add(name);
    _globalSlots[name] = slot;
    return slot;
  }

  /// Ensures Tier-1 never silently bypasses QUDS-090 immutability (`E202`),
  /// accidental shadowing (`E203`), or reactive/late/shadow bindings.
  static void _validateBindingSemantics(
    List<Statement> stmts,
    Map<String, bool> outerMutable,
  ) {
    final localMutable = <String, bool>{};
    for (final stmt in stmts) {
      switch (stmt) {
        case Binding():
          if (stmt.mode == BindingMode.shadow ||
              stmt.mode == BindingMode.shadowMutable ||
              stmt.mode == BindingMode.lateFinal ||
              stmt.mode == BindingMode.lateMutable ||
              stmt.mode == BindingMode.state ||
              stmt.mode == BindingMode.computed ||
              stmt.open) {
            throw const _UnsupportedBytecode();
          }
          final isExplicitDecl = stmt.mode == BindingMode.mutable ||
              stmt.mode == BindingMode.constant ||
              stmt.type != null;
          if (stmt.operator != '=') {
            final isMut = localMutable[stmt.name] ?? outerMutable[stmt.name];
            if (isMut != true) throw const _UnsupportedBytecode();
          } else if (isExplicitDecl) {
            if (localMutable.containsKey(stmt.name) ||
                outerMutable.containsKey(stmt.name)) {
              throw const _UnsupportedBytecode();
            }
            localMutable[stmt.name] = stmt.mode == BindingMode.mutable;
          } else {
            // Inferred `name = value`
            if (localMutable.containsKey(stmt.name)) {
              if (!localMutable[stmt.name]!) {
                throw const _UnsupportedBytecode();
              }
            } else if (outerMutable.containsKey(stmt.name)) {
              if (!outerMutable[stmt.name]!) {
                throw const _UnsupportedBytecode();
              }
            } else {
              localMutable[stmt.name] = false;
            }
          }
        case IfStatement(:final thenBody, :final elseBody):
          final merged = {...outerMutable, ...localMutable};
          _validateBindingSemantics(thenBody, merged);
          if (elseBody.isNotEmpty) _validateBindingSemantics(elseBody, merged);
        case WhileStatement(:final body, :final elseBody):
          final merged = {...outerMutable, ...localMutable};
          _validateBindingSemantics(body, merged);
          if (elseBody.isNotEmpty) _validateBindingSemantics(elseBody, merged);
        case ForStatement(
            :final name,
            :final index,
            :final body,
            :final elseBody
          ):
          final merged = {
            ...outerMutable,
            ...localMutable,
            name: false,
            if (index != null) index: false,
          };
          _validateBindingSemantics(body, merged);
          if (elseBody.isNotEmpty) _validateBindingSemantics(elseBody, merged);
        default:
          break;
      }
    }
  }

  QudsBytecodeProgram _compileProgram(Program program) {
    final topStmts = <Statement>[];
    final fnList = <FunctionDeclaration>[];

    for (final stmt in program.statements) {
      if (stmt is ImportDeclaration) {
        if (stmt.uri == 'dart:math') {
          if (stmt.deferred || stmt.show.isNotEmpty || stmt.hide.isNotEmpty) {
            throw const _UnsupportedBytecode();
          }
          if (stmt.prefix != null) _mathPrefixes.add(stmt.prefix!);
          continue;
        }
        throw const _UnsupportedBytecode();
      }
      if (stmt is FunctionDeclaration) {
        if (stmt.isAsync ||
            stmt.isDecorator ||
            stmt.annotations.isNotEmpty ||
            stmt.generator.isNotEmpty ||
            stmt.typeParameters.isNotEmpty ||
            _fnIndices.containsKey(stmt.name) ||
            stmt.parameters.any(
              (p) => p.isNamed || p.variadic || p.defaultValue != null,
            )) {
          throw const _UnsupportedBytecode();
        }
        _fnIndices[stmt.name] = fnList.length;
        _fnDecls[stmt.name] = stmt;
        fnList.add(stmt);
      } else {
        topStmts.add(stmt);
      }
    }

    _validateBindingSemantics(topStmts, const {});
    for (final fn in fnList) {
      if (fn.body != null) {
        final params = {for (final p in fn.parameters) p.name: p.mutable};
        _validateBindingSemantics(fn.body!, params);
      }
    }

    final topLevelVars = <String>{};
    final globalMutable = <String, bool>{};
    for (final stmt in topStmts) {
      if (stmt is Binding) {
        topLevelVars.add(stmt.name);
        _ensureGlobal(stmt.name);
        globalMutable.putIfAbsent(
            stmt.name, () => stmt.mode == BindingMode.mutable);
      } else if (stmt is ForStatement) {
        topLevelVars.add(stmt.name);
        _ensureGlobal(stmt.name);
        globalMutable.putIfAbsent(stmt.name, () => false);
      }
    }

    for (final fn in fnList) {
      final paramAndLocal = <String>{for (final p in fn.parameters) p.name};
      if (fn.body != null) {
        _collectAssignedLocals(fn.body!, paramAndLocal);
        _collectExternalRefs(
            fn.body!, paramAndLocal, topLevelVars, _sharedGlobals);
      }
      if (fn.expressionBody != null) {
        _collectExprExternalRefs(
          fn.expressionBody!,
          paramAndLocal,
          topLevelVars,
          _sharedGlobals,
        );
      }
    }

    for (final fn in fnList) {
      _fnParamKinds[fn.name] = [
        for (final p in fn.parameters) _kindFromTypeName(p.type),
      ];
      _fnReturnKinds[fn.name] =
          (fn.returnType != null && fn.returnType!.isNotEmpty)
              ? _kindFromTypeName(fn.returnType)
              : _RegKind.unknown;
    }

    for (var pass = 0; pass < 4; pass++) {
      for (final fn in fnList) {
        if (fn.returnType != null && fn.returnType!.isNotEmpty) continue;
        final inferred = _inferFunctionReturnKind(fn);
        if (inferred != null && inferred != _RegKind.unknown) {
          _fnReturnKinds[fn.name] = inferred;
        }
      }
    }

    for (final fn in fnList) {
      final k = _fnReturnKinds[fn.name];
      if (k == null || k == _RegKind.unknown || k == _RegKind.emptyList) {
        _fnReturnKinds[fn.name] = _RegKind.objT;
      }
    }

    final compiledFns = <QudsBytecodeFunction>[];
    for (var i = 0; i < fnList.length; i++) {
      final fn = fnList[i];
      final fb = _RegFnCompiler(this, fn.name, isMain: false, selfFnIdx: i);
      compiledFns.add(fb.compileFunction(fn));
    }

    final mainIndex = compiledFns.length;
    final mainBuilder =
        _RegFnCompiler(this, '<main>', isMain: true, selfFnIdx: mainIndex);
    compiledFns.add(mainBuilder.compileMain(topStmts));

    return QudsBytecodeProgram(
      functions: compiledFns,
      mainIndex: mainIndex,
      globalNames: List.unmodifiable(_globalNames),
      file: _file,
      globalMutable: Map.unmodifiable(globalMutable),
      functionDecls: List.unmodifiable(fnList),
    );
  }

  static _RegKind _kindFromTypeName(String? typeName) {
    if (typeName == null || typeName.isEmpty || typeName.endsWith('?')) {
      return _RegKind.objT;
    }
    return switch (typeName) {
      'int' => _RegKind.intT,
      'double' => _RegKind.doubleT,
      _ => _RegKind.objT,
    };
  }

  _RegKind? _inferFunctionReturnKind(FunctionDeclaration fn) {
    final env = <String, _RegKind>{};
    final pKinds = _fnParamKinds[fn.name]!;
    for (var i = 0; i < fn.parameters.length; i++) {
      env[fn.parameters[i].name] = pKinds[i];
    }
    if (fn.expressionBody != null) {
      return _inferExprKind(fn.expressionBody!, env);
    }
    if (fn.body == null) return null;
    _inferStmtsEnv(fn.body!, env, isMain: false);
    var retKind = _RegKind.unknown;
    var sawReturn = false;
    void visit(List<Statement> stmts) {
      for (final s in stmts) {
        if (s is ReturnStatement) {
          sawReturn = true;
          final k =
              s.value == null ? _RegKind.objT : _inferExprKind(s.value!, env);
          retKind = _mergeKinds(retKind, k);
        } else if (s is IfStatement) {
          visit(s.thenBody);
          visit(s.elseBody);
        } else if (s is WhileStatement) {
          visit(s.body);
        } else if (s is ForStatement) {
          visit(s.body);
        } else if (s is RepeatStatement) {
          visit(s.body);
        }
      }
    }

    visit(fn.body!);
    return sawReturn ? retKind : _RegKind.objT;
  }

  /// Monotonic fixed-point local variable & typed-list kind inference.
  void _inferStmtsEnv(
    List<Statement> stmts,
    Map<String, _RegKind> env, {
    required bool isMain,
    Set<String>? outEmptyListCandidates,
  }) {
    final emptyListCandidates = <String>{};
    void findEmptyLists(List<Statement> list) {
      for (final s in list) {
        if (s is Binding &&
            s.operator == '=' &&
            s.value is ListExpression &&
            (s.value as ListExpression).elements.isEmpty) {
          if (!(isMain && _sharedGlobals.contains(s.name))) {
            emptyListCandidates.add(s.name);
          }
        } else if (s is IfStatement) {
          findEmptyLists(s.thenBody);
          findEmptyLists(s.elseBody);
        } else if (s is WhileStatement) {
          findEmptyLists(s.body);
        } else if (s is ForStatement) {
          findEmptyLists(s.body);
        } else if (s is RepeatStatement) {
          findEmptyLists(s.body);
        }
      }
    }

    findEmptyLists(stmts);
    if (outEmptyListCandidates != null) {
      outEmptyListCandidates.addAll(emptyListCandidates);
    }

    final listElemVotes = <String, _RegKind>{};
    final listInvalid = <String>{};

    void voteListElem(String vname, _RegKind elemK) {
      if (!emptyListCandidates.contains(vname) || listInvalid.contains(vname)) {
        return;
      }
      if (elemK == _RegKind.unknown) return;
      if (elemK != _RegKind.intT && elemK != _RegKind.doubleT) {
        listInvalid.add(vname);
        return;
      }
      final prev = listElemVotes[vname];
      if (prev == null) {
        listElemVotes[vname] = elemK;
      } else if (prev != elemK) {
        listInvalid.add(vname);
      }
    }

    for (var round = 0; round < 4; round++) {
      void walk(List<Statement> list) {
        for (final s in list) {
          if (s is Binding) {
            if (isMain && _sharedGlobals.contains(s.name)) continue;
            if (emptyListCandidates.contains(s.name) &&
                s.operator == '=' &&
                s.value is ListExpression &&
                (s.value as ListExpression).elements.isEmpty) {
              if (listInvalid.contains(s.name)) {
                env[s.name] = _RegKind.objT;
              } else {
                final v = listElemVotes[s.name];
                if (v == _RegKind.intT) {
                  env[s.name] = _RegKind.listIntT;
                } else if (v == _RegKind.doubleT) {
                  env[s.name] = _RegKind.listDoubleT;
                } else {
                  env.putIfAbsent(s.name, () => _RegKind.emptyList);
                }
              }
              continue;
            }
            if (emptyListCandidates.contains(s.name) && s.operator == '=') {
              // Variable reassigned to a non-empty-list expression; invalidate
              // unboxed empty-list candidate unless it matches.
              final rhsK = _inferExprKind(s.value, env);
              if (rhsK != _RegKind.unknown &&
                  rhsK != _RegKind.emptyList &&
                  rhsK != env[s.name]) {
                listInvalid.add(s.name);
              }
            }
            final k = s.operator == '/='
                ? _RegKind.doubleT
                : (s.type != null && s.type!.isNotEmpty
                    ? _kindFromTypeName(s.type)
                    : _inferExprKind(s.value, env));
            final prev = env[s.name] ?? _RegKind.unknown;
            env[s.name] = _mergeKinds(prev, k);
          } else if (s is IndexAssignment) {
            if (s.target.object is Identifier) {
              final lname = (s.target.object as Identifier).name;
              final valK = _inferExprKind(s.value, env);
              voteListElem(lname, valK);
            }
          } else if (s is ExpressionStatement) {
            final e = s.expression;
            if (e is CallExpression &&
                e.callee is MemberAccess &&
                (e.callee as MemberAccess).name == 'add' &&
                e.arguments.length == 1) {
              final target = (e.callee as MemberAccess).object;
              if (target is Identifier) {
                final valK = _inferExprKind(e.arguments.first.value, env);
                voteListElem(target.name, valK);
              }
            }
          } else if (s is ForStatement) {
            env[s.name] = _RegKind.intT;
            walk(s.body);
          } else if (s is IfStatement) {
            walk(s.thenBody);
            walk(s.elseBody);
          } else if (s is WhileStatement) {
            walk(s.body);
          } else if (s is RepeatStatement) {
            walk(s.body);
          }
        }
      }

      walk(stmts);
      for (final cand in emptyListCandidates) {
        if (listInvalid.contains(cand)) {
          env[cand] = _RegKind.objT;
        } else if (listElemVotes[cand] == _RegKind.intT) {
          env[cand] = _RegKind.listIntT;
        } else if (listElemVotes[cand] == _RegKind.doubleT) {
          env[cand] = _RegKind.listDoubleT;
        }
      }
    }

    for (final key in env.keys.toList()) {
      final k = env[key];
      if (k == _RegKind.unknown || k == _RegKind.emptyList) {
        env[key] = _RegKind.objT;
      }
    }
  }

  static _RegKind _mergeKinds(_RegKind a, _RegKind b) {
    if (a == b) return a;
    if (a == _RegKind.unknown) return b;
    if (b == _RegKind.unknown) return a;
    if (a == _RegKind.emptyList &&
        (b == _RegKind.listIntT || b == _RegKind.listDoubleT)) {
      return b;
    }
    if (b == _RegKind.emptyList &&
        (a == _RegKind.listIntT || a == _RegKind.listDoubleT)) {
      return a;
    }
    if ((a == _RegKind.intT && b == _RegKind.doubleT) ||
        (a == _RegKind.doubleT && b == _RegKind.intT)) {
      return _RegKind.doubleT;
    }
    return _RegKind.objT;
  }

  _RegKind _inferExprKind(Expression expr, Map<String, _RegKind> env) {
    if (expr is Literal) {
      if (expr.value is int) return _RegKind.intT;
      if (expr.value is double) return _RegKind.doubleT;
      return _RegKind.objT;
    }
    if (expr is Identifier) {
      if (_sharedGlobals.contains(expr.name)) return _RegKind.objT;
      final local = env[expr.name];
      if (local != null) return local;
      if (_globalSlots.containsKey(expr.name)) return _RegKind.objT;
      if (expr.name == 'pi' || expr.name == 'e') return _RegKind.doubleT;
      return _RegKind.unknown;
    }
    if (expr is UnaryExpression) {
      if (expr.operator == '-' || expr.operator == '+') {
        final k = _inferExprKind(expr.operand, env);
        return _isNumKind(k) ? k : _RegKind.objT;
      }
      return _RegKind.objT;
    }
    if (expr is BinaryExpression) {
      if (expr.operator == '/') {
        final l = _inferExprKind(expr.left, env);
        final r = _inferExprKind(expr.right, env);
        if (l == _RegKind.unknown || r == _RegKind.unknown) {
          return _RegKind.unknown;
        }
        if (_isNumKind(l) && _isNumKind(r)) return _RegKind.doubleT;
        return _RegKind.objT;
      }
      if (expr.operator == '~/') return _RegKind.intT;
      if (const {'+', '-', '*', '%'}.contains(expr.operator)) {
        final l = _inferExprKind(expr.left, env);
        final r = _inferExprKind(expr.right, env);
        if (l == _RegKind.objT ||
            r == _RegKind.objT ||
            l == _RegKind.listIntT ||
            l == _RegKind.listDoubleT ||
            l == _RegKind.emptyList ||
            r == _RegKind.listIntT ||
            r == _RegKind.listDoubleT ||
            r == _RegKind.emptyList) {
          return _RegKind.objT;
        }
        if (l == _RegKind.unknown || r == _RegKind.unknown) {
          return _RegKind.unknown;
        }
        if (l == _RegKind.intT && r == _RegKind.intT) return _RegKind.intT;
        if (_isNumKind(l) && _isNumKind(r)) return _RegKind.doubleT;
        return _RegKind.objT;
      }
      return _RegKind.objT;
    }
    if (expr is MemberAccess) {
      if (expr.object is Identifier &&
          _mathPrefixes.contains((expr.object as Identifier).name)) {
        if (const {'pi', 'e', 'ln2', 'ln10', 'sqrt2'}.contains(expr.name)) {
          return _RegKind.doubleT;
        }
      }
      if (expr.name == 'length') return _RegKind.intT;
      return _RegKind.objT;
    }
    if (expr is IndexExpression) {
      final tk = _inferExprKind(expr.object, env);
      if (tk == _RegKind.unknown || tk == _RegKind.emptyList) {
        return _RegKind.unknown;
      }
      if (tk == _RegKind.listIntT) return _RegKind.intT;
      if (tk == _RegKind.listDoubleT) return _RegKind.doubleT;
      return _RegKind.objT;
    }
    if (expr is CallExpression) {
      if (expr.callee is Identifier) {
        final name = (expr.callee as Identifier).name;
        if (_fnReturnKinds.containsKey(name)) return _fnReturnKinds[name]!;
        if (const {
          'sin',
          'cos',
          'tan',
          'sqrt',
          'abs',
          'exp',
          'log',
          'pow',
          'min',
          'max',
          'double',
          'toDouble',
        }.contains(name)) {
          return _RegKind.doubleT;
        }
        if (name == 'int' || name == 'toInt') return _RegKind.intT;
      }
      if (expr.callee is MemberAccess) {
        final mem = expr.callee as MemberAccess;
        if (mem.object is Identifier &&
            _mathPrefixes.contains((mem.object as Identifier).name)) {
          if (const {
            'sin',
            'cos',
            'tan',
            'sqrt',
            'abs',
            'exp',
            'log',
            'pow',
            'min',
            'max',
          }.contains(mem.name)) {
            return _RegKind.doubleT;
          }
        }
        if (mem.object is Identifier &&
            (mem.object as Identifier).name == 'List' &&
            mem.name == 'filled' &&
            expr.arguments.length == 2 &&
            expr.arguments.every((a) => a.name == null)) {
          final valKind = _inferExprKind(expr.arguments[1].value, env);
          if (valKind == _RegKind.intT) return _RegKind.listIntT;
          if (valKind == _RegKind.doubleT) return _RegKind.listDoubleT;
        }
      }
      return _RegKind.objT;
    }
    if (expr is ListExpression) {
      if (expr.elements.isEmpty) return _RegKind.emptyList;
      var k = _inferExprKind(expr.elements.first, env);
      for (var i = 1; i < expr.elements.length; i++) {
        k = _mergeKinds(k, _inferExprKind(expr.elements[i], env));
      }
      if (k == _RegKind.unknown) return _RegKind.emptyList;
      if (k == _RegKind.intT) return _RegKind.listIntT;
      if (k == _RegKind.doubleT) return _RegKind.listDoubleT;
      return _RegKind.objT;
    }
    return _RegKind.objT;
  }

  static bool _isNumKind(_RegKind k) =>
      k == _RegKind.intT || k == _RegKind.doubleT;

  void _collectAssignedLocals(List<Statement> stmts, Set<String> locals) {
    for (final s in stmts) {
      if (s is Binding) {
        locals.add(s.name);
      } else if (s is ForStatement) {
        locals.add(s.name);
        _collectAssignedLocals(s.body, locals);
      } else if (s is IfStatement) {
        _collectAssignedLocals(s.thenBody, locals);
        _collectAssignedLocals(s.elseBody, locals);
      } else if (s is WhileStatement) {
        _collectAssignedLocals(s.body, locals);
      } else if (s is RepeatStatement) {
        _collectAssignedLocals(s.body, locals);
      }
    }
  }

  void _collectExternalRefs(
    List<Statement> stmts,
    Set<String> locals,
    Set<String> globals,
    Set<String> out,
  ) {
    for (final s in stmts) {
      if (s is Binding) {
        _collectExprExternalRefs(s.value, locals, globals, out);
      } else if (s is IndexAssignment) {
        _collectExprExternalRefs(s.target.object, locals, globals, out);
        _collectExprExternalRefs(s.target.index, locals, globals, out);
        _collectExprExternalRefs(s.value, locals, globals, out);
      } else if (s is ReturnStatement && s.value != null) {
        _collectExprExternalRefs(s.value!, locals, globals, out);
      } else if (s is ExpressionStatement) {
        _collectExprExternalRefs(s.expression, locals, globals, out);
      } else if (s is IfStatement) {
        _collectExprExternalRefs(s.condition, locals, globals, out);
        _collectExternalRefs(s.thenBody, locals, globals, out);
        _collectExternalRefs(s.elseBody, locals, globals, out);
      } else if (s is WhileStatement) {
        _collectExprExternalRefs(s.condition, locals, globals, out);
        _collectExternalRefs(s.body, locals, globals, out);
      } else if (s is ForStatement) {
        _collectExprExternalRefs(s.iterable, locals, globals, out);
        if (s.step != null) {
          _collectExprExternalRefs(s.step!, locals, globals, out);
        }
        _collectExternalRefs(s.body, locals, globals, out);
      } else if (s is RepeatStatement) {
        if (s.count != null) {
          _collectExprExternalRefs(s.count!, locals, globals, out);
        }
        _collectExternalRefs(s.body, locals, globals, out);
      }
    }
  }

  void _collectExprExternalRefs(
    Expression expr,
    Set<String> locals,
    Set<String> globals,
    Set<String> out,
  ) {
    if (expr is Identifier) {
      if (!locals.contains(expr.name) && globals.contains(expr.name)) {
        out.add(expr.name);
      }
    } else if (expr is UnaryExpression) {
      _collectExprExternalRefs(expr.operand, locals, globals, out);
    } else if (expr is BinaryExpression) {
      _collectExprExternalRefs(expr.left, locals, globals, out);
      _collectExprExternalRefs(expr.right, locals, globals, out);
    } else if (expr is CallExpression) {
      _collectExprExternalRefs(expr.callee, locals, globals, out);
      for (final a in expr.arguments) {
        _collectExprExternalRefs(a.value, locals, globals, out);
      }
    } else if (expr is MemberAccess) {
      _collectExprExternalRefs(expr.object, locals, globals, out);
    } else if (expr is IndexExpression) {
      _collectExprExternalRefs(expr.object, locals, globals, out);
      _collectExprExternalRefs(expr.index, locals, globals, out);
    } else if (expr is ListExpression) {
      for (final e in expr.elements) {
        _collectExprExternalRefs(e, locals, globals, out);
      }
    } else if (expr is InterpolatedString) {
      for (final p in expr.parts) {
        _collectExprExternalRefs(p, locals, globals, out);
      }
    } else if (expr is RangeExpression) {
      _collectExprExternalRefs(expr.start, locals, globals, out);
      _collectExprExternalRefs(expr.end, locals, globals, out);
    }
  }
}
