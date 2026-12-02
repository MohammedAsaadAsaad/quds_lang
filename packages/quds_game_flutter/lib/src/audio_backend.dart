import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:quds/interpreter.dart';

/// Pure-Dart 16-bit PCM RIFF/WAVE synthesizer for `quds:audio` SFX presets
/// and arbitrary musical/scientific waveforms across Android, iOS, macOS,
/// Linux, and Windows.
class QudsAudioSynthesizer {
  const QudsAudioSynthesizer._();

  static const int sampleRate = 22050;

  /// Synthesizes a 16-bit mono PCM WAV buffer for a named `quds:audio` SFX
  /// preset (`launch`, `ring`, `turbo`, `laser`, `boom`, `hit`, `codepush`,
  /// `reward`, `coin`, `jump`, `click`, `success`, `levelup`, `alarm`, etc.).
  static Uint8List synthesizeSfx(
    String name, {
    double volume = 0.75,
    double pitch = 1.0,
  }) {
    final vol = volume.clamp(0.0, 1.0);
    final p = pitch.clamp(0.25, 4.0);
    switch (name.toLowerCase()) {
      case 'laser':
        return _encodeSweep(
          startHz: 1180 * p,
          endHz: 240 * p,
          durationMs: 130,
          wave: 'saw',
          volume: vol,
        );
      case 'boom':
      case 'explosion':
      case 'crash':
        return _encodeNoiseBurst(
          durationMs: 280,
          baseHz: 110 * p,
          volume: vol,
        );
      case 'hit':
        return _encodeNoiseBurst(
          durationMs: 120,
          baseHz: 190 * p,
          volume: vol,
        );
      case 'ring':
      case 'coin':
        return _encodeArpeggio(
          notesHz: [880 * p, 1318.5 * p],
          stepMs: 65,
          wave: 'sine',
          volume: vol,
        );
      case 'reward':
      case 'levelup':
      case 'success':
        return _encodeArpeggio(
          notesHz: [523.25 * p, 659.25 * p, 783.99 * p, 1046.5 * p],
          stepMs: 70,
          wave: 'triangle',
          volume: vol,
        );
      case 'codepush':
        return _encodeArpeggio(
          notesHz: [440 * p, 659.25 * p, 987.77 * p],
          stepMs: 75,
          wave: 'sine',
          volume: vol,
        );
      case 'turbo':
      case 'boost':
        return _encodeSweep(
          startHz: 220 * p,
          endHz: 940 * p,
          durationMs: 220,
          wave: 'saw',
          volume: vol,
        );
      case 'launch':
      case 'jump':
        return _encodeSweep(
          startHz: 280 * p,
          endHz: 760 * p,
          durationMs: 160,
          wave: 'triangle',
          volume: vol,
        );
      case 'alarm':
        return _encodeArpeggio(
          notesHz: [880 * p, 660 * p, 880 * p],
          stepMs: 90,
          wave: 'square',
          volume: vol * 0.75,
        );
      case 'click':
      case 'paddle':
      case 'brick':
      default:
        return synthesizeTone(
          freqHz: 620 * p,
          durationMs: 70,
          wave: 'triangle',
          volume: vol,
        );
    }
  }

