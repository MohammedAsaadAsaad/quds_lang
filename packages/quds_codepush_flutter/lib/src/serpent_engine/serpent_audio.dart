import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Cross-platform procedural wildlife, combat, and nature audio/haptics
/// controller backed by Quds Player's native `quds.runtime/arcade_audio`.
class SerpentAudioController {
  SerpentAudioController({
    this.sfxEnabled = true,
    this.musicEnabled = false,
    this.hapticsEnabled = true,
  });

  static const MethodChannel _channel =
      MethodChannel('quds.runtime/arcade_audio');

  bool sfxEnabled;
  bool musicEnabled;
  bool hapticsEnabled;
  final Map<String, int> _lastMs = <String, int>{};
  bool _bgmPlaying = false;

  void configure({bool? sfx, bool? music, bool? haptics}) {
    if (sfx != null) sfxEnabled = sfx;
    if (haptics != null) hapticsEnabled = haptics;
    if (music != null && music != musicEnabled) {
      musicEnabled = music;
      syncAmbience();
    }
  }

  void syncAmbience() {
    if (kIsWeb || _isTestEnv) return;
    if (_bgmPlaying == musicEnabled) return;
    _bgmPlaying = musicEnabled;
    if (Platform.isAndroid || Platform.isIOS) {
      _channel
          .invokeMethod<void>('setBgm', {'enabled': musicEnabled})
          .catchError((_) {});
    }
  }

  void playEat() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.selectionClick();
    if (!sfxEnabled || _throttled('eat', 55)) return;
    _dispatch('brick', volume: 0.42, pitch: 1.25);
  }

  void playVenomStrike() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.lightImpact();
    if (!sfxEnabled || _throttled('venom', 95)) return;
    _dispatch('laser', volume: 0.45, pitch: 0.92);
  }

  void playAbility() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.mediumImpact();
    if (!sfxEnabled || _throttled('ability', 150)) return;
    _dispatch('powerup', volume: 0.72, pitch: 1.02);
  }

  void playHurt() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.heavyImpact();
    if (!sfxEnabled || _throttled('hurt', 110)) return;
    _dispatch('paddle', volume: 0.65, pitch: 0.68);
  }

  void playPredatorKill() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.heavyImpact();
    if (!sfxEnabled || _throttled('kill', 90)) return;
    _dispatch('explosion', volume: 0.78, pitch: 0.95);
  }

  void playVictory() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.heavyImpact();
    if (!sfxEnabled) return;
    _dispatch('win', volume: 0.85, pitch: 1.0);
  }

  void playDefeat() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.heavyImpact();
    if (!sfxEnabled) return;
    _dispatch('gameover', volume: 0.78, pitch: 0.90);
  }

  void dispose() {
    if (_bgmPlaying) {
      musicEnabled = false;
      syncAmbience();
    }
  }

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool _throttled(String key, int minMs) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastMs[key] ?? 0;
    if (now - prev < minMs) return true;
    _lastMs[key] = now;
    return false;
  }

  void _dispatch(String id, {required double volume, required double pitch}) {
    if (kIsWeb || _isTestEnv) return;
    if (Platform.isAndroid || Platform.isIOS) {
      _channel.invokeMethod<void>('playSfx', {
        'id': id,
        'volume': volume.clamp(0.05, 1.0),
        'pitch': pitch.clamp(0.5, 2.0),
      }).catchError((_) {});
    }
  }
}
