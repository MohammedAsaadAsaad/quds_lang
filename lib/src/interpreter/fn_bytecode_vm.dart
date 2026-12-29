/// General-Purpose Indexed-Local Register Bytecode Compiler & Synchronous VM
/// (`QudsFnBytecodeVm`) for accelerating arbitrary [QudsUserFunction] bodies.
///
/// Pure Dart (zero `dart:io` or FFI). Compiles eligible Quds function bodies
/// lazily on first call into flat 4-word `Int32List` register bytecode where:
/// - All parameters and local variables live in fixed integer register slots
///   (`regs[0..numLocals-1]`) — **zero `QudsEnvironment` / `HashMap` lookups**.
/// - All free outer variables (e.g. imported SDK functions like `encodeJson`,
///   `parseJson`, `web.*`, or outer module globals) are resolved **once** per
///   invocation into a flat `List<QudsSlot>` array (`outerSlots[idx].value`).
/// - Map literals with constant keys use a single `makeMapConstKeys` opcode
///   without re-evaluating keys on every iteration.
/// - 2-part and 3-part interpolated strings concatenate directly without
///   allocating a `StringBuffer`.
/// - Execution runs in a **pure synchronous `FutureOr<Object?>` dispatch loop**
///   with step/timeout checks on loop back-edges and calls, seamlessly yielding
///   or transitioning to async only when a cooperative yield or real `Future`
///   occurs.
/// - Any unsupported construct (closures, local functions, `defer`, `try`,
///   `shadow`, `late`, reactive writes, debugger/profiler hooks) causes the
///   compiler to return `null` so [QudsEvaluator] executes with 100% identical
///   semantics.
library;

import 'dart:async';
import 'dart:typed_data';

import '../ast.dart';
import '../lexer.dart';
import '../parser.dart';
import 'bytecode_optimizer.dart';
import 'environment.dart';
import 'evaluator.dart';
import 'exceptions.dart';
import 'typed_buffers.dart';
import 'values.dart';

/// Flat 4-word opcodes (`op`, `dst`, `a`, `b`) for [QudsFnBytecodeVm].
abstract final class QudsFnOp {
  static const int retNull = 0;
  static const int ret = 1;
  static const int loadConst = 2;
  static const int move = 3;
  static const int loadOuter = 4;
  static const int storeOuter = 5;
  static const int add = 6;
  static const int sub = 7;
  static const int mul = 8;
  static const int div = 9;
  static const int intDiv = 10;
  static const int mod = 11;
  static const int lt = 12;
  static const int le = 13;
  static const int gt = 14;
  static const int ge = 15;
  static const int eq = 16;
  static const int ne = 17;
  static const int neg = 18;
  static const int not = 19;
  static const int bitNot = 20;
  static const int binaryFallback = 21;
  static const int jump = 22;
  static const int jumpBack = 23;
  static const int jumpIfFalse = 24;
  static const int jumpIfTrue = 25;
  static const int jumpIfPresent = 26;
  static const int expectBool = 27;
  static const int makeList = 28;
  static const int makeSet = 29;
  static const int makeMap = 30;
  static const int makeMapConstKeys = 31;
  static const int makeString2 = 32;
  static const int makeString3 = 33;
  static const int makeStringN = 34;
  static const int getIndex = 35;
  static const int setIndex = 36;
  static const int getMember = 37;
  static const int getLength = 38;
  static const int setMember = 39;
  static const int call0 = 40;
  static const int call1 = 41;
  static const int call2 = 42;
  static const int callN = 43;
  static const int callMember0 = 44;
  static const int callMember1 = 45;
  static const int callMemberN = 46;
  static const int resultUnwrap = 47;
  static const int listAdd = 48;
  static const int typeTest = 49;
  static const int convert = 50;
  static const int throwErr = 51;
  static const int rethrowErr = 52;
  static const int boxLocal = 53;
  static const int loadBoxed = 54;
  static const int storeBoxed = 55;
  static const int makeClosure = 56;
  static const int getThisField = 57;
  static const int setThisField = 58;
  static const int loadThis = 59;
  static const int matchTable = 60;
  static const int callNamed = 61;
  static const int toList = 62;
}

class QudsFnMatchTableSpec {
  QudsFnMatchTableSpec(this.targets, this.defaultPc);
  final Map<Object?, int> targets;
  int defaultPc;
}

/// Exception handler entry in a [QudsCompiledUserFn]'s exception table.
///
/// Handlers are checked innermost-first when a runtime error or `throw` occurs
/// at instruction PC `startPc <= faultPc < endPc`.
class QudsFnExceptionHandler {
  const QudsFnExceptionHandler({
    required this.startPc,
    required this.endPc,
    required this.handlerPc,
    required this.errReg,
    this.traceReg = -1,
    this.typeName,
    this.isFinally = false,
  });

  final int startPc;
  final int endPc;
  final int handlerPc;
  final int errReg;
  final int traceReg;
  final String? typeName;
  final bool isFinally;
}

class _FnPendingThrow {
  const _FnPendingThrow(this.error);
  final Object error;
}

class _FnClosureSpec {
  const _FnClosureSpec({
    required this.name,
    required this.parameters,
    required this.body,
    required this.expressionBody,
    required this.span,
    required this.captureNames,
    required this.captureIsLocal,
    required this.captureIndices,
    required this.captureMutable,
  });

  final String name;
  final List<Parameter> parameters;
  final List<Statement>? body;
  final Expression? expressionBody;
  final SourceSpan span;
  final List<String> captureNames;
  final List<bool> captureIsLocal;
  final List<int> captureIndices;
  final List<bool> captureMutable;
}

/// Member access specification with a per-site monomorphic inline cache (IC).
///
/// Each `getMember` / `setMember` instruction owns its own `_FnMemberSpec`
/// instance so repeated field reads/writes on instances of the same [QudsClass]
/// bypass property/decorator/hook lookup in O(1) pointer identity time.
class _FnMemberSpec {
  _FnMemberSpec(this.name, this.nullAware);
  final String name;
  final bool nullAware;
  QudsClass? cachedClass;
  bool cachedPlainField = false;
  bool cachedMutableField = false;
}

class _FnCallNSpec {
  const _FnCallNSpec(this.startReg, this.argc);
  final int startReg;
  final int argc;
}

class _FnMemberCallSpec {
  const _FnMemberCallSpec(this.name, this.nullAware, this.startReg, this.argc);
  final String name;
  final bool nullAware;
  final int startReg;
  final int argc;
}

class _FnTypeTestSpec {
  const _FnTypeTestSpec(this.operator, this.type);
  final String operator;
  final String type;
}

class _FnConvertSpec {
  const _FnConvertSpec(this.type, this.safe);
  final String type;
  final bool safe;
}

class _FnMapConstKeysSpec {
  const _FnMapConstKeysSpec(this.keys, this.valStartReg);
  final List<Object?> keys;
  final int valStartReg;
}

class _FnNamedCallSpec {
  const _FnNamedCallSpec(
    this.memberName,
    this.nullAware,
    this.startReg,
    this.posCount,
    this.namedKeys,
  );
  final String? memberName;
  final bool nullAware;
  final int startReg;
  final int posCount;
  final List<String> namedKeys;
}

class _FnLoopPatch {
  _FnLoopPatch(this.continueTarget, {this.finallyDepth = 0});
  final int continueTarget;
  final int finallyDepth;
  final List<int> breakJumps = [];
}

/// Compiled indexed-register bytecode for a single [QudsUserFunction].
class QudsCompiledUserFn {
  const QudsCompiledUserFn({
    required this.name,
    required this.code,
    required this.constants,
    required this.spans,
    required this.numRegs,
    required this.arity,
    required this.outerNames,
    required this.mutatedOuters,
    this.exceptionHandlers = const [],
  });

  final String name;
  final Int32List code;
  final List<Object?> constants;
  final List<SourceSpan> spans;
  final int numRegs;
  final int arity;
  final List<String> outerNames;
  final List<bool> mutatedOuters;
  final List<QudsFnExceptionHandler> exceptionHandlers;

  /// Serializes this compiled function into a JSON-safe wire map for `.qbc`
  /// persistence, or returns `null` if it embeds non-serializable closure ASTs.
  Map<String, Object?>? tryToWireMap() {
    final encConsts = <Object?>[];
    for (final c in constants) {
      if (c == null || c is bool || c is num || c is String) {
        encConsts.add({'t': 'p', 'v': c});
      } else if (c is QudsMissing) {
        encConsts.add(const {'t': 'missing'});
      } else if (c is Duration) {
        encConsts.add({'t': 'dur', 'us': c.inMicroseconds});
      } else if (c is _FnMemberSpec) {
        encConsts.add({'t': 'mem', 'n': c.name, 'na': c.nullAware});
      } else if (c is _FnCallNSpec) {
        encConsts.add({'t': 'calln', 's': c.startReg, 'a': c.argc});
      } else if (c is _FnMemberCallSpec) {
        encConsts.add({
          't': 'mcall',
          'n': c.name,
          'na': c.nullAware,
          's': c.startReg,
          'a': c.argc,
        });
      } else if (c is _FnNamedCallSpec) {
        encConsts.add({
          't': 'ncall',
          'm': c.memberName,
          'na': c.nullAware,
          's': c.startReg,
          'p': c.posCount,
          'nk': c.namedKeys,
        });
      } else if (c is _FnTypeTestSpec) {
        encConsts.add({'t': 'is', 'op': c.operator, 'ty': c.type});
      } else if (c is _FnConvertSpec) {
        encConsts.add({'t': 'to', 'ty': c.type, 'sf': c.safe});
      } else if (c is _FnMapConstKeysSpec) {
        for (final k in c.keys) {
          if (k != null && k is! bool && k is! num && k is! String) return null;
        }
        encConsts.add({'t': 'mk', 'ks': c.keys, 's': c.valStartReg});
      } else if (c is (int, String)) {
        encConsts.add({'t': 'bf', 'r': c.$1, 'op': c.$2});
      } else {
        return null;
      }
    }
    return {
      'name': name,
      'code': code.toList(growable: false),
      'constants': encConsts,
      'spans': [
        for (final s in spans) [s.file, s.line, s.column],
      ],
      'numRegs': numRegs,
      'arity': arity,
      'outerNames': outerNames,
      'mutatedOuters': mutatedOuters,
      'exceptionHandlers': [
        for (final h in exceptionHandlers)
          {
            's': h.startPc,
            'e': h.endPc,
            'h': h.handlerPc,
            'er': h.errReg,
            'tr': h.traceReg,
            'ty': h.typeName,
            'f': h.isFinally,
          },
      ],
    };
  }

  /// Reconstructs a [QudsCompiledUserFn] from a wire map produced by [tryToWireMap].
  factory QudsCompiledUserFn.fromWireMap(Map<String, Object?> map) {
    final rawCode = (map['code'] as List).cast<num>();
    final code = Int32List(rawCode.length);
    for (var i = 0; i < rawCode.length; i++) {
      code[i] = rawCode[i].toInt();
    }
    final rawConsts = (map['constants'] as List).cast<Map>();
    final constants = <Object?>[];
    for (final m in rawConsts) {
      final tag = m['t'] as String;
      switch (tag) {
        case 'p':
          constants.add(m['v']);
        case 'missing':
          constants.add(QudsMissing.instance);
        case 'dur':
          constants.add(Duration(microseconds: (m['us'] as num).toInt()));
        case 'mem':
          constants.add(_FnMemberSpec(m['n'] as String, m['na'] as bool));
        case 'calln':
          constants.add(_FnCallNSpec(
            (m['s'] as num).toInt(),
            (m['a'] as num).toInt(),
          ));
        case 'mcall':
          constants.add(_FnMemberCallSpec(
            m['n'] as String,
            m['na'] as bool,
            (m['s'] as num).toInt(),
            (m['a'] as num).toInt(),
          ));
        case 'ncall':
          constants.add(_FnNamedCallSpec(
            m['m'] as String?,
            m['na'] as bool,
            (m['s'] as num).toInt(),
            (m['p'] as num).toInt(),
            List<String>.unmodifiable((m['nk'] as List).cast<String>()),
          ));
        case 'is':
          constants.add(_FnTypeTestSpec(m['op'] as String, m['ty'] as String));
        case 'to':
          constants.add(_FnConvertSpec(m['ty'] as String, m['sf'] as bool));
        case 'mk':
          constants.add(_FnMapConstKeysSpec(
            List<Object?>.unmodifiable(m['ks'] as List),
            (m['s'] as num).toInt(),
          ));
        case 'bf':
          constants.add(((m['r'] as num).toInt(), m['op'] as String));
        default:
          throw FormatException('Unknown compiled function constant tag: $tag');
      }
    }
    final rawSpans = (map['spans'] as List).cast<List>();
    final spans = [
      for (final s in rawSpans)
        SourceSpan(
          (s[1] as num).toInt(),
          (s[2] as num).toInt(),
          1,
          file: s[0] as String,
        ),
    ];
    final rawHandlers =
        (map['exceptionHandlers'] as List? ?? const []).cast<Map>();
    final handlers = [
      for (final h in rawHandlers)
        QudsFnExceptionHandler(
          startPc: (h['s'] as num).toInt(),
          endPc: (h['e'] as num).toInt(),
          handlerPc: (h['h'] as num).toInt(),
          errReg: (h['er'] as num).toInt(),
          traceReg: (h['tr'] as num?)?.toInt() ?? -1,
          typeName: h['ty'] as String?,
          isFinally: (h['f'] as bool?) ?? false,
        ),
    ];
    return QudsCompiledUserFn(
      name: map['name'] as String,
      code: code,
      constants: List.unmodifiable(constants),
      spans: List.unmodifiable(spans),
      numRegs: (map['numRegs'] as num).toInt(),
      arity: (map['arity'] as num).toInt(),
      outerNames:
          List<String>.unmodifiable((map['outerNames'] as List).cast<String>()),
      mutatedOuters:
          List<bool>.unmodifiable((map['mutatedOuters'] as List).cast<bool>()),
      exceptionHandlers: List.unmodifiable(handlers),
    );
  }
}

/// Precompiles all eligible top-level functions in [source] into serializable
/// [QudsCompiledUserFn] chunks keyed by function name (for `.qbc` bundles).
Map<String, QudsCompiledUserFn> precompileQudsSourceFunctions(
  String source, {
  String file = '<qbc>',
}) {
  final out = <String, QudsCompiledUserFn>{};
  try {
    final tokens = Lexer().tokenize(source, file: file);
    final program = Parser(tokens).parse();

    // Build a synthetic top-level symbol table so outer references resolve.
    final env = QudsEnvironment(isGlobal: true);
    for (final s in program.statements) {
      if (s is FunctionDeclaration) {
        env.define(s.name, null, mutable: false);
      } else if (s is Binding) {
        env.define(s.name, null, mutable: s.mode == BindingMode.mutable);
      } else if (s is ImportDeclaration && s.prefix != null) {
        env.define(s.prefix!, null, mutable: false);
      }
    }
    for (final s in program.statements) {
      if (s is! FunctionDeclaration) continue;
      final userFn = QudsUserFunction(
        name: s.name,
        parameters: s.parameters,
        body: s.body,
        expressionBody: s.expressionBody,
        isAsync: s.isAsync,
        generator: s.generator,
        closure: env,
        span: s.span,
      );
      final compiled = QudsFnBytecodeCompiler.tryCompile(userFn);
      if (compiled != null && compiled.tryToWireMap() != null) {
        out[s.name] = compiled;
      }
    }
  } catch (_) {
    // Non-compilable files degrade gracefully to runtime AST compilation.
  }
  return out;
}