  /// Synthesizes a pure 16-bit mono PCM WAV buffer for `audio.tone(...)`.
  static Uint8List synthesizeTone({
    required double freqHz,
    int durationMs = 120,
    String wave = 'sine',
    double volume = 0.5,
  }) {
    final hz = freqHz.clamp(20.0, 12000.0);
    final ms = durationMs.clamp(15, 4000);
    final vol = volume.clamp(0.0, 1.0);
    final totalSamples = (sampleRate * ms / 1000.0).round();
    final pcm = Int16List(totalSamples);
    final attack = math.max(1, (totalSamples * 0.06).round());
    final release = math.max(1, (totalSamples * 0.2).round());

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final sample = _sampleWave(wave, hz * t);
      double env = 1.0;
      if (i < attack) {
        env = i / attack;
      } else if (i > totalSamples - release) {
        env = (totalSamples - i) / release;
      }
      pcm[i] = (sample * env * vol * 32767.0).round().clamp(-32768, 32767);
    }
    return _wrapWav(pcm);
  }

  static Uint8List _encodeSweep({
    required double startHz,
    required double endHz,
    required int durationMs,
    required String wave,
    required double volume,
  }) {
    final totalSamples = (sampleRate * durationMs / 1000.0).round();
    final pcm = Int16List(totalSamples);
    var phase = 0.0;
    for (var i = 0; i < totalSamples; i++) {
      final u = i / math.max(1, totalSamples - 1);
      final hz = startHz + (endHz - startHz) * u;
      phase += hz / sampleRate;
      final env = (u < 0.08 ? u / 0.08 : 1.0) * (1.0 - u * 0.85);
      final sample = _sampleWave(wave, phase);
      pcm[i] = (sample * env * volume * 32767.0).round().clamp(-32768, 32767);
    }
    return _wrapWav(pcm);
  }

  static Uint8List _encodeArpeggio({
    required List<double> notesHz,
    required int stepMs,
    required String wave,
    required double volume,
  }) {
    final stepSamples = (sampleRate * stepMs / 1000.0).round();
    final totalSamples = stepSamples * notesHz.length;
    final pcm = Int16List(totalSamples);
    for (var n = 0; n < notesHz.length; n++) {
      final hz = notesHz[n];
      for (var i = 0; i < stepSamples; i++) {
        final u = i / math.max(1, stepSamples - 1);
        final env = (u < 0.08 ? u / 0.08 : 1.0) * (1.0 - u * 0.7);
        final sample = _sampleWave(wave, hz * (i / sampleRate));
        pcm[n * stepSamples + i] =
            (sample * env * volume * 32767.0).round().clamp(-32768, 32767);
      }
    }
    return _wrapWav(pcm);
  }

  static Uint8List _encodeNoiseBurst({
    required int durationMs,
    required double baseHz,
    required double volume,
  }) {
    final totalSamples = (sampleRate * durationMs / 1000.0).round();
    final pcm = Int16List(totalSamples);
    final rng = math.Random(42);
    for (var i = 0; i < totalSamples; i++) {
      final u = i / math.max(1, totalSamples - 1);
      final env = math.pow(1.0 - u, 1.8).toDouble();
      final rumble =
          math.sin(2 * math.pi * baseHz * (1.0 - 0.5 * u) * (i / sampleRate));
      final noise = rng.nextDouble() * 2.0 - 1.0;
      final mixed = 0.55 * noise + 0.45 * rumble;
      pcm[i] = (mixed * env * volume * 32767.0).round().clamp(-32768, 32767);
    }
    return _wrapWav(pcm);
  }

  static double _sampleWave(String wave, double cycles) {
    final frac = cycles - cycles.floorToDouble();
    switch (wave.toLowerCase()) {
      case 'square':
        return frac < 0.5 ? 0.85 : -0.85;
      case 'saw':
      case 'sawtooth':
        return (2.0 * frac - 1.0) * 0.85;
      case 'triangle':
        return 1.0 - 4.0 * (frac - 0.5).abs();
      case 'sine':
      default:
        return math.sin(2.0 * math.pi * frac);
    }
  }

  static Uint8List _wrapWav(Int16List pcm) {
    final dataBytes = pcm.length * 2;
    final header = ByteData(44 + dataBytes);
    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        header.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    header.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little); // PCM chunk size
    header.setUint16(20, 1, Endian.little); // PCM format
    header.setUint16(22, 1, Endian.little); // mono
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little); // byte rate
    header.setUint16(32, 2, Endian.little); // block align
    header.setUint16(34, 16, Endian.little); // bits per sample
    writeAscii(36, 'data');
    header.setUint32(40, dataBytes, Endian.little);

    for (var i = 0; i < pcm.length; i++) {
      header.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return header.buffer.asUint8List();
  }
}

/// Pluggable host audio backend interface for `quds:audio` & game SFX.
abstract class QudsAudioBackend {
  bool get muted;
  set muted(bool value);

  /// Dispatches a batch of [QudsAudioOutput] commands emitted by `quds:audio`.
  void dispatchOutputs(List<QudsAudioOutput> outputs);

  /// Plays a named procedural/bundled sound effect.
  void playSfx(String name, {double volume = 0.85, double pitch = 1.0});

  /// Enables or disables background ambience/music.
  void setBgm(bool enabled);

  /// Releases cached resources and active channels.
  void dispose();
}

/// Cross-platform default [QudsAudioBackend] supporting:
/// - **Android & iOS**: `MethodChannel` bridge (`playSfx`, `playTone`,
///   `setHum`, `stopAudio`, `setBgm`) with graceful no-op fallback.
/// - **macOS, Linux & Windows Desktop**: on-demand 16-bit PCM WAV synthesis
///   via [QudsAudioSynthesizer] played non-blocking through native OS utilities
///   (`afplay`, `paplay`/`aplay`, or Windows `Media.SoundPlayer`).
/// - **Headless / Test environments**: safe, zero-crash recording/no-op mode
///   via [enableNativePlayback] = `false`.
class QudsPlatformAudioBackend implements QudsAudioBackend {
  QudsPlatformAudioBackend({
    MethodChannel? nativeChannel,
    this.enableNativePlayback = true,
  }) : _channel = nativeChannel;

  final MethodChannel? _channel;
  final bool enableNativePlayback;

  bool _muted = false;
  final Map<String, QudsAudioOutput> _activeHums = {};
  final Map<String, String> _cachedWavPaths = {};
  final Map<String, int> _lastPlayMs = {};
  Directory? _cacheDir;

  /// Active continuous `audio.hum(...)` channels (observable for tests/HUD).
  Map<String, QudsAudioOutput> get activeHums => Map.unmodifiable(_activeHums);

  @override
  bool get muted => _muted;

  @override
  set muted(bool value) {
    _muted = value;
    if (value) {
      _activeHums.clear();
      setBgm(false);
    }
  }

