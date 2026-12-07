/// Quds Binary Bytecode (`.qbc`) Format, Static Bytecode Verifier, and
/// RFC 8032 Ed25519 Signed Bundle Codec.
///
/// 100% pure Dart (zero `dart:io` dependencies) — serves as the shared binary
/// trust & distribution layer beneath:
/// - **Quds CodePush** (Flutter iOS/Android OTA updates, zero JIT)
/// - **Quds Edge Workers** (multi-tenant serverless functions on `qweb`)
/// - **Quds Universal `.qpkg` Plugins** (signed capability-scoped extensions)
///
/// Binary envelope layout (`QBC1`, 140-byte fixed header + variable payload):
/// - `0..3`    Magic ASCII `'Q','B','C','1'` (`0x51 0x42 0x43 0x31`)
/// - `4..5`    Format version (`uint16 LE`, currently `1`)
/// - `6`       Kind (`1` = Tier-1 `QudsBytecodeProgram`, `2` = Multi-file `QbcBundle`)
/// - `7`       Flags (`bit 0` = Ed25519 signature present)
/// - `8..39`   SHA-256 digest of raw payload bytes (32 bytes)
/// - `40..71`  Signer Ed25519 public key (32 bytes, all zeros if unsigned)
/// - `72..135` Ed25519 signature over `header[0..71] || payload` (64 bytes)
/// - `136..139` Payload byte length (`uint32 LE`)
/// - `140..`   Payload bytes
library;

import 'dart:convert';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import 'bytecode_vm.dart';
import 'fn_bytecode_vm.dart';

/// Kind of payload inside a `.qbc` binary envelope.
enum QbcPayloadKind {
  /// Standalone compiled Tier-1 [QudsBytecodeProgram] (zero lex/parse/compile).
  tier1Program(1),

  /// Multi-file workspace bundle ([QbcBundle]) with optional embedded Tier-1 chunks.
  workspaceBundle(2);

  const QbcPayloadKind(this.code);
  final int code;

  static QbcPayloadKind? fromCode(int code) {
    for (final k in values) {
      if (k.code == code) return k;
    }
    return null;
  }
}

/// Exception thrown when decoding, verifying, or authenticating a `.qbc` file fails.
class QbcException implements Exception {
  const QbcException(this.code, this.message);

  /// Error code:
  /// - `QBC01`: invalid magic, format version, or payload kind
  /// - `QBC02`: truncated or malformed binary stream
  /// - `QBC03`: SHA-256 payload integrity mismatch
  /// - `QBC04`: missing, untrusted, or invalid Ed25519 signature
  /// - `QBC05`: static bytecode verification failed
  final String code;
  final String message;

  @override
  String toString() => 'QbcException($code): $message';
}

/// Result of running [QudsBytecodeVerifier] on a [QudsBytecodeProgram].
class QbcVerificationResult {
  const QbcVerificationResult({
    required this.isValid,
    this.errors = const [],
  });

  final bool isValid;
  final List<String> errors;
}

/// Static safety verifier for [QudsBytecodeProgram] chunks before execution.
///
/// Rejects out-of-range opcodes, misaligned instruction streams, invalid jump
/// targets, out-of-bounds constant pool references, invalid function/callsite
/// indices, and malformed superinstruction descriptors.
abstract final class QudsBytecodeVerifier {
  static const int _maxBankSize = 65535;

  static const Set<int> _jumpOps = {
    QudsOp.jump,
    QudsOp.iJge,
    QudsOp.iJgt,
    QudsOp.iJle,
    QudsOp.iJlt,
    QudsOp.iJne,
    QudsOp.iJeq,
    QudsOp.iJgtK,
    QudsOp.iJgeK,
    QudsOp.iJltK,
    QudsOp.iJleK,
    QudsOp.iJneK,
    QudsOp.iJeqK,
    QudsOp.fJgt,
    QudsOp.fJge,
    QudsOp.fJlt,
    QudsOp.fJle,
    QudsOp.fJgtK,
    QudsOp.oJumpIfFalse,
    QudsOp.oJumpIfTrue,
    QudsOp.iIncJump,
    QudsOp.iAddJump,
    QudsOp.iIncJlt,
    QudsOp.iIncJle,
  };

  static const Set<int> _oConstDescriptorOps = {
    QudsOp.iListFill,
    QudsOp.fListFill,
    QudsOp.iListStrideSet,
    QudsOp.iListSumRange,
    QudsOp.fListSumRange,
    QudsOp.fStridedDot,
    QudsOp.fQuadEscapeLoop,
    QudsOp.fPairwiseForceLoop,
    QudsOp.fQuadEscapeRow,
    QudsOp.fPairwiseStep2D,
    QudsOp.fMatMulSum,
    QudsOp.fListFillLcg,
    QudsOp.fListAxpy,
  };