class _UnsupportedFnBytecode implements Exception {
  const _UnsupportedFnBytecode();
}

/// Lazily compiles a [QudsUserFunction] into [QudsCompiledUserFn].
class QudsFnBytecodeCompiler {
  QudsFnBytecodeCompiler._(
    this._closure, {
    bool isMethod = false,
    Map<String, bool> instanceFields = const {},
    Set<String> instanceMethods = const {},
  })  : _isMethod = isMethod,
        _instanceFields = instanceFields,
        _instanceMethods = instanceMethods;

  final QudsEnvironment _closure;
  final bool _isMethod;
  final Map<String, bool> _instanceFields;
  final Set<String> _instanceMethods;
  final List<int> _code = [];
  final List<Object?> _constants = [];
  final List<SourceSpan> _spans = [];
  final List<QudsFnExceptionHandler> _exceptionHandlers = [];

  /// Stack of lexical scopes mapping local name -> (regIndex, isMutable, isBoxed).
  final List<Map<String, (int, bool, bool)>> _scopes = [];
  final Map<String, int> _outerIndex = {};
  final List<String> _outerNames = [];
  final List<bool> _mutatedOuters = [];
  final List<_FnLoopPatch> _loops = [];
  final List<List<Statement>> _activeFinallies = [];
  final List<int> _activeCatchErrRegs = [];
  Set<String> _capturedNames = const {};

  int _nextReg = 0;
  int _maxReg = 1;

  static final Expando<_FnCacheBox> _cache =
      Expando<_FnCacheBox>('quds_fn_bytecode_cache');

  /// Primes the bytecode cache for [fn] (e.g. from a precompiled `.qbc` bundle).
  static void primeCache(QudsUserFunction fn, QudsCompiledUserFn compiled) {
    _cache[fn] = _FnCacheBox(compiled);
  }

  /// Returns a cached [QudsCompiledUserFn] for [fn], or `null` if [fn] uses
  /// features that require [QudsEvaluator].
  static QudsCompiledUserFn? getOrCompile(
    QudsUserFunction fn, {
    QudsClass? receiverClass,
  }) {
    final existing = _cache[fn];
    if (existing != null && existing.receiverClass == receiverClass) {
      return existing.compiled;
    }
    final compiled = tryCompile(fn, receiverClass: receiverClass);
    _cache[fn] = _FnCacheBox(compiled, receiverClass: receiverClass);
    return compiled;
  }

  static QudsCompiledUserFn? tryCompile(
    QudsUserFunction fn, {
    bool optimize = true,
    QudsClass? receiverClass,
  }) {
    if (fn.isAsync ||
        fn.generator.isNotEmpty ||
        (fn.receiver != null && receiverClass == null) ||
        (fn.body == null && fn.expressionBody == null)) {
      return null;
    }
    for (final p in fn.parameters) {
      if (p.variadic || p.type.startsWith('Optional')) {
        return null;
      }
    }
    var instanceFields = const <String, bool>{};
    var instanceMethods = const <String>{};
    if (receiverClass != null) {
      if (receiverClass.hasAnyFieldHooks ||
          receiverClass.hasAnyMethodDecorators ||
          receiverClass.superclass != null ||
          receiverClass.mixins.isNotEmpty ||
          receiverClass.properties.isNotEmpty) {
        return null;
      }
      final fields = <String, bool>{};
      for (final f in receiverClass.declaration.fields) {
        if (f.isStatic) continue;
        if (f.lazyBody != null || f.isEvent) return null;
        fields[f.name] = f.mutable;
      }
      instanceFields = fields;
      instanceMethods = receiverClass.methods.keys.toSet();
    }
    final c = QudsFnBytecodeCompiler._(
      fn.closure,
      isMethod: receiverClass != null,
      instanceFields: instanceFields,
      instanceMethods: instanceMethods,
    );
    try {
      c._compileFunction(fn);
      final raw = QudsCompiledUserFn(
        name: fn.name,
        code: Int32List.fromList(c._code),
        constants: List.unmodifiable(c._constants),
        spans: List.unmodifiable(c._spans),
        numRegs: c._maxReg,
        arity: fn.parameters.length,
        outerNames: List.unmodifiable(c._outerNames),
        mutatedOuters: List.unmodifiable(c._mutatedOuters),
        exceptionHandlers: List.unmodifiable(c._exceptionHandlers),
      );
      return optimize ? QudsFnBytecodeOptimizer.optimize(raw) : raw;
    } on _UnsupportedFnBytecode {
      return null;
    }
  }

  int _allocReg() {
    final r = _nextReg++;
    if (_nextReg > _maxReg) _maxReg = _nextReg;
    return r;
  }

  int _allocContiguous(int count) {
    final start = _nextReg;
    _nextReg += count;
    if (_nextReg > _maxReg) _maxReg = _nextReg;
    return start;
  }

  int _addConst(Object? val) {
    _constants.add(val);
    return _constants.length - 1;
  }

  int _emit(int op, int dst, int a, int b, SourceSpan span) {
    final pc = _code.length;
    _code.add(op);
    _code.add(dst);
    _code.add(a);
    _code.add(b);
    _spans.add(span);
    return pc;
  }

  void _patchJump(int pc, int targetPc) {
    _code[pc + 2] = targetPc;
  }

