/// Cross-platform procedural & state-reactive audio engine for Quds Studio
/// powered by `flutter_soloud` (Android, iOS, Web, Windows, macOS, Linux).
///
/// Features:
/// - Synthesizes crisp 16-bit PCM WAV buffers in memory for 15 game/UI/medical
///   SFX (`brick`, `paddle`, `laser`, `explosion`, `jump`, `boost`, `coin`,
///   `launch`, `crash`, `heartbeat`, `alarm`, `click`, `success`, `levelup`, `draw`)
/// - Dynamic musical/scientific tones (`audio.tone(freq, ms, wave, volume)`)
/// - Continuous state-reactive super-wave oscillators (`audio.hum(id, freq, ...)`)
///   whose pitch & volume glide smoothly with live engine RPM, jet throttle, etc.
/// - Global user-togglable Sound ON/OFF switch (`enabled`) that immediately
///   silences all continuous channels when muted.
/// - Safe no-op fallback in headless test environments without sound hardware.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:quds/interpreter.dart';

class _HumChannel {
  _HumChannel({
    required this.source,
    required this.handle,
    required this.wave,
  });

  final AudioSource source;
  SoundHandle handle;
  String wave;
}

class QudsAudioEngine {
  QudsAudioEngine._();

  static final QudsAudioEngine instance = QudsAudioEngine._();

  /// Global user-controllable Sound ON/OFF toggle shared across Studio and
  /// Full-Screen Standalone Apps.
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  bool _initAttempted = false;
  bool _ready = false;
  Future<void>? _initFuture;
  int _generation = 0;

  final Map<String, AudioSource> _sfxSources = {};
  final Map<String, AudioSource> _toneSources = {};
  final Map<String, _HumChannel> _humChannels = {};
  final Set<String> _loadingHumIds = {};
  final Set<SoundHandle> _activeHandles = {};
  final Map<String, int> _lastPlayMs = {};

  /// Number of currently active continuous hum channels.
  int get activeHumCount => _humChannels.length;

  /// Monotonic counter incremented on every [stopAll] call.
  int get stopGeneration => _generation;

  /// Toggles global audio ON/OFF and immediately stops all active sounds if muted.
  void setEnabled(bool value) {
    if (enabled.value == value) return;
    enabled.value = value;
    if (!value) {
      stopAll();
    }
  }

  void toggleEnabled() => setEnabled(!enabled.value);

  /// Dispatches a batch of [QudsAudioOutput] commands emitted by a Quds run/frame.
  void processOutputs(List<QudsAudioOutput> commands) {
    if (commands.isEmpty) return;
    if (!enabled.value) {
      for (final cmd in commands) {
        if (cmd.action == 'stopAll' || cmd.action == 'stop') {
          stopAll();
        }
      }
      return;
    }
    final gen = _generation;
    if (!_ready) {
      unawaited(_ensureInitialized().then((_) {
        if (_ready && enabled.value && gen == _generation) {
          for (final cmd in commands) {
            _dispatchOne(cmd, gen);
          }
        }
      }));
      return;
    }
    for (final cmd in commands) {
      _dispatchOne(cmd, gen);
    }
  }

  /// Convenience UI sound trigger for Flutter host controls (tab switch, back, etc.).
  void playUiSfx(String name, {double volume = 0.45, double pitch = 1.0}) {
    if (!enabled.value) return;
    processOutputs([
      QudsAudioOutput(action: 'sfx', name: name, volume: volume, pitch: pitch),
    ]);
  }