  /// Verifies [program] statically and returns a [QbcVerificationResult].
  static QbcVerificationResult verifyProgram(QudsBytecodeProgram program) {
    final errors = <String>[];
    final fnCount = program.functions.length;
    if (fnCount == 0) {
      errors.add('Program has no functions.');
      return QbcVerificationResult(isValid: false, errors: errors);
    }
    if (program.mainIndex < 0 || program.mainIndex >= fnCount) {
      errors.add(
        'Invalid mainIndex ${program.mainIndex} (functions=$fnCount).',
      );
    }

    final globalCount = program.globalNames.length;
    final maxOp = QudsOp.names.length - 1;

    for (var fi = 0; fi < fnCount; fi++) {
      final fn = program.functions[fi];
      final prefix = 'fn[$fi:${fn.name}]';

      if (fn.arity < 0 ||
          fn.arity != fn.paramBanks.length ||
          fn.arity != fn.paramRegs.length) {
        errors.add('$prefix: arity/param descriptor length mismatch.');
      }
      if (fn.iSize < 0 ||
          fn.iSize > _maxBankSize ||
          fn.fSize < 0 ||
          fn.fSize > _maxBankSize ||
          fn.oSize < 0 ||
          fn.oSize > _maxBankSize ||
          fn.ilSize < 0 ||
          fn.ilSize > _maxBankSize ||
          fn.flSize < 0 ||
          fn.flSize > _maxBankSize) {
        errors.add('$prefix: register bank size out of allowed bounds.');
      }
      if ((fn.code.length & 1) != 0) {
        errors.add('$prefix: odd instruction word count (${fn.code.length}).');
        continue;
      }
      if (fn.lines.length != (fn.code.length >> 1)) {
        errors.add(
          '$prefix: line table length (${fn.lines.length}) != instruction count (${fn.code.length >> 1}).',
        );
      }

      for (final exp in fn.exports) {
        if (exp.globalSlot < 0 || exp.globalSlot >= globalCount) {
          errors.add(
              '$prefix: export globalSlot ${exp.globalSlot} out of bounds.');
        }
        if (exp.bank < 0 || exp.bank > 5) {
          errors.add('$prefix: export bank ${exp.bank} out of bounds.');
        }
      }

      for (var si = 0; si < fn.callSites.length; si++) {
        final site = fn.callSites[si];
        if (site.srcBanks.length != site.srcRegs.length ||
            site.dstBanks.length != site.dstRegs.length ||
            site.srcBanks.length != site.dstBanks.length) {
          errors.add('$prefix: callSite[$si] array length mismatch.');
        }
      }

      final code = fn.code;
      for (var ip = 0; ip < code.length; ip += 2) {
        final w0 = code[ip];
        final c = code[ip + 1];
        final op = w0 & 0xFF;
        final a = (w0 >> 8) & 0x3FF;
        final b = (w0 >> 18) & 0x3FF;

        if (op < 0 || op > maxOp) {
          errors.add('$prefix@$ip: unknown opcode $op.');
          continue;
        }

        if (_jumpOps.contains(op)) {
          if (c < 0 || c > code.length || (c & 1) != 0) {
            errors.add(
              '$prefix@$ip (${QudsOp.names[op]}): invalid jump target $c (codeLen=${code.length}).',
            );
          }
        }

        switch (op) {
          case QudsOp.iLoadK:
            if (a >= fn.iSize || c < 0 || c >= fn.iConsts.length) {
              errors.add('$prefix@$ip (I_LOAD_K): reg/const out of bounds.');
            }
          case QudsOp.fLoadK:
            if (a >= fn.fSize || c < 0 || c >= fn.fConsts.length) {
              errors.add('$prefix@$ip (F_LOAD_K): reg/const out of bounds.');
            }
          case QudsOp.oLoadK:
            if (a >= fn.oSize || c < 0 || c >= fn.oConsts.length) {
              errors.add('$prefix@$ip (O_LOAD_K): reg/const out of bounds.');
            }
          case QudsOp.callFn:
            if (b < 0 || b >= fn.callSites.length || c < 0 || c >= fnCount) {
              errors.add('$prefix@$ip (CALL_FN): target/site out of bounds.');
            }
          case QudsOp.callFnI1:
            if (c < 0 || c >= fnCount) {
              errors
                  .add('$prefix@$ip (CALL_FN_I1): target fn $c out of range.');
            }
          case QudsOp.oLoadGlobal:
          case QudsOp.oStoreGlobal:
            if (c < 0 || c >= globalCount) {
              errors.add(
                '$prefix@$ip (${QudsOp.names[op]}): global slot $c out of range.',
              );
            }
          default:
            if (_oConstDescriptorOps.contains(op)) {
              if (c < 0 ||
                  c >= fn.oConsts.length ||
                  fn.oConsts[c] is! Int32List) {
                errors.add(
                  '$prefix@$ip (${QudsOp.names[op]}): missing Int32List descriptor at oConsts[$c].',
                );
              }
            }
        }
      }
    }

    return QbcVerificationResult(
      isValid: errors.isEmpty,
      errors: List.unmodifiable(errors),
    );
  }
}

/// Multi-file signed Quds bundle carrying source files, optional precompiled
/// Tier-1 bytecode chunks, per-file SHA-256 hashes, and JSON-safe metadata.
///
/// Reused directly by Quds CodePush, Edge Workers, and `.qpkg` Plugins.
class QbcBundle {
  QbcBundle({
    required this.entryPoint,
    required Map<String, String> files,
    Map<String, QudsBytecodeProgram> compiledPrograms = const {},
    Map<String, QudsCompiledUserFn> compiledFunctions = const {},
    Map<String, Object?> metadata = const {},
  })  : files = Map<String, String>.unmodifiable(
          Map<String, String>.fromEntries(
            files.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
          ),
        ),
        compiledPrograms = Map<String, QudsBytecodeProgram>.unmodifiable(
          Map<String, QudsBytecodeProgram>.fromEntries(
            compiledPrograms.entries.toList()
              ..sort((a, b) => a.key.compareTo(b.key)),
          ),
        ),
        compiledFunctions = Map<String, QudsCompiledUserFn>.unmodifiable(
          Map<String, QudsCompiledUserFn>.fromEntries(
            compiledFunctions.entries.toList()
              ..sort((a, b) => a.key.compareTo(b.key)),
          ),
        ),
        metadata = Map<String, Object?>.unmodifiable(metadata);

  /// Entry script path within [files] (e.g. `'main.quds'`).
  final String entryPoint;

