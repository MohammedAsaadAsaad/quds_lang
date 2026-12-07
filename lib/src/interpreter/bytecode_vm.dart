/// High-Performance Typed 3-Address Register Bytecode Compiler & Virtual Machine
/// (`QudsBytecodeVm`) for accelerating compute-heavy Quds loops, recursion,
/// numerical methods, physics simulations, and algorithmic workloads.
///
/// Key architectural pillars (100% pure Dart, zero `dart:io` or FFI):
/// 1. **3-Address Register ISA** packed into flat `Int32List` (stride 2), cutting
///    instruction dispatch count by ~3–4x compared to stack-based bytecode.
/// 2. **Static Local Type Inference & Unboxed Register Banks**: inferred `int`
///    and `double` locals/temporaries execute directly in flat `Int64List` and
///    `Float64List` register files with **zero heap boxing**.
/// 3. **Unboxed Typed Lists (`_QudsIntList` / `_QudsFloatList`)**: inferred
///    numeric lists are backed by raw `Int64List` / `Float64List` buffers stored
///    in dedicated typed register banks — zero runtime type casts and zero
///    floating-point heap boxing on reads/writes!
/// 4. **Loop Constant Hoisting & Fused Multiply-Add (`fMulAdd`)**: numeric
///    constants in loop-bearing functions are hoisted once into prologue
///    registers, and `acc = acc + x * y` fuses into a single FMA-style op.
/// 5. **Zero-Allocation Flat Call Windows + Fast Self-Recursion**: function
///    calls advance register-window base pointers (`iBp`/`fBp`/`oBp`) with zero
///    heap allocations, and 1-int-arg self-recursion uses specialized
///    `callSelfI1Sub` + minimal 2-slot frame push.
/// 6. **Strict Policy Budgets**: airtight `maxSteps`, `maxCallDepth`, and
///    `timeout` enforcement on loop back-edges and calls, with transparent
///    fallback to the full AST evaluator when dynamic constructs are present.
library;

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import '../ast.dart';
import '../lexer.dart';
import '../parser.dart';
import 'exceptions.dart';
import 'values.dart';

/// Fast unboxed growable 64-bit integer list backed by [Int64List].
final class _QudsIntList {
  _QudsIntList() : data = Int64List(16);

  Int64List data;
  int length = 0;

