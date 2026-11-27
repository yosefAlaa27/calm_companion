import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class SoundService {
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;
  SoundService._internal() {
    _configureAudioContext();
  }

  final AudioPlayer _chimePlayer = AudioPlayer();
  final AudioPlayer _allDonePlayer = AudioPlayer();

  Future<void> _configureAudioContext() async {
    try {
      final ctx = AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      );
      await _chimePlayer.setAudioContext(ctx);
      await _allDonePlayer.setAudioContext(ctx);
      await _chimePlayer.setSource(AssetSource('sounds/chime.wav'));
      await _allDonePlayer.setSource(AssetSource('sounds/all_done.wav'));
    } catch (e) {
      debugPrint('AudioContext setup skipped: $e');
    }
  }

  Future<void> playHabitCompletionSound() async {
    try {
      await _chimePlayer.stop();
      await _chimePlayer.play(AssetSource('sounds/chime.wav'));
    } catch (e) {
      debugPrint('playHabitCompletionSound error: $e');
    }
  }

  Future<void> playAllDoneSound() async {
    try {
      await _allDonePlayer.stop();
      await _allDonePlayer.play(AssetSource('sounds/all_done.wav'));
    } catch (e) {
      debugPrint('playAllDoneSound error: $e');
    }
  }

  Future<void> dispose() async {
    await _chimePlayer.dispose();
    await _allDonePlayer.dispose();
  }
}