  /// Normalized relative path -> UTF-8 Quds source code.
  final Map<String, String> files;

  /// Optional precompiled Tier-1 bytecode programs keyed by file path.
  final Map<String, QudsBytecodeProgram> compiledPrograms;

  /// Optional precompiled function bytecode chunks keyed by `file::fnName`.
  final Map<String, QudsCompiledUserFn> compiledFunctions;

  /// Arbitrary JSON-serializable metadata (release version, manifest, etc.).
  final Map<String, Object?> metadata;

  /// Computes deterministic SHA-256 hex digest for every file in [files].
  Map<String, String> computeFileHashes() => {
        for (final entry in files.entries)
          entry.key: qudsSha256Hex(utf8.encode(entry.value)),
      };

  /// Compiles a [QbcBundle] from [files], automatically attaching precompiled
  /// Tier-1 bytecode and function-level register bytecode (`QudsFnBytecodeVm`).
  factory QbcBundle.compileFromSources({
    required String entryPoint,
    required Map<String, String> files,
    Map<String, Object?> metadata = const {},
    bool precompileTier1 = true,
    bool precompileFunctions = true,
  }) {
    final compiled = <String, QudsBytecodeProgram>{};
    final compiledFns = <String, QudsCompiledUserFn>{};
    for (final entry in files.entries) {
      if (!entry.key.endsWith('.quds')) continue;
      if (precompileTier1) {
        try {
          final prog = QudsBytecodeCompiler.tryCompileSource(
            entry.value,
            file: entry.key,
          );
          if (prog != null) {
            compiled[entry.key] = prog;
          }
        } catch (_) {
          // Non-Tier-1 or module-scoped files fall back cleanly to Universal VM.
        }
      }
      if (precompileFunctions) {
        final fns = precompileQudsSourceFunctions(entry.value, file: entry.key);
        for (final fnEntry in fns.entries) {
          compiledFns['${entry.key}::${fnEntry.key}'] = fnEntry.value;
        }
      }
    }
    return QbcBundle(
      entryPoint: entryPoint,
      files: files,
      compiledPrograms: compiled,
      compiledFunctions: compiledFns,
      metadata: metadata,
    );
  }
}

/// Decoded and authenticated Tier-1 `.qbc` program.
class QbcDecodedProgram {
  const QbcDecodedProgram({
    required this.program,
    required this.sha256Hex,
    required this.isSigned,
    required this.signerPublicKey,
    required this.verification,
  });

  final QudsBytecodeProgram program;
  final String sha256Hex;
  final bool isSigned;
  final Uint8List? signerPublicKey;
  final QbcVerificationResult verification;

  String? get signerFingerprint => signerPublicKey == null
      ? null
      : qudsSha256Hex(signerPublicKey!).substring(0, 16).toUpperCase();
}

/// Decoded and authenticated multi-file `.qbc` bundle.
class QbcDecodedBundle {
  const QbcDecodedBundle({
    required this.bundle,
    required this.sha256Hex,
    required this.isSigned,
    required this.signerPublicKey,
  });

  final QbcBundle bundle;
  final String sha256Hex;
  final bool isSigned;
  final Uint8List? signerPublicKey;

  String? get signerFingerprint => signerPublicKey == null
      ? null
      : qudsSha256Hex(signerPublicKey!).substring(0, 16).toUpperCase();
}

/// Non-throwing inspection summary returned by [QbcCodec.inspect].
class QbcInspectInfo {
  const QbcInspectInfo({
    required this.validEnvelope,
    this.formatVersion = 0,
    this.kind,
    this.isSigned = false,
    this.sha256Valid = false,
    this.signatureValid,
    this.trustedSignerMatch,
    this.sha256Hex = '',
    this.signerFingerprint,
    this.payloadBytes = 0,
    this.bytecodeValid,
    this.functionNames = const [],
    this.filePaths = const [],
    this.errors = const [],
  });

  final bool validEnvelope;
  final int formatVersion;
  final QbcPayloadKind? kind;
  final bool isSigned;
  final bool sha256Valid;
  final bool? signatureValid;
  final bool? trustedSignerMatch;
  final String sha256Hex;
  final String? signerFingerprint;
  final int payloadBytes;
  final bool? bytecodeValid;
  final List<String> functionNames;
  final List<String> filePaths;
  final List<String> errors;
}

/// Binary encoder, decoder, signer, and inspector for `.qbc` artifacts.
abstract final class QbcCodec {
  static const int formatVersion = 1;
  static const int _headerSize = 140;
  static const int _flagSigned = 0x01;

  static const int _tagNull = 0;
  static const int _tagBoolFalse = 1;
  static const int _tagBoolTrue = 2;
  static const int _tagInt = 3;
  static const int _tagDouble = 4;
  static const int _tagString = 5;
  static const int _tagInt32List = 6;

  /// Encodes a Tier-1 [QudsBytecodeProgram] to a binary `.qbc` envelope,
  /// optionally signed with a 32-byte Ed25519 [signingSeed].
  static Uint8List encodeProgram(
    QudsBytecodeProgram program, {
    Uint8List? signingSeed,
    bool verifyBeforeEncode = true,
  }) {
    if (verifyBeforeEncode) {
      final check = QudsBytecodeVerifier.verifyProgram(program);
      if (!check.isValid) {
        throw QbcException(
          'QBC05',
          'Cannot encode invalid bytecode: ${check.errors.join("; ")}',
        );
      }
    }
    final w = _BinWriter();
    _writeProgramPayload(w, program);
    return _wrapEnvelope(
      QbcPayloadKind.tier1Program,
      w.toBytes(),
      signingSeed: signingSeed,
    );
  }

