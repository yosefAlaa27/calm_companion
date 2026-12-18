import 'dart:io';
import 'package:audio_session/audio_session.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

class FocusAmbientOption {
  final String id;
  final String l10nKey;
  final String? remotePath; // Firebase Storage object path, e.g. nature_sounds/rain.mp3
  final IconData icon;
  final Color tint;
  final String freesoundCc0Url;

  const FocusAmbientOption({
    required this.id,
    required this.l10nKey,
    this.remotePath,
    required this.icon,
    required this.tint,
    this.freesoundCc0Url = '',
  });

  bool get isPlayable => remotePath != null;
}

class FocusAmbientCatalog {
  static const String noneId = 'none';

  /// Strictly the 5 approved CC0 nature sounds (hosted on Firebase Storage,
  /// NOT bundled in the APK) plus `none`.
  static const List<FocusAmbientOption> all = [
    FocusAmbientOption(
      id: noneId,
      l10nKey: 'focus_sound_none',
      remotePath: null,
      icon: Icons.volume_off_rounded,
      tint: Color(0xFF94A3B8),
    ),
    FocusAmbientOption(
      id: 'rain',
      l10nKey: 'focus_sound_rain',
      remotePath: 'nature_sounds/rain.mp3',
      icon: Icons.water_drop_rounded,
      tint: Color(0xFF38BDF8),
      freesoundCc0Url: 'https://freesound.org/people/mihnelis/sounds/868297/',
    ),
    FocusAmbientOption(
      id: 'fire',
      l10nKey: 'focus_sound_fire',
      remotePath: 'nature_sounds/fire.mp3',
      icon: Icons.local_fire_department_rounded,
      tint: Color(0xFFFB923C),
      freesoundCc0Url: 'https://freesound.org/people/Davor/sounds/546246/',
    ),
    FocusAmbientOption(
      id: 'forest',
      l10nKey: 'focus_sound_forest',
      remotePath: 'nature_sounds/forest.mp3',
      icon: Icons.forest_rounded,
      tint: Color(0xFF34D399),
      freesoundCc0Url: 'https://freesound.org/people/Nox_Sound/',
    ),
    FocusAmbientOption(
      id: 'waves',
      l10nKey: 'focus_sound_waves',
      remotePath: 'nature_sounds/waves.mp3',
      icon: Icons.waves_rounded,
      tint: Color(0xFF2DD4BF),
      freesoundCc0Url: 'https://freesound.org/people/amholma/',
    ),
    FocusAmbientOption(
      id: 'wind',
      l10nKey: 'focus_sound_wind',
      remotePath: 'nature_sounds/wind.mp3',
      icon: Icons.air_rounded,
      tint: Color(0xFFA5B4FC),
      freesoundCc0Url: 'https://freesound.org/people/Nox_Sound/',
    ),
  ];

  static FocusAmbientOption byId(String? id) {
    final normalized = id == 'fireplace'
        ? 'fire'
        : (id == 'ocean' ? 'waves' : id);
    for (final opt in all) {
      if (opt.id == normalized) return opt;
    }
    return all.first;
  }

  /// Builds the Firebase Storage REST download URL for [remotePath].
  /// Returns null when Firebase Storage bucket is not configured.
  static Uri? firebaseDownloadUri(String remotePath, {String? bucketOverride}) {
    String? bucket = bucketOverride;
    if (bucket == null || bucket.isEmpty) {
      try {
        if (Firebase.apps.isNotEmpty) {
          bucket = Firebase.app().options.storageBucket;
        }
      } catch (_) {}
    }
    if (bucket == null || bucket.trim().isEmpty) return null;
    final encodedObject = Uri.encodeComponent(remotePath);
    return Uri.parse(
      'https://firebasestorage.googleapis.com/v0/b/${bucket.trim()}/o/$encodedObject?alt=media',
    );
  }
}

/// Manages on-demand Firebase Storage downloads with local caching and seamless
/// looping background playback via `just_audio` (`LoopMode.one`).
/// Never throws in unit tests or when offline / unconfigured.
class FocusAmbientPlayer {
  FocusAmbientPlayer._();
  static final FocusAmbientPlayer instance = FocusAmbientPlayer._();

  AudioPlayer? _loopPlayer;
  AudioPlayer? _previewPlayer;
  bool _sessionConfigured = false;
  String? _activeLoopId;
  String? _previewingId;
  double _volume = 0.7;

  /// Per-sound download progress `0.0..1.0` while actively downloading.
  final ValueNotifier<Map<String, double>> downloadProgress =
      ValueNotifier<Map<String, double>>({});

  /// Set of sound IDs confirmed cached locally on disk.
  final ValueNotifier<Set<String>> cachedIds = ValueNotifier<Set<String>>({});

  /// Optional status error key from the last download/playback attempt.
  final ValueNotifier<String?> lastErrorKey = ValueNotifier<String?>(null);

  String? get activeLoopId => _activeLoopId;
  String? get previewingId => _previewingId;
  double get volume => _volume;

