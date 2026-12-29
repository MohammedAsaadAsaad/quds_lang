import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Procedural sci-fi audio & haptic controller backed by Quds Player's native
/// low-latency SoundPool channel (`quds.runtime/arcade_audio`) with independent
/// Master, SFX, Music, and Vibration controls.
class SpaceAudioController {
  SpaceAudioController({
    this.sfxEnabled = true,
    this.musicEnabled = false,
    this.hapticsEnabled = true,
    this.masterVolume = 1.0,
    this.sfxVolume = 0.85,
    this.musicVolume = 0.65,
  });

  static const MethodChannel _channel =
      MethodChannel('quds.runtime/arcade_audio');

  bool sfxEnabled;
  bool musicEnabled;
  bool hapticsEnabled;
  double masterVolume;
  double sfxVolume;
  double musicVolume;

  final Map<String, int> _lastPlayedMs = <String, int>{};
  bool _bgmPlaying = false;

  void configure({
    bool? sfx,
    bool? music,
    bool? haptics,
    double? masterVol,
    double? sfxVol,
    double? musicVol,
  }) {
    if (sfx != null) sfxEnabled = sfx;
    if (haptics != null) hapticsEnabled = haptics;
    if (masterVol != null) masterVolume = masterVol.clamp(0.0, 1.0);
    if (sfxVol != null) sfxVolume = sfxVol.clamp(0.0, 1.0);
    if (musicVol != null) musicVolume = musicVol.clamp(0.0, 1.0);
    if (music != null && music != musicEnabled) {
      musicEnabled = music;
      syncBgm();
    }
  }

  void syncBgm() {
    if (kIsWeb || _isTestEnv) return;
    final want = musicEnabled && masterVolume > 0.05 && musicVolume > 0.05;
    if (_bgmPlaying == want) return;
    _bgmPlaying = want;
    if (Platform.isAndroid || Platform.isIOS) {
      _channel
          .invokeMethod<void>('setBgm', {'enabled': want})
          .catchError((_) {});
    }
  }

  double get _effectiveSfx => (masterVolume * sfxVolume).clamp(0.0, 1.0);

  void playWeaponFire(String archetype) {
    if (!sfxEnabled || _effectiveSfx <= 0.02) return;
    if (_throttled('fire', 72)) return;
    switch (archetype) {
      case 'laser':
      case 'railgun':
      case 'orbital_strike':
        _dispatch('laser', volume: 0.34 * _effectiveSfx, pitch: 1.18);
        break;
      case 'emp':
      case 'gravity':
      case 'chain_lightning':
        _dispatch('teleport', volume: 0.42 * _effectiveSfx, pitch: 0.92);
        break;
      case 'homing_missile':
      case 'guided_rocket':
      case 'explosive':
        _dispatch('paddle', volume: 0.40 * _effectiveSfx, pitch: 0.78);
        break;
      default:
        _dispatch('laser', volume: 0.22 * _effectiveSfx, pitch: 1.35);
    }
  }

  void playShieldHit() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.selectionClick();
    }
    if (!sfxEnabled || _throttled('shield', 55)) return;
    _dispatch('steel', volume: 0.44 * _effectiveSfx, pitch: 1.25);
  }

  void playHullHit() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.mediumImpact();
    }
    if (!sfxEnabled || _throttled('hull', 65)) return;
    _dispatch('paddle', volume: 0.56 * _effectiveSfx, pitch: 0.68);
  }

  void playEnemyExplosion({bool boss = false}) {
    if (hapticsEnabled && !_isTestEnv) {
      if (boss) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }
    if (!sfxEnabled || _throttled(boss ? 'boss_boom' : 'boom', boss ? 95 : 65)) {
      return;
    }
    _dispatch(
      'explosion',
      volume: (boss ? 0.92 : 0.62) * _effectiveSfx,
      pitch: boss ? 0.74 : 1.08,
    );
  }

  void playPowerUp() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.mediumImpact();
    }
    if (!sfxEnabled || _throttled('powerup', 85)) return;
    _dispatch('powerup', volume: 0.72 * _effectiveSfx, pitch: 1.05);
  }

  void playSpecialAbility() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled || _throttled('special', 180)) return;
    _dispatch('teleport', volume: 0.85 * _effectiveSfx, pitch: 0.75);
  }

  void playBossWarning() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled || _throttled('boss_warn', 400)) return;
    _dispatch('gameover', volume: 0.75 * _effectiveSfx, pitch: 1.35);
  }

  void playVictory() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled) return;
    _dispatch('win', volume: 0.88 * _effectiveSfx, pitch: 1.0);
  }

  void playDefeat() {
    if (hapticsEnabled && !_isTestEnv) {
      HapticFeedback.heavyImpact();
    }
    if (!sfxEnabled) return;
    _dispatch('gameover', volume: 0.82 * _effectiveSfx, pitch: 0.95);
  }

  void dispose() {
    if (_bgmPlaying) {
      musicEnabled = false;
      syncBgm();
    }
  }

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool _throttled(String key, int minIntervalMs) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastPlayedMs[key] ?? 0;
    if (now - prev < minIntervalMs) return true;
    _lastPlayedMs[key] = now;
    return false;
  }

  void _dispatch(String sfxId, {required double volume, required double pitch}) {
    if (kIsWeb || _isTestEnv) return;
    if (Platform.isAndroid || Platform.isIOS) {
      _channel.invokeMethod<void>('playSfx', {
        'id': sfxId,
        'volume': volume.clamp(0.05, 1.0),
        'pitch': pitch.clamp(0.5, 2.0),
      }).catchError((_) {});
    }
  }
}
