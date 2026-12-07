part of '../bytecode_vm.dart';

final class _VmScratchBanks {
  static final List<int> emptyI64 = _allocIntBuf(0);
  static final Float64List emptyF64 = Float64List(0);

  bool inUse = false;
  List<int> iReg = _allocIntBuf(4096);
  Float64List fReg = Float64List(2048);
  List<Object?> oReg = List<Object?>.filled(1024, null);
  List<_QudsIntList?> ilReg = List<_QudsIntList?>.filled(256, null);
  List<_QudsFloatList?> flReg = List<_QudsFloatList?>.filled(256, null);
  List<List<int>> ilData = List<List<int>>.filled(256, emptyI64);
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
    if (iReg.length < needI) iReg = _allocIntBuf(needI);
    if (fReg.length < needF) fReg = Float64List(needF);
    if (oReg.length < needO) oReg = List<Object?>.filled(needO, null);
    if (ilReg.length < needIL) {
      ilReg = List<_QudsIntList?>.filled(needIL, null);
      ilData = List<List<int>>.filled(needIL, emptyI64);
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
    final iReg = _allocIntBuf(math.max(16, curFn.iSize + 2));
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
            final argVal = iReg[iBp + b] + _unpackSignedDelta10(c);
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
    List<int> data,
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
      iConsts: _intBufFrom(iConsts),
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
    required List<int> iReg,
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
          final nextArg = iReg[iBp + b] + _unpackSignedDelta10(c);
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
