/// Built-in `quds:audio` procedural sound & reactive audio module for the
/// embedded Quds interpreter (zero `dart:io` / Flutter imports).
///
/// Emits structured [QudsAudioOutput] commands consumed by host audio engines
/// such as `flutter_soloud` in Quds Studio across Android, iOS, Web, Windows,
/// macOS, and Linux.
library;

import '../source.dart';
import 'exceptions.dart';
import 'host_bridge.dart';
import 'outputs.dart';

QudsHostModule buildQudsAudioModule({
  int? maxOutputs,
}) {
  var audioCounter = 0;

  void checkQuota(SourceSpan span) {
    audioCounter++;
    if (maxOutputs != null && audioCounter > maxOutputs) {
      throw QudsPolicyViolationException(
        QudsPolicyViolationKind.outputLimit,
        'Exceeded maximum audio output limit ($maxOutputs).',
        span,
      );
    }
  }

  double toDouble(Object? raw, double fallback) {
    if (raw is num) return raw.toDouble();
    return fallback;
  }

  final builder = QudsHostModule.builder(
    'quds:audio',
    description:
        'Procedural sound effects, musical tones, and continuous state-reactive synthesizer channels (backed by flutter_soloud in Quds Studio).',
  );

  // One-shot procedural SFX: audio.sfx("brick", volume: 0.7, pitch: 1.15)
  builder.function(
    'sfx',
    (pos, named, ctx) {
      checkQuota(ctx.span);
      final name =
          pos.isNotEmpty ? '${pos[0]}' : (named['name']?.toString() ?? 'click');
      final volume = toDouble(named['volume'], 0.7).clamp(0.0, 1.0);
      final pitch = toDouble(named['pitch'], 1.0).clamp(0.25, 4.0);
      final out = QudsAudioOutput(
        action: 'sfx',
        name: name,
        volume: volume,
        pitch: pitch,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'sfx(name: String, volume: double = 0.7, pitch: double = 1.0) -> QudsAudioOutput',
    documentation:
        'Plays a procedural sound effect ("brick", "paddle", "laser", "explosion", "jump", "boost", "coin", "launch", "crash", "heartbeat", "alarm", "click", "success", "levelup", "draw").',
  );

  // Musical / scientific tone: audio.tone(440.0, ms: 120, wave: "sine", volume: 0.5)
  builder.function(
    'tone',
    (pos, named, ctx) {
      checkQuota(ctx.span);
      final freq = toDouble(
        pos.isNotEmpty ? pos[0] : named['freq'],
        440.0,
      ).clamp(20.0, 16000.0);
      final durationMs = (named['ms'] is num
              ? (named['ms'] as num).round()
              : (pos.length > 1 && pos[1] is num
                  ? (pos[1] as num).round()
                  : 120))
          .clamp(15, 4000);
      final wave = (named['wave'] as String?) ?? 'sine';
      final volume = toDouble(named['volume'], 0.5).clamp(0.0, 1.0);
      final out = QudsAudioOutput(
        action: 'tone',
        freq: freq,
        durationMs: durationMs,
        wave: wave,
        volume: volume,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'tone(freq: double, ms: int = 120, wave: String = "sine", volume: double = 0.5) -> QudsAudioOutput',
    documentation:
        'Synthesizes a pure musical or scientific waveform tone in Hz.',
  );

  // Continuous state-reactive hum (engines, turbines, thrusters, fields):
  // audio.hum("v4_engine", freq: 95.0, volume: 0.25, wave: "saw", active: true)
  builder.function(
    'hum',
    (pos, named, ctx) {
      checkQuota(ctx.span);
      final id =
          pos.isNotEmpty ? '${pos[0]}' : (named['id']?.toString() ?? 'engine');
      final freq = toDouble(
        named['freq'] ?? (pos.length > 1 ? pos[1] : 110.0),
        110.0,
      ).clamp(25.0, 4000.0);
      final volume = toDouble(named['volume'], 0.25).clamp(0.0, 1.0);
      final wave = (named['wave'] as String?) ?? 'saw';
      final active = (named['active'] as bool?) ?? true;
      final out = QudsAudioOutput(
        action: 'hum',
        name: id,
        freq: freq,
        wave: wave,
        volume: volume,
        active: active,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature:
        'hum(id: String, freq: double = 110.0, volume: double = 0.25, wave: String = "saw", active: bool = true) -> QudsAudioOutput',
    documentation:
        'Updates a continuous procedural oscillator channel whose pitch & volume react smoothly to live simulation state (RPM, throttle, velocity).',
  );

  builder.function(
    'stop',
    (pos, named, ctx) {
      final id = pos.isNotEmpty ? '${pos[0]}' : named['id']?.toString();
      final out = QudsAudioOutput(
        action: id == null ? 'stopAll' : 'stop',
        name: id,
        active: false,
      );
      ctx.emitOutput(out);
      return out;
    },
    signature: 'stop(id: String?) -> QudsAudioOutput',
    documentation:
        'Stops a continuous hum channel by id (or all active audio if omitted).',
  );

  builder.function(
    'stopAll',
    (pos, named, ctx) {
      const out = QudsAudioOutput(action: 'stopAll', active: false);
      ctx.emitOutput(out);
      return out;
    },
    signature: 'stopAll() -> QudsAudioOutput',
    documentation: 'Silences all currently playing sounds.',
  );

  return builder.build();
}