  @override
  void dispatchOutputs(List<QudsAudioOutput> outputs) {
    if (outputs.isEmpty) return;
    for (final cmd in outputs) {
      switch (cmd.action) {
        case 'stopAll':
          _activeHums.clear();
          _invokeChannel('stopAudio', const {'all': true});
          break;
        case 'stop':
          final id = cmd.name;
          if (id == null || id.isEmpty) {
            _activeHums.clear();
          } else {
            _activeHums.remove(id);
          }
          _invokeChannel('stopAudio', {'id': id});
          break;
        case 'hum':
          final id = cmd.name ?? 'default';
          if (_muted || !cmd.active) {
            _activeHums.remove(id);
            _invokeChannel('setHum', {'id': id, 'active': false});
          } else {
            _activeHums[id] = cmd;
            _invokeChannel('setHum', {
              'id': id,
              'freq': cmd.freq ?? 110.0,
              'volume': cmd.volume,
              'wave': cmd.wave,
              'active': true,
            });
          }
          break;
        case 'tone':
          if (_muted) break;
          _playTone(
            freqHz: cmd.freq ?? 440.0,
            durationMs: cmd.durationMs ?? 120,
            wave: cmd.wave,
            volume: cmd.volume,
          );
          break;
        case 'sfx':
        default:
          if (_muted) break;
          final sfxName = cmd.name;
          if (sfxName != null && sfxName.isNotEmpty) {
            playSfx(sfxName, volume: cmd.volume, pitch: cmd.pitch);
          }
          break;
      }
    }
  }

  @override
  void playSfx(String name, {double volume = 0.85, double pitch = 1.0}) {
    if (_muted || name.isEmpty || !enableNativePlayback) return;
    if (_isThrottled('sfx:$name')) return;

    if (kIsWeb) return;
    if (Platform.isAndroid || Platform.isIOS) {
      _invokeChannel('playSfx', {
        'name': name,
        'volume': volume.clamp(0.0, 1.0),
        'pitch': pitch.clamp(0.25, 4.0),
      });
      return;
    }
    if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
      final key =
          'sfx_${name.toLowerCase()}_${(pitch * 10).round()}_${(volume * 10).round()}';
      unawaited(_playDesktopWav(
        key,
        () => QudsAudioSynthesizer.synthesizeSfx(
          name,
          volume: volume,
          pitch: pitch,
        ),
      ));
    }
  }

  void _playTone({
    required double freqHz,
    required int durationMs,
    required String wave,
    required double volume,
  }) {
    if (_muted || !enableNativePlayback) return;
    if (_isThrottled('tone:${freqHz.round()}')) return;

    if (kIsWeb) return;
    if (Platform.isAndroid || Platform.isIOS) {
      _invokeChannel('playTone', {
        'freq': freqHz,
        'ms': durationMs,
        'wave': wave,
        'volume': volume.clamp(0.0, 1.0),
      });
      return;
    }
    if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
      final key = 'tone_${freqHz.round()}_${durationMs}_${wave.toLowerCase()}';
      unawaited(_playDesktopWav(
        key,
        () => QudsAudioSynthesizer.synthesizeTone(
          freqHz: freqHz,
          durationMs: durationMs,
          wave: wave,
          volume: volume,
        ),
      ));
    }
  }

  @override
  void setBgm(bool enabled) {
    if (!enableNativePlayback || kIsWeb) return;
    if (Platform.isAndroid || Platform.isIOS) {
      _invokeChannel('setBgm', {'enabled': enabled && !_muted});
    }
  }

  void _invokeChannel(String method, Map<String, Object?> args) {
    if (!enableNativePlayback) return;
    final ch = _channel;
    if (ch == null) return;
    ch.invokeMethod<void>(method, args).catchError((_) {});
  }

  bool _isThrottled(String key) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastPlayMs[key];
    if (prev != null && now - prev < 35) return true;
    _lastPlayMs[key] = now;
    return false;
  }

  Future<void> _playDesktopWav(
      String key, Uint8List Function() buildWav) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      var filePath = _cachedWavPaths[key];
      if (filePath == null || !File(filePath).existsSync()) {
        _cacheDir ??= Directory.systemTemp.createTempSync('quds_audio_cache_');
        final safeKey = key.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
        filePath = '${_cacheDir!.path}/$safeKey.wav';
        await File(filePath).writeAsBytes(buildWav(), flush: true);
        _cachedWavPaths[key] = filePath;
      }

      if (Platform.isMacOS) {
        await Process.start('afplay', [filePath]);
      } else if (Platform.isLinux) {
        try {
          await Process.start('paplay', [filePath]);
        } catch (_) {
          await Process.start('aplay', ['-q', filePath]);
        }
      } else if (Platform.isWindows) {
        final escaped = filePath.replaceAll("'", "''");
        await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "(New-Object Media.SoundPlayer '$escaped').PlaySync();",
        ]);
      }
    } catch (_) {
      // Safe no-op on headless Linux/CI machines without an audio daemon.
    }
  }

  @override
  void dispose() {
    _activeHums.clear();
    setBgm(false);
    final dir = _cacheDir;
    _cacheDir = null;
    _cachedWavPaths.clear();
    if (dir != null) {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}
