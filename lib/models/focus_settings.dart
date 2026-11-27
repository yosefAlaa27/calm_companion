class FocusSettings {
  final int focusMin;
  final int shortBreakMin;
  final int longBreakMin;
  final int sessionsBeforeLongBreak;
  final bool autoTransition;
  final bool soundsEnabled;

  const FocusSettings({
    this.focusMin = 25,
    this.shortBreakMin = 5,
    this.longBreakMin = 15,
    this.sessionsBeforeLongBreak = 4,
    this.autoTransition = false, // Default OFF (overtime mode)
    this.soundsEnabled = true,
  });

  FocusSettings copyWith({
    int? focusMin,
    int? shortBreakMin,
    int? longBreakMin,
    int? sessionsBeforeLongBreak,
    bool? autoTransition,
    bool? soundsEnabled,
  }) {
    return FocusSettings(
      focusMin: focusMin ?? this.focusMin,
      shortBreakMin: shortBreakMin ?? this.shortBreakMin,
      longBreakMin: longBreakMin ?? this.longBreakMin,
      sessionsBeforeLongBreak: sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
      autoTransition: autoTransition ?? this.autoTransition,
      soundsEnabled: soundsEnabled ?? this.soundsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'focusMin': focusMin,
        'shortBreakMin': shortBreakMin,
        'longBreakMin': longBreakMin,
        'sessionsBeforeLongBreak': sessionsBeforeLongBreak,
        'autoTransition': autoTransition,
        'soundsEnabled': soundsEnabled,
      };

  factory FocusSettings.fromJson(Map<String, dynamic> json) => FocusSettings(
        focusMin: (json['focusMin'] as num?)?.toInt() ?? 25,
        shortBreakMin: (json['shortBreakMin'] as num?)?.toInt() ?? 5,
        longBreakMin: (json['longBreakMin'] as num?)?.toInt() ?? 15,
        sessionsBeforeLongBreak: (json['sessionsBeforeLongBreak'] as num?)?.toInt() ?? 4,
        autoTransition: json['autoTransition'] as bool? ?? false,
        soundsEnabled: json['soundsEnabled'] as bool? ?? true,
      );
}
