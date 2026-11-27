import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'sound/sound_service.dart';

class AccelerometerSample {
  final double x;
  final double y;
  final double z;

  const AccelerometerSample(this.x, this.y, this.z);
}

abstract class AccelerometerSource {
  bool get isSupported;
  Stream<AccelerometerSample> get stream;
}

class SensorsPlusAccelerometerSource implements AccelerometerSource {
  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Stream<AccelerometerSample> get stream {
    if (!isSupported) return const Stream.empty();
    return accelerometerEventStream().map(
      (e) => AccelerometerSample(e.x, e.y, e.z),
    );
  }
}

abstract class WakelockDriver {
  Future<void> setEnabled(bool enabled);
}

class WakelockPlusDriver implements WakelockDriver {
  @override
  Future<void> setEnabled(bool enabled) async {
    if (kIsWeb) return;
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (e) {
      debugPrint('Wakelock toggle error: $e');
    }
  }
}

abstract class HapticBeepDriver {
  Future<void> vibrateWarning();
  Future<void> playWarningBeep();
}

class PlatformHapticBeepDriver implements HapticBeepDriver {
  @override
  Future<void> vibrateWarning() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        await Vibration.vibrate(duration: 280);
      }
    } catch (e) {
      debugPrint('Vibration error: $e');
    }
  }

  @override
  Future<void> playWarningBeep() async {
    try {
      await SoundService().playHabitCompletionSound();
    } catch (e) {
      debugPrint('Warning beep error: $e');
    }
  }
}