  /// Decodes, authenticates, and statically verifies a Tier-1 `.qbc` program.
  static QbcDecodedProgram decodeProgram(
    Uint8List bytes, {
    Uint8List? trustedPublicKey,
    bool requireSignature = false,
    bool verifyBytecode = true,
  }) {
    final env = _unwrapEnvelope(
      bytes,
      expectedKind: QbcPayloadKind.tier1Program,
      trustedPublicKey: trustedPublicKey,
      requireSignature: requireSignature,
    );
    final r = _BinReader(env.payload);
    final program = _readProgramPayload(r);
    if (!r.isAtEnd) {
      throw const QbcException(
        'QBC02',
        'Unexpected trailing bytes in Tier-1 .qbc payload.',
      );
    }
    final verification = verifyBytecode
        ? QudsBytecodeVerifier.verifyProgram(program)
        : const QbcVerificationResult(isValid: true);
    if (verifyBytecode && !verification.isValid) {
      throw QbcException(
        'QBC05',
        'Static bytecode verification failed: ${verification.errors.join("; ")}',
      );
    }
    return QbcDecodedProgram(
      program: program,
      sha256Hex: env.sha256Hex,
      isSigned: env.isSigned,
      signerPublicKey: env.signerPublicKey,
      verification: verification,
    );
  }

  /// Encodes a multi-file [QbcBundle] to a binary `.qbc` envelope, optionally
  /// signed with a 32-byte Ed25519 [signingSeed].
  static Uint8List encodeBundle(
    QbcBundle bundle, {
    Uint8List? signingSeed,
    bool verifyEmbeddedBytecode = true,
  }) {
    if (verifyEmbeddedBytecode) {
      for (final entry in bundle.compiledPrograms.entries) {
        final check = QudsBytecodeVerifier.verifyProgram(entry.value);
        if (!check.isValid) {
          throw QbcException(
            'QBC05',
            'Embedded bytecode `${entry.key}` failed verification: ${check.errors.join("; ")}',
          );
        }
      }
    }
    final w = _BinWriter();
    w.writeString(bundle.entryPoint);
    w.writeString(jsonEncode(bundle.metadata));
    w.writeUint32(bundle.files.length);
    for (final entry in bundle.files.entries) {
      w.writeString(entry.key);
      w.writeString(entry.value);
    }
    w.writeUint32(bundle.compiledPrograms.length);
    for (final entry in bundle.compiledPrograms.entries) {
      w.writeString(entry.key);
      _writeProgramPayload(w, entry.value);
    }
    if (bundle.compiledFunctions.isNotEmpty) {
      final encodedFns = <String, Map<String, Object?>>{};
      for (final entry in bundle.compiledFunctions.entries) {
        final wire = entry.value.tryToWireMap();
        if (wire != null) encodedFns[entry.key] = wire;
      }
      if (encodedFns.isNotEmpty) {
        w.writeUint32(0x464E4243); // 'FNBC' function bytecode section magic
        w.writeString(jsonEncode(encodedFns));
      }
    }
    return _wrapEnvelope(
      QbcPayloadKind.workspaceBundle,
      w.toBytes(),
      signingSeed: signingSeed,
    );
  }

  /// Decodes and authenticates a multi-file [QbcBundle] from `.qbc` bytes.
  static QbcDecodedBundle decodeBundle(
    Uint8List bytes, {
    Uint8List? trustedPublicKey,
    bool requireSignature = false,
    bool verifyEmbeddedBytecode = true,
  }) {
    final env = _unwrapEnvelope(
      bytes,
      expectedKind: QbcPayloadKind.workspaceBundle,
      trustedPublicKey: trustedPublicKey,
      requireSignature: requireSignature,
    );
    final r = _BinReader(env.payload);
    final entryPoint = r.readString();
    final metaRaw = r.readString();
    final decodedMeta = jsonDecode(metaRaw);
    final metadata = decodedMeta is Map
        ? Map<String, Object?>.from(decodedMeta)
        : const <String, Object?>{};
    final fileCount = r.readUint32();
    final files = <String, String>{};
    for (var i = 0; i < fileCount; i++) {
      final path = r.readString();
      final source = r.readString();
      files[path] = source;
    }
    final progCount = r.readUint32();
    final compiledPrograms = <String, QudsBytecodeProgram>{};
    for (var i = 0; i < progCount; i++) {
      final path = r.readString();
      final prog = _readProgramPayload(r);
      if (verifyEmbeddedBytecode) {
        final check = QudsBytecodeVerifier.verifyProgram(prog);
        if (!check.isValid) {
          throw QbcException(
            'QBC05',
            'Embedded bytecode `$path` failed verification: ${check.errors.join("; ")}',
          );
        }
      }
      compiledPrograms[path] = prog;
    }
    final compiledFunctions = <String, QudsCompiledUserFn>{};
    if (!r.isAtEnd) {
      final magic = r.readUint32();
      if (magic != 0x464E4243) {
        throw const QbcException(
          'QBC02',
          'Unexpected trailing bytes in .qbc bundle payload.',
        );
      }
      final rawFnJson = jsonDecode(r.readString());
      if (rawFnJson is Map) {
        for (final e in rawFnJson.entries) {
          if (e.value is Map) {
            compiledFunctions['${e.key}'] = QudsCompiledUserFn.fromWireMap(
              Map<String, Object?>.from(e.value as Map),
            );
          }
        }
      }
    }
    if (!r.isAtEnd) {
      throw const QbcException(
        'QBC02',
        'Unexpected trailing bytes in .qbc bundle payload.',
      );
    }
    return QbcDecodedBundle(
      bundle: QbcBundle(
        entryPoint: entryPoint,
        files: files,
        compiledPrograms: compiledPrograms,
        compiledFunctions: compiledFunctions,
        metadata: metadata,
      ),
      sha256Hex: env.sha256Hex,
      isSigned: env.isSigned,
      signerPublicKey: env.signerPublicKey,
    );
  }

