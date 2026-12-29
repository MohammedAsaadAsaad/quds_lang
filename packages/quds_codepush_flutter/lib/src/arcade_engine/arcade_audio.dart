import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Cross-platform procedural arcade audio + haptic controller.
///
/// Synthesizes original 16-bit PCM WAV tones/effects on the fly (zero
/// third-party copyrighted audio assets), forwards to Quds Player's native
/// `quds.runtime/arcade_audio` channel on Android/iOS for zero-latency
/// SoundPool playback, and supports independent SFX, BGM, and Haptics toggles.
class ArcadeAudioController {
  ArcadeAudioController({
    this.sfxEnabled = true,
    this.musicEnabled = false,
    this.hapticsEnabled = true,
  });

  static const MethodChannel _channel =
      MethodChannel('quds.runtime/arcade_audio');

  bool sfxEnabled;
  bool musicEnabled;
  bool hapticsEnabled;

  final Map<String, int> _lastPlayedMs = <String, int>{};
  final Map<String, String> _desktopCache = <String, String>{};
  Directory? _cacheDir;
  bool _bgmPlaying = false;

  void configure({
    bool? sfx,
    bool? music,
    bool? haptics,
  }) {
    if (sfx != null) sfxEnabled = sfx;
    if (haptics != null) hapticsEnabled = haptics;
    if (music != null && music != musicEnabled) {
      musicEnabled = music;
      syncBgm();
    }
  }

