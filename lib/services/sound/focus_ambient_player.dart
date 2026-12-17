import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class FocusAmbientOption {
  final String id;
  final String l10nKey;
  final String? assetPath; // relative to assets/
  final IconData icon;

  const FocusAmbientOption({
    required this.id,
    required this.l10nKey,
    this.assetPath,
    required this.icon,
  });
}

class FocusAmbientCatalog {
  static const String noneId = 'none';

  static const List<FocusAmbientOption> all = [
    FocusAmbientOption(
      id: noneId,
      l10nKey: 'focus_sound_none',
      assetPath: null,
      icon: Icons.volume_off_rounded,
    ),
    FocusAmbientOption(
      id: 'tick_clock',
      l10nKey: 'focus_sound_tick_clock',
      assetPath: 'sounds/focus_tick_clock.wav',
      icon: Icons.access_time_rounded,
    ),
    FocusAmbientOption(
      id: 'tick_digital',
      l10nKey: 'focus_sound_tick_digital',
      assetPath: 'sounds/focus_tick_digital.wav',
      icon: Icons.timer_outlined,
    ),
    FocusAmbientOption(
      id: 'rain',
      l10nKey: 'focus_sound_rain',
      assetPath: 'sounds/focus_rain.wav',
      icon: Icons.water_drop_outlined,
    ),
    FocusAmbientOption(
      id: 'wind',
      l10nKey: 'focus_sound_wind',
      assetPath: 'sounds/focus_wind.wav',
      icon: Icons.air_rounded,
    ),
    FocusAmbientOption(
      id: 'forest',
      l10nKey: 'focus_sound_forest',
      assetPath: 'sounds/focus_forest.wav',
      icon: Icons.forest_outlined,
    ),
    FocusAmbientOption(
      id: 'white_noise',
      l10nKey: 'focus_sound_white_noise',
      assetPath: 'sounds/focus_white_noise.wav',
      icon: Icons.graphic_eq_rounded,
    ),
    FocusAmbientOption(
      id: 'ocean',
      l10nKey: 'focus_sound_ocean',
      assetPath: 'sounds/focus_ocean.wav',
      icon: Icons.waves_rounded,
    ),
    FocusAmbientOption(
      id: 'fireplace',
      l10nKey: 'focus_sound_fireplace',
      assetPath: 'sounds/focus_fireplace.wav',
      icon: Icons.local_fire_department_outlined,
    ),
  ];

  static FocusAmbientOption byId(String? id) {
    for (final opt in all) {
      if (opt.id == id) return opt;
    }
    return all.first;
  }
}

/// Manages seamless looping ambient sound playback during focus sessions
/// plus short previews inside the Focus Sound picker sheet.
/// Never throws if audio fails or runs in unit tests.
class FocusAmbientPlayer {
  FocusAmbientPlayer._();

  static final FocusAmbientPlayer instance = FocusAmbientPlayer._();

  AudioPlayer? _loopPlayer;
  AudioPlayer? _previewPlayer;
  String? _activeLoopId;
  String? _previewingId;

  String? get previewingId => _previewingId;
  String? get activeLoopId => _activeLoopId;

  bool get _isTestEnv =>
      !kIsWeb &&
      defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS;

  AudioContext _buildAudioContext() => AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      );

  Future<void> playLoop(String soundId) async {
    final opt = FocusAmbientCatalog.byId(soundId);
    if (opt.assetPath == null) {
      await stopLoop();
      return;
    }
    if (_activeLoopId == opt.id && _loopPlayer != null) return;
    _activeLoopId = opt.id;
    if (_isTestEnv) return;
    try {
      _loopPlayer ??= AudioPlayer();
      await _loopPlayer!.setAudioContext(_buildAudioContext());
      await _loopPlayer!.setReleaseMode(ReleaseMode.loop);
      await _loopPlayer!.setVolume(0.7);
      await _loopPlayer!.play(AssetSource(opt.assetPath!));
    } catch (e) {
      debugPrint('FocusAmbientPlayer.playLoop ignored: $e');
    }
  }

  Future<void> stopLoop() async {
    _activeLoopId = null;
    if (_isTestEnv) return;
    try {
      await _loopPlayer?.stop();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.stopLoop ignored: $e');
    }
  }

  Future<void> togglePreview(String soundId) async {
    if (_previewingId == soundId) {
      await stopPreview();
      return;
    }
    await stopPreview();
    final opt = FocusAmbientCatalog.byId(soundId);
    if (opt.assetPath == null) return;
    _previewingId = opt.id;
    if (_isTestEnv) return;
    try {
      _previewPlayer ??= AudioPlayer();
      await _previewPlayer!.setAudioContext(_buildAudioContext());
      await _previewPlayer!.setReleaseMode(ReleaseMode.loop);
      await _previewPlayer!.setVolume(0.8);
      await _previewPlayer!.play(AssetSource(opt.assetPath!));
    } catch (e) {
      debugPrint('FocusAmbientPlayer.togglePreview ignored: $e');
      _previewingId = null;
    }
  }

  Future<void> stopPreview() async {
    _previewingId = null;
    if (_isTestEnv) return;
    try {
      await _previewPlayer?.stop();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.stopPreview ignored: $e');
    }
  }
}