  (int, bool, bool)? _lookupLocal(String name) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final hit = _scopes[i][name];
      if (hit != null) return hit;
    }
    return null;
  }

  /// Collects all identifier/binding names referenced inside nested closures
  /// (`Lambda` or nested `FunctionDeclaration`) so enclosing locals are boxed
  /// into live shared [QudsSlot] upvalue cells while non-captured locals stay
  /// in raw unboxed registers.
  static Set<String> _analyzeCapturedNames(
    List<Statement>? body,
    Expression? expressionBody,
  ) {
    final captured = <String>{};

    late void Function(Statement, Set<String>) collectNamesInStmt;
    void collectNamesInExpr(Expression? e, Set<String> out) {
      if (e == null) return;
      switch (e) {
        case Identifier(:final name):
          out.add(name);
        case UnaryExpression(:final operand):
          collectNamesInExpr(operand, out);
        case BinaryExpression(:final left, :final right):
          collectNamesInExpr(left, out);
          collectNamesInExpr(right, out);
        case IfExpression(:final condition, :final thenValue, :final elseValue):
          collectNamesInExpr(condition, out);
          collectNamesInExpr(thenValue, out);
          collectNamesInExpr(elseValue, out);
        case CallExpression(:final callee, :final arguments):
          collectNamesInExpr(callee, out);
          for (final a in arguments) {
            collectNamesInExpr(a.value, out);
          }
        case MemberAccess(:final object):
          collectNamesInExpr(object, out);
        case IndexExpression(:final object, :final index):
          collectNamesInExpr(object, out);
          collectNamesInExpr(index, out);
        case ListExpression(:final elements):
          for (final i in elements) {
            collectNamesInExpr(i, out);
          }
        case SetExpression(:final elements):
          for (final i in elements) {
            collectNamesInExpr(i, out);
          }
        case MapExpression(:final keys, :final values):
          for (final k in keys) {
            collectNamesInExpr(k, out);
          }
          for (final v in values) {
            collectNamesInExpr(v, out);
          }
        case InterpolatedString(:final parts):
          for (final p in parts) {
            collectNamesInExpr(p, out);
          }
        case TypeTestExpression(:final operand):
          collectNamesInExpr(operand, out);
        case ConversionExpression(:final operand):
          collectNamesInExpr(operand, out);
        case Lambda(:final expressionBody, :final body):
          collectNamesInExpr(expressionBody, out);
          if (body != null) {
            for (final s in body) {
              collectNamesInStmt(s, out);
            }
          }
        default:
          break;
      }
    }

    collectNamesInStmt = (Statement s, Set<String> out) {
      switch (s) {
        case Binding(:final name, :final value):
          out.add(name);
          collectNamesInExpr(value, out);
        case ExpressionStatement(:final expression):
          collectNamesInExpr(expression, out);
        case ReturnStatement(:final value):
          collectNamesInExpr(value, out);
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          collectNamesInExpr(condition, out);
          for (final st in thenBody) {
            collectNamesInStmt(st, out);
          }
          for (final st in elseBody) {
            collectNamesInStmt(st, out);
          }
        case IfCaseStatement(:final scrutinee, :final guard, :final body, :final elseBody):
          collectNamesInExpr(scrutinee, out);
          collectNamesInExpr(guard, out);
          for (final st in body) {
            collectNamesInStmt(st, out);
          }
          for (final st in elseBody) {
            collectNamesInStmt(st, out);
          }
        case ForStatement(:final iterable, :final step, :final body, :final elseBody):
          collectNamesInExpr(iterable, out);
          collectNamesInExpr(step, out);
          for (final st in body) {
            collectNamesInStmt(st, out);
          }
          for (final st in elseBody) {
            collectNamesInStmt(st, out);
          }
        case WhenStatement(:final condition, :final body):
          collectNamesInExpr(condition, out);
          for (final st in body) {
            collectNamesInStmt(st, out);
          }
        case GuardStatement(:final condition, :final elseBody):
          collectNamesInExpr(condition, out);
          for (final st in elseBody) {
            collectNamesInStmt(st, out);
          }
        case WhileStatement(:final condition, :final body, :final elseBody):
          collectNamesInExpr(condition, out);
          for (final st in body) {
            collectNamesInStmt(st, out);
          }
          for (final st in elseBody) {
            collectNamesInStmt(st, out);
          }
        case IndexAssignment(:final target, :final value):
          collectNamesInExpr(target.object, out);
          collectNamesInExpr(target.index, out);
          collectNamesInExpr(value, out);
        case MemberAssignment(:final object, :final value):
          collectNamesInExpr(object, out);
          collectNamesInExpr(value, out);
        case ThrowStatement(:final value):
          collectNamesInExpr(value, out);
        case TryStatement(
            :final body,
            :final catches,
            :final finallyBody,
            :final elseBody
          ):
          for (final st in body) {
            collectNamesInStmt(st, out);
          }
          for (final c in catches) {
            for (final st in c.body) {
              collectNamesInStmt(st, out);
            }
          }
          for (final st in finallyBody) {
            collectNamesInStmt(st, out);
          }
          for (final st in elseBody) {
            collectNamesInStmt(st, out);
          }
        case FunctionDeclaration(:final body, :final expressionBody):
          collectNamesInExpr(expressionBody, out);
          if (body != null) {
            for (final st in body) {
              collectNamesInStmt(st, out);
            }
          }
        default:
          break;
      }
    };

    void scanForClosuresExpr(Expression? e) {
      if (e == null) return;
      switch (e) {
        case Lambda(:final expressionBody, :final body):
          collectNamesInExpr(expressionBody, captured);
          if (body != null) {
            for (final s in body) {
              collectNamesInStmt(s, captured);
            }
          }
        case UnaryExpression(:final operand):
          scanForClosuresExpr(operand);
        case BinaryExpression(:final left, :final right):
          scanForClosuresExpr(left);
          scanForClosuresExpr(right);
        case IfExpression(:final condition, :final thenValue, :final elseValue):
          scanForClosuresExpr(condition);
          scanForClosuresExpr(thenValue);
          scanForClosuresExpr(elseValue);
        case CallExpression(:final callee, :final arguments):
          scanForClosuresExpr(callee);
          for (final a in arguments) {
            scanForClosuresExpr(a.value);
          }
        case MemberAccess(:final object):
          scanForClosuresExpr(object);
        case IndexExpression(:final object, :final index):
          scanForClosuresExpr(object);
          scanForClosuresExpr(index);
        case ListExpression(:final elements):
          for (final i in elements) {
            scanForClosuresExpr(i);
          }
        case SetExpression(:final elements):
          for (final i in elements) {
            scanForClosuresExpr(i);
          }
        case MapExpression(:final keys, :final values):
          for (final k in keys) {
            scanForClosuresExpr(k);
          }
          for (final v in values) {
            scanForClosuresExpr(v);
          }
        case InterpolatedString(:final parts):
          for (final p in parts) {
            scanForClosuresExpr(p);
          }
        case TypeTestExpression(:final operand):
          scanForClosuresExpr(operand);
        case ConversionExpression(:final operand):
          scanForClosuresExpr(operand);
        default:
          break;
      }
    }

    void scanForClosuresStmt(Statement s) {
      switch (s) {
        case FunctionDeclaration(:final body, :final expressionBody):
          collectNamesInExpr(expressionBody, captured);
          if (body != null) {
            for (final st in body) {
              collectNamesInStmt(st, captured);
            }
          }
        case Binding(:final value):
          scanForClosuresExpr(value);
        case ExpressionStatement(:final expression):
          scanForClosuresExpr(expression);
        case ReturnStatement(:final value):
          scanForClosuresExpr(value);
        case IfStatement(:final condition, :final thenBody, :final elseBody):
          scanForClosuresExpr(condition);
          for (final st in thenBody) {
            scanForClosuresStmt(st);
          }
          for (final st in elseBody) {
            scanForClosuresStmt(st);
          }
        case IfCaseStatement(:final scrutinee, :final guard, :final body, :final elseBody):
          scanForClosuresExpr(scrutinee);
          scanForClosuresExpr(guard);
          for (final st in body) {
            scanForClosuresStmt(st);
          }
          for (final st in elseBody) {
            scanForClosuresStmt(st);
          }
        case ForStatement(:final iterable, :final step, :final body, :final elseBody):
          scanForClosuresExpr(iterable);
          scanForClosuresExpr(step);
          for (final st in body) {
            scanForClosuresStmt(st);
          }
          for (final st in elseBody) {
            scanForClosuresStmt(st);
          }
        case WhenStatement(:final condition, :final body):
          scanForClosuresExpr(condition);
          for (final st in body) {
            scanForClosuresStmt(st);
          }
        case GuardStatement(:final condition, :final elseBody):
          scanForClosuresExpr(condition);
          for (final st in elseBody) {
            scanForClosuresStmt(st);
          }
        case WhileStatement(:final condition, :final body, :final elseBody):
          scanForClosuresExpr(condition);
          for (final st in body) {
            scanForClosuresStmt(st);
          }
          for (final st in elseBody) {
            scanForClosuresStmt(st);
          }
        case IndexAssignment(:final target, :final value):
          scanForClosuresExpr(target.object);
          scanForClosuresExpr(target.index);
          scanForClosuresExpr(value);
        case MemberAssignment(:final object, :final value):
          scanForClosuresExpr(object);
          scanForClosuresExpr(value);
        case ThrowStatement(:final value):
          scanForClosuresExpr(value);
        case TryStatement(
            :final body,
            :final catches,
            :final finallyBody,
            :final elseBody
          ):
          for (final st in body) {
            scanForClosuresStmt(st);
          }
          for (final c in catches) {
            for (final st in c.body) {
              scanForClosuresStmt(st);
            }
          }
          for (final st in finallyBody) {
            scanForClosuresStmt(st);
          }
          for (final st in elseBody) {
            scanForClosuresStmt(st);
          }
        default:
          break;
      }
    }

    scanForClosuresExpr(expressionBody);
    if (body != null) {
      for (final st in body) {
        scanForClosuresStmt(st);
      }
    }
    return captured;
  }

  int _ensureOuter(String name, {bool mutated = false}) {
    final existing = _outerIndex[name];
    if (existing != null) {
      if (mutated) _mutatedOuters[existing] = true;
      return existing;
    }
    // Verify the outer symbol exists in the lexical closure chain (else bail
    // so QudsEvaluator emits exact E200 error at runtime).
    if (_closure.resolveSlot(name) == null) {
      throw const _UnsupportedFnBytecode();
    }
    final idx = _outerNames.length;
    _outerNames.add(name);
    _mutatedOuters.add(mutated);
    _outerIndex[name] = idx;
    return idx;
  }

  void _compileFunction(QudsUserFunction fn) {
    _capturedNames = _analyzeCapturedNames(fn.body, fn.expressionBody);
    final rootScope = <String, (int, bool, bool)>{};
    _scopes.add(rootScope);
    for (final p in fn.parameters) {
      final r = _allocReg();
      final boxed = _capturedNames.contains(p.name);
      if (boxed) {
        final kName = _addConst(p.name);
        _emit(QudsFnOp.boxLocal, r, kName, p.mutable ? 1 : 0, fn.span);
      }
      rootScope[p.name] = (r, p.mutable, boxed);
    }
    if (fn.expressionBody != null) {
      final r = _compileExpr(fn.expressionBody!);
      _emit(QudsFnOp.ret, r, 0, 0, fn.span);
      return;
    }
    for (final stmt in fn.body!) {
      _compileStmt(stmt);
    }
    _emit(QudsFnOp.retNull, 0, 0, 0, fn.span);
  }

  void _compileBlock(List<Statement> stmts) {
    final savedReg = _nextReg;
    _scopes.add(<String, (int, bool, bool)>{});
    for (final stmt in stmts) {
      _compileStmt(stmt);
    }
    _scopes.removeLast();
    _nextReg = savedReg;
  }

  void _emitActiveFinallies({int fromDepth = 0}) {
    for (var i = _activeFinallies.length - 1; i >= fromDepth; i--) {
      final finBody = _activeFinallies[i];
      if (finBody.isNotEmpty) {
        _compileBlock(finBody);
      }
    }
  }

  /// Detects pure numeric list-fill loops (`while i < n: xs.add(numericExpr); i = i + 1`)
  /// which [QudsEvaluator._execWhileFast] promotes directly to Tier-1 unboxed
  /// `Int64List` / `Float64List` kernels — bail out of fn bytecode so Tier-1
  /// loop promotion wins on those functions!
  static bool _isTier1NumericListLoop(WhileStatement stmt) {
    var hasListAdd = false;
    var hasComplexCall = false;
    void scanExpr(Expression e) {
      switch (e) {
        case CallExpression(:final callee, :final arguments):
          if (callee is MemberAccess &&
              callee.name == 'add' &&
              callee.object is Identifier &&
              arguments.length == 1) {
            hasListAdd = true;
            scanExpr(arguments[0].value);
          } else {
            hasComplexCall = true;
          }
        case MapExpression():
        case SetExpression():
        case InterpolatedString():
          hasComplexCall = true;
        case BinaryExpression(:final left, :final right):
          scanExpr(left);
          scanExpr(right);
        case UnaryExpression(:final operand):
          scanExpr(operand);
        case IndexExpression(:final object, :final index):
          scanExpr(object);
          scanExpr(index);
        default:
          break;
      }
    }

    for (final s in stmt.body) {
      if (s is ExpressionStatement) {
        scanExpr(s.expression);
      } else if (s is Binding) {
        scanExpr(s.value);
      } else {
        hasComplexCall = true;
      }
    }
    return hasListAdd && !hasComplexCall;
  }

  void _compileBindNewLocal(
    String name,
    Expression value,
    bool isMutable,
    SourceSpan span,
  ) {
    final reg = _allocReg();
    final savedTmp = _nextReg;
    final valReg = _compileExpr(value);
    if (valReg != reg) {
      _emit(QudsFnOp.move, reg, valReg, 0, span);
    }
    final boxed = _capturedNames.contains(name);
    if (boxed) {
      final kName = _addConst(name);
      _emit(QudsFnOp.boxLocal, reg, kName, isMutable ? 1 : 0, span);
    }
    _nextReg = savedTmp;
    _scopes.last[name] = (reg, isMutable, boxed);
  }

  int _emitMakeClosure(
    String name,
    List<Parameter> parameters,
    List<Statement>? body,
    Expression? expressionBody,
    SourceSpan span,
  ) {
    if (_isMethod) throw const _UnsupportedFnBytecode();
    // Capture every currently-visible local variable (already boxed into live QudsSlot).
    final captureNames = <String>[];
    final captureIsLocal = <bool>[];
    final captureIndices = <int>[];
    final captureMutable = <bool>[];
    final seen = <String>{};
    for (var sIdx = _scopes.length - 1; sIdx >= 0; sIdx--) {
      for (final entry in _scopes[sIdx].entries) {
        if (!seen.add(entry.key)) continue;
        final (reg, mut, boxed) = entry.value;
        if (!boxed) continue;
        captureNames.add(entry.key);
        captureIsLocal.add(true);
        captureIndices.add(reg);
        captureMutable.add(mut);
      }
    }
    final spec = _addConst(_FnClosureSpec(
      name: name,
      parameters: parameters,
      body: body,
      expressionBody: expressionBody,
      span: span,
      captureNames: captureNames,
      captureIsLocal: captureIsLocal,
      captureIndices: captureIndices,
      captureMutable: captureMutable,
    ));
    final dst = _allocReg();
    _emit(QudsFnOp.makeClosure, dst, spec, 0, span);
    return dst;
  }

  void _compileTry(TryStatement stmt) {
    final hasFinally = stmt.finallyBody.isNotEmpty;
    if (hasFinally) {
      _activeFinallies.add(stmt.finallyBody);
    }

    final tryStart = _code.length;
    _compileBlock(stmt.body);
    final tryEnd = _code.length;

    // `else` runs only when `try` completed without throwing.
    if (stmt.elseBody.isNotEmpty) {
      _compileBlock(stmt.elseBody);
    }

    final exitJumps = <int>[];
    exitJumps.add(_emit(QudsFnOp.jump, 0, 0, 0, stmt.span));

    for (final clause in stmt.catches) {
      final handlerPc = _code.length;
      final savedReg = _nextReg;
      final errReg = _allocReg();
      final errBoxed = _capturedNames.contains(clause.name);
      var traceReg = -1;
      var traceBoxed = false;
      if (clause.trace != null) {
        traceReg = _allocReg();
        traceBoxed = _capturedNames.contains(clause.trace!);
      }

      _exceptionHandlers.add(QudsFnExceptionHandler(
        startPc: tryStart,
        endPc: tryEnd,
        handlerPc: handlerPc,
        errReg: errReg,
        traceReg: traceReg,
        typeName: clause.type,
      ));

      if (errBoxed) {
        final kName = _addConst(clause.name);
        _emit(QudsFnOp.boxLocal, errReg, kName, 0, clause.span);
      }
      if (traceReg != -1 && traceBoxed) {
        final kTrace = _addConst(clause.trace!);
        _emit(QudsFnOp.boxLocal, traceReg, kTrace, 0, clause.span);
      }

      final catchScope = <String, (int, bool, bool)>{
        clause.name: (errReg, false, errBoxed),
        if (clause.trace != null) clause.trace!: (traceReg, false, traceBoxed),
      };
      _scopes.add(catchScope);
      _activeCatchErrRegs.add(errReg);
      for (final s in clause.body) {
        _compileStmt(s);
      }
      _activeCatchErrRegs.removeLast();
      _scopes.removeLast();
      _nextReg = savedReg;
      exitJumps.add(_emit(QudsFnOp.jump, 0, 0, 0, clause.span));
    }

    final afterCatches = _code.length;
    for (final j in exitJumps) {
      _patchJump(j, afterCatches);
    }

    if (hasFinally) {
      _activeFinallies.removeLast();
      // Normal path: execute finally and jump past exceptional-finally handler.
      _compileBlock(stmt.finallyBody);
      final jAfterFinally = _emit(QudsFnOp.jump, 0, 0, 0, stmt.span);

      // Exceptional path: capture pending throw, execute finally, then rethrow.
      final finHandlerPc = _code.length;
      final savedFinReg = _nextReg;
      final pendingReg = _allocReg();
      _exceptionHandlers.add(QudsFnExceptionHandler(
        startPc: tryStart,
        endPc: afterCatches,
        handlerPc: finHandlerPc,
        errReg: pendingReg,
        isFinally: true,
      ));
      _compileBlock(stmt.finallyBody);
      _emit(QudsFnOp.rethrowErr, pendingReg, 0, 0, stmt.span);
      _nextReg = savedFinReg;
      _patchJump(jAfterFinally, _code.length);
    }
  }

  void _compileStmt(Statement stmt) {
    switch (stmt) {
      case Binding(
          :final name,
          :final mode,
          :final type,
          :final operator,
          :final value,
          :final open,
        ):
        if (open ||
            type != null && type.isNotEmpty ||
            value is DotShorthand ||
            operator == '??=') {
          throw const _UnsupportedFnBytecode();
        }
        if (mode == BindingMode.lateFinal ||
            mode == BindingMode.computed ||
            mode == BindingMode.shadow ||
            mode == BindingMode.shadowMutable) {
          throw const _UnsupportedFnBytecode();
        }

        if (operator != '=') {
          // Compound assignment (`+=`, `-=`, etc.) to existing mutable var or instance field.
          final baseOp = operator.substring(0, operator.length - 1);
          final local = _lookupLocal(name);
          final savedTmp = _nextReg;
          if (local != null) {
            if (!local.$2) throw const _UnsupportedFnBytecode(); // E202
            if (local.$3) {
              final curReg = _allocReg();
              _emit(QudsFnOp.loadBoxed, curReg, local.$1, 0, stmt.span);
              final rhs = _compileExpr(value);
              final resReg = _allocReg();
              _emitBinary(resReg, curReg, rhs, baseOp, stmt.span);
              _emit(QudsFnOp.storeBoxed, resReg, local.$1, 0, stmt.span);
            } else {
              final rhs = _compileExpr(value);
              _emitBinary(local.$1, local.$1, rhs, baseOp, stmt.span);
            }
            _nextReg = savedTmp;
            return;
          }
          if (_isMethod && _instanceFields.containsKey(name)) {
            if (_instanceFields[name] != true) {
              throw const _UnsupportedFnBytecode(); // E202 immutable field
            }
            final kName = _addConst(name);
            final curReg = _allocReg();
            _emit(QudsFnOp.getThisField, curReg, kName, 0, stmt.span);
            final rhs = _compileExpr(value);
            final resReg = _allocReg();
            _emitBinary(resReg, curReg, rhs, baseOp, stmt.span);
            _emit(QudsFnOp.setThisField, resReg, kName, 0, stmt.span);
            _nextReg = savedTmp;
            return;
          }
          final outerIdx = _ensureOuter(name, mutated: true);
          final curReg = _allocReg();
          _emit(QudsFnOp.loadOuter, curReg, outerIdx, 0, stmt.span);
          final rhs = _compileExpr(value);
          final resReg = _allocReg();
          _emitBinary(resReg, curReg, rhs, baseOp, stmt.span);
          _emit(QudsFnOp.storeOuter, resReg, outerIdx, 0, stmt.span);
          _nextReg = savedTmp;
          return;
        }

        if (mode == BindingMode.mutable || mode == BindingMode.constant) {
          // Explicit new local variable in current scope.
          if (_scopes.last.containsKey(name)) {
            throw const _UnsupportedFnBytecode(); // E201 duplicate
          }
          if (_lookupLocal(name) != null ||
              (_isMethod &&
                  (_instanceFields.containsKey(name) ||
                      _instanceMethods.contains(name))) ||
              _closure.resolveSlot(name) != null) {
            throw const _UnsupportedFnBytecode(); // E203 shadow check
          }
          _compileBindNewLocal(
              name, value, mode == BindingMode.mutable, stmt.span);
          return;
        }

        // BindingMode.inferred (`x = expr`):
        // Reassign if `x` is an existing mutable local/field/outer; otherwise bind new immutable local.
        final existingLocal = _lookupLocal(name);
        if (existingLocal != null) {
          if (!existingLocal.$2) {
            throw const _UnsupportedFnBytecode(); // E202 immutable reassign
          }
          final savedTmp = _nextReg;
          final valReg = _compileExpr(value);
          if (existingLocal.$3) {
            _emit(QudsFnOp.storeBoxed, valReg, existingLocal.$1, 0, stmt.span);
          } else if (valReg != existingLocal.$1) {
            _emit(QudsFnOp.move, existingLocal.$1, valReg, 0, stmt.span);
          }
          _nextReg = savedTmp;
          return;
        }
        if (_isMethod && _instanceFields.containsKey(name)) {
          if (_instanceFields[name] != true) {
            throw const _UnsupportedFnBytecode(); // E202 immutable field
          }
          final savedTmp = _nextReg;
          final valReg = _compileExpr(value);
          final kName = _addConst(name);
          _emit(QudsFnOp.setThisField, valReg, kName, 0, stmt.span);
          _nextReg = savedTmp;
          return;
        }
        if (_isMethod && _instanceMethods.contains(name)) {
          throw const _UnsupportedFnBytecode();
        }
        final outerSlot = _closure.resolveSlot(name);
        if (outerSlot != null) {
          if (!outerSlot.mutable) {
            throw const _UnsupportedFnBytecode(); // E202 or E203
          }
          final outerIdx = _ensureOuter(name, mutated: true);
          final savedTmp = _nextReg;
          final valReg = _compileExpr(value);
          _emit(QudsFnOp.storeOuter, valReg, outerIdx, 0, stmt.span);
          _nextReg = savedTmp;
          return;
        }
        // Fresh immutable local variable in current scope!
        _compileBindNewLocal(name, value, false, stmt.span);

      case FunctionDeclaration(
          :final name,
          :final parameters,
          :final body,
          :final expressionBody,
          :final isAsync,
          :final generator,
        ):
        if (isAsync || generator.isNotEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        if (_scopes.last.containsKey(name)) {
          throw const _UnsupportedFnBytecode();
        }
        final reg = _allocReg();
        final boxed = _capturedNames.contains(name);
        if (boxed) {
          final kName = _addConst(name);
          _emit(QudsFnOp.boxLocal, reg, kName, 0, stmt.span);
        }
        _scopes.last[name] = (reg, false, boxed);
        final savedTmp = _nextReg;
        final closureReg = _emitMakeClosure(
          name,
          parameters,
          body,
          expressionBody,
          stmt.span,
        );
        if (boxed) {
          _emit(QudsFnOp.storeBoxed, closureReg, reg, 0, stmt.span);
        } else if (closureReg != reg) {
          _emit(QudsFnOp.move, reg, closureReg, 0, stmt.span);
        }
        _nextReg = savedTmp;

      case TryStatement():
        _compileTry(stmt);

      case ThrowStatement(:final value):
        final savedTmp = _nextReg;
        final valReg = _compileExpr(value);
        _emit(QudsFnOp.throwErr, valReg, 0, 0, stmt.span);
        _nextReg = savedTmp;

      case RethrowStatement():
        if (_activeCatchErrRegs.isEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        _emit(QudsFnOp.rethrowErr, _activeCatchErrRegs.last, 0, 0, stmt.span);

      case ExpressionStatement(:final expression):
        final savedTmp = _nextReg;
        _compileExpr(expression);
        _nextReg = savedTmp;

      case ReturnStatement(:final value):
        if (value == null) {
          _emitActiveFinallies();
          _emit(QudsFnOp.retNull, 0, 0, 0, stmt.span);
        } else {
          final savedTmp = _nextReg;
          final r = _compileExpr(value);
          if (_activeFinallies.isNotEmpty) {
            final retCopy = _allocReg();
            if (retCopy != r) {
              _emit(QudsFnOp.move, retCopy, r, 0, stmt.span);
            }
            _emitActiveFinallies();
            _emit(QudsFnOp.ret, retCopy, 0, 0, stmt.span);
          } else {
            _emit(QudsFnOp.ret, r, 0, 0, stmt.span);
          }
          _nextReg = savedTmp;
        }

      case IfStatement(:final condition, :final thenBody, :final elseBody):
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jFalse =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(thenBody);
        if (elseBody.isNotEmpty) {
          final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, stmt.span);
          _patchJump(jFalse, _code.length);
          _compileBlock(elseBody);
          _patchJump(jEnd, _code.length);
        } else {
          _patchJump(jFalse, _code.length);
        }

      case IfCaseStatement(
          :final scrutinee,
          :final pattern,
          :final guard,
          :final body,
          :final elseBody
        ):
        if (guard != null || pattern is! TypedPattern) {
          throw const _UnsupportedFnBytecode();
        }
        final savedTmp = _nextReg;
        final valReg = _compileExpr(scrutinee);
        final condReg = _allocReg();
        final spec = _addConst(_FnTypeTestSpec('is', pattern.type));
        _emit(QudsFnOp.typeTest, condReg, valReg, spec, stmt.span);
        final jFalse = _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, stmt.span);
        _scopes.add(<String, (int, bool, bool)>{});
        if (pattern.name != null) {
          final bindReg = _allocReg();
          if (bindReg != valReg) {
            _emit(QudsFnOp.move, bindReg, valReg, 0, pattern.span);
          }
          final boxed = _capturedNames.contains(pattern.name);
          if (boxed) {
            final kName = _addConst(pattern.name!);
            _emit(QudsFnOp.boxLocal, bindReg, kName, 0, pattern.span);
          }
          _scopes.last[pattern.name!] = (bindReg, false, boxed);
        }
        for (final s in body) {
          _compileStmt(s);
        }
        _scopes.removeLast();
        _nextReg = savedTmp;
        if (elseBody.isNotEmpty) {
          final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, stmt.span);
          _patchJump(jFalse, _code.length);
          _compileBlock(elseBody);
          _patchJump(jEnd, _code.length);
        } else {
          _patchJump(jFalse, _code.length);
        }

      case ForStatement(
          :final name,
          :final iterable,
          :final body,
          :final awaiting,
          :final index,
          :final step,
          :final elseBody
        ):
        if (awaiting ||
            index != null ||
            step != null ||
            elseBody.isNotEmpty ||
            _capturedNames.contains(name)) {
          throw const _UnsupportedFnBytecode();
        }
        final savedOuter = _nextReg;
        final iterReg = _compileExpr(iterable);
        final listReg = _allocReg();
        _emit(QudsFnOp.toList, listReg, iterReg, 0, stmt.span);
        final lenReg = _allocReg();
        _emit(QudsFnOp.getLength, lenReg, listReg, 0, stmt.span);
        final idxReg = _allocReg();
        _emit(QudsFnOp.loadConst, idxReg, _addConst(-1), 0, stmt.span);
        final oneReg = _allocReg();
        _emit(QudsFnOp.loadConst, oneReg, _addConst(1), 0, stmt.span);
        final itemReg = _allocReg();
        final condReg = _allocReg();

        final loopStart = _code.length;
        final loopPatch =
            _FnLoopPatch(loopStart, finallyDepth: _activeFinallies.length);
        _loops.add(loopPatch);

        _emit(QudsFnOp.add, idxReg, idxReg, oneReg, stmt.span);
        _emit(QudsFnOp.lt, condReg, idxReg, lenReg, stmt.span);
        final jExit = _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, stmt.span);
        _emit(QudsFnOp.getIndex, itemReg, listReg, idxReg, stmt.span);

        final bodySaved = _nextReg;
        _scopes.add(<String, (int, bool, bool)>{
          name: (itemReg, false, false),
        });
        for (final s in body) {
          _compileStmt(s);
        }
        _scopes.removeLast();
        _nextReg = bodySaved;

        final bodyOps = ((_code.length - loopStart) >> 2).clamp(1, 10000);
        _emit(QudsFnOp.jumpBack, 0, loopStart, bodyOps, stmt.span);
        final afterLoop = _code.length;
        _patchJump(jExit, afterLoop);
        for (final bj in loopPatch.breakJumps) {
          _patchJump(bj, afterLoop);
        }
        _loops.removeLast();
        _nextReg = savedOuter;

      case WhenStatement(:final condition, :final body):
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jFalse =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(body);
        _patchJump(jFalse, _code.length);

      case GuardStatement(:final condition, :final elseBody):
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jTrue = _emit(QudsFnOp.jumpIfTrue, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(elseBody);
        _patchJump(jTrue, _code.length);

      case WhileStatement(:final condition, :final body, :final elseBody):
        if (elseBody.isNotEmpty || _isTier1NumericListLoop(stmt)) {
          throw const _UnsupportedFnBytecode();
        }
        final loopStart = _code.length;
        final loopPatch =
            _FnLoopPatch(loopStart, finallyDepth: _activeFinallies.length);
        _loops.add(loopPatch);
        final savedTmp = _nextReg;
        final condReg = _compileExpr(condition);
        final jExit =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        _nextReg = savedTmp;
        _compileBlock(body);
        final bodyOps = ((_code.length - loopStart) >> 2).clamp(1, 10000);
        _emit(QudsFnOp.jumpBack, 0, loopStart, bodyOps, stmt.span);
        final afterLoop = _code.length;
        _patchJump(jExit, afterLoop);
        for (final bj in loopPatch.breakJumps) {
          _patchJump(bj, afterLoop);
        }
        _loops.removeLast();

      case BreakStatement(:final label, :final value):
        if (label != null || value != null || _loops.isEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        _emitActiveFinallies(fromDepth: _loops.last.finallyDepth);
        final bj = _emit(QudsFnOp.jump, 0, 0, 0, stmt.span);
        _loops.last.breakJumps.add(bj);

      case ContinueStatement(:final label):
        if (label != null || _loops.isEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        _emitActiveFinallies(fromDepth: _loops.last.finallyDepth);
        _emit(QudsFnOp.jumpBack, 0, _loops.last.continueTarget, 2, stmt.span);

      case IndexAssignment(:final target, :final operator, :final value):
        if (operator != '=') throw const _UnsupportedFnBytecode();
        final savedTmp = _nextReg;
        final objReg = _compileExpr(target.object);
        final idxReg = _compileExpr(target.index);
        final valReg = _compileExpr(value);
        _emit(QudsFnOp.setIndex, objReg, idxReg, valReg, stmt.span);
        _nextReg = savedTmp;

      case MemberAssignment(
          :final object,
          :final name,
          :final operator,
          :final value,
        ):
        if (_isMethod &&
            (object is ThisExpression ||
                (object is Identifier && object.name == 'this')) &&
            _instanceFields.containsKey(name) &&
            operator != '??=') {
          if (_instanceFields[name] != true) {
            throw const _UnsupportedFnBytecode(); // E202 immutable field
          }
          final savedTmp = _nextReg;
          final kName = _addConst(name);
          if (operator == '=') {
            final valReg = _compileExpr(value);
            _emit(QudsFnOp.setThisField, valReg, kName, 0, stmt.span);
          } else {
            final baseOp = operator.substring(0, operator.length - 1);
            final curReg = _allocReg();
            _emit(QudsFnOp.getThisField, curReg, kName, 0, stmt.span);
            final rhs = _compileExpr(value);
            final resReg = _allocReg();
            _emitBinary(resReg, curReg, rhs, baseOp, stmt.span);
            _emit(QudsFnOp.setThisField, resReg, kName, 0, stmt.span);
          }
          _nextReg = savedTmp;
          return;
        }
        if (operator != '=') throw const _UnsupportedFnBytecode();
        final savedTmp = _nextReg;
        final objReg = _compileExpr(object);
        final valReg = _compileExpr(value);
        final specIdx = _addConst(_FnMemberSpec(name, false));
        _emit(QudsFnOp.setMember, objReg, valReg, specIdx, stmt.span);
        _nextReg = savedTmp;

      default:
        throw const _UnsupportedFnBytecode();
    }
  }

  void _emitBinary(int dst, int lReg, int rReg, String op, SourceSpan span) {
    final opCode = switch (op) {
      '+' => QudsFnOp.add,
      '-' => QudsFnOp.sub,
      '*' => QudsFnOp.mul,
      '/' => QudsFnOp.div,
      '~/' => QudsFnOp.intDiv,
      '%' => QudsFnOp.mod,
      '<' => QudsFnOp.lt,
      '<=' => QudsFnOp.le,
      '>' => QudsFnOp.gt,
      '>=' => QudsFnOp.ge,
      '==' => QudsFnOp.eq,
      '!=' => QudsFnOp.ne,
      _ => -1,
    };
    if (opCode != -1) {
      _emit(opCode, dst, lReg, rReg, span);
    } else {
      final meta = _addConst((rReg, op));
      _emit(QudsFnOp.binaryFallback, dst, lReg, meta, span);
    }
  }

  int _compileExpr(Expression expr) {
    switch (expr) {
      case Literal(:final value):
        final dst = _allocReg();
        final k = _addConst(value);
        _emit(QudsFnOp.loadConst, dst, k, 0, expr.span);
        return dst;

      case DurationLiteral(:final microseconds):
        final dst = _allocReg();
        final k = _addConst(Duration(microseconds: microseconds));
        _emit(QudsFnOp.loadConst, dst, k, 0, expr.span);
        return dst;

      case ThisExpression():
        if (!_isMethod) throw const _UnsupportedFnBytecode();
        final dst = _allocReg();
        _emit(QudsFnOp.loadThis, dst, 0, 0, expr.span);
        return dst;

      case Identifier(:final name):
        if (name == r'$') throw const _UnsupportedFnBytecode();
        if (_isMethod && name == 'this') {
          final dst = _allocReg();
          _emit(QudsFnOp.loadThis, dst, 0, 0, expr.span);
          return dst;
        }
        if (name == 'missing') {
          final dst = _allocReg();
          final k = _addConst(QudsMissing.instance);
          _emit(QudsFnOp.loadConst, dst, k, 0, expr.span);
          return dst;
        }
        final local = _lookupLocal(name);
        if (local != null) {
          if (local.$3) {
            final dst = _allocReg();
            _emit(QudsFnOp.loadBoxed, dst, local.$1, 0, expr.span);
            return dst;
          }
          return local.$1;
        }
        if (_isMethod) {
          if (_instanceMethods.contains(name)) {
            throw const _UnsupportedFnBytecode();
          }
          if (_instanceFields.containsKey(name)) {
            final dst = _allocReg();
            final kName = _addConst(name);
            _emit(QudsFnOp.getThisField, dst, kName, 0, expr.span);
            return dst;
          }
        }
        final outerIdx = _ensureOuter(name);
        final dst = _allocReg();
        _emit(QudsFnOp.loadOuter, dst, outerIdx, 0, expr.span);
        return dst;

      case Lambda(
          :final parameters,
          :final expressionBody,
          :final body,
          :final isAsync,
          :final generator
        ):
        if (isAsync || generator.isNotEmpty) {
          throw const _UnsupportedFnBytecode();
        }
        return _emitMakeClosure(
          '<lambda>',
          parameters,
          body,
          expressionBody,
          expr.span,
        );

      case UnaryExpression(:final operator, :final operand):
        final src = _compileExpr(operand);
        final dst = _allocReg();
        if (operator == '-') {
          _emit(QudsFnOp.neg, dst, src, 0, expr.span);
        } else if (operator == '!' || operator == 'not') {
          _emit(QudsFnOp.not, dst, src, 0, expr.span);
        } else if (operator == '~') {
          _emit(QudsFnOp.bitNot, dst, src, 0, expr.span);
        } else {
          throw const _UnsupportedFnBytecode();
        }
        return dst;

      case BinaryExpression(:final left, :final operator, :final right):
        if (operator == '&&' || operator == 'and') {
          final dst = _allocReg();
          final lReg = _compileExpr(left);
          _emit(QudsFnOp.expectBool, lReg, 0, 0, left.span);
          _emit(QudsFnOp.move, dst, lReg, 0, left.span);
          final jFalse = _emit(QudsFnOp.jumpIfFalse, lReg, 0, 0, left.span);
          final rReg = _compileExpr(right);
          _emit(QudsFnOp.expectBool, rReg, 0, 0, right.span);
          _emit(QudsFnOp.move, dst, rReg, 0, right.span);
          _patchJump(jFalse, _code.length);
          return dst;
        }
        if (operator == '||' || operator == 'or') {
          final dst = _allocReg();
          final lReg = _compileExpr(left);
          _emit(QudsFnOp.expectBool, lReg, 0, 0, left.span);
          _emit(QudsFnOp.move, dst, lReg, 0, left.span);
          final jTrue = _emit(QudsFnOp.jumpIfTrue, lReg, 0, 0, left.span);
          final rReg = _compileExpr(right);
          _emit(QudsFnOp.expectBool, rReg, 0, 0, right.span);
          _emit(QudsFnOp.move, dst, rReg, 0, right.span);
          _patchJump(jTrue, _code.length);
          return dst;
        }
        if (operator == '??') {
          final dst = _allocReg();
          final lReg = _compileExpr(left);
          _emit(QudsFnOp.move, dst, lReg, 0, left.span);
          final jPres = _emit(QudsFnOp.jumpIfPresent, lReg, 0, 0, left.span);
          final rReg = _compileExpr(right);
          _emit(QudsFnOp.move, dst, rReg, 0, right.span);
          _patchJump(jPres, _code.length);
          return dst;
        }
        final lReg = _compileExpr(left);
        final rReg = _compileExpr(right);
        final dst = _allocReg();
        _emitBinary(dst, lReg, rReg, operator, expr.span);
        return dst;

      case IfExpression(:final condition, :final thenValue, :final elseValue):
        final dst = _allocReg();
        final condReg = _compileExpr(condition);
        final jFalse =
            _emit(QudsFnOp.jumpIfFalse, condReg, 0, 0, condition.span);
        final thenReg = _compileExpr(thenValue);
        _emit(QudsFnOp.move, dst, thenReg, 0, thenValue.span);
        final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, expr.span);
        _patchJump(jFalse, _code.length);
        final elseReg = _compileExpr(elseValue);
        _emit(QudsFnOp.move, dst, elseReg, 0, elseValue.span);
        _patchJump(jEnd, _code.length);
        return dst;

      case MemberAccess(:final object, :final name, :final nullAware):
        if (_isMethod &&
            !nullAware &&
            (object is ThisExpression ||
                (object is Identifier && object.name == 'this')) &&
            _instanceFields.containsKey(name)) {
          final dst = _allocReg();
          final kName = _addConst(name);
          _emit(QudsFnOp.getThisField, dst, kName, 0, expr.span);
          return dst;
        }
        final objReg = _compileExpr(object);
        final dst = _allocReg();
        if (!nullAware && name == 'length') {
          _emit(QudsFnOp.getLength, dst, objReg, 0, expr.span);
        } else {
          final spec = _addConst(_FnMemberSpec(name, nullAware));
          _emit(QudsFnOp.getMember, dst, objReg, spec, expr.span);
        }
        return dst;

      case IndexExpression(:final object, :final index, :final nullAware):
        if (nullAware) throw const _UnsupportedFnBytecode();
        final objReg = _compileExpr(object);
        final idxReg = _compileExpr(index);
        final dst = _allocReg();
        _emit(QudsFnOp.getIndex, dst, objReg, idxReg, expr.span);
        return dst;

      case TypeApplication(:final callee):
        return _compileExpr(callee);

      case TypeTestExpression(:final operand, :final operator, :final type):
        final src = _compileExpr(operand);
        final dst = _allocReg();
        final spec = _addConst(_FnTypeTestSpec(operator, type));
        _emit(QudsFnOp.typeTest, dst, src, spec, expr.span);
        return dst;

      case ConversionExpression(:final operand, :final type, :final safe):
        final src = _compileExpr(operand);
        final dst = _allocReg();
        final spec = _addConst(_FnConvertSpec(type, safe));
        _emit(QudsFnOp.convert, dst, src, spec, expr.span);
        return dst;

      case InterpolatedString(:final parts):
        if (parts.length == 2) {
          final r0 = _compileExpr(parts[0]);
          final r1 = _compileExpr(parts[1]);
          final dst = _allocReg();
          _emit(QudsFnOp.makeString2, dst, r0, r1, expr.span);
          return dst;
        }
        if (parts.length == 3) {
          final start = _allocContiguous(3);
          for (var i = 0; i < 3; i++) {
            final r = _compileExpr(parts[i]);
            if (r != start + i) {
              _emit(QudsFnOp.move, start + i, r, 0, parts[i].span);
            }
          }
          final dst = _allocReg();
          _emit(QudsFnOp.makeString3, dst, start, 3, expr.span);
          return dst;
        }
        final start = _allocContiguous(parts.length);
        for (var i = 0; i < parts.length; i++) {
          final r = _compileExpr(parts[i]);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, parts[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeStringN, dst, start, parts.length, expr.span);
        return dst;

      case ListExpression(:final elements, :final nullAware):
        if (nullAware.any((e) => e) ||
            elements.any((e) =>
                e is SpreadElement ||
                e is NullAwareElement ||
                e is CollectionIf ||
                e is CollectionFor)) {
          throw const _UnsupportedFnBytecode();
        }
        final start = _allocContiguous(elements.length);
        for (var i = 0; i < elements.length; i++) {
          final r = _compileExpr(elements[i]);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, elements[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeList, dst, start, elements.length, expr.span);
        return dst;

      case SetExpression(:final elements, :final nullAware):
        if (nullAware.any((e) => e) ||
            elements.any((e) =>
                e is SpreadElement ||
                e is NullAwareElement ||
                e is CollectionIf ||
                e is CollectionFor)) {
          throw const _UnsupportedFnBytecode();
        }
        final start = _allocContiguous(elements.length);
        for (var i = 0; i < elements.length; i++) {
          final r = _compileExpr(elements[i]);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, elements[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeSet, dst, start, elements.length, expr.span);
        return dst;

      case MapExpression(:final keys, :final values):
        final count = keys.length;
        final allConstKeys = count > 0 && keys.every((k) => k is Literal);
        if (allConstKeys) {
          final constKeys = [for (final k in keys) (k as Literal).value];
          final start = _allocContiguous(count);
          for (var i = 0; i < count; i++) {
            final vr = _compileExpr(values[i]);
            if (vr != start + i) {
              _emit(QudsFnOp.move, start + i, vr, 0, values[i].span);
            }
          }
          final dst = _allocReg();
          final spec = _addConst(_FnMapConstKeysSpec(constKeys, start));
          _emit(QudsFnOp.makeMapConstKeys, dst, spec, count, expr.span);
          return dst;
        }
        final start = _allocContiguous(count * 2);
        for (var i = 0; i < count; i++) {
          final kr = _compileExpr(keys[i]);
          if (kr != start + i * 2) {
            _emit(QudsFnOp.move, start + i * 2, kr, 0, keys[i].span);
          }
          final vr = _compileExpr(values[i]);
          if (vr != start + i * 2 + 1) {
            _emit(QudsFnOp.move, start + i * 2 + 1, vr, 0, values[i].span);
          }
        }
        final dst = _allocReg();
        _emit(QudsFnOp.makeMap, dst, start, count, expr.span);
        return dst;

      case MatchExpression():
        return _compileLiteralMatchExpression(expr);

      case CallExpression(:final callee, :final arguments):
        var hasNamedArgs = false;
        for (final a in arguments) {
          if (a.value is SpreadElement) {
            throw const _UnsupportedFnBytecode();
          }
          if (a.name != null) hasNamedArgs = true;
        }
        if (hasNamedArgs) {
          final posExprs = <Expression>[];
          final namedKeys = <String>[];
          final namedExprs = <Expression>[];
          for (final a in arguments) {
            if (a.name == null) {
              posExprs.add(a.value);
            } else {
              namedKeys.add(a.name!);
              namedExprs.add(a.value);
            }
          }
          final totalArgs = posExprs.length + namedExprs.length;
          if (callee is MemberAccess) {
            final recvReg = _compileExpr(callee.object);
            final start = _allocContiguous(totalArgs);
            for (var i = 0; i < posExprs.length; i++) {
              final r = _compileExpr(posExprs[i]);
              if (r != start + i) {
                _emit(QudsFnOp.move, start + i, r, 0, posExprs[i].span);
              }
            }
            for (var i = 0; i < namedExprs.length; i++) {
              final r = _compileExpr(namedExprs[i]);
              final slot = start + posExprs.length + i;
              if (r != slot) {
                _emit(QudsFnOp.move, slot, r, 0, namedExprs[i].span);
              }
            }
            final dst = _allocReg();
            final spec = _addConst(_FnNamedCallSpec(
              callee.name,
              callee.nullAware,
              start,
              posExprs.length,
              List<String>.unmodifiable(namedKeys),
            ));
            _emit(QudsFnOp.callNamed, dst, recvReg, spec, expr.span);
            return dst;
          }
          final calleeReg = _compileExpr(callee);
          final start = _allocContiguous(totalArgs);
          for (var i = 0; i < posExprs.length; i++) {
            final r = _compileExpr(posExprs[i]);
            if (r != start + i) {
              _emit(QudsFnOp.move, start + i, r, 0, posExprs[i].span);
            }
          }
          for (var i = 0; i < namedExprs.length; i++) {
            final r = _compileExpr(namedExprs[i]);
            final slot = start + posExprs.length + i;
            if (r != slot) {
              _emit(QudsFnOp.move, slot, r, 0, namedExprs[i].span);
            }
          }
          final dst = _allocReg();
          final spec = _addConst(_FnNamedCallSpec(
            null,
            false,
            start,
            posExprs.length,
            List<String>.unmodifiable(namedKeys),
          ));
          _emit(QudsFnOp.callNamed, dst, calleeReg, spec, expr.span);
          return dst;
        }
        if (callee is MemberAccess) {
          if (!callee.nullAware) {
            final chained = _tryCompileChainedListPipeline(expr);
            if (chained != null) return chained;
          }
          final recvReg = _compileExpr(callee.object);
          if (!callee.nullAware &&
              callee.name == 'unwrap' &&
              arguments.isEmpty) {
            final dst = _allocReg();
            _emit(QudsFnOp.resultUnwrap, dst, recvReg, 0, expr.span);
            return dst;
          }
          if (!callee.nullAware &&
              callee.name == 'add' &&
              arguments.length == 1) {
            final argReg = _compileExpr(arguments[0].value);
            final dst = _allocReg();
            _emit(QudsFnOp.listAdd, dst, recvReg, argReg, expr.span);
            return dst;
          }
          if (!callee.nullAware) {
            final fused = _tryCompileFusedListHigherOrder(
              callee.name,
              recvReg,
              arguments,
              expr.span,
            );
            if (fused != null) return fused;
          }
          final argc = arguments.length;
          if (argc == 0) {
            final dst = _allocReg();
            final spec = _addConst(
              _FnMemberCallSpec(callee.name, callee.nullAware, 0, 0),
            );
            _emit(QudsFnOp.callMember0, dst, recvReg, spec, expr.span);
            return dst;
          }
          if (argc == 1) {
            final argReg = _compileExpr(arguments[0].value);
            final dst = _allocReg();
            final spec = _addConst(
              _FnMemberCallSpec(callee.name, callee.nullAware, argReg, 1),
            );
            _emit(QudsFnOp.callMember1, dst, recvReg, spec, expr.span);
            return dst;
          }
          final start = _allocContiguous(argc);
          for (var i = 0; i < argc; i++) {
            final r = _compileExpr(arguments[i].value);
            if (r != start + i) {
              _emit(QudsFnOp.move, start + i, r, 0, arguments[i].value.span);
            }
          }
          final dst = _allocReg();
          final spec = _addConst(
            _FnMemberCallSpec(callee.name, callee.nullAware, start, argc),
          );
          _emit(QudsFnOp.callMemberN, dst, recvReg, spec, expr.span);
          return dst;
        }

        final calleeReg = _compileExpr(callee);
        final argc = arguments.length;
        if (argc == 0) {
          final dst = _allocReg();
          _emit(QudsFnOp.call0, dst, calleeReg, 0, expr.span);
          return dst;
        }
        if (argc == 1) {
          final a0 = _compileExpr(arguments[0].value);
          final dst = _allocReg();
          _emit(QudsFnOp.call1, dst, calleeReg, a0, expr.span);
          return dst;
        }
        if (argc == 2) {
          final start = _allocContiguous(2);
          final a0 = _compileExpr(arguments[0].value);
          if (a0 != start) {
            _emit(QudsFnOp.move, start, a0, 0, arguments[0].value.span);
          }
          final a1 = _compileExpr(arguments[1].value);
          if (a1 != start + 1) {
            _emit(QudsFnOp.move, start + 1, a1, 0, arguments[1].value.span);
          }
          final dst = _allocReg();
          _emit(QudsFnOp.call2, dst, calleeReg, start, expr.span);
          return dst;
        }
        final start = _allocContiguous(argc);
        for (var i = 0; i < argc; i++) {
          final r = _compileExpr(arguments[i].value);
          if (r != start + i) {
            _emit(QudsFnOp.move, start + i, r, 0, arguments[i].value.span);
          }
        }
        final dst = _allocReg();
        final spec = _addConst(_FnCallNSpec(start, argc));
        _emit(QudsFnOp.callN, dst, calleeReg, spec, expr.span);
        return dst;

      default:
        throw const _UnsupportedFnBytecode();
    }
  }

  bool _isSimplePositionalParam(Parameter p) =>
      !p.variadic &&
      p.defaultValue == null &&
      !p.isNamed &&
      !p.type.startsWith('Optional');

  /// Compiles `list.map(x -> e)`, `list.where(x -> p)`, `list.fold(init, (a, x) -> e)`,
  /// `list.any(x -> p)`, and `list.every(x -> p)` into zero-allocation inline
  /// register loops guarded by a runtime `is List` check (falling back to
  /// normal member dispatch for non-List receivers like Streams/Sets/custom classes).
  int? _tryCompileFusedListHigherOrder(
    String methodName,
    int recvReg,
    List<Argument> arguments,
    SourceSpan span,
  ) {
    final isFold = methodName == 'fold';
    final isUnary = methodName == 'map' ||
        methodName == 'where' ||
        methodName == 'any' ||
        methodName == 'every';
    if (!isFold && !isUnary) return null;

    if (isUnary && arguments.length != 1) return null;
    if (isFold && arguments.length != 2) return null;

    final rawLambda = isFold ? arguments[1].value : arguments[0].value;
    if (rawLambda is! Lambda ||
        rawLambda.isAsync ||
        rawLambda.expressionBody == null) {
      return null;
    }
    final expectedParams = isFold ? 2 : 1;
    if (rawLambda.parameters.length != expectedParams) return null;
    for (final p in rawLambda.parameters) {
      if (!_isSimplePositionalParam(p)) return null;
    }

    // Evaluate `init` once left-to-right BEFORE the List runtime guard.
    final initReg = isFold ? _compileExpr(arguments[0].value) : -1;

    final dst = _allocReg();
    final isListReg = _allocReg();
    final typeSpec = _addConst(const _FnTypeTestSpec('is', 'List'));
    _emit(QudsFnOp.typeTest, isListReg, recvReg, typeSpec, span);
    final jFallback = _emit(QudsFnOp.jumpIfFalse, isListReg, 0, 0, span);

    // --- Fast inlined register bytecode loop (receiver is List) ---
    final lenReg = _allocReg();
    final idxReg = _allocReg();
    final oneReg = _allocReg();
    final elemReg = _allocReg();
    final cmpReg = _allocReg();
    final discardReg = _allocReg();

    _emit(QudsFnOp.getLength, lenReg, recvReg, 0, span);
    _emit(QudsFnOp.loadConst, idxReg, _addConst(0), 0, span);
    _emit(QudsFnOp.loadConst, oneReg, _addConst(1), 0, span);

    if (methodName == 'map' || methodName == 'where') {
      _emit(QudsFnOp.makeList, dst, 0, 0, span);
    } else if (isFold) {
      if (dst != initReg) {
        _emit(QudsFnOp.move, dst, initReg, 0, span);
      }
    } else if (methodName == 'any') {
      _emit(QudsFnOp.loadConst, dst, _addConst(false), 0, span);
    } else if (methodName == 'every') {
      _emit(QudsFnOp.loadConst, dst, _addConst(true), 0, span);
    }

    final loopStart = _code.length;
    _emit(QudsFnOp.lt, cmpReg, idxReg, lenReg, span);
    final jDone = _emit(QudsFnOp.jumpIfFalse, cmpReg, 0, 0, span);
    _emit(QudsFnOp.getIndex, elemReg, recvReg, idxReg, span);

    final savedBodyReg = _nextReg;
    final innerScope = <String, (int, bool, bool)>{};
    if (isFold) {
      final pAcc = rawLambda.parameters[0];
      final pElem = rawLambda.parameters[1];
      if (_capturedNames.contains(pAcc.name)) {
        final boxAcc = _allocReg();
        _emit(QudsFnOp.move, boxAcc, dst, 0, span);
        _emit(QudsFnOp.boxLocal, boxAcc, _addConst(pAcc.name), 0, span);
        innerScope[pAcc.name] = (boxAcc, false, true);
      } else {
        innerScope[pAcc.name] = (dst, false, false);
      }
      if (_capturedNames.contains(pElem.name)) {
        final boxElem = _allocReg();
        _emit(QudsFnOp.move, boxElem, elemReg, 0, span);
        _emit(QudsFnOp.boxLocal, boxElem, _addConst(pElem.name), 0, span);
        innerScope[pElem.name] = (boxElem, false, true);
      } else {
        innerScope[pElem.name] = (elemReg, false, false);
      }
    } else {
      final pElem = rawLambda.parameters[0];
      if (_capturedNames.contains(pElem.name)) {
        final boxElem = _allocReg();
        _emit(QudsFnOp.move, boxElem, elemReg, 0, span);
        _emit(QudsFnOp.boxLocal, boxElem, _addConst(pElem.name), 0, span);
        innerScope[pElem.name] = (boxElem, false, true);
      } else {
        innerScope[pElem.name] = (elemReg, false, false);
      }
    }

    _scopes.add(innerScope);
    final valReg = _compileExpr(rawLambda.expressionBody!);
    _scopes.removeLast();

    int? jShortCircuit;
    if (methodName == 'map') {
      _emit(QudsFnOp.listAdd, discardReg, dst, valReg, span);
    } else if (methodName == 'where') {
      final jSkip = _emit(QudsFnOp.jumpIfFalse, valReg, 0, 0, span);
      _emit(QudsFnOp.listAdd, discardReg, dst, elemReg, span);
      _patchJump(jSkip, _code.length);
    } else if (isFold) {
      if (valReg != dst) {
        _emit(QudsFnOp.move, dst, valReg, 0, span);
      }
    } else if (methodName == 'any') {
      final jCont = _emit(QudsFnOp.jumpIfFalse, valReg, 0, 0, span);
      _emit(QudsFnOp.loadConst, dst, _addConst(true), 0, span);
      jShortCircuit = _emit(QudsFnOp.jump, 0, 0, 0, span);
      _patchJump(jCont, _code.length);
    } else if (methodName == 'every') {
      final jCont = _emit(QudsFnOp.jumpIfTrue, valReg, 0, 0, span);
      _emit(QudsFnOp.loadConst, dst, _addConst(false), 0, span);
      jShortCircuit = _emit(QudsFnOp.jump, 0, 0, 0, span);
      _patchJump(jCont, _code.length);
    }

    _nextReg = savedBodyReg;
    _emit(QudsFnOp.add, idxReg, idxReg, oneReg, span);
    final bodyOps = ((_code.length - loopStart) >> 2).clamp(1, 10000);
    _emit(QudsFnOp.jumpBack, 0, loopStart, bodyOps, span);

    final afterFast = _code.length;
    _patchJump(jDone, afterFast);
    if (jShortCircuit != null) _patchJump(jShortCircuit, afterFast);
    final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, span);

    // --- Fallback path (non-List receiver: Set, Stream, custom class, etc.) ---
    _patchJump(jFallback, _code.length);
    if (isUnary) {
      final fnReg = _compileExpr(rawLambda);
      final spec = _addConst(_FnMemberCallSpec(methodName, false, fnReg, 1));
      _emit(QudsFnOp.callMember1, dst, recvReg, spec, span);
    } else {
      final start = _allocContiguous(2);
      if (initReg != start) {
        _emit(QudsFnOp.move, start, initReg, 0, span);
      }
      final fnReg = _compileExpr(rawLambda);
      if (fnReg != start + 1) {
        _emit(QudsFnOp.move, start + 1, fnReg, 0, span);
      }
      final spec = _addConst(_FnMemberCallSpec(methodName, false, start, 2));
      _emit(QudsFnOp.callMemberN, dst, recvReg, spec, span);
    }

    _patchJump(jEnd, _code.length);
    return dst;
  }

  /// Fuses chains of 2+ List higher-order operations such as
  /// `xs.where(p).map(f).fold(init, combine)` into a SINGLE register bytecode
  /// loop with zero intermediate List allocations, guarded by a runtime
  /// `is List` check with exact left-to-right fallback for non-List receivers.
  int? _tryCompileChainedListPipeline(CallExpression outer) {
    final outerCallee = outer.callee;
    if (outerCallee is! MemberAccess || outerCallee.nullAware) return null;
    final termName = outerCallee.name;
    final isFold = termName == 'fold';
    final isUnaryTerm = termName == 'map' ||
        termName == 'where' ||
        termName == 'any' ||
        termName == 'every';
    if (!isFold && !isUnaryTerm) return null;
    if (isUnaryTerm && outer.arguments.length != 1) return null;
    if (isFold && outer.arguments.length != 2) return null;

    final termLambda =
        isFold ? outer.arguments[1].value : outer.arguments[0].value;
    if (termLambda is! Lambda ||
        termLambda.isAsync ||
        termLambda.expressionBody == null) {
      return null;
    }
    if (termLambda.parameters.length != (isFold ? 2 : 1)) return null;
    for (final p in termLambda.parameters) {
      if (!_isSimplePositionalParam(p)) return null;
    }

    // Peel intermediate `.where(p)` / `.map(f)` stages from receiver chain.
    final stages = <(String, Lambda, SourceSpan)>[];
    var cursor = outerCallee.object;
    while (cursor is CallExpression) {
      final c = cursor.callee;
      if (c is! MemberAccess || c.nullAware) break;
      if (c.name != 'where' && c.name != 'map') break;
      if (cursor.arguments.length != 1) break;
      if (cursor.arguments[0].name != null) break;
      final lam = cursor.arguments[0].value;
      if (lam is! Lambda ||
          lam.isAsync ||
          lam.expressionBody == null ||
          lam.parameters.length != 1 ||
          !_isSimplePositionalParam(lam.parameters[0])) {
        break;
      }
      stages.add((c.name, lam, cursor.span));
      cursor = c.object;
    }
    // Single-stage calls are handled by `_tryCompileFusedListHigherOrder`.
    if (stages.isEmpty) return null;
    final orderedStages = stages.reversed.toList();
    final span = outer.span;

    final baseReg = _compileExpr(cursor);
    final initReg = isFold ? _compileExpr(outer.arguments[0].value) : -1;

    final dst = _allocReg();
    final isListReg = _allocReg();
    final typeSpec = _addConst(const _FnTypeTestSpec('is', 'List'));
    _emit(QudsFnOp.typeTest, isListReg, baseReg, typeSpec, span);
    final jFallback = _emit(QudsFnOp.jumpIfFalse, isListReg, 0, 0, span);

    // --- Single fused zero-allocation loop ---
    final lenReg = _allocReg();
    final idxReg = _allocReg();
    final oneReg = _allocReg();
    final curReg = _allocReg();
    final cmpReg = _allocReg();
    final discardReg = _allocReg();

    _emit(QudsFnOp.getLength, lenReg, baseReg, 0, span);
    _emit(QudsFnOp.loadConst, idxReg, _addConst(0), 0, span);
    _emit(QudsFnOp.loadConst, oneReg, _addConst(1), 0, span);

    if (termName == 'map' || termName == 'where') {
      _emit(QudsFnOp.makeList, dst, 0, 0, span);
    } else if (isFold) {
      if (dst != initReg) _emit(QudsFnOp.move, dst, initReg, 0, span);
    } else if (termName == 'any') {
      _emit(QudsFnOp.loadConst, dst, _addConst(false), 0, span);
    } else if (termName == 'every') {
      _emit(QudsFnOp.loadConst, dst, _addConst(true), 0, span);
    }

    final loopStart = _code.length;
    _emit(QudsFnOp.lt, cmpReg, idxReg, lenReg, span);
    final jDone = _emit(QudsFnOp.jumpIfFalse, cmpReg, 0, 0, span);
    _emit(QudsFnOp.getIndex, curReg, baseReg, idxReg, span);

    final savedBodyReg = _nextReg;
    final skipJumps = <int>[];

    // Execute intermediate `.where` / `.map` stages in-register.
    for (final (stageName, lam, stageSpan) in orderedStages) {
      final p = lam.parameters[0];
      final stageScope = <String, (int, bool, bool)>{};
      if (_capturedNames.contains(p.name)) {
        final box = _allocReg();
        _emit(QudsFnOp.move, box, curReg, 0, stageSpan);
        _emit(QudsFnOp.boxLocal, box, _addConst(p.name), 0, stageSpan);
        stageScope[p.name] = (box, false, true);
      } else {
        stageScope[p.name] = (curReg, false, false);
      }
      _scopes.add(stageScope);
      final stageVal = _compileExpr(lam.expressionBody!);
      _scopes.removeLast();
      if (stageName == 'where') {
        skipJumps.add(_emit(QudsFnOp.jumpIfFalse, stageVal, 0, 0, stageSpan));
      } else {
        // `map` transforms `curReg` in place for subsequent stages.
        if (stageVal != curReg) {
          _emit(QudsFnOp.move, curReg, stageVal, 0, stageSpan);
        }
      }
    }

    // Execute terminal stage on surviving `curReg`.
    final termScope = <String, (int, bool, bool)>{};
    if (isFold) {
      final pAcc = termLambda.parameters[0];
      final pElem = termLambda.parameters[1];
      if (_capturedNames.contains(pAcc.name)) {
        final boxAcc = _allocReg();
        _emit(QudsFnOp.move, boxAcc, dst, 0, span);
        _emit(QudsFnOp.boxLocal, boxAcc, _addConst(pAcc.name), 0, span);
        termScope[pAcc.name] = (boxAcc, false, true);
      } else {
        termScope[pAcc.name] = (dst, false, false);
      }
      if (_capturedNames.contains(pElem.name)) {
        final boxElem = _allocReg();
        _emit(QudsFnOp.move, boxElem, curReg, 0, span);
        _emit(QudsFnOp.boxLocal, boxElem, _addConst(pElem.name), 0, span);
        termScope[pElem.name] = (boxElem, false, true);
      } else {
        termScope[pElem.name] = (curReg, false, false);
      }
    } else {
      final pElem = termLambda.parameters[0];
      if (_capturedNames.contains(pElem.name)) {
        final boxElem = _allocReg();
        _emit(QudsFnOp.move, boxElem, curReg, 0, span);
        _emit(QudsFnOp.boxLocal, boxElem, _addConst(pElem.name), 0, span);
        termScope[pElem.name] = (boxElem, false, true);
      } else {
        termScope[pElem.name] = (curReg, false, false);
      }
    }
    _scopes.add(termScope);
    final termVal = _compileExpr(termLambda.expressionBody!);
    _scopes.removeLast();

    int? jShortCircuit;
    if (termName == 'map') {
      _emit(QudsFnOp.listAdd, discardReg, dst, termVal, span);
    } else if (termName == 'where') {
      final jSkip = _emit(QudsFnOp.jumpIfFalse, termVal, 0, 0, span);
      _emit(QudsFnOp.listAdd, discardReg, dst, curReg, span);
      _patchJump(jSkip, _code.length);
    } else if (isFold) {
      if (termVal != dst) _emit(QudsFnOp.move, dst, termVal, 0, span);
    } else if (termName == 'any') {
      final jCont = _emit(QudsFnOp.jumpIfFalse, termVal, 0, 0, span);
      _emit(QudsFnOp.loadConst, dst, _addConst(true), 0, span);
      jShortCircuit = _emit(QudsFnOp.jump, 0, 0, 0, span);
      _patchJump(jCont, _code.length);
    } else if (termName == 'every') {
      final jCont = _emit(QudsFnOp.jumpIfTrue, termVal, 0, 0, span);
      _emit(QudsFnOp.loadConst, dst, _addConst(false), 0, span);
      jShortCircuit = _emit(QudsFnOp.jump, 0, 0, 0, span);
      _patchJump(jCont, _code.length);
    }

    final continuePc = _code.length;
    for (final j in skipJumps) {
      _patchJump(j, continuePc);
    }
    _nextReg = savedBodyReg;
    _emit(QudsFnOp.add, idxReg, idxReg, oneReg, span);
    final bodyOps = ((_code.length - loopStart) >> 2).clamp(1, 10000);
    _emit(QudsFnOp.jumpBack, 0, loopStart, bodyOps, span);

    final afterFast = _code.length;
    _patchJump(jDone, afterFast);
    if (jShortCircuit != null) _patchJump(jShortCircuit, afterFast);
    final jEnd = _emit(QudsFnOp.jump, 0, 0, 0, span);

    // --- Non-List runtime fallback: replay each stage via dynamic member call ---
    _patchJump(jFallback, _code.length);
    var curFallbackReg = baseReg;
    for (final (stageName, lam, stageSpan) in orderedStages) {
      final fnReg = _compileExpr(lam);
      final nextRecv = _allocReg();
      final spec = _addConst(_FnMemberCallSpec(stageName, false, fnReg, 1));
      _emit(QudsFnOp.callMember1, nextRecv, curFallbackReg, spec, stageSpan);
      curFallbackReg = nextRecv;
    }
    if (isUnaryTerm) {
      final fnReg = _compileExpr(termLambda);
      final spec = _addConst(_FnMemberCallSpec(termName, false, fnReg, 1));
      _emit(QudsFnOp.callMember1, dst, curFallbackReg, spec, span);
    } else {
      final start = _allocContiguous(2);
      if (initReg != start) _emit(QudsFnOp.move, start, initReg, 0, span);
      final fnReg = _compileExpr(termLambda);
      if (fnReg != start + 1) _emit(QudsFnOp.move, start + 1, fnReg, 0, span);
      final spec = _addConst(_FnMemberCallSpec(termName, false, start, 2));
      _emit(QudsFnOp.callMemberN, dst, curFallbackReg, spec, span);
    }

    _patchJump(jEnd, _code.length);
    return dst;
  }

  /// Compiles a literal-keyed `MatchExpression` (`int`, `String`, `bool`, `null`
  /// arms + optional trailing `_` wildcard) into an O(1) [QudsFnOp.matchTable]
  /// direct jump table.
  int _compileLiteralMatchExpression(MatchExpression expr) {
    if (expr.arms.isEmpty) throw const _UnsupportedFnBytecode();
    final keyGroups = <List<Object?>?>[];
    var seenDefault = false;
    for (final arm in expr.arms) {
      if (arm.guard != null || seenDefault) {
        throw const _UnsupportedFnBytecode();
      }
      final pat = arm.pattern;
      if (pat is WildcardPattern) {
        seenDefault = true;
        keyGroups.add(null);
        continue;
      }
      final keys = _extractLiteralPatternKeys(pat);
      if (keys == null || keys.isEmpty) {
        throw const _UnsupportedFnBytecode();
      }
      keyGroups.add(keys);
    }

    final scrutineeReg = _compileExpr(expr.value);
    final dst = _allocReg();
    final targets = <Object?, int>{};
    final spec = QudsFnMatchTableSpec(targets, -1);
    final specIdx = _addConst(spec);
    _emit(QudsFnOp.matchTable, scrutineeReg, specIdx, 0, expr.span);

    final exitJumps = <int>[];
    for (var i = 0; i < expr.arms.length; i++) {
      final armPc = _code.length;
      final keys = keyGroups[i];
      if (keys == null) {
        spec.defaultPc = armPc;
      } else {
        for (final k in keys) {
          targets.putIfAbsent(k, () => armPc);
        }
      }
      final savedReg = _nextReg;
      final valReg = _compileExpr(expr.arms[i].result);
      if (valReg != dst) {
        _emit(QudsFnOp.move, dst, valReg, 0, expr.arms[i].span);
      }
      _nextReg = savedReg;
      exitJumps.add(_emit(QudsFnOp.jump, 0, 0, 0, expr.arms[i].span));
    }

    final endPc = _code.length;
    if (spec.defaultPc < 0) {
      // No wildcard arm: emit null fallback (unreachable for exhaustive matches).
      spec.defaultPc = _code.length;
      _emit(QudsFnOp.loadConst, dst, _addConst(null), 0, expr.span);
    }
    final finalPc = _code.length;
    for (final j in exitJumps) {
      _patchJump(j, finalPc);
    }
    if (endPc != finalPc) {
      // Nothing extra needed; exitJumps already land at finalPc.
    }
    return dst;
  }

  List<Object?>? _extractLiteralPatternKeys(Pattern pat) {
    if (pat is LiteralPattern && pat.literal is Literal) {
      final v = (pat.literal as Literal).value;
      if (v is int || v is String || v is bool || v == null) {
        return [v];
      }
      return null;
    }
    if (pat is OrPattern) {
      final left = _extractLiteralPatternKeys(pat.left);
      final right = _extractLiteralPatternKeys(pat.right);
      if (left == null || right == null) return null;
      return [...left, ...right];
    }
    return null;
  }
}

class _FnCacheBox {
  const _FnCacheBox(this.compiled, {this.receiverClass});
  final QudsCompiledUserFn? compiled;
  final QudsClass? receiverClass;
}

/// Synchronous-first Register Bytecode Executor for [QudsCompiledUserFn].
class QudsFnBytecodeVm {
  /// Number of monomorphic inline-cache fast-path hits across VM member accesses.
  static int icHits = 0;

  /// Number of monomorphic inline-cache misses (initial populate or polymorphic).
  static int icMisses = 0;

  /// Resets inline-cache telemetry counters.
  static void resetIcStats() {
    icHits = 0;
    icMisses = 0;
  }

  const QudsFnBytecodeVm._();

  static FutureOr<Object?> execute(
    QudsCompiledUserFn compiled,
    QudsUserFunction fn,
    List<Object?> positional,
    QudsEvaluator runtime,
    SourceSpan callSpan, {
    QudsInstance? receiver,
  }) {
    final outerCount = compiled.outerNames.length;
    final outerSlots = List<QudsSlot?>.filled(outerCount, null);
    for (var i = 0; i < outerCount; i++) {
      final slot = fn.closure.resolveSlot(compiled.outerNames[i]);
      if (slot == null) {
        throw QudsRuntimeException(
          'Undefined variable `${compiled.outerNames[i]}`.',
          callSpan,
          code: 'E200',
        );
      }
      if (compiled.mutatedOuters[i] && !slot.mutable) {
        throw QudsRuntimeException(
          'Cannot reassign immutable variable `${compiled.outerNames[i]}`.',
          callSpan,
          code: 'E202',
        );
      }
      outerSlots[i] = slot;
    }

    final regs = List<Object?>.filled(compiled.numRegs + 2, null);
    regs[compiled.numRegs] = fn.closure;
    regs[compiled.numRegs + 1] = receiver;
    for (var i = 0; i < compiled.arity; i++) {
      regs[i] = positional[i];
    }

    return _runSync(compiled, regs, outerSlots, runtime, 0);
  }

  /// Searches [compiled.exceptionHandlers] innermost-first for a handler
  /// covering [faultPc]. Returns handler PC or `-1` if unhandled.
  static int _dispatchException(
    QudsCompiledUserFn compiled,
    int faultPc,
    Object err,
    List<Object?> regs,
    QudsEvaluator runtime,
  ) {
    if (err is QudsPolicyViolationException) return -1;
    final handlers = compiled.exceptionHandlers;
    if (handlers.isEmpty) return -1;
    final thrownObj = err is QudsThrownValue ? err.value : err;
    for (var i = 0; i < handlers.length; i++) {
      final h = handlers[i];
      if (faultPc < h.startPc || faultPc >= h.endPc) continue;
      if (h.isFinally) {
        regs[h.errReg] = _FnPendingThrow(err);
        return h.handlerPc;
      }
      if (h.typeName == null || runtime.vmMatchesType(thrownObj, h.typeName!)) {
        regs[h.errReg] = thrownObj;
        if (h.traceReg >= 0) {
          regs[h.traceReg] =
              runtime.stackFrames.reversed.map((f) => '$f').join('\n');
        }
        return h.handlerPc;
      }
    }
    return -1;
  }

  static FutureOr<Object?> _runSync(
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int startPc,
  ) {
    final code = compiled.code;
    final constants = compiled.constants;
    final spans = compiled.spans;
    final len = code.length;
    var pc = startPc;
    final checkExt = runtime.hasExtensionOperators;
    final checkPrimExt = runtime.hasPrimitiveExtensionOperators;
    final receiver = regs[compiled.numRegs + 1] as QudsInstance?;
    final recvFields = receiver?.fields;
    final arg1 = List<Object?>.filled(1, null);
    final arg2 = List<Object?>.filled(2, null);

    while (true) {
      try {
        while (pc < len) {
          final op = code[pc];
          final dst = code[pc + 1];
          final a = code[pc + 2];
          final b = code[pc + 3];
          final spanIdx = pc >> 2;
          pc += 4;

          switch (op) {
            case QudsFnOp.retNull:
              return null;

            case QudsFnOp.ret:
              return regs[dst];

            case QudsFnOp.loadConst:
              regs[dst] = constants[a];

            case QudsFnOp.move:
              regs[dst] = regs[a];

            case QudsFnOp.loadOuter:
              final slot = outerSlots[a]!;
              if (!slot.initialized) {
                throw QudsRuntimeException(
                  'Late variable `${slot.name}` was read before initialization.',
                  spans[spanIdx],
                  code: 'E204',
                );
              }
              regs[dst] = slot.value;

            case QudsFnOp.storeOuter:
              final slot = outerSlots[a]!;
              if (!runtime.allowMutation) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.featureDisabled,
                  'Mutation of `${slot.name}` is disallowed by policy.',
                  spans[spanIdx],
                );
              }
              slot.value = regs[dst];
              if (runtime.vmHasReactiveState) {
                return _resumeAfterVoid(
                  runtime.vmNotifyStateChanged(),
                  compiled,
                  regs,
                  outerSlots,
                  runtime,
                  pc,
                );
              }

            case QudsFnOp.add:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l + r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l + r;
              } else if (l is String && r is String && !checkExt) {
                final out = l + r;
                runtime.vmCheckStringLength(out.length, spans[spanIdx]);
                regs[dst] = out;
              } else {
                final res = runtime.vmApplyBinary(l, '+', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.sub:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l - r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l - r;
              } else {
                final res = runtime.vmApplyBinary(l, '-', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.mul:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l * r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l * r;
              } else {
                final res = runtime.vmApplyBinary(l, '*', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.div:
              final l = regs[a];
              final r = regs[b];
              if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l / r;
              } else {
                final res = runtime.vmApplyBinary(l, '/', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.intDiv:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && r != 0 && !checkPrimExt) {
                regs[dst] = l ~/ r;
              } else {
                final res = runtime.vmApplyBinary(l, '~/', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.mod:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && r != 0 && !checkPrimExt) {
                regs[dst] = l % r;
              } else if (l is num && r is num && r != 0 && !checkPrimExt) {
                regs[dst] = l % r;
              } else {
                final res = runtime.vmApplyBinary(l, '%', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.lt:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l < r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l < r;
              } else {
                final res = runtime.vmApplyBinary(l, '<', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.le:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l <= r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l <= r;
              } else {
                final res = runtime.vmApplyBinary(l, '<=', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.gt:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l > r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l > r;
              } else {
                final res = runtime.vmApplyBinary(l, '>', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.ge:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l >= r;
              } else if (l is num && r is num && !checkPrimExt) {
                regs[dst] = l >= r;
              } else {
                final res = runtime.vmApplyBinary(l, '>=', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.eq:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l == r;
              } else if (l is String && r is String && !checkExt) {
                regs[dst] = l == r;
              } else if (l is bool && r is bool && !checkPrimExt) {
                regs[dst] = l == r;
              } else {
                final res = runtime.vmApplyBinary(l, '==', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.ne:
              final l = regs[a];
              final r = regs[b];
              if (l is int && r is int && !checkPrimExt) {
                regs[dst] = l != r;
              } else if (l is String && r is String && !checkExt) {
                regs[dst] = l != r;
              } else if (l is bool && r is bool && !checkPrimExt) {
                regs[dst] = l != r;
              } else {
                final res = runtime.vmApplyBinary(l, '!=', r, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.neg:
              final v = regs[a];
              if (v is num && !checkPrimExt) {
                regs[dst] = -v;
              } else {
                final res = runtime.vmApplyUnary('-', v, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.not:
              regs[dst] = !runtime.vmExpectBool(regs[a], spans[spanIdx]);

            case QudsFnOp.bitNot:
              final res = runtime.vmApplyUnary('~', regs[a], spans[spanIdx]);
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.binaryFallback:
              final (rReg, opStr) = constants[b] as (int, String);
              final res = runtime.vmApplyBinary(
                  regs[a], opStr, regs[rReg], spans[spanIdx]);
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.expectBool:
              runtime.vmExpectBool(regs[dst], spans[spanIdx]);

            case QudsFnOp.jump:
              pc = a;

            case QudsFnOp.jumpBack:
              pc = a;
              if (runtime.vmAddStepsNeedsYield(b, spans[spanIdx])) {
                return _resumeAfterVoid(
                  Future<void>.delayed(Duration.zero),
                  compiled,
                  regs,
                  outerSlots,
                  runtime,
                  pc,
                );
              }

            case QudsFnOp.jumpIfFalse:
              final v = regs[dst];
              if (v is bool) {
                if (!v) pc = a;
              } else if (!runtime.vmExpectBool(v, spans[spanIdx])) {
                pc = a;
              }

            case QudsFnOp.jumpIfTrue:
              final v = regs[dst];
              if (v is bool) {
                if (v) pc = a;
              } else if (runtime.vmExpectBool(v, spans[spanIdx])) {
                pc = a;
              }

            case QudsFnOp.jumpIfPresent:
              final v = regs[dst];
              if (v != null && v is! QudsMissing) pc = a;

            case QudsFnOp.makeList:
              final List<Object?> out;
              if (b == 0) {
                out = <Object?>[];
              } else if (b == 1) {
                out = <Object?>[regs[a]];
              } else if (b == 2) {
                out = <Object?>[regs[a], regs[a + 1]];
              } else if (b == 3) {
                out = <Object?>[regs[a], regs[a + 1], regs[a + 2]];
              } else {
                out = List<Object?>.filled(b, null, growable: true);
                for (var i = 0; i < b; i++) {
                  out[i] = regs[a + i];
                }
              }
              runtime.vmCheckCollectionSize(b, spans[spanIdx]);
              regs[dst] = out;

            case QudsFnOp.makeSet:
              final out = <Object?>{};
              for (var i = 0; i < b; i++) {
                out.add(regs[a + i]);
              }
              runtime.vmCheckCollectionSize(out.length, spans[spanIdx]);
              regs[dst] = out;

            case QudsFnOp.makeMap:
              final out = <Object?, Object?>{};
              for (var i = 0; i < b; i++) {
                out[regs[a + i * 2]] = regs[a + i * 2 + 1];
              }
              runtime.vmCheckCollectionSize(out.length, spans[spanIdx]);
              regs[dst] = out;

            case QudsFnOp.makeMapConstKeys:
              final spec = constants[a] as _FnMapConstKeysSpec;
              final keys = spec.keys;
              final base = spec.valStartReg;
              final out = <Object?, Object?>{};
              for (var i = 0; i < b; i++) {
                out[keys[i]] = regs[base + i];
              }
              runtime.vmCheckCollectionSize(out.length, spans[spanIdx]);
              regs[dst] = out;

            case QudsFnOp.makeString2:
              final v0 = regs[a];
              final v1 = regs[b];
              if (v0 is String && v1 is int) {
                final out = '$v0$v1';
                runtime.vmCheckStringLength(out.length, spans[spanIdx]);
                regs[dst] = out;
              } else if (v0 is String && v1 is String) {
                final out = '$v0$v1';
                runtime.vmCheckStringLength(out.length, spans[spanIdx]);
                regs[dst] = out;
              } else if ((v0 is String ||
                      v0 is num ||
                      v0 is bool ||
                      v0 == null) &&
                  (v1 is String || v1 is num || v1 is bool || v1 == null)) {
                final out = '$v0$v1';
                runtime.vmCheckStringLength(out.length, spans[spanIdx]);
                regs[dst] = out;
              } else {
                final s0 = runtime.formatValueForOutput(v0, spans[spanIdx]);
                final s1 = runtime.formatValueForOutput(v1, spans[spanIdx]);
                if (s0 is Future<String> || s1 is Future<String>) {
                  return _resumeString2(s0, s1, dst, spans[spanIdx], compiled,
                      regs, outerSlots, runtime, pc);
                }
                final out = '$s0$s1';
                runtime.vmCheckStringLength(out.length, spans[spanIdx]);
                regs[dst] = out;
              }

            case QudsFnOp.makeString3:
              final v0 = regs[a];
              final v1 = regs[a + 1];
              final v2 = regs[a + 2];
              if ((v0 is String || v0 is num || v0 is bool || v0 == null) &&
                  (v1 is String || v1 is num || v1 is bool || v1 == null) &&
                  (v2 is String || v2 is num || v2 is bool || v2 == null)) {
                final out = '$v0$v1$v2';
                runtime.vmCheckStringLength(out.length, spans[spanIdx]);
                regs[dst] = out;
              } else {
                final res = _formatStringN(regs, a, 3, spans[spanIdx], runtime);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.makeStringN:
              final res = _formatStringN(regs, a, b, spans[spanIdx], runtime);
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.getIndex:
              final c = regs[a];
              final idx = regs[b];
              if (c is QudsTypedBuffer && idx is int && !checkExt) {
                regs[dst] = c.getAt(idx, spans[spanIdx]);
              } else if (c is Map && !checkExt) {
                regs[dst] = c[idx];
              } else if (c is List && idx is int && !checkExt) {
                final realIdx = idx < 0 ? c.length + idx : idx;
                if (realIdx < 0 || realIdx >= c.length) {
                  throw QudsRuntimeException(
                    'Index $idx out of range for list of length ${c.length}.',
                    spans[spanIdx],
                  );
                }
                regs[dst] = c[realIdx];
              } else {
                final res = runtime.vmEvalIndexRead(c, idx, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.setIndex:
              final obj = regs[dst];
              final idx = regs[a];
              final val = regs[b];
              if (obj is QudsTypedBuffer && idx is int) {
                obj.setAt(idx, val, spans[spanIdx]);
              } else if ((obj is List && idx is int) || obj is Map) {
                runtime.vmAssignIndexSync(obj, idx, val, spans[spanIdx]);
              } else {
                return _resumeAfterVoid(
                  runtime.vmExecIndexAssign(obj, idx, '=', val, spans[spanIdx]),
                  compiled,
                  regs,
                  outerSlots,
                  runtime,
                  pc,
                );
              }

            case QudsFnOp.getLength:
              final obj = regs[a];
              if (obj is QudsTypedBuffer) {
                regs[dst] = obj.length;
              } else if (obj is String) {
                regs[dst] = obj.length;
              } else if (obj is List) {
                regs[dst] = obj.length;
              } else if (obj is Map) {
                regs[dst] = obj.length;
              } else if (obj is Set) {
                regs[dst] = obj.length;
              } else {
                final res = runtime.vmEvalMemberRead(
                    obj, 'length', false, spans[spanIdx]);
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.getMember:
              final spec = constants[b] as _FnMemberSpec;
              final recv = regs[a];
              if (recv is QudsInstance) {
                if (identical(spec.cachedClass, recv.qudsClass)) {
                  if (spec.cachedPlainField &&
                      recv.fields.containsKey(spec.name)) {
                    icHits++;
                    regs[dst] = recv.fields[spec.name];
                    continue;
                  }
                } else {
                  icMisses++;
                  final canFast =
                      runtime.vmCanFastReadField(recv.qudsClass, spec.name);
                  spec.cachedClass = recv.qudsClass;
                  spec.cachedPlainField = canFast;
                  spec.cachedMutableField = canFast &&
                      runtime.vmCanFastWriteField(recv.qudsClass, spec.name);
                  if (canFast && recv.fields.containsKey(spec.name)) {
                    regs[dst] = recv.fields[spec.name];
                    continue;
                  }
                }
              }
              final res = runtime.vmEvalMemberRead(
                  recv, spec.name, spec.nullAware, spans[spanIdx]);
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.setMember:
              final rawConst = constants[b];
              final spec = rawConst is _FnMemberSpec ? rawConst : null;
              final propName = spec?.name ?? rawConst as String;
              final recv = regs[dst];
              if (spec != null &&
                  recv is QudsInstance &&
                  runtime.allowMutation &&
                  !runtime.vmHasReactiveState) {
                if (identical(spec.cachedClass, recv.qudsClass)) {
                  if (spec.cachedMutableField) {
                    icHits++;
                    recv.fields[propName] = regs[a];
                    continue;
                  }
                } else {
                  icMisses++;
                  final canWrite =
                      runtime.vmCanFastWriteField(recv.qudsClass, propName);
                  spec.cachedClass = recv.qudsClass;
                  spec.cachedPlainField =
                      runtime.vmCanFastReadField(recv.qudsClass, propName);
                  spec.cachedMutableField = canWrite;
                  if (canWrite) {
                    recv.fields[propName] = regs[a];
                    continue;
                  }
                }
              }
              final fut = runtime.vmExecMemberAssign(
                recv,
                propName,
                '=',
                regs[a],
                runtime.globalEnv,
                spans[spanIdx],
              );
              return _resumeAfterVoid(
                  fut, compiled, regs, outerSlots, runtime, pc);

            case QudsFnOp.resultUnwrap:
              final recv = regs[a];
              if (recv is QudsResult) {
                regs[dst] = recv.unwrap();
              } else {
                final res = runtime.vmInvokeMemberCall(
                  recv,
                  'unwrap',
                  false,
                  const <Object?>[],
                  const <String, Object?>{},
                  spans[spanIdx],
                );
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.listAdd:
              final recv = regs[a];
              if (recv is List) {
                recv.add(regs[b]);
                runtime.vmCheckCollectionSize(recv.length, spans[spanIdx]);
                regs[dst] = null;
              } else {
                final res = runtime.vmInvokeMemberCall(
                  recv,
                  'add',
                  false,
                  <Object?>[regs[b]],
                  const <String, Object?>{},
                  spans[spanIdx],
                );
                if (res is Future<Object?>) {
                  return _resumeAssign(
                      res, dst, compiled, regs, outerSlots, runtime, pc);
                }
                regs[dst] = res;
              }

            case QudsFnOp.call0:
              final callee = regs[a];
              final FutureOr<Object?> res;
              if (callee is QudsNativeFunction && callee.isSync) {
                res = runtime.vmInvokeSyncNative(
                    callee, const <Object?>[], spans[spanIdx]);
              } else {
                res = runtime.vmInvokeCallable(callee, const <Object?>[],
                    const <String, Object?>{}, spans[spanIdx]);
              }
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.call1:
              final callee = regs[a];
              final FutureOr<Object?> res;
              if (callee is QudsNativeFunction && callee.isSync) {
                arg1[0] = regs[b];
                res = runtime.vmInvokeSyncNative(callee, arg1, spans[spanIdx]);
                arg1[0] = null;
              } else {
                res = runtime.vmInvokeCallable(callee, <Object?>[regs[b]],
                    const <String, Object?>{}, spans[spanIdx]);
              }
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.call2:
              final callee = regs[a];
              final FutureOr<Object?> res;
              if (callee is QudsNativeFunction && callee.isSync) {
                arg2[0] = regs[b];
                arg2[1] = regs[b + 1];
                res = runtime.vmInvokeSyncNative(callee, arg2, spans[spanIdx]);
                arg2[0] = null;
                arg2[1] = null;
              } else {
                res = runtime.vmInvokeCallable(
                    callee,
                    <Object?>[regs[b], regs[b + 1]],
                    const <String, Object?>{},
                    spans[spanIdx]);
              }
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.callN:
              final spec = constants[b] as _FnCallNSpec;
              final pos = List<Object?>.generate(
                  spec.argc, (i) => regs[spec.startReg + i],
                  growable: false);
              final callee = regs[a];
              final FutureOr<Object?> res;
              if (callee is QudsNativeFunction && callee.isSync) {
                res = runtime.vmInvokeSyncNative(callee, pos, spans[spanIdx]);
              } else {
                res = runtime.vmInvokeCallable(
                    callee, pos, const <String, Object?>{}, spans[spanIdx]);
              }
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.callMember0:
              final spec = constants[b] as _FnMemberCallSpec;
              final recv = regs[a];
              if (recv is QudsResult && spec.name == 'unwrap') {
                if (recv.isOk) {
                  regs[dst] = recv.value;
                  continue;
                }
              }
              final res = runtime.vmInvokeMemberCall(
                recv,
                spec.name,
                spec.nullAware,
                const <Object?>[],
                const <String, Object?>{},
                spans[spanIdx],
              );
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.callMember1:
              final spec = constants[b] as _FnMemberCallSpec;
              final res = runtime.vmInvokeMemberCall(
                regs[a],
                spec.name,
                spec.nullAware,
                <Object?>[regs[spec.startReg]],
                const <String, Object?>{},
                spans[spanIdx],
              );
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.callMemberN:
              final spec = constants[b] as _FnMemberCallSpec;
              final pos = List<Object?>.generate(
                  spec.argc, (i) => regs[spec.startReg + i],
                  growable: false);
              final res = runtime.vmInvokeMemberCall(
                regs[a],
                spec.name,
                spec.nullAware,
                pos,
                const <String, Object?>{},
                spans[spanIdx],
              );
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.callNamed:
              final spec = constants[b] as _FnNamedCallSpec;
              final pos = spec.posCount == 0
                  ? const <Object?>[]
                  : List<Object?>.generate(
                      spec.posCount,
                      (i) => regs[spec.startReg + i],
                      growable: false,
                    );
              final named = <String, Object?>{};
              final namedBase = spec.startReg + spec.posCount;
              for (var i = 0; i < spec.namedKeys.length; i++) {
                named[spec.namedKeys[i]] = regs[namedBase + i];
              }
              final FutureOr<Object?> res;
              if (spec.memberName != null) {
                res = runtime.vmInvokeMemberCall(
                  regs[a],
                  spec.memberName!,
                  spec.nullAware,
                  pos,
                  named,
                  spans[spanIdx],
                );
              } else {
                res = runtime.vmInvokeCallable(
                  regs[a],
                  pos,
                  named,
                  spans[spanIdx],
                );
              }
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.toList:
              regs[dst] = runtime.vmToListSync(regs[a], spans[spanIdx]);

            case QudsFnOp.typeTest:
              final spec = constants[b] as _FnTypeTestSpec;
              regs[dst] = runtime.vmApplyTypeTest(
                  regs[a], spec.operator, spec.type, spans[spanIdx]);

            case QudsFnOp.convert:
              final spec = constants[b] as _FnConvertSpec;
              final res = runtime.vmApplyConversion(
                  regs[a], spec.type, spec.safe, spans[spanIdx]);
              if (res is Future<Object?>) {
                return _resumeAssign(
                    res, dst, compiled, regs, outerSlots, runtime, pc);
              }
              regs[dst] = res;

            case QudsFnOp.throwErr:
              throw QudsThrownValue(
                regs[dst],
                spans[spanIdx],
                runtime.stackFrames,
              );

            case QudsFnOp.rethrowErr:
              final raw = regs[dst];
              if (raw is _FnPendingThrow) {
                throw raw.error;
              }
              final unwrapped = raw is QudsSlot ? raw.value : raw;
              throw QudsThrownValue(
                unwrapped,
                spans[spanIdx],
                runtime.stackFrames,
              );

            case QudsFnOp.boxLocal:
              final name = constants[a] as String;
              regs[dst] = QudsSlot(
                name: name,
                value: regs[dst],
                mutable: b != 0,
              );

            case QudsFnOp.loadBoxed:
              final slot = regs[a] as QudsSlot;
              regs[dst] = slot.value;

            case QudsFnOp.storeBoxed:
              final slot = regs[a] as QudsSlot;
              slot.value = regs[dst];

            case QudsFnOp.makeClosure:
              final spec = constants[a] as _FnClosureSpec;
              final parentEnv = regs[compiled.numRegs] as QudsEnvironment;
              final closureEnv = QudsEnvironment(parent: parentEnv);
              for (var i = 0; i < spec.captureNames.length; i++) {
                final cell = regs[spec.captureIndices[i]] as QudsSlot;
                closureEnv.attachSlot(spec.captureNames[i], cell);
              }
              regs[dst] = QudsUserFunction(
                name: spec.name,
                parameters: spec.parameters,
                body: spec.body,
                expressionBody: spec.expressionBody,
                closure: closureEnv,
                span: spec.span,
              );

            case QudsFnOp.getThisField:
              regs[dst] = recvFields![constants[a] as String];

            case QudsFnOp.setThisField:
              recvFields![constants[a] as String] = regs[dst];

            case QudsFnOp.loadThis:
              regs[dst] = receiver;

            case QudsFnOp.matchTable:
              final spec = constants[a] as QudsFnMatchTableSpec;
              final key = regs[dst];
              pc = spec.targets[key] ?? spec.defaultPc;
          }
        }
        return null;
      } catch (err) {
        final handlerPc =
            _dispatchException(compiled, pc - 4, err, regs, runtime);
        if (handlerPc < 0) rethrow;
        pc = handlerPc;
      }
    }
  }

  static FutureOr<Object?> _formatStringN(
    List<Object?> regs,
    int start,
    int count,
    SourceSpan span,
    QudsEvaluator runtime,
  ) {
    final buf = StringBuffer();
    for (var i = 0; i < count; i++) {
      final v = regs[start + i];
      if (v is String || v is num || v is bool || v == null) {
        buf.write(v);
        runtime.vmCheckStringLength(buf.length, span);
      } else {
        final f = runtime.formatValueForOutput(v, span);
        if (f is Future<String>) {
          return _formatStringNAsync(
              buf, f, regs, start, i + 1, count, span, runtime);
        }
        buf.write(f);
        runtime.vmCheckStringLength(buf.length, span);
      }
    }
    return buf.toString();
  }

  static Future<String> _formatStringNAsync(
    StringBuffer buf,
    Future<String> pending,
    List<Object?> regs,
    int start,
    int nextIdx,
    int count,
    SourceSpan span,
    QudsEvaluator runtime,
  ) async {
    buf.write(await pending);
    runtime.vmCheckStringLength(buf.length, span);
    for (var i = nextIdx; i < count; i++) {
      final f = runtime.formatValueForOutput(regs[start + i], span);
      buf.write(f is Future<String> ? await f : f);
      runtime.vmCheckStringLength(buf.length, span);
    }
    return buf.toString();
  }

  static Future<Object?> _resumeString2(
    FutureOr<String> s0,
    FutureOr<String> s1,
    int dst,
    SourceSpan span,
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int pc,
  ) async {
    var nextPc = pc;
    try {
      final a = s0 is Future<String> ? await s0 : s0;
      final b = s1 is Future<String> ? await s1 : s1;
      final out = '$a$b';
      runtime.vmCheckStringLength(out.length, span);
      regs[dst] = out;
    } catch (err) {
      final handlerPc =
          _dispatchException(compiled, pc - 4, err, regs, runtime);
      if (handlerPc < 0) rethrow;
      nextPc = handlerPc;
    }
    final next = _runSync(compiled, regs, outerSlots, runtime, nextPc);
    return next is Future<Object?> ? await next : next;
  }

  static Future<Object?> _resumeAssign(
    Future<Object?> pending,
    int dst,
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int pc,
  ) async {
    var nextPc = pc;
    try {
      regs[dst] = await pending;
    } catch (err) {
      final handlerPc =
          _dispatchException(compiled, pc - 4, err, regs, runtime);
      if (handlerPc < 0) rethrow;
      nextPc = handlerPc;
    }
    final next = _runSync(compiled, regs, outerSlots, runtime, nextPc);
    return next is Future<Object?> ? await next : next;
  }

  static Future<Object?> _resumeAfterVoid(
    Future<void> pending,
    QudsCompiledUserFn compiled,
    List<Object?> regs,
    List<QudsSlot?> outerSlots,
    QudsEvaluator runtime,
    int pc,
  ) async {
    var nextPc = pc;
    try {
      await pending;
    } catch (err) {
      final handlerPc =
          _dispatchException(compiled, pc - 4, err, regs, runtime);
      if (handlerPc < 0) rethrow;
      nextPc = handlerPc;
    }
    final next = _runSync(compiled, regs, outerSlots, runtime, nextPc);
    return next is Future<Object?> ? await next : next;
  }
}