  void syncBgm() {
    if (kIsWeb || _isTestEnv) return;
    if (_bgmPlaying == musicEnabled) return;
    _bgmPlaying = musicEnabled;
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      _channel
          .invokeMethod<void>('setBgm', {'enabled': musicEnabled})
          .catchError((_) {});
    }
  }

  void playBrickHit({int combo = 1, bool steel = false}) {
    if (hapticsEnabled && !_isTestEnv) {
      if (steel) {
        HapticFeedback.selectionClick();
      } else if (combo % 4 == 1) {
        HapticFeedback.lightImpact();
      }
    }
    if (!sfxEnabled) return;
    final key = steel ? 'steel' : 'brick';
    if (_throttled(key, steel ? 48 : 34)) return;
    final pitch = steel
        ? 0.72
        : (0.92 + math.min(combo, 32) * 0.035).clamp(0.85, 2.2);
    _dispatchSfx(key, volume: steel ? 0.36 : 0.42, pitch: pitch);
  }

  void playPaddleHit() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.lightImpact();
    }
    if (!sfxEnabled || _throttled('paddle', 45)) return;
    _dispatchSfx('paddle', volume: 0.55, pitch: 1.0);
  }

  void playExplosion() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled || _throttled('explosion', 75)) return;
    _dispatchSfx('explosion', volume: 0.78, pitch: 1.0);
  }

  void playLaser() {
    if (!sfxEnabled || _throttled('laser', 80)) return;
    _dispatchSfx('laser', volume: 0.28, pitch: 1.15);
  }

  void playPowerUp() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.mediumImpact();
    }
    if (!sfxEnabled || _throttled('powerup', 90)) return;
    _dispatchSfx('powerup', volume: 0.70, pitch: 1.0);
  }

  void playTeleport() {
    if (!sfxEnabled || _throttled('teleport', 85)) return;
    _dispatchSfx('teleport', volume: 0.48, pitch: 1.1);
  }

  void playLevelWin() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled) return;
    _dispatchSfx('win', volume: 0.85, pitch: 1.0);
  }

  void playGameOver() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled) return;
    _dispatchSfx('gameover', volume: 0.80, pitch: 1.0);
  }

  void _dispatchSfx(String name, {double volume = 0.6, double pitch = 1.0}) {
    if (kIsWeb || _isTestEnv) return;
    if (Platform.isAndroid || Platform.isIOS) {
      _channel.invokeMethod<void>('playSfx', {
        'name': name,
        'volume': volume.clamp(0.0, 1.0),
        'pitch': pitch.clamp(0.4, 2.4),
      }).catchError((_) {});
      return;
    }
    if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
      final bucketPitch = (pitch * 8).round() / 8.0;
      final cacheKey = '${name}_${bucketPitch.toStringAsFixed(2)}';
      unawaited(_playDesktopWav(
        cacheKey,
        () => synthesizeArcadeWav(name, volume: volume, pitch: bucketPitch),
      ));
    }
  }

  bool _throttled(String key, int minGapMs) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastPlayedMs[key];
    if (prev != null && now - prev < minGapMs) return true;
    _lastPlayedMs[key] = now;
    return false;
  }

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> _playDesktopWav(
    String key,
    Uint8List Function() synth,
  ) async {
    try {
      var path = _desktopCache[key];
      if (path == null || !File(path).existsSync()) {
        _cacheDir ??=
            Directory.systemTemp.createTempSync('quds_arcade_sfx_cache_');
        path = '${_cacheDir!.path}/$key.wav';
        await File(path).writeAsBytes(synth(), flush: true);
        _desktopCache[key] = path;
      }
      if (Platform.isMacOS) {
        await Process.start('afplay', [path]);
      } else if (Platform.isLinux) {
        try {
          await Process.start('paplay', [path]);
        } catch (_) {
          await Process.start('aplay', ['-q', path]);
        }
      } else if (Platform.isWindows) {
        final esc = path.replaceAll("'", "''");
        await Process.start('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "(New-Object Media.SoundPlayer '$esc').PlaySync();",
        ]);
      }
    } catch (_) {
      // Headless machines without audio daemon safely ignore playback.
    }
  }

  void dispose() {
    if (_bgmPlaying) {
      musicEnabled = false;
      syncBgm();
    }
    final dir = _cacheDir;
    _cacheDir = null;
    _desktopCache.clear();
    if (dir != null) {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  /// Pure-Dart 16-bit mono 22050 Hz PCM WAV synthesizer for all arcade SFX.
  static Uint8List synthesizeArcadeWav(
    String name, {
    double volume = 0.65,
    double pitch = 1.0,
  }) {
    const sr = 22050;
    final p = pitch.clamp(0.4, 2.5);
    final vol = volume.clamp(0.0, 1.0);
    int durationMs = 70;
    switch (name) {
      case 'brick':
        durationMs = 55;
        break;
      case 'steel':
        durationMs = 65;
        break;
      case 'paddle':
        durationMs = 75;
        break;
      case 'laser':
        durationMs = 95;
        break;
      case 'teleport':
        durationMs = 140;
        break;
      case 'explosion':
        durationMs = 240;
        break;
      case 'powerup':
        durationMs = 240;
        break;
      case 'win':
        durationMs = 420;
        break;
      case 'gameover':
        durationMs = 380;
        break;
    }

    final samples = (sr * durationMs) ~/ 1000;
    final pcm = Int16List(samples);
    final rng = math.Random(name.hashCode);

    for (var i = 0; i < samples; i++) {
      final t = i / sr;
      final frac = i / samples;
      final env = math.pow(1.0 - frac, 1.6).toDouble();
      double sample = 0;

      switch (name) {
        case 'brick':
          final f = (520.0 + 180.0 * (1.0 - frac)) * p;
          sample = math.sin(2 * math.pi * f * t) * 0.75 +
              math.sin(4 * math.pi * f * t) * 0.25;
          break;
        case 'steel':
          final f1 = 1120.0 * p;
          final f2 = 1690.0 * p;
          sample = (math.sin(2 * math.pi * f1 * t) * 0.55 +
                  math.sin(2 * math.pi * f2 * t) * 0.45) *
              math.exp(-frac * 4.5);
          break;
        case 'paddle':
          final f = (280.0 + 140.0 * frac) * p;
          sample = math.sin(2 * math.pi * f * t);
          break;
        case 'laser':
          final f = (1280.0 - 940.0 * frac) * p;
          sample = ((2 * math.pi * f * t) % (2 * math.pi)) / math.pi - 1.0;
          break;
        case 'teleport':
          final f = (420.0 + 620.0 * math.sin(frac * math.pi)) * p;
          sample = math.sin(2 * math.pi * f * t);
          break;
        case 'explosion':
          final noise = rng.nextDouble() * 2.0 - 1.0;
          final bass = math.sin(2 * math.pi * (95.0 - 55.0 * frac) * t);
          sample = (noise * 0.65 + bass * 0.6) * math.exp(-frac * 3.0);
          break;
        case 'powerup':
          final notes = [523.25, 659.25, 783.99, 1046.5];
          final noteHz = notes[(frac * notes.length).floor().clamp(0, 3)] * p;
          sample = math.sin(2 * math.pi * noteHz * t);
          break;
        case 'win':
          final notes = [523.25, 659.25, 783.99, 1046.5, 1318.5];
          final noteHz = notes[(frac * notes.length).floor().clamp(0, 4)] * p;
          sample = math.sin(2 * math.pi * noteHz * t) * 0.8 +
              math.sin(4 * math.pi * noteHz * t) * 0.2;
          break;
        case 'gameover':
          final notes = [392.0, 349.23, 311.13, 261.63];
          final noteHz = notes[(frac * notes.length).floor().clamp(0, 3)] * p;
          sample = math.sin(2 * math.pi * noteHz * t);
          break;
        default:
          sample = math.sin(2 * math.pi * 440.0 * p * t);
      }
      pcm[i] = (sample * env * vol * 30000.0).round().clamp(-32767, 32767);
    }

    return _wrapPcmAsWav(pcm, sr);
  }

  static Uint8List _wrapPcmAsWav(Int16List pcm, int sampleRate) {
    final dataLen = pcm.length * 2;
    final out = ByteData(44 + dataLen);
    void writeAscii(int off, String s) {
      for (var i = 0; i < s.length; i++) {
        out.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    out.setUint32(4, 36 + dataLen, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    out.setUint32(16, 16, Endian.little);
    out.setUint16(20, 1, Endian.little);
    out.setUint16(22, 1, Endian.little);
    out.setUint32(24, sampleRate, Endian.little);
    out.setUint32(28, sampleRate * 2, Endian.little);
    out.setUint16(32, 2, Endian.little);
    out.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    out.setUint32(40, dataLen, Endian.little);
    for (var i = 0; i < pcm.length; i++) {
      out.setInt16(44 + i * 2, pcm[i], Endian.little);
    }
    return out.buffer.asUint8List();
  }
}
