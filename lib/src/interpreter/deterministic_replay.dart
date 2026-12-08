/// Deterministic execution controller, Mulberry32 seeded PRNG, VirtualClock,
/// and `.qreplay` input/frame recording & exact bit-for-bit replay engine.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'host_bridge.dart';
import 'values.dart';

/// Fast, cross-platform deterministic 32-bit PRNG (Mulberry32).
class QudsDeterministicRng {
  QudsDeterministicRng(this.seed) : _state = seed & 0xFFFFFFFF;

  final int seed;
  int _state;

  /// Current internal 32-bit PRNG state (can be saved in checkpoints).
  int get state => _state;
  set state(int value) => _state = value & 0xFFFFFFFF;

  /// Resets the generator back to [seed].
  void reset() {
    _state = seed & 0xFFFFFFFF;
  }

  /// Next deterministic unsigned 32-bit integer.
  int nextUint32() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _imul32(_state ^ (_state >>> 15), 1 | _state);
    t = (t + _imul32(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF);
  }

  /// Next deterministic double in `[0.0, 1.0)`.
  double nextDouble() => nextUint32() / 4294967296.0;

  /// Next deterministic integer in `[0, max)`.
  int nextInt(int max) {
    if (max <= 0) {
      throw RangeError.value(max, 'max', 'Must be positive');
    }
    return (nextDouble() * max).floor();
  }

  /// Next deterministic boolean.
  bool nextBool() => (nextUint32() & 1) == 1;

  static int _imul32(int a, int b) {
    final aLo = a & 0xFFFF;
    final aHi = (a >>> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final bHi = (b >>> 16) & 0xFFFF;
    return ((aLo * bLo) + (((aHi * bLo + aLo * bHi) & 0xFFFF) << 16)) &
        0xFFFFFFFF;
  }
}

/// Deterministic monotonic virtual clock replacing wall-clock `DateTime.now()`.
class QudsVirtualClock {
  QudsVirtualClock({int initialEpochMicros = 1700000000000000})
      : _initialMicros = initialEpochMicros,
        _currentMicros = initialEpochMicros;

  final int _initialMicros;
  int _currentMicros;

  int get nowMicros => _currentMicros;
  int get nowMs => _currentMicros ~/ 1000;
  double get elapsedSeconds => (_currentMicros - _initialMicros) / 1000000.0;
  DateTime get now =>
      DateTime.fromMicrosecondsSinceEpoch(_currentMicros, isUtc: true);

  void advance(Duration delta) {
    _currentMicros += delta.inMicroseconds;
  }

  void advanceSeconds(double seconds) {
    _currentMicros += (seconds * 1000000.0).round();
  }

  void setTimeMicros(int micros) {
    _currentMicros = micros;
  }

  void reset() {
    _currentMicros = _initialMicros;
  }
}

/// Single recorded frame in a `.qreplay` deterministic session log.
class QudsReplayFrame {
  const QudsReplayFrame({
    required this.frame,
    required this.dt,
    required this.clockMicros,
    required this.inputs,
    this.resultSummary,
  });

  final int frame;
  final double dt;
  final int clockMicros;
  final Map<String, Object?> inputs;
  final String? resultSummary;

  Map<String, Object?> toJson() => {
        'f': frame,
        'dt': dt,
        'clk': clockMicros,
        'in': inputs,
        if (resultSummary != null) 'res': resultSummary,
      };

  factory QudsReplayFrame.fromJson(Map<String, Object?> json) =>
      QudsReplayFrame(
        frame: (json['f'] as num).toInt(),
        dt: (json['dt'] as num).toDouble(),
        clockMicros: (json['clk'] as num).toInt(),
        inputs: (json['in'] as Map?)?.cast<String, Object?>() ?? const {},
        resultSummary: json['res'] as String?,
      );
}

/// Complete `.qreplay` deterministic session recording with binary + JSON codecs.
class QudsReplayLog {
  QudsReplayLog({
    required this.seed,
    this.initialClockMicros = 1700000000000000,
    List<QudsReplayFrame>? frames,
  }) : frames = frames ?? <QudsReplayFrame>[];