  /// Reads the payload kind from a `.qbc` header without decoding the full body.
  static QbcPayloadKind peekKind(Uint8List bytes) {
    if (bytes.length < _headerSize ||
        bytes[0] != 0x51 ||
        bytes[1] != 0x42 ||
        bytes[2] != 0x43 ||
        bytes[3] != 0x31) {
      throw const QbcException('QBC01', 'Invalid .qbc magic header.');
    }
    final kind = QbcPayloadKind.fromCode(bytes[6]);
    if (kind == null) {
      throw QbcException('QBC01', 'Unsupported .qbc payload kind ${bytes[6]}.');
    }
    return kind;
  }

  /// Safely inspects any `.qbc` byte buffer without throwing.
  static QbcInspectInfo inspect(
    Uint8List bytes, {
    Uint8List? trustedPublicKey,
  }) {
    final errors = <String>[];
    if (bytes.length < _headerSize) {
      return const QbcInspectInfo(
        validEnvelope: false,
        errors: ['File is smaller than 140-byte QBC1 header.'],
      );
    }
    if (bytes[0] != 0x51 ||
        bytes[1] != 0x42 ||
        bytes[2] != 0x43 ||
        bytes[3] != 0x31) {
      return const QbcInspectInfo(
        validEnvelope: false,
        errors: ['Invalid magic bytes (expected QBC1).'],
      );
    }
    final bd = ByteData.sublistView(bytes, 0, _headerSize);
    final version = bd.getUint16(4, Endian.little);
    final kind = QbcPayloadKind.fromCode(bytes[6]);
    final flags = bytes[7];
    final isSigned = (flags & _flagSigned) != 0;
    final headerHash = Uint8List.sublistView(bytes, 8, 40);
    final pubKey = Uint8List.sublistView(bytes, 40, 72);
    final sig = Uint8List.sublistView(bytes, 72, 136);
    final payloadLen = bd.getUint32(136, Endian.little);

    if (version != formatVersion) {
      errors.add('Unsupported .qbc format version $version.');
    }
    if (kind == null) {
      errors.add('Unknown .qbc payload kind ${bytes[6]}.');
    }
    if (bytes.length != _headerSize + payloadLen) {
      errors.add(
        'Length mismatch: expected ${_headerSize + payloadLen} bytes, got ${bytes.length}.',
      );
      return QbcInspectInfo(
        validEnvelope: false,
        formatVersion: version,
        kind: kind,
        isSigned: isSigned,
        payloadBytes: payloadLen,
        errors: errors,
      );
    }

    final payload = Uint8List.sublistView(bytes, _headerSize);
    final actualHash = qudsSha256Bytes(payload);
    final sha256Valid = constantTimeBytesEqual(headerHash, actualHash);
    if (!sha256Valid) {
      errors.add('SHA-256 payload digest mismatch.');
    }

    bool? signatureValid;
    bool? trustedMatch;
    String? signerFp;
    if (isSigned) {
      signerFp = qudsSha256Hex(pubKey).substring(0, 16).toUpperCase();
      final signedMsg = _buildSignedMessage(bytes, payload);
      signatureValid = ed25519Verify(pubKey, signedMsg, sig);
      if (!signatureValid) {
        errors.add('Ed25519 signature verification failed.');
      }
      if (trustedPublicKey != null) {
        trustedMatch = constantTimeBytesEqual(pubKey, trustedPublicKey);
        if (!trustedMatch) {
          errors.add('Signer public key does not match trusted key.');
        }
      }
    } else if (trustedPublicKey != null) {
      trustedMatch = false;
      errors
          .add('Artifact is unsigned, but a trusted public key was provided.');
    }

    bool? bytecodeValid;
    var fnNames = const <String>[];
    var filePaths = const <String>[];

    if (kind != null && sha256Valid) {
      try {
        if (kind == QbcPayloadKind.tier1Program) {
          final r = _BinReader(payload);
          final prog = _readProgramPayload(r);
          final check = QudsBytecodeVerifier.verifyProgram(prog);
          bytecodeValid = check.isValid;
          fnNames = [for (final f in prog.functions) f.name];
          if (!check.isValid) errors.addAll(check.errors);
        } else {
          final dec = decodeBundle(
            bytes,
            verifyEmbeddedBytecode: false,
          );
          filePaths = dec.bundle.files.keys.toList();
          var allOk = true;
          final fns = <String>[];
          for (final entry in dec.bundle.compiledPrograms.entries) {
            final check = QudsBytecodeVerifier.verifyProgram(entry.value);
            if (!check.isValid) {
              allOk = false;
              errors.addAll(check.errors);
            }
            fns.addAll(
                entry.value.functions.map((f) => '${entry.key}:${f.name}'));
          }
          bytecodeValid = allOk;
          fnNames = fns;
        }
      } catch (e) {
        bytecodeValid = false;
        errors.add('Payload decode failed: $e');
      }
    }

    return QbcInspectInfo(
      validEnvelope: errors.isEmpty,
      formatVersion: version,
      kind: kind,
      isSigned: isSigned,
      sha256Valid: sha256Valid,
      signatureValid: signatureValid,
      trustedSignerMatch: trustedMatch,
      sha256Hex: qudsSha256Hex(payload),
      signerFingerprint: signerFp,
      payloadBytes: payloadLen,
      bytecodeValid: bytecodeValid,
      functionNames: List.unmodifiable(fnNames),
      filePaths: List.unmodifiable(filePaths),
      errors: List.unmodifiable(errors),
    );
  }