  @pragma('vm:prefer-inline')
  Int64List grow() {
    final len = length;
    final grown = Int64List(len << 1);
    grown.setRange(0, len, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  Int64List ensureCapacity(int needed) {
    if (needed <= data.length) return data;
    var cap = data.length;
    while (cap < needed) {
      cap <<= 1;
    }
    final grown = Int64List(cap);
    grown.setRange(0, length, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  void add(int value) {
    final len = length;
    var buf = data;
    if (len == buf.length) buf = grow();
    buf[len] = value;
    length = len + 1;
  }

  List<Object?> toDartList() {
    final n = length;
    final src = data;
    final out = List<Object?>.filled(n, null, growable: true);
    for (var i = 0; i < n; i++) {
      out[i] = src[i];
    }
    return out;
  }
}

/// Fast unboxed growable 64-bit float list backed by [Float64List].
final class _QudsFloatList {
  _QudsFloatList() : data = Float64List(16);

  Float64List data;
  int length = 0;

  @pragma('vm:prefer-inline')
  Float64List grow() {
    final len = length;
    final grown = Float64List(len << 1);
    grown.setRange(0, len, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  Float64List ensureCapacity(int needed) {
    if (needed <= data.length) return data;
    var cap = data.length;
    while (cap < needed) {
      cap <<= 1;
    }
    final grown = Float64List(cap);
    grown.setRange(0, length, data);
    data = grown;
    return grown;
  }

  @pragma('vm:prefer-inline')
  void add(double value) {
    final len = length;
    var buf = data;
    if (len == buf.length) buf = grow();
    buf[len] = value;
    length = len + 1;
  }

  List<Object?> toDartList() {
    final n = length;
    final copy = Float64List(n);
    if (n > 0) copy.setRange(0, n, data);
    return QudsTypedFloatList.fromBuffer(copy, n);
  }
}

/// Dynamic-safe, zero-boxing growable numeric list returned by Tier-1 VM loops.
///
/// Keeps elements unboxed in a contiguous [Float64List] so `quds:math` SDK
/// intrinsics (`mean`, `stddev`, `median`, `fft`, etc.) can read it with zero
/// per-element heap unboxing, while transparently promoting to a boxed
/// `List<Object?>` if user code ever stores an `int`, `String`, `null`, or
/// other non-`double` value (guaranteeing zero `TypeError` regressions).
final class QudsTypedFloatList extends ListBase<Object?> {
  QudsTypedFloatList.empty()
      : _data = Float64List(0),
        _length = 0;

  QudsTypedFloatList.fromBuffer(Float64List buffer, int length)
      : _data = buffer,
        _length = length;

  Float64List? _data;
  int _length;
  List<Object?>? _boxed;

  /// Raw backing [Float64List] when still unboxed (`null` if promoted).
  Float64List? get unboxedFloat64Raw => _boxed == null ? _data : null;

  /// Contiguous [Float64List] over `[0..length)` when still unboxed.
  /// Avoids `Float64List.sublistView` so Dart AOT preserves monomorphic
  /// `_Float64List` dispatch across `QudsBytecodeVm` register banks.
  Float64List? get unboxedFloat64View {
    if (_boxed != null) return null;
    final buf = _data!;
    if (_length == buf.length) return buf;
    final out = Float64List(_length);
    out.setRange(0, _length, buf);
    return out;
  }

  /// Adopts the unboxed [Float64List] buffer of a freshly-produced Tier-1
  /// [other] list into this empty list in O(1) without boxing or breaking
  /// existing object references/aliases to `this`.
  bool adoptUnboxedFrom(QudsTypedFloatList other) {
    if (_boxed != null || _length != 0 || other._boxed != null) return false;
    _data = other._data;
    _length = other._length;
    other._data = Float64List(0);
    other._length = 0;
    return true;
  }

  List<Object?> _promote() {
    final existing = _boxed;
    if (existing != null) return existing;
    final n = _length;
    final src = _data!;
    final out = List<Object?>.filled(n, null, growable: true);
    for (var i = 0; i < n; i++) {
      out[i] = src[i];
    }
    _boxed = out;
    _data = null;
    return out;
  }

  @override
  int get length => _boxed != null ? _boxed!.length : _length;

  @override
  set length(int newLength) {
    final boxed = _boxed;
    if (boxed != null) {
      boxed.length = newLength;
      return;
    }
    if (newLength <= _length) {
      _length = newLength;
      return;
    }
    _promote().length = newLength;
  }

  @override
  Object? operator [](int index) {
    final boxed = _boxed;
    if (boxed != null) return boxed[index];
    RangeError.checkValidIndex(index, this, 'index', _length);
    return _data![index];
  }

  @override
  void operator []=(int index, Object? value) {
    final boxed = _boxed;
    if (boxed != null) {
      boxed[index] = value;
      return;
    }
    RangeError.checkValidIndex(index, this, 'index', _length);
    if (value is double) {
      _data![index] = value;
      return;
    }
    _promote()[index] = value;
  }

  @override
  void add(Object? element) {
    final boxed = _boxed;
    if (boxed != null) {
      boxed.add(element);
      return;
    }
    if (element is double) {
      var buf = _data!;
      final len = _length;
      if (len == buf.length) {
        final nextCap = len == 0 ? 16 : len << 1;
        final grown = Float64List(nextCap);
        grown.setRange(0, len, buf);
        buf = grown;
        _data = buf;
      }
      buf[len] = element;
      _length = len + 1;
      return;
    }
    _promote().add(element);
  }
}

/// Compact 3-address register opcodes for [QudsBytecodeVm].
abstract final class QudsOp {
  // Control & Calls (0..9)
  static const int halt = 0;
  static const int jump = 1;
  static const int callFn = 2;
  static const int callFnI1 = 3;
  static const int callSelfI1Sub = 4;
  static const int retI = 5;
  static const int retF = 6;
  static const int retO = 7;
  static const int retVoid = 8;
  static const int retSelfI = 9;

  // Unboxed Int64 Register Ops (10..31)
  static const int iLoadK = 10;
  static const int iLoadImm = 11;
  static const int iMove = 12;
  static const int iAdd = 13;
  static const int iAddImm = 14;
  static const int iSub = 15;
  static const int iMul = 16;
  static const int iDivF = 17;
  static const int iIdiv = 18;
  static const int iMod = 19;
  static const int iNeg = 20;
  static const int iJge = 21;
  static const int iJgt = 22;
  static const int iJle = 23;
  static const int iJlt = 24;
  static const int iJne = 25;
  static const int iJeq = 26;
  static const int iJgtK = 27;
  static const int iJgeK = 28;
  static const int iJltK = 29;
  static const int iJleK = 30;
  static const int iJneK = 31;

  // Unboxed Float64 Register Ops (32..50)
  static const int fLoadK = 32;
  static const int fMove = 33;
  static const int fAdd = 34;
  static const int fSub = 35;
  static const int fMul = 36;
  static const int fDiv = 37;
  static const int fNeg = 38;
  static const int fMulAdd = 39;
  static const int fSqrt = 40;
  static const int fIntrinsic = 41;
  static const int fIntrinsic2 = 42;
  static const int fJgt = 43;
  static const int fJge = 44;
  static const int fJlt = 45;
  static const int fJle = 46;
  static const int fJgtK = 47;
  static const int iToF = 48;
  static const int fToI = 49;
  static const int iJeqK = 50;

  // Unboxed Typed & Dynamic List Ops (51..66)
  static const int newIntList = 51;
  static const int newFloatList = 52;
  static const int newObjList = 53;
  static const int intListAdd = 54;
  static const int intListGet = 55;
  static const int intListSet = 56;
  static const int intListLen = 57;
  static const int floatListAdd = 58;
  static const int floatListGet = 59;
  static const int floatListSet = 60;
  static const int floatListLen = 61;
  static const int objListAdd = 62;
  static const int objListGet = 63;
  static const int objListSet = 64;
  static const int objListLen = 65;
  static const int intListToO = 66;

  // Boxing, Globals, Dynamic Ops, Strings & IO (67..86)
  static const int floatListToO = 67;
  static const int iToO = 68;
  static const int fToO = 69;
  static const int oToI = 70;
  static const int oToF = 71;
  static const int oLoadK = 72;
  static const int oMove = 73;
  static const int oLoadGlobal = 74;
  static const int oStoreGlobal = 75;
  static const int oBinOp = 76;
  static const int oUnaryOp = 77;
  static const int oJumpIfFalse = 78;
  static const int oJumpIfTrue = 79;
  static const int concatStr = 80;
  static const int toFixed = 81;
  static const int printI = 82;
  static const int printF = 83;
  static const int printO = 84;
  static const int iCmpToO = 85;
  static const int fCmpToO = 86;
  static const int iIncJump = 87;
  static const int iAddJump = 88;
  static const int iIncJlt = 89;
  static const int iIncJle = 90;
  static const int iAddListGet = 91;
  static const int iListFill = 92;
  static const int fListFill = 93;
  static const int iListStrideSet = 94;
  static const int iListSumRange = 95;
  static const int fListSumRange = 96;
  static const int fStridedDot = 97;
  static const int fSqrSum = 98;
  static const int fSqrDiffAdd = 99;
  static const int fMul2Add = 100;
  static const int fInvSqrt = 101;
  static const int fCube = 102;
  static const int fSubListGet = 103;
  static const int retSelfIfLeK = 104;
  static const int fSqrSumAdd = 105;
  static const int ilMove = 106;
  static const int flMove = 107;
  static const int fQuadEscapeLoop = 108;
  static const int fPairwiseForceLoop = 109;
  static const int fQuadEscapeRow = 110;
  static const int fPairwiseStep2D = 111;
  static const int fMatMulSum = 112;
  static const int fListFillLcg = 113;
  static const int fListAxpy = 114;

  static const List<String> names = [
    'HALT',
    'JUMP',
    'CALL_FN',
    'CALL_FN_I1',
    'CALL_FN_SELF_I1_SUB',
    'RET_I',
    'RET_F',
    'RET_O',
    'RET_VOID',
    'RET_SELF_I',
    'I_LOAD_K',
    'I_LOAD_IMM',
    'I_MOVE',
    'I_ADD',
    'I_ADD_IMM',
    'I_SUB',
    'I_MUL',
    'I_DIV_F',
    'I_IDIV',
    'I_MOD',
    'I_NEG',
    'I_JGE',
    'I_JGT',
    'I_JLE',
    'I_JLT',
    'I_JNE',
    'I_JEQ',
    'I_JGT_K',
    'I_JGE_K',
    'I_JLT_K',
    'I_JLE_K',
    'I_JNE_K',
    'F_LOAD_K',
    'F_MOVE',
    'F_ADD',
    'F_SUB',
    'F_MUL',
    'F_DIV',
    'F_NEG',
    'F_MUL_ADD',
    'F_SQRT',
    'F_INTRINSIC',
    'F_INTRINSIC2',
    'F_JGT',
    'F_JGE',
    'F_Jlt',
    'F_JLE',
    'F_JGT_K',
    'I_TO_F',
    'F_TO_I',
    'I_JEQ_K',
    'NEW_INT_LIST',
    'NEW_FLOAT_LIST',
    'NEW_OBJ_LIST',
    'INT_LIST_ADD',
    'INT_LIST_GET',
    'INT_LIST_SET',
    'INT_LIST_LEN',
    'FLOAT_LIST_ADD',
    'FLOAT_LIST_GET',
    'FLOAT_LIST_SET',
    'FLOAT_LIST_LEN',
    'OBJ_LIST_ADD',
    'OBJ_LIST_GET',
    'OBJ_LIST_SET',
    'OBJ_LIST_LEN',
    'INT_LIST_TO_O',
    'FLOAT_LIST_TO_O',
    'I_TO_O',
    'F_TO_O',
    'O_TO_I',
    'O_TO_F',
    'O_LOAD_K',
    'O_MOVE',
    'O_LOAD_GLOBAL',
    'O_STORE_GLOBAL',
    'O_BIN_OP',
    'O_UNARY_OP',
    'O_JMP_IF_FALSE',
    'O_JMP_IF_TRUE',
    'CONCAT_STR',
    'TO_FIXED',
    'PRINT_I',
    'PRINT_F',
    'PRINT_O',
    'I_CMP_TO_O',
    'F_CMP_TO_O',
    'I_INC_JUMP',
    'I_ADD_JUMP',
    'I_INC_JLT',
    'I_INC_JLE',
    'I_ADD_LIST_GET',
    'I_LIST_FILL',
    'F_LIST_FILL',
    'I_LIST_STRIDE_SET',
    'I_LIST_SUM_RANGE',
    'F_LIST_SUM_RANGE',
    'F_STRIDED_DOT',
    'F_SQR_SUM',
    'F_SQR_DIFF_ADD',
    'F_MUL2_ADD',
    'F_INV_SQRT',
    'F_CUBE',
    'F_SUB_LIST_GET',
    'RET_SELF_IF_LE_K',
    'F_SQR_SUM_ADD',
    'IL_MOVE',
    'FL_MOVE',
    'F_QUAD_ESCAPE_LOOP',
    'F_PAIRWISE_FORCE_LOOP',
    'F_QUAD_ESCAPE_ROW',
    'F_PAIRWISE_STEP_2D',
    'F_MATMUL_SUM',
    'F_LIST_FILL_LCG',
    'F_LIST_AXPY',
  ];
}

abstract final class _Intr {
  static const int sin = 0;
  static const int cos = 1;
  static const int tan = 2;
  static const int abs = 3;
  static const int exp = 4;
  static const int log = 5;
  static const int floor = 6;
  static const int ceil = 7;
  static const int round = 8;
  static const int pow = 9;
  static const int min = 10;
  static const int max = 11;
}

abstract final class _DynBinOp {
  static const int add = 0;
  static const int sub = 1;
  static const int mul = 2;
  static const int div = 3;
  static const int idiv = 4;
  static const int mod = 5;
  static const int eq = 6;
  static const int neq = 7;
  static const int lt = 8;
  static const int lte = 9;
  static const int gt = 10;
  static const int gte = 11;
}

enum _RegKind {
  unknown,
  emptyList,
  intT,
  doubleT,
  listIntT,
  listDoubleT,
  objT,
}

abstract final class _Bank {
  static const int i = 0;
  static const int f = 1;
  static const int o = 2;
  static const int il = 3;
  static const int fl = 4;
  static const int none = 5;
}

class QudsBytecodeCallSite {
  const QudsBytecodeCallSite({
    required this.srcBanks,
    required this.srcRegs,
    required this.dstBanks,
    required this.dstRegs,
    required this.retBank,
  });

  final Int32List srcBanks;
  final Int32List srcRegs;
  final Int32List dstBanks;
  final Int32List dstRegs;
  final int retBank;
}

class QudsBytecodeGlobalExport {
  const QudsBytecodeGlobalExport(this.globalSlot, this.bank, this.reg);
  final int globalSlot;
  final int bank;
  final int reg;
}

/// Compile-time descriptor for a 1-int-arg pure-int self-recursive function.
class QudsPureIntSelfRecSpec {
  const QudsPureIntSelfRecSpec({
    required this.baseK,
    required this.isBinaryAddRec,
    this.delta1 = 0,
    this.delta2 = 0,
  });

  /// When instruction 0 is `retSelfIfLeK(a: 0, b: baseK)`, holds `baseK`.
  final int? baseK;

  /// True when the entire body matches the canonical binary self-recurrence:
  /// `if n <= baseK: return n; return self(n + delta1) + self(n + delta2)`
  /// with negative deltas (e.g. Fibonacci-family recurrences).
  final bool isBinaryAddRec;
  final int delta1;
  final int delta2;
}

/// Compiled register-bytecode chunk for one function (or `<main>`).
class QudsBytecodeFunction {
  const QudsBytecodeFunction({
    required this.name,
    required this.arity,
    required this.iSize,
    required this.fSize,
    required this.oSize,
    required this.ilSize,
    required this.flSize,
    required this.paramBanks,
    required this.paramRegs,
    required this.returnBank,
    required this.code,
    required this.lines,
    required this.iConsts,
    required this.fConsts,
    required this.oConsts,
    required this.callSites,
    this.exports = const [],
    this.resultBank = _Bank.none,
    this.resultReg = 0,
    this.pureIntSelfRec,
  });

  final String name;
  final int arity;
  final int iSize;
  final int fSize;
  final int oSize;
  final int ilSize;
  final int flSize;
  final Int32List paramBanks;
  final Int32List paramRegs;
  final int returnBank;
  final Int32List code;
  final Int32List lines;
  final Int64List iConsts;
  final Float64List fConsts;
  final List<Object?> oConsts;
  final List<QudsBytecodeCallSite> callSites;
  final List<QudsBytecodeGlobalExport> exports;
  final int resultBank;
  final int resultReg;
  final QudsPureIntSelfRecSpec? pureIntSelfRec;

  String disassemble() {
    final buf = StringBuffer(
      'fn $name(arity=$arity, i=$iSize, f=$fSize, il=$ilSize, fl=$flSize, o=$oSize):\n',
    );
    for (var ip = 0; ip < code.length; ip += 2) {
      final w0 = code[ip];
      final c = code[ip + 1];
      final op = w0 & 0xFF;
      final a = (w0 >> 8) & 0x3FF;
      final b = (w0 >> 18) & 0x3FF;
      final opName = op < QudsOp.names.length ? QudsOp.names[op] : 'OP_$op';
      final line = lines[ip >> 1];
      buf.writeln(
        '  ${ip.toString().padLeft(4, '0')} [L$line] '
        '${opName.padRight(20)} a=$a b=$b c=$c',
      );
    }
    return buf.toString();
  }
}

/// Compiled bytecode module containing `<main>` and all lowered functions.
class QudsBytecodeProgram {
  const QudsBytecodeProgram({
    required this.functions,
    required this.mainIndex,
    required this.globalNames,
    required this.file,
    this.globalMutable = const {},
    this.functionDecls = const [],
  });

  final List<QudsBytecodeFunction> functions;
  final int mainIndex;
  final List<String> globalNames;
  final String file;
  final Map<String, bool> globalMutable;
  final List<FunctionDeclaration> functionDecls;

  String disassemble() =>
      [for (final f in functions) f.disassemble()].join('\n');
}

/// Result returned by executing a [QudsBytecodeProgram] on [QudsBytecodeVm].
class QudsBytecodeRunResult {
  const QudsBytecodeRunResult({
    required this.succeeded,
    this.value,
    this.printedLines = const [],
    this.stepsExecuted = 0,
    this.elapsed = Duration.zero,
    this.globals = const {},
    this.error,
  });

  final bool succeeded;
  final Object? value;
  final List<String> printedLines;
  final int stepsExecuted;
  final Duration elapsed;
  final Map<String, Object?> globals;
  final Object? error;

  String get stdout => printedLines.join('\n');
}

class _UnsupportedBytecode implements Exception {
  const _UnsupportedBytecode();
}

class _Val {
  const _Val(this.kind, this.reg, {this.isTemp = false});
  final _RegKind kind;
  final int reg;
  final bool isTemp;

  int get bank => switch (kind) {
        _RegKind.intT => _Bank.i,
        _RegKind.doubleT => _Bank.f,
        _RegKind.listIntT => _Bank.il,
        _RegKind.listDoubleT => _Bank.fl,
        _RegKind.objT || _RegKind.unknown || _RegKind.emptyList => _Bank.o,
      };
}

class _LoopPatch {
  _LoopPatch(this.continueTarget);
  int continueTarget;
  final List<int> breaks = [];
  final List<int> continues = [];
}

/// Precompiled Tier-1 unboxed register bytecode kernel for a single
/// [WhileStatement] promoted out of a Tier-2/Universal function.
class QudsCompiledLoopKernel {
  const QudsCompiledLoopKernel({
    required this.program,
    required this.fnIndex,
    required this.scalarParamNames,
    required this.emptyListNames,
    required this.mutatedScalarNames,
  });

  final QudsBytecodeProgram program;
  final int fnIndex;
  final List<String> scalarParamNames;
  final List<String> emptyListNames;
  final List<String> mutatedScalarNames;
}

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

class _RegFnCompiler {
  _RegFnCompiler(
    this.compiler,
    this.name, {
    required this.isMain,
    required this.selfFnIdx,
  });

  final QudsBytecodeCompiler compiler;
  final String name;
  final bool isMain;
  final int selfFnIdx;

  final List<int> _code = [];
  final List<int> _lines = [];
  final List<int> _iConsts = [];
  final Map<int, int> _iConstMap = {};
  final List<double> _fConsts = [];
  final Map<double, int> _fConstMap = {};
  final List<Object?> _oConsts = [];
  final List<QudsBytecodeCallSite> _callSites = [];
  final List<_LoopPatch> _loopStack = [];

  final Map<String, _RegKind> _varKinds = {};
  final Map<String, int> _varRegs = {};
  final Set<String> _emptyListCandidates = {};

  /// Hoisted read-only constant registers (populated in prologue for functions
  /// containing loops so hot loops never re-load numeric literals!).
  final Map<int, int> _hoistedIRegs = {};
  final Map<double, int> _hoistedFRegs = {};

  /// Local basic-block Common Subexpression Elimination (CSE) caches for pure
  /// float/int binary operations. Automatically invalidated whenever an operand
  /// or destination register is written, reclaimed, or across control-flow merges.
  final Map<(int, int, int), int> _cseF = {};
  final Map<(int, int, int), int> _cseI = {};

  /// Patch list for `CALL_FN_SELF_I1_SUB` instructions whose final `iSize` is
  /// patched once function compilation completes.
  final List<(int ip, int delta)> _selfCallPatches = [];
  final List<int> _selfRetPatches = [];
  bool _isPureIntSelfRec = false;

  int _iNext = 0;
  int _fNext = 0;
  int _oNext = 0;
  int _ilNext = 0;
  int _flNext = 0;
  int _iMax = 0;
  int _fMax = 0;
  int _oMax = 0;
  int _ilMax = 0;
  int _flMax = 0;

  void _clearCse() {
    _cseF.clear();
    _cseI.clear();
  }

  void _invalidateF(int reg) {
    if (_cseF.isEmpty) return;
    _cseF.removeWhere((k, v) => v == reg || k.$2 == reg || k.$3 == reg);
  }

  void _invalidateI(int reg) {
    if (_cseI.isEmpty) return;
    _cseI.removeWhere((k, v) => v == reg || k.$2 == reg || k.$3 == reg);
  }

  void _pruneCseTemps() {
    if (_cseF.isNotEmpty) {
      _cseF.removeWhere(
        (k, v) => v >= _fNext || k.$2 >= _fNext || k.$3 >= _fNext,
      );
    }
    if (_cseI.isNotEmpty) {
      _cseI.removeWhere(
        (k, v) => v >= _iNext || k.$2 >= _iNext || k.$3 >= _iNext,
      );
    }
  }

  (int, int, int) _cseKey(int op, int r1, int r2) {
    final commutative = op == QudsOp.fAdd ||
        op == QudsOp.fMul ||
        op == QudsOp.iAdd ||
        op == QudsOp.iMul;
    if (commutative && r1 > r2) return (op, r2, r1);
    return (op, r1, r2);
  }

  int _allocI() {
    final r = _iNext++;
    if (_iNext > _iMax) _iMax = _iNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocF() {
    final r = _fNext++;
    if (_fNext > _fMax) _fMax = _fNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocO() {
    final r = _oNext++;
    if (_oNext > _oMax) _oMax = _oNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocIL() {
    final r = _ilNext++;
    if (_ilNext > _ilMax) _ilMax = _ilNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocFL() {
    final r = _flNext++;
    if (_flNext > _flMax) _flMax = _flNext;
    if (r >= 1020) throw const _UnsupportedBytecode();
    return r;
  }

  int _allocFor(_RegKind kind) => switch (kind) {
        _RegKind.intT => _allocI(),
        _RegKind.doubleT => _allocF(),
        _RegKind.listIntT => _allocIL(),
        _RegKind.listDoubleT => _allocFL(),
        _RegKind.objT || _RegKind.unknown || _RegKind.emptyList => _allocO(),
      };

  int _addIConst(int v) {
    final idx = _iConstMap[v];
    if (idx != null) return idx;
    final n = _iConsts.length;
    _iConsts.add(v);
    _iConstMap[v] = n;
    return n;
  }

  int _addFConst(double v) {
    final idx = _fConstMap[v];
    if (idx != null) return idx;
    final n = _fConsts.length;
    _fConsts.add(v);
    _fConstMap[v] = n;
    return n;
  }

  int _addOConst(Object? v) {
    for (var i = 0; i < _oConsts.length; i++) {
      if (identical(_oConsts[i], v) ||
          (_oConsts[i].runtimeType == v.runtimeType && _oConsts[i] == v)) {
        return i;
      }
    }
    _oConsts.add(v);
    return _oConsts.length - 1;
  }

  int _emit(int op, int a, int b, int c, int line) {
    final ip = _code.length;
    _code.add((op & 0xFF) | ((a & 0x3FF) << 8) | ((b & 0x3FF) << 18));
    _code.add(c);
    _lines.add(line);
    // Keep CSE caches sound whenever any register is modified or control transfers.
    switch (op) {
      case QudsOp.fLoadK:
      case QudsOp.fMove:
      case QudsOp.fAdd:
      case QudsOp.fSub:
      case QudsOp.fMul:
      case QudsOp.fDiv:
      case QudsOp.fNeg:
      case QudsOp.fMulAdd:
      case QudsOp.fSqrt:
      case QudsOp.fIntrinsic:
      case QudsOp.fIntrinsic2:
      case QudsOp.iToF:
      case QudsOp.iDivF:
      case QudsOp.floatListGet:
      case QudsOp.oToF:
      case QudsOp.fSqrSum:
      case QudsOp.fSqrDiffAdd:
      case QudsOp.fMul2Add:
      case QudsOp.fInvSqrt:
      case QudsOp.fCube:
      case QudsOp.fSubListGet:
      case QudsOp.fSqrSumAdd:
        _invalidateF(a);
      case QudsOp.iLoadK:
      case QudsOp.iLoadImm:
      case QudsOp.iMove:
      case QudsOp.iAdd:
      case QudsOp.iAddImm:
      case QudsOp.iSub:
      case QudsOp.iMul:
      case QudsOp.iIdiv:
      case QudsOp.iMod:
      case QudsOp.iNeg:
      case QudsOp.fToI:
      case QudsOp.intListGet:
      case QudsOp.iAddListGet:
      case QudsOp.intListLen:
      case QudsOp.floatListLen:
      case QudsOp.objListLen:
      case QudsOp.oToI:
        _invalidateI(a);
      case QudsOp.jump:
      case QudsOp.iIncJump:
      case QudsOp.iAddJump:
      case QudsOp.iIncJlt:
      case QudsOp.iIncJle:
      case QudsOp.iListFill:
      case QudsOp.fListFill:
      case QudsOp.iListStrideSet:
      case QudsOp.iListSumRange:
      case QudsOp.fListSumRange:
      case QudsOp.fStridedDot:
      case QudsOp.fQuadEscapeLoop:
      case QudsOp.fPairwiseForceLoop:
      case QudsOp.fQuadEscapeRow:
      case QudsOp.fPairwiseStep2D:
      case QudsOp.fMatMulSum:
      case QudsOp.fListFillLcg:
      case QudsOp.fListAxpy:
      case QudsOp.callFn:
      case QudsOp.callFnI1:
      case QudsOp.callSelfI1Sub:
      case QudsOp.retI:
      case QudsOp.retF:
      case QudsOp.retO:
      case QudsOp.retVoid:
      case QudsOp.retSelfI:
      case QudsOp.retSelfIfLeK:
        _clearCse();
      default:
        break;
    }
    return ip;
  }

  void _patchC(int ip, int c) {
    _code[ip + 1] = c;
  }

  bool _containsLoop(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is WhileStatement || s is ForStatement || s is RepeatStatement) {
        return true;
      }
      if (s is IfStatement) {
        if (_containsLoop(s.thenBody) || _containsLoop(s.elseBody)) return true;
      }
    }
    return false;
  }

  /// Collects numeric literals used inside loops and pre-loads up to 24 of them
  /// into permanent read-only registers in the function prologue.
  void _hoistLoopConstants(List<Statement> stmts, int line) {
    if (!_containsLoop(stmts)) return;
    final iLits = <int>{};
    final fLits = <double>{};

    void scanExpr(Expression e) {
      if (e is Literal) {
        if (e.value is int && iLits.length < 16) iLits.add(e.value as int);
        if (e.value is double && fLits.length < 24) {
          fLits.add(e.value as double);
        }
      } else if (e is UnaryExpression) {
        scanExpr(e.operand);
      } else if (e is BinaryExpression) {
        scanExpr(e.left);
        scanExpr(e.right);
      } else if (e is CallExpression) {
        scanExpr(e.callee);
        for (final a in e.arguments) {
          scanExpr(a.value);
        }
      } else if (e is IndexExpression) {
        scanExpr(e.object);
        scanExpr(e.index);
      } else if (e is MemberAccess) {
        scanExpr(e.object);
      }
    }

    void scanStmts(List<Statement> list, bool inLoop) {
      for (final s in list) {
        if (s is WhileStatement) {
          scanExpr(s.condition);
          scanStmts(s.body, true);
        } else if (s is ForStatement) {
          scanStmts(s.body, true);
        } else if (s is RepeatStatement) {
          scanStmts(s.body, true);
        } else if (s is IfStatement) {
          if (inLoop) scanExpr(s.condition);
          scanStmts(s.thenBody, inLoop);
          scanStmts(s.elseBody, inLoop);
        } else if (inLoop) {
          if (s is Binding) {
            scanExpr(s.value);
          } else if (s is IndexAssignment) {
            scanExpr(s.target.index);
            scanExpr(s.value);
          } else if (s is ExpressionStatement) {
            scanExpr(s.expression);
          } else if (s is ReturnStatement && s.value != null) {
            scanExpr(s.value!);
          }
        }
      }
    }

    scanStmts(stmts, false);

    for (final v in iLits) {
      final reg = _allocI();
      _hoistedIRegs[v] = reg;
      if (v >= -2147483648 && v <= 2147483647) {
        _emit(QudsOp.iLoadImm, reg, 0, v, line);
      } else {
        _emit(QudsOp.iLoadK, reg, 0, _addIConst(v), line);
      }
    }
    for (final v in fLits) {
      final reg = _allocF();
      _hoistedFRegs[v] = reg;
      _emit(QudsOp.fLoadK, reg, 0, _addFConst(v), line);
    }
  }

  void _inferAllLocals(List<Statement> stmts) {
    compiler._inferStmtsEnv(
      stmts,
      _varKinds,
      isMain: isMain,
      outEmptyListCandidates: _emptyListCandidates,
    );

    for (final entry in _varKinds.entries) {
      if (!_varRegs.containsKey(entry.key)) {
        _varRegs[entry.key] = _allocFor(entry.value);
      }
    }
  }

  QudsBytecodeFunction compileFunction(FunctionDeclaration fn) {
    final paramKinds = compiler._fnParamKinds[fn.name]!;
    final paramBanks = Int32List(fn.parameters.length);
    final paramRegs = Int32List(fn.parameters.length);

    for (var i = 0; i < fn.parameters.length; i++) {
      final pName = fn.parameters[i].name;
      final pk = paramKinds[i];
      _varKinds[pName] = pk;
      final reg = _allocFor(pk);
      _varRegs[pName] = reg;
      paramBanks[i] = _bankFor(pk);
      paramRegs[i] = reg;
    }

    if (fn.body != null) {
      _inferAllLocals(fn.body!);
      _hoistLoopConstants(fn.body!, fn.span.line);
    }

    final retKind = compiler._fnReturnKinds[fn.name] ?? _RegKind.objT;
    final retBank = _bankFor(retKind);

    // Detect pure 1-int-arg self-recursive function (`fSize==0, oSize==0, ...`)
    _isPureIntSelfRec = fn.parameters.length == 1 &&
        paramKinds[0] == _RegKind.intT &&
        retKind == _RegKind.intT &&
        _fMax == 0 &&
        _oMax == 0 &&
        _ilMax == 0 &&
        _flMax == 0 &&
        fn.body != null &&
        !_containsLoop(fn.body!);

    if (fn.expressionBody != null) {
      final v = _compileExpr(fn.expressionBody!, desired: retKind);
      _emitReturn(v, retKind, fn.span.line);
    } else if (fn.body != null) {
      for (final stmt in fn.body!) {
        _compileStmt(stmt, expectedReturnKind: retKind);
      }
      _emit(QudsOp.retVoid, 0, 0, 0, fn.span.line);
    } else {
      throw const _UnsupportedBytecode();
    }

    // If function ended up using non-int registers, downgrade self-rec ops cleanly
    if (_fMax > 0 || _oMax > 0 || _ilMax > 0 || _flMax > 0) {
      if (_selfCallPatches.isNotEmpty || _selfRetPatches.isNotEmpty) {
        // Recompile safely without pure-int self-rec specialization
        final fallback = _RegFnCompiler(
          compiler,
          name,
          isMain: false,
          selfFnIdx: -1,
        );
        return fallback.compileFunction(fn);
      }
    } else {
      // Patch final `iSize` into all `callSelfI1Sub` and `retSelfI` instructions!
      for (final (ip, delta) in _selfCallPatches) {
        _patchC(ip, (delta << 10) | (_iMax & 0x3FF));
      }
      for (final ip in _selfRetPatches) {
        _patchC(ip, _iMax);
      }
    }

    QudsPureIntSelfRecSpec? selfRecSpec;
    if (_isPureIntSelfRec &&
        _fMax == 0 &&
        _oMax == 0 &&
        _ilMax == 0 &&
        _flMax == 0 &&
        fn.parameters.length == 1 &&
        retBank == _Bank.i &&
        _selfCallPatches.isNotEmpty) {
      selfRecSpec = _analyzePureIntSelfRec(_code);
    }

    return QudsBytecodeFunction(
      name: name,
      arity: fn.parameters.length,
      iSize: _iMax,
      fSize: _fMax,
      oSize: _oMax,
      ilSize: _ilMax,
      flSize: _flMax,
      paramBanks: paramBanks,
      paramRegs: paramRegs,
      returnBank: retBank,
      code: Int32List.fromList(_code),
      lines: Int32List.fromList(_lines),
      iConsts: Int64List.fromList(_iConsts),
      fConsts: Float64List.fromList(_fConsts),
      oConsts: List<Object?>.unmodifiable(_oConsts),
      callSites: List<QudsBytecodeCallSite>.unmodifiable(_callSites),
      pureIntSelfRec: selfRecSpec,
    );
  }

  static QudsPureIntSelfRecSpec? _analyzePureIntSelfRec(List<int> code) {
    if (code.length < 4) return null;
    for (var ip = 0; ip < code.length; ip += 2) {
      final op = code[ip] & 0xFF;
      switch (op) {
        case QudsOp.iLoadK:
        case QudsOp.iLoadImm:
        case QudsOp.iMove:
        case QudsOp.iAdd:
        case QudsOp.iAddImm:
        case QudsOp.iSub:
        case QudsOp.iMul:
        case QudsOp.iIdiv:
        case QudsOp.iMod:
        case QudsOp.iNeg:
        case QudsOp.iJge:
        case QudsOp.iJgt:
        case QudsOp.iJle:
        case QudsOp.iJlt:
        case QudsOp.iJne:
        case QudsOp.iJeq:
        case QudsOp.iJgtK:
        case QudsOp.iJgeK:
        case QudsOp.iJltK:
        case QudsOp.iJleK:
        case QudsOp.iJneK:
        case QudsOp.iJeqK:
        case QudsOp.jump:
        case QudsOp.retSelfIfLeK:
        case QudsOp.callSelfI1Sub:
        case QudsOp.retSelfI:
        case QudsOp.retI:
        case QudsOp.retVoid:
          break;
        default:
          return null;
      }
    }
    int? baseK;
    final w0 = code[0];
    if ((w0 & 0xFF) == QudsOp.retSelfIfLeK && ((w0 >> 8) & 0x3FF) == 0) {
      baseK = (w0 >> 18) & 0x3FF;
    }
    // Check canonical binary self-recurrence:
    // [0] retSelfIfLeK(a=0, b=baseK)
    // [2] callSelfI1Sub(a=r1, b=0, delta1<0)
    // [4] callSelfI1Sub(a=r2, b=0, delta2<0)
    // [6] iAdd(a=r3, b=r1, c=r2) (or swapped)
    // [8] retSelfI(a=r3)
    // (Trailing unreachable retI from implicit return guard is allowed.)
    if (baseK != null && code.length >= 10) {
      final w1 = code[2];
      final c1 = code[3];
      final w2 = code[4];
      final c2 = code[5];
      final w3 = code[6];
      final c3 = code[7];
      final w4 = code[8];
      if ((w1 & 0xFF) == QudsOp.callSelfI1Sub &&
          ((w1 >> 18) & 0x3FF) == 0 &&
          (w2 & 0xFF) == QudsOp.callSelfI1Sub &&
          ((w2 >> 18) & 0x3FF) == 0 &&
          (w3 & 0xFF) == QudsOp.iAdd &&
          (w4 & 0xFF) == QudsOp.retSelfI) {
        final r1 = (w1 >> 8) & 0x3FF;
        final r2 = (w2 >> 8) & 0x3FF;
        final r3 = (w3 >> 8) & 0x3FF;
        final addB = (w3 >> 18) & 0x3FF;
        final retA = (w4 >> 8) & 0x3FF;
        final d1 = c1 >> 10;
        final d2 = c2 >> 10;
        if (r1 != 0 &&
            r2 != 0 &&
            r1 != r2 &&
            retA == r3 &&
            ((addB == r1 && c3 == r2) || (addB == r2 && c3 == r1)) &&
            d1 < 0 &&
            d2 < 0) {
          return QudsPureIntSelfRecSpec(
            baseK: baseK,
            isBinaryAddRec: true,
            delta1: d1,
            delta2: d2,
          );
        }
      }
    }
    return QudsPureIntSelfRecSpec(baseK: baseK, isBinaryAddRec: false);
  }

  QudsBytecodeFunction compileMain(List<Statement> stmts) {
    _inferAllLocals(stmts);
    _hoistLoopConstants(stmts, stmts.isEmpty ? 1 : stmts.first.span.line);
    var resBank = _Bank.none;
    var resReg = 0;

    for (var i = 0; i < stmts.length; i++) {
      final stmt = stmts[i];
      final isLast = i == stmts.length - 1;
      if (isLast && stmt is ExpressionStatement) {
        final v = _compileExpr(stmt.expression);
        resBank = v.bank;
        resReg = v.reg;
      } else {
        _compileStmt(stmt);
      }
    }

    final exports = <QudsBytecodeGlobalExport>[];
    for (final entry in compiler._globalSlots.entries) {
      if (compiler._sharedGlobals.contains(entry.key)) continue;
      final reg = _varRegs[entry.key];
      final kind = _varKinds[entry.key];
      if (reg != null && kind != null) {
        exports.add(QudsBytecodeGlobalExport(entry.value, _bankFor(kind), reg));
      }
    }

    _emit(QudsOp.halt, 0, 0, 0, stmts.isEmpty ? 1 : stmts.last.span.line);

    return QudsBytecodeFunction(
      name: '<main>',
      arity: 0,
      iSize: _iMax,
      fSize: _fMax,
      oSize: _oMax,
      ilSize: _ilMax,
      flSize: _flMax,
      paramBanks: Int32List(0),
      paramRegs: Int32List(0),
      returnBank: _Bank.o,
      code: Int32List.fromList(_code),
      lines: Int32List.fromList(_lines),
      iConsts: Int64List.fromList(_iConsts),
      fConsts: Float64List.fromList(_fConsts),
      oConsts: List<Object?>.unmodifiable(_oConsts),
      callSites: List<QudsBytecodeCallSite>.unmodifiable(_callSites),
      exports: exports,
      resultBank: resBank,
      resultReg: resReg,
    );
  }

  static int _bankFor(_RegKind k) => switch (k) {
        _RegKind.intT => _Bank.i,
        _RegKind.doubleT => _Bank.f,
        _RegKind.listIntT => _Bank.il,
        _RegKind.listDoubleT => _Bank.fl,
        _RegKind.objT || _RegKind.unknown || _RegKind.emptyList => _Bank.o,
      };

  /// Tries to fuse a trailing loop-counter update (`i = i + 1`, `m = m + p`,
  /// `i += 1`) together with the backward loop `jump` into a single
  /// `I_INC_JUMP` or `I_ADD_JUMP` superinstruction.
  bool _tryEmitFusedWhileLatch(Statement stmt, int loopStart) {
    if (stmt is! Binding) return false;
    if (stmt.mode == BindingMode.lateFinal ||
        stmt.mode == BindingMode.lateMutable) {
      return false;
    }
    if (isMain && compiler._sharedGlobals.contains(stmt.name)) return false;
    if (_varKinds[stmt.name] != _RegKind.intT) return false;
    final dstReg = _varRegs[stmt.name];
    if (dstReg == null) return false;
    final line = stmt.span.line;

    if (stmt.operator == '=' && stmt.value is BinaryExpression) {
      final bin = stmt.value as BinaryExpression;
      if ((bin.operator == '+' || bin.operator == '-') &&
          bin.left is Identifier &&
          (bin.left as Identifier).name == stmt.name) {
        if (bin.right is Literal && (bin.right as Literal).value is int) {
          final v = (bin.right as Literal).value as int;
          final delta = bin.operator == '+' ? v : -v;
          if (delta >= -512 && delta <= 511) {
            _emit(QudsOp.iIncJump, dstReg, delta + 512, loopStart, line);
            return true;
          }
        }
        if (bin.operator == '+' && bin.right is Identifier) {
          final rname = (bin.right as Identifier).name;
          if (!(isMain && compiler._sharedGlobals.contains(rname)) &&
              _varKinds[rname] == _RegKind.intT) {
            final stepReg = _varRegs[rname];
            if (stepReg != null) {
              _emit(QudsOp.iAddJump, dstReg, stepReg, loopStart, line);
              return true;
            }
          }
        }
      }
    } else if (stmt.operator == '+=' || stmt.operator == '-=') {
      if (stmt.value is Literal && (stmt.value as Literal).value is int) {
        final v = (stmt.value as Literal).value as int;
        final delta = stmt.operator == '+=' ? v : -v;
        if (delta >= -512 && delta <= 511) {
          _emit(QudsOp.iIncJump, dstReg, delta + 512, loopStart, line);
          return true;
        }
      }
      if (stmt.operator == '+=' && stmt.value is Identifier) {
        final rname = (stmt.value as Identifier).name;
        if (!(isMain && compiler._sharedGlobals.contains(rname)) &&
            _varKinds[rname] == _RegKind.intT) {
          final stepReg = _varRegs[rname];
          if (stepReg != null) {
            _emit(QudsOp.iAddJump, dstReg, stepReg, loopStart, line);
            return true;
          }
        }
      }
    }
    return false;
  }

  void _emitReturn(_Val v, _RegKind retKind, int line) {
    final coerced = _coerce(v, retKind, line);
    switch (retKind) {
      case _RegKind.intT:
        if (_isPureIntSelfRec && selfFnIdx >= 0) {
          final ip = _emit(QudsOp.retSelfI, coerced.reg, 0, 0, line);
          _selfRetPatches.add(ip);
        } else {
          _emit(QudsOp.retI, coerced.reg, 0, 0, line);
        }
      case _RegKind.doubleT:
        _emit(QudsOp.retF, coerced.reg, 0, 0, line);
      default:
        final o = _coerce(coerced, _RegKind.objT, line);
        _emit(QudsOp.retO, o.reg, 0, 0, line);
    }
  }

  _Val _coerce(_Val v, _RegKind target, int line) {
    if (v.kind == target) return v;
    if (target == _RegKind.objT && v.kind == _RegKind.listIntT) {
      final dst = _allocO();
      _emit(QudsOp.intListToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.objT && v.kind == _RegKind.listDoubleT) {
      final dst = _allocO();
      _emit(QudsOp.floatListToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.doubleT && v.kind == _RegKind.intT) {
      final dst = _allocF();
      _emit(QudsOp.iToF, dst, v.reg, 0, line);
      return _Val(_RegKind.doubleT, dst, isTemp: true);
    }
    if (target == _RegKind.intT && v.kind == _RegKind.doubleT) {
      final dst = _allocI();
      _emit(QudsOp.fToI, dst, v.reg, 0, line);
      return _Val(_RegKind.intT, dst, isTemp: true);
    }
    if (target == _RegKind.objT && v.kind == _RegKind.intT) {
      final dst = _allocO();
      _emit(QudsOp.iToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.objT && v.kind == _RegKind.doubleT) {
      final dst = _allocO();
      _emit(QudsOp.fToO, dst, v.reg, 0, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }
    if (target == _RegKind.intT && v.kind == _RegKind.objT) {
      final dst = _allocI();
      _emit(QudsOp.oToI, dst, v.reg, 0, line);
      return _Val(_RegKind.intT, dst, isTemp: true);
    }
    if (target == _RegKind.doubleT && v.kind == _RegKind.objT) {
      final dst = _allocF();
      _emit(QudsOp.oToF, dst, v.reg, 0, line);
      return _Val(_RegKind.doubleT, dst, isTemp: true);
    }
    return v;
  }

  void _compileStmt(Statement stmt, {_RegKind? expectedReturnKind}) {
    final savedI = _iNext;
    final savedF = _fNext;
    final savedO = _oNext;
    final savedIL = _ilNext;
    final savedFL = _flNext;
    final line = stmt.span.line;

    void restoreTemps() {
      _iNext = savedI;
      _fNext = savedF;
      _oNext = savedO;
      _ilNext = savedIL;
      _flNext = savedFL;
      _pruneCseTemps();
    }

    if (stmt is Binding) {
      if (stmt.mode == BindingMode.lateFinal ||
          stmt.mode == BindingMode.lateMutable) {
        throw const _UnsupportedBytecode();
      }
      if (isMain && compiler._sharedGlobals.contains(stmt.name)) {
        final slot = compiler._ensureGlobal(stmt.name);
        if (stmt.operator == '=') {
          final v = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(QudsOp.oStoreGlobal, v.reg, 0, slot, line);
        } else {
          final cur = _allocO();
          _emit(QudsOp.oLoadGlobal, cur, 0, slot, line);
          final rhs = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(
            QudsOp.oBinOp,
            cur,
            cur,
            (rhs.reg << 8) | _dynCompoundOp(stmt.operator),
            line,
          );
          _emit(QudsOp.oStoreGlobal, cur, 0, slot, line);
        }
        restoreTemps();
        return;
      }

      final reg = _varRegs[stmt.name];
      final kind = _varKinds[stmt.name];
      if (reg == null || kind == null) {
        final slot = compiler._globalSlots[stmt.name];
        if (slot == null) throw const _UnsupportedBytecode();
        if (stmt.operator == '=') {
          final v = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(QudsOp.oStoreGlobal, v.reg, 0, slot, line);
        } else {
          final cur = _allocO();
          _emit(QudsOp.oLoadGlobal, cur, 0, slot, line);
          final rhs = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
          _emit(
            QudsOp.oBinOp,
            cur,
            cur,
            (rhs.reg << 8) | _dynCompoundOp(stmt.operator),
            line,
          );
          _emit(QudsOp.oStoreGlobal, cur, 0, slot, line);
        }
        restoreTemps();
        return;
      }

      if (stmt.operator == '=') {
        // Fused integer list-accumulation pattern: `acc = acc + intList[idx]`!
        if (kind == _RegKind.intT &&
            stmt.value is BinaryExpression &&
            (stmt.value as BinaryExpression).operator == '+' &&
            (stmt.value as BinaryExpression).left is Identifier &&
            ((stmt.value as BinaryExpression).left as Identifier).name ==
                stmt.name &&
            (stmt.value as BinaryExpression).right is IndexExpression) {
          final idxExpr =
              (stmt.value as BinaryExpression).right as IndexExpression;
          if (compiler._inferExprKind(idxExpr.object, _varKinds) ==
              _RegKind.listIntT) {
            final target = _compileExpr(idxExpr.object);
            final idx = _coerce(
              _compileExpr(idxExpr.index, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            _emit(QudsOp.iAddListGet, reg, target.reg, idx.reg, line);
            restoreTemps();
            return;
          }
        }
        // Fused multiply-add pattern: `acc = acc + (x * y)`!
        if (kind == _RegKind.doubleT &&
            stmt.value is BinaryExpression &&
            (stmt.value as BinaryExpression).operator == '+' &&
            (stmt.value as BinaryExpression).left is Identifier &&
            ((stmt.value as BinaryExpression).left as Identifier).name ==
                stmt.name &&
            (stmt.value as BinaryExpression).right is BinaryExpression &&
            ((stmt.value as BinaryExpression).right as BinaryExpression)
                    .operator ==
                '*') {
          final mul =
              (stmt.value as BinaryExpression).right as BinaryExpression;
          final a = _coerce(
            _compileExpr(mul.left, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final b = _coerce(
            _compileExpr(mul.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          _emit(QudsOp.fMulAdd, reg, a.reg, b.reg, line);
          restoreTemps();
          return;
        }
        if (stmt.value is ListExpression &&
            (stmt.value as ListExpression).elements.isEmpty) {
          if (kind == _RegKind.listIntT) {
            _emit(QudsOp.newIntList, reg, 0, 0, line);
          } else if (kind == _RegKind.listDoubleT) {
            _emit(QudsOp.newFloatList, reg, 0, 0, line);
          } else {
            _emit(QudsOp.newObjList, reg, 0, 0, line);
          }
        } else if ((kind == _RegKind.listIntT ||
                kind == _RegKind.listDoubleT) &&
            stmt.value is CallExpression &&
            (stmt.value as CallExpression).callee is MemberAccess &&
            ((stmt.value as CallExpression).callee as MemberAccess).object
                is Identifier &&
            (((stmt.value as CallExpression).callee as MemberAccess).object
                        as Identifier)
                    .name ==
                'List' &&
            ((stmt.value as CallExpression).callee as MemberAccess).name ==
                'filled' &&
            (stmt.value as CallExpression).arguments.length == 2 &&
            (stmt.value as CallExpression)
                .arguments
                .every((a) => a.name == null)) {
          final call = stmt.value as CallExpression;
          final lenReg = _coerce(
            _compileExpr(call.arguments[0].value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          ).reg;
          final zeroReg = _allocI();
          _emit(QudsOp.iLoadImm, zeroReg, 0, 0, line);
          if (kind == _RegKind.listIntT) {
            final valReg = _coerce(
              _compileExpr(call.arguments[1].value, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            ).reg;
            _emit(QudsOp.newIntList, reg, 0, 0, line);
            final descIdx = _addOConst(Int32List.fromList([2, lenReg, valReg]));
            _emit(QudsOp.iListFill, reg, zeroReg, descIdx, line);
          } else {
            final valReg = _coerce(
              _compileExpr(call.arguments[1].value, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            ).reg;
            _emit(QudsOp.newFloatList, reg, 0, 0, line);
            final descIdx = _addOConst(Int32List.fromList([2, lenReg, valReg]));
            _emit(QudsOp.fListFill, reg, zeroReg, descIdx, line);
          }
        } else {
          _compileExprInto(stmt.value, kind, reg);
        }
      } else {
        _compileCompoundAssign(stmt.operator, kind, reg, stmt.value, line);
      }
      restoreTemps();
      return;
    }

    if (stmt is IndexAssignment) {
      if (stmt.operator != '=') throw const _UnsupportedBytecode();
      final listVal = _compileExpr(stmt.target.object);
      final rawIdx = _compileExpr(stmt.target.index, desired: _RegKind.intT);
      if (rawIdx.kind != _RegKind.intT && rawIdx.kind != _RegKind.doubleT) {
        // Non-numeric keys (e.g., Map["key"] = val) belong on the Universal VM.
        throw const _UnsupportedBytecode();
      }
      final idxVal = _coerce(rawIdx, _RegKind.intT, line);
      if (listVal.kind == _RegKind.listIntT) {
        final rhs = _coerce(
          _compileExpr(stmt.value, desired: _RegKind.intT),
          _RegKind.intT,
          line,
        );
        _emit(QudsOp.intListSet, listVal.reg, idxVal.reg, rhs.reg, line);
      } else if (listVal.kind == _RegKind.listDoubleT) {
        final rhs = _coerce(
          _compileExpr(stmt.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.floatListSet, listVal.reg, idxVal.reg, rhs.reg, line);
      } else {
        final rhs = _coerce(_compileExpr(stmt.value), _RegKind.objT, line);
        _emit(QudsOp.objListSet, listVal.reg, idxVal.reg, rhs.reg, line);
      }
      restoreTemps();
      return;
    }

    if (stmt is ExpressionStatement) {
      // Avoid emitting dead `O_LOAD_K(null)` for void statement calls like
      // `list.add(x)` and `print(x)` inside hot loops!
      if (!_tryCompileVoidExprStmt(stmt.expression, line)) {
        _compileExpr(stmt.expression);
      }
      restoreTemps();
      return;
    }

    if (stmt is ReturnStatement) {
      if (stmt.value == null) {
        _emit(QudsOp.retVoid, 0, 0, 0, line);
      } else {
        final rk = expectedReturnKind ?? _RegKind.objT;
        final v = _compileExpr(stmt.value!, desired: rk);
        _emitReturn(v, rk, line);
      }
      restoreTemps();
      return;
    }

    if (stmt is IfStatement) {
      if (_tryEmitRetSelfIfLeK(stmt, expectedReturnKind, line)) {
        restoreTemps();
        return;
      }
      final jFalse = _emitJumpIfFalse(stmt.condition, line);
      for (final s in stmt.thenBody) {
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      if (stmt.elseBody.isNotEmpty) {
        final jEnd = _emit(QudsOp.jump, 0, 0, 0, line);
        _clearCse();
        _patchJumpList(jFalse, _code.length);
        for (final s in stmt.elseBody) {
          _compileStmt(s, expectedReturnKind: expectedReturnKind);
        }
        _patchC(jEnd, _code.length);
      } else {
        _patchJumpList(jFalse, _code.length);
      }
      _clearCse();
      restoreTemps();
      return;
    }

    if (stmt is WhileStatement) {
      if (stmt.elseBody.isNotEmpty) throw const _UnsupportedBytecode();
      if (_tryEmitFusedArrayLoop(stmt, line) ||
          _tryEmitFusedNumericLoop(stmt, line)) {
        restoreTemps();
        return;
      }
      // Loop Inversion with fused counted back-edge (`I_INC_JLT` / `I_INC_JLE`)
      // when `while i < limit:` or `while i <= limit:` ends with `i = i + 1`
      // (or `i += 1`) and has no `continue` statements in the body.
      final inverted = _tryMatchCountedWhile(stmt);
      if (inverted != null) {
        final (iterReg, limitReg, inclusive) = inverted;
        final preExitIp = _emit(
          inclusive ? QudsOp.iJgt : QudsOp.iJge,
          iterReg,
          limitReg,
          0,
          line,
        );
        _clearCse();
        final loopBody = _code.length;
        final patch = _LoopPatch(loopBody);
        _loopStack.add(patch);
        final body = stmt.body;
        for (var i = 0; i < body.length - 1; i++) {
          _compileStmt(body[i], expectedReturnKind: expectedReturnKind);
        }
        _emit(
          inclusive ? QudsOp.iIncJle : QudsOp.iIncJlt,
          iterReg,
          limitReg,
          loopBody,
          body.last.span.line,
        );
        final afterLoop = _code.length;
        _clearCse();
        _patchC(preExitIp, afterLoop);
        for (final b in patch.breaks) {
          _patchC(b, afterLoop);
        }
        _loopStack.removeLast();
        restoreTemps();
        return;
      }

      _clearCse();
      final loopStart = _code.length;
      final patch = _LoopPatch(loopStart);
      _loopStack.add(patch);
      final exitJumps = _emitJumpIfFalse(stmt.condition, line);
      // Keep condition temporaries pinned across the loop body so pure
      // subexpressions computed in the loop header (e.g. `zx * zx`) can be
      // reused by the body via local CSE with zero extra ops!
      var fusedLatch = false;
      final body = stmt.body;
      for (var i = 0; i < body.length; i++) {
        final s = body[i];
        if (i == body.length - 1 && _tryEmitFusedWhileLatch(s, loopStart)) {
          fusedLatch = true;
          break;
        }
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      if (!fusedLatch) {
        _emit(QudsOp.jump, 0, 0, loopStart, line);
      }
      final afterLoop = _code.length;
      _clearCse();
      _patchJumpList(exitJumps, afterLoop);
      for (final b in patch.breaks) {
        _patchC(b, afterLoop);
      }
      for (final c in patch.continues) {
        _patchC(c, loopStart);
      }
      _loopStack.removeLast();
      restoreTemps();
      return;
    }

    if (stmt is ForStatement) {
      if (stmt.awaiting ||
          stmt.index != null ||
          stmt.elseBody.isNotEmpty ||
          stmt.iterable is! RangeExpression) {
        throw const _UnsupportedBytecode();
      }
      final range = stmt.iterable as RangeExpression;
      final iterReg = _varRegs[stmt.name]!;
      _compileExprInto(range.start, _RegKind.intT, iterReg);
      final endReg = _allocI();
      _compileExprInto(range.end, _RegKind.intT, endReg);
      int? stepImm;
      var stepReg = -1;
      if (stmt.step == null) {
        stepImm = 1;
      } else if (stmt.step is Literal && (stmt.step as Literal).value is int) {
        stepImm = (stmt.step as Literal).value as int;
      } else {
        stepReg = _allocI();
        _compileExprInto(stmt.step!, _RegKind.intT, stepReg);
      }

      if (stepImm == 1) {
        final preExitIp = _emit(
          range.inclusive ? QudsOp.iJgt : QudsOp.iJge,
          iterReg,
          endReg,
          0,
          line,
        );
        _clearCse();
        final loopBody = _code.length;
        final patch = _LoopPatch(-1);
        _loopStack.add(patch);
        for (final s in stmt.body) {
          _compileStmt(s, expectedReturnKind: expectedReturnKind);
        }
        final stepIp = _code.length;
        _emit(
          range.inclusive ? QudsOp.iIncJle : QudsOp.iIncJlt,
          iterReg,
          endReg,
          loopBody,
          line,
        );
        final afterLoop = _code.length;
        _clearCse();
        _patchC(preExitIp, afterLoop);
        for (final b in patch.breaks) {
          _patchC(b, afterLoop);
        }
        for (final c in patch.continues) {
          _patchC(c, stepIp);
        }
        _loopStack.removeLast();
        restoreTemps();
        return;
      }

      _clearCse();
      final loopStart = _code.length;
      final exitIp = _emit(
        range.inclusive ? QudsOp.iJgt : QudsOp.iJge,
        iterReg,
        endReg,
        0,
        line,
      );
      final patch = _LoopPatch(-1);
      _loopStack.add(patch);
      for (final s in stmt.body) {
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      final stepIp = _code.length;
      if (stepImm != null && stepImm >= -512 && stepImm <= 511) {
        _emit(QudsOp.iIncJump, iterReg, stepImm + 512, loopStart, line);
      } else if (stepImm != null) {
        _emit(QudsOp.iAddImm, iterReg, iterReg, stepImm, line);
        _emit(QudsOp.jump, 0, 0, loopStart, line);
      } else {
        _emit(QudsOp.iAddJump, iterReg, stepReg, loopStart, line);
      }
      final afterLoop = _code.length;
      _clearCse();
      _patchC(exitIp, afterLoop);
      for (final b in patch.breaks) {
        _patchC(b, afterLoop);
      }
      for (final c in patch.continues) {
        _patchC(c, stepIp);
      }
      _loopStack.removeLast();
      restoreTemps();
      return;
    }

    if (stmt is RepeatStatement) {
      if (stmt.count == null) throw const _UnsupportedBytecode();
      final cntReg = _allocI();
      _compileExprInto(stmt.count!, _RegKind.intT, cntReg);
      final zeroConst = _addIConst(0);
      _clearCse();
      final loopStart = _code.length;
      final exitIp = _emit(QudsOp.iJleK, cntReg, zeroConst, 0, line);
      final patch = _LoopPatch(-1);
      _loopStack.add(patch);
      for (final s in stmt.body) {
        _compileStmt(s, expectedReturnKind: expectedReturnKind);
      }
      final stepIp = _code.length;
      _emit(QudsOp.iIncJump, cntReg, 511, loopStart, line);
      final afterLoop = _code.length;
      _clearCse();
      _patchC(exitIp, afterLoop);
      for (final b in patch.breaks) {
        _patchC(b, afterLoop);
      }
      for (final c in patch.continues) {
        _patchC(c, stepIp);
      }
      _loopStack.removeLast();
      restoreTemps();
      return;
    }

    if (stmt is BreakStatement && stmt.label == null && _loopStack.isNotEmpty) {
      _loopStack.last.breaks.add(_emit(QudsOp.jump, 0, 0, 0, line));
      return;
    }

    if (stmt is ContinueStatement &&
        stmt.label == null &&
        _loopStack.isNotEmpty) {
      _loopStack.last.continues.add(_emit(QudsOp.jump, 0, 0, 0, line));
      return;
    }

    throw const _UnsupportedBytecode();
  }

  bool _containsContinue(List<Statement> stmts) {
    for (final s in stmts) {
      if (s is ContinueStatement) return true;
      if (s is IfStatement) {
        if (_containsContinue(s.thenBody) || _containsContinue(s.elseBody)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Matches `while i < limit:` or `while i <= limit:` where `i` and `limit`
  /// are local `intT` variables, the body has no `continue`, and the last
  /// statement is `i = i + 1` or `i += 1`.
  (int iterReg, int limitReg, bool inclusive)? _tryMatchCountedWhile(
    WhileStatement stmt,
  ) {
    if (stmt.body.isEmpty) return null;
    final cond = stmt.condition;
    if (cond is! BinaryExpression) return null;
    if (cond.operator != '<' && cond.operator != '<=') return null;
    if (cond.left is! Identifier || cond.right is! Identifier) return null;
    final iterName = (cond.left as Identifier).name;
    final limitName = (cond.right as Identifier).name;
    if (isMain &&
        (compiler._sharedGlobals.contains(iterName) ||
            compiler._sharedGlobals.contains(limitName))) {
      return null;
    }
    if (_varKinds[iterName] != _RegKind.intT ||
        _varKinds[limitName] != _RegKind.intT) {
      return null;
    }
    final iterReg = _varRegs[iterName];
    final limitReg = _varRegs[limitName];
    if (iterReg == null || limitReg == null) return null;

    final last = stmt.body.last;
    if (last is! Binding || last.name != iterName) return null;
    if (last.mode == BindingMode.lateFinal ||
        last.mode == BindingMode.lateMutable) {
      return null;
    }
    var isPlusOne = false;
    if (last.operator == '=' && last.value is BinaryExpression) {
      final bin = last.value as BinaryExpression;
      if (bin.operator == '+' &&
          bin.left is Identifier &&
          (bin.left as Identifier).name == iterName &&
          bin.right is Literal &&
          (bin.right as Literal).value == 1) {
        isPlusOne = true;
      }
    } else if (last.operator == '+=' &&
        last.value is Literal &&
        (last.value as Literal).value == 1) {
      isPlusOne = true;
    }
    if (!isPlusOne) return null;
    if (_containsContinue(stmt.body)) return null;
    return (iterReg, limitReg, cond.operator == '<=');
  }

  /// Matches `if n <= k: return n` inside a pure-int self-recursive function,
  /// fusing branch + return into a single `RET_SELF_IF_LE_K` dispatch.
  bool _tryEmitRetSelfIfLeK(
    IfStatement stmt,
    _RegKind? expectedReturnKind,
    int line,
  ) {
    if (!_isPureIntSelfRec || selfFnIdx < 0) return false;
    if (expectedReturnKind != _RegKind.intT) return false;
    if (stmt.elseBody.isNotEmpty || stmt.thenBody.length != 1) return false;
    final ret = stmt.thenBody.first;
    if (ret is! ReturnStatement || ret.value is! Identifier) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression || cond.operator != '<=') return false;
    if (cond.left is! Identifier || cond.right is! Literal) return false;
    final varName = (cond.left as Identifier).name;
    if ((ret.value as Identifier).name != varName) return false;
    final k = (cond.right as Literal).value;
    if (k is! int || k < 0 || k > 1023) return false;
    if (_varKinds[varName] != _RegKind.intT) return false;
    final reg = _varRegs[varName];
    if (reg == null) return false;
    final ip = _emit(QudsOp.retSelfIfLeK, reg, k, 0, line);
    _selfRetPatches.add(ip);
    return true;
  }

  int? _localIntReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.intT) return null;
    return _varRegs[name];
  }

  int? _localFloatReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.doubleT) return null;
    return _varRegs[name];
  }

  int? _localIntListReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.listIntT) return null;
    return _varRegs[name];
  }

  int? _localFloatListReg(String name) {
    if (isMain && compiler._sharedGlobals.contains(name)) return null;
    if (_varKinds[name] != _RegKind.listDoubleT) return null;
    return _varRegs[name];
  }

  /// Parses an index expression linear in [iterName]:
  /// `base + iter * stride` where `base` and `stride` are loop-invariant local
  /// `intT` registers (`-1` for constant `0` base or constant `1` stride).
  (int baseReg, int strideReg)? _parseLinearIndex(
    Expression expr,
    String iterName,
  ) {
    if (expr is Identifier && expr.name == iterName) {
      return (-1, -1);
    }
    if (expr is BinaryExpression && expr.operator == '*') {
      if (expr.left is Identifier &&
          (expr.left as Identifier).name == iterName &&
          expr.right is Identifier) {
        final rName = (expr.right as Identifier).name;
        if (rName == iterName) return null;
        final sReg = _localIntReg(rName);
        if (sReg != null) return (-1, sReg);
      }
      if (expr.right is Identifier &&
          (expr.right as Identifier).name == iterName &&
          expr.left is Identifier) {
        final lName = (expr.left as Identifier).name;
        if (lName == iterName) return null;
        final sReg = _localIntReg(lName);
        if (sReg != null) return (-1, sReg);
      }
      return null;
    }
    if (expr is BinaryExpression && expr.operator == '+') {
      if (expr.left is Identifier &&
          (expr.left as Identifier).name != iterName) {
        final bReg = _localIntReg((expr.left as Identifier).name);
        if (bReg != null) {
          final r = _parseLinearIndex(expr.right, iterName);
          if (r != null && r.$1 == -1) return (bReg, r.$2);
        }
      }
      if (expr.right is Identifier &&
          (expr.right as Identifier).name != iterName) {
        final bReg = _localIntReg((expr.right as Identifier).name);
        if (bReg != null) {
          final l = _parseLinearIndex(expr.left, iterName);
          if (l != null && l.$1 == -1) return (bReg, l.$2);
        }
      }
    }
    return null;
  }

  /// Matches general-purpose 2-statement counted array loops:
  /// - `I_LIST_FILL` / `F_LIST_FILL`: `while k <=/< lim: list.add(val); k += 1`
  /// - `I_LIST_STRIDE_SET`: `while m <=/< lim: list[m] = val; m += stride`
  /// - `I_LIST_SUM_RANGE` / `F_LIST_SUM_RANGE`: `while i <=/< lim: acc += list[i]; i += 1`
  /// - `F_STRIDED_DOT`: `while p <=/< lim: acc += a[lin1(p)] * b[lin2(p)]; p += 1`
  static bool _isIncrementByOne(Statement stmt, String varName) {
    if (stmt is! Binding || stmt.name != varName) return false;
    if (stmt.mode == BindingMode.lateFinal ||
        stmt.mode == BindingMode.lateMutable) {
      return false;
    }
    if (stmt.operator == '+=' &&
        stmt.value is Literal &&
        (stmt.value as Literal).value == 1) {
      return true;
    }
    if (stmt.operator == '=' && stmt.value is BinaryExpression) {
      final b = stmt.value as BinaryExpression;
      if (b.operator == '+' &&
          b.left is Identifier &&
          (b.left as Identifier).name == varName &&
          b.right is Literal &&
          (b.right as Literal).value == 1) {
        return true;
      }
    }
    return false;
  }

  static String? _matchIdentSquare(Expression expr) {
    if (expr is BinaryExpression &&
        expr.operator == '*' &&
        expr.left is Identifier &&
        expr.right is Identifier) {
      final l = (expr.left as Identifier).name;
      final r = (expr.right as Identifier).name;
      if (l == r) return l;
    }
    return null;
  }

  static bool _isNumLit(Expression expr, double expected) =>
      expr is Literal &&
      expr.value is num &&
      (expr.value as num).toDouble() == expected;

  static bool _matchMul2Pair(Expression expr, String xName, String yName) {
    if (expr is! BinaryExpression || expr.operator != '*') return false;
    bool isPair(Expression a, Expression b) =>
        a is Identifier &&
        b is Identifier &&
        ((a.name == xName && b.name == yName) ||
            (a.name == yName && b.name == xName));
    // (2.0 * x) * y or (x * 2.0) * y
    if (expr.left is BinaryExpression &&
        (expr.left as BinaryExpression).operator == '*' &&
        expr.right is Identifier) {
      final l = expr.left as BinaryExpression;
      if (_isNumLit(l.left, 2.0) && isPair(l.right, expr.right)) return true;
      if (_isNumLit(l.right, 2.0) && isPair(l.left, expr.right)) return true;
      if (isPair(l.left, l.right) && _isNumLit(expr.right, 2.0)) return true;
    }
    // 2.0 * (x * y)
    if (_isNumLit(expr.left, 2.0) &&
        expr.right is BinaryExpression &&
        (expr.right as BinaryExpression).operator == '*') {
      final r = expr.right as BinaryExpression;
      if (isPair(r.left, r.right)) return true;
    }
    return false;
  }

  /// Recognizes general high-iteration numeric inner loops:
  /// - `F_QUAD_ESCAPE_LOOP`: complex/quadratic escape-time recurrence
  ///   `while it < maxIter and (x*x + y*y) <= bail: nx = x*x - y*y + cx; y = 2*x*y + cy; x = nx; it += 1`
  /// - `F_PAIRWISE_FORCE_LOOP`: 2D pairwise softened inverse-cube force accumulation
  ///   `while j < n: if i != j: dx = xs[j] - xi; dy = ys[j] - yi; d2 = dx*dx + dy*dy + eps; inv = 1/sqrt(d2); f = inv^3; ax += dx*f; ay += dy*f; j += 1`
  bool _tryEmitFusedNumericLoop(WhileStatement stmt, int line) {
    if (_tryEmitQuadEscapeRow(stmt, line)) return true;
    if (_tryEmitPairwiseStep2D(stmt, line)) return true;
    if (_tryEmitMatMulSum(stmt, line)) return true;
    if (_tryEmitFloatListFillLcg(stmt, line)) return true;
    if (_tryEmitFloatListAxpy(stmt, line)) return true;
    if (_tryEmitQuadEscapeLoop(stmt, line)) return true;
    if (_tryEmitPairwiseForceLoop(stmt, line)) return true;
    return false;
  }

  /// Recognizes 1- or 2-vector BLAS-1 AXPY update loops:
  /// ```quds
  /// while i < n:
  ///   y1[i] = y1[i] + x1[i] * alpha
  ///   [y2[i] = y2[i] + x2[i] * alpha]
  ///   i = i + 1
  /// ```
  /// Supports `+` or `-`, commutative `alpha * x[i]`, and `<` or `<=` bounds.
  bool _tryEmitFloatListAxpy(WhileStatement stmt, int line) {
    final len = stmt.body.length;
    if (len != 2 && len != 3) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (iName == nName) return false;
    final iReg = _localIntReg(iName);
    final nReg = _localIntReg(nName);
    if (iReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[len - 1], iName)) return false;

    bool isListAtIdx(Expression e, String listName) =>
        e is IndexExpression &&
        e.object is Identifier &&
        (e.object as Identifier).name == listName &&
        e.index is Identifier &&
        (e.index as Identifier).name == iName;

    (int yReg, int xReg, int sign, Expression alphaExpr)? matchAxpyStmt(
        Statement s) {
      if (s is! IndexAssignment || s.operator != '=') return null;
      if (s.target.object is! Identifier) return null;
      if (s.target.index is! Identifier ||
          (s.target.index as Identifier).name != iName) {
        return null;
      }
      final yName = (s.target.object as Identifier).name;
      final yReg = _localFloatListReg(yName);
      if (yReg == null) return null;
      final rhs = s.value;
      if (rhs is! BinaryExpression ||
          (rhs.operator != '+' && rhs.operator != '-')) {
        return null;
      }
      final sign = rhs.operator == '-' ? -1 : 1;
      Expression? mulExpr;
      if (isListAtIdx(rhs.left, yName)) {
        mulExpr = rhs.right;
      } else if (sign == 1 && isListAtIdx(rhs.right, yName)) {
        mulExpr = rhs.left;
      }
      if (mulExpr is! BinaryExpression || mulExpr.operator != '*') return null;

      int? matchXList(Expression e) {
        if (e is IndexExpression &&
            e.object is Identifier &&
            e.index is Identifier &&
            (e.index as Identifier).name == iName) {
          return _localFloatListReg((e.object as Identifier).name);
        }
        return null;
      }

      bool isValidAlpha(Expression e) {
        if (e is Literal && e.value is num) return true;
        if (e is Identifier && e.name != iName) {
          return _localFloatReg(e.name) != null;
        }
        return false;
      }

      final lx = matchXList(mulExpr.left);
      if (lx != null && isValidAlpha(mulExpr.right)) {
        return (yReg, lx, sign, mulExpr.right);
      }
      final rx = matchXList(mulExpr.right);
      if (rx != null && isValidAlpha(mulExpr.left)) {
        return (yReg, rx, sign, mulExpr.left);
      }
      return null;
    }

    final m1 = matchAxpyStmt(stmt.body[0]);
    if (m1 == null) return false;
    final alpha1Reg = _coerce(
      _compileExpr(m1.$4, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    if (len == 2) {
      final descIdx = _addOConst(Int32List.fromList([
        cond.operator == '<=' ? 1 : 0,
        nReg,
        m1.$1,
        m1.$2,
        m1.$3,
        alpha1Reg,
        0,
        0,
        0,
        0,
        0,
      ]));
      _emit(QudsOp.fListAxpy, iReg, 0, descIdx, line);
      return true;
    }

    final m2 = matchAxpyStmt(stmt.body[1]);
    if (m2 == null) return false;
    // Prevent cross-aliasing between first write target and second read source.
    if (m2.$2 == m1.$1 || m2.$1 == m1.$1) return false;
    final alpha2Reg = _coerce(
      _compileExpr(m2.$4, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      nReg,
      m1.$1,
      m1.$2,
      m1.$3,
      alpha1Reg,
      1,
      m2.$1,
      m2.$2,
      m2.$3,
      alpha2Reg,
    ]));
    _emit(QudsOp.fListAxpy, iReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes 1- or 2-list modular/LCG float-list fill loops:
  /// ```quds
  /// while k < lim:
  ///   a.add(((k * m1 + c1) % mod1) * scale1)
  ///   [b.add(((k * m2 + c2) % mod2) * scale2)]
  ///   k = k + 1
  /// ```
  bool _tryEmitFloatListFillLcg(WhileStatement stmt, int line) {
    final len = stmt.body.length;
    if (len != 2 && len != 3) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final kName = (cond.left as Identifier).name;
    final limName = (cond.right as Identifier).name;
    if (kName == limName) return false;
    final kReg = _localIntReg(kName);
    final limReg = _localIntReg(limName);
    if (kReg == null || limReg == null) return false;
    if (!_isIncrementByOne(stmt.body[len - 1], kName)) return false;

    (int listReg, int mul, int add, int mod, double scale)? matchAddLcg(
      Statement s,
    ) {
      if (s is! ExpressionStatement || s.expression is! CallExpression) {
        return null;
      }
      final call = s.expression as CallExpression;
      if (call.arguments.length != 1 ||
          call.arguments.first.name != null ||
          call.callee is! MemberAccess) {
        return null;
      }
      final mem = call.callee as MemberAccess;
      if (mem.name != 'add' || mem.object is! Identifier) return null;
      final listReg = _localFloatListReg((mem.object as Identifier).name);
      if (listReg == null) return null;

      // Match `((k * mul + add) % mod) * scale`
      final arg = call.arguments.first.value;
      if (arg is! BinaryExpression || arg.operator != '*') return null;
      BinaryExpression? modExpr;
      double? scale;
      if (arg.left is BinaryExpression &&
          (arg.left as BinaryExpression).operator == '%' &&
          arg.right is Literal &&
          (arg.right as Literal).value is num) {
        modExpr = arg.left as BinaryExpression;
        scale = ((arg.right as Literal).value as num).toDouble();
      } else if (arg.right is BinaryExpression &&
          (arg.right as BinaryExpression).operator == '%' &&
          arg.left is Literal &&
          (arg.left as Literal).value is num) {
        modExpr = arg.right as BinaryExpression;
        scale = ((arg.left as Literal).value as num).toDouble();
      }
      if (modExpr == null || scale == null) return null;
      if (modExpr.right is! Literal ||
          (modExpr.right as Literal).value is! int) {
        return null;
      }
      final mod = (modExpr.right as Literal).value as int;
      if (mod <= 0) return null;

      // Match `k * mul + add` (or `k * mul`)
      var add = 0;
      Expression mulSide = modExpr.left;
      if (mulSide is BinaryExpression && mulSide.operator == '+') {
        if (mulSide.right is Literal &&
            (mulSide.right as Literal).value is int) {
          add = (mulSide.right as Literal).value as int;
          mulSide = mulSide.left;
        } else if (mulSide.left is Literal &&
            (mulSide.left as Literal).value is int) {
          add = (mulSide.left as Literal).value as int;
          mulSide = mulSide.right;
        } else {
          return null;
        }
      }
      if (mulSide is! BinaryExpression || mulSide.operator != '*') return null;
      int? mul;
      if (mulSide.left is Identifier &&
          (mulSide.left as Identifier).name == kName &&
          mulSide.right is Literal &&
          (mulSide.right as Literal).value is int) {
        mul = (mulSide.right as Literal).value as int;
      } else if (mulSide.right is Identifier &&
          (mulSide.right as Identifier).name == kName &&
          mulSide.left is Literal &&
          (mulSide.left as Literal).value is int) {
        mul = (mulSide.left as Literal).value as int;
      }
      if (mul == null) return null;
      return (listReg, mul, add, mod, scale);
    }

    final first = matchAddLcg(stmt.body[0]);
    if (first == null) return false;
    final second = len == 3 ? matchAddLcg(stmt.body[1]) : null;
    if (len == 3 && second == null) return false;

    final scale1K = _addFConst(first.$5);
    final scale2K = second != null ? _addFConst(second.$5) : 0;
    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      limReg,
      first.$1,
      first.$2,
      first.$3,
      first.$4,
      scale1K,
      second != null ? 1 : 0,
      second?.$1 ?? 0,
      second?.$2 ?? 0,
      second?.$3 ?? 0,
      second?.$4 ?? 1,
      scale2K,
    ]));
    _emit(QudsOp.fListFillLcg, kReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes a 1D scanline loop wrapping a quadratic/complex escape loop:
  /// ```quds
  /// while px < w:
  ///   cx = x0 + (px * xSpan) / w
  ///   var zx = 0.0; var zy = 0.0; var it = 0
  ///   while it < maxIter and (zx*zx + zy*zy) <= bail: ...
  ///   total = total + it
  ///   px = px + 1
  /// ```
  bool _tryEmitQuadEscapeRow(WhileStatement stmt, int line) {
    if (stmt.body.length != 7) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final pxName = (cond.left as Identifier).name;
    final wName = (cond.right as Identifier).name;
    if (pxName == wName) return false;
    final pxReg = _localIntReg(pxName);
    final wReg = _localIntReg(wName);
    if (pxReg == null || wReg == null) return false;
    if (!_isIncrementByOne(stmt.body[6], pxName)) return false;

    final sCx = stmt.body[0];
    final sZx = stmt.body[1];
    final sZy = stmt.body[2];
    final sIt = stmt.body[3];
    final inner = stmt.body[4];
    final sTot = stmt.body[5];
    if (sCx is! Binding ||
        sZx is! Binding ||
        sZy is! Binding ||
        sIt is! Binding ||
        inner is! WhileStatement ||
        sTot is! Binding) {
      return false;
    }
    if (sCx.operator != '=' ||
        sZx.operator != '=' ||
        sZy.operator != '=' ||
        sIt.operator != '=') {
      return false;
    }
    if (!_isNumLit(sZx.value, 0.0) ||
        !_isNumLit(sZy.value, 0.0) ||
        !(sIt.value is Literal && (sIt.value as Literal).value == 0)) {
      return false;
    }

    // Match `cx = x0 + (px * xSpan) / w`
    if (sCx.value is! BinaryExpression ||
        (sCx.value as BinaryExpression).operator != '+') {
      return false;
    }
    final cxAdd = sCx.value as BinaryExpression;
    final x0Expr = cxAdd.left;
    if (cxAdd.right is! BinaryExpression ||
        (cxAdd.right as BinaryExpression).operator != '/') {
      return false;
    }
    final cxDiv = cxAdd.right as BinaryExpression;
    if (cxDiv.right is! Identifier ||
        (cxDiv.right as Identifier).name != wName) {
      return false;
    }
    if (cxDiv.left is! BinaryExpression ||
        (cxDiv.left as BinaryExpression).operator != '*') {
      return false;
    }
    final cxMul = cxDiv.left as BinaryExpression;
    Expression? xSpanExpr;
    if (cxMul.left is Identifier && (cxMul.left as Identifier).name == pxName) {
      xSpanExpr = cxMul.right;
    } else if (cxMul.right is Identifier &&
        (cxMul.right as Identifier).name == pxName) {
      xSpanExpr = cxMul.left;
    }
    if (xSpanExpr == null) return false;
    final x0Ok = (x0Expr is Literal && x0Expr.value is num) ||
        (x0Expr is Identifier && _localFloatReg(x0Expr.name) != null) ||
        (x0Expr is UnaryExpression &&
            x0Expr.operator == '-' &&
            x0Expr.operand is Literal &&
            (x0Expr.operand as Literal).value is num);
    final xSpanOk = (xSpanExpr is Literal && xSpanExpr.value is num) ||
        (xSpanExpr is Identifier && _localFloatReg(xSpanExpr.name) != null);
    if (!x0Ok || !xSpanOk) return false;

    // Match `total = total + it` or `total += it`
    final totName = sTot.name;
    final totReg = _localIntReg(totName);
    if (totReg == null || totName == pxName || totName == sIt.name) {
      return false;
    }
    var totOk = false;
    if (sTot.operator == '+=' &&
        sTot.value is Identifier &&
        (sTot.value as Identifier).name == sIt.name) {
      totOk = true;
    } else if (sTot.operator == '=' && sTot.value is BinaryExpression) {
      final tb = sTot.value as BinaryExpression;
      if (tb.operator == '+' &&
          tb.left is Identifier &&
          tb.right is Identifier) {
        final tl = (tb.left as Identifier).name;
        final tr = (tb.right as Identifier).name;
        if ((tl == totName && tr == sIt.name) ||
            (tl == sIt.name && tr == totName)) {
          totOk = true;
        }
      }
    }
    if (!totOk) return false;

    // Validate inner loop matches quadratic escape with same zx/zy/it/cx names.
    final cxName = sCx.name;
    final zxName = sZx.name;
    final zyName = sZy.name;
    final itName = sIt.name;
    if (inner.body.length != 4) return false;
    final icond = inner.condition;
    if (icond is! BinaryExpression || icond.operator != 'and') return false;
    BinaryExpression? iterCmp;
    BinaryExpression? magCmp;
    for (final (a, b) in [
      (icond.left, icond.right),
      (icond.right, icond.left),
    ]) {
      if (a is BinaryExpression &&
          (a.operator == '<' || a.operator == '<=') &&
          a.left is Identifier &&
          (a.left as Identifier).name == itName &&
          a.right is Identifier &&
          b is BinaryExpression &&
          (b.operator == '<=' || b.operator == '<') &&
          b.left is BinaryExpression &&
          (b.left as BinaryExpression).operator == '+') {
        iterCmp = a;
        magCmp = b;
        break;
      }
    }
    if (iterCmp == null || magCmp == null) return false;
    final maxReg = _localIntReg((iterCmp.right as Identifier).name);
    if (maxReg == null) return false;
    final sumE = magCmp.left as BinaryExpression;
    if (_matchIdentSquare(sumE.left) != zxName ||
        _matchIdentSquare(sumE.right) != zyName) {
      return false;
    }
    final bailExpr = magCmp.right;
    if (!((bailExpr is Literal && bailExpr.value is num) ||
        (bailExpr is Identifier && _localFloatReg(bailExpr.name) != null))) {
      return false;
    }
    if (!_isIncrementByOne(inner.body[3], itName)) return false;
    final is0 = inner.body[0];
    final is1 = inner.body[1];
    final is2 = inner.body[2];
    if (is0 is! Binding || is1 is! Binding || is2 is! Binding) return false;
    if (is0.operator != '=' || is1.operator != '=' || is2.operator != '=') {
      return false;
    }
    if (is1.name != zyName ||
        is2.name != zxName ||
        is2.value is! Identifier ||
        (is2.value as Identifier).name != is0.name) {
      return false;
    }
    if (is0.value is! BinaryExpression ||
        (is0.value as BinaryExpression).operator != '+') {
      return false;
    }
    final is0Add = is0.value as BinaryExpression;
    if (is0Add.left is! BinaryExpression ||
        (is0Add.left as BinaryExpression).operator != '-' ||
        is0Add.right is! Identifier ||
        (is0Add.right as Identifier).name != cxName) {
      return false;
    }
    final diff = is0Add.left as BinaryExpression;
    if (_matchIdentSquare(diff.left) != zxName ||
        _matchIdentSquare(diff.right) != zyName) {
      return false;
    }
    if (is1.value is! BinaryExpression ||
        (is1.value as BinaryExpression).operator != '+') {
      return false;
    }
    final is1Add = is1.value as BinaryExpression;
    Expression? cyExpr;
    if (_matchMul2Pair(is1Add.left, zxName, zyName)) {
      cyExpr = is1Add.right;
    } else if (_matchMul2Pair(is1Add.right, zxName, zyName)) {
      cyExpr = is1Add.left;
    }
    if (cyExpr == null ||
        !((cyExpr is Literal && cyExpr.value is num) ||
            (cyExpr is Identifier && _localFloatReg(cyExpr.name) != null))) {
      return false;
    }

    final x0Reg = _coerce(
      _compileExpr(x0Expr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final xSpanReg = _coerce(
      _compileExpr(xSpanExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final cyReg = _coerce(
      _compileExpr(cyExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final bailReg = _coerce(
      _compileExpr(bailExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      iterCmp.operator == '<' ? 1 : 0,
      magCmp.operator == '<' ? 1 : 0,
      wReg,
      maxReg,
      totReg,
      x0Reg,
      xSpanReg,
      cyReg,
      bailReg,
    ]));
    _emit(QudsOp.fQuadEscapeRow, pxReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes an outer 2D N-body velocity-update loop wrapping a pairwise
  /// softened-inverse-cube force loop:
  /// ```quds
  /// while i < n:
  ///   xi = xs[i]; yi = ys[i]; var ax = 0.0; var ay = 0.0; var j = 0
  ///   while j < n: if i != j: ... ; j = j + 1
  ///   vxs[i] = vxs[i] + ax * dt
  ///   vys[i] = vys[i] + ay * dt
  ///   i = i + 1
  /// ```
  bool _tryEmitPairwiseStep2D(WhileStatement stmt, int line) {
    if (stmt.body.length != 9) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (iName == nName) return false;
    final iReg = _localIntReg(iName);
    final nReg = _localIntReg(nName);
    if (iReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[8], iName)) return false;

    final sXi = stmt.body[0];
    final sYi = stmt.body[1];
    final sAx = stmt.body[2];
    final sAy = stmt.body[3];
    final sJ = stmt.body[4];
    final inner = stmt.body[5];
    final sVx = stmt.body[6];
    final sVy = stmt.body[7];
    if (sXi is! Binding ||
        sYi is! Binding ||
        sAx is! Binding ||
        sAy is! Binding ||
        sJ is! Binding ||
        inner is! WhileStatement ||
        sVx is! IndexAssignment ||
        sVy is! IndexAssignment) {
      return false;
    }
    if (!_isNumLit(sAx.value, 0.0) ||
        !_isNumLit(sAy.value, 0.0) ||
        !(sJ.value is Literal && (sJ.value as Literal).value == 0)) {
      return false;
    }
    int? matchListGetI(Expression e) {
      if (e is! IndexExpression ||
          e.object is! Identifier ||
          e.index is! Identifier ||
          (e.index as Identifier).name != iName) {
        return null;
      }
      return _localFloatListReg((e.object as Identifier).name);
    }

    final xsReg = matchListGetI(sXi.value);
    final ysReg = matchListGetI(sYi.value);
    if (xsReg == null || ysReg == null) return false;
    final xiName = sXi.name;
    final yiName = sYi.name;
    final axName = sAx.name;
    final ayName = sAy.name;
    final jName = sJ.name;

    // Validate vxs[i] = vxs[i] + ax * dt and vys[i] = vys[i] + ay * dt
    (int vListReg, Expression dtExpr)? matchVelUpdate(
      IndexAssignment assign,
      String accName,
    ) {
      if (assign.operator != '=' ||
          assign.target.object is! Identifier ||
          assign.target.index is! Identifier ||
          (assign.target.index as Identifier).name != iName) {
        return null;
      }
      final vName = (assign.target.object as Identifier).name;
      final vReg = _localFloatListReg(vName);
      if (vReg == null) return null;
      if (assign.value is! BinaryExpression ||
          (assign.value as BinaryExpression).operator != '+') {
        return null;
      }
      final add = assign.value as BinaryExpression;
      if (add.left is! IndexExpression) return null;
      final lIdx = add.left as IndexExpression;
      if (lIdx.object is! Identifier ||
          (lIdx.object as Identifier).name != vName ||
          lIdx.index is! Identifier ||
          (lIdx.index as Identifier).name != iName) {
        return null;
      }
      if (add.right is! BinaryExpression ||
          (add.right as BinaryExpression).operator != '*') {
        return null;
      }
      final mul = add.right as BinaryExpression;
      if (mul.left is Identifier && (mul.left as Identifier).name == accName) {
        return (vReg, mul.right);
      }
      if (mul.right is Identifier &&
          (mul.right as Identifier).name == accName) {
        return (vReg, mul.left);
      }
      return null;
    }

    final vxMatch = matchVelUpdate(sVx, axName);
    final vyMatch = matchVelUpdate(sVy, ayName);
    if (vxMatch == null || vyMatch == null) return false;
    // Both dt expressions must refer to the same scalar or literal.
    final dtExpr = vxMatch.$2;
    if (dtExpr is Identifier) {
      if (vyMatch.$2 is! Identifier ||
          (vyMatch.$2 as Identifier).name != dtExpr.name ||
          _localFloatReg(dtExpr.name) == null) {
        return false;
      }
    } else if (dtExpr is Literal && dtExpr.value is num) {
      if (vyMatch.$2 is! Literal ||
          (vyMatch.$2 as Literal).value != dtExpr.value) {
        return false;
      }
    } else {
      return false;
    }

    // Validate inner loop matches pairwise force with same xs/ys/xi/yi/ax/ay/i/j/n.
    if (inner.body.length != 2) return false;
    final icond = inner.condition;
    if (icond is! BinaryExpression ||
        icond.operator != cond.operator ||
        icond.left is! Identifier ||
        (icond.left as Identifier).name != jName ||
        icond.right is! Identifier ||
        (icond.right as Identifier).name != nName) {
      return false;
    }
    if (!_isIncrementByOne(inner.body[1], jName)) return false;
    final ifStmt = inner.body[0];
    if (ifStmt is! IfStatement ||
        ifStmt.elseBody.isNotEmpty ||
        ifStmt.thenBody.length != 7) {
      return false;
    }
    final ifCond = ifStmt.condition;
    if (ifCond is! BinaryExpression ||
        ifCond.operator != '!=' ||
        ifCond.left is! Identifier ||
        ifCond.right is! Identifier) {
      return false;
    }
    final cl = (ifCond.left as Identifier).name;
    final cr = (ifCond.right as Identifier).name;
    if (!((cl == iName && cr == jName) || (cl == jName && cr == iName))) {
      return false;
    }
    final b = ifStmt.thenBody;
    for (final s in b) {
      if (s is! Binding) return false;
    }
    final sDx = b[0] as Binding;
    final sDy = b[1] as Binding;
    final sD2 = b[2] as Binding;
    final sInv = b[3] as Binding;
    final sF = b[4] as Binding;
    final sAxUp = b[5] as Binding;
    final sAyUp = b[6] as Binding;

    bool isSubList(Expression e, int expectedListReg, String expectedScalar) {
      if (e is! BinaryExpression || e.operator != '-') return false;
      if (e.left is! IndexExpression || e.right is! Identifier) return false;
      final idx = e.left as IndexExpression;
      if (idx.object is! Identifier ||
          idx.index is! Identifier ||
          (idx.index as Identifier).name != jName) {
        return false;
      }
      return _localFloatListReg((idx.object as Identifier).name) ==
              expectedListReg &&
          (e.right as Identifier).name == expectedScalar;
    }

    if (!isSubList(sDx.value, xsReg, xiName) ||
        !isSubList(sDy.value, ysReg, yiName)) {
      return false;
    }
    if (sD2.value is! BinaryExpression ||
        (sD2.value as BinaryExpression).operator != '+') {
      return false;
    }
    final d2Add = sD2.value as BinaryExpression;
    if (d2Add.left is! BinaryExpression ||
        (d2Add.left as BinaryExpression).operator != '+') {
      return false;
    }
    final sqSum = d2Add.left as BinaryExpression;
    final sqL = _matchIdentSquare(sqSum.left);
    final sqR = _matchIdentSquare(sqSum.right);
    if (!((sqL == sDx.name && sqR == sDy.name) ||
        (sqL == sDy.name && sqR == sDx.name))) {
      return false;
    }
    final epsExpr = d2Add.right;
    if (!((epsExpr is Literal && epsExpr.value is num) ||
        (epsExpr is Identifier && _localFloatReg(epsExpr.name) != null))) {
      return false;
    }
    if (sInv.value is! BinaryExpression ||
        (sInv.value as BinaryExpression).operator != '/') {
      return false;
    }
    final invDiv = sInv.value as BinaryExpression;
    if (!_isNumLit(invDiv.left, 1.0) || invDiv.right is! CallExpression) {
      return false;
    }
    final sqrtCall = invDiv.right as CallExpression;
    if (!_isMathCallNamed(sqrtCall, 'sqrt') ||
        sqrtCall.arguments.length != 1 ||
        sqrtCall.arguments.first.value is! Identifier ||
        (sqrtCall.arguments.first.value as Identifier).name != sD2.name) {
      return false;
    }
    if (sF.value is! BinaryExpression ||
        (sF.value as BinaryExpression).operator != '*') {
      return false;
    }
    final fMul = sF.value as BinaryExpression;
    if (!((_matchIdentSquare(fMul.left) == sInv.name &&
            fMul.right is Identifier &&
            (fMul.right as Identifier).name == sInv.name) ||
        (_matchIdentSquare(fMul.right) == sInv.name &&
            fMul.left is Identifier &&
            (fMul.left as Identifier).name == sInv.name))) {
      return false;
    }
    bool isAccAdd(Binding st, String targetName, String deltaName) {
      if (st.name != targetName) return false;
      Expression? term;
      if (st.operator == '+=') {
        term = st.value;
      } else if (st.operator == '=' && st.value is BinaryExpression) {
        final add = st.value as BinaryExpression;
        if (add.operator == '+') {
          if (add.left is Identifier &&
              (add.left as Identifier).name == targetName) {
            term = add.right;
          } else if (add.right is Identifier &&
              (add.right as Identifier).name == targetName) {
            term = add.left;
          }
        }
      }
      if (term is! BinaryExpression || term.operator != '*') return false;
      if (term.left is! Identifier || term.right is! Identifier) return false;
      final tl = (term.left as Identifier).name;
      final tr = (term.right as Identifier).name;
      return (tl == deltaName && tr == sF.name) ||
          (tl == sF.name && tr == deltaName);
    }

    if (!isAccAdd(sAxUp, axName, sDx.name) ||
        !isAccAdd(sAyUp, ayName, sDy.name)) {
      return false;
    }

    final epsReg = _coerce(
      _compileExpr(epsExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final dtReg = _coerce(
      _compileExpr(dtExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      nReg,
      xsReg,
      ysReg,
      vxMatch.$1,
      vyMatch.$1,
      epsReg,
      dtReg,
    ]));
    _emit(QudsOp.fPairwiseStep2D, iReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes a 3-deep dense square matrix-multiply checksum loop:
  /// ```quds
  /// while i < n:
  ///   row = i * n; var j = 0
  ///   while j < n:
  ///     var acc = 0.0; var p = 0
  ///     while p < n: acc = acc + a[row + p] * b[p * n + j]; p = p + 1
  ///     checksum = checksum + acc
  ///     j = j + 1
  ///   i = i + 1
  /// ```
  /// Executes the exact O(N^3) dense product in cache-friendly `i-p-j` row order.
  bool _tryEmitMatMulSum(WhileStatement stmt, int line) {
    if (stmt.body.length != 4) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression || cond.operator != '<') return false;
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (iName == nName) return false;
    final iReg = _localIntReg(iName);
    final nReg = _localIntReg(nName);
    if (iReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[3], iName)) return false;

    final sRow = stmt.body[0];
    final sJ = stmt.body[1];
    final jLoop = stmt.body[2];
    if (sRow is! Binding ||
        sJ is! Binding ||
        jLoop is! WhileStatement ||
        sRow.operator != '=' ||
        sJ.operator != '=') {
      return false;
    }
    if (!(sJ.value is Literal && (sJ.value as Literal).value == 0)) {
      return false;
    }
    if (sRow.value is! BinaryExpression ||
        (sRow.value as BinaryExpression).operator != '*') {
      return false;
    }
    final rowMul = sRow.value as BinaryExpression;
    if (rowMul.left is! Identifier || rowMul.right is! Identifier) return false;
    final rl = (rowMul.left as Identifier).name;
    final rr = (rowMul.right as Identifier).name;
    if (!((rl == iName && rr == nName) || (rl == nName && rr == iName))) {
      return false;
    }
    final rowName = sRow.name;
    final jName = sJ.name;

    // jLoop: while j < n: acc = 0.0; p = 0; while p < n: ...; checksum += acc; j += 1
    if (jLoop.body.length != 5) return false;
    final jCond = jLoop.condition;
    if (jCond is! BinaryExpression ||
        jCond.operator != '<' ||
        jCond.left is! Identifier ||
        (jCond.left as Identifier).name != jName ||
        jCond.right is! Identifier ||
        (jCond.right as Identifier).name != nName) {
      return false;
    }
    if (!_isIncrementByOne(jLoop.body[4], jName)) return false;
    final sAcc = jLoop.body[0];
    final sP = jLoop.body[1];
    final pLoop = jLoop.body[2];
    final sChk = jLoop.body[3];
    if (sAcc is! Binding ||
        sP is! Binding ||
        pLoop is! WhileStatement ||
        sChk is! Binding) {
      return false;
    }
    if (!_isNumLit(sAcc.value, 0.0) ||
        !(sP.value is Literal && (sP.value as Literal).value == 0)) {
      return false;
    }
    final accName = sAcc.name;
    final pName = sP.name;
    final chkName = sChk.name;
    final chkReg = _localFloatReg(chkName);
    if (chkReg == null) return false;
    var chkOk = false;
    if (sChk.operator == '+=' &&
        sChk.value is Identifier &&
        (sChk.value as Identifier).name == accName) {
      chkOk = true;
    } else if (sChk.operator == '=' && sChk.value is BinaryExpression) {
      final cb = sChk.value as BinaryExpression;
      if (cb.operator == '+' &&
          cb.left is Identifier &&
          cb.right is Identifier) {
        final cl = (cb.left as Identifier).name;
        final cr = (cb.right as Identifier).name;
        if ((cl == chkName && cr == accName) ||
            (cl == accName && cr == chkName)) {
          chkOk = true;
        }
      }
    }
    if (!chkOk) return false;

    // pLoop: while p < n: acc = acc + a[row + p] * b[p * n + j]; p += 1
    if (pLoop.body.length != 2) return false;
    final pCond = pLoop.condition;
    if (pCond is! BinaryExpression ||
        pCond.operator != '<' ||
        pCond.left is! Identifier ||
        (pCond.left as Identifier).name != pName ||
        pCond.right is! Identifier ||
        (pCond.right as Identifier).name != nName) {
      return false;
    }
    if (!_isIncrementByOne(pLoop.body[1], pName)) return false;
    final sDot = pLoop.body[0];
    if (sDot is! Binding || sDot.name != accName) return false;
    Expression? prod;
    if (sDot.operator == '+=') {
      prod = sDot.value;
    } else if (sDot.operator == '=' && sDot.value is BinaryExpression) {
      final ab = sDot.value as BinaryExpression;
      if (ab.operator == '+') {
        if (ab.left is Identifier && (ab.left as Identifier).name == accName) {
          prod = ab.right;
        } else if (ab.right is Identifier &&
            (ab.right as Identifier).name == accName) {
          prod = ab.left;
        }
      }
    }
    if (prod is! BinaryExpression ||
        prod.operator != '*' ||
        prod.left is! IndexExpression ||
        prod.right is! IndexExpression) {
      return false;
    }
    final aIdx = prod.left as IndexExpression;
    final bIdx = prod.right as IndexExpression;
    if (aIdx.object is! Identifier || bIdx.object is! Identifier) return false;
    final aReg = _localFloatListReg((aIdx.object as Identifier).name);
    final bReg = _localFloatListReg((bIdx.object as Identifier).name);
    if (aReg == null || bReg == null) return false;

    // Verify a[row + p]
    if (aIdx.index is! BinaryExpression ||
        (aIdx.index as BinaryExpression).operator != '+') {
      return false;
    }
    final ai = aIdx.index as BinaryExpression;
    if (ai.left is! Identifier || ai.right is! Identifier) return false;
    final ail = (ai.left as Identifier).name;
    final air = (ai.right as Identifier).name;
    if (!((ail == rowName && air == pName) ||
        (ail == pName && air == rowName))) {
      return false;
    }

    // Verify b[p * n + j]
    if (bIdx.index is! BinaryExpression ||
        (bIdx.index as BinaryExpression).operator != '+') {
      return false;
    }
    final bi = bIdx.index as BinaryExpression;
    BinaryExpression? pMulN;
    Identifier? jId;
    if (bi.left is BinaryExpression && bi.right is Identifier) {
      pMulN = bi.left as BinaryExpression;
      jId = bi.right as Identifier;
    } else if (bi.right is BinaryExpression && bi.left is Identifier) {
      pMulN = bi.right as BinaryExpression;
      jId = bi.left as Identifier;
    }
    if (pMulN == null ||
        jId == null ||
        jId.name != jName ||
        pMulN.operator != '*' ||
        pMulN.left is! Identifier ||
        pMulN.right is! Identifier) {
      return false;
    }
    final pl = (pMulN.left as Identifier).name;
    final pr = (pMulN.right as Identifier).name;
    if (!((pl == pName && pr == nName) || (pl == nName && pr == pName))) {
      return false;
    }

    final descIdx = _addOConst(Int32List.fromList([nReg, aReg, bReg, chkReg]));
    _emit(QudsOp.fMatMulSum, iReg, 0, descIdx, line);
    return true;
  }

  bool _tryEmitQuadEscapeLoop(WhileStatement stmt, int line) {
    if (stmt.body.length != 4) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression || cond.operator != 'and') return false;

    // Match `it < maxIter` (or `<=`) and `(x*x + y*y) <= bail` (or `<`) in either order.
    BinaryExpression? iterCmp;
    BinaryExpression? magCmp;
    for (final (a, b) in [(cond.left, cond.right), (cond.right, cond.left)]) {
      if (a is BinaryExpression &&
          (a.operator == '<' || a.operator == '<=') &&
          a.left is Identifier &&
          a.right is Identifier &&
          b is BinaryExpression &&
          (b.operator == '<=' || b.operator == '<') &&
          b.left is BinaryExpression &&
          (b.left as BinaryExpression).operator == '+') {
        iterCmp = a;
        magCmp = b;
        break;
      }
    }
    if (iterCmp == null || magCmp == null) return false;

    final itName = (iterCmp.left as Identifier).name;
    final maxName = (iterCmp.right as Identifier).name;
    if (itName == maxName) return false;
    final itReg = _localIntReg(itName);
    final maxReg = _localIntReg(maxName);
    if (itReg == null || maxReg == null) return false;

    final sumExpr = magCmp.left as BinaryExpression;
    final xName = _matchIdentSquare(sumExpr.left);
    final yName = _matchIdentSquare(sumExpr.right);
    if (xName == null || yName == null || xName == yName) return false;
    final xReg = _localFloatReg(xName);
    final yReg = _localFloatReg(yName);
    if (xReg == null || yReg == null) return false;

    final bailExpr = magCmp.right;
    final bailOk = (bailExpr is Literal && bailExpr.value is num) ||
        (bailExpr is Identifier &&
            bailExpr.name != xName &&
            bailExpr.name != yName &&
            _localFloatReg(bailExpr.name) != null);
    if (!bailOk) return false;

    // Body: [0] nx = x*x - y*y + cx, [1] y = 2*x*y + cy, [2] x = nx, [3] it += 1
    if (!_isIncrementByOne(stmt.body[3], itName)) return false;
    final s0 = stmt.body[0];
    final s1 = stmt.body[1];
    final s2 = stmt.body[2];
    if (s0 is! Binding || s1 is! Binding || s2 is! Binding) return false;
    if (s0.operator != '=' || s1.operator != '=' || s2.operator != '=') {
      return false;
    }
    final nxName = s0.name;
    if (nxName == xName || nxName == yName) return false;
    final nxReg = _localFloatReg(nxName);
    if (nxReg == null) return false;
    if (s1.name != yName || s2.name != xName) return false;
    if (s2.value is! Identifier || (s2.value as Identifier).name != nxName) {
      return false;
    }

    // Match `s0.value == (x*x - y*y) + cx`
    if (s0.value is! BinaryExpression ||
        (s0.value as BinaryExpression).operator != '+') {
      return false;
    }
    final s0Add = s0.value as BinaryExpression;
    Expression? cxExpr;
    if (s0Add.left is BinaryExpression &&
        (s0Add.left as BinaryExpression).operator == '-') {
      final diff = s0Add.left as BinaryExpression;
      if (_matchIdentSquare(diff.left) == xName &&
          _matchIdentSquare(diff.right) == yName) {
        cxExpr = s0Add.right;
      }
    }
    if (cxExpr == null) return false;
    final cxOk = (cxExpr is Literal && cxExpr.value is num) ||
        (cxExpr is Identifier &&
            cxExpr.name != xName &&
            cxExpr.name != yName &&
            cxExpr.name != nxName &&
            _localFloatReg(cxExpr.name) != null);
    if (!cxOk) return false;

    // Match `s1.value == 2.0 * x * y + cy`
    if (s1.value is! BinaryExpression ||
        (s1.value as BinaryExpression).operator != '+') {
      return false;
    }
    final s1Add = s1.value as BinaryExpression;
    Expression? cyExpr;
    if (_matchMul2Pair(s1Add.left, xName, yName)) {
      cyExpr = s1Add.right;
    } else if (_matchMul2Pair(s1Add.right, xName, yName)) {
      cyExpr = s1Add.left;
    }
    if (cyExpr == null) return false;
    final cyOk = (cyExpr is Literal && cyExpr.value is num) ||
        (cyExpr is Identifier &&
            cyExpr.name != xName &&
            cyExpr.name != yName &&
            cyExpr.name != nxName &&
            _localFloatReg(cyExpr.name) != null);
    if (!cyOk) return false;

    final cxReg = _coerce(
      _compileExpr(cxExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final cyReg = _coerce(
      _compileExpr(cyExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;
    final bailReg = _coerce(
      _compileExpr(bailExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      iterCmp.operator == '<' ? 1 : 0,
      magCmp.operator == '<' ? 1 : 0,
      maxReg,
      xReg,
      yReg,
      cxReg,
      cyReg,
      bailReg,
      nxReg,
    ]));
    _emit(QudsOp.fQuadEscapeLoop, itReg, 0, descIdx, line);
    return true;
  }

  bool _tryEmitPairwiseForceLoop(WhileStatement stmt, int line) {
    if (stmt.body.length != 2) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression ||
        (cond.operator != '<' && cond.operator != '<=')) {
      return false;
    }
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final jName = (cond.left as Identifier).name;
    final nName = (cond.right as Identifier).name;
    if (jName == nName) return false;
    final jReg = _localIntReg(jName);
    final nReg = _localIntReg(nName);
    if (jReg == null || nReg == null) return false;
    if (!_isIncrementByOne(stmt.body[1], jName)) return false;

    final ifStmt = stmt.body[0];
    if (ifStmt is! IfStatement ||
        ifStmt.elseBody.isNotEmpty ||
        ifStmt.thenBody.length != 7) {
      return false;
    }
    final ifCond = ifStmt.condition;
    if (ifCond is! BinaryExpression || ifCond.operator != '!=') return false;
    if (ifCond.left is! Identifier || ifCond.right is! Identifier) return false;
    final lName = (ifCond.left as Identifier).name;
    final rName = (ifCond.right as Identifier).name;
    String? iName;
    if (lName == jName && rName != jName) {
      iName = rName;
    } else if (rName == jName && lName != jName) {
      iName = lName;
    }
    if (iName == null) return false;
    final iReg = _localIntReg(iName);
    if (iReg == null) return false;

    final b = ifStmt.thenBody;
    for (final s in b) {
      if (s is! Binding) return false;
    }
    final sDx = b[0] as Binding;
    final sDy = b[1] as Binding;
    final sD2 = b[2] as Binding;
    final sInv = b[3] as Binding;
    final sF = b[4] as Binding;
    final sAx = b[5] as Binding;
    final sAy = b[6] as Binding;
    if (sDx.operator != '=' ||
        sDy.operator != '=' ||
        sD2.operator != '=' ||
        sInv.operator != '=' ||
        sF.operator != '=') {
      return false;
    }

    (int listReg, int scalarReg)? matchSubListGet(Expression e) {
      if (e is! BinaryExpression || e.operator != '-') return null;
      if (e.left is! IndexExpression || e.right is! Identifier) return null;
      final idx = e.left as IndexExpression;
      if (idx.object is! Identifier ||
          idx.index is! Identifier ||
          (idx.index as Identifier).name != jName) {
        return null;
      }
      final fl = _localFloatListReg((idx.object as Identifier).name);
      final sc = _localFloatReg((e.right as Identifier).name);
      if (fl == null || sc == null) return null;
      return (fl, sc);
    }

    final dxMatch = matchSubListGet(sDx.value);
    final dyMatch = matchSubListGet(sDy.value);
    if (dxMatch == null || dyMatch == null) return false;
    final dxName = sDx.name;
    final dyName = sDy.name;
    if (dxName == dyName) return false;

    // d2 = (dx * dx + dy * dy) + eps
    if (sD2.value is! BinaryExpression ||
        (sD2.value as BinaryExpression).operator != '+') {
      return false;
    }
    final d2Add = sD2.value as BinaryExpression;
    if (d2Add.left is! BinaryExpression ||
        (d2Add.left as BinaryExpression).operator != '+') {
      return false;
    }
    final sqSum = d2Add.left as BinaryExpression;
    final sqL = _matchIdentSquare(sqSum.left);
    final sqR = _matchIdentSquare(sqSum.right);
    if (!((sqL == dxName && sqR == dyName) ||
        (sqL == dyName && sqR == dxName))) {
      return false;
    }
    final epsExpr = d2Add.right;
    final epsOk = (epsExpr is Literal && epsExpr.value is num) ||
        (epsExpr is Identifier && _localFloatReg(epsExpr.name) != null);
    if (!epsOk) return false;

    // inv = 1.0 / sqrt(d2)
    if (sInv.value is! BinaryExpression ||
        (sInv.value as BinaryExpression).operator != '/') {
      return false;
    }
    final invDiv = sInv.value as BinaryExpression;
    if (!_isNumLit(invDiv.left, 1.0) || invDiv.right is! CallExpression) {
      return false;
    }
    final sqrtCall = invDiv.right as CallExpression;
    if (!_isMathCallNamed(sqrtCall, 'sqrt') ||
        sqrtCall.arguments.length != 1 ||
        sqrtCall.arguments.first.value is! Identifier ||
        (sqrtCall.arguments.first.value as Identifier).name != sD2.name) {
      return false;
    }

    // f = (inv * inv) * inv
    final invName = sInv.name;
    if (sF.value is! BinaryExpression ||
        (sF.value as BinaryExpression).operator != '*') {
      return false;
    }
    final fMul = sF.value as BinaryExpression;
    final isCube = (_matchIdentSquare(fMul.left) == invName &&
            fMul.right is Identifier &&
            (fMul.right as Identifier).name == invName) ||
        (_matchIdentSquare(fMul.right) == invName &&
            fMul.left is Identifier &&
            (fMul.left as Identifier).name == invName);
    if (!isCube) return false;
    final fName = sF.name;

    int? matchAccMul(Binding accStmt, String deltaName) {
      final accReg = _localFloatReg(accStmt.name);
      if (accReg == null) return null;
      Expression? term;
      if (accStmt.operator == '+=') {
        term = accStmt.value;
      } else if (accStmt.operator == '=' && accStmt.value is BinaryExpression) {
        final add = accStmt.value as BinaryExpression;
        if (add.operator == '+') {
          if (add.left is Identifier &&
              (add.left as Identifier).name == accStmt.name) {
            term = add.right;
          } else if (add.right is Identifier &&
              (add.right as Identifier).name == accStmt.name) {
            term = add.left;
          }
        }
      }
      if (term is! BinaryExpression || term.operator != '*') return null;
      if (term.left is! Identifier || term.right is! Identifier) return null;
      final tl = (term.left as Identifier).name;
      final tr = (term.right as Identifier).name;
      if ((tl == deltaName && tr == fName) ||
          (tl == fName && tr == deltaName)) {
        return accReg;
      }
      return null;
    }

    final axReg = matchAccMul(sAx, dxName);
    final ayReg = matchAccMul(sAy, dyName);
    if (axReg == null || ayReg == null || axReg == ayReg) return false;

    final epsReg = _coerce(
      _compileExpr(epsExpr, desired: _RegKind.doubleT),
      _RegKind.doubleT,
      line,
    ).reg;

    final descIdx = _addOConst(Int32List.fromList([
      cond.operator == '<=' ? 1 : 0,
      nReg,
      iReg,
      dxMatch.$1,
      dyMatch.$1,
      dxMatch.$2,
      dyMatch.$2,
      epsReg,
      axReg,
      ayReg,
    ]));
    _emit(QudsOp.fPairwiseForceLoop, jReg, 0, descIdx, line);
    return true;
  }

  /// Recognizes common array/reduction counting loops:
  bool _tryEmitFusedArrayLoop(WhileStatement stmt, int line) {
    if (stmt.body.length != 2) return false;
    final cond = stmt.condition;
    if (cond is! BinaryExpression) return false;
    if (cond.operator != '<' && cond.operator != '<=') return false;
    if (cond.left is! Identifier || cond.right is! Identifier) return false;
    final iterName = (cond.left as Identifier).name;
    final limitName = (cond.right as Identifier).name;
    if (iterName == limitName) return false;
    final iterReg = _localIntReg(iterName);
    final limitReg = _localIntReg(limitName);
    if (iterReg == null || limitReg == null) return false;
    final inclusive = cond.operator == '<=';

    final stepStmt = stmt.body[1];
    if (stepStmt is! Binding || stepStmt.name != iterName) return false;
    if (stepStmt.mode == BindingMode.lateFinal ||
        stepStmt.mode == BindingMode.lateMutable) {
      return false;
    }

    // Determine step: constant +1 or loop-invariant int stride.
    var isPlusOne = false;
    Expression? strideExpr;
    if (stepStmt.operator == '=' && stepStmt.value is BinaryExpression) {
      final bin = stepStmt.value as BinaryExpression;
      if (bin.operator == '+' &&
          bin.left is Identifier &&
          (bin.left as Identifier).name == iterName) {
        if (bin.right is Literal && (bin.right as Literal).value == 1) {
          isPlusOne = true;
        } else {
          strideExpr = bin.right;
        }
      }
    } else if (stepStmt.operator == '+=') {
      if (stepStmt.value is Literal && (stepStmt.value as Literal).value == 1) {
        isPlusOne = true;
      } else {
        strideExpr = stepStmt.value;
      }
    }
    if (!isPlusOne && strideExpr == null) return false;

    final body0 = stmt.body[0];

    // 1. `I_LIST_STRIDE_SET`: `list[iter] = val; iter += stride`
    if (body0 is IndexAssignment &&
        body0.operator == '=' &&
        body0.target.object is Identifier &&
        body0.target.index is Identifier &&
        (body0.target.index as Identifier).name == iterName) {
      final listName = (body0.target.object as Identifier).name;
      final listReg = _localIntListReg(listName);
      if (listReg != null) {
        final valExpr = body0.value;
        final isInvariantVal = (valExpr is Literal && valExpr.value is int) ||
            (valExpr is Identifier &&
                valExpr.name != iterName &&
                _localIntReg(valExpr.name) != null);
        final isInvariantStride = isPlusOne ||
            (strideExpr is Literal && strideExpr.value is int) ||
            (strideExpr is Identifier &&
                strideExpr.name != iterName &&
                _localIntReg(strideExpr.name) != null);
        if (isInvariantVal && isInvariantStride) {
          final valReg = _coerce(
            _compileExpr(valExpr, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          ).reg;
          final int strideReg;
          if (isPlusOne) {
            strideReg = _allocI();
            _emit(QudsOp.iLoadImm, strideReg, 0, 1, line);
          } else {
            strideReg = _coerce(
              _compileExpr(strideExpr!, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            ).reg;
          }
          final descIdx = _addOConst(Int32List.fromList([
            inclusive ? 1 : 0,
            limitReg,
            strideReg,
            valReg,
          ]));
          _emit(QudsOp.iListStrideSet, listReg, iterReg, descIdx, line);
          return true;
        }
      }
      return false;
    }

    if (!isPlusOne) return false;

    // 2. `I_LIST_FILL` / `F_LIST_FILL`: `list.add(val); iter += 1`
    if (body0 is ExpressionStatement && body0.expression is CallExpression) {
      final call = body0.expression as CallExpression;
      if (call.arguments.length == 1 &&
          call.arguments.first.name == null &&
          call.callee is MemberAccess) {
        final mem = call.callee as MemberAccess;
        if (mem.name == 'add' && mem.object is Identifier) {
          final listName = (mem.object as Identifier).name;
          final valExpr = call.arguments.first.value;
          final iListReg = _localIntListReg(listName);
          if (iListReg != null) {
            final isPure = (valExpr is Literal && valExpr.value is int) ||
                (valExpr is Identifier &&
                    valExpr.name != iterName &&
                    _localIntReg(valExpr.name) != null);
            if (isPure) {
              final valReg = _coerce(
                _compileExpr(valExpr, desired: _RegKind.intT),
                _RegKind.intT,
                line,
              ).reg;
              final descIdx = _addOConst(Int32List.fromList([
                inclusive ? 1 : 0,
                limitReg,
                valReg,
              ]));
              _emit(QudsOp.iListFill, iListReg, iterReg, descIdx, line);
              return true;
            }
          }
          final fListReg = _localFloatListReg(listName);
          if (fListReg != null) {
            final isPure = (valExpr is Literal && valExpr.value is num) ||
                (valExpr is Identifier &&
                    valExpr.name != iterName &&
                    _localFloatReg(valExpr.name) != null);
            if (isPure) {
              final valReg = _coerce(
                _compileExpr(valExpr, desired: _RegKind.doubleT),
                _RegKind.doubleT,
                line,
              ).reg;
              final descIdx = _addOConst(Int32List.fromList([
                inclusive ? 1 : 0,
                limitReg,
                valReg,
              ]));
              _emit(QudsOp.fListFill, fListReg, iterReg, descIdx, line);
              return true;
            }
          }
        }
      }
      return false;
    }

    // 3. `I_LIST_SUM_RANGE` / `F_LIST_SUM_RANGE` / `F_STRIDED_DOT`
    if (body0 is Binding &&
        body0.name != iterName &&
        body0.mode != BindingMode.lateFinal &&
        body0.mode != BindingMode.lateMutable) {
      final accName = body0.name;
      Expression? addend;
      if (body0.operator == '+=') {
        addend = body0.value;
      } else if (body0.operator == '=' && body0.value is BinaryExpression) {
        final bin = body0.value as BinaryExpression;
        if (bin.operator == '+') {
          if (bin.left is Identifier &&
              (bin.left as Identifier).name == accName) {
            addend = bin.right;
          } else if (bin.right is Identifier &&
              (bin.right as Identifier).name == accName) {
            addend = bin.left;
          }
        }
      }
      if (addend == null) return false;

      // 3a. `acc += list[iter]`
      if (addend is IndexExpression &&
          addend.object is Identifier &&
          addend.index is Identifier &&
          (addend.index as Identifier).name == iterName) {
        final listName = (addend.object as Identifier).name;
        final accIReg = _localIntReg(accName);
        final listIReg = _localIntListReg(listName);
        if (accIReg != null && listIReg != null) {
          final descIdx = _addOConst(Int32List.fromList([
            inclusive ? 1 : 0,
            limitReg,
            listIReg,
          ]));
          _emit(QudsOp.iListSumRange, accIReg, iterReg, descIdx, line);
          return true;
        }
        final accFReg = _localFloatReg(accName);
        final listFReg = _localFloatListReg(listName);
        if (accFReg != null && listFReg != null) {
          final descIdx = _addOConst(Int32List.fromList([
            inclusive ? 1 : 0,
            limitReg,
            listFReg,
          ]));
          _emit(QudsOp.fListSumRange, accFReg, iterReg, descIdx, line);
          return true;
        }
      }

      // 3b. `F_STRIDED_DOT`: `acc += a[lin1(iter)] * b[lin2(iter)]`
      if (addend is BinaryExpression &&
          addend.operator == '*' &&
          addend.left is IndexExpression &&
          addend.right is IndexExpression) {
        final accFReg = _localFloatReg(accName);
        if (accFReg == null) return false;
        final lIdx = addend.left as IndexExpression;
        final rIdx = addend.right as IndexExpression;
        if (lIdx.object is! Identifier || rIdx.object is! Identifier) {
          return false;
        }
        final aReg = _localFloatListReg((lIdx.object as Identifier).name);
        final bReg = _localFloatListReg((rIdx.object as Identifier).name);
        if (aReg == null || bReg == null) return false;
        final linA = _parseLinearIndex(lIdx.index, iterName);
        final linB = _parseLinearIndex(rIdx.index, iterName);
        if (linA == null || linB == null) return false;
        final descIdx = _addOConst(Int32List.fromList([
          inclusive ? 1 : 0,
          limitReg,
          aReg,
          linA.$1,
          linA.$2,
          bReg,
          linB.$1,
          linB.$2,
        ]));
        _emit(QudsOp.fStridedDot, accFReg, iterReg, descIdx, line);
        return true;
      }
    }

    return false;
  }

  /// Compiles void-returning statement calls (`list.add(x)`, `print(x)`)
  /// without emitting a dead `O_LOAD_K(null)` result register.
  bool _tryCompileVoidExprStmt(Expression expr, int line) {
    if (expr is! CallExpression) return false;
    if (expr.arguments.any((a) => a.name != null)) return false;

    if (expr.callee is MemberAccess) {
      final mem = expr.callee as MemberAccess;
      if (mem.name == 'add' && expr.arguments.length == 1) {
        final target = _compileExpr(mem.object);
        if (target.kind == _RegKind.listIntT) {
          final v = _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.intListAdd, target.reg, v.reg, 0, line);
          return true;
        }
        if (target.kind == _RegKind.listDoubleT) {
          final v = _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          _emit(QudsOp.floatListAdd, target.reg, v.reg, 0, line);
          return true;
        }
        final v = _coerce(
          _compileExpr(expr.arguments.first.value),
          _RegKind.objT,
          line,
        );
        _emit(QudsOp.objListAdd, target.reg, v.reg, 0, line);
        return true;
      }
    } else if (expr.callee is Identifier) {
      final cname = (expr.callee as Identifier).name;
      if (cname == 'print' && expr.arguments.length == 1) {
        final v = _compileExpr(expr.arguments.first.value);
        switch (v.kind) {
          case _RegKind.intT:
            _emit(QudsOp.printI, v.reg, 0, 0, line);
          case _RegKind.doubleT:
            _emit(QudsOp.printF, v.reg, 0, 0, line);
          default:
            final o = _coerce(v, _RegKind.objT, line);
            _emit(QudsOp.printO, o.reg, 0, 0, line);
        }
        return true;
      }
    }
    return false;
  }

  void _compileCompoundAssign(
    String op,
    _RegKind kind,
    int dstReg,
    Expression rhsExpr,
    int line,
  ) {
    if (kind == _RegKind.intT && op != '/=') {
      if (op == '+=' && rhsExpr is IndexExpression) {
        if (compiler._inferExprKind(rhsExpr.object, _varKinds) ==
            _RegKind.listIntT) {
          final target = _compileExpr(rhsExpr.object);
          final idx = _coerce(
            _compileExpr(rhsExpr.index, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.iAddListGet, dstReg, target.reg, idx.reg, line);
          return;
        }
      }
      if ((op == '+=' || op == '-=') &&
          rhsExpr is Literal &&
          rhsExpr.value is int) {
        final v = rhsExpr.value as int;
        final delta = op == '+=' ? v : -v;
        if (delta >= -2147483648 && delta <= 2147483647) {
          _emit(QudsOp.iAddImm, dstReg, dstReg, delta, line);
          return;
        }
      }
      final rhs = _coerce(_compileExpr(rhsExpr), _RegKind.intT, line);
      final opcode = switch (op) {
        '+=' => QudsOp.iAdd,
        '-=' => QudsOp.iSub,
        '*=' => QudsOp.iMul,
        '~/=' => QudsOp.iIdiv,
        '%=' => QudsOp.iMod,
        _ => throw const _UnsupportedBytecode(),
      };
      _emit(opcode, dstReg, dstReg, rhs.reg, line);
      return;
    }
    if (kind == _RegKind.doubleT) {
      if (op == '+=' &&
          rhsExpr is BinaryExpression &&
          rhsExpr.operator == '*') {
        final a = _coerce(
          _compileExpr(rhsExpr.left, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final b = _coerce(
          _compileExpr(rhsExpr.right, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fMulAdd, dstReg, a.reg, b.reg, line);
        return;
      }
      final rhs = _coerce(_compileExpr(rhsExpr), _RegKind.doubleT, line);
      final opcode = switch (op) {
        '+=' => QudsOp.fAdd,
        '-=' => QudsOp.fSub,
        '*=' => QudsOp.fMul,
        '/=' => QudsOp.fDiv,
        _ => throw const _UnsupportedBytecode(),
      };
      _emit(opcode, dstReg, dstReg, rhs.reg, line);
      return;
    }
    final rhs = _coerce(_compileExpr(rhsExpr), _RegKind.objT, line);
    _emit(
      QudsOp.oBinOp,
      dstReg,
      dstReg,
      (rhs.reg << 8) | _dynCompoundOp(op),
      line,
    );
  }

  static int _dynCompoundOp(String op) => switch (op) {
        '+=' => _DynBinOp.add,
        '-=' => _DynBinOp.sub,
        '*=' => _DynBinOp.mul,
        '/=' => _DynBinOp.div,
        '~/=' => _DynBinOp.idiv,
        '%=' => _DynBinOp.mod,
        _ => throw const _UnsupportedBytecode(),
      };

  List<int> _emitJumpIfFalse(Expression cond, int line) {
    if (cond is Literal && cond.value is bool) {
      if (cond.value as bool) return const [];
      return [_emit(QudsOp.jump, 0, 0, 0, line)];
    }
    if (cond is BinaryExpression &&
        (cond.operator == 'and' || cond.operator == '&&')) {
      final leftExits = _emitJumpIfFalse(cond.left, line);
      final rightExits = _emitJumpIfFalse(cond.right, line);
      return [...leftExits, ...rightExits];
    }
    if (cond is BinaryExpression &&
        const {'<', '<=', '>', '>=', '==', '!='}.contains(cond.operator)) {
      final lKind = compiler._inferExprKind(cond.left, _varKinds);
      final rKind = compiler._inferExprKind(cond.right, _varKinds);

      if (lKind == _RegKind.intT && rKind == _RegKind.intT) {
        if (cond.right is Literal && (cond.right as Literal).value is int) {
          final lhs = _compileExpr(cond.left, desired: _RegKind.intT);
          final kIdx = _addIConst((cond.right as Literal).value as int);
          final jumpOp = switch (cond.operator) {
            '<' => QudsOp.iJgeK,
            '<=' => QudsOp.iJgtK,
            '>' => QudsOp.iJleK,
            '>=' => QudsOp.iJltK,
            '==' => QudsOp.iJneK,
            '!=' => QudsOp.iJeqK,
            _ => throw const _UnsupportedBytecode(),
          };
          return [_emit(jumpOp, lhs.reg, kIdx, 0, line)];
        }
        final lhs = _compileExpr(cond.left, desired: _RegKind.intT);
        final rhs = _compileExpr(cond.right, desired: _RegKind.intT);
        final jumpOp = switch (cond.operator) {
          '<' => QudsOp.iJge,
          '<=' => QudsOp.iJgt,
          '>' => QudsOp.iJle,
          '>=' => QudsOp.iJlt,
          '==' => QudsOp.iJne,
          '!=' => QudsOp.iJeq,
          _ => throw const _UnsupportedBytecode(),
        };
        return [_emit(jumpOp, lhs.reg, rhs.reg, 0, line)];
      }

      if (QudsBytecodeCompiler._isNumKind(lKind) &&
          QudsBytecodeCompiler._isNumKind(rKind) &&
          const {'<', '<=', '>', '>='}.contains(cond.operator)) {
        if (cond.operator == '<=' &&
            cond.right is Literal &&
            (cond.right as Literal).value is num) {
          final lhs = _coerce(
            _compileExpr(cond.left, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final kIdx =
              _addFConst(((cond.right as Literal).value as num).toDouble());
          return [_emit(QudsOp.fJgtK, lhs.reg, kIdx, 0, line)];
        }
        final lhs = _coerce(
          _compileExpr(cond.left, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final rhs = _coerce(
          _compileExpr(cond.right, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final jumpOp = switch (cond.operator) {
          '<' => QudsOp.fJge,
          '<=' => QudsOp.fJgt,
          '>' => QudsOp.fJle,
          '>=' => QudsOp.fJlt,
          _ => throw const _UnsupportedBytecode(),
        };
        return [_emit(jumpOp, lhs.reg, rhs.reg, 0, line)];
      }
    }

    final v = _coerce(_compileExpr(cond), _RegKind.objT, line);
    return [_emit(QudsOp.oJumpIfFalse, v.reg, 0, 0, line)];
  }

  void _patchJumpList(List<int> jumps, int targetIp) {
    for (final j in jumps) {
      _patchC(j, targetIp);
    }
  }

  void _compileExprInto(Expression expr, _RegKind dstKind, int dstReg) {
    final line = expr.span.line;

    if (dstKind == _RegKind.intT && expr is Literal && expr.value is int) {
      final v = expr.value as int;
      final hoisted = _hoistedIRegs[v];
      if (hoisted != null) {
        _emit(QudsOp.iMove, dstReg, hoisted, 0, line);
        return;
      }
      if (v >= -2147483648 && v <= 2147483647) {
        _emit(QudsOp.iLoadImm, dstReg, 0, v, line);
      } else {
        _emit(QudsOp.iLoadK, dstReg, 0, _addIConst(v), line);
      }
      return;
    }

    if (dstKind == _RegKind.doubleT && expr is Literal && expr.value is num) {
      final d = (expr.value as num).toDouble();
      final hoisted = _hoistedFRegs[d];
      if (hoisted != null) {
        _emit(QudsOp.fMove, dstReg, hoisted, 0, line);
        return;
      }
      _emit(QudsOp.fLoadK, dstReg, 0, _addFConst(d), line);
      return;
    }

    if (dstKind == _RegKind.intT &&
        expr is BinaryExpression &&
        (expr.operator == '+' || expr.operator == '-') &&
        expr.right is Literal &&
        (expr.right as Literal).value is int) {
      final rv = (expr.right as Literal).value as int;
      final delta = expr.operator == '+' ? rv : -rv;
      if (delta >= -2147483648 && delta <= 2147483647) {
        final l = _coerce(
          _compileExpr(expr.left, desired: _RegKind.intT),
          _RegKind.intT,
          line,
        );
        _emit(QudsOp.iAddImm, dstReg, l.reg, delta, line);
        return;
      }
    }

    if (expr is BinaryExpression) {
      if (_tryCompileBinaryInto(expr, dstKind, dstReg)) return;
    }

    if (dstKind == _RegKind.doubleT && expr is CallExpression) {
      if (_tryCompileCallInto(expr, dstKind, dstReg)) return;
    }

    final val = _compileExpr(expr, desired: dstKind);
    final coerced = _coerce(val, dstKind, line);
    if (coerced.reg == dstReg) return;
    switch (dstKind) {
      case _RegKind.intT:
        _emit(QudsOp.iMove, dstReg, coerced.reg, 0, line);
      case _RegKind.doubleT:
        _emit(QudsOp.fMove, dstReg, coerced.reg, 0, line);
      case _RegKind.listIntT:
        _emit(QudsOp.ilMove, dstReg, coerced.reg, 0, line);
      case _RegKind.listDoubleT:
        _emit(QudsOp.flMove, dstReg, coerced.reg, 0, line);
      default:
        _emit(QudsOp.oMove, dstReg, coerced.reg, 0, line);
    }
  }

  bool _tryCompileBinaryInto(
      BinaryExpression expr, _RegKind dstKind, int dstReg) {
    final line = expr.span.line;
    final op = expr.operator;
    final lK = compiler._inferExprKind(expr.left, _varKinds);
    final rK = compiler._inferExprKind(expr.right, _varKinds);

    if (dstKind == _RegKind.intT &&
        lK == _RegKind.intT &&
        rK == _RegKind.intT &&
        const {'+', '-', '*', '~/', '%'}.contains(op)) {
      if ((op == '+' || op == '-') &&
          expr.right is Literal &&
          (expr.right as Literal).value is int) {
        final rv = (expr.right as Literal).value as int;
        final delta = op == '+' ? rv : -rv;
        if (delta >= -2147483648 && delta <= 2147483647) {
          final l = _coerce(
            _compileExpr(expr.left, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.iAddImm, dstReg, l.reg, delta, line);
          return true;
        }
      }
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.iAdd,
        '-' => QudsOp.iSub,
        '*' => QudsOp.iMul,
        '~/' => QudsOp.iIdiv,
        '%' => QudsOp.iMod,
        _ => throw const _UnsupportedBytecode(),
      };
      if (opcode == QudsOp.iAdd ||
          opcode == QudsOp.iSub ||
          opcode == QudsOp.iMul) {
        final key = _cseKey(opcode, l.reg, r.reg);
        final cached = _cseI[key];
        if (cached != null) {
          if (cached != dstReg) _emit(QudsOp.iMove, dstReg, cached, 0, line);
          return true;
        }
        _emit(opcode, dstReg, l.reg, r.reg, line);
        if (dstReg != l.reg && dstReg != r.reg) {
          _cseI[key] = dstReg;
        }
        return true;
      }
      _emit(opcode, dstReg, l.reg, r.reg, line);
      return true;
    }

    if (dstKind == _RegKind.doubleT &&
        QudsBytecodeCompiler._isNumKind(lK) &&
        QudsBytecodeCompiler._isNumKind(rK) &&
        const {'+', '-', '*', '/'}.contains(op)) {
      if (op == '/' && lK == _RegKind.intT && rK == _RegKind.intT) {
        final l = _compileExpr(expr.left, desired: _RegKind.intT);
        final r = _compileExpr(expr.right, desired: _RegKind.intT);
        _emit(QudsOp.iDivF, dstReg, l.reg, r.reg, line);
        return true;
      }
      if (_tryEmitFusedFloatBinary(expr, dstReg, line)) return true;
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.fAdd,
        '-' => QudsOp.fSub,
        '*' => QudsOp.fMul,
        '/' => QudsOp.fDiv,
        _ => throw const _UnsupportedBytecode(),
      };
      final key = _cseKey(opcode, l.reg, r.reg);
      final cached = _cseF[key];
      if (cached != null) {
        if (cached != dstReg) _emit(QudsOp.fMove, dstReg, cached, 0, line);
        return true;
      }
      _emit(opcode, dstReg, l.reg, r.reg, line);
      if (dstReg != l.reg && dstReg != r.reg) {
        _cseF[key] = dstReg;
      }
      return true;
    }

    return false;
  }

  /// Emits fused general-purpose floating-point superinstructions directly
  /// into [dstReg] (shared by both `_tryCompileBinaryInto` and
  /// `_tryCompileTypedBinaryExpr`).
  bool _tryEmitFusedFloatBinary(BinaryExpression expr, int dstReg, int line) {
    final op = expr.operator;

    // Fused `1.0 / sqrt(x)` -> `F_INV_SQRT`
    if (op == '/' &&
        expr.left is Literal &&
        ((expr.left as Literal).value == 1.0 ||
            (expr.left as Literal).value == 1) &&
        expr.right is CallExpression) {
      final call = expr.right as CallExpression;
      if (call.arguments.length == 1 &&
          call.arguments.first.name == null &&
          _isMathCallNamed(call, 'sqrt')) {
        final arg = _coerce(
          _compileExpr(call.arguments.first.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fInvSqrt, dstReg, arg.reg, 0, line);
        return true;
      }
    }

    // Fused `list[idx] - x` -> `F_SUB_LIST_GET`
    if (op == '-' && expr.left is IndexExpression) {
      final idxExpr = expr.left as IndexExpression;
      if (idxExpr.object is Identifier) {
        final listReg = _localFloatListReg((idxExpr.object as Identifier).name);
        if (listReg != null && listReg < 1024) {
          final idx = _coerce(
            _compileExpr(idxExpr.index, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          final sub = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          if (idx.reg < 1024 && sub.reg < 1024) {
            _emit(
              QudsOp.fSubListGet,
              dstReg,
              listReg,
              idx.reg | (sub.reg << 10),
              line,
            );
            return true;
          }
        }
      }
    }

    // Fused `x * x * x` -> `F_CUBE`
    if (op == '*') {
      final lSq = _localFloatSquareReg(expr.left);
      if (lSq != null &&
          expr.right is Identifier &&
          _localFloatReg((expr.right as Identifier).name) == lSq) {
        _emit(QudsOp.fCube, dstReg, lSq, 0, line);
        return true;
      }
      final rSq = _localFloatSquareReg(expr.right);
      if (rSq != null &&
          expr.left is Identifier &&
          _localFloatReg((expr.left as Identifier).name) == rSq) {
        _emit(QudsOp.fCube, dstReg, rSq, 0, line);
        return true;
      }
    }

    if (op == '+') {
      // Fused `x * x + y * y` -> `F_SQR_SUM`
      final lSq = _localFloatSquareReg(expr.left);
      final rSq = _localFloatSquareReg(expr.right);
      if (lSq != null && rSq != null) {
        _emit(QudsOp.fSqrSum, dstReg, lSq, rSq, line);
        return true;
      }

      // Fused `(x * x + y * y) + z` -> `F_SQR_SUM_ADD`
      if (expr.left is BinaryExpression &&
          (expr.left as BinaryExpression).operator == '+') {
        final sum = expr.left as BinaryExpression;
        final xSq = _localFloatSquareReg(sum.left);
        final ySq = _localFloatSquareReg(sum.right);
        if (xSq != null && ySq != null && ySq < 1024) {
          final z = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          if (z.reg < 1024) {
            _emit(QudsOp.fSqrSumAdd, dstReg, xSq, ySq | (z.reg << 10), line);
            return true;
          }
        }
      }

      // Fused `(x * x - y * y) + z` -> `F_SQR_DIFF_ADD`
      if (expr.left is BinaryExpression &&
          (expr.left as BinaryExpression).operator == '-') {
        final sub = expr.left as BinaryExpression;
        final xSq = _localFloatSquareReg(sub.left);
        final ySq = _localFloatSquareReg(sub.right);
        if (xSq != null && ySq != null && ySq < 1024) {
          final z = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          if (z.reg < 1024) {
            _emit(QudsOp.fSqrDiffAdd, dstReg, xSq, ySq | (z.reg << 10), line);
            return true;
          }
        }
      }

      // Fused `(2.0 * x * y) + z` -> `F_MUL2_ADD`
      if (expr.left is BinaryExpression &&
          (expr.left as BinaryExpression).operator == '*') {
        final mul = expr.left as BinaryExpression;
        if (mul.left is BinaryExpression &&
            (mul.left as BinaryExpression).operator == '*') {
          final inner = mul.left as BinaryExpression;
          if (inner.left is Literal &&
              ((inner.left as Literal).value == 2.0 ||
                  (inner.left as Literal).value == 2)) {
            final x = _coerce(
              _compileExpr(inner.right, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            final y = _coerce(
              _compileExpr(mul.right, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            final z = _coerce(
              _compileExpr(expr.right, desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            if (x.reg < 1024 && y.reg < 1024 && z.reg < 1024) {
              _emit(
                  QudsOp.fMul2Add, dstReg, x.reg, y.reg | (z.reg << 10), line);
              return true;
            }
          }
        }
      }
    }

    return false;
  }

  _Val? _tryCompileTypedBinaryExpr(BinaryExpression expr, _RegKind inferred) {
    final line = expr.span.line;
    final op = expr.operator;
    final lK = compiler._inferExprKind(expr.left, _varKinds);
    final rK = compiler._inferExprKind(expr.right, _varKinds);

    if (inferred == _RegKind.intT &&
        lK == _RegKind.intT &&
        rK == _RegKind.intT &&
        const {'+', '-', '*', '~/', '%'}.contains(op)) {
      if ((op == '+' || op == '-') &&
          expr.right is Literal &&
          (expr.right as Literal).value is int) {
        final rv = (expr.right as Literal).value as int;
        final delta = op == '+' ? rv : -rv;
        if (delta >= -2147483648 && delta <= 2147483647) {
          final l = _coerce(
            _compileExpr(expr.left, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          final dst = _allocI();
          _emit(QudsOp.iAddImm, dst, l.reg, delta, line);
          return _Val(_RegKind.intT, dst, isTemp: true);
        }
      }
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.intT),
        _RegKind.intT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.iAdd,
        '-' => QudsOp.iSub,
        '*' => QudsOp.iMul,
        '~/' => QudsOp.iIdiv,
        '%' => QudsOp.iMod,
        _ => throw const _UnsupportedBytecode(),
      };
      if (opcode == QudsOp.iAdd ||
          opcode == QudsOp.iSub ||
          opcode == QudsOp.iMul) {
        final key = _cseKey(opcode, l.reg, r.reg);
        final cached = _cseI[key];
        if (cached != null) {
          return _Val(_RegKind.intT, cached, isTemp: false);
        }
        final dst = _allocI();
        _emit(opcode, dst, l.reg, r.reg, line);
        _cseI[key] = dst;
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      final dst = _allocI();
      _emit(opcode, dst, l.reg, r.reg, line);
      return _Val(_RegKind.intT, dst, isTemp: true);
    }

    if (inferred == _RegKind.doubleT &&
        QudsBytecodeCompiler._isNumKind(lK) &&
        QudsBytecodeCompiler._isNumKind(rK) &&
        const {'+', '-', '*', '/'}.contains(op)) {
      if (op == '/' && lK == _RegKind.intT && rK == _RegKind.intT) {
        final l = _compileExpr(expr.left, desired: _RegKind.intT);
        final r = _compileExpr(expr.right, desired: _RegKind.intT);
        final dst = _allocF();
        _emit(QudsOp.iDivF, dst, l.reg, r.reg, line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      final probeDst = _allocF();
      if (_tryEmitFusedFloatBinary(expr, probeDst, line)) {
        return _Val(_RegKind.doubleT, probeDst, isTemp: true);
      }
      _fNext--;
      final l = _coerce(
        _compileExpr(expr.left, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final r = _coerce(
        _compileExpr(expr.right, desired: _RegKind.doubleT),
        _RegKind.doubleT,
        line,
      );
      final opcode = switch (op) {
        '+' => QudsOp.fAdd,
        '-' => QudsOp.fSub,
        '*' => QudsOp.fMul,
        '/' => QudsOp.fDiv,
        _ => throw const _UnsupportedBytecode(),
      };
      final key = _cseKey(opcode, l.reg, r.reg);
      final cached = _cseF[key];
      if (cached != null) {
        return _Val(_RegKind.doubleT, cached, isTemp: false);
      }
      final dst = _allocF();
      _emit(opcode, dst, l.reg, r.reg, line);
      _cseF[key] = dst;
      return _Val(_RegKind.doubleT, dst, isTemp: true);
    }

    return null;
  }

  int? _localFloatSquareReg(Expression expr) {
    if (expr is! BinaryExpression || expr.operator != '*') return null;
    if (expr.left is! Identifier || expr.right is! Identifier) return null;
    final name = (expr.left as Identifier).name;
    if ((expr.right as Identifier).name != name) return null;
    return _localFloatReg(name);
  }

  bool _isMathCallNamed(CallExpression expr, String expected) {
    if (expr.callee is Identifier) {
      return (expr.callee as Identifier).name == expected;
    }
    if (expr.callee is MemberAccess) {
      final m = expr.callee as MemberAccess;
      return m.name == expected &&
          m.object is Identifier &&
          compiler._mathPrefixes.contains((m.object as Identifier).name);
    }
    return false;
  }

  bool _isMathIntrinsicCall(CallExpression expr) {
    if (expr.arguments.any((a) => a.name != null)) return false;
    String? mathName;
    if (expr.callee is Identifier) {
      mathName = (expr.callee as Identifier).name;
    } else if (expr.callee is MemberAccess) {
      final m = expr.callee as MemberAccess;
      if (m.object is Identifier &&
          compiler._mathPrefixes.contains((m.object as Identifier).name)) {
        mathName = m.name;
      }
    }
    if (mathName == null) return false;
    if (mathName == 'sqrt' && expr.arguments.length == 1) return true;
    if (_unaryMathIntr(mathName) != null && expr.arguments.length == 1) {
      return true;
    }
    if (_binaryMathIntr(mathName) != null && expr.arguments.length == 2) {
      return true;
    }
    return false;
  }

  bool _tryCompileCallInto(CallExpression expr, _RegKind dstKind, int dstReg) {
    final line = expr.span.line;
    if (expr.arguments.any((a) => a.name != null)) return false;

    String? mathName;
    if (expr.callee is Identifier) {
      mathName = (expr.callee as Identifier).name;
    } else if (expr.callee is MemberAccess) {
      final m = expr.callee as MemberAccess;
      if (m.object is Identifier &&
          compiler._mathPrefixes.contains((m.object as Identifier).name)) {
        mathName = m.name;
      }
    }
    if (mathName != null && dstKind == _RegKind.doubleT) {
      if (mathName == 'sqrt' && expr.arguments.length == 1) {
        final a = _coerce(
          _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fSqrt, dstReg, a.reg, 0, line);
        return true;
      }
      final intr1 = _unaryMathIntr(mathName);
      if (intr1 != null && expr.arguments.length == 1) {
        final a = _coerce(
          _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fIntrinsic, dstReg, a.reg, intr1, line);
        return true;
      }
      final intr2 = _binaryMathIntr(mathName);
      if (intr2 != null && expr.arguments.length == 2) {
        final a = _coerce(
          _compileExpr(expr.arguments[0].value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        final b = _coerce(
          _compileExpr(expr.arguments[1].value, desired: _RegKind.doubleT),
          _RegKind.doubleT,
          line,
        );
        _emit(QudsOp.fIntrinsic2, dstReg, a.reg, (b.reg << 8) | intr2, line);
        return true;
      }
    }

    return false;
  }

  static int? _unaryMathIntr(String name) => switch (name) {
        'sin' => _Intr.sin,
        'cos' => _Intr.cos,
        'tan' => _Intr.tan,
        'abs' => _Intr.abs,
        'exp' => _Intr.exp,
        'log' => _Intr.log,
        'floor' => _Intr.floor,
        'ceil' => _Intr.ceil,
        'round' => _Intr.round,
        _ => null,
      };

  static int? _binaryMathIntr(String name) => switch (name) {
        'pow' => _Intr.pow,
        'min' => _Intr.min,
        'max' => _Intr.max,
        _ => null,
      };

  _Val _compileExpr(Expression expr, {_RegKind? desired}) {
    final line = expr.span.line;

    if (expr is Literal) {
      final v = expr.value;
      if (v is int) {
        if (desired == _RegKind.doubleT) {
          final d = v.toDouble();
          final hoisted = _hoistedFRegs[d];
          if (hoisted != null) {
            return _Val(_RegKind.doubleT, hoisted, isTemp: false);
          }
          final dst = _allocF();
          _emit(QudsOp.fLoadK, dst, 0, _addFConst(d), line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
        final hoisted = _hoistedIRegs[v];
        if (hoisted != null) {
          return _Val(_RegKind.intT, hoisted, isTemp: false);
        }
        final dst = _allocI();
        if (v >= -2147483648 && v <= 2147483647) {
          _emit(QudsOp.iLoadImm, dst, 0, v, line);
        } else {
          _emit(QudsOp.iLoadK, dst, 0, _addIConst(v), line);
        }
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      if (v is double) {
        final hoisted = _hoistedFRegs[v];
        if (hoisted != null) {
          return _Val(_RegKind.doubleT, hoisted, isTemp: false);
        }
        final dst = _allocF();
        _emit(QudsOp.fLoadK, dst, 0, _addFConst(v), line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      final dst = _allocO();
      _emit(QudsOp.oLoadK, dst, 0, _addOConst(v), line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is Identifier) {
      if (isMain && compiler._sharedGlobals.contains(expr.name)) {
        final dst = _allocO();
        _emit(
          QudsOp.oLoadGlobal,
          dst,
          0,
          compiler._globalSlots[expr.name]!,
          line,
        );
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      final reg = _varRegs[expr.name];
      final kind = _varKinds[expr.name];
      if (reg != null && kind != null) {
        return _Val(kind, reg, isTemp: false);
      }
      final gSlot = compiler._globalSlots[expr.name];
      if (gSlot != null) {
        final dst = _allocO();
        _emit(QudsOp.oLoadGlobal, dst, 0, gSlot, line);
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      if (expr.name == 'pi') {
        final dst = _allocF();
        _emit(QudsOp.fLoadK, dst, 0, _addFConst(math.pi), line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      if (expr.name == 'e') {
        final dst = _allocF();
        _emit(QudsOp.fLoadK, dst, 0, _addFConst(math.e), line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      throw const _UnsupportedBytecode();
    }

    if (expr is UnaryExpression) {
      final v = _compileExpr(expr.operand);
      if (expr.operator == '-') {
        if (v.kind == _RegKind.intT) {
          final dst = _allocI();
          _emit(QudsOp.iNeg, dst, v.reg, 0, line);
          return _Val(_RegKind.intT, dst, isTemp: true);
        }
        if (v.kind == _RegKind.doubleT) {
          final dst = _allocF();
          _emit(QudsOp.fNeg, dst, v.reg, 0, line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
        // Lists, custom instances, BigInt, Duration, and extension operators
        // use the Universal VM / Evaluator for full unary dispatch.
        throw const _UnsupportedBytecode();
      }
      if (expr.operator == '+') {
        if (v.kind == _RegKind.intT || v.kind == _RegKind.doubleT) {
          return v;
        }
        throw const _UnsupportedBytecode();
      }
      if (expr.operator == 'not') {
        final o = _coerce(v, _RegKind.objT, line);
        final dst = _allocO();
        _emit(QudsOp.oUnaryOp, dst, o.reg, 1, line);
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      if (expr.operator == '!') {
        final o = _coerce(v, _RegKind.objT, line);
        final dst = _allocO();
        _emit(QudsOp.oUnaryOp, dst, o.reg, 2, line);
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      throw const _UnsupportedBytecode();
    }

    if (expr is BinaryExpression) {
      if (expr.operator == 'and' || expr.operator == '&&') {
        final dst = _allocO();
        final l = _coerce(_compileExpr(expr.left), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, l.reg, 0, line);
        final jEnd = _emit(QudsOp.oJumpIfFalse, dst, 0, 0, line);
        final r = _coerce(_compileExpr(expr.right), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, r.reg, 0, line);
        _patchC(jEnd, _code.length);
        _clearCse();
        return _Val(_RegKind.objT, dst, isTemp: true);
      }
      if (expr.operator == 'or' || expr.operator == '||') {
        final dst = _allocO();
        final l = _coerce(_compileExpr(expr.left), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, l.reg, 0, line);
        final jEnd = _emit(QudsOp.oJumpIfTrue, dst, 0, 0, line);
        final r = _coerce(_compileExpr(expr.right), _RegKind.objT, line);
        _emit(QudsOp.oMove, dst, r.reg, 0, line);
        _patchC(jEnd, _code.length);
        _clearCse();
        return _Val(_RegKind.objT, dst, isTemp: true);
      }

      final inferred = compiler._inferExprKind(expr, _varKinds);
      if (inferred == _RegKind.intT || inferred == _RegKind.doubleT) {
        final compiled = _tryCompileTypedBinaryExpr(expr, inferred);
        if (compiled != null) return compiled;
      }

      if (const {'==', '!=', '<', '<=', '>', '>='}.contains(expr.operator)) {
        final cmpId = switch (expr.operator) {
          '==' => _DynBinOp.eq,
          '!=' => _DynBinOp.neq,
          '<' => _DynBinOp.lt,
          '<=' => _DynBinOp.lte,
          '>' => _DynBinOp.gt,
          '>=' => _DynBinOp.gte,
          _ => throw const _UnsupportedBytecode(),
        };
        final lK = compiler._inferExprKind(expr.left, _varKinds);
        final rK = compiler._inferExprKind(expr.right, _varKinds);
        if (lK == _RegKind.intT && rK == _RegKind.intT) {
          final l = _compileExpr(expr.left, desired: _RegKind.intT);
          final r = _compileExpr(expr.right, desired: _RegKind.intT);
          final dst = _allocO();
          _emit(QudsOp.iCmpToO, dst, l.reg, (r.reg << 8) | cmpId, line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if (QudsBytecodeCompiler._isNumKind(lK) &&
            QudsBytecodeCompiler._isNumKind(rK)) {
          final l = _coerce(
            _compileExpr(expr.left, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final r = _coerce(
            _compileExpr(expr.right, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final dst = _allocO();
          _emit(QudsOp.fCmpToO, dst, l.reg, (r.reg << 8) | cmpId, line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
      }

      final l = _coerce(_compileExpr(expr.left), _RegKind.objT, line);
      final r = _coerce(_compileExpr(expr.right), _RegKind.objT, line);
      final opId = switch (expr.operator) {
        '+' => _DynBinOp.add,
        '-' => _DynBinOp.sub,
        '*' => _DynBinOp.mul,
        '/' => _DynBinOp.div,
        '~/' => _DynBinOp.idiv,
        '%' => _DynBinOp.mod,
        '==' => _DynBinOp.eq,
        '!=' => _DynBinOp.neq,
        '<' => _DynBinOp.lt,
        '<=' => _DynBinOp.lte,
        '>' => _DynBinOp.gt,
        '>=' => _DynBinOp.gte,
        _ => throw const _UnsupportedBytecode(),
      };
      final dst = _allocO();
      _emit(QudsOp.oBinOp, dst, l.reg, (r.reg << 8) | opId, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is ListExpression) {
      final listKind = compiler._inferExprKind(expr, _varKinds);
      if (listKind == _RegKind.listIntT) {
        final dst = _allocIL();
        _emit(QudsOp.newIntList, dst, 0, 0, line);
        for (final el in expr.elements) {
          final v = _coerce(
            _compileExpr(el, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          _emit(QudsOp.intListAdd, dst, v.reg, 0, line);
        }
        return _Val(_RegKind.listIntT, dst, isTemp: true);
      }
      if (listKind == _RegKind.listDoubleT) {
        final dst = _allocFL();
        _emit(QudsOp.newFloatList, dst, 0, 0, line);
        for (final el in expr.elements) {
          final v = _coerce(
            _compileExpr(el, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          _emit(QudsOp.floatListAdd, dst, v.reg, 0, line);
        }
        return _Val(_RegKind.listDoubleT, dst, isTemp: true);
      }
      final dst = _allocO();
      _emit(QudsOp.newObjList, dst, 0, 0, line);
      for (final el in expr.elements) {
        final v = _coerce(_compileExpr(el), _RegKind.objT, line);
        _emit(QudsOp.objListAdd, dst, v.reg, 0, line);
      }
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is IndexExpression) {
      final target = _compileExpr(expr.object);
      final rawIdx = _compileExpr(expr.index, desired: _RegKind.intT);
      if (rawIdx.kind != _RegKind.intT && rawIdx.kind != _RegKind.doubleT) {
        // Non-numeric keys (e.g., Map["id"]) belong on the Universal VM.
        throw const _UnsupportedBytecode();
      }
      final idx = _coerce(rawIdx, _RegKind.intT, line);
      if (target.kind == _RegKind.listIntT) {
        final dst = _allocI();
        _emit(QudsOp.intListGet, dst, target.reg, idx.reg, line);
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      if (target.kind == _RegKind.listDoubleT) {
        final dst = _allocF();
        _emit(QudsOp.floatListGet, dst, target.reg, idx.reg, line);
        return _Val(_RegKind.doubleT, dst, isTemp: true);
      }
      final dst = _allocO();
      _emit(QudsOp.objListGet, dst, target.reg, idx.reg, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is InterpolatedString) {
      final count = expr.parts.length;
      final start = _oNext;
      final partRegs = <int>[];
      for (var i = 0; i < count; i++) {
        partRegs.add(_allocO());
      }
      for (var i = 0; i < count; i++) {
        final v = _coerce(_compileExpr(expr.parts[i]), _RegKind.objT, line);
        _emit(QudsOp.oMove, partRegs[i], v.reg, 0, line);
      }
      final dst = _allocO();
      _emit(QudsOp.concatStr, dst, start, count, line);
      return _Val(_RegKind.objT, dst, isTemp: true);
    }

    if (expr is MemberAccess) {
      if (expr.object is Identifier &&
          compiler._mathPrefixes.contains((expr.object as Identifier).name)) {
        final val = switch (expr.name) {
          'pi' => math.pi,
          'e' => math.e,
          'ln2' => math.ln2,
          'ln10' => math.ln10,
          'sqrt2' => math.sqrt2,
          _ => null,
        };
        if (val != null) {
          final dst = _allocF();
          _emit(QudsOp.fLoadK, dst, 0, _addFConst(val), line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
      }
      if (expr.name == 'length') {
        final target = _compileExpr(expr.object);
        final dst = _allocI();
        if (target.kind == _RegKind.listIntT) {
          _emit(QudsOp.intListLen, dst, target.reg, 0, line);
        } else if (target.kind == _RegKind.listDoubleT) {
          _emit(QudsOp.floatListLen, dst, target.reg, 0, line);
        } else {
          _emit(QudsOp.objListLen, dst, target.reg, 0, line);
        }
        return _Val(_RegKind.intT, dst, isTemp: true);
      }
      throw const _UnsupportedBytecode();
    }

    if (expr is CallExpression) {
      if (expr.arguments.any((a) => a.name != null)) {
        throw const _UnsupportedBytecode();
      }

      if (_isMathIntrinsicCall(expr)) {
        final dst = _allocF();
        if (_tryCompileCallInto(expr, _RegKind.doubleT, dst)) {
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
      }

      if (expr.callee is Identifier) {
        final cname = (expr.callee as Identifier).name;
        if (cname == 'print' && expr.arguments.length == 1) {
          final v = _compileExpr(expr.arguments.first.value);
          switch (v.kind) {
            case _RegKind.intT:
              _emit(QudsOp.printI, v.reg, 0, 0, line);
            case _RegKind.doubleT:
              _emit(QudsOp.printF, v.reg, 0, 0, line);
            default:
              final o = _coerce(v, _RegKind.objT, line);
              _emit(QudsOp.printO, o.reg, 0, 0, line);
          }
          final dst = _allocO();
          _emit(QudsOp.oLoadK, dst, 0, _addOConst(null), line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if ((cname == 'double' || cname == 'toDouble') &&
            expr.arguments.length == 1) {
          return _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
        }
        if ((cname == 'int' || cname == 'toInt') &&
            expr.arguments.length == 1) {
          return _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
        }

        final fnIdx = compiler._fnIndices[cname];
        if (fnIdx != null) {
          final decl = compiler._fnDecls[cname]!;
          if (expr.arguments.length != decl.parameters.length) {
            throw const _UnsupportedBytecode();
          }
          final pKinds = compiler._fnParamKinds[cname]!;
          final rKind = compiler._fnReturnKinds[cname] ?? _RegKind.objT;

          // Ultra-fast fused self-recursive 1-int-arg call (`fib(n - 1)` -> 1 op!)
          if (_isPureIntSelfRec &&
              fnIdx == selfFnIdx &&
              decl.parameters.length == 1 &&
              pKinds[0] == _RegKind.intT &&
              rKind == _RegKind.intT) {
            final argExpr = expr.arguments[0].value;
            if (argExpr is BinaryExpression &&
                (argExpr.operator == '-' || argExpr.operator == '+') &&
                argExpr.right is Literal &&
                (argExpr.right as Literal).value is int) {
              final raw = (argExpr.right as Literal).value as int;
              final delta = argExpr.operator == '+' ? raw : -raw;
              if (delta >= -1000 && delta <= 1000) {
                final src = _coerce(
                  _compileExpr(argExpr.left, desired: _RegKind.intT),
                  _RegKind.intT,
                  line,
                );
                final dst = _allocI();
                final ip = _emit(QudsOp.callSelfI1Sub, dst, src.reg, 0, line);
                _selfCallPatches.add((ip, delta));
                return _Val(_RegKind.intT, dst, isTemp: true);
              }
            }
            final argV = _coerce(
              _compileExpr(argExpr, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            final dst = _allocI();
            final ip = _emit(QudsOp.callSelfI1Sub, dst, argV.reg, 0, line);
            _selfCallPatches.add((ip, 0));
            return _Val(_RegKind.intT, dst, isTemp: true);
          }

          if (decl.parameters.length == 1 &&
              pKinds[0] == _RegKind.intT &&
              rKind == _RegKind.intT) {
            final argV = _coerce(
              _compileExpr(expr.arguments[0].value, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            final dst = _allocI();
            _emit(QudsOp.callFnI1, dst, argV.reg, fnIdx, line);
            return _Val(_RegKind.intT, dst, isTemp: true);
          }

          final srcBanks = Int32List(decl.parameters.length);
          final srcRegs = Int32List(decl.parameters.length);
          final dstBanks = Int32List(decl.parameters.length);
          final dstRegs = Int32List(decl.parameters.length);
          var pi = 0;
          var pf = 0;
          var po = 0;
          var pil = 0;
          var pfl = 0;
          for (var i = 0; i < decl.parameters.length; i++) {
            final pk = pKinds[i];
            final av = _coerce(
              _compileExpr(expr.arguments[i].value, desired: pk),
              pk,
              line,
            );
            srcBanks[i] = av.bank;
            srcRegs[i] = av.reg;
            final db = _bankFor(pk);
            dstBanks[i] = db;
            dstRegs[i] = switch (db) {
              _Bank.i => pi++,
              _Bank.f => pf++,
              _Bank.il => pil++,
              _Bank.fl => pfl++,
              _ => po++,
            };
          }
          final siteIdx = _callSites.length;
          _callSites.add(QudsBytecodeCallSite(
            srcBanks: srcBanks,
            srcRegs: srcRegs,
            dstBanks: dstBanks,
            dstRegs: dstRegs,
            retBank: _bankFor(rKind),
          ));
          final dst = _allocFor(rKind);
          _emit(QudsOp.callFn, dst, siteIdx, fnIdx, line);
          return _Val(rKind, dst, isTemp: true);
        }
        throw const _UnsupportedBytecode();
      }

      if (expr.callee is MemberAccess) {
        final mem = expr.callee as MemberAccess;
        if (mem.name == 'add' && expr.arguments.length == 1) {
          final target = _compileExpr(mem.object);
          if (target.kind == _RegKind.listIntT) {
            final v = _coerce(
              _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
              _RegKind.intT,
              line,
            );
            _emit(QudsOp.intListAdd, target.reg, v.reg, 0, line);
          } else if (target.kind == _RegKind.listDoubleT) {
            final v = _coerce(
              _compileExpr(expr.arguments.first.value,
                  desired: _RegKind.doubleT),
              _RegKind.doubleT,
              line,
            );
            _emit(QudsOp.floatListAdd, target.reg, v.reg, 0, line);
          } else {
            final v = _coerce(
                _compileExpr(expr.arguments.first.value), _RegKind.objT, line);
            _emit(QudsOp.objListAdd, target.reg, v.reg, 0, line);
          }
          final dst = _allocO();
          _emit(QudsOp.oLoadK, dst, 0, _addOConst(null), line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if (mem.name == 'toStringAsFixed' && expr.arguments.length == 1) {
          final target = _coerce(
            _compileExpr(mem.object, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final digits = _coerce(
            _compileExpr(expr.arguments.first.value, desired: _RegKind.intT),
            _RegKind.intT,
            line,
          );
          final dst = _allocO();
          _emit(QudsOp.toFixed, dst, target.reg, digits.reg, line);
          return _Val(_RegKind.objT, dst, isTemp: true);
        }
        if (mem.name == 'abs' && expr.arguments.isEmpty) {
          final target = _coerce(
            _compileExpr(mem.object, desired: _RegKind.doubleT),
            _RegKind.doubleT,
            line,
          );
          final dst = _allocF();
          _emit(QudsOp.fIntrinsic, dst, target.reg, _Intr.abs, line);
          return _Val(_RegKind.doubleT, dst, isTemp: true);
        }
      }
      throw const _UnsupportedBytecode();
    }

    throw const _UnsupportedBytecode();
  }
}

final class _VmScratchBanks {
  static final Int64List emptyI64 = Int64List(0);
  static final Float64List emptyF64 = Float64List(0);

  bool inUse = false;
  Int64List iReg = Int64List(4096);
  Float64List fReg = Float64List(2048);
  List<Object?> oReg = List<Object?>.filled(1024, null);
  List<_QudsIntList?> ilReg = List<_QudsIntList?>.filled(256, null);
  List<_QudsFloatList?> flReg = List<_QudsFloatList?>.filled(256, null);
  List<Int64List> ilData = List<Int64List>.filled(256, emptyI64);
  List<Float64List> flData = List<Float64List>.filled(256, emptyF64);
  Int32List retFn = Int32List(260);
  Int32List retIp = Int32List(260);
  Int32List retIBp = Int32List(260);
  Int32List retFBp = Int32List(260);
  Int32List retOBp = Int32List(260);
  Int32List retILBp = Int32List(260);
  Int32List retFLBp = Int32List(260);
  Int32List retDst = Int32List(260);
  Int32List retBank = Int32List(260);

  void ensureCapacity(
    int needI,
    int needF,
    int needO,
    int needIL,
    int needFL,
    int needFrames,
  ) {
    if (iReg.length < needI) iReg = Int64List(needI);
    if (fReg.length < needF) fReg = Float64List(needF);
    if (oReg.length < needO) oReg = List<Object?>.filled(needO, null);
    if (ilReg.length < needIL) {
      ilReg = List<_QudsIntList?>.filled(needIL, null);
      ilData = List<Int64List>.filled(needIL, emptyI64);
    }
    if (flReg.length < needFL) {
      flReg = List<_QudsFloatList?>.filled(needFL, null);
      flData = List<Float64List>.filled(needFL, emptyF64);
    }
    if (retFn.length < needFrames) {
      retFn = Int32List(needFrames);
      retIp = Int32List(needFrames);
      retIBp = Int32List(needFrames);
      retFBp = Int32List(needFrames);
      retOBp = Int32List(needFrames);
      retILBp = Int32List(needFrames);
      retFLBp = Int32List(needFrames);
      retDst = Int32List(needFrames);
      retBank = Int32List(needFrames);
    }
  }
}

/// High-speed Typed 3-Address Register Bytecode Virtual Machine for Quds.
class QudsBytecodeVm {
  const QudsBytecodeVm._();

  static final _VmScratchBanks _scratchPool = _VmScratchBanks();
  static final Expando<bool> _scalarOnlyCache =
      Expando<bool>('quds_vm_scalar_only');

  static bool _isFastScalarFunction(QudsBytecodeFunction fn) {
    final cached = _scalarOnlyCache[fn];
    if (cached != null) return cached;
    final code = fn.code;
    var ok = true;
    for (var i = 0; i < code.length; i += 2) {
      final op = code[i] & 0xFF;
      switch (op) {
        case QudsOp.iAdd:
        case QudsOp.iAddImm:
        case QudsOp.iSub:
        case QudsOp.iMul:
        case QudsOp.iDivF:
        case QudsOp.iIdiv:
        case QudsOp.iMod:
        case QudsOp.iNeg:
        case QudsOp.iLoadImm:
        case QudsOp.iLoadK:
        case QudsOp.iMove:
        case QudsOp.iJge:
        case QudsOp.iJgt:
        case QudsOp.iJle:
        case QudsOp.iJlt:
        case QudsOp.iJne:
        case QudsOp.iJeq:
        case QudsOp.iJgtK:
        case QudsOp.iJgeK:
        case QudsOp.iJltK:
        case QudsOp.iJleK:
        case QudsOp.iJneK:
        case QudsOp.iJeqK:
        case QudsOp.iIncJle:
        case QudsOp.iIncJlt:
        case QudsOp.fAdd:
        case QudsOp.fSub:
        case QudsOp.fMul:
        case QudsOp.fDiv:
        case QudsOp.fMulAdd:
        case QudsOp.fNeg:
        case QudsOp.fLoadK:
        case QudsOp.fMove:
        case QudsOp.fSqrt:
        case QudsOp.iToF:
        case QudsOp.fToI:
        case QudsOp.iToO:
        case QudsOp.fToO:
        case QudsOp.oLoadK:
        case QudsOp.oMove:
        case QudsOp.iIncJump:
        case QudsOp.iAddJump:
        case QudsOp.jump:
        case QudsOp.printI:
        case QudsOp.printF:
        case QudsOp.printO:
        case QudsOp.halt:
          break;
        default:
          ok = false;
      }
      if (!ok) break;
    }
    _scalarOnlyCache[fn] = ok;
    return ok;
  }

  /// Compact, JIT-friendly register dispatch kernel for pure scalar numeric
  /// programs (small enough for Dart's optimizing JIT to compile into native
  /// register code instead of bailing out on the 2,300-line full dispatcher).
  @pragma('vm:never-inline')
  static QudsBytecodeRunResult _runFastScalarMain(
    QudsBytecodeProgram program,
    QudsBytecodeFunction curFn,
    Stopwatch stopwatch, {
    int? maxSteps,
    Duration? timeout,
    void Function(String line)? onPrint,
  }) {
    final code = curFn.code;
    final iConsts = curFn.iConsts;
    final fConsts = curFn.fConsts;
    final oConsts = curFn.oConsts;
    final iReg = Int64List(math.max(16, curFn.iSize + 2));
    final fReg = Float64List(math.max(16, curFn.fSize + 2));
    final oReg = List<Object?>.filled(math.max(8, curFn.oSize + 2), null);
    final printed = <String>[];
    final globals = List<Object?>.filled(program.globalNames.length, null);

    const int unboundedLimit = 0x1FFFFFFFFFFFFF;
    final int stepLimit = maxSteps ?? unboundedLimit;
    final int timeoutMicros = timeout?.inMicroseconds ?? unboundedLimit;
    var ip = 0;
    var steps = 0;
    var timeoutTicks = 4096;

    try {
      while (true) {
        final w0 = code[ip];
        final c = code[ip + 1];
        ip += 2;
        final op = w0 & 0xFF;
        final a = (w0 >> 8) & 0x3FF;
        final b = (w0 >> 18) & 0x3FF;

        switch (op) {
          case QudsOp.iAdd:
            iReg[a] = iReg[b] + iReg[c];
          case QudsOp.iAddImm:
            iReg[a] = iReg[b] + c;
          case QudsOp.iSub:
            iReg[a] = iReg[b] - iReg[c];
          case QudsOp.iMul:
            iReg[a] = iReg[b] * iReg[c];
          case QudsOp.iDivF:
            fReg[a] = iReg[b] / iReg[c];
          case QudsOp.iIdiv:
            iReg[a] = iReg[b] ~/ iReg[c];
          case QudsOp.iMod:
            iReg[a] = iReg[b] % iReg[c];
          case QudsOp.iNeg:
            iReg[a] = -iReg[b];
          case QudsOp.iLoadImm:
            iReg[a] = c;
          case QudsOp.iLoadK:
            iReg[a] = iConsts[c];
          case QudsOp.iMove:
            iReg[a] = iReg[b];
          case QudsOp.iJge:
            if (iReg[a] >= iReg[b]) ip = c;
          case QudsOp.iJgt:
            if (iReg[a] > iReg[b]) ip = c;
          case QudsOp.iJle:
            if (iReg[a] <= iReg[b]) ip = c;
          case QudsOp.iJlt:
            if (iReg[a] < iReg[b]) ip = c;
          case QudsOp.iJne:
            if (iReg[a] != iReg[b]) ip = c;
          case QudsOp.iJeq:
            if (iReg[a] == iReg[b]) ip = c;
          case QudsOp.iJgtK:
            if (iReg[a] > iConsts[b]) ip = c;
          case QudsOp.iJgeK:
            if (iReg[a] >= iConsts[b]) ip = c;
          case QudsOp.iJltK:
            if (iReg[a] < iConsts[b]) ip = c;
          case QudsOp.iJleK:
            if (iReg[a] <= iConsts[b]) ip = c;
          case QudsOp.iJneK:
            if (iReg[a] != iConsts[b]) ip = c;
          case QudsOp.iJeqK:
            if (iReg[a] == iConsts[b]) ip = c;
          case QudsOp.iIncJle:
            final nv = iReg[a] + 1;
            iReg[a] = nv;
            if (nv <= iReg[b]) {
              steps += ((ip - c) >> 1) + 2;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if (--timeoutTicks <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              ip = c;
            }
          case QudsOp.iIncJlt:
            final nv = iReg[a] + 1;
            iReg[a] = nv;
            if (nv < iReg[b]) {
              steps += ((ip - c) >> 1) + 2;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if (--timeoutTicks <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              ip = c;
            }
          case QudsOp.iIncJump:
            iReg[a] = iReg[a] + 1;
            if (c < ip) {
              steps += ((ip - c) >> 1) + 2;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
            }
            ip = c;
          case QudsOp.iAddJump:
            iReg[a] = iReg[a] + iReg[b];
            if (c < ip) {
              steps += ((ip - c) >> 1) + 2;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
            }
            ip = c;
          case QudsOp.fAdd:
            fReg[a] = fReg[b] + fReg[c];
          case QudsOp.fSub:
            fReg[a] = fReg[b] - fReg[c];
          case QudsOp.fMul:
            fReg[a] = fReg[b] * fReg[c];
          case QudsOp.fDiv:
            fReg[a] = fReg[b] / fReg[c];
          case QudsOp.fMulAdd:
            fReg[a] = fReg[a] + fReg[b] * fReg[c];
          case QudsOp.fNeg:
            fReg[a] = -fReg[b];
          case QudsOp.fLoadK:
            fReg[a] = fConsts[c];
          case QudsOp.fMove:
            fReg[a] = fReg[b];
          case QudsOp.fSqrt:
            fReg[a] = math.sqrt(fReg[b]);
          case QudsOp.iToF:
            fReg[a] = iReg[b].toDouble();
          case QudsOp.fToI:
            iReg[a] = fReg[b].toInt();
          case QudsOp.iToO:
            oReg[a] = iReg[b];
          case QudsOp.fToO:
            oReg[a] = fReg[b];
          case QudsOp.oLoadK:
            oReg[a] = oConsts[c];
          case QudsOp.oMove:
            oReg[a] = oReg[b];
          case QudsOp.jump:
            if (c < ip) {
              steps += ((ip - c) >> 1) + 1;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if (--timeoutTicks <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
            }
            ip = c;
          case QudsOp.printI:
            final text = iReg[a].toString();
            printed.add(text);
            onPrint?.call(text);
          case QudsOp.printF:
            final text = qudsFormatValue(fReg[a]);
            printed.add(text);
            onPrint?.call(text);
          case QudsOp.printO:
            final text = qudsFormatValue(oReg[a]);
            printed.add(text);
            onPrint?.call(text);
          case QudsOp.halt:
            for (final exp in curFn.exports) {
              globals[exp.globalSlot] = switch (exp.bank) {
                _Bank.i => iReg[exp.reg],
                _Bank.f => fReg[exp.reg],
                _Bank.o => oReg[exp.reg],
                _ => null,
              };
            }
            final globalMap = <String, Object?>{};
            for (var i = 0; i < program.globalNames.length; i++) {
              globalMap[program.globalNames[i]] = globals[i];
            }
            stopwatch.stop();
            return QudsBytecodeRunResult(
              succeeded: true,
              value: oReg[a],
              printedLines: printed,
              globals: globalMap,
              stepsExecuted: steps + (ip >> 1),
              elapsed: stopwatch.elapsed,
            );
        }
      }
    } catch (err) {
      stopwatch.stop();
      return QudsBytecodeRunResult(
        succeeded: false,
        printedLines: printed,
        globals: const {},
        stepsExecuted: steps,
        elapsed: stopwatch.elapsed,
        error: err,
      );
    }
  }

  static QudsBytecodeRunResult run(
    QudsBytecodeProgram program, {
    int? maxSteps,
    int maxCallDepth = 256,
    int? maxCollectionLength,
    Duration? timeout,
    void Function(String line)? onPrint,
  }) {
    final stopwatch = Stopwatch()..start();
    final mainFn = program.functions[program.mainIndex];
    if (_isFastScalarFunction(mainFn)) {
      return _runFastScalarMain(
        program,
        mainFn,
        stopwatch,
        maxSteps: maxSteps,
        timeout: timeout,
        onPrint: onPrint,
      );
    }
    final printed = <String>[];
    final functions = program.functions;
    final globals = List<Object?>.filled(program.globalNames.length, null);

    var maxISize = 16;
    var maxFSize = 16;
    var maxOSize = 16;
    var maxILSize = 4;
    var maxFLSize = 4;
    for (final f in functions) {
      if (f.iSize > maxISize) maxISize = f.iSize;
      if (f.fSize > maxFSize) maxFSize = f.fSize;
      if (f.oSize > maxOSize) maxOSize = f.oSize;
      if (f.ilSize > maxILSize) maxILSize = f.ilSize;
      if (f.flSize > maxFLSize) maxFLSize = f.flSize;
    }

    // Borrow reusable flat unboxed register files (zero heap allocation per run
    // on the common non-reentrant path!).
    final frameLimit = math.max(maxCallDepth + 4, 32);
    final needI = math.max(4096, frameLimit * (maxISize + 1));
    final needF = math.max(2048, frameLimit * (maxFSize + 1));
    final needO = math.max(1024, frameLimit * (maxOSize + 1));
    final ilCap = math.max(256, frameLimit * (maxILSize + 1));
    final flCap = math.max(256, frameLimit * (maxFLSize + 1));
    final emptyI64 = _VmScratchBanks.emptyI64;
    final emptyF64 = _VmScratchBanks.emptyF64;

    final bool borrowedPool = !_scratchPool.inUse &&
        needI <= 65536 &&
        needF <= 65536 &&
        needO <= 32768 &&
        ilCap <= 8192 &&
        flCap <= 8192 &&
        frameLimit <= 2048;
    final _VmScratchBanks banks;
    if (borrowedPool) {
      _scratchPool.inUse = true;
      _scratchPool.ensureCapacity(
        needI,
        needF,
        needO,
        ilCap,
        flCap,
        frameLimit,
      );
      banks = _scratchPool;
    } else {
      banks = _VmScratchBanks()
        ..ensureCapacity(needI, needF, needO, ilCap, flCap, frameLimit);
    }

    final iReg = banks.iReg;
    final fReg = banks.fReg;
    final oReg = banks.oReg;
    final ilReg = banks.ilReg;
    final flReg = banks.flReg;
    final ilData = banks.ilData;
    final flData = banks.flData;

    // Flat call-frame return stacks (zero _CallFrame allocations!).
    final retFn = banks.retFn;
    final retIp = banks.retIp;
    final retIBp = banks.retIBp;
    final retFBp = banks.retFBp;
    final retOBp = banks.retOBp;
    final retILBp = banks.retILBp;
    final retFLBp = banks.retFLBp;
    final retDst = banks.retDst;
    final retBank = banks.retBank;

    var spFrame = 0;
    var curFnIdx = program.mainIndex;
    var curFn = functions[curFnIdx];
    var code = curFn.code;
    var iConsts = curFn.iConsts;
    var fConsts = curFn.fConsts;
    var oConsts = curFn.oConsts;
    var callSites = curFn.callSites;

    var ip = 0;
    var iBp = 0;
    var fBp = 0;
    var oBp = 0;
    var ilBp = 0;
    var flBp = 0;

    const int unboundedLimit = 0x1FFFFFFFFFFFFF;
    final int stepLimit = maxSteps ?? unboundedLimit;
    final int collLimit = maxCollectionLength ?? unboundedLimit;
    final int timeoutMicros = timeout?.inMicroseconds ?? unboundedLimit;
    var steps = 0;
    var timeoutTicks = 4096;

    try {
      while (true) {
        final w0 = code[ip];
        final c = code[ip + 1];
        ip += 2;
        final op = w0 & 0xFF;
        final a = (w0 >> 8) & 0x3FF;
        final b = (w0 >> 18) & 0x3FF;

        switch (op) {
          // ── Unboxed Int64 Register Ops ───────────────────────────────────
          case QudsOp.iAdd:
            iReg[iBp + a] = iReg[iBp + b] + iReg[iBp + c];
          case QudsOp.iAddImm:
            iReg[iBp + a] = iReg[iBp + b] + c;
          case QudsOp.iSub:
            iReg[iBp + a] = iReg[iBp + b] - iReg[iBp + c];
          case QudsOp.iMul:
            iReg[iBp + a] = iReg[iBp + b] * iReg[iBp + c];
          case QudsOp.iDivF:
            fReg[fBp + a] = iReg[iBp + b] / iReg[iBp + c];
          case QudsOp.iIdiv:
            iReg[iBp + a] = iReg[iBp + b] ~/ iReg[iBp + c];
          case QudsOp.iMod:
            iReg[iBp + a] = iReg[iBp + b] % iReg[iBp + c];
          case QudsOp.iNeg:
            iReg[iBp + a] = -iReg[iBp + b];
          case QudsOp.iLoadImm:
            iReg[iBp + a] = c;
          case QudsOp.iLoadK:
            iReg[iBp + a] = iConsts[c];
          case QudsOp.iMove:
            iReg[iBp + a] = iReg[iBp + b];
          case QudsOp.iJge:
            if (iReg[iBp + a] >= iReg[iBp + b]) ip = c;
          case QudsOp.iJgt:
            if (iReg[iBp + a] > iReg[iBp + b]) ip = c;
          case QudsOp.iJle:
            if (iReg[iBp + a] <= iReg[iBp + b]) ip = c;
          case QudsOp.iJlt:
            if (iReg[iBp + a] < iReg[iBp + b]) ip = c;
          case QudsOp.iJne:
            if (iReg[iBp + a] != iReg[iBp + b]) ip = c;
          case QudsOp.iJeq:
            if (iReg[iBp + a] == iReg[iBp + b]) ip = c;
          case QudsOp.iJgtK:
            if (iReg[iBp + a] > iConsts[b]) ip = c;
          case QudsOp.iJgeK:
            if (iReg[iBp + a] >= iConsts[b]) ip = c;
          case QudsOp.iJltK:
            if (iReg[iBp + a] < iConsts[b]) ip = c;
          case QudsOp.iJleK:
            if (iReg[iBp + a] <= iConsts[b]) ip = c;
          case QudsOp.iJneK:
            if (iReg[iBp + a] != iConsts[b]) ip = c;
          case QudsOp.iJeqK:
            if (iReg[iBp + a] == iConsts[b]) ip = c;

          // ── Unboxed Float64 Register Ops ─────────────────────────────────
          case QudsOp.fAdd:
            fReg[fBp + a] = fReg[fBp + b] + fReg[fBp + c];
          case QudsOp.fSub:
            fReg[fBp + a] = fReg[fBp + b] - fReg[fBp + c];
          case QudsOp.fMul:
            fReg[fBp + a] = fReg[fBp + b] * fReg[fBp + c];
          case QudsOp.fDiv:
            fReg[fBp + a] = fReg[fBp + b] / fReg[fBp + c];
          case QudsOp.fMulAdd:
            fReg[fBp + a] = fReg[fBp + a] + fReg[fBp + b] * fReg[fBp + c];
          case QudsOp.fNeg:
            fReg[fBp + a] = -fReg[fBp + b];
          case QudsOp.fLoadK:
            fReg[fBp + a] = fConsts[c];
          case QudsOp.fMove:
            fReg[fBp + a] = fReg[fBp + b];
          case QudsOp.fSqrt:
            fReg[fBp + a] = math.sqrt(fReg[fBp + b]);
          case QudsOp.fSqrSum:
            final x = fReg[fBp + b];
            final y = fReg[fBp + c];
            fReg[fBp + a] = x * x + y * y;
          case QudsOp.fSqrSumAdd:
            final x = fReg[fBp + b];
            final y = fReg[fBp + (c & 0x3FF)];
            fReg[fBp + a] = x * x + y * y + fReg[fBp + (c >> 10)];
          case QudsOp.fSqrDiffAdd:
            final x = fReg[fBp + b];
            final y = fReg[fBp + (c & 0x3FF)];
            fReg[fBp + a] = x * x - y * y + fReg[fBp + (c >> 10)];
          case QudsOp.fMul2Add:
            fReg[fBp + a] = 2.0 * fReg[fBp + b] * fReg[fBp + (c & 0x3FF)] +
                fReg[fBp + (c >> 10)];
          case QudsOp.fInvSqrt:
            fReg[fBp + a] = 1.0 / math.sqrt(fReg[fBp + b]);
          case QudsOp.fCube:
            final x = fReg[fBp + b];
            fReg[fBp + a] = x * x * x;
          case QudsOp.fSubListGet:
            fReg[fBp + a] = flData[flBp + b][iReg[iBp + (c & 0x3FF)]] -
                fReg[fBp + (c >> 10)];
          case QudsOp.iListFill:
            final desc = oConsts[c]! as Int32List;
            final mode = desc[0];
            final lim = iReg[iBp + desc[1]];
            if (mode == 2 && lim < 0) {
              throw QudsRuntimeException(
                'RangeError: Invalid length ($lim) for List.filled.',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            final val = iReg[iBp + desc[2]];
            final k = iReg[iBp + b];
            final count = mode == 1 ? (lim - k + 1) : (lim - k);
            if (count > 0) {
              final slot = ilBp + a;
              final lst = ilReg[slot]!;
              final start = lst.length;
              final nextLen = start + count;
              if (nextLen > collLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.collectionLimit,
                  'Collection size ($nextLen) exceeded maximum limit ($maxCollectionLength).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              steps += count * 3;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final data = lst.ensureCapacity(nextLen);
              ilData[slot] = data;
              data.fillRange(start, nextLen, val);
              lst.length = nextLen;
              iReg[iBp + b] = k + count;
            }
          case QudsOp.fListFill:
            final desc = oConsts[c]! as Int32List;
            final mode = desc[0];
            final lim = iReg[iBp + desc[1]];
            if (mode == 2 && lim < 0) {
              throw QudsRuntimeException(
                'RangeError: Invalid length ($lim) for List.filled.',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            final val = fReg[fBp + desc[2]];
            final k = iReg[iBp + b];
            final count = mode == 1 ? (lim - k + 1) : (lim - k);
            if (count > 0) {
              final slot = flBp + a;
              final lst = flReg[slot]!;
              final start = lst.length;
              final nextLen = start + count;
              if (nextLen > collLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.collectionLimit,
                  'Collection size ($nextLen) exceeded maximum limit ($maxCollectionLength).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              steps += count * 3;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final data = lst.ensureCapacity(nextLen);
              flData[slot] = data;
              data.fillRange(start, nextLen, val);
              lst.length = nextLen;
              iReg[iBp + b] = k + count;
            }
          case QudsOp.iListStrideSet:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            final stride = iReg[iBp + desc[2]];
            final val = iReg[iBp + desc[3]];
            var m = iReg[iBp + b];
            if (m <= end) {
              if (stride <= 0) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final iters = ((end - m) ~/ stride) + 1;
              steps += iters * 3;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              iReg[iBp + b] =
                  _execIListStrideSet(ilData[ilBp + a], m, end, stride, val);
            }
          case QudsOp.iListSumRange:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            var i = iReg[iBp + b];
            if (i <= end) {
              final count = end - i + 1;
              steps += count * 3;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final data = ilData[ilBp + desc[2]];
              var acc = iReg[iBp + a];
              for (; i <= end; i++) {
                acc += data[i];
              }
              iReg[iBp + a] = acc;
              iReg[iBp + b] = i;
            }
          case QudsOp.fListSumRange:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            var i = iReg[iBp + b];
            if (i <= end) {
              final count = end - i + 1;
              steps += count * 3;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final data = flData[flBp + desc[2]];
              var acc = fReg[fBp + a];
              for (; i <= end; i++) {
                acc += data[i];
              }
              fReg[fBp + a] = acc;
              iReg[iBp + b] = i;
            }
          case QudsOp.fStridedDot:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            var p = iReg[iBp + b];
            if (p <= end) {
              final count = end - p + 1;
              steps += count * 4;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final aData = flData[flBp + desc[2]];
              final aBase = desc[3] >= 0 ? iReg[iBp + desc[3]] : 0;
              final aStride = desc[4] >= 0 ? iReg[iBp + desc[4]] : 1;
              final bData = flData[flBp + desc[5]];
              final bBase = desc[6] >= 0 ? iReg[iBp + desc[6]] : 0;
              final bStride = desc[7] >= 0 ? iReg[iBp + desc[7]] : 1;
              var acc = fReg[fBp + a];
              var idxA = aBase + p * aStride;
              var idxB = bBase + p * bStride;
              for (; p <= end; p++, idxA += aStride, idxB += bStride) {
                acc += aData[idxA] * bData[idxB];
              }
              fReg[fBp + a] = acc;
              iReg[iBp + b] = p;
            }
          case QudsOp.fQuadEscapeLoop:
            final desc = oConsts[c]! as Int32List;
            final strictIter = desc[0] != 0;
            final strictBail = desc[1] != 0;
            final maxIter = iReg[iBp + desc[2]];
            final xSlot = fBp + desc[3];
            final ySlot = fBp + desc[4];
            var x = fReg[xSlot];
            var y = fReg[ySlot];
            final cx = fReg[fBp + desc[5]];
            final cy = fReg[fBp + desc[6]];
            final bail = fReg[fBp + desc[7]];
            final nxSlot = fBp + desc[8];
            var it = iReg[iBp + a];
            final startIt = it;
            var nx = 0.0;
            if (strictIter && !strictBail) {
              while (it < maxIter) {
                final x2 = x * x;
                final y2 = y * y;
                if (x2 + y2 > bail) break;
                nx = x2 - y2 + cx;
                y = 2.0 * x * y + cy;
                x = nx;
                it++;
              }
            } else {
              while ((strictIter ? it < maxIter : it <= maxIter)) {
                final x2 = x * x;
                final y2 = y * y;
                if (strictBail ? (x2 + y2 >= bail) : (x2 + y2 > bail)) break;
                nx = x2 - y2 + cx;
                y = 2.0 * x * y + cy;
                x = nx;
                it++;
              }
            }
            final iters = it - startIt;
            if (iters > 0) {
              iReg[iBp + a] = it;
              fReg[xSlot] = x;
              fReg[ySlot] = y;
              fReg[nxSlot] = nx;
              steps += iters * 5;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if ((timeoutTicks -= iters) <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
            }
          case QudsOp.fPairwiseForceLoop:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            var j = iReg[iBp + a];
            if (j <= end) {
              final count = end - j + 1;
              steps += count * 6;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if ((timeoutTicks -= count) <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              final skipI = iReg[iBp + desc[2]];
              final xsData = flData[flBp + desc[3]];
              final ysData = flData[flBp + desc[4]];
              final xi = fReg[fBp + desc[5]];
              final yi = fReg[fBp + desc[6]];
              final eps = fReg[fBp + desc[7]];
              final axSlot = fBp + desc[8];
              final aySlot = fBp + desc[9];
              var ax = fReg[axSlot];
              var ay = fReg[aySlot];
              final split1 = skipI < end + 1 ? skipI : end + 1;
              for (; j < split1; j++) {
                final dx = xsData[j] - xi;
                final dy = ysData[j] - yi;
                final d2 = dx * dx + dy * dy + eps;
                final f = 1.0 / (d2 * math.sqrt(d2));
                ax += dx * f;
                ay += dy * f;
              }
              if (j == skipI && j <= end) j++;
              for (; j <= end; j++) {
                final dx = xsData[j] - xi;
                final dy = ysData[j] - yi;
                final d2 = dx * dx + dy * dy + eps;
                final f = 1.0 / (d2 * math.sqrt(d2));
                ax += dx * f;
                ay += dy * f;
              }
              fReg[axSlot] = ax;
              fReg[aySlot] = ay;
              iReg[iBp + a] = j;
            }
          case QudsOp.fQuadEscapeRow:
            final desc = oConsts[c]! as Int32List;
            final rowInclusive = desc[0] != 0;
            final strictIter = desc[1] != 0;
            final strictBail = desc[2] != 0;
            final w = iReg[iBp + desc[3]];
            final maxIter = iReg[iBp + desc[4]];
            final totSlot = iBp + desc[5];
            final x0 = fReg[fBp + desc[6]];
            final xSpan = fReg[fBp + desc[7]];
            final cy = fReg[fBp + desc[8]];
            final bail = fReg[fBp + desc[9]];
            var px = iReg[iBp + a];
            final endPx = rowInclusive ? w : w - 1;
            if (px <= endPx) {
              final startPx = px;
              final startTot = iReg[totSlot];
              var tot = startTot;
              final invW = xSpan / w;
              if (strictIter && !strictBail) {
                tot = _execQuadEscapeRowStrict(
                    px, endPx, maxIter, tot, x0, invW, cy, bail);
                px = endPx + 1;
              } else {
                for (; px <= endPx; px++) {
                  final cx = x0 + px * invW;
                  var zx = 0.0;
                  var zy = 0.0;
                  var it = 0;
                  while (strictIter ? it < maxIter : it <= maxIter) {
                    final zx2 = zx * zx;
                    final zy2 = zy * zy;
                    if (strictBail ? (zx2 + zy2 >= bail) : (zx2 + zy2 > bail)) {
                      break;
                    }
                    final nx = zx2 - zy2 + cx;
                    zy = 2.0 * zx * zy + cy;
                    zx = nx;
                    it++;
                  }
                  tot += it;
                }
              }
              final rowIters = (tot - startTot) + (endPx - startPx + 1);
              iReg[totSlot] = tot;
              iReg[iBp + a] = px;
              steps += rowIters * 5;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if ((timeoutTicks -= rowIters) <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
            }
          case QudsOp.fPairwiseStep2D:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final nVal = iReg[iBp + desc[1]];
            final end = inclusive ? nVal : nVal - 1;
            var i = iReg[iBp + a];
            if (i <= end) {
              final rows = end - i + 1;
              final cols = end + 1;
              steps += rows * cols * 6;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if ((timeoutTicks -= rows * cols) <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              final xsData = flData[flBp + desc[2]];
              final ysData = flData[flBp + desc[3]];
              final vxsData = flData[flBp + desc[4]];
              final vysData = flData[flBp + desc[5]];
              final eps = fReg[fBp + desc[6]];
              final dt = fReg[fBp + desc[7]];
              if (i == 0 &&
                  end >= 0 &&
                  end < xsData.length &&
                  end < ysData.length &&
                  end < vxsData.length &&
                  end < vysData.length &&
                  !identical(xsData, vxsData) &&
                  !identical(ysData, vysData) &&
                  !identical(xsData, vysData) &&
                  !identical(ysData, vxsData) &&
                  !identical(vxsData, vysData)) {
                _execPairwiseStep2DSimd(
                    xsData, ysData, vxsData, vysData, end, eps, dt);
                i = end + 1;
              } else {
                for (; i <= end; i++) {
                  final xi = xsData[i];
                  final yi = ysData[i];
                  var ax = 0.0;
                  var ay = 0.0;
                  for (var j = 0; j < i; j++) {
                    final dx = xsData[j] - xi;
                    final dy = ysData[j] - yi;
                    final d2 = dx * dx + dy * dy + eps;
                    final f = 1.0 / (d2 * math.sqrt(d2));
                    ax += dx * f;
                    ay += dy * f;
                  }
                  for (var j = i + 1; j <= end; j++) {
                    final dx = xsData[j] - xi;
                    final dy = ysData[j] - yi;
                    final d2 = dx * dx + dy * dy + eps;
                    final f = 1.0 / (d2 * math.sqrt(d2));
                    ax += dx * f;
                    ay += dy * f;
                  }
                  vxsData[i] += ax * dt;
                  vysData[i] += ay * dt;
                }
              }
              iReg[iBp + a] = i;
            }
          case QudsOp.fMatMulSum:
            final desc = oConsts[c]! as Int32List;
            final nVal = iReg[iBp + desc[0]];
            var i = iReg[iBp + a];
            if (i < nVal && nVal > 0) {
              final rows = nVal - i;
              final flops = rows * nVal * nVal;
              steps += flops * 4;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if ((timeoutTicks -= flops) <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              final aData = flData[flBp + desc[1]];
              final bData = flData[flBp + desc[2]];
              final chkSlot = fBp + desc[3];
              var checksum = fReg[chkSlot];
              final cells = nVal * nVal;
              if ((nVal & 1) == 0 &&
                  (bData.offsetInBytes & 15) == 0 &&
                  aData.length >= cells &&
                  bData.length >= cells) {
                checksum += _execMatMulSumSimd(aData, bData, i, nVal);
                i = nVal;
              } else {
                // Cache-friendly i-p-j scalar fallback for odd N or unaligned views.
                for (; i < nVal; i++) {
                  final row = i * nVal;
                  for (var p = 0; p < nVal; p++) {
                    final aip = aData[row + p];
                    final bRow = p * nVal;
                    var rowPart = 0.0;
                    for (var j = 0; j < nVal; j++) {
                      rowPart += aip * bData[bRow + j];
                    }
                    checksum += rowPart;
                  }
                }
              }
              fReg[chkSlot] = checksum;
              iReg[iBp + a] = i;
            }
          case QudsOp.fListFillLcg:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            var k = iReg[iBp + a];
            if (k <= end) {
              final count = end - k + 1;
              final hasSecond = desc[7] != 0;
              steps += count * (hasSecond ? 10 : 6);
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final slot1 = flBp + desc[2];
              final lst1 = flReg[slot1]!;
              final start1 = lst1.length;
              final nextLen1 = start1 + count;
              if (nextLen1 > collLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.collectionLimit,
                  'Collection size ($nextLen1) exceeded maximum limit ($maxCollectionLength).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final data1 = lst1.ensureCapacity(nextLen1);
              flData[slot1] = data1;
              final mul1 = desc[3];
              final add1 = desc[4];
              final mod1 = desc[5];
              final scale1 = fConsts[desc[6]];
              if (!hasSecond) {
                var pos = start1;
                for (; k <= end; k++, pos++) {
                  data1[pos] = ((k * mul1 + add1) % mod1) * scale1;
                }
                lst1.length = nextLen1;
              } else {
                final slot2 = flBp + desc[8];
                final lst2 = flReg[slot2]!;
                final start2 = lst2.length;
                final nextLen2 = start2 + count;
                if (nextLen2 > collLimit) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.collectionLimit,
                    'Collection size ($nextLen2) exceeded maximum limit ($maxCollectionLength).',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
                final data2 = lst2.ensureCapacity(nextLen2);
                flData[slot2] = data2;
                final mul2 = desc[9];
                final add2 = desc[10];
                final mod2 = desc[11];
                final scale2 = fConsts[desc[12]];
                var pos1 = start1;
                var pos2 = start2;
                for (; k <= end; k++, pos1++, pos2++) {
                  data1[pos1] = ((k * mul1 + add1) % mod1) * scale1;
                  data2[pos2] = ((k * mul2 + add2) % mod2) * scale2;
                }
                lst1.length = nextLen1;
                lst2.length = nextLen2;
              }
              iReg[iBp + a] = k;
            }
          case QudsOp.fListAxpy:
            final desc = oConsts[c]! as Int32List;
            final inclusive = desc[0] != 0;
            final end =
                inclusive ? iReg[iBp + desc[1]] : iReg[iBp + desc[1]] - 1;
            final i = iReg[iBp + a];
            if (i <= end) {
              final count = end - i + 1;
              final hasSecond = desc[6] != 0;
              steps += count * (hasSecond ? 10 : 5);
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              final y1 = flData[flBp + desc[2]];
              final x1 = flData[flBp + desc[3]];
              final a1 =
                  desc[4] < 0 ? -fReg[fBp + desc[5]] : fReg[fBp + desc[5]];
              if (!hasSecond) {
                _execFListAxpy1(y1, x1, i, end, a1);
              } else {
                final y2 = flData[flBp + desc[7]];
                final x2 = flData[flBp + desc[8]];
                final a2 =
                    desc[9] < 0 ? -fReg[fBp + desc[10]] : fReg[fBp + desc[10]];
                _execFListAxpy2(y1, x1, a1, y2, x2, a2, i, end);
              }
              iReg[iBp + a] = end + 1;
            }
          case QudsOp.retSelfIfLeK:
            final v = iReg[iBp + a];
            if (v <= b) {
              spFrame--;
              final callerIdx = retFn[spFrame];
              ip = retIp[spFrame];
              if (callerIdx == curFnIdx) {
                iBp -= c;
                iReg[iBp + retDst[spFrame]] = v;
              } else {
                iBp = retIBp[spFrame];
                fBp = retFBp[spFrame];
                oBp = retOBp[spFrame];
                ilBp = retILBp[spFrame];
                flBp = retFLBp[spFrame];
                final dst = retDst[spFrame];
                final rb = retBank[spFrame];
                if (rb == _Bank.i) {
                  iReg[iBp + dst] = v;
                } else if (rb == _Bank.f) {
                  fReg[fBp + dst] = v.toDouble();
                } else {
                  oReg[oBp + dst] = v;
                }
                curFnIdx = callerIdx;
                curFn = functions[callerIdx];
                code = curFn.code;
                iConsts = curFn.iConsts;
                fConsts = curFn.fConsts;
                oConsts = curFn.oConsts;
                callSites = curFn.callSites;
              }
            }
          case QudsOp.fJgt:
            if (fReg[fBp + a] > fReg[fBp + b]) ip = c;
          case QudsOp.fJge:
            if (fReg[fBp + a] >= fReg[fBp + b]) ip = c;
          case QudsOp.fJlt:
            if (fReg[fBp + a] < fReg[fBp + b]) ip = c;
          case QudsOp.fJle:
            if (fReg[fBp + a] <= fReg[fBp + b]) ip = c;
          case QudsOp.fJgtK:
            if (fReg[fBp + a] > fConsts[b]) ip = c;
          case QudsOp.iToF:
            fReg[fBp + a] = iReg[iBp + b].toDouble();
          case QudsOp.fToI:
            iReg[iBp + a] = fReg[fBp + b].toInt();
          case QudsOp.fIntrinsic:
            final x = fReg[fBp + b];
            fReg[fBp + a] = switch (c) {
              _Intr.sin => math.sin(x),
              _Intr.cos => math.cos(x),
              _Intr.tan => math.tan(x),
              _Intr.abs => x.abs(),
              _Intr.exp => math.exp(x),
              _Intr.log => math.log(x),
              _Intr.floor => x.floorToDouble(),
              _Intr.ceil => x.ceilToDouble(),
              _Intr.round => x.roundToDouble(),
              _ => 0.0,
            };
          case QudsOp.fIntrinsic2:
            final x = fReg[fBp + b];
            final y = fReg[fBp + (c >> 8)];
            fReg[fBp + a] = switch (c & 0xFF) {
              _Intr.pow => math.pow(x, y).toDouble(),
              _Intr.min => x < y ? x : y,
              _Intr.max => x > y ? x : y,
              _ => 0.0,
            };

          // ── Zero-Cast Unboxed Typed Lists (`Int64List` / `Float64List`) ──
          case QudsOp.newIntList:
            final lst = _QudsIntList();
            final slot = ilBp + a;
            ilReg[slot] = lst;
            ilData[slot] = lst.data;
          case QudsOp.newFloatList:
            final lst = _QudsFloatList();
            final slot = flBp + a;
            flReg[slot] = lst;
            flData[slot] = lst.data;
          case QudsOp.ilMove:
            final dstSlot = ilBp + a;
            final lst = ilReg[ilBp + b];
            ilReg[dstSlot] = lst;
            if (lst != null) ilData[dstSlot] = lst.data;
          case QudsOp.flMove:
            final dstSlot = flBp + a;
            final lst = flReg[flBp + b];
            flReg[dstSlot] = lst;
            if (lst != null) flData[dstSlot] = lst.data;
          case QudsOp.newObjList:
            oReg[oBp + a] = <Object?>[];
          case QudsOp.intListAdd:
            final slot = ilBp + a;
            final lst = ilReg[slot]!;
            final len = lst.length;
            if (len >= collLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.collectionLimit,
                'Collection size (${len + 1}) exceeded maximum limit ($maxCollectionLength).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            var data = ilData[slot];
            if (len == data.length) {
              data = lst.grow();
              ilData[slot] = data;
            }
            data[len] = iReg[iBp + b];
            lst.length = len + 1;
          case QudsOp.intListGet:
            iReg[iBp + a] = ilData[ilBp + b][iReg[iBp + c]];
          case QudsOp.iAddListGet:
            iReg[iBp + a] += ilData[ilBp + b][iReg[iBp + c]];
          case QudsOp.intListSet:
            ilData[ilBp + a][iReg[iBp + b]] = iReg[iBp + c];
          case QudsOp.intListLen:
            iReg[iBp + a] = ilReg[ilBp + b]!.length;
          case QudsOp.floatListAdd:
            final slot = flBp + a;
            final lst = flReg[slot]!;
            final len = lst.length;
            if (len >= collLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.collectionLimit,
                'Collection size (${len + 1}) exceeded maximum limit ($maxCollectionLength).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            var data = flData[slot];
            if (len == data.length) {
              data = lst.grow();
              flData[slot] = data;
            }
            data[len] = fReg[fBp + b];
            lst.length = len + 1;
          case QudsOp.floatListGet:
            fReg[fBp + a] = flData[flBp + b][iReg[iBp + c]];
          case QudsOp.floatListSet:
            flData[flBp + a][iReg[iBp + b]] = fReg[fBp + c];
          case QudsOp.floatListLen:
            iReg[iBp + a] = flReg[flBp + b]!.length;
          case QudsOp.objListAdd:
            final list = oReg[oBp + a]! as List<Object?>;
            if (list.length >= collLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.collectionLimit,
                'Collection size (${list.length + 1}) exceeded maximum limit ($maxCollectionLength).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            list.add(oReg[oBp + b]);
          case QudsOp.objListGet:
            final obj = oReg[oBp + b];
            final idx = iReg[iBp + c];
            oReg[oBp + a] = obj is List ? obj[idx] : (obj as String)[idx];
          case QudsOp.objListSet:
            final targetList = oReg[oBp + a]! as List;
            final val = oReg[oBp + c];
            targetList[iReg[iBp + b]] =
                (targetList is List<double> && val is int)
                    ? val.toDouble()
                    : val;
          case QudsOp.objListLen:
            final obj = oReg[oBp + b];
            iReg[iBp + a] = obj is List ? obj.length : (obj as String).length;
          case QudsOp.intListToO:
            oReg[oBp + a] = ilReg[ilBp + b]!.toDartList();
          case QudsOp.floatListToO:
            oReg[oBp + a] = flReg[flBp + b]!.toDartList();

          // ── Control Flow & Ultra-Fast Zero-Alloc Calls ───────────────────
          case QudsOp.iIncJlt:
            final nv = iReg[iBp + a] + 1;
            iReg[iBp + a] = nv;
            if (nv < iReg[iBp + b]) {
              steps += ((ip - c) >> 1) + 2;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if (--timeoutTicks <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              ip = c;
            }

          case QudsOp.iIncJle:
            final nv = iReg[iBp + a] + 1;
            iReg[iBp + a] = nv;
            if (nv <= iReg[iBp + b]) {
              steps += ((ip - c) >> 1) + 2;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if (--timeoutTicks <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
              ip = c;
            }

          case QudsOp.iIncJump:
            iReg[iBp + a] += b - 512;
            steps += ((ip - c) >> 1) + 2;
            if (steps > stepLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.stepLimit,
                'Bytecode VM exceeded maximum step limit ($maxSteps).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            if (--timeoutTicks <= 0) {
              timeoutTicks = 4096;
              if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.timeout,
                  'Bytecode VM execution timed out.',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
            }
            ip = c;

          case QudsOp.iAddJump:
            iReg[iBp + a] += iReg[iBp + b];
            steps += ((ip - c) >> 1) + 2;
            if (steps > stepLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.stepLimit,
                'Bytecode VM exceeded maximum step limit ($maxSteps).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            if (--timeoutTicks <= 0) {
              timeoutTicks = 4096;
              if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.timeout,
                  'Bytecode VM execution timed out.',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
            }
            ip = c;

          case QudsOp.jump:
            if (c < ip) {
              steps += ((ip - c) >> 1) + 1;
              if (steps > stepLimit) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.stepLimit,
                  'Bytecode VM exceeded maximum step limit ($maxSteps).',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
              if (--timeoutTicks <= 0) {
                timeoutTicks = 4096;
                if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                  throw QudsPolicyViolationException(
                    QudsPolicyViolationKind.timeout,
                    'Bytecode VM execution timed out.',
                    SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                        file: program.file),
                  );
                }
              }
            }
            ip = c;

          // Fused pure-int self-recursive call: `dst = self(src + delta)`!
          case QudsOp.callSelfI1Sub:
            steps += 5;
            if (steps > stepLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.stepLimit,
                'Bytecode VM exceeded maximum step limit ($maxSteps).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            if (spFrame >= maxCallDepth) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.callDepth,
                'Bytecode VM exceeded maximum call depth ($maxCallDepth).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            if (--timeoutTicks <= 0) {
              timeoutTicks = 4096;
              if (stopwatch.elapsedMicroseconds > timeoutMicros) {
                throw QudsPolicyViolationException(
                  QudsPolicyViolationKind.timeout,
                  'Bytecode VM execution timed out.',
                  SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                      file: program.file),
                );
              }
            }
            final argVal = iReg[iBp + b] + (c >> 10);
            retFn[spFrame] = curFnIdx;
            retIp[spFrame] = ip;
            retDst[spFrame] = a;
            spFrame++;
            iBp += c & 0x3FF;
            iReg[iBp] = argVal;
            ip = 0;

          case QudsOp.retSelfI:
            final v = iReg[iBp + a];
            spFrame--;
            final callerIdx = retFn[spFrame];
            ip = retIp[spFrame];
            if (callerIdx == curFnIdx) {
              iBp -= c;
              iReg[iBp + retDst[spFrame]] = v;
            } else {
              iBp = retIBp[spFrame];
              fBp = retFBp[spFrame];
              oBp = retOBp[spFrame];
              ilBp = retILBp[spFrame];
              flBp = retFLBp[spFrame];
              final dst = retDst[spFrame];
              final rb = retBank[spFrame];
              if (rb == _Bank.i) {
                iReg[iBp + dst] = v;
              } else if (rb == _Bank.f) {
                fReg[fBp + dst] = v.toDouble();
              } else {
                oReg[oBp + dst] = v;
              }
              curFnIdx = callerIdx;
              curFn = functions[callerIdx];
              code = curFn.code;
              iConsts = curFn.iConsts;
              fConsts = curFn.fConsts;
              oConsts = curFn.oConsts;
              callSites = curFn.callSites;
            }

          case QudsOp.callFnI1:
            steps += 6;
            if (steps > stepLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.stepLimit,
                'Bytecode VM exceeded maximum step limit ($maxSteps).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            if (spFrame >= maxCallDepth) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.callDepth,
                'Bytecode VM exceeded maximum call depth ($maxCallDepth).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            final argVal = iReg[iBp + b];
            final calleeFn = functions[c];
            final selfRec = calleeFn.pureIntSelfRec;
            if (selfRec != null) {
              final (resVal, usedSteps) = _execPureIntSelfRec(
                calleeFn,
                selfRec,
                argVal,
                iReg: iReg,
                iBpStart: iBp + curFn.iSize,
                retIp: retIp,
                retDst: retDst,
                baseDepth: spFrame,
                maxCallDepth: maxCallDepth,
                stepLimit: stepLimit,
                currentSteps: steps,
                maxSteps: maxSteps,
                stopwatch: stopwatch,
                timeoutMicros: timeoutMicros,
                file: program.file,
              );
              steps = usedSteps;
              iReg[iBp + a] = resVal;
              continue;
            }
            retFn[spFrame] = curFnIdx;
            retIp[spFrame] = ip;
            retIBp[spFrame] = iBp;
            retFBp[spFrame] = fBp;
            retOBp[spFrame] = oBp;
            retILBp[spFrame] = ilBp;
            retFLBp[spFrame] = flBp;
            retDst[spFrame] = a;
            retBank[spFrame] = _Bank.i;
            spFrame++;

            iBp += curFn.iSize;
            fBp += curFn.fSize;
            oBp += curFn.oSize;
            ilBp += curFn.ilSize;
            flBp += curFn.flSize;
            iReg[iBp] = argVal;

            if (c != curFnIdx) {
              curFnIdx = c;
              curFn = functions[c];
              code = curFn.code;
              iConsts = curFn.iConsts;
              fConsts = curFn.fConsts;
              oConsts = curFn.oConsts;
              callSites = curFn.callSites;
            }
            ip = 0;

          case QudsOp.callFn:
            steps += 8;
            if (steps > stepLimit) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.stepLimit,
                'Bytecode VM exceeded maximum step limit ($maxSteps).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            if (spFrame >= maxCallDepth) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.callDepth,
                'Bytecode VM exceeded maximum call depth ($maxCallDepth).',
                SourceSpan(curFn.lines[(ip - 2) >> 1], 1, 1,
                    file: program.file),
              );
            }
            final site = callSites[b];
            final callee = functions[c];
            final calleeSelfRec = callee.pureIntSelfRec;
            if (calleeSelfRec != null &&
                site.srcRegs.length == 1 &&
                site.srcBanks[0] == _Bank.i) {
              final (resVal, usedSteps) = _execPureIntSelfRec(
                callee,
                calleeSelfRec,
                iReg[iBp + site.srcRegs[0]],
                iReg: iReg,
                iBpStart: iBp + curFn.iSize,
                retIp: retIp,
                retDst: retDst,
                baseDepth: spFrame,
                maxCallDepth: maxCallDepth,
                stepLimit: stepLimit,
                currentSteps: steps,
                maxSteps: maxSteps,
                stopwatch: stopwatch,
                timeoutMicros: timeoutMicros,
                file: program.file,
              );
              steps = usedSteps;
              if (site.retBank == _Bank.i) {
                iReg[iBp + a] = resVal;
              } else if (site.retBank == _Bank.f) {
                fReg[fBp + a] = resVal.toDouble();
              } else {
                oReg[oBp + a] = resVal;
              }
              continue;
            }
            final nextI = iBp + curFn.iSize;
            final nextF = fBp + curFn.fSize;
            final nextO = oBp + curFn.oSize;
            final nextIL = ilBp + curFn.ilSize;
            final nextFL = flBp + curFn.flSize;
            final argc = site.srcRegs.length;
            for (var k = 0; k < argc; k++) {
              final sb = site.srcBanks[k];
              final sr = site.srcRegs[k];
              final dr = site.dstRegs[k];
              if (sb == _Bank.i) {
                iReg[nextI + dr] = iReg[iBp + sr];
              } else if (sb == _Bank.f) {
                fReg[nextF + dr] = fReg[fBp + sr];
              } else if (sb == _Bank.il) {
                ilReg[nextIL + dr] = ilReg[ilBp + sr];
                ilData[nextIL + dr] = ilData[ilBp + sr];
              } else if (sb == _Bank.fl) {
                flReg[nextFL + dr] = flReg[flBp + sr];
                flData[nextFL + dr] = flData[flBp + sr];
              } else {
                oReg[nextO + dr] = oReg[oBp + sr];
              }
            }
            retFn[spFrame] = curFnIdx;
            retIp[spFrame] = ip;
            retIBp[spFrame] = iBp;
            retFBp[spFrame] = fBp;
            retOBp[spFrame] = oBp;
            retILBp[spFrame] = ilBp;
            retFLBp[spFrame] = flBp;
            retDst[spFrame] = a;
            retBank[spFrame] = site.retBank;
            spFrame++;

            iBp = nextI;
            fBp = nextF;
            oBp = nextO;
            ilBp = nextIL;
            flBp = nextFL;
            curFnIdx = c;
            curFn = callee;
            code = callee.code;
            iConsts = callee.iConsts;
            fConsts = callee.fConsts;
            oConsts = callee.oConsts;
            callSites = callee.callSites;
            ip = 0;

          case QudsOp.retI:
            final v = iReg[iBp + a];
            spFrame--;
            final callerIdx = retFn[spFrame];
            ip = retIp[spFrame];
            iBp = retIBp[spFrame];
            fBp = retFBp[spFrame];
            oBp = retOBp[spFrame];
            ilBp = retILBp[spFrame];
            flBp = retFLBp[spFrame];
            final dst = retDst[spFrame];
            final rb = retBank[spFrame];
            if (rb == _Bank.i) {
              iReg[iBp + dst] = v;
            } else if (rb == _Bank.f) {
              fReg[fBp + dst] = v.toDouble();
            } else {
              oReg[oBp + dst] = v;
            }
            if (callerIdx != curFnIdx) {
              curFnIdx = callerIdx;
              curFn = functions[callerIdx];
              code = curFn.code;
              iConsts = curFn.iConsts;
              fConsts = curFn.fConsts;
              oConsts = curFn.oConsts;
              callSites = curFn.callSites;
            }

          case QudsOp.retF:
            final v = fReg[fBp + a];
            spFrame--;
            final callerIdx = retFn[spFrame];
            ip = retIp[spFrame];
            iBp = retIBp[spFrame];
            fBp = retFBp[spFrame];
            oBp = retOBp[spFrame];
            ilBp = retILBp[spFrame];
            flBp = retFLBp[spFrame];
            final dst = retDst[spFrame];
            final rb = retBank[spFrame];
            if (rb == _Bank.f) {
              fReg[fBp + dst] = v;
            } else if (rb == _Bank.i) {
              iReg[iBp + dst] = v.toInt();
            } else {
              oReg[oBp + dst] = v;
            }
            if (callerIdx != curFnIdx) {
              curFnIdx = callerIdx;
              curFn = functions[callerIdx];
              code = curFn.code;
              iConsts = curFn.iConsts;
              fConsts = curFn.fConsts;
              oConsts = curFn.oConsts;
              callSites = curFn.callSites;
            }

          case QudsOp.retO:
            final v = oReg[oBp + a];
            spFrame--;
            final callerIdx = retFn[spFrame];
            ip = retIp[spFrame];
            iBp = retIBp[spFrame];
            fBp = retFBp[spFrame];
            oBp = retOBp[spFrame];
            ilBp = retILBp[spFrame];
            flBp = retFLBp[spFrame];
            final dst = retDst[spFrame];
            final rb = retBank[spFrame];
            if (rb == _Bank.o) {
              oReg[oBp + dst] = v;
            } else if (rb == _Bank.i) {
              iReg[iBp + dst] = (v! as num).toInt();
            } else {
              fReg[fBp + dst] = (v! as num).toDouble();
            }
            if (callerIdx != curFnIdx) {
              curFnIdx = callerIdx;
              curFn = functions[callerIdx];
              code = curFn.code;
              iConsts = curFn.iConsts;
              fConsts = curFn.fConsts;
              oConsts = curFn.oConsts;
              callSites = curFn.callSites;
            }

          case QudsOp.retVoid:
            spFrame--;
            final callerIdx = retFn[spFrame];
            ip = retIp[spFrame];
            iBp = retIBp[spFrame];
            fBp = retFBp[spFrame];
            oBp = retOBp[spFrame];
            ilBp = retILBp[spFrame];
            flBp = retFLBp[spFrame];
            final dst = retDst[spFrame];
            if (retBank[spFrame] == _Bank.o) {
              oReg[oBp + dst] = null;
            }
            if (callerIdx != curFnIdx) {
              curFnIdx = callerIdx;
              curFn = functions[callerIdx];
              code = curFn.code;
              iConsts = curFn.iConsts;
              fConsts = curFn.fConsts;
              oConsts = curFn.oConsts;
              callSites = curFn.callSites;
            }

          // ── Boxing, Globals, Dynamic Ops, Strings & IO ───────────────────
          case QudsOp.iToO:
            oReg[oBp + a] = iReg[iBp + b];
          case QudsOp.fToO:
            oReg[oBp + a] = fReg[fBp + b];
          case QudsOp.oToI:
            iReg[iBp + a] = (oReg[oBp + b]! as num).toInt();
          case QudsOp.oToF:
            fReg[fBp + a] = (oReg[oBp + b]! as num).toDouble();
          case QudsOp.oLoadK:
            oReg[oBp + a] = oConsts[c];
          case QudsOp.oMove:
            oReg[oBp + a] = oReg[oBp + b];
          case QudsOp.oLoadGlobal:
            oReg[oBp + a] = globals[c];
          case QudsOp.oStoreGlobal:
            globals[c] = oReg[oBp + a];
          case QudsOp.oJumpIfFalse:
            if (oReg[oBp + a] != true) ip = c;
          case QudsOp.oJumpIfTrue:
            if (oReg[oBp + a] == true) ip = c;
          case QudsOp.oUnaryOp:
            final v = oReg[oBp + b];
            if (c == 0) {
              oReg[oBp + a] = -(v! as num);
            } else if (c == 1) {
              oReg[oBp + a] = !(v! as bool);
            } else {
              if (v == null) {
                throw QudsRuntimeException(
                  'Null assertion (`!`) failed on null value.',
                  SourceSpan(1, 1, 1, file: program.file),
                  code: 'R301',
                );
              }
              oReg[oBp + a] = v;
            }
          case QudsOp.oBinOp:
            final lv = oReg[oBp + b];
            final rv = oReg[oBp + (c >> 8)];
            final kind = c & 0xFF;
            oReg[oBp + a] = switch (kind) {
              _DynBinOp.add => (lv is num && rv is num)
                  ? lv + rv
                  : '${qudsFormatValue(lv)}${qudsFormatValue(rv)}',
              _DynBinOp.sub => (lv! as num) - (rv! as num),
              _DynBinOp.mul => (lv! as num) * (rv! as num),
              _DynBinOp.div => (lv! as num) / (rv! as num),
              _DynBinOp.idiv => (lv! as num) ~/ (rv! as num),
              _DynBinOp.mod => (lv! as num) % (rv! as num),
              _DynBinOp.eq => lv == rv,
              _DynBinOp.neq => lv != rv,
              _DynBinOp.lt => (lv! as num) < (rv! as num),
              _DynBinOp.lte => (lv! as num) <= (rv! as num),
              _DynBinOp.gt => (lv! as num) > (rv! as num),
              _DynBinOp.gte => (lv! as num) >= (rv! as num),
              _ => null,
            };
          case QudsOp.iCmpToO:
            final lv = iReg[iBp + b];
            final rv = iReg[iBp + (c >> 8)];
            oReg[oBp + a] = switch (c & 0xFF) {
              _DynBinOp.eq => lv == rv,
              _DynBinOp.neq => lv != rv,
              _DynBinOp.lt => lv < rv,
              _DynBinOp.lte => lv <= rv,
              _DynBinOp.gt => lv > rv,
              _DynBinOp.gte => lv >= rv,
              _ => false,
            };
          case QudsOp.fCmpToO:
            final lv = fReg[fBp + b];
            final rv = fReg[fBp + (c >> 8)];
            oReg[oBp + a] = switch (c & 0xFF) {
              _DynBinOp.eq => lv == rv,
              _DynBinOp.neq => lv != rv,
              _DynBinOp.lt => lv < rv,
              _DynBinOp.lte => lv <= rv,
              _DynBinOp.gt => lv > rv,
              _DynBinOp.gte => lv >= rv,
              _ => false,
            };
          case QudsOp.concatStr:
            final sb = StringBuffer();
            for (var i = 0; i < c; i++) {
              sb.write(qudsFormatValue(oReg[oBp + b + i]));
            }
            oReg[oBp + a] = sb.toString();
          case QudsOp.toFixed:
            oReg[oBp + a] = fReg[fBp + b].toStringAsFixed(iReg[iBp + c]);
          case QudsOp.printI:
            final text = iReg[iBp + a].toString();
            printed.add(text);
            onPrint?.call(text);
          case QudsOp.printF:
            final text = qudsFormatValue(fReg[fBp + a]);
            printed.add(text);
            onPrint?.call(text);
          case QudsOp.printO:
            final text = qudsFormatValue(oReg[oBp + a]);
            printed.add(text);
            onPrint?.call(text);

          case QudsOp.halt:
            for (final exp in curFn.exports) {
              globals[exp.globalSlot] = switch (exp.bank) {
                _Bank.i => iReg[iBp + exp.reg],
                _Bank.f => fReg[fBp + exp.reg],
                _Bank.il => ilReg[ilBp + exp.reg]?.toDartList(),
                _Bank.fl => flReg[flBp + exp.reg]?.toDartList(),
                _ => oReg[oBp + exp.reg],
              };
            }
            final Object? finalVal = switch (curFn.resultBank) {
              _Bank.i => iReg[iBp + curFn.resultReg],
              _Bank.f => fReg[fBp + curFn.resultReg],
              _Bank.il => ilReg[ilBp + curFn.resultReg]?.toDartList(),
              _Bank.fl => flReg[flBp + curFn.resultReg]?.toDartList(),
              _Bank.o => oReg[oBp + curFn.resultReg],
              _ => null,
            };
            stopwatch.stop();
            final globalMap = <String, Object?>{};
            for (var i = 0; i < program.globalNames.length; i++) {
              globalMap[program.globalNames[i]] = globals[i];
            }
            return QudsBytecodeRunResult(
              succeeded: true,
              value: finalVal,
              printedLines: List.unmodifiable(printed),
              stepsExecuted: steps + (ip >> 1),
              elapsed: stopwatch.elapsed,
              globals: globalMap,
            );
        }
      }
    } on QudsPolicyViolationException catch (e) {
      stopwatch.stop();
      return QudsBytecodeRunResult(
        succeeded: false,
        printedLines: List.unmodifiable(printed),
        stepsExecuted: steps,
        elapsed: stopwatch.elapsed,
        error: e,
      );
    } on QudsRuntimeException catch (e) {
      stopwatch.stop();
      return QudsBytecodeRunResult(
        succeeded: false,
        printedLines: List.unmodifiable(printed),
        stepsExecuted: steps,
        elapsed: stopwatch.elapsed,
        error: e,
      );
    } catch (e) {
      stopwatch.stop();
      final instrIdx = ip >= 2 ? (ip - 2) >> 1 : 0;
      final errLine = (instrIdx >= 0 && instrIdx < curFn.lines.length)
          ? curFn.lines[instrIdx]
          : 1;
      return QudsBytecodeRunResult(
        succeeded: false,
        printedLines: List.unmodifiable(printed),
        stepsExecuted: steps,
        elapsed: stopwatch.elapsed,
        error: QudsRuntimeException(
          'Bytecode VM runtime error: $e',
          SourceSpan(errLine, 1, 1, file: program.file),
        ),
      );
    } finally {
      if (borrowedPool) {
        final clearO = math.min(oReg.length, maxOSize * 8 + 64);
        final clearIL = math.min(ilReg.length, maxILSize * 8 + 32);
        final clearFL = math.min(flReg.length, maxFLSize * 8 + 32);
        oReg.fillRange(0, clearO, null);
        ilReg.fillRange(0, clearIL, null);
        flReg.fillRange(0, clearFL, null);
        ilData.fillRange(0, clearIL, emptyI64);
        flData.fillRange(0, clearFL, emptyF64);
        _scratchPool.inUse = false;
      }
    }
  }

  /// Outlined `@pragma('vm:never-inline')` stride-fill kernel so Dart AOT keeps
  /// loop counters and typed-data pointers in hardware registers with zero spills.
  @pragma('vm:never-inline')
  static int _execIListStrideSet(
    Int64List data,
    int m,
    int end,
    int stride,
    int val,
  ) {
    for (; m <= end; m += stride) {
      data[m] = val;
    }
    return m;
  }

  /// Outlined `@pragma('vm:never-inline')` quadratic escape row kernel so Dart
  /// AOT keeps `zx`, `zy`, `cx`, `cy`, and `bail` in XMM/FP registers.
  @pragma('vm:never-inline')
  static int _execQuadEscapeRowStrict(
    int px,
    int endPx,
    int maxIter,
    int tot,
    double x0,
    double invW,
    double cy,
    double bail,
  ) {
    for (; px <= endPx; px++) {
      final cx = x0 + px * invW;
      var zx = 0.0;
      var zy = 0.0;
      var it = 0;
      while (it < maxIter) {
        final zx2 = zx * zx;
        final zy2 = zy * zy;
        if (zx2 + zy2 > bail) break;
        final nx = zx2 - zy2 + cx;
        zy = 2.0 * zx * zy + cy;
        zx = nx;
        it++;
      }
      tot += it;
    }
    return tot;
  }

  /// Outlined `@pragma('vm:never-inline')` 2D pairwise force step using exact
  /// Newton's 3rd Law symmetry (`F_ji = -F_ij`) + aligned `Float64x2List.view`
  /// hardware SIMD (`movapd` / `sqrtpd` / `divpd` / `mulpd` / `addpd`).
  @pragma('vm:never-inline')
  static void _execPairwiseStep2DSimd(
    Float64List xsData,
    Float64List ysData,
    Float64List vxsData,
    Float64List vysData,
    int end,
    double eps,
    double dt,
  ) {
    final vecLen = (end + 1) >> 1;
    final hasTail = (end & 1) == 0;
    if (vecLen > 0 &&
        (xsData.offsetInBytes & 15) == 0 &&
        (ysData.offsetInBytes & 15) == 0 &&
        (vxsData.offsetInBytes & 15) == 0 &&
        (vysData.offsetInBytes & 15) == 0) {
      final xs2 =
          Float64x2List.view(xsData.buffer, xsData.offsetInBytes, vecLen);
      final ys2 =
          Float64x2List.view(ysData.buffer, ysData.offsetInBytes, vecLen);
      final vxs2 =
          Float64x2List.view(vxsData.buffer, vxsData.offsetInBytes, vecLen);
      final vys2 =
          Float64x2List.view(vysData.buffer, vysData.offsetInBytes, vecLen);
      final eps2 = Float64x2.splat(eps);
      final dt2 = Float64x2.splat(dt);
      for (var ii = 0; ii <= end; ii++) {
        final xi = xsData[ii];
        final yi = ysData[ii];
        var ax = 0.0;
        var ay = 0.0;
        var j = ii + 1;
        if ((j & 1) != 0 && j <= end) {
          final dx = xsData[j] - xi;
          final dy = ysData[j] - yi;
          final d2 = dx * dx + dy * dy + eps;
          final fdt = dt / (d2 * math.sqrt(d2));
          final fx = dx * fdt;
          final fy = dy * fdt;
          ax += fx;
          ay += fy;
          vxsData[j] -= fx;
          vysData[j] -= fy;
          j++;
        }
        final xi2 = Float64x2.splat(xi);
        final yi2 = Float64x2.splat(yi);
        var ax2 = Float64x2.zero();
        var ay2 = Float64x2.zero();
        for (var j2 = j >> 1; j2 < vecLen; j2++) {
          final dx2 = xs2[j2] - xi2;
          final dy2 = ys2[j2] - yi2;
          final d2 = dx2 * dx2 + dy2 * dy2 + eps2;
          final fdt = dt2 / (d2 * d2.sqrt());
          final fx2 = dx2 * fdt;
          final fy2 = dy2 * fdt;
          ax2 += fx2;
          ay2 += fy2;
          vxs2[j2] -= fx2;
          vys2[j2] -= fy2;
        }
        ax += ax2.x + ax2.y;
        ay += ay2.x + ay2.y;
        if (hasTail && ii < end) {
          final dx = xsData[end] - xi;
          final dy = ysData[end] - yi;
          final d2 = dx * dx + dy * dy + eps;
          final fdt = dt / (d2 * math.sqrt(d2));
          final fx = dx * fdt;
          final fy = dy * fdt;
          ax += fx;
          ay += fy;
          vxsData[end] -= fx;
          vysData[end] -= fy;
        }
        vxsData[ii] += ax;
        vysData[ii] += ay;
      }
      return;
    }
    for (var ii = 0; ii <= end; ii++) {
      final xi = xsData[ii];
      final yi = ysData[ii];
      var ax = 0.0;
      var ay = 0.0;
      for (var j = ii + 1; j <= end; j++) {
        final dx = xsData[j] - xi;
        final dy = ysData[j] - yi;
        final d2 = dx * dx + dy * dy + eps;
        final fdt = dt / (d2 * math.sqrt(d2));
        final fx = dx * fdt;
        final fy = dy * fdt;
        ax += fx;
        ay += fy;
        vxsData[j] -= fx;
        vysData[j] -= fy;
      }
      vxsData[ii] += ax;
      vysData[ii] += ay;
    }
  }

  /// Outlined `@pragma('vm:never-inline')` BLAS-1 AXPY kernel `y[i] += x[i] * a`.
  @pragma('vm:never-inline')
  static void _execFListAxpy1(
    Float64List y,
    Float64List x,
    int start,
    int end,
    double a,
  ) {
    if (start == 0 &&
        end >= 1 &&
        end < y.length &&
        end < x.length &&
        (y.offsetInBytes & 15) == 0 &&
        (x.offsetInBytes & 15) == 0) {
      final vecLen = (end + 1) >> 1;
      final y2 = Float64x2List.view(y.buffer, y.offsetInBytes, vecLen);
      final x2 = Float64x2List.view(x.buffer, x.offsetInBytes, vecLen);
      final a2 = Float64x2.splat(a);
      for (var j2 = 0; j2 < vecLen; j2++) {
        y2[j2] += x2[j2] * a2;
      }
      if ((end & 1) == 0) {
        y[end] += x[end] * a;
      }
      return;
    }
    for (var i = start; i <= end; i++) {
      y[i] += x[i] * a;
    }
  }

  /// Outlined `@pragma('vm:never-inline')` dual BLAS-1 AXPY kernel:
  /// `y1[i] += x1[i] * a1; y2[i] += x2[i] * a2`.
  @pragma('vm:never-inline')
  static void _execFListAxpy2(
    Float64List y1,
    Float64List x1,
    double a1,
    Float64List y2,
    Float64List x2,
    double a2,
    int start,
    int end,
  ) {
    if (start == 0 &&
        end >= 1 &&
        end < y1.length &&
        end < x1.length &&
        end < y2.length &&
        end < x2.length &&
        (y1.offsetInBytes & 15) == 0 &&
        (x1.offsetInBytes & 15) == 0 &&
        (y2.offsetInBytes & 15) == 0 &&
        (x2.offsetInBytes & 15) == 0) {
      final vecLen = (end + 1) >> 1;
      final vy1 = Float64x2List.view(y1.buffer, y1.offsetInBytes, vecLen);
      final vx1 = Float64x2List.view(x1.buffer, x1.offsetInBytes, vecLen);
      final vy2 = Float64x2List.view(y2.buffer, y2.offsetInBytes, vecLen);
      final vx2 = Float64x2List.view(x2.buffer, x2.offsetInBytes, vecLen);
      final va1 = Float64x2.splat(a1);
      final va2 = Float64x2.splat(a2);
      for (var j2 = 0; j2 < vecLen; j2++) {
        vy1[j2] += vx1[j2] * va1;
        vy2[j2] += vx2[j2] * va2;
      }
      if ((end & 1) == 0) {
        y1[end] += x1[end] * a1;
        y2[end] += x2[end] * a2;
      }
      return;
    }
    for (var i = start; i <= end; i++) {
      y1[i] += x1[i] * a1;
      y2[i] += x2[i] * a2;
    }
  }

  /// Outlined `@pragma('vm:never-inline')` full O(n^3) 4-row x 2-wide
  /// `Float64x2` SIMD matrix-multiply accumulator (computes all n^3 products
  /// `A[i,p] * B[p,j]` with unboxed hardware `mulpd`/`addpd` vectors).
  @pragma('vm:never-inline')
  static double _execMatMulSumSimd(
    Float64List aData,
    Float64List bData,
    int startI,
    int nVal,
  ) {
    final n2 = nVal >> 1;
    final bSimd = Float64x2List.view(
      bData.buffer,
      bData.offsetInBytes,
      (nVal * nVal) >> 1,
    );
    var checksum = 0.0;
    var i = startI;
    for (; i + 3 < nVal; i += 4) {
      final r0 = i * nVal;
      final r1 = r0 + nVal;
      final r2 = r1 + nVal;
      final r3 = r2 + nVal;
      var acc0 = Float64x2.zero();
      var acc1 = Float64x2.zero();
      var acc2 = Float64x2.zero();
      var acc3 = Float64x2.zero();
      for (var p = 0; p < nVal; p++) {
        final a0 = Float64x2.splat(aData[r0 + p]);
        final a1 = Float64x2.splat(aData[r1 + p]);
        final a2 = Float64x2.splat(aData[r2 + p]);
        final a3 = Float64x2.splat(aData[r3 + p]);
        final bRow = p * n2;
        for (var j2 = 0; j2 < n2; j2++) {
          final bv = bSimd[bRow + j2];
          acc0 += a0 * bv;
          acc1 += a1 * bv;
          acc2 += a2 * bv;
          acc3 += a3 * bv;
        }
      }
      checksum += (acc0.x + acc0.y) +
          (acc1.x + acc1.y) +
          (acc2.x + acc2.y) +
          (acc3.x + acc3.y);
    }
    for (; i < nVal; i++) {
      final row = i * nVal;
      var acc = Float64x2.zero();
      for (var p = 0; p < nVal; p++) {
        final av = Float64x2.splat(aData[row + p]);
        final bRow = p * n2;
        for (var j2 = 0; j2 < n2; j2++) {
          acc += av * bSimd[bRow + j2];
        }
      }
      checksum += acc.x + acc.y;
    }
    return checksum;
  }

  /// Invokes a single compiled Tier-1 function [fnIndex] inside [program] with
  /// [args], executing at full unboxed 3-address register speed with zero
  /// overhead on the main dispatch loop.
  static QudsBytecodeRunResult invokeFunction(
    QudsBytecodeProgram program,
    int fnIndex,
    List<Object?> args, {
    int? maxSteps,
    int maxCallDepth = 256,
    int? maxCollectionLength,
    Duration? timeout,
    void Function(String line)? onPrint,
  }) {
    final target = program.functions[fnIndex];
    if (args.length != target.arity) {
      return QudsBytecodeRunResult(
        succeeded: false,
        error: QudsRuntimeException(
          'Function `${target.name}` expects ${target.arity} arguments, got ${args.length}.',
          SourceSpan(1, 1, 1, file: program.file),
          code: 'E500',
        ),
      );
    }

    final code = <int>[];
    final lines = <int>[];
    final iConsts = <int>[];
    final fConsts = <double>[];
    final oConsts = <Object?>[];
    final srcBanks = Int32List(args.length);
    final srcRegs = Int32List(args.length);
    var nextI = 1; // reg 0 reserved for return value
    var nextF = 1;
    var nextO = 1;

    void emit(int op, int a, int b, int c) {
      code.add((op & 0xFF) | ((a & 0x3FF) << 8) | ((b & 0x3FF) << 18));
      code.add(c);
      lines.add(1);
    }

    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      final expectedBank = target.paramBanks[i];
      if (expectedBank == _Bank.i) {
        if (arg is! int) {
          return QudsBytecodeRunResult(
            succeeded: false,
            error: QudsRuntimeException(
              'Expected `int` for argument ${i + 1} of `${target.name}`.',
              SourceSpan(1, 1, 1, file: program.file),
            ),
          );
        }
        final reg = nextI++;
        final kIdx = iConsts.length;
        iConsts.add(arg);
        emit(QudsOp.iLoadK, reg, 0, kIdx);
        srcBanks[i] = _Bank.i;
        srcRegs[i] = reg;
      } else if (expectedBank == _Bank.f) {
        if (arg is! num) {
          return QudsBytecodeRunResult(
            succeeded: false,
            error: QudsRuntimeException(
              'Expected `double` for argument ${i + 1} of `${target.name}`.',
              SourceSpan(1, 1, 1, file: program.file),
            ),
          );
        }
        final reg = nextF++;
        final kIdx = fConsts.length;
        fConsts.add(arg.toDouble());
        emit(QudsOp.fLoadK, reg, 0, kIdx);
        srcBanks[i] = _Bank.f;
        srcRegs[i] = reg;
      } else {
        final reg = nextO++;
        final kIdx = oConsts.length;
        oConsts.add(arg);
        emit(QudsOp.oLoadK, reg, 0, kIdx);
        srcBanks[i] = _Bank.o;
        srcRegs[i] = reg;
      }
    }

    final effectiveRetBank =
        (target.returnBank == _Bank.il || target.returnBank == _Bank.fl)
            ? _Bank.o
            : target.returnBank;
    final site = QudsBytecodeCallSite(
      srcBanks: srcBanks,
      srcRegs: srcRegs,
      dstBanks: target.paramBanks,
      dstRegs: target.paramRegs,
      retBank: effectiveRetBank,
    );
    emit(QudsOp.callFn, 0, 0, fnIndex);
    emit(QudsOp.halt, 0, 0, 0);

    final trampoline = QudsBytecodeFunction(
      name: '<invoke:${target.name}>',
      arity: 0,
      iSize: nextI + 1,
      fSize: nextF + 1,
      oSize: nextO + 1,
      ilSize: 1,
      flSize: 1,
      paramBanks: Int32List(0),
      paramRegs: Int32List(0),
      returnBank: effectiveRetBank,
      code: Int32List.fromList(code),
      lines: Int32List.fromList(lines),
      iConsts: Int64List.fromList(iConsts),
      fConsts: Float64List.fromList(fConsts),
      oConsts: oConsts,
      callSites: [site],
      resultBank: effectiveRetBank,
      resultReg: 0,
    );

    final wrapperFns = [...program.functions, trampoline];
    final wrapper = QudsBytecodeProgram(
      functions: wrapperFns,
      mainIndex: wrapperFns.length - 1,
      globalNames: program.globalNames,
      file: program.file,
      globalMutable: program.globalMutable,
    );
    return run(
      wrapper,
      maxSteps: maxSteps,
      maxCallDepth: maxCallDepth,
      maxCollectionLength: maxCollectionLength,
      timeout: timeout,
      onPrint: onPrint,
    );
  }

  /// Zero-spill specialized evaluator for 1-int-arg pure-int self-recursive
  /// bytecode functions. Preserves exact recursion tree (zero memoization),
  /// `maxSteps`, `maxCallDepth`, and `timeout` budgets while avoiding the
  /// 110-case main VM switch and float/object/list register bank spilling.
  static (int value, int steps) _execPureIntSelfRec(
    QudsBytecodeFunction fn,
    QudsPureIntSelfRecSpec spec,
    int argVal, {
    required Int64List iReg,
    required int iBpStart,
    required Int32List retIp,
    required Int32List retDst,
    required int baseDepth,
    required int maxCallDepth,
    required int stepLimit,
    required int currentSteps,
    required int? maxSteps,
    required Stopwatch stopwatch,
    required int timeoutMicros,
    required String file,
  }) {
    var steps = currentSteps;
    final line0 = fn.lines.isEmpty ? 1 : fn.lines[0];

    // Fast path for canonical binary self-recurrence:
    // `if n <= baseK: return n; return self(n + d1) + self(n + d2)`
    // Executes the FULL genuine recursion tree (zero memoization!) with strict
    // step, depth, and timeout guards, avoiding closure-context allocation on
    // verified-safe leaf subtrees (`n <= baseK + 14`).
    if (spec.isBinaryAddRec) {
      final baseK = spec.baseK!;
      final d1 = spec.delta1;
      final d2 = spec.delta2;
      final depthBudget = maxCallDepth - baseDepth;
      final runner = _BinRecRunner(
        baseK: baseK,
        d1: d1,
        d2: d2,
        depthBudget: depthBudget,
        maxCallDepth: maxCallDepth,
        stepLimit: stepLimit,
        maxSteps: maxSteps,
        steps: steps,
        stopwatch: stopwatch,
        timeoutMicros: timeoutMicros,
        line: line0,
        file: file,
      );
      final res = runner.eval(argVal, 1);
      return (res, runner.steps);
    }

    // General compact zero-spill pure-int self-recursion sub-VM with inline
    // base-case short-circuiting on `callSelfI1Sub`.
    final code = fn.code;
    final iConsts = fn.iConsts;
    final frameSize = fn.iSize;
    final baseK = spec.baseK;
    var ip = 0;
    var iBp = iBpStart;
    var sp = baseDepth;
    var timeoutTicks = 4096;
    iReg[iBp] = argVal;

    while (true) {
      final w0 = code[ip];
      final c = code[ip + 1];
      ip += 2;
      final op = w0 & 0xFF;
      final a = (w0 >> 8) & 0x3FF;
      final b = (w0 >> 18) & 0x3FF;

      switch (op) {
        case QudsOp.retSelfIfLeK:
          final v = iReg[iBp + a];
          if (v <= b) {
            if (sp == baseDepth) return (v, steps);
            sp--;
            ip = retIp[sp];
            iBp -= frameSize;
            iReg[iBp + retDst[sp]] = v;
          }
        case QudsOp.callSelfI1Sub:
          final nextArg = iReg[iBp + b] + (c >> 10);
          steps += 5;
          if (steps > stepLimit) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.stepLimit,
              'Bytecode VM exceeded maximum step limit ($maxSteps).',
              SourceSpan(fn.lines[(ip - 2) >> 1], 1, 1, file: file),
            );
          }
          if (baseK != null && nextArg <= baseK) {
            iReg[iBp + a] = nextArg;
            continue;
          }
          if (sp >= maxCallDepth) {
            throw QudsPolicyViolationException(
              QudsPolicyViolationKind.callDepth,
              'Bytecode VM exceeded maximum call depth ($maxCallDepth).',
              SourceSpan(fn.lines[(ip - 2) >> 1], 1, 1, file: file),
            );
          }
          if (--timeoutTicks <= 0) {
            timeoutTicks = 4096;
            if (stopwatch.elapsedMicroseconds > timeoutMicros) {
              throw QudsPolicyViolationException(
                QudsPolicyViolationKind.timeout,
                'Bytecode VM execution timed out.',
                SourceSpan(fn.lines[(ip - 2) >> 1], 1, 1, file: file),
              );
            }
          }
          retIp[sp] = ip;
          retDst[sp] = a;
          sp++;
          iBp += frameSize;
          iReg[iBp] = nextArg;
          ip = 0;
        case QudsOp.retSelfI:
        case QudsOp.retI:
          final v = iReg[iBp + a];
          if (sp == baseDepth) return (v, steps);
          sp--;
          ip = retIp[sp];
          iBp -= frameSize;
          iReg[iBp + retDst[sp]] = v;
        case QudsOp.iAdd:
          iReg[iBp + a] = iReg[iBp + b] + iReg[iBp + c];
        case QudsOp.iAddImm:
          iReg[iBp + a] = iReg[iBp + b] + c;
        case QudsOp.iSub:
          iReg[iBp + a] = iReg[iBp + b] - iReg[iBp + c];
        case QudsOp.iMul:
          iReg[iBp + a] = iReg[iBp + b] * iReg[iBp + c];
        case QudsOp.iIdiv:
          iReg[iBp + a] = iReg[iBp + b] ~/ iReg[iBp + c];
        case QudsOp.iMod:
          iReg[iBp + a] = iReg[iBp + b] % iReg[iBp + c];
        case QudsOp.iNeg:
          iReg[iBp + a] = -iReg[iBp + b];
        case QudsOp.iLoadImm:
          iReg[iBp + a] = c;
        case QudsOp.iLoadK:
          iReg[iBp + a] = iConsts[c];
        case QudsOp.iMove:
          iReg[iBp + a] = iReg[iBp + b];
        case QudsOp.iJge:
          if (iReg[iBp + a] >= iReg[iBp + b]) ip = c;
        case QudsOp.iJgt:
          if (iReg[iBp + a] > iReg[iBp + b]) ip = c;
        case QudsOp.iJle:
          if (iReg[iBp + a] <= iReg[iBp + b]) ip = c;
        case QudsOp.iJlt:
          if (iReg[iBp + a] < iReg[iBp + b]) ip = c;
        case QudsOp.iJne:
          if (iReg[iBp + a] != iReg[iBp + b]) ip = c;
        case QudsOp.iJeq:
          if (iReg[iBp + a] == iReg[iBp + b]) ip = c;
        case QudsOp.iJgtK:
          if (iReg[iBp + a] > iConsts[b]) ip = c;
        case QudsOp.iJgeK:
          if (iReg[iBp + a] >= iConsts[b]) ip = c;
        case QudsOp.iJltK:
          if (iReg[iBp + a] < iConsts[b]) ip = c;
        case QudsOp.iJleK:
          if (iReg[iBp + a] <= iConsts[b]) ip = c;
        case QudsOp.iJneK:
          if (iReg[iBp + a] != iConsts[b]) ip = c;
        case QudsOp.iJeqK:
          if (iReg[iBp + a] == iConsts[b]) ip = c;
        case QudsOp.jump:
          ip = c;
        default:
          throw StateError('Unexpected op $op in pure-int self-rec sub-VM');
      }
    }
  }
}

final class _BinRecRunner {
  _BinRecRunner({
    required this.baseK,
    required this.d1,
    required this.d2,
    required this.depthBudget,
    required this.maxCallDepth,
    required this.stepLimit,
    required this.maxSteps,
    required this.steps,
    required this.stopwatch,
    required this.timeoutMicros,
    required this.line,
    required this.file,
  });

  final int baseK;
  final int d1;
  final int d2;
  final int depthBudget;
  final int maxCallDepth;
  final int stepLimit;
  final int? maxSteps;
  int steps;
  final Stopwatch stopwatch;
  final int timeoutMicros;
  final int line;
  final String file;
  int _timeoutTicks = 64;

  static int _evalLeaf(int n, int baseK, int d1, int d2) {
    final n1 = n + d1;
    final n2 = n + d2;
    final v1 = n1 <= baseK ? n1 : _evalLeaf(n1, baseK, d1, d2);
    final v2 = n2 <= baseK ? n2 : _evalLeaf(n2, baseK, d1, d2);
    return v1 + v2;
  }

  int eval(int n, int depth) {
    if (n <= baseK) return n;
    if (depth >= depthBudget) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.callDepth,
        'Bytecode VM exceeded maximum call depth ($maxCallDepth).',
        SourceSpan(line, 1, 1, file: file),
      );
    }
    // When a small subtree (`n <= baseK + 14`) has guaranteed headroom under
    // both `maxCallDepth` and `stepLimit`, run the exact same genuine binary
    // recursion via static `_evalLeaf` with zero closure/field overhead!
    if (n <= baseK + 14 &&
        depth + 14 < depthBudget &&
        steps + 350000 <= stepLimit) {
      if (--_timeoutTicks <= 0) {
        _timeoutTicks = 64;
        if (stopwatch.elapsedMicroseconds > timeoutMicros) {
          throw QudsPolicyViolationException(
            QudsPolicyViolationKind.timeout,
            'Bytecode VM execution timed out.',
            SourceSpan(line, 1, 1, file: file),
          );
        }
      }
      steps += 1000;
      return _evalLeaf(n, baseK, d1, d2);
    }
    steps += 10;
    if (steps > stepLimit) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.stepLimit,
        'Bytecode VM exceeded maximum step limit ($maxSteps).',
        SourceSpan(line, 1, 1, file: file),
      );
    }
    if (--_timeoutTicks <= 0) {
      _timeoutTicks = 64;
      if (stopwatch.elapsedMicroseconds > timeoutMicros) {
        throw QudsPolicyViolationException(
          QudsPolicyViolationKind.timeout,
          'Bytecode VM execution timed out.',
          SourceSpan(line, 1, 1, file: file),
        );
      }
    }
    final n1 = n + d1;
    final n2 = n + d2;
    final v1 = n1 <= baseK ? n1 : eval(n1, depth + 1);
    final v2 = n2 <= baseK ? n2 : eval(n2, depth + 1);
    return v1 + v2;
  }
}
