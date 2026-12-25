import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/wake_alarm.dart';

class PickedDeviceRingtone {
  final String uri;
  final String title;

  const PickedDeviceRingtone({required this.uri, required this.title});
}

class ActiveWakeRingPayload {
  final WakeAlarm alarm;
  final String rawAlarmJson;
  final int notifId;
  final bool isWakeUpCheck;

  const ActiveWakeRingPayload({
    required this.alarm,
    required this.rawAlarmJson,
    required this.notifId,
    required this.isWakeUpCheck,
  });

  static ActiveWakeRingPayload? tryParse(Map<dynamic, dynamic>? raw) {
    if (raw == null) return null;
    final jsonStr = raw['alarmJson']?.toString() ?? '';
    if (jsonStr.isEmpty) return null;
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final alarm = WakeAlarm.fromJson(map);
      final notifId = (raw['notifId'] as num?)?.toInt() ?? 9500;
      final isWakeUpCheck = map['isWakeUpCheck'] == true;
      return ActiveWakeRingPayload(
        alarm: alarm,
        rawAlarmJson: jsonStr,
        notifId: notifId,
        isWakeUpCheck: isWakeUpCheck,
      );
    } catch (e) {
      debugPrint('ActiveWakeRingPayload.tryParse error: $e');
      return null;
    }
  }
}

/// Platform bridge to native Android wake-up alarm scheduling, real-ring audio
/// control, 3-second audio preview, device ringtone picker, and reliability checks.
class WakeAlarmService {
  WakeAlarmService._();
  static final WakeAlarmService instance = WakeAlarmService._();

  static const MethodChannel _channel =
      MethodChannel('com.calmdaily.mizan/wake_alarms');

  static const Duration previewDuration = Duration(seconds: 3);

  Timer? _previewAutoStopTimer;
  AudioPlayer? _fallbackPreviewPlayer;
  bool _channelHandlerBound = false;

  /// Callback triggered by native Android when a real wake-up alarm starts ringing.
  void Function(ActiveWakeRingPayload payload)? onRealAlarmRing;

  /// Optional test override to observe/mock scheduling without platform channels.
  @visibleForTesting
  Future<dynamic> Function(String method, [dynamic arguments])? testHandler;

  bool get isSupportedAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void bindRingListener() {
    if (_channelHandlerBound || !isSupportedAndroid) return;
    _channelHandlerBound = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWakeAlarmRing' && call.arguments is Map) {
        final payload =
            ActiveWakeRingPayload.tryParse(call.arguments as Map<dynamic, dynamic>);
        if (payload != null) {
          onRealAlarmRing?.call(payload);
        }
      }
    });
  }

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

  Future<ActiveWakeRingPayload?> getActiveRingingAlarm() async {
    final raw = await _invoke<Map<dynamic, dynamic>>('getActiveRingingAlarm');
    return ActiveWakeRingPayload.tryParse(raw);
  }

  Future<void> pauseRealRingAudio() async {
    await _invoke<bool>('pauseWakeAlarmAudio');
  }

  Future<void> resumeRealRingAudio() async {
    await _invoke<bool>('resumeWakeAlarmAudio');
  }

  Future<void> completeRealRing({
    required String alarmJson,
    required int notifId,
    required bool isWakeUpCheck,
  }) async {
    await _invoke<bool>('completeWakeAlarmRing', {
      'alarmJson': alarmJson,
      'notifId': notifId,
      'isWakeUpCheck': isWakeUpCheck,
    });
  }

  Future<void> keepWakeUpCheckActive({
    required String alarmJson,
    required int notifId,
  }) async {
    await _invoke<bool>('keepWakeUpCheckActive', {
      'alarmJson': alarmJson,
      'notifId': notifId,
    });
  }

  Future<void> snoozeRealRing({
    required String alarmJson,
    required int notifId,
  }) async {
    await _invoke<bool>('snoozeWakeAlarmRing', {
      'alarmJson': alarmJson,
      'notifId': notifId,
    });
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

  Future<void> cancelAllAlarms({bool stopActiveRing = true}) async {
    await _invoke<bool>('cancelAllWakeAlarms', {
      'stopActiveRing': stopActiveRing,
    });
  }

  /// Reschedules all enabled alarms WITHOUT stopping an actively ringing alarm.
  Future<void> rescheduleAllAlarms(List<WakeAlarm> alarms) async {
    await cancelAllAlarms(stopActiveRing: false);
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

    // Web / desktop graceful audio preview fallback
    try {
      _fallbackPreviewPlayer ??= AudioPlayer();
      await _fallbackPreviewPlayer!.setReleaseMode(ReleaseMode.loop);
      await _fallbackPreviewPlayer!
          .setVolume((volumePercent.clamp(10, 100) / 100.0).clamp(0.1, 1.0));
      final String asset;
      if (soundType == WakeSoundType.nature) {
        asset = 'sounds/nature_$soundId.mp3';
      } else if (soundType == WakeSoundType.gentle) {
        asset = 'sounds/chime.wav';
      } else {
        asset = 'sounds/all_done.wav';
      }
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