  // -------------------------------------------------------------------------
  // Envelope Packing & Cryptographic Verification
  // -------------------------------------------------------------------------

  static Uint8List _buildSignedMessage(Uint8List header, Uint8List payload) {
    final msg = Uint8List(72 + payload.length);
    msg.setRange(0, 72, header, 0);
    msg.setRange(72, msg.length, payload);
    return msg;
  }

  static Uint8List _wrapEnvelope(
    QbcPayloadKind kind,
    Uint8List payload, {
    Uint8List? signingSeed,
  }) {
    final out = Uint8List(_headerSize + payload.length);
    out[0] = 0x51; // 'Q'
    out[1] = 0x42; // 'B'
    out[2] = 0x43; // 'C'
    out[3] = 0x31; // '1'
    final bd = ByteData.sublistView(out, 0, _headerSize);
    bd.setUint16(4, formatVersion, Endian.little);
    out[6] = kind.code;
    out[7] = signingSeed != null ? _flagSigned : 0;

    final digest = qudsSha256Bytes(payload);
    out.setRange(8, 40, digest);

    if (signingSeed != null) {
      final pubKey = ed25519PublicKeyFromSeed(signingSeed);
      out.setRange(40, 72, pubKey);
      final signedMsg = _buildSignedMessage(out, payload);
      final sig = ed25519Sign(signingSeed, signedMsg);
      out.setRange(72, 136, sig);
    }

    bd.setUint32(136, payload.length, Endian.little);
    out.setRange(_headerSize, out.length, payload);
    return out;
  }

  static _UnwrappedEnvelope _unwrapEnvelope(
    Uint8List bytes, {
    required QbcPayloadKind expectedKind,
    Uint8List? trustedPublicKey,
    required bool requireSignature,
  }) {
    if (bytes.length < _headerSize) {
      throw const QbcException(
        'QBC01',
        'Invalid .qbc file: shorter than 140-byte header.',
      );
    }
    if (bytes[0] != 0x51 ||
        bytes[1] != 0x42 ||
        bytes[2] != 0x43 ||
        bytes[3] != 0x31) {
      throw const QbcException('QBC01', 'Invalid .qbc magic header.');
    }
    final bd = ByteData.sublistView(bytes, 0, _headerSize);
    final version = bd.getUint16(4, Endian.little);
    if (version != formatVersion) {
      throw QbcException(
        'QBC01',
        'Unsupported .qbc version $version (expected $formatVersion).',
      );
    }
    final kind = QbcPayloadKind.fromCode(bytes[6]);
    if (kind != expectedKind) {
      throw QbcException(
        'QBC01',
        'Unexpected .qbc payload kind ${bytes[6]} (expected ${expectedKind.code}).',
      );
    }
    final flags = bytes[7];
    final isSigned = (flags & _flagSigned) != 0;
    final payloadLen = bd.getUint32(136, Endian.little);
    if (bytes.length != _headerSize + payloadLen) {
      throw QbcException(
        'QBC02',
        'Truncated or oversized .qbc file (expected ${_headerSize + payloadLen} bytes, got ${bytes.length}).',
      );
    }

    final headerHash = Uint8List.sublistView(bytes, 8, 40);
    final payload = Uint8List.sublistView(bytes, _headerSize);
    final actualHash = qudsSha256Bytes(payload);
    if (!constantTimeBytesEqual(headerHash, actualHash)) {
      throw const QbcException(
        'QBC03',
        'SHA-256 payload integrity check failed — artifact is corrupted or tampered.',
      );
    }

    Uint8List? signerPubKey;
    if (isSigned) {
      signerPubKey = Uint8List.fromList(bytes.sublist(40, 72));
      final sig = Uint8List.sublistView(bytes, 72, 136);
      final signedMsg = _buildSignedMessage(bytes, payload);
      if (!ed25519Verify(signerPubKey, signedMsg, sig)) {
        throw const QbcException(
          'QBC04',
          'Ed25519 signature verification failed.',
        );
      }
      if (trustedPublicKey != null &&
          !constantTimeBytesEqual(signerPubKey, trustedPublicKey)) {
        throw const QbcException(
          'QBC04',
          'Artifact signature is valid but signer public key is not trusted.',
        );
      }
    } else if (requireSignature || trustedPublicKey != null) {
      throw const QbcException(
        'QBC04',
        'Artifact is unsigned, but signature verification is required.',
      );
    }

    return _UnwrappedEnvelope(
      payload: payload,
      sha256Hex: qudsSha256Hex(payload),
      isSigned: isSigned,
      signerPublicKey: signerPubKey,
    );
  }

  // -------------------------------------------------------------------------
  // Tier-1 QudsBytecodeProgram Binary Codec
  // -------------------------------------------------------------------------

  static void _writeProgramPayload(_BinWriter w, QudsBytecodeProgram p) {
    w.writeString(p.file);
    w.writeUint32(p.mainIndex);
    w.writeUint32(p.globalNames.length);
    for (final name in p.globalNames) {
      w.writeString(name);
      w.writeUint8((p.globalMutable[name] ?? false) ? 1 : 0);
    }
    w.writeUint32(p.functions.length);
    for (final fn in p.functions) {
      _writeFunction(w, fn);
    }
  }

