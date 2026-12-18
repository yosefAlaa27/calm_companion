enum FocusStrictMode {
  flexible,
  stayInApp,
  faceDown;

  static FocusStrictMode fromKey(String? key) {
    for (final m in FocusStrictMode.values) {
      if (m.name == key) return m;
    }
    return FocusStrictMode.flexible;
  }
}

class FocusSettings {
  final int focusMin;
  final int shortBreakMin;
  final int longBreakMin;
  final int sessionsBeforeLongBreak;
  final bool autoTransition;
  final bool soundsEnabled;
  final FocusStrictMode strictMode;
  final bool keepScreenOnInFlexible;
  final String ambientSoundId;
  final double ambientVolume;

  const FocusSettings({
    this.focusMin = 25,
    this.shortBreakMin = 5,
    this.longBreakMin = 15,
    this.sessionsBeforeLongBreak = 4,
    this.autoTransition = false, // Default OFF (overtime mode)
    this.soundsEnabled = true,
    this.strictMode = FocusStrictMode.flexible,
    this.keepScreenOnInFlexible = true,
    this.ambientSoundId = 'none',
    this.ambientVolume = 0.7,
  });

  static String migrateSoundId(String? raw) {
    switch (raw) {
      case 'rain':
      case 'fire':
      case 'forest':
      case 'waves':
      case 'wind':
      case 'thunder':
      case 'night':
      case 'birds':
      case 'clock_tick':
      case 'none':
        return raw!;
      case 'tick_clock':
        return 'clock_tick';
      case 'fireplace':
        return 'fire';
      case 'ocean':
        return 'waves';
      default:
        return 'none';
    }
  }

  FocusSettings copyWith({
    int? focusMin,
    int? shortBreakMin,
    int? longBreakMin,
    int? sessionsBeforeLongBreak,
    bool? autoTransition,
    bool? soundsEnabled,
    FocusStrictMode? strictMode,
    bool? keepScreenOnInFlexible,
    String? ambientSoundId,
    double? ambientVolume,
  }) {
    return FocusSettings(
      focusMin: focusMin ?? this.focusMin,
      shortBreakMin: shortBreakMin ?? this.shortBreakMin,
      longBreakMin: longBreakMin ?? this.longBreakMin,
      sessionsBeforeLongBreak:
          sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
      autoTransition: autoTransition ?? this.autoTransition,
      soundsEnabled: soundsEnabled ?? this.soundsEnabled,
      strictMode: strictMode ?? this.strictMode,
      keepScreenOnInFlexible:
          keepScreenOnInFlexible ?? this.keepScreenOnInFlexible,
      ambientSoundId: ambientSoundId != null
          ? migrateSoundId(ambientSoundId)
          : this.ambientSoundId,
      ambientVolume: (ambientVolume ?? this.ambientVolume).clamp(0.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {
        'focusMin': focusMin,
        'shortBreakMin': shortBreakMin,
        'longBreakMin': longBreakMin,
        'sessionsBeforeLongBreak': sessionsBeforeLongBreak,
        'autoTransition': autoTransition,
        'soundsEnabled': soundsEnabled,
        'strictMode': strictMode.name,
        'keepScreenOnInFlexible': keepScreenOnInFlexible,
        'ambientSoundId': ambientSoundId,
        'ambientVolume': ambientVolume,
      };

  factory FocusSettings.fromJson(Map<String, dynamic> json) => FocusSettings(
        focusMin: (json['focusMin'] as num?)?.toInt() ?? 25,
        shortBreakMin: (json['shortBreakMin'] as num?)?.toInt() ?? 5,
        longBreakMin: (json['longBreakMin'] as num?)?.toInt() ?? 15,
        sessionsBeforeLongBreak:
            (json['sessionsBeforeLongBreak'] as num?)?.toInt() ?? 4,
        autoTransition: json['autoTransition'] as bool? ?? false,
        soundsEnabled: json['soundsEnabled'] as bool? ?? true,
        strictMode: FocusStrictMode.fromKey(json['strictMode'] as String?),
        keepScreenOnInFlexible: json['keepScreenOnInFlexible'] as bool? ?? true,
        ambientSoundId: migrateSoundId(json['ambientSoundId'] as String?),
        ambientVolume:
            ((json['ambientVolume'] as num?)?.toDouble() ?? 0.7).clamp(0.0, 1.0),
      );
}
