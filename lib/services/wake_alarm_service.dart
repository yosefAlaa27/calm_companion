import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/wake_alarm.dart';

class PickedDeviceRingtone {
  final String uri;
  final String title;

  const PickedDeviceRingtone({required this.uri, required this.title});
}

/// Platform bridge to native Android wake-up alarm scheduling, 3-second audio
/// preview, device ringtone picker, and reliability/permission checks.
///
/// On non-Android / Web runtimes, provides a clean 3-second preview via
/// `audioplayers` and safe no-ops for native scheduling.
class WakeAlarmService {
  WakeAlarmService._();
  static final WakeAlarmService instance = WakeAlarmService._();

  static const MethodChannel _channel =
      MethodChannel('com.calmdaily.mizan/wake_alarms');

  static const Duration previewDuration = Duration(seconds: 3);

  Timer? _previewAutoStopTimer;
  AudioPlayer? _fallbackPreviewPlayer;

  /// Optional test override to observe/mock scheduling without platform channels.
  @visibleForTesting
  Future<dynamic> Function(String method, [dynamic arguments])? testHandler;

  bool get isSupportedAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _invoke<T>(String method, [dynamic arguments]) async {
    if (testHandler != null) {
      final res = await testHandler!(method, arguments);
      return res as T?;
    }
    if (!isSupportedAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } catch (e) {
      debugPrint('WakeAlarmService.$method error: $e');
      return null;
    }
  }

  Future<void> scheduleAlarm(WakeAlarm alarm) async {
    if (!alarm.enabled) {
      await cancelAlarm(alarm.id);
      return;
    }
    await _invoke<bool>('scheduleWakeAlarm', alarm.toJson());
  }

  Future<void> cancelAlarm(String alarmId) async {
    if (alarmId.isEmpty) return;
    await _invoke<bool>('cancelWakeAlarm', {'alarmId': alarmId});
  }

  Future<void> cancelAllAlarms() async {
    await _invoke<bool>('cancelAllWakeAlarms');
  }

  Future<void> rescheduleAllAlarms(List<WakeAlarm> alarms) async {
    await cancelAllAlarms();
    for (final alarm in alarms) {
      if (alarm.enabled) {
        await scheduleAlarm(alarm);
      }
    }
  }

  /// Plays a ~3-second preview of the chosen sound (stopping any previous
  /// preview first) and auto-stops after [duration].
  Future<void> startPreview({
    required WakeSoundType soundType,
    required String soundId,
    String? soundUri,
    required int volumePercent,
    required WakeUpStyle wakeStyle,
    int gentleRampSeconds = 30,
    int extraLoudRampSeconds = 60,
    Duration duration = previewDuration,
    VoidCallback? onPreviewEnded,
  }) async {
    await stopPreview();

    _previewAutoStopTimer = Timer(duration, () async {
      await stopPreview();
      onPreviewEnded?.call();
    });

    if (isSupportedAndroid || testHandler != null) {
      await _invoke<bool>('previewWakeAlarmSound', {
        'soundType': soundType.name,
        'soundId': soundId,
        'soundUri': soundUri,
        'volumePercent': volumePercent.clamp(10, 100),
        'wakeStyle': wakeStyle.name,
        'gentleRampSeconds': gentleRampSeconds,
        'extraLoudRampSeconds': extraLoudRampSeconds,
        'durationMs': duration.inMilliseconds,
      });
      return;
    }

    // Web / desktop graceful 3-second audio preview fallback
    try {
      _fallbackPreviewPlayer ??= AudioPlayer();
      await _fallbackPreviewPlayer!.setReleaseMode(ReleaseMode.loop);
      await _fallbackPreviewPlayer!
          .setVolume((volumePercent.clamp(10, 100) / 100.0).clamp(0.1, 1.0));
      final asset = soundType == WakeSoundType.gentle ||
              soundType == WakeSoundType.nature
          ? 'sounds/chime.wav'
          : 'sounds/all_done.wav';
      await _fallbackPreviewPlayer!.play(AssetSource(asset));
    } catch (e) {
      debugPrint('Web preview fallback skipped: $e');
    }
  }

  Future<void> updatePreviewVolume(int volumePercent) async {
    final clamped = volumePercent.clamp(10, 100);
    if (isSupportedAndroid || testHandler != null) {
      await _invoke<bool>('updatePreviewVolume', {'volumePercent': clamped});
    } else {
      try {
        await _fallbackPreviewPlayer?.setVolume(clamped / 100.0);
      } catch (_) {}
    }
  }

  Future<void> stopPreview() async {
    _previewAutoStopTimer?.cancel();
    _previewAutoStopTimer = null;
    if (isSupportedAndroid || testHandler != null) {
      await _invoke<bool>('stopWakeAlarmPreview');
    }
    try {
      await _fallbackPreviewPlayer?.stop();
    } catch (_) {}
  }

  Future<PickedDeviceRingtone?> pickDeviceAlarmTone({String? currentUri}) async {
    final raw = await _invoke<Map<dynamic, dynamic>>('pickDeviceAlarmTone', {
      'currentUri': currentUri,
    });
    if (raw == null) return null;
    final uri = raw['uri']?.toString() ?? '';
    final title = raw['title']?.toString() ?? '';
    if (uri.isEmpty) return null;
    return PickedDeviceRingtone(uri: uri, title: title);
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!isSupportedAndroid && testHandler == null) return true;
    final res = await _invoke<bool>('canScheduleExactAlarms');
    return res ?? true;
  }

  Future<void> requestExactAlarmPermission() async {
    await _invoke<bool>('requestExactAlarmPermission');
  }

  Future<bool> isSamsungDevice() async {
    final res = await _invoke<bool>('isSamsungDevice');
    return res ?? false;
  }

  Future<List<String>> consumeFiredOneShotAlarmIds() async {
    final raw = await _invoke<List<dynamic>>('consumeFiredOneShotAlarmIds');
    if (raw == null) return const [];
    return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  }
}