  static const List<int> magic = [0x51, 0x52, 0x50, 0x4C]; // 'QRPL'
  static const int formatVersion = 1;

  final int seed;
  final int initialClockMicros;
  final List<QudsReplayFrame> frames;

  String toJsonString() => jsonEncode({
        'format': 'qreplay',
        'version': formatVersion,
        'seed': seed,
        'initialClockMicros': initialClockMicros,
        'frames': [for (final f in frames) f.toJson()],
      });

  factory QudsReplayLog.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, Object?>;
    final rawFrames = (map['frames'] as List? ?? const []).cast<Map>();
    return QudsReplayLog(
      seed: (map['seed'] as num).toInt(),
      initialClockMicros:
          (map['initialClockMicros'] as num?)?.toInt() ?? 1700000000000000,
      frames: [
        for (final f in rawFrames)
          QudsReplayFrame.fromJson(f.cast<String, Object?>()),
      ],
    );
  }

  /// Encodes this replay log into binary `.qreplay` bytes (`QRPL` header + UTF-8 JSON).
  Uint8List encodeBytes() {
    final payload = utf8.encode(toJsonString());
    final out = Uint8List(6 + payload.length);
    out.setRange(0, 4, magic);
    out[4] = formatVersion;
    out[5] = 0;
    out.setRange(6, out.length, payload);
    return out;
  }

  /// Decodes binary `.qreplay` bytes.
  factory QudsReplayLog.decodeBytes(Uint8List bytes) {
    if (bytes.length < 6 ||
        bytes[0] != magic[0] ||
        bytes[1] != magic[1] ||
        bytes[2] != magic[2] ||
        bytes[3] != magic[3]) {
      throw const FormatException(
          'Invalid .qreplay file header (expected QRPL).');
    }
    return QudsReplayLog.fromJsonString(utf8.decode(bytes.sublist(6)));
  }
}

/// Controller attached to a [QudsSession] when Deterministic Replay Mode is active.
class QudsDeterministicController {
  QudsDeterministicController({
    required int seed,
    int initialClockMicros = 1700000000000000,
  })  : rng = QudsDeterministicRng(seed),
        clock = QudsVirtualClock(initialEpochMicros: initialClockMicros),
        log = QudsReplayLog(
          seed: seed,
          initialClockMicros: initialClockMicros,
        );

  final QudsDeterministicRng rng;
  final QudsVirtualClock clock;
  final QudsReplayLog log;
  int _frameCounter = 0;

  int get seed => rng.seed;
  int get frameCount => _frameCounter;

  void reset({int? newSeed}) {
    if (newSeed != null) {
      rng.state = newSeed;
    } else {
      rng.reset();
    }
    clock.reset();
    log.frames.clear();
    _frameCounter = 0;
  }

  QudsReplayFrame recordFrame({
    required double dt,
    Map<String, Object?> inputs = const {},
    String? resultSummary,
  }) {
    final f = QudsReplayFrame(
      frame: _frameCounter++,
      dt: dt,
      clockMicros: clock.nowMicros,
      inputs: Map<String, Object?>.from(inputs),
      resultSummary: resultSummary,
    );
    log.frames.add(f);
    return f;
  }

