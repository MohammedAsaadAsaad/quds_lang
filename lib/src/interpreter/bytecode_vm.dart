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

part 'vm/vm_typed_lists.dart';
part 'vm/vm_opcodes.dart';
part 'vm/vm_program_compiler.dart';
part 'vm/vm_function_compiler.dart';
part 'vm/vm_loop_fusion.dart';
part 'vm/vm_executor.dart';
