part of '../bytecode_vm.dart';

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