  Future<void> _configureSession() async {
    if (_sessionConfigured || kIsWeb) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration.music(),
      );
      _sessionConfigured = true;
    } catch (e) {
      debugPrint('FocusAmbientPlayer audio session skipped: $e');
    }
  }

  Future<Directory?> _cacheDirectory() async {
    if (kIsWeb) return null;
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}nature_sounds');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (e) {
      debugPrint('FocusAmbientPlayer cache dir unavailable: $e');
      return null;
    }
  }

  Future<File?> localCacheFile(String soundId) async {
    final opt = FocusAmbientCatalog.byId(soundId);
    if (!opt.isPlayable) return null;
    final dir = await _cacheDirectory();
    if (dir == null) return null;
    return File('${dir.path}${Platform.pathSeparator}${opt.id}.mp3');
  }

  Future<void> refreshCachedIds() async {
    if (kIsWeb) return;
    final found = <String>{};
    for (final opt in FocusAmbientCatalog.all) {
      if (!opt.isPlayable) continue;
      final f = await localCacheFile(opt.id);
      if (f != null && await f.exists() && await f.length() > 1024) {
        found.add(opt.id);
      }
    }
    cachedIds.value = found;
  }

  /// Ensures [soundId] is downloaded from Firebase Storage into local cache,
  /// emitting progress updates via [downloadProgress]. Returns the local file
  /// path or null if unavailable.
  Future<String?> ensureDownloaded(String soundId) async {
    final opt = FocusAmbientCatalog.byId(soundId);
    if (!opt.isPlayable) return null;
    lastErrorKey.value = null;

    final file = await localCacheFile(opt.id);
    if (file != null && await file.exists() && await file.length() > 1024) {
      cachedIds.value = {...cachedIds.value, opt.id};
      return file.path;
    }

    final uri = FocusAmbientCatalog.firebaseDownloadUri(opt.remotePath!);
    if (uri == null || file == null) {
      lastErrorKey.value = 'focus_sound_download_failed';
      return null;
    }

    _setProgress(opt.id, 0.02);
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
      final req = await client.getUrl(uri);
      final res = await req.close();
      if (res.statusCode != HttpStatus.ok) {
        lastErrorKey.value = 'focus_sound_download_failed';
        _clearProgress(opt.id);
        return null;
      }

      final total = res.contentLength;
      int received = 0;
      final tmp = File('${file.path}.part');
      final sink = tmp.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          _setProgress(opt.id, (received / total).clamp(0.02, 0.99));
        }
      }
      await sink.flush();
      await sink.close();

      if (await tmp.length() < 1024) {
        await tmp.delete();
        lastErrorKey.value = 'focus_sound_download_failed';
        _clearProgress(opt.id);
        return null;
      }
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);

      _clearProgress(opt.id);
      cachedIds.value = {...cachedIds.value, opt.id};
      return file.path;
    } catch (e) {
      debugPrint('FocusAmbientPlayer download failed ($soundId): $e');
      lastErrorKey.value = 'focus_sound_download_failed';
      _clearProgress(opt.id);
      return null;
    } finally {
      client?.close(force: true);
    }
  }

  void _setProgress(String id, double p) {
    final next = Map<String, double>.from(downloadProgress.value);
    next[id] = p;
    downloadProgress.value = next;
  }

  void _clearProgress(String id) {
    final next = Map<String, double>.from(downloadProgress.value);
    next.remove(id);
    downloadProgress.value = next;
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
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
    if (_activeLoopId == opt.id && _loopPlayer?.playing == true) {
      await setVolume(_volume);
      return;
    }
    _activeLoopId = opt.id;
    try {
      await stopPreview();
      await _configureSession();
      final localPath = await ensureDownloaded(opt.id);
      if (localPath == null || _activeLoopId != opt.id) return;

      _loopPlayer ??= AudioPlayer();
      await _loopPlayer!.stop();
      await _loopPlayer!.setFilePath(localPath);
      await _loopPlayer!.setLoopMode(LoopMode.one);
      await _loopPlayer!.setVolume(_volume);
      await _loopPlayer!.play();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.playLoop ignored: $e');
    }
  }

  Future<void> stopLoop() async {
    _activeLoopId = null;
    try {
      await _loopPlayer?.stop();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.stopLoop ignored: $e');
    }
  }

  Future<void> togglePreview(String soundId, {double? volume}) async {
    if (volume != null) _volume = volume.clamp(0.0, 1.0);
    if (_previewingId == soundId) {
      await stopPreview();
      return;
    }
    final opt = FocusAmbientCatalog.byId(soundId);
    if (!opt.isPlayable) {
      await stopPreview();
      return;
    }
    _previewingId = opt.id;
    try {
      await _configureSession();
      final localPath = await ensureDownloaded(opt.id);
      if (localPath == null || _previewingId != opt.id) {
        if (_previewingId == opt.id) _previewingId = null;
        return;
      }

      _previewPlayer ??= AudioPlayer();
      await _previewPlayer!.stop();
      await _previewPlayer!.setFilePath(localPath);
      await _previewPlayer!.setLoopMode(LoopMode.one);
      await _previewPlayer!.setVolume(_volume);
      await _previewPlayer!.play();
    } catch (e) {
      _previewingId = null;
      debugPrint('FocusAmbientPlayer.togglePreview ignored: $e');
    }
  }

  Future<void> stopPreview() async {
    _previewingId = null;
    try {
      await _previewPlayer?.stop();
    } catch (e) {
      debugPrint('FocusAmbientPlayer.stopPreview ignored: $e');
    }
  }
}