  static QudsBytecodeProgram _readProgramPayload(_BinReader r) {
    final file = r.readString();
    final mainIndex = r.readUint32();
    final globalCount = r.readUint32();
    final globalNames = <String>[];
    final globalMutable = <String, bool>{};
    for (var i = 0; i < globalCount; i++) {
      final name = r.readString();
      final isMut = r.readUint8() != 0;
      globalNames.add(name);
      globalMutable[name] = isMut;
    }
    final fnCount = r.readUint32();
    final functions = <QudsBytecodeFunction>[];
    for (var i = 0; i < fnCount; i++) {
      functions.add(_readFunction(r));
    }
    return QudsBytecodeProgram(
      functions: List.unmodifiable(functions),
      mainIndex: mainIndex,
      globalNames: List.unmodifiable(globalNames),
      file: file,
      globalMutable: Map.unmodifiable(globalMutable),
    );
  }

  static void _writeFunction(_BinWriter w, QudsBytecodeFunction fn) {
    w.writeString(fn.name);
    w.writeUint32(fn.arity);
    w.writeUint32(fn.iSize);
    w.writeUint32(fn.fSize);
    w.writeUint32(fn.oSize);
    w.writeUint32(fn.ilSize);
    w.writeUint32(fn.flSize);
    w.writeInt32List(fn.paramBanks);
    w.writeInt32List(fn.paramRegs);
    w.writeUint8(fn.returnBank);
    w.writeUint8(fn.resultBank);
    w.writeUint32(fn.resultReg);
    w.writeInt32List(fn.code);
    w.writeInt32List(fn.lines);
    w.writeInt64List(fn.iConsts);
    w.writeFloat64List(fn.fConsts);

    w.writeUint32(fn.oConsts.length);
    for (final v in fn.oConsts) {
      if (v == null) {
        w.writeUint8(_tagNull);
      } else if (v is bool) {
        w.writeUint8(v ? _tagBoolTrue : _tagBoolFalse);
      } else if (v is int) {
        w.writeUint8(_tagInt);
        w.writeInt64(v);
      } else if (v is double) {
        w.writeUint8(_tagDouble);
        w.writeFloat64(v);
      } else if (v is String) {
        w.writeUint8(_tagString);
        w.writeString(v);
      } else if (v is Int32List) {
        w.writeUint8(_tagInt32List);
        w.writeInt32List(v);
      } else {
        throw QbcException(
          'QBC02',
          'Unsupported oConst type ${v.runtimeType} in function `${fn.name}`.',
        );
      }
    }

    w.writeUint32(fn.callSites.length);
    for (final site in fn.callSites) {
      w.writeInt32List(site.srcBanks);
      w.writeInt32List(site.srcRegs);
      w.writeInt32List(site.dstBanks);
      w.writeInt32List(site.dstRegs);
      w.writeUint8(site.retBank);
    }

    w.writeUint32(fn.exports.length);
    for (final exp in fn.exports) {
      w.writeUint32(exp.globalSlot);
      w.writeUint8(exp.bank);
      w.writeUint32(exp.reg);
    }

    final rec = fn.pureIntSelfRec;
    if (rec == null) {
      w.writeUint8(0);
    } else {
      w.writeUint8(1);
      w.writeUint8(rec.baseK != null ? 1 : 0);
      if (rec.baseK != null) w.writeInt32(rec.baseK!);
      w.writeUint8(rec.isBinaryAddRec ? 1 : 0);
      w.writeInt32(rec.delta1);
      w.writeInt32(rec.delta2);
    }
  }

  static QudsBytecodeFunction _readFunction(_BinReader r) {
    final name = r.readString();
    final arity = r.readUint32();
    final iSize = r.readUint32();
    final fSize = r.readUint32();
    final oSize = r.readUint32();
    final ilSize = r.readUint32();
    final flSize = r.readUint32();
    final paramBanks = r.readInt32List();
    final paramRegs = r.readInt32List();
    final returnBank = r.readUint8();
    final resultBank = r.readUint8();
    final resultReg = r.readUint32();
    final code = r.readInt32List();
    final lines = r.readInt32List();
    final iConsts = r.readInt64List();
    final fConsts = r.readFloat64List();

    final oCount = r.readUint32();
    final oConsts = List<Object?>.filled(oCount, null);
    for (var i = 0; i < oCount; i++) {
      final tag = r.readUint8();
      oConsts[i] = switch (tag) {
        _tagNull => null,
        _tagBoolFalse => false,
        _tagBoolTrue => true,
        _tagInt => r.readInt64(),
        _tagDouble => r.readFloat64(),
        _tagString => r.readString(),
        _tagInt32List => r.readInt32List(),
        _ => throw QbcException('QBC02', 'Unknown oConst tag $tag.'),
      };
    }

    final siteCount = r.readUint32();
    final callSites = <QudsBytecodeCallSite>[];
    for (var i = 0; i < siteCount; i++) {
      final srcBanks = r.readInt32List();
      final srcRegs = r.readInt32List();
      final dstBanks = r.readInt32List();
      final dstRegs = r.readInt32List();
      final retBank = r.readUint8();
      callSites.add(QudsBytecodeCallSite(
        srcBanks: srcBanks,
        srcRegs: srcRegs,
        dstBanks: dstBanks,
        dstRegs: dstRegs,
        retBank: retBank,
      ));
    }

    final expCount = r.readUint32();
    final exports = <QudsBytecodeGlobalExport>[];
    for (var i = 0; i < expCount; i++) {
      final slot = r.readUint32();
      final bank = r.readUint8();
      final reg = r.readUint32();
      exports.add(QudsBytecodeGlobalExport(slot, bank, reg));
    }

    QudsPureIntSelfRecSpec? pureIntSelfRec;
    if (r.readUint8() != 0) {
      final hasBaseK = r.readUint8() != 0;
      final baseK = hasBaseK ? r.readInt32() : null;
      final isBinAdd = r.readUint8() != 0;
      final delta1 = r.readInt32();
      final delta2 = r.readInt32();
      pureIntSelfRec = QudsPureIntSelfRecSpec(
        baseK: baseK,
        isBinaryAddRec: isBinAdd,
        delta1: delta1,
        delta2: delta2,
      );
    }

    return QudsBytecodeFunction(
      name: name,
      arity: arity,
      iSize: iSize,
      fSize: fSize,
      oSize: oSize,
      ilSize: ilSize,
      flSize: flSize,
      paramBanks: paramBanks,
      paramRegs: paramRegs,
      returnBank: returnBank,
      code: code,
      lines: lines,
      iConsts: iConsts,
      fConsts: fConsts,
      oConsts: List<Object?>.unmodifiable(oConsts),
      callSites: List<QudsBytecodeCallSite>.unmodifiable(callSites),
      exports: List<QudsBytecodeGlobalExport>.unmodifiable(exports),
      resultBank: resultBank,
      resultReg: resultReg,
      pureIntSelfRec: pureIntSelfRec,
    );
  }
}