  /// Immediately stops ALL playing audio — every continuous hum oscillator,
  /// active SFX, tone, and cancels any in-flight async waveform/tone loads.
  void stopAll() {
    _generation++;
    _loadingHumIds.clear();
    if (!_ready) {
      _humChannels.clear();
      _activeHandles.clear();
      return;
    }
    final soloud = SoLoud.instance;
    for (final handle in List<SoundHandle>.from(_activeHandles)) {
      try {
        unawaited(soloud.stop(handle));
      } catch (_) {}
    }
    _activeHandles.clear();
    for (final ch in _humChannels.values) {
      try {
        unawaited(soloud.stop(ch.handle));
        unawaited(soloud.disposeSource(ch.source));
      } catch (_) {}
    }
    _humChannels.clear();
    for (final src in _sfxSources.values) {
      for (final h in List<SoundHandle>.from(src.handles)) {
        try {
          unawaited(soloud.stop(h));
        } catch (_) {}
      }
    }
    for (final src in _toneSources.values) {
      for (final h in List<SoundHandle>.from(src.handles)) {
        try {
          unawaited(soloud.stop(h));
        } catch (_) {}
      }
    }
  }

  /// Stops all active audio & continuous state-reactive hum oscillators
  /// (e.g. when switching projects, pausing simulation, exiting full-screen,
  /// pressing Back, or muting audio).
  void stopAllHums() => stopAll();

  /// Stops a single hum channel by [id].
  void stopHum(String id) {
    _loadingHumIds.remove(id);
    final ch = _humChannels.remove(id);
    if (ch == null || !_ready) return;
    _activeHandles.remove(ch.handle);
    try {
      unawaited(SoLoud.instance.stop(ch.handle));
      unawaited(SoLoud.instance.disposeSource(ch.source));
    } catch (_) {}
  }

  Future<void> _ensureInitialized() async {
    if (_ready) return;
    if (_initFuture != null) return _initFuture!;
    if (_initAttempted) return;
    _initAttempted = true;
    final completer = Completer<void>();
    _initFuture = completer.future;
    try {
      final soloud = SoLoud.instance;
      if (!soloud.isInitialized) {
        await soloud.init();
      }
      await _preloadAllProceduralSfx();
      _ready = true;
    } catch (_) {
      // Headless CI / test environment without audio backend — safely no-op.
      _ready = false;
    } finally {
      completer.complete();
      _initFuture = null;
    }
  }

  Future<void> _preloadAllProceduralSfx() async {
    const names = [
      'brick',
      'paddle',
      'laser',
      'explosion',
      'jump',
      'boost',
      'coin',
      'launch',
      'crash',
      'heartbeat',
      'alarm',
      'click',
      'success',
      'levelup',
      'draw',
    ];
    final soloud = SoLoud.instance;
    for (final name in names) {
      if (_sfxSources.containsKey(name)) continue;
      final wav = synthesizeSfxWav(name);
      final src = await soloud.loadMem('quds_sfx_$name.wav', wav);
      _sfxSources[name] = src;
    }
  }

  void _trackHandle(SoundHandle handle) {
    if (_activeHandles.length > 64) {
      _activeHandles.clear();
    }
    _activeHandles.add(handle);
  }

  void _dispatchOne(QudsAudioOutput cmd, int gen) {
    if (!_ready || !enabled.value || gen != _generation) return;
    switch (cmd.action) {
      case 'sfx':
        _playSfx(
          cmd.name ?? 'click',
          volume: cmd.volume,
          pitch: cmd.pitch,
          gen: gen,
        );
      case 'tone':
        unawaited(_playTone(
          freq: cmd.freq ?? 440.0,
          durationMs: cmd.durationMs ?? 120,
          wave: cmd.wave,
          volume: cmd.volume,
          gen: gen,
        ));
      case 'hum':
        final id = cmd.name ?? 'engine';
        if (!cmd.active || cmd.volume <= 0.005) {
          stopHum(id);
        } else {
          unawaited(_updateHum(
            id: id,
            freq: cmd.freq ?? 110.0,
            volume: cmd.volume,
            wave: cmd.wave,
            gen: gen,
          ));
        }
      case 'stop':
        if (cmd.name != null) {
          stopHum(cmd.name!);
        } else {
          stopAll();
        }
      case 'stopAll':
        stopAll();
    }
  }