  /// Builds the `quds:replay` module namespace exposed to Quds scripts.
  QudsNamespace buildReplayModule() {
    return QudsNamespace('quds:replay', {
      'seed':
          QudsNativeFunction('seed', (pos, named, ctx) => seed, isSync: true),
      'random': QudsNativeFunction(
        'random',
        (pos, named, ctx) => rng.nextDouble(),
        isSync: true,
      ),
      'randomInt': QudsNativeFunction(
        'randomInt',
        (pos, named, ctx) {
          final max = pos.isEmpty ? 100 : (pos[0] as num).toInt();
          return rng.nextInt(max);
        },
        isSync: true,
      ),
      'randomBool': QudsNativeFunction(
        'randomBool',
        (pos, named, ctx) => rng.nextBool(),
        isSync: true,
      ),
      'nowMs': QudsNativeFunction(
        'nowMs',
        (pos, named, ctx) => clock.nowMs,
        isSync: true,
      ),
      'elapsed': QudsNativeFunction(
        'elapsed',
        (pos, named, ctx) => clock.elapsedSeconds,
        isSync: true,
      ),
      'advance': QudsNativeFunction(
        'advance',
        (pos, named, ctx) {
          final dt = pos.isEmpty ? (1.0 / 60.0) : (pos[0] as num).toDouble();
          clock.advanceSeconds(dt);
          return clock.elapsedSeconds;
        },
        isSync: true,
      ),
      'record': QudsNativeFunction(
        'record',
        (pos, named, ctx) {
          final dt = (named['dt'] as num?)?.toDouble() ?? (1.0 / 60.0);
          final inputs = (pos.isNotEmpty && pos[0] is Map)
              ? (pos[0] as Map).cast<String, Object?>()
              : const <String, Object?>{};
          final summary = named['summary']?.toString();
          final frame = recordFrame(
            dt: dt,
            inputs: inputs,
            resultSummary: summary,
          );
          return frame.frame;
        },
        isSync: true,
      ),
      'exportJson': QudsNativeFunction(
        'exportJson',
        (pos, named, ctx) => log.toJsonString(),
        isSync: true,
      ),
      'frameCount': QudsNativeFunction(
        'frameCount',
        (pos, named, ctx) => log.frames.length,
        isSync: true,
      ),
      'reset': QudsNativeFunction(
        'reset',
        (pos, named, ctx) {
          reset();
          return true;
        },
        isSync: true,
      ),
    });
  }
}

/// Builds the lazy `quds:replay` [QudsHostModule] backed dynamically by
/// [getController] so session replays/resets immediately take effect.
QudsHostModule buildQudsReplayModule(
  QudsDeterministicController Function() getController,
) {
  return QudsHostModule(
    uri: 'quds:replay',
    description:
        'Deterministic Mulberry32 PRNG, virtual clock, and .qreplay frame recorder.',
    exports: {
      'seed': QudsNativeFunction(
          'seed', (pos, named, ctx) => getController().seed,
          isSync: true),
      'random': QudsNativeFunction(
          'random', (pos, named, ctx) => getController().rng.nextDouble(),
          isSync: true),
      'randomInt': QudsNativeFunction('randomInt', (pos, named, ctx) {
        final max = pos.isEmpty ? 100 : (pos[0] as num).toInt();
        return getController().rng.nextInt(max);
      }, isSync: true),
      'randomBool': QudsNativeFunction(
          'randomBool', (pos, named, ctx) => getController().rng.nextBool(),
          isSync: true),
      'nowMs': QudsNativeFunction(
          'nowMs', (pos, named, ctx) => getController().clock.nowMs,
          isSync: true),
      'elapsed': QudsNativeFunction(
          'elapsed', (pos, named, ctx) => getController().clock.elapsedSeconds,
          isSync: true),
      'advance': QudsNativeFunction('advance', (pos, named, ctx) {
        final dt = pos.isEmpty ? (1.0 / 60.0) : (pos[0] as num).toDouble();
        getController().clock.advanceSeconds(dt);
        return getController().clock.elapsedSeconds;
      }, isSync: true),
      'record': QudsNativeFunction('record', (pos, named, ctx) {
        final dt = (named['dt'] as num?)?.toDouble() ?? (1.0 / 60.0);
        final inputs = (pos.isNotEmpty && pos[0] is Map)
            ? (pos[0] as Map).cast<String, Object?>()
            : const <String, Object?>{};
        final summary = named['summary']?.toString();
        return getController()
            .recordFrame(dt: dt, inputs: inputs, resultSummary: summary)
            .frame;
      }, isSync: true),
      'exportJson': QudsNativeFunction(
          'exportJson', (pos, named, ctx) => getController().log.toJsonString(),
          isSync: true),
      'frameCount': QudsNativeFunction(
          'frameCount', (pos, named, ctx) => getController().log.frames.length,
          isSync: true),
      'reset': QudsNativeFunction('reset', (pos, named, ctx) {
        getController().reset();
        return true;
      }, isSync: true),
    },
  );
}
