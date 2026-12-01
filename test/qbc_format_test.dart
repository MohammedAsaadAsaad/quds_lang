import 'dart:io';
import 'dart:typed_data';

import 'package:quds/interpreter.dart';
import 'package:test/test.dart';

void main() {
  group('Layer 0 — Binary .qbc Format, Static Verifier & Ed25519 Signing', () {
    test(
        'Tier-1 .qbc round-trip preserves superinstructions (F_PAIRWISE_STEP_2D, F_LIST_AXPY, F_MATMUL_SUM, pure-int self-rec) and matches AST identically',
        () async {
      const src = '''
use dart:math as m

fib(n: int):
  if n <= 1:
    return n
  return fib(n - 1) + fib(n - 2)

bench_mm():
  n = 12
  total = n * n
  var a = []
  var b = []
  var k = 0
  while k < total:
    a.add(((k * 17 + 3) % 97) * 0.01)
    b.add(((k * 31 + 7) % 89) * 0.01)
    k = k + 1
  var checksum = 0.0
  var i = 0
  while i < n:
    row = i * n
    var j = 0
    while j < n:
      var acc = 0.0
      var p = 0
      while p < n:
        acc = acc + a[row + p] * b[p * n + j]
        p = p + 1
      checksum = checksum + acc
      j = j + 1
    i = i + 1
  return checksum

f18 = fib(18)
mm = bench_mm()
print "f18={f18} mm={mm.toStringAsFixed(4)}"
f18
''';
      final compiled =
          QudsBytecodeCompiler.tryCompileSource(src, file: 'bench.quds');
      expect(compiled, isNotNull);

      final keys = generateEd25519KeyPair();
      final qbcBytes =
          QbcCodec.encodeProgram(compiled!, signingSeed: keys.seed);
      expect(qbcBytes.length, greaterThan(140));

      // Inspect envelope without executing.
      final info = QbcCodec.inspect(qbcBytes, trustedPublicKey: keys.publicKey);
      expect(info.validEnvelope, isTrue, reason: '${info.errors}');
      expect(info.kind, QbcPayloadKind.tier1Program);
      expect(info.isSigned, isTrue);
      expect(info.sha256Valid, isTrue);
      expect(info.signatureValid, isTrue);
      expect(info.trustedSignerMatch, isTrue);
      expect(info.bytecodeValid, isTrue);
      expect(info.signerFingerprint, keys.fingerprint);
      expect(info.functionNames, containsAll(['fib', 'bench_mm', '<main>']));

      // Execute directly from binary .qbc with zero lex/parse/compile.
      final qbcSession = QudsSession();
      final astSession = QudsSession();
      final qbcRes = await qbcSession.runQbc(
        qbcBytes,
        trustedPublicKey: keys.publicKey,
        requireSignature: true,
      );
      final astRes = await astSession.run(src, preferBytecode: false);
      expect(qbcRes.succeeded, isTrue, reason: '${qbcRes.error}');
      expect(astRes.succeeded, isTrue, reason: '${astRes.error}');
      expect(qbcRes.usedBytecodeVm, isTrue);
      expect(qbcRes.value, equals(2584));
      expect(qbcRes.value, equals(astRes.value));
      expect(qbcRes.printedLines, equals(astRes.printedLines));
      expect(qbcSession.workspace['f18']?.value, 2584);

      await qbcSession.dispose();
      await astSession.dispose();
    });

    test(
        'Ed25519 signing rejects 1-bit payload tampering, 1-bit signature tampering, untrusted signer, and unsigned artifacts when required',
        () async {
      final prog =
          QudsBytecodeCompiler.tryCompileSource('40 + 2', file: 'a.quds')!;
      final signerA = generateEd25519KeyPair();
      final signerB = generateEd25519KeyPair();

      final signed = QbcCodec.encodeProgram(prog, signingSeed: signerA.seed);
      final unsigned = QbcCodec.encodeProgram(prog);

      // 1. Tamper 1 bit in payload -> QBC03 (SHA-256 mismatch).
      final badPayload = Uint8List.fromList(signed);
      badPayload[badPayload.length - 1] ^= 0x01;
      expect(
        () => QbcCodec.decodeProgram(badPayload,
            trustedPublicKey: signerA.publicKey),
        throwsA(isA<QbcException>().having((e) => e.code, 'code', 'QBC03')),
      );

      // 2. Tamper 1 bit in signature -> QBC04.
      final badSig = Uint8List.fromList(signed);
      badSig[80] ^= 0x01;
      expect(
        () =>
            QbcCodec.decodeProgram(badSig, trustedPublicKey: signerA.publicKey),
        throwsA(isA<QbcException>().having((e) => e.code, 'code', 'QBC04')),
      );

      // 3. Valid signature by signerA, verified against signerB -> QBC04.
      expect(
        () =>
            QbcCodec.decodeProgram(signed, trustedPublicKey: signerB.publicKey),
        throwsA(isA<QbcException>().having((e) => e.code, 'code', 'QBC04')),
      );

      // 4. Unsigned rejected when requireSignature=true or trustedPublicKey!=null.
      expect(
        () => QbcCodec.decodeProgram(unsigned, requireSignature: true),
        throwsA(isA<QbcException>().having((e) => e.code, 'code', 'QBC04')),
      );
      expect(
        () => QbcCodec.decodeProgram(unsigned,
            trustedPublicKey: signerA.publicKey),
        throwsA(isA<QbcException>().having((e) => e.code, 'code', 'QBC04')),
      );

      // 5. Session runQbc surfaces QBC04 cleanly as failed result without throwing.
      final sess = QudsSession();
      final failRes = await sess.runQbc(
        badSig,
        trustedPublicKey: signerA.publicKey,
        requireSignature: true,
      );
      expect(failRes.succeeded, isFalse);
      expect(failRes.error, isA<QbcException>());
      await sess.dispose();
    });

    test(
        'QudsBytecodeVerifier statically rejects unknown opcodes, misaligned jumps, and OOB constants',
        () {
      QudsBytecodeProgram buildBroken(Int32List code) => QudsBytecodeProgram(
            functions: [
              QudsBytecodeFunction(
                name: '<main>',
                arity: 0,
                iSize: 2,
                fSize: 0,
                oSize: 0,
                ilSize: 0,
                flSize: 0,
                paramBanks: Int32List(0),
                paramRegs: Int32List(0),
                returnBank: 5,
                code: code,
                lines: Int32List(code.length ~/ 2),
                iConsts: Int64List.fromList([10]),
                fConsts: Float64List(0),
                oConsts: const [],
                callSites: const [],
              ),
            ],
            mainIndex: 0,
            globalNames: const [],
            file: 'evil.quds',
          );

      // Unknown opcode 255
      final badOp = QudsBytecodeVerifier.verifyProgram(
        buildBroken(Int32List.fromList([255, 0])),
      );
      expect(badOp.isValid, isFalse);
      expect(badOp.errors.first, contains('unknown opcode'));

      // Odd jump target (3)
      final badJump = QudsBytecodeVerifier.verifyProgram(
        buildBroken(Int32List.fromList([QudsOp.jump, 3])),
      );
      expect(badJump.isValid, isFalse);
      expect(badJump.errors.first, contains('invalid jump target'));

      // OOB iLoadK constant index (99)
      final badConst = QudsBytecodeVerifier.verifyProgram(
        buildBroken(Int32List.fromList([QudsOp.iLoadK, 99])),
      );
      expect(badConst.isValid, isFalse);
      expect(badConst.errors.first, contains('I_LOAD_K'));

      // Missing Int32List descriptor for F_MATMUL_SUM
      final badDesc = QudsBytecodeVerifier.verifyProgram(
        buildBroken(Int32List.fromList([QudsOp.fMatMulSum, 0])),
      );
      expect(badDesc.isValid, isFalse);
      expect(badDesc.errors.first, contains('F_MATMUL_SUM'));
    });

    test(
        'Multi-file signed QbcBundle embeds Tier-1 bytecode and executes cleanly via QudsSession.runQbc',
        () async {
      final keys = generateEd25519KeyPair();
      final bundle = QbcBundle.compileFromSources(
        entryPoint: 'main.quds',
        files: {
          'math_util.quds': '''
square(x: int) -> int:
  return x * x
''',
          'main.quds': '''
use ./math_util.quds show square
ans = square(9) + 1
print "ans={ans}"
ans
''',
        },
        metadata: {'name': 'demo_app', 'version': '1.0.0'},
      );
      expect(bundle.computeFileHashes().keys,
          containsAll(['main.quds', 'math_util.quds']));

      final bytes = QbcCodec.encodeBundle(bundle, signingSeed: keys.seed);
      final info = QbcCodec.inspect(bytes, trustedPublicKey: keys.publicKey);
      expect(info.validEnvelope, isTrue, reason: '${info.errors}');
      expect(info.kind, QbcPayloadKind.workspaceBundle);
      expect(info.filePaths, containsAll(['main.quds', 'math_util.quds']));

      final sess = QudsSession();
      final res = await sess.runQbc(
        bytes,
        trustedPublicKey: keys.publicKey,
        requireSignature: true,
      );
      expect(res.succeeded, isTrue, reason: '${res.error}');
      expect(res.value, 82);
      expect(res.printedLines, ['ans=82']);
      await sess.dispose();
    });

    test('CLI keygen, compile-qbc, verify-qbc, and run-qbc work end-to-end',
        timeout: const Timeout(Duration(seconds: 90)), () async {
      final tmp = Directory.systemTemp.createTempSync('quds_qbc_cli_');
      try {
        final keyPrefix = '${tmp.path}/release';
        final srcFile = File('${tmp.path}/hello.quds')..writeAsStringSync('''
sum_sq(n: int) -> int:
  var acc = 0
  var i = 1
  while i <= n:
    acc = acc + i * i
    i = i + 1
  return acc

print "sum={sum_sq(10)}"
''');
        final qbcPath = '${tmp.path}/hello.qbc';

        final rKey = await Process.run(
          Platform.resolvedExecutable,
          ['bin/quds.dart', 'keygen', '-o', keyPrefix],
        );
        expect(rKey.exitCode, 0, reason: '${rKey.stderr}');
        expect(File('$keyPrefix.key').existsSync(), isTrue);
        expect(File('$keyPrefix.pub').existsSync(), isTrue);

        final rCompile = await Process.run(
          Platform.resolvedExecutable,
          [
            'bin/quds.dart',
            'compile-qbc',
            srcFile.path,
            '-o',
            qbcPath,
            '--sign',
            '$keyPrefix.key',
          ],
        );
        expect(rCompile.exitCode, 0, reason: '${rCompile.stderr}');
        expect(File(qbcPath).existsSync(), isTrue);

        final rVerify = await Process.run(
          Platform.resolvedExecutable,
          [
            'bin/quds.dart',
            'verify-qbc',
            qbcPath,
            '--pubkey',
            '$keyPrefix.pub',
          ],
        );
        expect(rVerify.exitCode, 0, reason: '${rVerify.stderr}');
        expect(rVerify.stdout.toString(), contains('QBC Verification: VALID'));

        final rRun = await Process.run(
          Platform.resolvedExecutable,
          [
            'bin/quds.dart',
            'run-qbc',
            qbcPath,
            '--pubkey',
            '$keyPrefix.pub',
            '--require-signature',
          ],
        );
        expect(rRun.exitCode, 0, reason: '${rRun.stderr}');
        expect(rRun.stdout.toString().trim(), 'sum=385');
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });
}
