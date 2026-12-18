import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class FocusAmbientOption {
  final String id;
  final String l10nKey;
  final String? assetPath; // Bundled local asset, e.g. assets/sounds/nature_rain.mp3
  final IconData icon;
  final Color tint;
  final String freesoundCc0Url;

  const FocusAmbientOption({
    required this.id,
    required this.l10nKey,
    this.assetPath,
    required this.icon,
    required this.tint,
    this.freesoundCc0Url = '',
  });

  bool get isPlayable => assetPath != null;

  /// Relative path expected by `audioplayers`'s [AssetSource], which
  /// automatically prepends `assets/`.
  String? get audioPlayersPath =>
      assetPath?.replaceFirst(RegExp(r'^assets/'), '');
}

class FocusAmbientCatalog {
  static const String noneId = 'none';

  /// 9 relaxing offline Focus sounds bundled locally inside `assets/sounds/`
  /// (8 CC0 Freesound natural tracks + synthesized seamless Clock Ticking)
  /// for instant 100% offline playback (zero Firebase Storage downloads), plus `none`.
  static const List<FocusAmbientOption> all = [
    FocusAmbientOption(
      id: noneId,
      l10nKey: 'focus_sound_none',
      assetPath: null,
      icon: Icons.volume_off_rounded,
      tint: Color(0xFF94A3B8),
    ),
    FocusAmbientOption(
      id: 'rain',
      l10nKey: 'focus_sound_rain',
      assetPath: 'assets/sounds/nature_rain.mp3',
      icon: Icons.water_drop_rounded,
      tint: Color(0xFF38BDF8),
      freesoundCc0Url: 'https://freesound.org/people/plyboard9/sounds/531871/',
    ),
    FocusAmbientOption(
      id: 'fire',
      l10nKey: 'focus_sound_fire',
      assetPath: 'assets/sounds/nature_fire.mp3',
      icon: Icons.local_fire_department_rounded,
      tint: Color(0xFFFB923C),
      freesoundCc0Url: 'https://freesound.org/people/Davor/sounds/382616/',
    ),
    FocusAmbientOption(
      id: 'forest',
      l10nKey: 'focus_sound_forest',
      assetPath: 'assets/sounds/nature_forest.mp3',
      icon: Icons.forest_rounded,
      tint: Color(0xFF34D399),
      freesoundCc0Url: 'https://freesound.org/people/Nox_Sound/sounds/530908/',
    ),
    FocusAmbientOption(
      id: 'waves',
      l10nKey: 'focus_sound_waves',
      assetPath: 'assets/sounds/nature_waves.mp3',
      icon: Icons.waves_rounded,
      tint: Color(0xFF2DD4BF),
      freesoundCc0Url: 'https://freesound.org/people/kkenny101/sounds/852826/',
    ),
    FocusAmbientOption(
      id: 'wind',
      l10nKey: 'focus_sound_wind',
      assetPath: 'assets/sounds/nature_wind.mp3',
      icon: Icons.air_rounded,
      tint: Color(0xFFA5B4FC),
      freesoundCc0Url: 'https://freesound.org/people/kkenny101/sounds/852845/',
    ),
    FocusAmbientOption(
      id: 'thunder',
      l10nKey: 'focus_sound_thunder',
      assetPath: 'assets/sounds/nature_thunder.mp3',
      icon: Icons.thunderstorm_rounded,
      tint: Color(0xFF818CF8),
      freesoundCc0Url: 'https://freesound.org/people/wwstudioswastaken/sounds/641055/',
    ),
    FocusAmbientOption(
      id: 'night',
      l10nKey: 'focus_sound_night',
      assetPath: 'assets/sounds/nature_night.mp3',
      icon: Icons.nights_stay_rounded,
      tint: Color(0xFFC084FC),
      freesoundCc0Url: 'https://freesound.org/people/ser%C3%B8ut%C5%8Dnin--depriv%C9%99d/sounds/882905/',
    ),
    FocusAmbientOption(
      id: 'birds',
      l10nKey: 'focus_sound_birds',
      assetPath: 'assets/sounds/nature_birds.mp3',
      icon: Icons.flutter_dash_rounded,
      tint: Color(0xFF4ADE80),
      freesoundCc0Url: 'https://freesound.org/people/BayTsai/sounds/860231/',
    ),
    FocusAmbientOption(
      id: 'clock_tick',
      l10nKey: 'focus_sound_tick_clock',
      assetPath: 'assets/sounds/nature_clock_tick.wav',
      icon: Icons.schedule_rounded,
      tint: Color(0xFFF59E0B),
    ),
  ];

  static FocusAmbientOption byId(String? id) {
    final normalized = switch (id) {
      'fireplace' => 'fire',
      'ocean' => 'waves',
      'tick_clock' => 'clock_tick',
      _ => id,
    };
    for (final opt in all) {
      if (opt.id == normalized) return opt;
    }
    return all.first;
  }
}

/// Manages 100% offline local bundled Focus ambient sounds with seamless looping
/// (`ReleaseMode.loop`) and smooth volume fade-in via `audioplayers`.
///
/// Uses `audioplayers` (matching `SoundService`) so `play()` resolves immediately
/// without blocking on infinite loops and works reliably on both Android and Web.
class FocusAmbientPlayer {
  FocusAmbientPlayer._();
  static final FocusAmbientPlayer instance = FocusAmbientPlayer._();