  void _playSfx(
    String name, {
    double volume = 0.7,
    double pitch = 1.0,
    required int gen,
  }) {
    if (gen != _generation || !enabled.value) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = _lastPlayMs['sfx_$name'] ?? 0;
    if (nowMs - last < 22) return; // Prevent audio clipping spam at 60fps
    _lastPlayMs['sfx_$name'] = nowMs;

    final src = _sfxSources[name] ?? _sfxSources['click'];
    if (src == null) return;
    try {
      final soloud = SoLoud.instance;
      final handle = soloud.play(src, volume: volume.clamp(0.0, 1.0));
      _trackHandle(handle);
      if ((pitch - 1.0).abs() > 0.01) {
        soloud.setRelativePlaySpeed(handle, pitch.clamp(0.35, 3.0));
      }
    } catch (_) {}
  }

  Future<void> _playTone({
    required double freq,
    required int durationMs,
    required String wave,
    required double volume,
    required int gen,
  }) async {
    if (gen != _generation || !enabled.value) return;
    final qFreq = (freq / 4.0).round() * 4;
    final qMs = ((durationMs / 20.0).round() * 20).clamp(40, 1200);
    final key = '${wave}_${qFreq}_$qMs';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = _lastPlayMs['tone_$key'] ?? 0;
    if (nowMs - last < 30) return;
    _lastPlayMs['tone_$key'] = nowMs;

    try {
      final soloud = SoLoud.instance;
      var src = _toneSources[key];
      if (src == null) {
        if (_toneSources.length >= 48) {
          final oldestKey = _toneSources.keys.first;
          final oldSrc = _toneSources.remove(oldestKey);
          if (oldSrc != null) unawaited(soloud.disposeSource(oldSrc));
        }
        final wav = synthesizeToneWav(
          freq: qFreq.toDouble(),
          durationMs: qMs,
          wave: wave,
        );
        src = await soloud.loadMem('quds_tone_$key.wav', wav);
        _toneSources[key] = src;
      }
      if (gen != _generation || !enabled.value) return;
      final handle = soloud.play(src, volume: volume.clamp(0.0, 1.0));
      _trackHandle(handle);
    } catch (_) {}
  }

  Future<void> _updateHum({
    required String id,
    required double freq,
    required double volume,
    required String wave,
    required int gen,
  }) async {
    if (gen != _generation || !enabled.value) return;
    try {
      final soloud = SoLoud.instance;
      final existing = _humChannels[id];
      if (existing != null) {
        if (existing.wave != wave) {
          soloud.setWaveform(existing.source, _mapWaveForm(wave));
          existing.wave = wave;
        }
        soloud.setWaveformFreq(existing.source, freq.clamp(25.0, 3000.0));
        soloud.setVolume(existing.handle, volume.clamp(0.0, 0.7));
        return;
      }
      // Prevent concurrent 60fps frames from spawning duplicate orphaned looping handles!
      if (_loadingHumIds.contains(id)) return;
      _loadingHumIds.add(id);
      AudioSource? src;
      try {
        src = await soloud.loadWaveform(
          _mapWaveForm(wave),
          true, // superWave for rich engine/turbine harmonics
          0.22,
          0.08,
        );
      } finally {
        _loadingHumIds.remove(id);
      }
      // If stopAll()/dispose() fired while loadWaveform was in-flight, abort immediately!
      if (gen != _generation || !enabled.value) {
        unawaited(soloud.disposeSource(src));
        return;
      }
      soloud.setWaveformFreq(src, freq.clamp(25.0, 3000.0));
      final handle = soloud.play(
        src,
        volume: volume.clamp(0.0, 0.7),
        looping: true,
      );
      _trackHandle(handle);
      _humChannels[id] = _HumChannel(source: src, handle: handle, wave: wave);
    } catch (_) {}
  }

  WaveForm _mapWaveForm(String wave) => switch (wave) {
        'square' => WaveForm.fSquare,
        'saw' => WaveForm.fSaw,
        'triangle' => WaveForm.triangle,
        'bounce' => WaveForm.bounce,
        _ => WaveForm.sin,
      };