class _UnwrappedEnvelope {
  const _UnwrappedEnvelope({
    required this.payload,
    required this.sha256Hex,
    required this.isSigned,
    required this.signerPublicKey,
  });

  final Uint8List payload;
  final String sha256Hex;
  final bool isSigned;
  final Uint8List? signerPublicKey;
}

class _BinWriter {
  final BytesBuilder _builder = BytesBuilder(copy: false);
  final ByteData _scratch = ByteData(8);

  void writeUint8(int v) => _builder.addByte(v & 0xFF);

  void writeUint32(int v) {
    _scratch.setUint32(0, v, Endian.little);
    _builder.add(_scratch.buffer.asUint8List(0, 4).sublist(0));
  }

  void writeInt32(int v) {
    _scratch.setInt32(0, v, Endian.little);
    _builder.add(_scratch.buffer.asUint8List(0, 4).sublist(0));
  }

  static const bool _isWebJs = identical(0, 0.0);

  void writeInt64(int v) {
    if (_isWebJs) {
      final lo = v & 0xFFFFFFFF;
      final hi = (v - lo) ~/ 0x100000000;
      _scratch.setUint32(0, lo, Endian.little);
      _scratch.setInt32(4, hi, Endian.little);
    } else {
      _scratch.setInt64(0, v, Endian.little);
    }
    _builder.add(_scratch.buffer.asUint8List(0, 8).sublist(0));
  }

  void writeFloat64(double v) {
    _scratch.setFloat64(0, v, Endian.little);
    _builder.add(_scratch.buffer.asUint8List(0, 8).sublist(0));
  }

  void writeString(String s) {
    final encoded = utf8.encode(s);
    writeUint32(encoded.length);
    _builder.add(encoded);
  }

  void writeInt32List(Int32List list) {
    writeUint32(list.length);
    for (var i = 0; i < list.length; i++) {
      writeInt32(list[i]);
    }
  }

  void writeInt64List(List<int> list) {
    writeUint32(list.length);
    for (var i = 0; i < list.length; i++) {
      writeInt64(list[i]);
    }
  }

  void writeFloat64List(Float64List list) {
    writeUint32(list.length);
    for (var i = 0; i < list.length; i++) {
      writeFloat64(list[i]);
    }
  }

  Uint8List toBytes() => _builder.toBytes();
}

class _BinReader {
  _BinReader(this._bytes) : _bd = ByteData.sublistView(_bytes);

  static const bool _isWebJs = identical(0, 0.0);

  final Uint8List _bytes;
  final ByteData _bd;
  int _pos = 0;

  bool get isAtEnd => _pos == _bytes.length;

  void _require(int count) {
    if (count < 0 || _pos + count > _bytes.length) {
      throw const QbcException(
        'QBC02',
        'Unexpected end of .qbc binary stream.',
      );
    }
  }

  int readUint8() {
    _require(1);
    return _bytes[_pos++];
  }

  int readUint32() {
    _require(4);
    final v = _bd.getUint32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  int readInt32() {
    _require(4);
    final v = _bd.getInt32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  int readInt64() {
    _require(8);
    if (_isWebJs) {
      final lo = _bd.getUint32(_pos, Endian.little);
      final hi = _bd.getInt32(_pos + 4, Endian.little);
      _pos += 8;
      return hi * 0x100000000 + lo;
    }
    final v = _bd.getInt64(_pos, Endian.little);
    _pos += 8;
    return v;
  }

  double readFloat64() {
    _require(8);
    final v = _bd.getFloat64(_pos, Endian.little);
    _pos += 8;
    return v;
  }

  String readString() {
    final len = readUint32();
    _require(len);
    final s = utf8.decode(Uint8List.sublistView(_bytes, _pos, _pos + len));
    _pos += len;
    return s;
  }

  Int32List readInt32List() {
    final len = readUint32();
    _require(len * 4);
    final out = Int32List(len);
    for (var i = 0; i < len; i++) {
      out[i] = readInt32();
    }
    return out;
  }

  List<int> readInt64List() {
    final len = readUint32();
    _require(len * 8);
    final out = _isWebJs ? List<int>.filled(len, 0) : Int64List(len);
    for (var i = 0; i < len; i++) {
      out[i] = readInt64();
    }
    return out;
  }

  Float64List readFloat64List() {
    final len = readUint32();
    _require(len * 8);
    final out = Float64List(len);
    for (var i = 0; i < len; i++) {
      out[i] = readFloat64();
    }
    return out;
  }
}