  AudioPlayer? _loopPlayer;
  AudioPlayer? _previewPlayer;
  Timer? _fadeTimer;
  String? _activeLoopId;
  String? _previewingId;
  String? _lastError;
  double _volume = 0.7;
  int _loopToken = 0;
  int _previewToken = 0;
  bool _loopActuallyPlaying = false;

  String? get activeLoopId => _activeLoopId;
  String? get previewingId => _previewingId;
  String? get lastError => _lastError;
  double get volume => _volume;

  static final AudioContext _ambientAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: true,
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.gain,
    ),
  );

  Future<AudioPlayer> _ensureLoopPlayer() async {
    if (_loopPlayer != null) return _loopPlayer!;
    final p = AudioPlayer(playerId: 'mizan_focus_ambient_loop');
    _loopPlayer = p;
    try {
      await p.setPlayerMode(PlayerMode.mediaPlayer);
      if (!kIsWeb) {
        await p.setAudioContext(_ambientAudioContext);
      }
      await p.setReleaseMode(ReleaseMode.loop);
    } catch (e) {
      debugPrint('FocusAmbientPlayer loop init skipped: $e');
    }
    return p;
  }

  Future<AudioPlayer> _ensurePreviewPlayer() async {
    if (_previewPlayer != null) return _previewPlayer!;
    final p = AudioPlayer(playerId: 'mizan_focus_ambient_preview');
    _previewPlayer = p;
    try {
      await p.setPlayerMode(PlayerMode.mediaPlayer);
      if (!kIsWeb) {
        await p.setAudioContext(_ambientAudioContext);
      }
      await p.setReleaseMode(ReleaseMode.loop);
    } catch (e) {
      debugPrint('FocusAmbientPlayer preview init skipped: $e');
    }
    return p;
  }

  void _cancelFade() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
  }

  void _fadeIn(AudioPlayer player, double targetVolume) {
    _cancelFade();
    final target = targetVolume.clamp(0.0, 1.0);
    if (target <= 0.02) {
      player.setVolume(target).catchError((_) {});
      return;
    }
    const steps = 6;
    int step = 1;
    player.setVolume((target * 0.30).clamp(0.0, 1.0)).catchError((_) {});
    _fadeTimer = Timer.periodic(const Duration(milliseconds: 65), (t) {
      step++;
      final frac = (0.30 + 0.70 * (step / steps)).clamp(0.0, 1.0);
      final vol = (_volume * frac).clamp(0.0, 1.0);
      player.setVolume(vol).catchError((_) {});
      if (step >= steps) {
        t.cancel();
        _fadeTimer = null;
      }
    });
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    _cancelFade();
    try {
      await _loopPlayer?.setVolume(_volume);
      await _previewPlayer?.setVolume(_volume);
    } catch (_) {}
  }

  Future<void> playLoop(String soundId, {double? volume}) async {
    if (volume != null) _volume = volume.clamp(0.0, 1.0);
    final opt = FocusAmbientCatalog.byId(soundId);
    if (!opt.isPlayable) {
      await stopLoop();
      return;
    }
    if (_activeLoopId == opt.id && _loopActuallyPlaying) {
      await setVolume(_volume);
      return;
    }
    final token = ++_loopToken;
    _activeLoopId = opt.id;
    _lastError = null;
    try {
      await stopPreview();
      final player = await _ensureLoopPlayer();
      if (token != _loopToken || _activeLoopId != opt.id) return;

      await player.stop();
      await player.setReleaseMode(ReleaseMode.loop);
      final startVol = (_volume * 0.30).clamp(0.0, 1.0);
      await player.setVolume(startVol);
      await player.play(AssetSource(opt.audioPlayersPath!));
      if (token != _loopToken || _activeLoopId != opt.id) {
        await player.stop();
        return;
      }
      _loopActuallyPlaying = true;
      _fadeIn(player, _volume);
    } catch (e) {
      _loopActuallyPlaying = false;
      _lastError = e.toString();
      debugPrint('FocusAmbientPlayer.playLoop error: $e');
    }
  }

  Future<void> stopLoop() async {
    _loopToken++;
    _activeLoopId = null;
    _loopActuallyPlaying = false;
    _cancelFade();
    try {
      await _loopPlayer?.stop();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.stopLoop ignored: $e');
    }
  }

  Future<void> startPreview(String soundId, {double? volume}) async {
    if (volume != null) _volume = volume.clamp(0.0, 1.0);
    final opt = FocusAmbientCatalog.byId(soundId);
    if (!opt.isPlayable) {
      await stopPreview();
      return;
    }
    final token = ++_previewToken;
    _previewingId = opt.id;
    _lastError = null;
    try {
      final player = await _ensurePreviewPlayer();
      if (token != _previewToken || _previewingId != opt.id) return;

      await player.stop();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(_volume);
      await player.play(AssetSource(opt.audioPlayersPath!));
      if (token != _previewToken || _previewingId != opt.id) {
        await player.stop();
      }
    } catch (e) {
      _previewingId = null;
      _lastError = e.toString();
      debugPrint('FocusAmbientPlayer.startPreview error: $e');
    }
  }

  Future<void> togglePreview(String soundId, {double? volume}) async {
    if (volume != null) _volume = volume.clamp(0.0, 1.0);
    final opt = FocusAmbientCatalog.byId(soundId);
    if (_previewingId == opt.id) {
      await stopPreview();
      return;
    }
    await startPreview(opt.id, volume: _volume);
  }

  Future<void> stopPreview() async {
    _previewToken++;
    _previewingId = null;
    _cancelFade();
    try {
      await _previewPlayer?.stop();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.stopPreview ignored: $e');
    }
  }
}