  // -------------------------------------------------------------------------
  // Pure-Dart Procedural 16-bit PCM WAV Synthesizers (Zero External Assets!)
  // -------------------------------------------------------------------------

  static const int _sampleRate = 22050;

  /// Synthesizes a named game/UI/medical SFX into an in-memory 16-bit PCM WAV.
  static Uint8List synthesizeSfxWav(String name) {
    final rng = math.Random(42);
    switch (name) {
      case 'brick':
        return _renderSamples(0.095, (t, dur) {
          final env = math.pow(1.0 - t / dur, 1.6);
          final f = 520.0 + (t / dur) * 420.0;
          return (0.65 * math.sin(2 * math.pi * f * t) +
                  0.35 * math.sin(2 * math.pi * f * 2.0 * t)) *
              env;
        });
      case 'paddle':
        return _renderSamples(0.075, (t, dur) {
          final env = math.pow(1.0 - t / dur, 2.0);
          final f = 320.0 + (t / dur) * 240.0;
          return math.sin(2 * math.pi * f * t) * env;
        });
      case 'laser':
        return _renderSamples(0.11, (t, dur) {
          final p = t / dur;
          final env = (1.0 - p) * (1.0 - p);
          final f = 1400.0 * math.pow(0.18, p);
          final phase = (f * t) % 1.0;
          final saw = 2.0 * phase - 1.0;
          return saw * 0.65 * env;
        });
      case 'explosion':
        return _renderSamples(0.32, (t, dur) {
          final p = t / dur;
          final env = math.pow(1.0 - p, 1.9);
          final noise = rng.nextDouble() * 2.0 - 1.0;
          final sub = math.sin(2 * math.pi * (95.0 - 55.0 * p) * t);
          return (noise * 0.55 + sub * 0.55) * env;
        });
      case 'jump':
      case 'boost':
        return _renderSamples(0.12, (t, dur) {
          final p = t / dur;
          final env = math.sin(math.pi * p) * (1.0 - 0.35 * p);
          final f = 260.0 + 460.0 * p;
          return math.sin(2 * math.pi * f * t) * env;
        });
      case 'coin':
        return _renderSamples(0.18, (t, dur) {
          final f = t < 0.065 ? 987.77 : 1318.51; // B5 -> E6
          final localT = t < 0.065 ? t : (t - 0.065);
          final env = math.exp(-localT * 14.0);
          return (0.7 * math.sin(2 * math.pi * f * t) +
                  0.3 * math.sin(2 * math.pi * f * 2.0 * t)) *
              env;
        });
      case 'launch':
        return _renderSamples(0.20, (t, dur) {
          final p = t / dur;
          final env = math.sin(math.pi * p);
          final f = 180.0 + 380.0 * math.sin(math.pi * p);
          final air = (rng.nextDouble() * 2.0 - 1.0) * 0.2;
          return (math.sin(2 * math.pi * f * t) * 0.75 + air) * env;
        });
      case 'crash':
        return _renderSamples(0.26, (t, dur) {
          final p = t / dur;
          final env = math.pow(1.0 - p, 1.5);
          final n = rng.nextDouble() * 2.0 - 1.0;
          final thud = math.sin(2 * math.pi * (130.0 * (1.0 - 0.6 * p)) * t);
          return (n * 0.6 + thud * 0.5) * env;
        });
      case 'heartbeat':
        return _renderSamples(0.065, (t, dur) {
          final p = t / dur;
          final attack = (p / 0.12).clamp(0.0, 1.0);
          final release = ((1.0 - p) / 0.25).clamp(0.0, 1.0);
          return math.sin(2 * math.pi * 880.0 * t) * attack * release * 0.8;
        });
      case 'alarm':
        return _renderSamples(0.22, (t, dur) {
          final f = t < 0.11 ? 740.0 : 520.0;
          final env = 1.0 - (t / dur) * 0.3;
          final sq = math.sin(2 * math.pi * f * t) >= 0 ? 0.55 : -0.55;
          return sq * env;
        });
      case 'success':
        return _renderSamples(0.30, (t, dur) {
          final f = t < 0.09 ? 523.25 : (t < 0.18 ? 659.25 : 783.99);
          final env = math.pow(1.0 - t / dur, 0.8);
          return (0.75 * math.sin(2 * math.pi * f * t) +
                  0.25 * math.sin(2 * math.pi * f * 2.0 * t)) *
              env;
        });
      case 'levelup':
        return _renderSamples(0.42, (t, dur) {
          final f = t < 0.10
              ? 523.25
              : (t < 0.20 ? 659.25 : (t < 0.30 ? 783.99 : 1046.50));
          final env = math.pow(1.0 - t / dur, 0.7);
          return (0.7 * math.sin(2 * math.pi * f * t) +
                  0.3 * math.sin(2 * math.pi * f * 1.5 * t)) *
              env;
        });
      case 'draw':
        return _renderSamples(0.06, (t, dur) {
          final env = math.exp(-(t / dur) * 4.5);
          return math.sin(2 * math.pi * 660.0 * t) * env * 0.55;
        });
      case 'click':
      default:
        return _renderSamples(0.032, (t, dur) {
          final env = math.pow(1.0 - t / dur, 2.4);
          return math.sin(2 * math.pi * 1100.0 * t) * env * 0.6;
        });
    }
  }

