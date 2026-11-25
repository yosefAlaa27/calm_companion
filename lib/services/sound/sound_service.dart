import 'package:flutter/services.dart';
import 'sound_player_stub.dart'
    if (dart.library.js_interop) 'sound_player_web.dart' as impl;

class SoundService {
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;
  SoundService._internal();

  void playHabitCompletionSound() {
    try {
      impl.playHabitChime();
    } catch (_) {
      SystemSound.play(SystemSoundType.click);
    }
    HapticFeedback.lightImpact();
  }

  void playAllDoneSound() {
    try {
      impl.playCelebrationChime();
    } catch (_) {
      SystemSound.play(SystemSoundType.click);
    }
    HapticFeedback.mediumImpact();
  }
}
