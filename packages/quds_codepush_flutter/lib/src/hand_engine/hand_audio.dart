import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tactile card-table sound effects and haptics backed by Quds Player's native
/// `quds.runtime/arcade_audio` synthesizer.
class HandAudioController {
  HandAudioController({
    this.sfxEnabled = true,
    this.hapticsEnabled = true,
  });

  static const MethodChannel _channel =
      MethodChannel('quds.runtime/arcade_audio');

  bool sfxEnabled;
  bool hapticsEnabled;
  final Map<String, int> _lastMs = <String, int>{};

  void configure({bool? sfx, bool? haptics}) {
    if (sfx != null) sfxEnabled = sfx;
    if (haptics != null) hapticsEnabled = haptics;
  }

  void playCardTap() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.selectionClick();
    if (!sfxEnabled || _throttled('tap', 45)) return;
    _dispatch('brick', volume: 0.32, pitch: 1.45);
  }

  void playDealOrDraw() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.lightImpact();
    if (!sfxEnabled || _throttled('draw', 65)) return;
    _dispatch('paddle', volume: 0.42, pitch: 1.28);
  }

  void playMeld() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.mediumImpact();
    if (!sfxEnabled || _throttled('meld', 120)) return;
    _dispatch('powerup', volume: 0.68, pitch: 1.08);
  }

  void playDiscard() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.lightImpact();
    if (!sfxEnabled || _throttled('discard', 60)) return;
    _dispatch('paddle', volume: 0.46, pitch: 0.88);
  }

  void playError() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.heavyImpact();
    if (!sfxEnabled || _throttled('err', 140)) return;
    _dispatch('gameover', volume: 0.35, pitch: 0.72);
  }

  void playWin() {
    if (hapticsEnabled && !_isTestEnv) HapticFeedback.heavyImpact();
    if (!sfxEnabled) return;
    _dispatch('win', volume: 0.85, pitch: 1.02);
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