  /// Synthesizes a pure musical/scientific waveform tone into a 16-bit PCM WAV.
  static Uint8List synthesizeToneWav({
    required double freq,
    required int durationMs,
    String wave = 'sine',
  }) {
    final dur = (durationMs / 1000.0).clamp(0.02, 2.0);
    final rng = math.Random(7);
    return _renderSamples(dur, (t, d) {
      final p = t / d;
      final attack = (p / 0.08).clamp(0.0, 1.0);
      final release = ((1.0 - p) / 0.25).clamp(0.0, 1.0);
      final env = attack * release;
      final phase = (freq * t) % 1.0;
      final sample = switch (wave) {
        'square' => phase < 0.5 ? 0.65 : -0.65,
        'saw' => (2.0 * phase - 1.0) * 0.65,
        'triangle' => (4.0 * (phase - 0.5).abs() - 1.0) * 0.85,
        'noise' => (rng.nextDouble() * 2.0 - 1.0) * 0.6,
        _ => math.sin(2 * math.pi * freq * t),
      };
      return sample * env;
    });
  }

  static Uint8List _renderSamples(
    double durationSec,
    double Function(double t, double dur) sampleAt,
  ) {
    final numSamples = math.max(1, (durationSec * _sampleRate).round());
    final dataBytes = numSamples * 2;
    final out = ByteData(44 + dataBytes);

    // RIFF header
    out.setUint32(0, 0x52494646, Endian.big); // "RIFF"
    out.setUint32(4, 36 + dataBytes, Endian.little);
    out.setUint32(8, 0x57415645, Endian.big); // "WAVE"

    // fmt chunk
    out.setUint32(12, 0x666D7420, Endian.big); // "fmt "
    out.setUint32(16, 16, Endian.little); // PCM chunk size
    out.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
    out.setUint16(22, 1, Endian.little); // NumChannels = 1 (Mono)
    out.setUint32(24, _sampleRate, Endian.little);
    out.setUint32(28, _sampleRate * 2, Endian.little); // ByteRate
    out.setUint16(32, 2, Endian.little); // BlockAlign
    out.setUint16(34, 16, Endian.little); // BitsPerSample

    // data chunk
    out.setUint32(36, 0x64617461, Endian.big); // "data"
    out.setUint32(40, dataBytes, Endian.little);

    for (var i = 0; i < numSamples; i++) {
      final t = i / _sampleRate;
      final v = sampleAt(t, durationSec).clamp(-1.0, 1.0);
      out.setInt16(44 + i * 2, (v * 28000).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }
}
